import SwiftUI
import Foundation
import AppKit
import ApplicationServices

final class BridgeModel: ObservableObject {
    @Published var status = "Not started"
    @Published var running = false
    @Published var connected = false
    @Published var oscVelocity = "0.000"
    @Published var logs = "DDJ Bridge v1.1.2 — OSC Stability\n"
    @Published var pythonPath = UserDefaults.standard.string(forKey: "pythonPath") ?? (NSHomeDirectory() + "/Downloads/ddj_mac_operational_probe/.venv/bin/python") {
        didSet { UserDefaults.standard.set(pythonPath, forKey: "pythonPath") }
    }
    @Published var bpm = "0.0"
    @Published var pitch = "0.00"
    @Published var elapsed = "0"
    @Published var duration = "0.0"
    @Published var midiCount = 0
    @Published var lastMIDI = "—"
    @Published var autoClock = false
    @Published var axEnabled = false
    @Published var axStatus = "Not monitoring"
    @Published var axDeck1 = "—"
    @Published var axDeck2 = "—"
    private let axReader = DjayBPMReader()
    private let axReader1 = DjayBPMReader(deck: 1)
    private let axReader3 = DjayBPMReader(deck: 3)
    private let axQueue3 = DispatchQueue(label: "ddjbridge.ax.deck3", qos: .userInitiated)
    private let axDiscoveryQueue3 = DispatchQueue(label: "ddjbridge.ax.discovery3", qos: .utility)
    private var axBusy3 = false, axDiscoveryBusy3 = false
    private var bpm3 = "0.0", pitch3 = "0.00", elapsed3 = "0", duration3 = "-1"
    private var deck3SyncActive = false
    private var lastDeck3Title: String?
    private let axReader4 = DjayBPMReader(deck: 4)
    private let axQueue4 = DispatchQueue(label: "ddjbridge.ax.deck4", qos: .userInitiated)
    private let axDiscoveryQueue4 = DispatchQueue(label: "ddjbridge.ax.discovery4", qos: .utility)
    private var axBusy4 = false, axDiscoveryBusy4 = false
    private var bpm4 = "0.0", pitch4 = "0.00", elapsed4 = "0", duration4 = "-1"
    private var deck4SyncActive = false
    private var lastDeck4Title: String?
    private let axQueue1 = DispatchQueue(label: "ddjbridge.ax.deck1", qos: .userInitiated)
    private let axDiscoveryQueue1 = DispatchQueue(label: "ddjbridge.ax.discovery1", qos: .utility)
    private var axBusy1 = false
    private var axDiscoveryBusy1 = false
    private var firstDeck1BPMFound = false
    private var bpm1 = "0.0", pitch1 = "0.00", elapsed1 = "0", duration1 = "0.0"
    private var deck1SyncActive = false
    private var lastDeck1Title: String?
    private var pendingDeck1Title: String?
    private var pendingDeck1At = Date.distantPast
    private var deck1TimingInitialized = false
    @Published var axTimeStatus = "Waiting for time elements"
    @Published var tempoAXStatus = "Searching for tempo sliders"
    @Published var useAXTempoPitch = true
    @Published var originalBPM = ""
    @Published var useCalculatedPitch = false
    private let axQueue = DispatchQueue(label: "ddjbridge.ax.fast", qos: .userInitiated)
    private let axDiscoveryQueue = DispatchQueue(label: "ddjbridge.ax.discovery", qos: .utility)
    private var axDiscoveryTimer: Timer?
    private var axLayoutTimer: Timer?
    private let axLayoutQueue = DispatchQueue(label: "ddjbridge.ax.layout", qos: .utility)
    private var axLayoutBusy = false
    private var activeLayout = 0
    private var pendingLayout: Int?
    private var axDiscoveryBusy = false
    private var deck2SyncActive = false
    private var firstDeck2BPMFound = false
    private var lastBPMRetry = Date.distantPast
    private var axTimer: Timer?
    private var axBusy = false
    private var axGeneration = 0
    @Published var needlePosition = "0"
    @Published var jogUpdates = 0
    @Published var jogGain = "280.0"
    @Published var coastEnabled = true
    @Published var coastCurve = "1.5"
    @Published var deck1CoastCurve = "1.5"
    @Published var deck1TailSharpness = "11.5"
    @Published var coastStrength = "1.0"
    @Published var coastTailStart = "25"
    @Published var coastTailSharpness = "11.5"
    @Published var coastDuration = "1.5"
    @Published var backspinThreshold = "30"
    @Published var throwWindow = "0.10"
    @Published var motionState = "idle"
    @Published var postReleaseCount = 0
    @Published var timeDisplayMode = "elapsed"
    @Published var playedSeconds = "0.0"
    @Published var playing = false
    @Published var keepaliveEnabled = true
    @Published var padModeEnabled = true
    @Published var hidEnabled = true
    private var process: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private var buffer = Data()
    private var timer: Timer?
    private var elapsedClock = 0.0
    private var lastDeck2Title: String?
    private var pendingDeck2Title: String?
    private var pendingDeck2At = Date.distantPast
    private var deck2TimingInitialized = false
    private var deck2Layout = 0, deck1Layout = 0
    init() {
        deck1CoastCurve = UserDefaults.standard.string(forKey:"deck1CoastCurve") ?? "1.5"
        deck1TailSharpness = UserDefaults.standard.string(forKey:"deck1TailSharpness") ?? "11.5"
    }

    private func append(_ message: String) {
        logs += message + "\n"
        if logs.count > 16000 { logs = String(logs.suffix(12000)) }
    }

