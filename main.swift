// ScheinAus – täuscht ein Herunterfahren und einen Neustart vor.
//
// Ablauf nach „Aktivieren“:
//   1. Bildschirm blendet auf Schwarz (wie beim Ausschalten), Ton stumm.
//   2. Nach kurzer Zeit geht der Mac in den Ruhezustand (oder du klappst ihn zu).
//   3. Beim nächsten Aufwecken (Deckel auf, Taste, Power-Knopf):
//      schwarz → Apple-Logo mit Ladebalken → echter Sperrbildschirm.
//   4. Danach ist der Modus automatisch wieder aus (gilt immer nur einmal).
//
// Abbrechen, solange der Bildschirm schwarz ist (vor dem Ruhezustand):
//   Control + Option gleichzeitig 3 Sekunden gedrückt halten.
// Startanimation überspringen (direkt zum Sperrbildschirm):
//   2× Escape oder Doppelklick in die linke obere Ecke.
//
// Dokumentation: README.md und docs/ARCHITEKTUR.md

import AppKit

// MARK: - Einstellungen

enum Config {
    /// Wie lange das Ausblenden auf Schwarz dauert.
    static let fadeToBlack: TimeInterval = 1.2
    /// Wartezeit auf Schwarz, bevor der Mac von selbst schlafen geht.
    static let sleepDelay: TimeInterval = 2.5
    /// Schwarz nach dem Aufwecken, bevor das Logo erscheint.
    static let blackBeforeLogo: TimeInterval = 1.8
    /// Ladebalken: (Sekunden seit Logo, Fortschritt 0…1). Stockt bewusst wie echt.
    static let progressKeyframes: [(TimeInterval, Double)] = [
        (0.0, 0.00), (1.0, 0.00), (2.6, 0.16), (4.0, 0.27), (5.5, 0.31),
        (7.2, 0.55), (8.6, 0.62), (10.4, 0.86), (11.6, 0.94), (12.6, 1.00),
    ]
    /// Ab wann (Sekunden seit Logo) der Balken sichtbar ist.
    static let barAppearsAt: TimeInterval = 0.6
    static let holdAfterFull: TimeInterval = 0.7
    /// Schwarz zwischen Logo und Anmeldebildschirm.
    static let blackBeforeLogin: TimeInterval = 1.1
    static let revealFade: TimeInterval = 0.9
    /// Geheimer Abbruch: so lange Control + Option halten.
    static let secretHold: TimeInterval = 3.0
    /// Startanimation überspringen: zweimal Escape innerhalb dieser Zeit.
    static let doubleEscapeWindow: TimeInterval = 0.7
    /// Größe der Ecke (links oben) für den Doppelklick-Abbruch, in Punkten.
    static let cornerSize: CGFloat = 150
}

// MARK: - Hilfsfunktionen

enum Audio {
    @discardableResult
    private static func run(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        return NSAppleScript(source: source)?.executeAndReturnError(&error)
    }
    static func isMuted() -> Bool { run("output muted of (get volume settings)")?.booleanValue ?? false }
    static func setMuted(_ muted: Bool) { run("set volume output muted \(muted)") }
}

enum System {
    /// Sperrt den Bildschirm sofort (gleiche Funktion wie Ctrl+Cmd+Q).
    static func lockScreen() {
        typealias LockFn = @convention(c) () -> Int32
        guard let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
              let symbol = dlsym(handle, "SACLockScreenImmediate") else {
            NSLog("ScheinAus: SACLockScreenImmediate nicht gefunden")
            return
        }
        _ = unsafeBitCast(symbol, to: LockFn.self)()
    }

    static func sleepNow() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["sleepnow"]
        try? p.run()
    }
}

// MARK: - Boot-Bildschirm

final class BootView: NSView {
    var showLogo = false { didSet { needsDisplay = true } }
    var showBar = false { didSet { needsDisplay = true } }
    var progress: Double = 0 { didSet { needsDisplay = true } }

    private static let blankCursor = NSCursor(image: NSImage(size: NSSize(width: 1, height: 1)), hotSpot: .zero)

