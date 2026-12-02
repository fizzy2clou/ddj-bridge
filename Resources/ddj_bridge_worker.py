#!/usr/bin/env python3
"""DDJ Bridge v0.2 diagnostics: isolated DDJ-1000SRT display engine and MIDI observer.
Commands on stdin: newline-delimited JSON objects with actions start, stop, set, ports, quit.
No MIDI messages are forwarded or consumed from djay Pro; monitor is read-only.
"""
import argparse
import datetime
import math
import json
import queue
import select
import sys
import threading
import time
from osc_needle import Receiver

try:
    import hid
    import rtmidi
except ImportError as e:
    print(json.dumps({'event':'error','message':f'Missing dependency: {e}. Install hidapi and python-rtmidi in the selected Python environment.'}), flush=True)
    sys.exit(2)

VID, PID = 0x2B73, 0x0036
CHALLENGES = [bytes.fromhex(x) for x in (
    'F0 00 20 7F 01 02 01 01 12 0E 0E 00 05 07 0E 0D 0C 01 0E 05 07 0A 0E 06 07 F7',
    'F0 00 20 7F 01 02 01 01 29 06 0B 0D 06 0E 0B 02 0C 0A 09 00 03 02 01 0B 0B F7')]
INIT1 = bytes.fromhex('F0 00 20 7F 03 01 F7')
KEEPALIVE = bytes.fromhex('F0 00 20 7F 50 01 F7')
DECK2 = bytes.fromhex(
    '20 27 B4 00 00 00 00 00 03 18 F8 01 66 10 05 00 '
    '00 01 0E 10 0E 00 00 00 00 00 00 00 00 00 00 00 '
    '00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 '
    '00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00')
assert len(DECK2) == 64

def emit(event, **fields):
    print(json.dumps({'event':event, **fields}, separators=(',', ':')), flush=True)