    func setAX(_ enabled: Bool) {
        axEnabled = enabled
        axGeneration += 1
        axTimer?.invalidate(); axTimer = nil
        axDiscoveryTimer?.invalidate(); axDiscoveryTimer = nil
        axLayoutTimer?.invalidate(); axLayoutTimer = nil
        axLayoutBusy = false; activeLayout = 0; pendingLayout = nil
        axBusy = false; axBusy1 = false; axDiscoveryBusy = false; axDiscoveryBusy1 = false
        axBusy3 = false; axBusy4 = false; axDiscoveryBusy3 = false; axDiscoveryBusy4 = false
        if !enabled {
            lastDeck3Title = nil; lastDeck4Title = nil; deck3SyncActive = false; deck4SyncActive = false
            bpm3 = "0.0"; bpm4 = "0.0"; pitch3 = "0.00"; pitch4 = "0.00"; elapsed3 = "0"; elapsed4 = "0"
        }
        if !enabled { deck1SyncActive = false; lastDeck1Title = nil; pendingDeck1Title = nil; deck1TimingInitialized = false }
        if !enabled { axStatus = "Disabled"; deck2SyncActive = false
        lastDeck2Title = nil; pendingDeck2Title = nil; deck2TimingInitialized = false; return }
        guard AXIsProcessTrusted() else {
            axStatus = "Accessibility permission required"
            // Prompts macOS to open Accessibility settings for this app.
            let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
            axEnabled = false
            return
        }
        firstDeck2BPMFound = false; firstDeck1BPMFound = false
        deck1Layout = 0; deck2Layout = 0
        lastBPMRetry = .distantPast
        axStatus = "Looking for djay Pro…"
        axTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.pendingLayout != nil { self.applyPendingLayout(); return }
            guard self.activeLayout != 0 else { return }
            self.pollAX(); self.pollAX1()
            if self.activeLayout == 4 { self.pollAX3(); self.pollAX4() }
            guard (!self.firstDeck2BPMFound || !self.firstDeck1BPMFound),
                  Date().timeIntervalSince(self.lastBPMRetry) >= 0.5 else { return }
            self.lastBPMRetry = Date()
            if !self.firstDeck2BPMFound { self.discoverAX() }
            if !self.firstDeck1BPMFound { self.discoverAX1() }
        }
        axDiscoveryTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            guard let self, self.pendingLayout == nil, self.activeLayout != 0 else { return }
            self.discoverAX(); self.discoverAX1()
            if self.activeLayout == 4 { self.discoverAX3(); self.discoverAX4() }
        }
        axLayoutTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.checkLayout()
        }
        checkLayout()
    }

    private func checkLayout() {
        guard axEnabled, !axLayoutBusy, pendingLayout == nil else { return }
        axLayoutBusy = true
        let generation = axGeneration
        axLayoutQueue.async { [weak self] in
            let detected = DjayBPMReader.detectLayout()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.axGeneration == generation, self.axEnabled else { return }
                self.axLayoutBusy = false
                guard detected != 0, detected != self.activeLayout else { return }
                self.pendingLayout = detected
                self.applyPendingLayout()
            }
        }
    }

    private func applyPendingLayout() {
        guard let next = pendingLayout,
              !axBusy, !axBusy1, !axBusy3, !axBusy4,
              !axDiscoveryBusy, !axDiscoveryBusy1, !axDiscoveryBusy3, !axDiscoveryBusy4 else { return }
        for reader in [axReader, axReader1, axReader3, axReader4] { reader.resetLayout(next) }
        activeLayout = next; pendingLayout = nil
        firstDeck1BPMFound = false; firstDeck2BPMFound = false
        lastBPMRetry = Date()
        append("AX layout: \(next) decks; caches rebuilt")
        discoverAX(); discoverAX1()
        if next == 4 { discoverAX3(); discoverAX4() }
    }

    private func discoverAX() {
        guard axEnabled, pendingLayout == nil, activeLayout != 0, !axDiscoveryBusy else { return }
        axDiscoveryBusy = true
        let generation = axGeneration
        axDiscoveryQueue.async { [weak self] in
            guard let self else { return }
            self.axReader.discover()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.axGeneration == generation else { return }
                self.axDiscoveryBusy = false
            }
        }
    }

    private func pollAX() {
        guard axEnabled, !axBusy else { return }
        axBusy = true
        let generation = axGeneration
        axQueue.async { [weak self] in
            guard let self else { return }
            let snapshot = self.axReader.readCached()
            let values = snapshot.bpm
            DispatchQueue.main.async { [weak self] in
                guard let self, self.axGeneration == generation, self.axEnabled else { return }
                self.axBusy = false
                guard self.pendingLayout == nil else { return }
                self.axDeck1 = values[1].map { String(format:"%.2f",$0) } ?? "—"
                self.axDeck2 = values[2].map { String(format:"%.2f",$0) } ?? "—"
                self.axStatus = values.isEmpty ? "Searching for BPM elements" : "Reading djay Pro BPM"
                self.axTimeStatus = snapshot.timeStatus
                self.tempoAXStatus = snapshot.tempoStatus
                if snapshot.layout != 0 && snapshot.layout != self.deck2Layout {
                    self.deck2Layout = snapshot.layout
                    if snapshot.layout != 4 {
                        self.send(["action":"clear_extra_decks"])
                        self.lastDeck3Title = nil; self.lastDeck4Title = nil
                        self.deck3SyncActive = false; self.deck4SyncActive = false
                        self.bpm3 = "0.0"; self.bpm4 = "0.0"; self.pitch3 = "0.00"; self.pitch4 = "0.00"; self.elapsed3 = "0"; self.elapsed4 = "0"
                    }
                    self.deck2TimingInitialized = false
                    self.pendingDeck2Title = self.lastDeck2Title
                    self.pendingDeck2At = Date()
                    self.send(["action":"ax_transport_reset", "deck":2])
                    self.append("Deck 2: djay Pro layout detected: \(snapshot.layout) decks")
                }
                if let title = snapshot.title, !title.isEmpty {
                    if title != self.lastDeck2Title {
                        self.lastDeck2Title = title
                        self.pendingDeck2Title = title
                        self.pendingDeck2At = Date()
                        self.deck2TimingInitialized = false
                        // Reset internal rotation/coast state, not merely the rendered HID position.
                        self.send(["action":"track_reset", "deck":2, "title":title])
                        self.append("Deck 2 track changed: \(title); needle reset to 12 o’clock")
                    }
                }
                if snapshot.layout == 4 {
                    if let t = snapshot.mirrorTime {
                        if let signed = snapshot.transportTime { self.send(["action":"mirror_mode", "deck":2, "remaining":signed.sign == .minus]) }
                       
                        self.elapsed = String(format:"%.0f", abs(t))
                        self.duration = "-1"
                        self.deck2TimingInitialized = true
                    }
                } else {
                if let title = self.pendingDeck2Title, title == snapshot.title,
                   let e = snapshot.elapsed, let r = snapshot.remaining,
                   e.isFinite, r.isFinite, e >= 0, r >= 0,
                   (e <= 10 || Date().timeIntervalSince(self.pendingDeck2At) > 0.3) {
                    self.elapsed = String(format:"%.0f", e)
                    self.duration = String(format:"%.0f", e + r)
                    self.pendingDeck2Title = nil
                    self.deck2TimingInitialized = true
                    self.append(String(format:"Deck 2 timing snapshot: elapsed %.0fs, remaining %.0fs, total %.0fs", e, r, e + r))
                }
                if self.deck2TimingInitialized {
                    if let e = snapshot.elapsed { self.elapsed = String(format:"%.0f", e) }
                    // The controller computes remaining time from duration minus elapsed.
                    // Keep duration fixed until the next title change; never feed live remaining here.
                }
                }
                if let b = values[2], b.isFinite, (31...254).contains(b) {
                    self.firstDeck2BPMFound = true
                    self.bpm = String(format:"%.2f", b)
                    if self.useCalculatedPitch, let original = Double(self.originalBPM), original > 0 {
                        self.pitch = String(format:"%.2f", (b / original - 1) * 100)
                    }
                }
                if self.useAXTempoPitch, let pitch = snapshot.tempoPitchPercent {
                    self.pitch = String(format:"%.2f",pitch)
                }
                let syncChanged = snapshot.syncActive.map { $0 != self.deck2SyncActive } ?? false
                if let sync = snapshot.syncActive { self.deck2SyncActive = sync }
                if self.running && syncChanged {
                    self.send(["action":"sync", "enabled":self.deck2SyncActive])
                    self.append("Deck 2 SYNC: \(self.deck2SyncActive ? "ON" : "OFF")")
                }
                if self.running && (self.deck2TimingInitialized || snapshot.layout == 4) {
                    self.sendValues()
                    if let active = snapshot.playButtonActive, let elapsed = snapshot.transportTime {
                        self.send(["action":"ax_transport", "active":active, "elapsed":elapsed])
                    } else { self.send(["action":"ax_transport_reset"]) }
                }
            }
        }
    }

    private func discoverAX1() {
        guard axEnabled, pendingLayout == nil, activeLayout != 0, !axDiscoveryBusy1 else { return }
        axDiscoveryBusy1 = true
        let generation = axGeneration
        axDiscoveryQueue1.async { [weak self] in
            guard let self else { return }
            self.axReader1.discover()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.axGeneration == generation else { return }
                self.axDiscoveryBusy1 = false
            }
        }
    }

    private func pollAX1() {
        guard axEnabled, !axBusy1 else { return }
        axBusy1 = true
        let generation = axGeneration
        axQueue1.async { [weak self] in
            guard let self else { return }
            let snapshot = self.axReader1.readCached()
            let values = snapshot.bpm
            DispatchQueue.main.async { [weak self] in
                guard let self, self.axGeneration == generation, self.axEnabled else { return }
                self.axBusy1 = false
                guard self.pendingLayout == nil else { return }
                if snapshot.layout != 0 && snapshot.layout != self.deck1Layout {
                    self.deck1Layout = snapshot.layout
                    self.deck1TimingInitialized = false
                    self.pendingDeck1Title = self.lastDeck1Title
                    self.pendingDeck1At = Date()
                    self.send(["action":"ax_transport_reset", "deck":1])
                    self.append("Deck 1: djay Pro layout detected: \(snapshot.layout) decks")
                }
                if let title = snapshot.title, !title.isEmpty {
                    if title != self.lastDeck1Title {
                        self.lastDeck1Title = title
                        self.pendingDeck1Title = title
                        self.pendingDeck1At = Date()
                        self.deck1TimingInitialized = false
                        // Reset internal rotation/coast state, not merely the rendered HID position.
                        self.send(["action":"track_reset", "deck":1, "title":title])
                        self.append("Deck 1 track changed: \(title); needle reset to 12 o’clock")
                    }
                }
                if snapshot.layout == 4 {
                    if let t = snapshot.mirrorTime {
                        if let signed = snapshot.transportTime { self.send(["action":"mirror_mode", "deck":1, "remaining":signed.sign == .minus]) }
                       
                        self.elapsed1 = String(format:"%.0f", abs(t))
                        self.duration1 = "-1"
                        self.deck1TimingInitialized = true
                    }
                } else {
                if let title = self.pendingDeck1Title, title == snapshot.title,
                   let e = snapshot.elapsed, let r = snapshot.remaining,
                   e.isFinite, r.isFinite, e >= 0, r >= 0,
                   (e <= 10 || Date().timeIntervalSince(self.pendingDeck1At) > 0.3) {
                    self.elapsed1 = String(format:"%.0f", e)
                    self.duration1 = String(format:"%.0f", e + r)
                    self.pendingDeck1Title = nil
                    self.deck1TimingInitialized = true
                    self.append(String(format:"Deck 1 timing snapshot: elapsed %.0fs, remaining %.0fs, total %.0fs", e, r, e + r))
                }
                if self.deck1TimingInitialized {
                    if let e = snapshot.elapsed { self.elapsed1 = String(format:"%.0f", e) }
                    // The controller computes remaining time from duration minus elapsed.
                    // Keep duration fixed until the next title change; never feed live remaining here.
                }
                }
                if let b = values[1], b.isFinite, (31...254).contains(b) {
                    self.firstDeck1BPMFound = true
                    self.bpm1 = String(format:"%.2f", b)
                }
                if let pitch = snapshot.tempoPitchPercent {
                    self.pitch1 = String(format:"%.2f",pitch)
                }
                let syncChanged = snapshot.syncActive.map { $0 != self.deck1SyncActive } ?? false
                if let sync = snapshot.syncActive { self.deck1SyncActive = sync }
                if self.running && syncChanged {
                    self.send(["action":"sync", "deck":1, "enabled":self.deck1SyncActive])
                    self.append("Deck 1 SYNC: \(self.deck1SyncActive ? "ON" : "OFF")")
                }
                if self.running && (self.deck1TimingInitialized || snapshot.layout == 4) {
                    self.send(["action":"set", "deck":1, "bpm":Double(self.bpm1) ?? 0, "pitch":Double(self.pitch1) ?? 0, "elapsed":Double(self.elapsed1) ?? 0, "duration":Double(self.duration1) ?? 0])
                    if let active = snapshot.playButtonActive, let elapsed = snapshot.transportTime {
                        self.send(["action":"ax_transport", "deck":1, "active":active, "elapsed":elapsed])
                    } else { self.send(["action":"ax_transport_reset", "deck":1]) }
                }
            }
        }
    }

    private func discoverAX3() {
        guard axEnabled, pendingLayout == nil, activeLayout == 4, !axDiscoveryBusy3 else { return }
        axDiscoveryBusy3 = true
        let generation = axGeneration
        axDiscoveryQueue3.async { [weak self] in
            guard let self else { return }
            self.axReader3.discover()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.axGeneration == generation else { return }
                self.axDiscoveryBusy3 = false
            }
        }
    }

    private func pollAX3() {
        guard axEnabled, pendingLayout == nil, activeLayout == 4, !axBusy3 else { return }
        axBusy3 = true
        let generation = axGeneration
        axQueue3.async { [weak self] in
            guard let self else { return }
            let snapshot = self.axReader3.readCached()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.axGeneration == generation, self.axEnabled else { return }
                self.axBusy3 = false
                guard self.pendingLayout == nil else { return }
                guard self.deck2Layout == 4, snapshot.layout == 4, self.running else { return }
                if let title = snapshot.title, !title.isEmpty, title != self.lastDeck3Title {
                    self.lastDeck3Title = title
                    self.send(["action":"track_reset", "deck":3, "title":title])
                    self.append("Deck 3 track changed: \(title)")
                }
                if let b = snapshot.bpm[3], b.isFinite, (31...254).contains(b) { self.bpm3 = String(format:"%.2f", b) }
                if let p = snapshot.tempoPitchPercent { self.pitch3 = String(format:"%.2f", p) }
                if let t = snapshot.mirrorTime {
                        if let signed = snapshot.transportTime { self.send(["action":"mirror_mode", "deck":3, "remaining":signed.sign == .minus]) }
                        self.elapsed3 = String(format:"%.0f", abs(t)) }
                if let sync = snapshot.syncActive, sync != self.deck3SyncActive {
                    self.deck3SyncActive = sync
                    self.send(["action":"sync", "deck":3, "enabled":sync])
                }
                self.send(["action":"set", "deck":3, "bpm":Double(self.bpm3) ?? 0, "pitch":Double(self.pitch3) ?? 0, "elapsed":Double(self.elapsed3) ?? 0, "duration":-1])
                if let active = snapshot.playButtonActive, let elapsed = snapshot.transportTime {
                    self.send(["action":"ax_transport", "deck":3, "active":active, "elapsed":elapsed])
                } else { self.send(["action":"ax_transport_reset", "deck":3]) }
            }
        }
    }

    private func discoverAX4() {
        guard axEnabled, pendingLayout == nil, activeLayout == 4, !axDiscoveryBusy4 else { return }
        axDiscoveryBusy4 = true
        let generation = axGeneration
        axDiscoveryQueue4.async { [weak self] in
            guard let self else { return }
            self.axReader4.discover()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.axGeneration == generation else { return }
                self.axDiscoveryBusy4 = false
            }
        }
    }

    private func pollAX4() {
        guard axEnabled, pendingLayout == nil, activeLayout == 4, !axBusy4 else { return }
        axBusy4 = true
        let generation = axGeneration
        axQueue4.async { [weak self] in
            guard let self else { return }
            let snapshot = self.axReader4.readCached()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.axGeneration == generation, self.axEnabled else { return }
                self.axBusy4 = false
                guard self.pendingLayout == nil else { return }
                guard self.deck2Layout == 4, snapshot.layout == 4, self.running else { return }
                if let title = snapshot.title, !title.isEmpty, title != self.lastDeck4Title {
                    self.lastDeck4Title = title
                    self.send(["action":"track_reset", "deck":4, "title":title])
                    self.append("Deck 4 track changed: \(title)")
                }
                if let b = snapshot.bpm[4], b.isFinite, (31...254).contains(b) { self.bpm4 = String(format:"%.2f", b) }
                if let p = snapshot.tempoPitchPercent { self.pitch4 = String(format:"%.2f", p) }
                if let t = snapshot.mirrorTime {
                        if let signed = snapshot.transportTime { self.send(["action":"mirror_mode", "deck":4, "remaining":signed.sign == .minus]) }
                        self.elapsed4 = String(format:"%.0f", abs(t)) }
                if let sync = snapshot.syncActive, sync != self.deck4SyncActive {
                    self.deck4SyncActive = sync
                    self.send(["action":"sync", "deck":4, "enabled":sync])
                }
                self.send(["action":"set", "deck":4, "bpm":Double(self.bpm4) ?? 0, "pitch":Double(self.pitch4) ?? 0, "elapsed":Double(self.elapsed4) ?? 0, "duration":-1])
                if let active = snapshot.playButtonActive, let elapsed = snapshot.transportTime {
                    self.send(["action":"ax_transport", "deck":4, "active":active, "elapsed":elapsed])
                } else { self.send(["action":"ax_transport_reset", "deck":4]) }
            }
        }
    }

    func launch() {
        guard !connected else { return }
        // Distribution builds contain a frozen Python worker with its interpreter,
        // hidapi and python-rtmidi packaged together. Prefer it unconditionally so
        // that an obsolete Python path saved on the development Mac cannot interfere.
        let bundledWorker = Bundle.main.resourceURL?.appendingPathComponent("BundledWorker/ddj-bridge-worker")
        let hasBundledWorker = bundledWorker.map { FileManager.default.isExecutableFile(atPath: $0.path) } ?? false
        if !hasBundledWorker && !FileManager.default.isExecutableFile(atPath: pythonPath) {
            status = "Python environment missing"
            append("ERROR: Bundled worker unavailable and Python not found: \(pythonPath)")
            return
        }
        let proc = Process()
        if hasBundledWorker {
            proc.executableURL = bundledWorker
            proc.arguments = ["--interval-ms", "16"]
        } else {
            guard let script = Bundle.main.path(forResource: "ddj_bridge_worker", ofType: "py") else {
                status = "Worker missing"
                append("ERROR: Embedded worker not found")
                return
            }
            proc.executableURL = URL(fileURLWithPath: pythonPath)
            proc.arguments = ["-u", script, "--interval-ms", "16"]
        }
        let inPipe = Pipe(), outPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = outPipe
        do { try proc.run() }
        catch { append("ERROR launching worker: \(error)"); status = "Launch failed"; return }
        process = proc
        input = inPipe.fileHandleForWriting
        output = outPipe.fileHandleForReading
        connected = true
        status = "Worker launched"
        append("Worker started (PID \(proc.processIdentifier))")
        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { return }
            DispatchQueue.main.async { self?.receive(data) }
        }
        proc.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                self?.connected = false
                self?.running = false
                self?.stopClock()
                self?.setAX(false)
                self?.status = "Worker exited"
                self?.append("Worker process exited")
            }
        }
        send(["action":"ports"])
    }

    private func receive(_ data: Data) {
        buffer.append(data)
        while let end = buffer.firstIndex(of: 10) {
            let lineData = buffer.subdata(in: 0..<end)
            buffer.removeSubrange(0...end)
            guard let line = String(data: lineData, encoding: .utf8) else { continue }
            guard let obj = (try? JSONSerialization.jsonObject(with: lineData)) as? [String:Any],
                  let event = obj["event"] as? String else { append(line); continue }
            switch event {
            case "status":
                running = obj["running"] as? Bool ?? false
                status = obj["message"] as? String ?? "Unknown"
                append("STATUS: \(status)")
                if running && !axEnabled { setAX(true) }
            case "midi":
                midiCount = obj["count"] as? Int ?? midiCount
                lastMIDI = obj["data"] as? String ?? "—"
            case "error": append("ERROR: \(obj["message"] ?? "unknown")")
            case "log": append("INFO: \(obj["message"] ?? "")")
            case "ports":
                append("MIDI inputs: \(obj["inputs"] ?? "[]")")
                append("MIDI outputs: \(obj["outputs"] ?? "[]")")
                append("Matching HID interfaces: \(obj["hid"] ?? "?")")
            case "diagnostic":
                if let v = obj["keepalive"] as? Bool { keepaliveEnabled = v }
                if let v = obj["hid"] as? Bool { hidEnabled = v }
                append("DIAGNOSTIC: \(obj["message"] ?? "")")
            case "needle":
                if let deck = obj["deck"] as? Int, deck != 2 { break }
                if let v = obj["osc_velocity"] as? Double { oscVelocity = String(format: "%.3f", v) }
                if let pos = obj["position"] as? Int { needlePosition = String(pos) }
                if let count = obj["jog_updates"] as? Int { jogUpdates = count }
                if let state = obj["motion_state"] as? String { motionState = state }
                if let count = obj["post_release"] as? Int { postReleaseCount = count }
                if let seconds = obj["played_seconds"] as? Double { playedSeconds = String(format:"%.1f",seconds) }
                if let state = obj["playing"] as? Bool { playing = state }
                if let message = obj["message"] as? String { append("NEEDLE: \(message)") }
            case "values": append("Sent Deck 2: BPM \(obj["bpm"] ?? "?") pitch \(obj["pitch"] ?? "?") elapsed \(obj["elapsed"] ?? "?")")
            default: append(line)
            }
        }
    }

    private func send(_ obj: [String:Any]) {
        guard let handle = input,
              let data = try? JSONSerialization.data(withJSONObject: obj),
              let nl = "\n".data(using: .utf8) else { return }
        do { try handle.write(contentsOf: data + nl) }
        catch { append("ERROR sending command: \(error)") }
    }
    func resetNeedle() { send(["action":"needle_reset"]) }
    func applyCoastSettings() {
        if let curve = Double(coastCurve),
           let duration = Double(coastDuration),
           let strength = Double(coastStrength),
           let tailStart = Double(coastTailStart),
           let tailSharpness = Double(coastTailSharpness),
           let threshold = Double(backspinThreshold),
           let window = Double(throwWindow) {
            send(["action":"coast_settings", "enabled":coastEnabled, "curve":curve,
                  "duration":duration, "strength":strength, "tail_start":tailStart, "tail_sharpness":tailSharpness, "threshold_degrees":threshold, "throw_window":window])
        }
    }
    func applyJogGain() { if let gain = Double(jogGain) { send(["action":"jog_gain", "gain":gain]) } }
    func setPlaying(_ value: Bool) { playing = value; send(["action":"needle_playing", "playing":value]) }
    func setTimeDisplayMode(_ mode: String) {
        timeDisplayMode = mode
        send(["action":"time_display_mode", "mode":mode])
    }
    func start() {
        if !connected { launch() }
        guard connected else { return }
        // The worker sends the zeroed startup HID report first. Begin AX only
        // after the worker confirms successful initialization.
        setAX(false)
        bpm1 = "0.0"; pitch1 = "0.00"; elapsed1 = "0"; duration1 = "0.0"
        bpm = "0.0"; pitch = "0.00"; elapsed = "0"; duration = "0.0"
        deck2SyncActive = false
        lastDeck2Title = nil; pendingDeck2Title = nil; deck2TimingInitialized = false
        send(["action":"pad_mode_compat", "enabled":padModeEnabled])
        send(["action":"start"])
    }
    func stop() { stopClock(); setAX(false); send(["action":"stop"]) }
    func setPadMode(_ enabled: Bool) { padModeEnabled = enabled; send(["action":"pad_mode_compat", "enabled":enabled]) }
    func setKeepalive(_ enabled: Bool) { keepaliveEnabled = enabled; send(["action":"keepalive", "enabled":enabled]) }
    func setHID(_ enabled: Bool) { hidEnabled = enabled; send(["action":"hid", "enabled":enabled]) }
    func sendValues() {
        guard let b=Double(bpm), let p=Double(pitch), let e=Double(elapsed), let d=Double(duration) else {
            append("ERROR: Invalid numeric input"); return
        }
        send(["action":"set", "deck":2, "bpm":b, "pitch":p, "elapsed":e, "duration":d])
    }
    func preset(_ p: Double, _ e: Double) {
        bpm = "125.0"; pitch = String(format:"%.2f",p)
        elapsed = String(format:"%.1f",e); duration = "204.5"
        sendValues()
    }
    func setClock(_ enabled: Bool) {
        autoClock = enabled
        stopClock()
        if enabled {
            elapsedClock = Double(elapsed) ?? 0
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                self.elapsedClock = min(Double(self.duration) ?? 204.5, self.elapsedClock + 0.1)
                self.elapsed = String(format:"%.1f", self.elapsedClock)
                self.sendValues()
            }
        }
    }
    private func stopClock() { timer?.invalidate(); timer = nil; autoClock = false }
    func shutdown() {
        stopClock()
        setAX(false)
        send(["action":"quit"])
        output?.readabilityHandler = nil
        if let proc=process, proc.isRunning { proc.terminate() }
    }
}