    private lazy var logo: NSImage? = {
        let pointSize = bounds.height * 0.085
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        guard let base = NSImage(systemSymbolName: "applelogo", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return nil }
        return NSImage(size: base.size, flipped: false) { rect in
            base.draw(in: rect)
            NSColor.white.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }()

    /// Doppelklick in die linke obere Ecke (Ersatz, falls die Tastatur gesperrt ist).
    var onCornerDoubleClick: (() -> Void)?

    override func resetCursorRects() { addCursorRect(bounds, cursor: Self.blankCursor) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let corner = Config.cornerSize
        if event.clickCount >= 2, p.x <= corner, p.y >= bounds.height - corner {
            onCornerDoubleClick?()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()
        let cx = bounds.midX, cy = bounds.midY

        if showLogo, let logo {
            let s = logo.size
            let rect = NSRect(x: cx - s.width / 2, y: cy - s.height / 2 + bounds.height * 0.02,
                              width: s.width, height: s.height).integral
            logo.draw(in: rect)
        }
        if showBar {
            let w = min(bounds.width * 0.115, 230)
            let h: CGFloat = 5
            let track = NSRect(x: cx - w / 2, y: cy - bounds.height * 0.115, width: w, height: h)
            NSColor(white: 1, alpha: 0.22).setFill()
            NSBezierPath(roundedRect: track, xRadius: h / 2, yRadius: h / 2).fill()
            if progress > 0 {
                var fill = track
                fill.size.width = max(h, w * progress)
                NSColor.white.setFill()
                NSBezierPath(roundedRect: fill, xRadius: h / 2, yRadius: h / 2).fill()
            }
        }
    }
}

final class CoverWindow: NSWindow {
    let bootView: BootView

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    init(screen: NSScreen) {
        bootView = BootView(frame: NSRect(origin: .zero, size: screen.frame.size))
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        // Eine Stufe über dem Sperrbildschirm, damit die Animation ihn verdeckt.
        level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
        backgroundColor = .black
        isOpaque = true
        hasShadow = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        canBecomeVisibleWithoutLogin = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        contentView = bootView
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    enum Phase { case idle, armed, booting }

    private var phase = Phase.idle
    private var statusItem: NSStatusItem!
    private var windows: [CoverWindow] = []
    private var wasMuted = false
    private var monitors: [Any] = []
    private var holdTimer: Timer?
    private var bootTimer: Timer?
    private var sleepWork: DispatchWorkItem?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleURL(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "moon.zzz", accessibilityDescription: "ScheinAus")
        let menu = NSMenu()
        menu.addItem(withTitle: "Ausschalten vortäuschen", action: #selector(activate), keyEquivalent: "")
        menu.addItem(withTitle: "Test: Startanimation über Sperrbildschirm", action: #selector(testBoot), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "ScheinAus beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.items.forEach { $0.target = $0.action == #selector(NSApplication.terminate(_:)) ? nil : self }
        statusItem.menu = menu

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    /// scheinaus://aktivieren  oder  scheinaus://test  (z. B. aus der Kurzbefehle-App)
    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let host = URL(string: s)?.host?.lowercased() else { return }
        switch host {
        case "aktivieren", "activate": activate()
        case "test": testBoot()
        default: break
        }
    }

    // MARK: Ablauf

    @objc func activate() {
        guard phase == .idle else { return }
        phase = .armed
        enterCover(fadeIn: Config.fadeToBlack)
        installSecretCancel()
        let work = DispatchWorkItem { [weak self] in
            if self?.phase == .armed { System.sleepNow() }
        }
        sleepWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Config.fadeToBlack + Config.sleepDelay, execute: work)
    }

    /// Zeigt die Startanimation sofort über dem gesperrten Bildschirm – ohne Ruhezustand.
    @objc func testBoot() {
        guard phase == .idle else { return }
        enterCover(fadeIn: 0.3)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.startBoot() }
    }

    @objc private func didWake() {
        if phase == .armed { startBoot() }
    }

    private func startBoot() {
        phase = .booting
        sleepWork?.cancel()
        removeSecretCancel()
        windows.forEach {
            $0.alphaValue = 1
            $0.orderFrontRegardless()
            $0.bootView.onCornerDoubleClick = { [weak self] in self?.skipBoot() }
        }
        installEscapeSkip()
        // Echten Sperrbildschirm darunter aktivieren (falls nicht schon gesperrt).
        System.lockScreen()

        DispatchQueue.main.asyncAfter(deadline: .now() + Config.blackBeforeLogo) { [self] in
            guard phase == .booting else { return }
            let start = Date()
            let total = Config.progressKeyframes.last!.0
            windows.forEach { $0.bootView.showLogo = true }
            bootTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [self] timer in
                let t = Date().timeIntervalSince(start)
                let p = Self.progress(at: t)
                windows.forEach {
                    $0.bootView.showBar = t >= Config.barAppearsAt
                    $0.bootView.progress = p
                }
                if t >= total + Config.holdAfterFull {
                    timer.invalidate()
                    finishBoot()
                }
            }
        }
    }

    private func finishBoot() {
        windows.forEach { $0.bootView.showLogo = false; $0.bootView.showBar = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + Config.blackBeforeLogin) { [self] in
            guard phase == .booting else { return }
            leaveCover(fadeOut: Config.revealFade)
        }
    }

    /// Bricht die Startanimation ab und zeigt sofort den Sperrbildschirm.
    private func skipBoot() {
        guard phase == .booting else { return }
        leaveCover(fadeOut: 0.3)
    }

    private func installEscapeSkip() {
        var lastEscape = Date.distantPast
        let handler: (NSEvent) -> Void = { [weak self] event in
            guard event.keyCode == 53 else { return } // Escape
            let now = Date()
            if now.timeIntervalSince(lastEscape) <= Config.doubleEscapeWindow {
                self?.skipBoot()
            }
            lastEscape = now
        }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { handler($0); return nil }) {
            monitors.append(m)
        }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: handler) {
            monitors.append(m)
        }
    }

    private static func progress(at t: TimeInterval) -> Double {
        let k = Config.progressKeyframes
        guard t > k.first!.0 else { return k.first!.1 }
        for i in 1..<k.count where t <= k[i].0 {
            let (t0, p0) = k[i - 1], (t1, p1) = k[i]
            let x = (t - t0) / (t1 - t0)
            let eased = x * x * (3 - 2 * x)
            return p0 + (p1 - p0) * eased
        }
        return k.last!.1
    }

    // MARK: Abdeckung

    private func enterCover(fadeIn: TimeInterval) {
        wasMuted = Audio.isMuted()
        Audio.setMuted(true)

        windows = NSScreen.screens.map(CoverWindow.init)
        NSApp.activate(ignoringOtherApps: true)
        for (i, w) in windows.enumerated() {
            w.alphaValue = 0
            if i == 0 { w.makeKeyAndOrderFront(nil) } else { w.orderFrontRegardless() }
        }
        NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching,
                                     .disableForceQuit, .disableSessionTermination,
                                     .disableHideApplication, .disableAppleMenu]
        NSCursor.hide()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = fadeIn
            windows.forEach { $0.animator().alphaValue = 1 }
        }
    }

    private func leaveCover(fadeOut: TimeInterval) {
        bootTimer?.invalidate()
        sleepWork?.cancel()
        removeSecretCancel()
        let closing = windows
        windows = []
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = fadeOut
            closing.forEach { $0.animator().alphaValue = 0 }
        }, completionHandler: {
            closing.forEach { $0.orderOut(nil) }
        })
        NSApp.presentationOptions = []
        NSCursor.unhide()
        if !wasMuted { Audio.setMuted(false) }
        phase = .idle
    }

    // MARK: Geheimer Abbruch (Control + Option halten)

    private func installSecretCancel() {
        let handler: (NSEvent) -> Void = { [weak self] event in
            guard let self else { return }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags == [.control, .option] {
                guard holdTimer == nil else { return }
                holdTimer = Timer.scheduledTimer(withTimeInterval: Config.secretHold, repeats: false) { [weak self] _ in
                    guard let self, phase == .armed else { return }
                    holdTimer = nil
                    leaveCover(fadeOut: 0.4)
                }
            } else {
                holdTimer?.invalidate()
                holdTimer = nil
            }
        }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { handler($0); return $0 }) {
            monitors.append(m)
        }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: handler) {
            monitors.append(m)
        }
    }

    private func removeSecretCancel() {
        holdTimer?.invalidate()
        holdTimer = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }
}

// MARK: - Vorschau als PNG (nur zum Prüfen des Aussehens)
//   ScheinAus --render ausgabe.png 1470 956 0.4

if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "--render" {
    let args = CommandLine.arguments
    let w = args.count > 3 ? Double(args[3]) ?? 1470 : 1470
    let h = args.count > 4 ? Double(args[4]) ?? 956 : 956
    let p = args.count > 5 ? Double(args[5]) ?? 0.4 : 0.4
    let view = BootView(frame: NSRect(x: 0, y: 0, width: w, height: h))
    view.showLogo = true; view.showBar = true; view.progress = p
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