def encode_time(report, offset, seconds):
    # Invalid duration sentinel: hardware blanks lower field for positive upper time.
    if float(seconds) == -1:
        report[offset:offset+4] = bytes([0xFF])*4
        return
    whole = max(0, min(99*60+59, float(seconds)))
    mins = int(whole // 60)
    secs = int(whole) % 60
    ms = min(999, round((whole - int(whole))*1000))
    report[offset] = mins
    report[offset+1] = secs
    report[offset+2:offset+4] = ms.to_bytes(2, 'little')

def make_report(bpm, pitch, elapsed, duration, sync_active=False, deck=2):
    if not 0 <= bpm <= 255: raise ValueError('BPM must be 0..255')
    if not -100 <= pitch <= 100: raise ValueError('Pitch must be -100..100 percent')
    report = bytearray(DECK2)
    if deck not in (1, 2, 3, 4): raise ValueError("Unsupported display deck")
    report[0] = deck << 4
    if deck == 1: report[18] = 0x0F
    report[2] = (report[2] & 0xFD) | (0x02 if sync_active else 0)
    report[12] = int(bpm)
    report[13] = round((bpm-int(bpm))*10) * 0x10
    report[14:16] = round(pitch*100).to_bytes(2,'little',signed=True)
    encode_time(report,4,elapsed)
    # Second VirtualDJ-style time field: fixed total track duration.
    # The controller subtracts elapsed internally to show remaining time.
    encode_time(report,8,duration)
    return bytes(report)

class Needle:
    """Relative needle with measured CC22 movement and bounded release continuity.

    Inspired by S4MK3's released-motion state machine, not its motor torque.
    CC22 is assumed centered at 64; this is an empirically tuned approximation.
    """
    def __init__(self):
        self.position = 0.0
        self.playing = False
        self.touched = False
        self.last_tick = time.monotonic()
        self.pitch = 0.0
        self.jog_updates = 0
        self.jog_gain = 280.0
        self.jog_last_at = None
        self.jog_sample_batch = []
        self.jog_sample_started = None
        self.coast_enabled = True
        self.coast_curve = 1.5
        self.coast_strength = 1.0
        self.coast_tail_start = 25.0  # percent of initial speed
        self.coast_tail_sharpness = 11.5
        self.coast_end_speed_fraction = 0.005  # 0.5% of simulated starting speed
        self.coast_max_seconds = 1.5
        self.min_reverse_degrees = 30.0
        self.throw_window_seconds = 0.10
        self.reverse_displacements = []
        self.release_at = None
        self.coast_velocity = 0.0
        self.coast_anchor_velocity = 0.0
        self.coast_anchor_at = None
        self.post_release_count = 0
        self.motion_state = 'idle'
        self.motion_at = None
        self.recent_velocities = []
        self.release_velocity = 0.0
        self.reverse_qualified = False
        self.last_motion_sign = 0
        self.last_motion_at = None
        self.motion_timeout = 0.09
        self.min_reverse_velocity = 80.0

    def set_touch(self, touched, now=None):
        now = time.monotonic() if now is None else now
        if touched == self.touched: return
        self.touched = touched
        if touched:
            self.release_at = None
            self.coast_velocity = 0.0
            self.coast_anchor_at = None
            self.release_velocity = 0.0
            self.reverse_qualified = False
            self.post_release_count = 0
            self.recent_velocities.clear()
            self.reverse_displacements.clear()
            self.motion_state = 'touched'
            emit('log', message='BACKSPIN TOUCH_DOWN')
        else:
            # Only arm a released backspin after a sufficiently fast reverse throw.
            recent = [v for t, v in self.recent_velocities if now - t < 0.10]
            reverse = [v for v in recent if v < -self.min_reverse_velocity]
            self.release_velocity = (sum(reverse) / len(reverse)) if reverse else 0.0
            # Integrate negative CC22 displacement in the configurable short throw window.
            # A fast quarter-turn cannot arm coast when the threshold is 180 degrees.
            cutoff = now - self.throw_window_seconds
            reverse_units = sum(-delta for t, delta in self.reverse_displacements if t >= cutoff and delta < 0)
            reverse_degrees = reverse_units / 10.0  # HID needle units: 3600 per revolution
            self.reverse_qualified = (reverse_degrees >= self.min_reverse_degrees
                                      and bool(reverse) and self.last_motion_sign < 0
                                      and self.last_motion_at is not None and now - self.last_motion_at < .10)
            self.release_at = now if self.reverse_qualified else None
            self.coast_velocity = self.release_velocity if self.reverse_qualified else 0.0
            self.coast_anchor_velocity = self.coast_velocity
            self.coast_anchor_at = now if self.reverse_qualified else None
            self.motion_state = 'released backspin' if self.reverse_qualified else 'playback'
            emit('log', message=f'BACKSPIN TOUCH_UP qualified={self.reverse_qualified} release_velocity={self.release_velocity:.1f} samples={len(recent)} reverse_deg={reverse_degrees:.1f} threshold_deg={self.min_reverse_degrees:.1f}')

    def reset(self):
        self.position = 0.0
        self.release_at = None
        self.coast_velocity = 0.0
        self.coast_anchor_at = None
        self.release_velocity = 0.0
        self.reverse_qualified = False
        self.recent_velocities.clear()
        self.reverse_displacements.clear()
        self.motion_state = 'idle'

    def jog(self, value, now=None):
        now = time.monotonic() if now is None else now
        self.jog_updates += 1
        dt = min(max(now - self.jog_last_at, 0.0), .02) if self.jog_last_at is not None else 0.0
        self.jog_last_at = now
        v = self.jog_gain * (value - 64)
        if abs(v) > 1e-6:
            self.last_motion_sign = -1 if v < 0 else 1
            self.last_motion_at = now
        if self.touched:
            self.position = (self.position + v * dt) % 3600
            self.coast_velocity = v
            self.reverse_displacements.append((now, v * dt))
            self.reverse_displacements = [(t, d) for t, d in self.reverse_displacements if now-t <= 3.0]
            self.recent_velocities.append((now, v))
            self.recent_velocities = [(t, x) for t, x in self.recent_velocities if now-t < .15]
            self.motion_state = 'touched'
        elif self.release_at is not None:
            # Real reverse motion after release overrides estimated motion.
            if v < -1:
                self.position = (self.position + v * dt) % 3600
                self.coast_velocity = v
                self.coast_anchor_velocity = v
                self.coast_anchor_at = now
                self.post_release_count += 1
                self.motion_state = 'measured backspin'
                if self.post_release_count <= 5 or self.post_release_count % 100 == 0:
                    emit('log', message=f'BACKSPIN POST_RELEASE n={self.post_release_count} ms={(now-self.release_at)*1000:.0f} value={value} velocity={v:.1f}')
            elif v > 1:
                self.end_backspin('forward reversal')
        if self.jog_sample_started is None: self.jog_sample_started = now
        self.jog_sample_batch.append((round((now-self.jog_sample_started)*1000,2),value))
        if now-self.jog_sample_started >= .25:
            batch = self.jog_sample_batch
            self.jog_sample_batch=[]; self.jog_sample_started=None
            emit('log',message='JOG_RAW CC22 ms:value '+' '.join(f'{t}:{v}' for t,v in batch))

    def end_backspin(self, reason):
        if self.release_at is not None:
            emit('log', message=f'BACKSPIN END reason={reason} post_release_messages={self.post_release_count}')
        self.release_at = None
        self.coast_velocity = 0.0
        self.coast_anchor_at = None
        self.reverse_qualified = False
        self.motion_state = 'playback' if self.playing else 'idle'

    def coast_speed_fraction(self, progress):
        """Continuous polynomial-to-exponential profile; 0 at the endpoint."""
        progress = min(max(progress, 0.0), 1.0)
        base = (1.0-progress) ** self.coast_curve
        threshold = self.coast_tail_start / 100.0
        transition = 1.0 - threshold ** (1.0 / self.coast_curve)
        if progress <= transition:
            return base
        tail_progress = (progress-transition) / max(1.0-transition, 1e-9)
        return base * math.exp(-self.coast_tail_sharpness * tail_progress)

    def tick(self, now):
        dt = max(0.0, min(now-self.last_tick,.1))
        self.last_tick = now
        coasting = False
        if not self.touched and self.release_at is not None:
            age = now-self.release_at
            sample_age = now-self.jog_last_at if self.jog_last_at is not None else float('inf')
            if age >= self.coast_max_seconds:
                self.end_backspin('deadline')
            elif sample_age < self.motion_timeout and self.motion_state == 'measured backspin':
                coasting = True
            elif self.coast_enabled and self.coast_anchor_at is not None and self.coast_anchor_velocity < -1:
                # Duration is the actual endpoint; the curve changes its speed profile.
                # Anchor on the latest measured reverse velocity, if any, so measured
                # post-release motion always wins and simulation does not double-count.
                remaining = max(self.coast_max_seconds - (self.coast_anchor_at-self.release_at), 0.001)
                progress = min(max((now-self.coast_anchor_at)/remaining, 0.0), 1.0)
                fraction = self.coast_speed_fraction(progress)
                if fraction <= self.coast_end_speed_fraction:
                    self.end_backspin('exponential tail cutoff')
                else:
                    self.coast_velocity = self.coast_anchor_velocity * self.coast_strength * fraction
                    self.position = (self.position+self.coast_velocity*dt) % 3600
                    self.motion_state = 'estimated backspin'
                    coasting = True
            else:
                self.end_backspin('motion stopped')
        if self.playing and not self.touched and not coasting:
            self.position = (self.position+dt*2000*(1+self.pitch/100)) % 3600


class AXTransport:
    def __init__(self):
        self.ax_guard_until = 0
        self.ax_sample = self.ax_edge = self.ax_progress = self.ax_since = None

class Engine:
    def __init__(self, interval_ms):
        self.interval = interval_ms / 1000
        self.commands = queue.Queue()
        self.responses = queue.Queue()
        self.device = None
        self.midi_in = None
        self.midi_out = None
        self.monitor_in = None
        self.monitor_port = None
        self.angle_lock = threading.Lock()
        self.osc = Receiver()
        self.osc_last_status = None
        self.mirror_remaining = {d: None for d in range(1,5)}
        self.needle = Needle()
        self.last_needle_log = 0
        # Four independent transport/needle states, routed by the supplied djay
        # mapping. Decks 1 and 2 have physical HID output.
        self.needles = {deck: (self.needle if deck == 2 else Needle()) for deck in range(1, 5)}
        self.cue_held_by_deck = {deck: False for deck in range(1, 5)}
        self.cue_play_latched_by_deck = {deck: False for deck in range(1, 5)}
        self.hotcue_held_by_deck = {deck: set() for deck in range(1, 5)}
        self.hotcue_was_playing_by_deck = {deck: False for deck in range(1, 5)}
        self.hotcue_play_latched_by_deck = {deck: False for deck in range(1, 5)}
        # Channel indices are zero-based. Main transport: 0..3, pads: 7..10.
        self.transport_channels = {deck: deck - 1 for deck in range(1, 5)}
        self.pad_channels = {deck: deck + 6 for deck in range(1, 5)}
        self.played_seconds = 0.0
        self.time_display_mode = 'elapsed'
        self.sync_active = False
        self.display_values = (0.0, 0.0, 0.0, 0.0)
        self.last_played_tick = time.monotonic()
        self.report = make_report(0, 0, 0, 0)
        self.running = False
        self.initialized = False
        self.keepalive_enabled = True
        self.pad_mode_enabled = False
        self.pad_mode_values = {0x1B:0x40, 0x1E:0x15, 0x20:0x2A, 0x22:0x3A, 0x69:0x01, 0x6B:0x25, 0x6D:0x0A, 0x6F:0x15}
        self.pad_mode_active = {}
        self.pad_mode_events = queue.SimpleQueue()
        self.pad_mode_generation = 0
        self.hid_enabled = True
        self.active = True
        self.midi_events = 0
        self.midi_last = 0
        self.ax_states = {d: AXTransport() for d in (1, 2, 3, 4)}
        self.display1 = (0., 0., 0., 0.)
        self.sync1 = False
        self.played1 = 0.0
        self.extra_display = {d: (0.,0.,0.,0.) for d in (3,4)}
        self.extra_sync = {d: False for d in (3,4)}

    def reset_ax_transport(self, deck=2):
        state = self.ax_states[deck]
        state.ax_sample = None
        state.ax_edge = None
        state.ax_progress = None
        state.ax_since = None

    def reconcile_ax_transport(self, active, elapsed, now, deck=2):
        state = self.ax_states[deck]
        needle = self.needles[deck]
        # Called under angle_lock. MIDI and scratching take precedence.
        if (now < state.ax_guard_until or self.cue_held_by_deck[deck]
                or self.hotcue_held_by_deck[deck] or needle.touched):
            self.reset_ax_transport(deck)
            return
        prev = state.ax_sample
        state.ax_sample = (active, elapsed, now)
        if prev is None or now - prev[2] > .35:
            self.reset_ax_transport(deck)
            state.ax_sample = (active, elapsed, now)
            state.ax_since = now
            return
        if elapsed != prev[1]:
            if 0 < elapsed - prev[1] <= 2:
                state.ax_progress = now
            else:
                state.ax_progress = None
                state.ax_since = now
                state.ax_edge = None
        if active != prev[0]:
            interval = now - state.ax_edge if state.ax_edge is not None else None
            state.ax_edge = now
            if interval is not None and .30 <= interval <= .72:
                if needle.playing:
                    needle.playing = False
                    emit('log', message=f'Deck {deck} AX playback: PAUSED')
                state.ax_progress = None
        stable = now - max(state.ax_since, state.ax_edge or state.ax_since)
        if (active and stable >= .75 and state.ax_progress is not None
                and now - state.ax_progress <= 1.5 and not needle.playing):
            needle.playing = True
            emit('log', message=f'Deck {deck} AX playback: PLAYING')

    def reset_vinyl(self, deck, title=None):
        # Caller holds angle_lock. Discard pre-event displacement and re-anchor
        # during a short seek settling interval, without changing transport.
        self.osc.drain()
        self.needles[deck].reset()
        state = self.osc.decks[deck]
        if title is not None:
            state.track_title(title, time.monotonic(), .1)
        else:
            state.reset(time.monotonic(), .1)

    def midi_callback(self, event, data=None):
        message, delta = event
        if message and message[0] == 0xF0:
            self.responses.put(bytes(message))
        # Controller input: transport, touch, cue and hot cues. These are
        # observational and do not suppress the original messages to djay.
        elif message:
            if len(message) >= 3:
                st, note, vel = message[:3]
                if (self.running and self.keepalive_enabled and self.pad_mode_enabled
                        and st in range(0x90, 0x94) and note in self.pad_mode_values and vel == 0x7F):
                    self.pad_mode_events.put((self.pad_mode_generation, st, note))
                with self.angle_lock:
                    channel = st & 0x0F
                    family = st & 0xF0
                    for d in (1, 2, 3, 4):
                        if ((channel == d-1 and ((family == 0xB0 and note == 0x22) or (family in (0x80, 0x90) and note == 0x36)))
                            or (family in (0x80, 0x90) and ((channel == self.transport_channels[d] and note in (0x0B, 0x0C)) or (channel == self.pad_channels[d] and 0 <= note <= 7)))):
                            self.ax_states[d].ax_guard_until = time.monotonic() + 1.25
                            self.reset_ax_transport(d)
                    if family == 0xB0 and channel in range(4) and note == 0x22:
                        n = self.needles[channel + 1]
                        now = time.monotonic()
                        dt = min(max(now-n.jog_last_at,0.),.02) if n.jog_last_at is not None else 0.
                        self.osc.drain()
                        self.osc.decks[channel+1].boundary_jog(n.jog_gain*(vel-64)*dt,now,n.touched)
                        n.jog(vel,now)
                    elif family == 0x90 and channel in range(4) and note == 0x36:
                        self.needles[channel + 1].set_touch(vel > 0)
                        if not vel: self.osc.decks[channel+1].boundary=False
                    elif family in (0x80, 0x90):
                        pressed = family == 0x90 and vel > 0
                        deck = next((d for d, ch in self.transport_channels.items() if ch == channel), None)
                        if deck is not None and note in (0x0B, 0x0C):
                            needle = self.needles[deck]
                            if note == 0x0B and pressed:
                                if self.cue_held_by_deck[deck] and not self.cue_play_latched_by_deck[deck]:
                                    # Ignore PLAY as a transport toggle while CUE is held.
                                    # The CUE press has already started the needle; latch
                                    # that running state so CUE release does not reset it.
                                    self.cue_play_latched_by_deck[deck] = True
                                    emit('transport', deck=deck, playing=needle.playing, source='play ignored while cue held')
                                elif self.cue_held_by_deck[deck]:
                                    emit('transport', deck=deck, playing=needle.playing, source='play ignored while cue held')
                                elif self.hotcue_held_by_deck[deck]:
                                    # A paused deck is already running temporarily from
                                    # the held HOT CUE. PLAY takes over that playback;
                                    # it must not toggle or reset the needle.
                                    if not self.hotcue_was_playing_by_deck[deck]:
                                        self.hotcue_play_latched_by_deck[deck] = True
                                    emit('transport', deck=deck, playing=needle.playing, source='play ignored while hotcue held')
                                else:
                                    needle.playing = not needle.playing
                                    emit('transport', deck=deck, playing=needle.playing, source='play toggle')
                            elif note == 0x0C:
                                if pressed and not self.cue_held_by_deck[deck]:
                                    self.cue_held_by_deck[deck] = True
                                    self.cue_play_latched_by_deck[deck] = False
                                    self.hotcue_held_by_deck[deck].clear()
                                    self.reset_vinyl(deck)
                                    needle.playing = True
                                elif not pressed and self.cue_held_by_deck[deck]:
                                    self.cue_held_by_deck[deck] = False
                                    if not self.cue_play_latched_by_deck[deck]:
                                        self.reset_vinyl(deck)
                                        needle.playing = False
                                    self.cue_play_latched_by_deck[deck] = False
                                emit('transport', deck=deck, playing=needle.playing, source='cue', held=self.cue_held_by_deck[deck])
                        else:
                            deck = next((d for d, ch in self.pad_channels.items() if ch == channel), None)
                            if deck is not None and 0 <= note <= 7:
                                needle = self.needles[deck]
                                held = self.hotcue_held_by_deck[deck]
                                if pressed and note not in held:
                                    if not held:
                                        self.hotcue_was_playing_by_deck[deck] = needle.playing and not self.cue_held_by_deck[deck]
                                        self.hotcue_play_latched_by_deck[deck] = False
                                    held.add(note)
                                    self.reset_vinyl(deck)
                                    needle.playing = True
                                elif not pressed and note in held:
                                    held.remove(note)
                                    if not held:
                                        keep_playing = (self.hotcue_was_playing_by_deck[deck]
                                                        or self.hotcue_play_latched_by_deck[deck])
                                        if not keep_playing:
                                            self.reset_vinyl(deck)
                                        needle.playing = keep_playing
                                        self.hotcue_play_latched_by_deck[deck] = False
                                emit('transport', deck=deck, playing=needle.playing, source='hotcue', held=sorted(held))

            self.midi_events += 1
            now = time.monotonic()
            if now - self.midi_last >= .05:
                self.midi_last = now
                emit('midi', data=' '.join(f'{b:02X}' for b in message[:16]), count=self.midi_events)

    def select_port(self, ports):
        matches = [i for i,p in enumerate(ports) if 'DDJ-1000SRT' in p.upper()]
        if len(matches) != 1:
            raise RuntimeError(f'Expected one DDJ-1000SRT MIDI port; found {matches}: {ports}')
        return matches[0]

    def start(self):
        if self.running: return
        try:
            candidates = [d for d in hid.enumerate(VID, PID) if d.get('usage_page') == 0xFFA0 and d.get('usage') == 1]
            if len(candidates) != 1: raise RuntimeError(f'Expected one DDJ display HID interface, found {len(candidates)}')
            self.midi_in, self.midi_out = rtmidi.MidiIn(), rtmidi.MidiOut()
            i = self.select_port(self.midi_in.get_ports())
            o = self.select_port(self.midi_out.get_ports())
            self.midi_in.ignore_types(sysex=False, timing=True, active_sense=True)
            self.midi_in.open_port(i)
            self.midi_in.set_callback(self.midi_callback)
            self.midi_out.open_port(o)
            emit('log',message='MIDI ports opened; sending VirtualDJ-compatible initialization')
            matched = False
            for challenge in CHALLENGES:
                self.midi_out.send_message(list(challenge))
                deadline = time.monotonic() + (5 if challenge is CHALLENGES[0] else 1)
                while time.monotonic() < deadline:
                    try: response = self.responses.get(timeout=.05)
                    except queue.Empty: continue
                    if (len(response)==26 and response[:8]==bytes.fromhex('F0 00 20 7F 01 02 01 02')
                        and response[8]==challenge[8] and response[-1]==0xF7):
                        matched=True
                        break
                if matched: break
            if not matched: raise RuntimeError('No matching DDJ SysEx response; initialization aborted')
            # This checks matching nonce/prefix only, not cryptographic authentication.
            self.midi_out.send_message(list(INIT1))
            self.midi_out.send_message(list(KEEPALIVE))
            self.device = hid.device()
            self.device.open_path(candidates[0]['path'])
            # Start Controller: clear the display before normal AX-driven updates.
            # The second HID time field is total duration; zero means 0:00.0 remaining.
            self.sync_active = False
            self.display_values = (0.0, 0.0, 0.0, 0.0)
            self.played_seconds = 0.0
            self.report = make_report(0.0, 0.0, 0.0, 0.0)
            with self.angle_lock:
                self.needle.pitch = 0.0
                self.reset_ax_transport()
                self.ax_states[2].ax_guard_until = time.monotonic() + 1.25
                position = round(self.needle.position) % 3600
            startup_report = bytearray(self.report)
            startup_report[19:21] = position.to_bytes(2, 'little')
            written = self.device.write(b'\x00' + startup_report)
            if written != 65: raise RuntimeError(f'Initial HID write returned {written}/65')
            emit('log', message='Initial Deck 2 HID: BPM 0.0, elapsed 0:00.0, duration/remaining 0:00.0')
            self.display1 = (0., 0., 0., 0.)
            self.sync1 = False
            self.played1 = 0.0
            with self.angle_lock:
                self.needles[1].reset()
                self.needles[1].pitch = 0.0
                self.needles[1].playing = False
                self.reset_ax_transport(1)
                self.ax_states[1].ax_guard_until = time.monotonic() + 1.25
            if self.device.write(b'\x00' + make_report(0,0,0,0,deck=1)) != 65:
                raise RuntimeError('Initial Deck 1 HID write failed')
            self.extra_display = {d: (0.,0.,0.,0.) for d in (3,4)}
            self.extra_sync = {d: False for d in (3,4)}
            with self.angle_lock:
                for d in (3,4):
                    self.needles[d].reset()
                    self.needles[d].playing = False
                    self.needles[d].pitch = 0.
                    self.reset_ax_transport(d)
                    self.ax_states[d].ax_guard_until = time.monotonic() + 1.25
            for d in (3,4):
                if self.device.write(b'\x00'+make_report(0,0,0,0,deck=d)) != 65:
                    raise RuntimeError(f'Initial Deck {d} HID write failed')
            try:
                self.osc.open()
                emit("log",message="OSC vinyl listening on 127.0.0.1:10000")
            except OSError as e:
                emit("log",message=f"OSC bind failed: {e}; vinyl frozen. Close other OSC listeners and restart controller.")
            self.running = True
            self.initialized = True
            emit('status',running=True,initialized=True,keepalive=self.keepalive_enabled,hid=self.hid_enabled,message='Initialized · diagnostic controls active')
        except Exception:
            self.stop()
            raise

    def stop(self):
        self.running=False
        self.osc.close()
        self.osc = Receiver()
        self.osc_last_status = None
        self.mirror_remaining = {d: None for d in range(1,5)}
        self.pad_mode_generation += 1
        self.pad_mode_active.clear()
        if self.device:
            try: self.device.close()
            except Exception: pass
            self.device=None
        if self.midi_in:
            try: self.midi_in.close_port()
            except Exception: pass
            self.midi_in=None
        if self.midi_out:
            try: self.midi_out.close_port()
            except Exception: pass
            self.midi_out=None
        self.initialized = False
        with self.angle_lock:
            for needle in self.needles.values():
                needle.playing = False
                needle.touched = False
        emit('status',running=False,initialized=False,keepalive=self.keepalive_enabled,hid=self.hid_enabled,message='Stopped (controller mode may persist)')

    def osc_display(self, deck, values, now):
        bpm, pitch, elapsed, duration = values
        state = self.osc.decks[deck]
        if state.display_at is None or now-state.display_at > 2.0 or state.loaded is False:
            return values
        if state.bpm is not None and 31 <= state.bpm <= 254:
            bpm = state.bpm
        if state.duration is not None and state.duration > 0 and state.display_position is not None:
            pos = min(state.duration, max(0., state.display_position))
            if duration == -1:
                remaining = self.mirror_remaining[deck]
                if remaining is not None: elapsed = state.duration-pos if remaining else pos
            else:
                elapsed, duration = pos, state.duration
        return bpm, pitch, elapsed, duration

    def run(self):
        next_hid=next_keepalive=time.monotonic()
        while self.active:
            try:
                while True:
                    cmd = self.commands.get_nowait()
                    action=cmd.get('action','')
                    deck=int(cmd.get('deck',2))
                    if deck not in (1,2,3,4): raise ValueError('Unsupported deck')
                    if action=='start':
                        self.start()
                        next_hid=next_keepalive=time.monotonic()
                    elif action=='stop': self.stop()
                    elif action=='pad_mode_compat':
                        self.pad_mode_generation += 1
                        self.pad_mode_active.clear()
                        self.pad_mode_enabled = bool(cmd.get('enabled',False))
                        emit('log',message='Four-deck pad mode compatibility '+('ON' if self.pad_mode_enabled else 'OFF'))
                    elif action=='keepalive':
                        self.pad_mode_generation += 1
                        self.pad_mode_active.clear()
                        self.keepalive_enabled = bool(cmd.get('enabled',True))
                        next_keepalive = time.monotonic() + .2
                        emit('diagnostic',message='Keepalive '+('ON' if self.keepalive_enabled else 'OFF'),keepalive=self.keepalive_enabled,hid=self.hid_enabled)
                    elif action=='hid':
                        self.hid_enabled = bool(cmd.get('enabled',True))
                        next_hid = time.monotonic()
                        emit('diagnostic',message='HID updates '+('ON' if self.hid_enabled else 'OFF'),keepalive=self.keepalive_enabled,hid=self.hid_enabled)
                    elif action=='ax_transport_reset':
                        with self.angle_lock: self.reset_ax_transport(deck)
                    elif action=='ax_transport':
                        with self.angle_lock:
                            if self.running: self.reconcile_ax_transport(bool(cmd['active']), float(cmd['elapsed']), time.monotonic(), deck)
                    elif action in ('needle_reset', 'track_reset'):
                        with self.angle_lock:
                            self.reset_vinyl(deck, cmd.get('title') if action=='track_reset' else None)
                            self.reset_ax_transport(deck)
                            self.ax_states[deck].ax_guard_until = time.monotonic() + 1.25
                        emit('needle',deck=deck,message='Needle reset to 12 o’clock',position=0)
                    elif action=='needle_playing':
                        with self.angle_lock: self.needle.playing=bool(cmd['playing'])
                    elif action=='jog_gain':
                        gain=float(cmd.get('gain',10))
                        if not 0.001 <= abs(gain) <= 20000: raise ValueError('Jog gain magnitude must be 0.001–20000')
                        with self.angle_lock: self.needle.jog_gain=gain
                        emit('log',message=f'Jog gain set to {gain:.3f}; centered CC22 velocity')
                    elif action=='coast_settings':
                        enabled=bool(cmd.get('enabled',True))
                        curve=float(cmd.get('curve',4.0))
                        strength=float(cmd.get('strength',1.0))
                        tail_start=float(cmd.get('tail_start',25.0))
                        tail_sharpness=float(cmd.get('tail_sharpness',7.0))
                        duration=float(cmd.get('duration',2.0))
                        threshold=float(cmd.get('threshold_degrees',180.0))
                        window=float(cmd.get('throw_window',0.10))
                        if not 1.0 <= curve <= 10.0: raise ValueError('Coast curve must be 1.0–10.0')
                        if not 10.0 <= tail_start <= 50.0: raise ValueError('Tail start must be 10–50%')
                        if not 0.0 <= tail_sharpness <= 12.0: raise ValueError('Tail sharpness must be 0–12')
                        if not 0.25 <= strength <= 4.0: raise ValueError('Coast strength must be 0.25–4.0')
                        if not 0.1 <= duration <= 10.0: raise ValueError('Coast duration must be 0.1–10.0 seconds')
                        if not 30 <= threshold <= 1080: raise ValueError('Minimum rotation must be 30–1080 degrees')
                        if not 0.1 <= window <= 2.0: raise ValueError('Throw window must be 0.1–2.0 seconds')
                        with self.angle_lock:
                            self.needle.coast_enabled=enabled
                            self.needle.coast_curve=curve
                            self.needle.coast_strength=strength
                            self.needle.coast_tail_start=tail_start
                            self.needle.coast_tail_sharpness=tail_sharpness
                            self.needle.coast_max_seconds=duration
                            self.needle.min_reverse_degrees=threshold
                            self.needle.throw_window_seconds=window
                        emit('log',message=f'Backspin coast enabled={enabled} curve={curve:.2f} strength={strength:.2f} tail_start={tail_start:.0f}% tail_sharpness={tail_sharpness:.1f} max_duration={duration:.2f}s min_rotation={threshold:.0f}deg window={window:.2f}s')
                    elif action=='time_display_mode':
                        mode=cmd.get('mode','elapsed')
                        if mode not in ('elapsed','played'): raise ValueError('Invalid time display mode')
                        self.time_display_mode=mode
                    elif action=='reset_played_time':
                        self.played_seconds=0.0
                    elif action=='quit': self.active=False; self.stop(); break
                    elif action=='clear_extra_decks':
                        self.extra_display = {d: (0.,0.,0.,0.) for d in (3,4)}
                        self.extra_sync = {d: False for d in (3,4)}
                        with self.angle_lock:
                            for d in (3,4):
                                self.needles[d].reset()
                                self.osc.decks[d] = type(self.osc.decks[d])()
                                self.needles[d].playing = False
                                self.reset_ax_transport(d)
                    elif action=='sync':
                        if deck in (3,4):
                            self.extra_sync[deck] = bool(cmd['enabled'])
                            continue
                        if deck == 1: self.sync1 = bool(cmd['enabled'])
                        else: self.sync_active = bool(cmd['enabled'])
                    elif action=='mirror_mode':
                        self.mirror_remaining[deck] = bool(cmd['remaining'])
                    elif action=='set':
                        deck=int(cmd.get('deck',2))
                        bpm=float(cmd['bpm']); pitch=float(cmd['pitch'])
                        elapsed=float(cmd['elapsed']); duration=float(cmd['duration'])
                        if 'mirror_remaining' in cmd: self.mirror_remaining[deck] = bool(cmd['mirror_remaining'])
                        if deck in (3,4):
                            self.extra_display[deck] = (bpm,pitch,elapsed,duration)
                            with self.angle_lock: self.needles[deck].pitch = pitch
                            continue
                        if deck == 1:
                            self.display1=(bpm,pitch,elapsed,duration)
                            with self.angle_lock: self.needles[1].pitch = pitch
                            continue
                        self.display_values=(bpm,pitch,elapsed,duration)
                        self.report=make_report(bpm,pitch,self.played_seconds if self.time_display_mode=='played' and duration != -1 else elapsed,duration,self.sync_active)
                        with self.angle_lock: self.needle.pitch = pitch
                        emit('values',deck=2,bpm=bpm,pitch=pitch,elapsed=elapsed,duration=duration)
                    elif action=='ports':
                        mi,mo=rtmidi.MidiIn(),rtmidi.MidiOut()
                        emit('ports',inputs=mi.get_ports(),outputs=mo.get_ports(),hid=len([d for d in hid.enumerate(VID,PID) if d.get('usage_page')==0xFFA0 and d.get('usage')==1]))
            except queue.Empty: pass
            except Exception as e: emit('error',message=str(e))
            while True:
                try: generation, st, note = self.pad_mode_events.get_nowait()
                except queue.Empty: break
                if (generation == self.pad_mode_generation and self.running and self.keepalive_enabled
                        and self.pad_mode_enabled and self.midi_out):
                    try:
                        previous = self.pad_mode_active.get(st)
                        others = self.pad_mode_values if previous is None else (previous,)
                        for other in others:
                            if other != note: self.midi_out.send_message([st, other, 0])
                        self.midi_out.send_message([st, note, self.pad_mode_values[note]])
                        self.pad_mode_active[st] = note
                        emit('log',message=f'Deck {st-0x90+1} pad mode confirmed: {note:02X}')
                    except Exception as e: emit('error',message=f'Pad mode feedback failed: {e}')
            now=time.monotonic()
            played_dt=min(max(now-self.last_played_tick,0),0.25)
            self.last_played_tick=now
            if self.running:
                with self.angle_lock:
                    if self.needle.playing:
                        self.played_seconds += played_dt
                    if self.needles[1].playing: self.played1 += played_dt
                    self.osc.drain()
                    now = time.monotonic()
                    for d, needle in self.needles.items():
                        state = self.osc.decks[d]
                        if (state.status(now) == 'live' and state.playing is not None
                            and now >= self.ax_states[d].ax_guard_until
                            and not self.cue_held_by_deck[d] and not self.hotcue_held_by_deck[d]
                            and not needle.touched):
                            needle.playing = state.playing
                        needle.position = self.osc.decks[d].angle
                    osc_status = tuple(self.osc.decks[d].status(time.monotonic()) for d in (1,2,3,4))
                    if osc_status != self.osc_last_status:
                        self.osc_last_status = osc_status
                        emit("log",message="OSC vinyl: " + ", ".join(f"D{d} {state}" for d,state in enumerate(osc_status,1)))
                    bpm,pitch,elapsed,duration=self.osc_display(2,self.display_values,now)
                    self.report=make_report(bpm,pitch,self.played_seconds if self.time_display_mode=='played' and duration != -1 else elapsed,duration,self.sync_active)
                    b1,p1,e1,d1 = self.osc_display(1,self.display1,now)
                    report1 = bytearray(make_report(b1,p1,self.played1 if self.time_display_mode=='played' and d1 != -1 else e1,d1,self.sync1,deck=1))
                    report1[19:21] = (round(self.needles[1].position)%3600).to_bytes(2,'little')
                    extra_reports = []
                    for d in (3,4):
                        r = bytearray(make_report(*self.osc_display(d,self.extra_display[d],now), self.extra_sync[d], deck=d))
                        r[19:21] = (round(self.needles[d].position)%3600).to_bytes(2,'little')
                        extra_reports.append(r)
                    position = round(self.needle.position) % 3600
                    jog_updates = self.needle.jog_updates
                    motion_state = "OSC " + self.osc.decks[2].status(now)
                    post_release = self.needle.post_release_count
                if now - self.last_needle_log >= 2:
                    self.last_needle_log = now
                    emit('needle',position=position,jog_updates=jog_updates,motion_state=motion_state,post_release=post_release,osc_velocity=round(self.osc.decks[2].velocity,3) if self.osc.decks[2].status(now)=="live" else 0.0,played_seconds=round(self.played_seconds,1),playing=self.needle.playing)
                if self.hid_enabled and now>=next_hid:
                    try:
                        report = bytearray(self.report)
                        report[19:21] = position.to_bytes(2, 'little')
                        written=self.device.write(b'\x00'+report)
                        if written != 65: raise RuntimeError(f'HID write returned {written}/65')
                        if self.device.write(b'\x00'+report1) != 65: raise RuntimeError('Deck 1 HID write failed')
                        for d,r in zip((3,4),extra_reports):
                            if self.device.write(b'\x00'+r) != 65: raise RuntimeError(f'Deck {d} HID write failed')
                    except Exception as e:
                        emit('error',message=f'HID failure: {e}')
                        self.stop()
                    next_hid=max(next_hid+self.interval,now+.001)
                if self.running and self.keepalive_enabled and now>=next_keepalive:
                    try: self.midi_out.send_message(list(KEEPALIVE))
                    except Exception as e:
                        emit('error',message=f'Keepalive failure: {e}')
                        self.stop()
                    next_keepalive=max(next_keepalive+.2,now+.001)
            time.sleep(.003)
        self.stop()


def reader(engine):
    for line in sys.stdin:
        try:
            cmd=json.loads(line)
            if not isinstance(cmd,dict): raise ValueError('Expected object')
            engine.commands.put(cmd)
        except Exception as e: emit('error',message=f'Bad command: {e}')
    engine.commands.put({'action':'quit'})

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--interval-ms',type=int,default=16)
    parser.add_argument('--self-test',action='store_true')
    args=parser.parse_args()
    if args.self_test:
        for bpm,pitch,elapsed,duration in [(125,0,0,204.5),(125,4,30,204.5),(125,-4,60,204.5)]:
            r=make_report(bpm,pitch,elapsed,duration)
            assert len(r)==64
            emit('test',bpm=bpm,pitch=pitch,hex=r[4:16].hex())
        return
    if args.interval_ms < 10: parser.error('interval must be at least 10ms')
    engine=Engine(args.interval_ms)
    threading.Thread(target=reader,args=(engine,),daemon=True).start()
    emit('status',running=False,message='Ready · press Start')
    engine.run()

if __name__=='__main__': main()