struct ContentView: View {
    @ObservedObject var model: BridgeModel
    var body: some View {
        ScrollView {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                VStack(alignment:.leading,spacing:4) {
                    Text("DDJ Bridge").font(.system(size:28,weight:.bold))
                    Text("DDJ-1000SRT · macOS · v1.1.2 OSC").foregroundColor(.secondary)
                }
                Spacer()
                Circle().fill(model.running ? Color.green : Color.gray).frame(width:10,height:10)
                Text(model.status).font(.callout)
            }
            Divider()
            VStack(alignment:.leading,spacing:6) {
                Text("Python environment (source builds only)").font(.headline)
                TextField("Path to Python 3 with hidapi + python-rtmidi",text:$model.pythonPath)
                    .textFieldStyle(.roundedBorder)
                Text("Release builds use the bundled worker automatically; this path is ignored. Source builds use a Python environment.")
                    .font(.caption).foregroundColor(.secondary)
            }
            HStack(spacing:12) {
                Button("Launch Worker") { model.launch() }.disabled(model.connected)
                Button("Start Controller") { model.start() }.disabled(model.running)
                    .buttonStyle(.borderedProminent)
                Button("Stop") { model.stop() }.disabled(!model.running)
            }
            TabView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("All four deck jog displays read BPM, pitch and track clocks automatically from djay Pro after Start Controller.")
                        .font(.callout).foregroundColor(.secondary)
                    HStack {
                        Text("AX: \(model.axStatus)")
                        Spacer()
                        Text("Tempo: \(model.tempoAXStatus)")
                    }.font(.caption)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .tabItem { Text("Controller") }
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
            GroupBox("Vinyl indicator · Deck 2 (legacy tuning inactive in OSC build)") {
                VStack(alignment:.leading,spacing:10) {
                    HStack {
                        Button("Reset to 12 o’clock") { model.resetNeedle() }
                        Toggle("Playing (manual override)",isOn:Binding(get:{model.playing},set:{model.setPlaying($0)}))
                        Spacer()
                        Text("HID: \(model.needlePosition) / 3599")
                        Text("Jog CC22: \(model.jogUpdates)")
                        Text("State: \(model.motionState)")
                        Text("OSC rate: \(model.oscVelocity)x")
                        Text("After release: \(model.postReleaseCount)")
                    }
                    HStack {
                        Text("Scratch gain:")
                        TextField("280.0",text:$model.jogGain).frame(width:75)
                        Button("Apply gain") { model.applyJogGain() }
                        Text("Negative reverses direction").font(.caption).foregroundColor(.secondary)
                    }
                    HStack {
                        Toggle("Estimate coast",isOn:$model.coastEnabled).toggleStyle(.checkbox)
                        Text("Coast curve (1–10):")
                        TextField("4.0",text:$model.coastCurve).frame(width:55)
                        Text("Max duration (s):")
                        TextField("1.5",text:$model.coastDuration).frame(width:55)
                    }
                    HStack {
                        Text("Coast strength (0.25–4×):")
                        TextField("1.0", text: $model.coastStrength).frame(width:55)
                        Text("Estimated motion only").font(.caption).foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Tail starts (% speed):")
                        TextField("25", text: $model.coastTailStart).frame(width:55)
                        Text("Tail sharpness (0–12):")
                        TextField("7.0", text: $model.coastTailSharpness).frame(width:55)
                    }
                    HStack {
                        Text("Tail sharpness")
                        Slider(value: Binding(get: { Double(model.coastTailSharpness) ?? 7.0 },
                                              set: { model.coastTailSharpness = String(format: "%.1f", $0) }),
                               in: 0.0...12.0, step: 0.5)
                        Text(model.coastTailSharpness).frame(width:40)
                    }
                    HStack {
                        Text("Curve")
                        Slider(value: Binding(get: { Double(model.coastCurve) ?? 4.0 },
                                              set: { model.coastCurve = String(format: "%.1f", $0) }),
                               in: 1.0...10.0, step: 0.5)
                        Text(model.coastCurve).frame(width:40)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Coast speed profile with exponential tail (25%, 50%, 75% of duration)")
                            .font(.caption).foregroundColor(.secondary)
                        if let curve = Double(model.coastCurve), curve > 0,
                           let tailStart = Double(model.coastTailStart),
                           let sharpness = Double(model.coastTailSharpness) {
                            ForEach([0.25, 0.50, 0.75], id: \.self) { fraction in
                                HStack(spacing: 6) {
                                    Text("\(Int(fraction * 100))% ").font(.caption.monospacedDigit()).frame(width: 38)
                                    GeometryReader { geometry in
                                        RoundedRectangle(cornerRadius: 3).fill(Color.accentColor.opacity(0.18))
                                            .overlay(alignment: .leading) {
                                                RoundedRectangle(cornerRadius: 3).fill(Color.accentColor)
                                                    .frame(width: max(0, geometry.size.width * (pow(1.0 - fraction, curve) * exp(-sharpness * max(0.0, (fraction - (1.0 - pow(max(0.01, min(tailStart / 100.0, 0.99)), 1.0 / curve))) / max(pow(max(0.01, min(tailStart / 100.0, 0.99)), 1.0 / curve), 0.000001))))))
                                            }
                                    }.frame(height: 7)
                                    Text("\(Int((pow(1.0 - fraction, curve) * exp(-sharpness * max(0.0, (fraction - (1.0 - pow(max(0.01, min(tailStart / 100.0, 0.99)), 1.0 / curve))) / max(pow(max(0.01, min(tailStart / 100.0, 0.99)), 1.0 / curve), 0.000001)))) * 100))%")
                                        .font(.caption.monospacedDigit()).frame(width: 40)
                                }
                            }
                        }
                    }
                    HStack {
                        Text("Minimum reverse rotation (°):")
                        TextField("30",text:$model.backspinThreshold).frame(width:55)
                        Text("Throw window (s):")
                        TextField("0.10",text:$model.throwWindow).frame(width:55)
                        Button("Apply backspin settings") { model.applyCoastSettings() }
                    }
                    Text("MIDI ready: D1 90/97 · D2 91/98 · D3 92/99 · D4 93/9A (PLAY 0B, CUE 0C, HOT CUE 00–07). HID output: Decks 1 and 2.")
                        .font(.caption)
                    Text("Note-off and note-on velocity 0 release the held cue. Software playback changes still require state feedback.")
                        .font(.caption)
                    HStack {
                        Text("Time field:")
                        Picker("Time field",selection:Binding(get:{model.timeDisplayMode},set:{model.setTimeDisplayMode($0)})) {
                            Text("Elapsed (AX or manual)").tag("elapsed")
                            Text("Time played (estimated)").tag("played")
                        }.labelsHidden().frame(width:230)
                        Text("Played: \(model.playedSeconds) s")
                    }
                    GroupBox("Deck 1 calibration (defaults used in this build)") {
                        HStack {
                            Text("Curve")
                            TextField("1.5",text:$model.deck1CoastCurve).frame(width:60)
                            Text("Tail")
                            TextField("11.5",text:$model.deck1TailSharpness).frame(width:60)
                            Button("Save") {
                                UserDefaults.standard.set(model.deck1CoastCurve,forKey:"deck1CoastCurve")
                                UserDefaults.standard.set(model.deck1TailSharpness,forKey:"deck1TailSharpness")
                            }
                        }
                    }
                    Text("Relative mode only. CC22 velocity tracks scratches while touched; a minimum fast reverse rotation arms backspin. Real post-release CC22 motion takes priority over estimated inertia. Logs distinguish measured and estimated backspin.")
                        .font(.caption).foregroundColor(.secondary)
                }.padding(.vertical,5)
            }
                    }
                    .padding(8)
                }
                .tabItem { Text("Vinyl settings") }
            }
            .frame(minHeight: 260)
            GroupBox("Controller diagnostics · isolate LED feedback") {
                VStack(alignment:.leading,spacing:9) {
                    HStack(spacing:24) {
                        Toggle("SysEx keepalive (200 ms)", isOn:Binding(get:{model.keepaliveEnabled},set:{model.setKeepalive($0)}))
                            .toggleStyle(.checkbox)
                        Toggle("Deck 1–4 HID updates (16 ms)", isOn:Binding(get:{model.hidEnabled},set:{model.setHID($0)}))
                            .toggleStyle(.checkbox)
                    }
                    Toggle("Four-deck pad mode compatibility", isOn:Binding(get:{model.padModeEnabled},set:{model.setPadMode($0)}))
                        .toggleStyle(.checkbox)
                    Text("Start Controller performs the one-time handshake + initialization. These switches control ongoing traffic independently. Stop closes the ports; it does not reset controller mode.")
                        .font(.caption).foregroundColor(.secondary)
                }.padding(.vertical,5)
            }
            GroupBox("Passive MIDI monitor") {
                HStack {
                    Text("Observed messages: \(model.midiCount)")
                    Spacer()
                    Text("Last: \(model.lastMIDI)").font(.system(.callout,design:.monospaced))
                }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,6)
            }
            Text("Diagnostics").font(.headline)
            ScrollView {
                Text(model.logs).font(.system(size:11,design:.monospaced))
                    .textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
            }.frame(height:95).padding(8).background(Color(NSColor.textBackgroundColor))
                .cornerRadius(8)
            Text("No automatic MIDI rerouting. Keep MixMatch closed during controller tests; djay Pro may remain open.")
                .font(.caption).foregroundColor(.secondary)
        }.padding(12).frame(maxWidth:.infinity)
        }.frame(minWidth:620,idealWidth:760,minHeight:480,idealHeight:660)

    }
    func field(_ title:String,_ value:Binding<String>) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(title).font(.caption).foregroundColor(.secondary)
            TextField(title,text:value).textFieldStyle(.roundedBorder)
        }.frame(maxWidth:.infinity)
    }
}

