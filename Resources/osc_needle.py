"""Passive djay 6 OSC receiver; independent of MIDI/HID transport."""
import math
import socket
import struct
import time
import re

ADDRESS = re.compile(r'/djay/turntable([1-4])/(.+)\Z')

def messages(data, depth=0):
    if depth > 8: raise ValueError('bundle nesting')
    if data.startswith(b'#bundle\0'):
        if len(data)<16: raise ValueError('bundle header')
        i=16
        while i<len(data):
            n=struct.unpack_from('>i',data,i)[0]; i+=4
            if n<=0 or i+n>len(data): raise ValueError('bundle size')
            yield from messages(data[i:i+n],depth+1); i+=n
        return
    def string(i):
        end=data.index(0,i); next_i=(end+4)&~3
        if next_i>len(data): raise ValueError('string padding')
        return data[i:end].decode('utf-8',errors='replace'),next_i
    addr,i=string(0)
    if not ADDRESS.fullmatch(addr): return
    tags,i=string(i)
    if not tags.startswith(','): raise ValueError('typetag')
    if len(tags)!=2: return
    tag=tags[1]
    if tag in 'ifdh': value=struct.unpack_from({'i':'>i','f':'>f','d':'>d','h':'>q'}[tag],data,i)[0]
    elif tag=='s': value,_=string(i)
    elif tag in 'TF': value=tag=='T'
    else: return
    yield addr,value

class Deck:
    def __init__(self):
        self.angle=0.; self.position=None; self.at=None; self.velocity=0.; self.title=None; self.loaded=None
        self.bpm=None; self.duration=None; self.playing=None
        self.display_position=None; self.display_at=None; self.boundary=False; self.zero_since=None
        self.loop=False; self.loop_in=None; self.loop_out=None; self.skip_until=0.; self.jumps=0; self.samples=0
    def reset(self, now=0., guard=0.):
        self.angle=0.; self.position=None; self.at=None; self.velocity=0.; self.skip_until=now+guard; self.boundary=False; self.zero_since=None
    def track_title(self, title, now, guard=0.):
        if title != self.title:
            if self.title is not None:
                self.bpm=None; self.duration=None; self.playing=None; self.display_position=None; self.display_at=None
            self.reset(now, guard); self.title=title
    def consume(self, key, val, now):
        if key=='song/title':
            self.track_title(val, now, .1)
        elif key=='song/loaded':
            if bool(val)!=self.loaded:
                if self.loaded is not None: self.reset(now, .1)
                self.loaded=bool(val)
                if not self.loaded: self.bpm=None; self.duration=None; self.playing=None; self.display_position=None; self.display_at=None
        elif key=='playback/playing': self.playing=bool(val)
        elif key in ('playback/bpm','song/duration') and isinstance(val,(int,float)) and math.isfinite(val) and val>0:
            if key=='playback/bpm': self.bpm=float(val)
            else: self.duration=float(val)
        elif key=='loop/active': self.loop=bool(val)
        elif key in ('loop/inTime','loop/outTime') and isinstance(val,(float,int)) and math.isfinite(val):
            if key.endswith('inTime'): self.loop_in=val
            else: self.loop_out=val
        elif key=='playback/time' and isinstance(val,(float,int)) and math.isfinite(val) :
            prev,at=self.position,self.at; self.position,self.at=val,now; self.samples+=1
            self.display_position,self.display_at=val,now
            if val == 0:
                if self.zero_since is None: self.zero_since=now
            else:
                self.zero_since=None
                if self.boundary:
                    self.boundary=False; self.velocity=0.; return
            if self.loaded is False or prev is None or at is None or now-at>0.5 or now<self.skip_until:
                self.velocity=0.; return
            delta=val-prev
            if self.loop and self.loop_in is not None and self.loop_out is not None:
                length=self.loop_out-self.loop_in
                if length>0 and delta < -length/2 and abs(prev-self.loop_out)<.15 and abs(val-self.loop_in)<.15:
                    delta+=length
            # Reject likely seeks; fast scratches can exceed this heuristic too.
            if abs(delta)>.35:
                self.jumps+=1; self.velocity=0.; return
            dt=now-at
            if dt>0.001: self.velocity=delta/dt
            self.angle=(self.angle+2000*delta)%3600
    def boundary_jog(self, displacement, now, touched):
        # Only use measured jog motion at a confirmed zero clamp; no coast simulation.
        if not touched or now < self.skip_until or self.loaded is False or self.display_at is None or now-self.display_at>.5:
            self.boundary=False; return
        if self.position != 0 or self.zero_since is None: return
        if not self.boundary and displacement < 0 and now-self.zero_since >= .025:
            self.boundary=True
        if self.boundary:
            self.angle=(self.angle+displacement)%3600
    def status(self,now):
        return 'waiting' if self.at is None else ('live' if now-self.at<=.5 else 'stale')

class Receiver:
    def __init__(self): self.decks={d:Deck() for d in range(1,5)}; self.sock=None
    def open(self):
        self.close(); s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
        try: s.bind(('127.0.0.1',10000)); s.setblocking(False)
        except OSError: s.close(); raise
        self.sock=s
    def close(self):
        if self.sock is not None: self.sock.close(); self.sock=None
    def drain(self):
        if self.sock is None: return
        for _ in range(256):
            try: data,_=self.sock.recvfrom(65535)
            except BlockingIOError: break
            now=time.monotonic()
            try:
                for addr,val in messages(data):
                    m=ADDRESS.fullmatch(addr); self.decks[int(m[1])].consume(m[2],val,now)
            except (ValueError,struct.error,OverflowError): continue
