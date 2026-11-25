// PokerFace – your Mac pretends to shut down, then pretends to boot.
//
// After "Fake Shutdown":
//   1. The screen fades to black (like shutting down) and sound is muted.
//   2. Shortly after, the Mac goes to sleep (or you just close the lid).
//   3. On the next wake (lid open, key press, power button):
//      black → Apple logo with progress bar → the real lock screen.
//   4. The mode then switches itself off (it only ever applies once).
//
// Cancel while the screen is black (before sleep):
//   hold Control + Option together for 3 seconds.
// Skip the boot animation (straight to the lock screen):
//   press Escape twice, or double-click in the top-left corner.
//
// Documentation: README.md and docs/ARCHITECTURE.md

import AppKit

// MARK: - Settings

enum Config {
    /// Duration of the fade to black.
    static let fadeToBlack: TimeInterval = 1.2
    /// Time spent on black before the Mac goes to sleep by itself.
    static let sleepDelay: TimeInterval = 2.5
    /// Black after waking, before the logo appears.
    static let blackBeforeLogo: TimeInterval = 1.8
    /// Progress bar: (seconds since logo, progress 0…1). Stalls on purpose, like the real thing.
    static let progressKeyframes: [(TimeInterval, Double)] = [
        (0.0, 0.00), (1.0, 0.00), (2.6, 0.16), (4.0, 0.27), (5.5, 0.31),
        (7.2, 0.55), (8.6, 0.62), (10.4, 0.86), (11.6, 0.94), (12.6, 1.00),
    ]
    /// When (seconds since logo) the progress bar becomes visible.
    static let barAppearsAt: TimeInterval = 0.6
    static let holdAfterFull: TimeInterval = 0.7
    /// Black between the logo and the login screen.
    static let blackBeforeLogin: TimeInterval = 1.1
    static let revealFade: TimeInterval = 0.9
    /// Secret cancel: how long to hold Control + Option.
    static let secretHold: TimeInterval = 3.0
    /// Skip the boot animation: two Escape presses within this time.
    static let doubleEscapeWindow: TimeInterval = 0.7
    /// Size of the top-left corner for the double-click skip, in points.
    static let cornerSize: CGFloat = 150
}

// MARK: - Localization (English, German)

enum L10n {
    private static let german = Locale.preferredLanguages.first?.hasPrefix("de") ?? false
    private static func t(_ en: String, _ de: String) -> String { german ? de : en }

    static let fakeShutdown = t("Fake Shutdown", "Ausschalten vortäuschen")
    static let testBoot = t("Test: Boot Animation over Lock Screen", "Test: Startanimation über Sperrbildschirm")
    static let quit = t("Quit PokerFace", "PokerFace beenden")
}

// MARK: - Helpers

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
    /// Locks the screen immediately (same function as Ctrl+Cmd+Q).
    static func lockScreen() {
        typealias LockFn = @convention(c) () -> Int32
        guard let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
              let symbol = dlsym(handle, "SACLockScreenImmediate") else {
            NSLog("PokerFace: SACLockScreenImmediate not found")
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

// MARK: - Boot screen

final class BootView: NSView {
    var showLogo = false { didSet { needsDisplay = true } }
    var showBar = false { didSet { needsDisplay = true } }
    var progress: Double = 0 { didSet { needsDisplay = true } }

    /// Double-click in the top-left corner (fallback when the keyboard belongs to the lock screen).
    var onCornerDoubleClick: (() -> Void)?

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
        // One level above the lock screen so the animation covers it.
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
        statusItem.button?.image = NSImage(systemSymbolName: "suit.spade", accessibilityDescription: "PokerFace")
        let menu = NSMenu()
        menu.addItem(withTitle: L10n.fakeShutdown, action: #selector(activate), keyEquivalent: "").target = self
        menu.addItem(withTitle: L10n.testBoot, action: #selector(testBoot), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    /// pokerface://activate  or  pokerface://test  (e.g. from the Shortcuts app)
    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let host = URL(string: s)?.host?.lowercased() else { return }
        switch host {
        case "activate", "aktivieren": activate()
        case "test": testBoot()
        default: break
        }
    }

    // MARK: Flow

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

    /// Plays the boot animation right away over the locked screen – without sleeping.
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
        removeMonitors()
        windows.forEach {
            $0.alphaValue = 1
            $0.orderFrontRegardless()
            $0.bootView.onCornerDoubleClick = { [weak self] in self?.skipBoot() }
        }
        installEscapeSkip()
        // Put the real lock screen underneath (unless it is already locked).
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

    /// Cancels the boot animation and reveals the lock screen right away.
    private func skipBoot() {
        guard phase == .booting else { return }
        leaveCover(fadeOut: 0.3)
    }

    private static func progress(at t: TimeInterval) -> Double {
        let k = Config.progressKeyframes
        guard t > k.first!.0 else { return k.first!.1 }
        for i in 1..<k.count where t <= k[i].0 {
            let (t0, p0) = k[i - 1], (t1, p1) = k[i]
            let x = (t - t0) / (t1 - t0)
            let eased = x * x * (3 - 2 * x) // smoothstep
            return p0 + (p1 - p0) * eased
        }
        return k.last!.1
    }

    // MARK: Cover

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
        removeMonitors()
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

    // MARK: Event monitors

    /// Secret cancel before sleep: hold Control + Option.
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

    /// Skip during the boot animation: press Escape twice.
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

    private func removeMonitors() {
        holdTimer?.invalidate()
        holdTimer = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }
}

// MARK: - PNG preview (only for checking the look)
//   PokerFace --render out.png [width] [height] [progress]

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