// One application-owned model, independent of the optional settings window.
final class BridgeAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let model = BridgeModel()
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private let statusLine = NSMenuItem(title: "Starting…", action: nil, keyEquivalent: "")
    private let startItem = NSMenuItem(title: "Start Controller", action: nil, keyEquivalent: "")
    private let stopItem = NSMenuItem(title: "Stop Controller", action: nil, keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        if let image = NSImage(systemSymbolName: "headphones", accessibilityDescription: "DDJ Bridge") {
            image.isTemplate = true
            item.button?.image = image
        } else { item.button?.title = "DDJ" }
        item.button?.toolTip = "DDJ Bridge OSC 1.1.2"
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(.separator())
        startItem.target = self; startItem.action = #selector(startController)
        stopItem.target = self; stopItem.action = #selector(stopController)
        menu.addItem(startItem); menu.addItem(stopItem)
        menu.addItem(.separator())
        addItem("Open Settings…", #selector(openSettings), to: menu)
        addItem("Hide Settings", #selector(hideSettings), to: menu)
        menu.addItem(.separator())
        addItem("Quit DDJ Bridge", #selector(quitBridge), to: menu, key: "q")
        item.menu = menu
        model.start()
    }

    private func addItem(_ title: String, _ action: Selector, to menu: NSMenu, key: String = "") {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
    }
    func menuWillOpen(_ menu: NSMenu) {
        statusLine.title = model.running ? "Controller running" : model.status
        startItem.isEnabled = !model.running
        stopItem.isEnabled = model.running
    }
    @objc private func startController() { if !model.running { model.start() } }
    @objc private func stopController() { model.stop() }
    @objc private func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 660),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "DDJ Bridge OSC 1.1.2"
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(rootView: ContentView(model: model))
            window.delegate = self
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    @objc private func hideSettings() { settingsWindow?.orderOut(nil) }
    @objc private func quitBridge() { NSApp.terminate(nil) }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }
    func applicationWillTerminate(_ notification: Notification) { model.shutdown() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main struct DDJBridgeApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = BridgeAppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}


// Cached AX reads: discovery is throttled; fast reads do not require full-tree scans.
private final class DjayBPMReader {
    private let deck: Int
    init(deck: Int = 2) { self.deck = deck }
    struct Snapshot {
        var bpm: [Int: Double] = [:]
        var layout = 0
        var mirrorTime: Double?
        var transportTime: Double?
        var elapsed: Double?
        var remaining: Double?
        var title: String?
        var timeStatus = "Time labels not yet discovered"
        var syncActive: Bool?
        var playButtonActive: Bool?
        var tempoPitchPercent: Double?
        var tempoStatus = "Not found"
    }
    private let cacheLock = NSLock()
    private var pid: pid_t = 0
    private var bpmElements: [Int: AXUIElement] = [:]
    private var timeElements: [String: AXUIElement] = [:]
    private var deck2SyncElement: AXUIElement?
    private var deck2PlayElement: AXUIElement?
    private var deck2TempoElement: AXUIElement?
    private var deck2TitleElement: AXUIElement?
    private var lastDiscovery = Date.distantPast
    private var discoveryBudget = 2500
    private var layout = 0

    func resetLayout(_ next: Int) {
        cacheLock.lock(); defer { cacheLock.unlock() }
        layout = next
        bpmElements.removeAll(); timeElements.removeAll()
        deck2TempoElement = nil; deck2TitleElement = nil; deck2SyncElement = nil; deck2PlayElement = nil
        discoveryBudget = 2500
    }

    static func detectLayout() -> Int {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.runningApplications.first(where: {
            $0.bundleIdentifier?.lowercased().contains("algoriddim") == true &&
            $0.localizedName?.lowercased().contains("djay") == true
        }) else { return 0 }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.08)
        var menuValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(root, kAXMenuBarAttribute as CFString, &menuValue) == .success,
              let menu = menuValue else { return 0 }
        let bar = unsafeBitCast(menu, to: AXUIElement.self)
        var childrenValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(bar, kAXChildrenAttribute as CFString, &childrenValue) == .success,
              let children = childrenValue as? [AXUIElement] else { return 0 }
        var titles: [String] = []
        for child in children {
            var raw: CFTypeRef?
            guard AXUIElementCopyAttributeValue(child, kAXTitleAttribute as CFString, &raw) == .success,
                  let title = raw as? String else { return 0 }
            titles.append(title)
        }
        return titles.contains("Deck 4") ? 4 : (titles.contains("Deck 2") ? 2 : 0)
    }

    // Fast path: no tree traversal. Independent from discovery queue.
    func readCached() -> Snapshot {
        var result = Snapshot()
        guard AXIsProcessTrusted() else { return result }
        cacheLock.lock()
        result.layout = layout
        let bpm = bpmElements
        let times = timeElements
        let syncElement = deck2SyncElement
        let playElement = deck2PlayElement
        let tempo = deck2TempoElement
        let titleElement = deck2TitleElement
        cacheLock.unlock()
        for (deck, element) in bpm {
            if let value = bpmValue(element, deck: deck) { result.bpm[deck] = value }
        }
        if let element = syncElement {
            result.syncActive = syncValue(element, expected: "sync, deck \(deck)")
        }
        if let element = playElement { result.playButtonActive = syncValue(element, expected: "play / pause, deck \(deck)") }
        result.elapsed = times["elapsed"].flatMap { timeValue($0) }
        if result.layout != 4 { result.remaining = times["remaining"].flatMap { timeValue($0) } }
        if result.layout == 4, let element = times["remaining"],
           let raw = stringAttribute(element, kAXValueAttribute as CFString), let t = parseTime(raw) {
            result.mirrorTime = t
            result.remaining = t
            result.transportTime = raw.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("-") || raw.hasPrefix("−") ? -t : t
        } else { result.transportTime = result.elapsed }
        if let element = titleElement {
            result.title = stringAttribute(element, kAXValueAttribute as CFString)
                ?? stringAttribute(element, kAXDescriptionAttribute as CFString)
        }
        if let element = tempo,
           let raw = stringAttribute(element, kAXValueAttribute as CFString),
           let percent = Self.parseTempoPercent(raw) {
            result.tempoPitchPercent = percent
        }
        result.tempoStatus = result.tempoPitchPercent.map { String(format:"Deck \(deck): %+.2f%%",$0) } ?? "Tempo, Deck \(deck) not available"
        result.timeStatus = "Elapsed: \(result.elapsed == nil ? "not found" : "live") · Remaining: \(result.remaining == nil ? "not found" : "live")"
        return result
    }

    // Slow path: runs on a separate queue and never holds the cache lock
    // while calling into another application's Accessibility tree.
    func discover() {
        guard AXIsProcessTrusted() else { return }
        guard let app = NSWorkspace.shared.runningApplications.first(where: {
            $0.bundleIdentifier?.lowercased().contains("algoriddim") == true &&
            $0.localizedName?.lowercased().contains("djay") == true
        }) else {
            cacheLock.lock()
            pid = 0; bpmElements.removeAll(); timeElements.removeAll(); deck2TempoElement = nil; deck2TitleElement = nil; deck2SyncElement = nil; deck2PlayElement = nil
            cacheLock.unlock()
            return
        }
        cacheLock.lock()
        if app.processIdentifier != pid {
            pid = app.processIdentifier
            bpmElements.removeAll(); timeElements.removeAll(); deck2TempoElement = nil; deck2TitleElement = nil; deck2SyncElement = nil; deck2PlayElement = nil
            discoveryBudget = 2500
        }
        let currentBudget = discoveryBudget
        cacheLock.unlock()
        var result = Snapshot()
        // Always allow a bounded discovery pass for tempo sliders.
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.08)
        var windowsValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(root, kAXWindowsAttribute as CFString, &windowsValue) == .success,
           let windows = windowsValue as? [AXUIElement] {
            var budget = currentBudget
            for window in windows {
                scan(window, depth: 0, budget: &budget, result: &result)
                if budget <= 0 || discoveryComplete(result) { break }
            }
            let complete = discoveryComplete(result)
            cacheLock.lock()
            if !complete && budget <= 0 { discoveryBudget = min(6000, discoveryBudget + 500) }
            cacheLock.unlock()
        }
    }
    // djay can represent an inactive SYNC button with no AXValue.
    // Do not confuse a missing value with an IPC or stale-element failure.
    private func syncValue(_ element: AXUIElement, expected: String = "sync, deck 2") -> Bool? {
        var raw: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &raw)
        if status == .noValue || status == .attributeUnsupported {
            // Verify the cached element still represents the intended button.
            guard stringAttribute(element, kAXDescriptionAttribute as CFString)?
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == expected else { return nil }
            return false
        }
        guard status == .success else { return nil }
        guard let raw = raw else { return false }
        if CFGetTypeID(raw) == CFNullGetTypeID() { return false }
        if let value = raw as? String {
            switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "active", "1", "true": return true
            case "", "inactive", "off", "0", "false": return false
            default: return nil
            }
        }
        if let number = raw as? NSNumber {
            if number.doubleValue == 0 { return false }
            if number.doubleValue == 1 { return true }
        }
        return nil
    }
    private func stringAttribute(_ element: AXUIElement, _ attribute: CFString) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else { return nil }
        return value as? String
    }
    private func numericAttribute(_ element: AXUIElement, _ attribute: CFString) -> Double? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else { return nil }
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string) }
        return nil
    }
    private func bpmValue(_ element: AXUIElement, deck: Int) -> Double? {
        guard let label = stringAttribute(element, kAXDescriptionAttribute as CFString) else { return nil }
        let suffix = ", Deck \(deck)"
        guard label.hasSuffix(suffix), let bpm = Double(label.dropLast(suffix.count).trimmingCharacters(in: .whitespaces)),
              bpm > 30, bpm < 255 else { return nil }
        return bpm
    }
    static func parseTempoPercent(_ raw: String) -> Double? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "−", with: "-")
        guard cleaned.hasSuffix("%") else { return nil }
        let number = String(cleaned.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(number), value.isFinite, (-100...100).contains(value) else { return nil }
        return value
    }
    private func parseTime(_ string: String) -> Double? {
        let normalized = string.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "−", with: "-")
        let components = normalized.trimmingCharacters(in: CharacterSet(charactersIn: "- ")).split(separator: ":")
        guard components.count == 2 || components.count == 3 else { return nil }
        var total = 0.0
        for component in components {
            guard let n = Double(component), n >= 0, n < 3600 else { return nil }
            total = total * 60 + n
        }
        return total
    }
    private func timeValue(_ element: AXUIElement) -> Double? {
        if let value = stringAttribute(element, kAXValueAttribute as CFString), let t = parseTime(value) { return t }
        if let value = stringAttribute(element, kAXDescriptionAttribute as CFString) {
            // AXValue can be a number or the description can contain a time suffix.
            for token in value.split(separator: " ") {
                if let t = parseTime(String(token).trimmingCharacters(in: .punctuationCharacters)) { return t }
            }
        }
        return nil
    }
    private func discoveryComplete(_ result: Snapshot) -> Bool {
        cacheLock.lock(); defer { cacheLock.unlock() }
        return result.bpm[deck] != nil && result.remaining != nil && (layout == 4 || result.elapsed != nil) && deck2TempoElement != nil && deck2TitleElement != nil && deck2SyncElement != nil && deck2PlayElement != nil
    }
    private func scan(_ element: AXUIElement, depth: Int, budget: inout Int, result: inout Snapshot) {
        guard budget > 0, depth < 18, !discoveryComplete(result) else { return }
        budget -= 1
        AXUIElementSetMessagingTimeout(element, 0.08)
        let label = (stringAttribute(element, kAXDescriptionAttribute as CFString) ?? "")
        let role = stringAttribute(element, kAXRoleAttribute as CFString) ?? ""
        // Cache only the exact, named Deck 2 tempo slider; avoid polling unrelated sliders.
        if role == (kAXSliderRole as String) &&
           label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "tempo, deck \(deck)" {
            cacheLock.lock(); deck2TempoElement = element; cacheLock.unlock()
        }
        for deck in [self.deck] where result.bpm[deck] == nil {
            if label.hasSuffix(", Deck \(deck)"), let bpm = Double(label.dropLast(", Deck \(deck)".count).trimmingCharacters(in: .whitespaces)), bpm > 30, bpm < 255 {
                result.bpm[deck] = bpm
                cacheLock.lock(); bpmElements[deck] = element; cacheLock.unlock()
            }
        }
        let lower = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower == "play / pause, deck \(deck)" {
            cacheLock.lock(); deck2PlayElement = element; cacheLock.unlock()
        }
        if lower == "sync, deck \(deck)" {
            cacheLock.lock(); deck2SyncElement = element; cacheLock.unlock()
        }
        if lower == "title, deck \(deck)" {
            cacheLock.lock(); deck2TitleElement = element; cacheLock.unlock()
        }
        if lower.contains("deck \(deck)") || lower.contains("deck\(deck)") || lower.contains("deck: \(deck)") {
            if (lower.contains("elapsed") || lower.contains("time played")) && result.elapsed == nil, let t = timeValue(element) {
                result.elapsed = t
                cacheLock.lock(); timeElements["elapsed"] = element; cacheLock.unlock()
            }
            if lower == "remaining time, deck \(deck)" && result.remaining == nil, let t = timeValue(element) {
                result.remaining = t
                cacheLock.lock(); timeElements["remaining"] = element; cacheLock.unlock()
            }
        }
        // Do not recurse into the entire tree once all required elements are found.
        var childrenValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenValue) == .success,
           let children = childrenValue as? [AXUIElement] {
            for child in children {
                scan(child, depth: depth + 1, budget: &budget, result: &result)
                if budget <= 0 || discoveryComplete(result) { break }
            }
        }
    }
}
