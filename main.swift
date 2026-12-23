// PokerFace – your Mac pretends to shut down, then pretends to boot.
//
// Two ways in:
//   • Menu bar ♠︎ → "Fake Shutdown Now"
//   • Menu bar ♠︎ → "Intercept Shut Down & Restart" (armed), then use the normal
//     Apple menu → Shut Down… / Restart… and confirm the real macOS dialog.
//     Instead of powering off, PokerFace takes over.
//
// What happens then:
//   1. All apps disappear one by one (they are only hidden), the screen fades to black,
//      sound is muted.
//   2. Shut down: the Mac stays awake behind the black screen with display and keyboard
//      backlight at zero. Mouse and keys do nothing; only Escape "switches it on".
//      Restart: it "boots" again right away.
//   3. Then: black → Apple logo (or your own image) with progress bar → the real lock screen.
//   4. After you sign in, the apps come back (if "Reopen windows" was ticked).
//
// Cancel while the screen is black:
//   hold Control + Option together for 3 seconds.
// Skip the boot animation (straight to the lock screen):
//   press Escape twice, or double-click in the top-left corner.
//
// Documentation: README.md and docs/ARCHITECTURE.md

import AppKit
import ApplicationServices
import IOKit.pwr_mgt
import ServiceManagement
import UniformTypeIdentifiers

// MARK: - Settings

enum Config {
    /// Delay between hiding two apps during the fake shutdown.
    static let appHideInterval: TimeInterval = 0.4
    /// Upper limit for hiding all apps, however many are open.
    static let maxHideDuration: TimeInterval = 6.0
    /// Empty desktop after the last app is gone, before the screen fades.
    static let pauseBeforeFade: TimeInterval = 1.5
    /// Delay between showing two apps again after signing in.
    static let appRestoreInterval: TimeInterval = 0.15
    /// Duration of the fade to black.
    static let fadeToBlack: TimeInterval = 2.5
    /// `false`: the Mac stays awake behind the black screen and only Escape "switches it on".
    /// A real sleep makes macOS lock right away (with "Require password: immediately"), and
    /// the real lock screen would then show up before the fake boot.
    static let sleepWhenOff = false
    /// Only with `sleepWhenOff`: time spent on black before the Mac goes to sleep.
    static let sleepDelay: TimeInterval = 2.5
    /// Without sleep: time on black before the display backlight goes to zero.
    static let backlightOffDelay: TimeInterval = 0.8
    /// Fake restart: time on black before the boot animation starts.
    static let restartBlack: TimeInterval = 2.5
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
    /// Interception switches itself off after it was used once. `false`: it stays armed
    /// (also across app restarts) until you switch it off in the menu.
    static let interceptOnce = false
    /// How often keyboard backlight and cursor are forced off again while the screen is black.
    static let darkEnforceInterval: TimeInterval = 0.5
    /// After signing in: wait this long before un-minimizing windows (apps need to unhide first).
    static let unminimizeDelay: TimeInterval = 0.6
    /// macOS shuts down by itself 60 s after the dialog appears. Take over just before that.
    static let autoConfirmAfter: TimeInterval = 57
    /// Look for a new version on GitHub this long after PokerFace starts …
    static let updateFirstCheck: TimeInterval = 20
    /// … and then once a day. The tick only decides how soon a due check is noticed.
    static let updateInterval: TimeInterval = 24 * 60 * 60
    static let updateTick: TimeInterval = 30 * 60
}

// MARK: - Localization (English, German)

enum L10n {
    private static let german = Locale.preferredLanguages.first?.hasPrefix("de") ?? false
    private static func t(_ en: String, _ de: String) -> String { german ? de : en }

    static let fakeShutdown = t("Fake Shutdown Now", "Ausschalten jetzt vortäuschen")
    static let intercept = t("Intercept Shut Down & Restart", "Ausschalten & Neustart abfangen")
    static let testBoot = t("Test: Boot Animation over Lock Screen", "Test: Startanimation über Sperrbildschirm")
    static let quit = t("Quit PokerFace", "PokerFace beenden")
    static let needsAccessTitle = t("PokerFace needs Accessibility access",
                                    "PokerFace braucht Zugriff auf die Bedienungshilfen")
    static let needsAccessText = t(
        "To catch Shut Down and Restart in the Apple menu, allow PokerFace under System Settings → Privacy & Security → Accessibility. Then switch the option on again.",
        "Damit PokerFace „Ausschalten“ und „Neustart“ im Apple-Menü abfangen kann, erlaube PokerFace unter Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen. Danach die Option erneut einschalten.")
    static let openSettings = t("Open System Settings", "Systemeinstellungen öffnen")
    static let cancel = t("Cancel", "Abbrechen")
    static let hideIcon = t("Hide Menu Bar Icon", "Symbol in der Menüleiste ausblenden")
    static let hideIconTitle = t("Hide the PokerFace icon?", "PokerFace-Symbol ausblenden?")
    static let hideIconText = t(
        "PokerFace keeps running in the background. To show the icon again, open PokerFace again (from Applications or Spotlight), or open pokerface://show.",
        "PokerFace läuft im Hintergrund weiter. Um das Symbol wieder einzublenden, öffne PokerFace erneut (über Programme oder Spotlight) oder rufe pokerface://show auf.")
    static let hide = t("Hide", "Ausblenden")
    static let openAtLogin = t("Open at Login", "Beim Anmelden öffnen")

    static let bootImage = t("Boot Image", "Startbild")
    static let systemLogo = t("Apple Logo (from macOS)", "Apple-Logo (aus macOS)")
    static let ownImage = t("Own Image…", "Eigenes Bild …")
    static let use = t("Use", "Verwenden")
    static let chooseImage = t("Choose a picture for the fake boot screen. It appears on black, so a transparent background looks best.",
                               "Wähle ein Bild für den falschen Startbildschirm. Es erscheint auf Schwarz, am besten passt ein transparenter Hintergrund.")
    static let imageFailed = t("This picture can't be used", "Dieses Bild kann nicht verwendet werden")
    static let imageFailedText = t("Please choose another file, for example a PNG, SVG or PDF. The current boot image stays as it is.",
                                   "Bitte wähle eine andere Datei, zum Beispiel PNG, SVG oder PDF. Das bisherige Startbild bleibt unverändert.")

    static let checkForUpdates = t("Check for Updates…", "Nach Updates suchen …")
    static let autoCheckUpdates = t("Check for Updates Automatically", "Automatisch nach Updates suchen")
    static func installUpdate(_ v: String) -> String { t("Install Update \(v)…", "Update \(v) installieren …") }
    static let installing = t("Installing Update…", "Update wird installiert …")
    static func updateTitle(_ v: String) -> String { t("PokerFace \(v) is available", "PokerFace \(v) ist verfügbar") }
    static let updateClick = t("Click to install it.", "Zum Installieren klicken.")
    static func updateText(_ v: String) -> String {
        t("You have version \(v). PokerFace downloads the update from GitHub, replaces itself and starts again.",
          "Du hast Version \(v). PokerFace lädt das Update von GitHub, ersetzt sich selbst und startet neu.")
    }
    static let installNow = t("Install and Restart PokerFace", "Installieren und PokerFace neu starten")
    static let later = t("Later", "Später")
    static let upToDate = t("PokerFace is up to date", "PokerFace ist aktuell")
    static func upToDateText(_ v: String) -> String {
        t("Version \(v) is the latest version.", "Version \(v) ist die neueste Version.")
    }
    static let updateFailed = t("The update didn't work", "Das Update hat nicht geklappt")
    static func reason(_ error: Error) -> String {
        switch error as? UpdateError {
        case .noRelease: return t("There is no public release on GitHub yet.",
                                  "Auf GitHub gibt es noch keine öffentliche Version.")
        case .badRelease: return t("The release on GitHub is incomplete. Please try again later.",
                                   "Die Version auf GitHub ist unvollständig. Bitte versuche es später erneut.")
        case .checksum, .invalidApp: return t("The download is damaged and was not installed. Your current version stays as it is.",
                                              "Der Download ist beschädigt und wurde nicht installiert. Deine bisherige Version bleibt unverändert.")
        case .cannotReplace: return t("PokerFace may not replace itself here. Move it to the Applications folder and try again.",
                                      "PokerFace darf sich an diesem Ort nicht ersetzen. Verschiebe es in den Ordner „Programme“ und versuche es erneut.")
        case .network, nil: return t("GitHub can't be reached. Check your internet connection and try again.",
                                     "GitHub ist nicht erreichbar. Prüfe deine Internetverbindung und versuche es erneut.")
        }
    }
    static let relaunchFailed = t("Update installed", "Update installiert")
    static let relaunchFailedText = t("PokerFace couldn't restart itself. Quit it and open it again to use the new version.",
                                      "PokerFace konnte sich nicht selbst neu starten. Beende es und öffne es erneut, um die neue Version zu verwenden.")
    static let accessAgainTitle = t("PokerFace was updated – please allow access again",
                                    "PokerFace wurde aktualisiert – bitte Zugriff neu erlauben")
    static let accessAgainText = t(
        "macOS treats the new version as a new app. Until you allow PokerFace under Accessibility again, Shut Down and Restart are NOT intercepted and really shut down your Mac. Interception switches itself on as soon as you allow it.",
        "macOS behandelt die neue Version wie eine neue App. Bis du PokerFace unter „Bedienungshilfen“ wieder erlaubst, werden Ausschalten und Neustart NICHT abgefangen und schalten den Mac wirklich aus. Sobald du es erlaubst, schaltet sich das Abfangen von selbst ein.")
    static let continueButton = t("Continue", "Weiter")
}

// MARK: - Saved settings

enum Prefs {
    private static let defaults = UserDefaults.standard
    /// Interception was switched on and should be armed again when PokerFace starts.
    static var interceptArmed: Bool {
        get { defaults.bool(forKey: "interceptArmed") }
        set { defaults.set(newValue, forKey: "interceptArmed") }
    }
    static var hideMenuBarIcon: Bool {
        get { defaults.bool(forKey: "hideMenuBarIcon") }
        set { defaults.set(newValue, forKey: "hideMenuBarIcon") }
    }
    /// "Open at Login" was set up once; after that it's the user's choice in the menu.
    static var loginItemSetUp: Bool {
        get { defaults.bool(forKey: "loginItemSetUp") }
        set { defaults.set(newValue, forKey: "loginItemSetUp") }
    }
    /// On unless switched off in the menu.
    static var autoCheckUpdates: Bool {
        get { defaults.object(forKey: "autoCheckUpdates") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "autoCheckUpdates") }
    }
    /// The version that ran last, to notice an update (also a manual one).
    static var lastRunVersion: String? {
        get { defaults.string(forKey: "lastRunVersion") }
        set { defaults.set(newValue, forKey: "lastRunVersion") }
    }
    /// The login item was on when an update restarted PokerFace.
    static var restoreLoginItem: Bool {
        get { defaults.bool(forKey: "restoreLoginItem") }
        set { defaults.set(newValue, forKey: "restoreLoginItem") }
    }
}

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("PokerFace: login item \(on ? "register" : "unregister") failed: \(error)")
        }
    }
}

/// Display backlight through the private DisplayServices framework. With the Mac staying
/// awake, a black screen would still glow; at brightness 0 it looks switched off.
enum DisplayBrightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static var saved: [CGDirectDisplayID: Float] = [:]

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let lib, let s = dlsym(lib, name) else { return nil }
        return unsafeBitCast(s, to: type)
    }

    private static var displays: [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &count)
        return Array(ids.prefix(Int(count)))
    }

    static func turnOff() {
        guard saved.isEmpty,
              let get = symbol("DisplayServicesGetBrightness", as: Get.self),
              let set = symbol("DisplayServicesSetBrightness", as: Set.self) else { return }
        for d in displays {
            var b: Float = 0
            if get(d, &b) == 0 {
                saved[d] = b
                _ = set(d, 0)
            }
        }
    }

    /// Auto brightness must not turn it up again.
    static func enforce() {
        guard let set = symbol("DisplayServicesSetBrightness", as: Set.self) else { return }
        saved.keys.forEach { _ = set($0, 0) }
    }

    static func restore() {
        guard let set = symbol("DisplayServicesSetBrightness", as: Set.self) else { return }
        saved.forEach { _ = set($0.key, $0.value) }
        saved = [:]
    }
}

/// Keeps the display (and with it the Mac) awake while it pretends to be off.
/// Display sleep would lock the Mac and show the real lock screen too early.
enum StayAwake {
    private static var assertion: IOPMAssertionID = 0

    static func begin() {
        guard assertion == 0 else { return }
        IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                    IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                    "PokerFace pretends to be off" as CFString, &assertion)
    }

    static func end() {
        guard assertion != 0 else { return }
        IOPMAssertionRelease(assertion)
        assertion = 0
    }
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

    static var isScreenLocked: Bool {
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (info["CGSSessionScreenIsLocked"] as? Bool) ?? false
    }
}

/// Hides the mouse pointer system-wide, even while another app (or the lock screen) is in front.
/// NSCursor.hide() only works while PokerFace is the active app, which is why the pointer
/// used to show up on the black screen.
enum Cursor {
    private static var hideCount = 0

    /// Private CoreGraphics switch that lets a background app hide the cursor.
    private static func allowBackgroundHiding() {
        typealias ConnFn = @convention(c) () -> Int32
        typealias PropFn = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        let all = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let c = dlsym(all, "_CGSDefaultConnection"),
              let p = dlsym(all, "CGSSetConnectionProperty") else { return }
        let cid = unsafeBitCast(c, to: ConnFn.self)()
        _ = unsafeBitCast(p, to: PropFn.self)(cid, cid, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }

    static func hide() {
        allowBackgroundHiding()
        CGDisplayHideCursor(CGMainDisplayID())
        hideCount += 1
    }

    /// Hide again in case something brought the pointer back (e.g. the lock screen).
    /// Each call adds to the hide count; show() balances all of them.
    static func enforce() {
        guard hideCount > 0, hideCount < 500 else { return }
        hide()
    }

    static func show() {
        while hideCount > 0 {
            CGDisplayShowCursor(CGMainDisplayID())
            hideCount -= 1
        }
    }
}

/// Keyboard backlight through the private CoreBrightness framework (the same one Control
/// Center uses). Turned fully off while the Mac pretends to be off, restored afterwards.
enum KeyboardBacklight {
    private struct Saved { let id: UInt64; let brightness: Float; let auto: Bool }
    private static var saved: [Saved] = []

    private static let client: NSObject? = {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY) != nil,
              let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            NSLog("PokerFace: KeyboardBrightnessClient not found")
            return nil
        }
        return cls.init()
    }()

    private typealias GetFloat = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetFloat = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
    private typealias GetBool = @convention(c) (AnyObject, Selector, UInt64) -> Bool
    private typealias SetBool = @convention(c) (AnyObject, Selector, Bool, UInt64) -> Bool
    private typealias GetObject = @convention(c) (AnyObject, Selector) -> Unmanaged<AnyObject>?

    private static func call<T>(_ name: String, as type: T.Type) -> (NSObject, Selector, T)? {
        let sel = NSSelectorFromString(name)
        guard let client, client.responds(to: sel) else { return nil }
        return (client, sel, unsafeBitCast(client.method(for: sel), to: type))
    }

    private static var keyboardIDs: [UInt64] {
        guard let (c, s, f) = call("copyKeyboardBacklightIDs", as: GetObject.self),
              let list = f(c, s)?.takeRetainedValue() as? [NSNumber] else { return [] }
        return list.map(\.uint64Value)
    }

    private static func setBrightness(_ value: Float, _ id: UInt64) {
        if let (c, s, f) = call("setBrightness:forKeyboard:", as: SetFloat.self) { _ = f(c, s, value, id) }
    }

    private static func setAuto(_ on: Bool, _ id: UInt64) {
        if let (c, s, f) = call("enableAutoBrightness:forKeyboard:", as: SetBool.self) { _ = f(c, s, on, id) }
    }

    static func turnOff() {
        guard saved.isEmpty else { enforce(); return }
        guard let (c, s, getBrightness) = call("brightnessForKeyboard:", as: GetFloat.self),
              let (c2, s2, getAuto) = call("isAutoBrightnessEnabledForKeyboard:", as: GetBool.self) else { return }
        for id in keyboardIDs {
            saved.append(Saved(id: id, brightness: getBrightness(c, s, id), auto: getAuto(c2, s2, id)))
            setAuto(false, id)
            setBrightness(0, id)
        }
    }

    /// Key presses or ambient light must not light the keys up again.
    static func enforce() {
        saved.forEach { setBrightness(0, $0.id) }
    }

    static func restore() {
        for s in saved {
            setBrightness(s.brightness, s.id)
            if s.auto { setAuto(true, s.id) }
        }
        saved = []
    }
}

/// Small wrappers around the Accessibility C API.
enum AX {
    static func value(_ el: AXUIElement, _ attr: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success ? v : nil
    }
    static func string(_ el: AXUIElement, _ attr: String) -> String? { value(el, attr) as? String }
    static func element(_ el: AXUIElement, _ attr: String) -> AXUIElement? {
        guard let v = value(el, attr), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }
    static func elements(_ el: AXUIElement, _ attr: String) -> [AXUIElement] {
        guard let list = value(el, attr) as? [AnyObject] else { return [] }
        return list.compactMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
    }
    static func descendants(_ el: AXUIElement, depth: Int = 6) -> [AXUIElement] {
        guard depth > 0 else { return [] }
        let kids = elements(el, kAXChildrenAttribute)
        return kids + kids.flatMap { descendants($0, depth: depth - 1) }
    }
    static func pid(_ el: AXUIElement) -> pid_t {
        var p: pid_t = 0
        AXUIElementGetPid(el, &p)
        return p
    }
    static func role(_ el: AXUIElement) -> String? { string(el, kAXRoleAttribute) }
    static func title(_ el: AXUIElement) -> String? { string(el, kAXTitleAttribute) }
    static func press(_ el: AXUIElement) { AXUIElementPerformAction(el, kAXPressAction as CFString) }
}

// MARK: - Catching the real Shut Down / Restart dialog

enum PowerAction { case shutDown, restart }

/// Watches the macOS "Are you sure you want to shut down / restart?" dialog (owned by
/// loginwindow). When its Shut Down or Restart button is clicked, Return is pressed, or
/// the 60-second countdown is about to run out, the event is swallowed, the dialog is
/// cancelled and `onIntercept` is called instead.
final class ShutdownInterceptor {
    /// Called on the main thread with the requested action and whether
    /// "Reopen windows when logging back in" was ticked.
    var onIntercept: ((PowerAction, Bool) -> Void)?
    private(set) var isRunning = false

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var pollTimer: Timer?
    private var dialogVisible = false
    private var dialogSince: Date?
    private var swallowMouseUp = false
    private var triggered = false

    private static let shutDownTitles: Set = ["ausschalten", "shut down", "herunterfahren"]
    private static let restartTitles: Set = ["neustart", "neu starten", "neustarten", "restart"]
    private static let cancelTitles: Set = ["abbrechen", "cancel"]

    static func isTrusted(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    func start() -> Bool {
        guard !isRunning else { return true }
        let mask: CGEventMask = (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.leftMouseUp.rawValue)
            | (1 << CGEventType.keyDown.rawValue)
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                let interceptor = Unmanaged<ShutdownInterceptor>.fromOpaque(refcon!).takeUnretainedValue()
                return interceptor.handle(type, event)
            },
            userInfo: me) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.poll() }
        triggered = false
        isRunning = true
        return true
    }

    func stop() {
        guard isRunning else { return }
        pollTimer?.invalidate()
        pollTimer = nil
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        dialogVisible = false
        dialogSince = nil
        swallowMouseUp = false
        isRunning = false
    }

    /// Ready for the next Shut Down / Restart while staying armed.
    func rearm() {
        triggered = false
        dialogVisible = false
        dialogSince = nil
    }

    // MARK: Events

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .leftMouseDown where dialogVisible && !triggered:
            if let (button, action) = powerButton(at: event.location) {
                swallowMouseUp = true
                intercept(action, window: AX.element(button, kAXWindowAttribute))
                return nil
            }
        case .leftMouseUp where swallowMouseUp:
            swallowMouseUp = false
            return nil
        case .keyDown where dialogVisible && !triggered:
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            if code == 36 || code == 76, // Return, Enter
               let dialog = findDialog(), let action = dialog.defaultAction {
                intercept(action, window: dialog.window)
                return nil
            }
        default:
            break
        }
        return Unmanaged.passUnretained(event)
    }

    private func poll() {
        guard !triggered else { return }
        guard let dialog = findDialog() else {
            dialogVisible = false
            dialogSince = nil
            return
        }
        dialogVisible = true
        guard let action = dialog.defaultAction else { dialogSince = nil; return }
        let since = dialogSince ?? Date()
        dialogSince = since
        if Date().timeIntervalSince(since) >= Config.autoConfirmAfter {
            intercept(action, window: dialog.window)
        }
    }

    private func intercept(_ action: PowerAction, window: AXUIElement?) {
        guard !triggered else { return }
        triggered = true
        // Leave the event tap callback quickly; talk to loginwindow afterwards.
        DispatchQueue.main.async { [self] in
            var reopen = true
            if let window {
                let all = AX.descendants(window)
                if let box = all.first(where: { AX.role($0) == kAXCheckBoxRole }),
                   let value = AX.value(box, kAXValueAttribute) as? NSNumber {
                    reopen = value.boolValue
                }
                let cancel = AX.element(window, kAXCancelButtonAttribute)
                    ?? all.first { Self.cancelTitles.contains(Self.normalized(AX.title($0))) }
                if let cancel { AX.press(cancel) }
            }
            onIntercept?(action, reopen)
        }
    }

    // MARK: Finding the dialog

    private var loginwindowPID: pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.loginwindow").first?.processIdentifier
    }

    private static func normalized(_ title: String?) -> String {
        (title ?? "").replacingOccurrences(of: "…", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func action(for title: String?) -> PowerAction? {
        let t = normalized(title)
        if shutDownTitles.contains(t) { return .shutDown }
        if restartTitles.contains(t) { return .restart }
        return nil
    }

    /// A loginwindow window with a Shut Down or Restart button, plus what its default button does.
    private func findDialog() -> (window: AXUIElement, defaultAction: PowerAction?)? {
        guard let pid = loginwindowPID else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        for window in AX.elements(app, kAXWindowsAttribute) {
            let defaultAction = AX.element(window, kAXDefaultButtonAttribute).flatMap { Self.action(for: AX.title($0)) }
            if defaultAction != nil { return (window, defaultAction) }
            let hasPowerButton = AX.descendants(window).contains {
                AX.role($0) == kAXButtonRole && Self.action(for: AX.title($0)) != nil
            }
            if hasPowerButton { return (window, nil) }
        }
        return nil
    }

    /// The loginwindow Shut Down / Restart button under the mouse, if any.
    private func powerButton(at point: CGPoint) -> (AXUIElement, PowerAction)? {
        guard let pid = loginwindowPID else { return nil }
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, 0.25)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hit) == .success,
              var current = hit, AX.pid(current) == pid else { return nil }
        for _ in 0..<3 {
            if AX.role(current) == kAXButtonRole, let action = Self.action(for: AX.title(current)) {
                return (current, action)
            }
            guard let parent = AX.element(current, kAXParentAttribute) else { break }
            current = parent
        }
        return nil
    }
}

// MARK: - Boot screen

/// Optional picture for the boot screen instead of the system logo. Stored as a copy, so the
/// original may be moved or deleted.
enum BootImage {
    static var file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("PokerFace/boot-image")

    static var isSet: Bool { FileManager.default.fileExists(atPath: file.path) }
    static var custom: NSImage? { (try? Data(contentsOf: file)).flatMap(NSImage.init(data:)) }

    /// False if the file is not a readable picture; the current choice then stays.
    static func set(from source: URL) -> Bool {
        guard let data = try? Data(contentsOf: source), let image = NSImage(data: data), image.isValid,
              image.size.width > 0, image.size.height > 0 else { return false }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
            return true
        } catch {
            NSLog("PokerFace: saving the boot image failed: \(error)")
            return false
        }
    }

    static func reset() { try? FileManager.default.removeItem(at: file) }
}

final class BootView: NSView {
    var showLogo = false { didSet { needsDisplay = true } }
    var showBar = false { didSet { needsDisplay = true } }
    var progress: Double = 0 { didSet { needsDisplay = true } }

    /// Double-click in the top-left corner (fallback when the keyboard belongs to the lock screen).
    var onCornerDoubleClick: (() -> Void)?

    private static let blankCursor = NSCursor(image: NSImage(size: NSSize(width: 1, height: 1)), hotSpot: .zero)

    private lazy var logo: NSImage? = customLogo ?? systemLogo

    /// The user's own picture, in its own colors, scaled to fit where the logo sits.
    private var customLogo: NSImage? {
        guard let image = BootImage.custom, image.size.width > 0, image.size.height > 0 else { return nil }
        let box = NSSize(width: bounds.width * 0.3, height: bounds.height * 0.13)
        let scale = min(box.width / image.size.width, box.height / image.size.height)
        image.size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        return image
    }

    /// Default: drawn from the system's own symbol. PokerFace ships no Apple logo.
    private lazy var systemLogo: NSImage? = {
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
    enum Phase { case idle, shuttingDown, armed, booting }

    private var phase = Phase.idle
    private var statusItem: NSStatusItem!
    private var interceptItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private var systemLogoItem: NSMenuItem!
    private var ownImageItem: NSMenuItem!
    private var autoUpdateItem: NSMenuItem!
    private var updater: Updater!
    private let interceptor = ShutdownInterceptor()
    private var windows: [CoverWindow] = []
    private var wasMuted = false
    private var monitors: [Any] = []
    private var holdTimer: Timer?
    private var bootTimer: Timer?
    private var sleepWork: DispatchWorkItem?
    /// Keeps keyboard backlight and cursor off while the screen is black.
    private var darkTimer: Timer?
    /// Apps hidden by the fake shutdown, in the order they were hidden.
    private var hiddenApps: [NSRunningApplication] = []
    /// Show the hidden apps again after the next unlock.
    private var restoreAfterUnlock = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleURL(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.addItem(withTitle: L10n.fakeShutdown, action: #selector(activate), keyEquivalent: "").target = self
        interceptItem = menu.addItem(withTitle: L10n.intercept, action: #selector(toggleIntercept), keyEquivalent: "")
        interceptItem.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.testBoot, action: #selector(testBoot), keyEquivalent: "").target = self
        let imageMenu = NSMenu()
        systemLogoItem = imageMenu.addItem(withTitle: L10n.systemLogo, action: #selector(useSystemLogo), keyEquivalent: "")
        systemLogoItem.target = self
        ownImageItem = imageMenu.addItem(withTitle: L10n.ownImage, action: #selector(chooseBootImage), keyEquivalent: "")
        ownImageItem.target = self
        menu.addItem(withTitle: L10n.bootImage, action: nil, keyEquivalent: "").submenu = imageMenu
        updateBootImageUI()
        menu.addItem(.separator())
        loginItem = menu.addItem(withTitle: L10n.openAtLogin, action: #selector(toggleLoginItem), keyEquivalent: "")
        loginItem.target = self
        menu.addItem(withTitle: L10n.hideIcon, action: #selector(hideIconFromMenu), keyEquivalent: "").target = self
        menu.addItem(.separator())
        updater = Updater(item: menu.addItem(withTitle: "", action: nil, keyEquivalent: ""))
        autoUpdateItem = menu.addItem(withTitle: L10n.autoCheckUpdates, action: #selector(toggleAutoUpdate), keyEquivalent: "")
        autoUpdateItem.target = self
        autoUpdateItem.state = Prefs.autoCheckUpdates ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        statusItem.isVisible = !Prefs.hideMenuBarIcon

        // Open at Login is on by default; switching it off in the menu sticks.
        if !Prefs.loginItemSetUp {
            LoginItem.set(true)
            Prefs.loginItemSetUp = true
        }
        if Prefs.restoreLoginItem {
            if !LoginItem.isEnabled { LoginItem.set(true) }
            Prefs.restoreLoginItem = false
        }
        loginItem.state = LoginItem.isEnabled ? .on : .off

        // Stay armed across app restarts (no prompt at launch: only re-arm when already allowed).
        if Prefs.interceptArmed, ShutdownInterceptor.isTrusted(prompt: false) {
            _ = interceptor.start()
        }
        updateInterceptUI()

        interceptor.onIntercept = { [weak self] action, reopen in
            guard let self else { return }
            if Config.interceptOnce { setIntercept(false) }
            fakePowerOff(action, reopenWindows: reopen)
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(screenUnlocked), name: .init("com.apple.screenIsUnlocked"), object: nil)

        updater.isIdle = { [weak self] in self?.phase == .idle }
        updater.willRelaunch = {
            Prefs.restoreLoginItem = LoginItem.isEnabled
        }
        updater.start()

        let updated = Prefs.lastRunVersion != UpdateCore.currentVersion
        Prefs.lastRunVersion = UpdateCore.currentVersion
        if updated, Prefs.interceptArmed, !interceptor.isRunning {
            DispatchQueue.main.async { self.askForAccessAgain() }
        }
    }

    /// The Accessibility permission belongs to the exact build (ad hoc signature), so an update
    /// loses it. Without a word, the next "Shut Down" would be a real one.
    private func askForAccessAgain() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L10n.accessAgainTitle
        alert.informativeText = L10n.accessAgainText
        alert.addButton(withTitle: L10n.continueButton)
        alert.runModal()
        Task { @MainActor in
            // Drop PokerFace's own stale entry, which looks switched on but no longer counts.
            if let id = Bundle.main.bundleIdentifier {
                await UpdateCore.run("/usr/bin/tccutil", ["reset", "Accessibility", id])
            }
            _ = ShutdownInterceptor.isTrusted(prompt: true)
            while Prefs.interceptArmed, !interceptor.isRunning {
                if ShutdownInterceptor.isTrusted(prompt: false), interceptor.start() { updateInterceptUI() }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    @MainActor @objc private func toggleAutoUpdate() {
        Prefs.autoCheckUpdates.toggle()
        autoUpdateItem.state = Prefs.autoCheckUpdates ? .on : .off
        updater.checkInBackground()
    }

    /// pokerface://activate, pokerface://restart, pokerface://intercept, pokerface://test,
    /// pokerface://show, pokerface://hide, pokerface://stop, pokerface://update
    @MainActor @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let host = URL(string: s)?.host?.lowercased() else { return }
        switch host {
        case "activate", "aktivieren": activate()
        case "restart", "neustart": fakePowerOff(.restart, reopenWindows: true)
        case "intercept", "abfangen": setIntercept(true)
        case "stop", "aus": setIntercept(false)
        case "test": testBoot()
        case "show", "einblenden": setIconHidden(false)
        case "hide", "ausblenden": setIconHidden(true)
        case "update": updater.menuClicked()
        default: break
        }
    }

    /// Opening PokerFace again while it runs brings the menu bar icon back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        setIconHidden(false)
        return false
    }

    @objc private func toggleLoginItem() {
        LoginItem.set(!LoginItem.isEnabled)
        loginItem.state = LoginItem.isEnabled ? .on : .off
    }

    // MARK: Boot image

    @objc private func useSystemLogo() {
        BootImage.reset()
        updateBootImageUI()
    }

    @objc private func chooseBootImage() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .pdf]
        panel.message = L10n.chooseImage
        panel.prompt = L10n.use
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if BootImage.set(from: url) {
            updateBootImageUI()
        } else {
            let alert = NSAlert()
            alert.messageText = L10n.imageFailed
            alert.informativeText = L10n.imageFailedText
            alert.runModal()
        }
    }

    private func updateBootImageUI() {
        systemLogoItem.state = BootImage.isSet ? .off : .on
        ownImageItem.state = BootImage.isSet ? .on : .off
    }

    // MARK: Menu bar icon

    @objc private func hideIconFromMenu() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L10n.hideIconTitle
        alert.informativeText = L10n.hideIconText
        alert.addButton(withTitle: L10n.hide)
        alert.addButton(withTitle: L10n.cancel)
        if alert.runModal() == .alertFirstButtonReturn { setIconHidden(true) }
    }

    private func setIconHidden(_ hidden: Bool) {
        Prefs.hideMenuBarIcon = hidden
        statusItem.isVisible = !hidden
    }

    // MARK: Intercepting the Apple menu

    @objc private func toggleIntercept() { setIntercept(!interceptor.isRunning) }

    private func setIntercept(_ on: Bool) {
        if on {
            guard ShutdownInterceptor.isTrusted(prompt: true), interceptor.start() else {
                showAccessibilityHelp()
                return
            }
        } else {
            interceptor.stop()
        }
        Prefs.interceptArmed = interceptor.isRunning
        updateInterceptUI()
    }

    private func updateInterceptUI() {
        interceptItem.state = interceptor.isRunning ? .on : .off
        let symbol = interceptor.isRunning ? "suit.spade.fill" : "suit.spade"
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "PokerFace")
    }

    private func showAccessibilityHelp() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L10n.needsAccessTitle
        alert.informativeText = L10n.needsAccessText
        alert.addButton(withTitle: L10n.openSettings)
        alert.addButton(withTitle: L10n.cancel)
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Flow

    @objc func activate() { fakePowerOff(.shutDown, reopenWindows: true) }

    /// Plays the boot animation right away over the locked screen – without sleeping.
    @objc func testBoot() {
        guard phase == .idle else { return }
        phase = .booting
        enterCover(fadeIn: 0.3)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.startBoot() }
    }

    private func fakePowerOff(_ action: PowerAction, reopenWindows: Bool) {
        guard phase == .idle else { return }
        phase = .shuttingDown
        restoreAfterUnlock = reopenWindows
        hideAllApps { [self] in
            guard phase == .shuttingDown else { return }
            phase = .armed
            enterCover(fadeIn: Config.fadeToBlack)
            installSecretCancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self, phase == .armed else { return }
                switch action {
                case .shutDown where Config.sleepWhenOff:
                    System.sleepNow()
                case .shutDown:
                    // Stay awake, look off: backlight to zero, wait for Escape.
                    StayAwake.begin()
                    DisplayBrightness.turnOff()
                    installPowerOnKey()
                case .restart:
                    startBoot()
                }
            }
            sleepWork = work
            let wait: TimeInterval
            switch action {
            case .shutDown: wait = Config.sleepWhenOff ? Config.sleepDelay : Config.backlightOffDelay
            case .restart: wait = Config.restartBlack
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + Config.fadeToBlack + wait, execute: work)
        }
    }

    @objc private func didWake() {
        if phase == .armed { startBoot() }
    }

    private func startBoot() {
        guard phase == .armed || phase == .booting else { return }
        phase = .booting
        sleepWork?.cancel()
        removeMonitors()
        StayAwake.end()
        DisplayBrightness.restore() // a booting Mac lights its screen up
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

    // MARK: Apps

    /// Hides every visible app one after another, like apps quitting during a shutdown.
    private func hideAllApps(then done: @escaping () -> Void) {
        let me = NSRunningApplication.current
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0 != me && !$0.isHidden && !$0.isTerminated
        }
        hiddenApps = apps
        let step = apps.isEmpty ? 0 : min(Config.appHideInterval, Config.maxHideDuration / Double(apps.count))
        for (i, app) in apps.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + step * Double(i)) { app.hide() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + step * Double(apps.count) + Config.pauseBeforeFade, execute: done)
    }

    /// Shows the hidden apps again, last hidden first, like windows being reopened.
    private func restoreApps() {
        let apps = hiddenApps.reversed().filter { !$0.isTerminated }
        hiddenApps = []
        restoreAfterUnlock = false
        for (i, app) in apps.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Config.appRestoreInterval * Double(i)) { app.unhide() }
        }
        let afterAll = Config.appRestoreInterval * Double(apps.count) + Config.unminimizeDelay
        DispatchQueue.main.asyncAfter(deadline: .now() + afterAll) { Self.unminimizeWindows(of: apps) }
    }

    /// Brings minimized windows back out of the Dock, like a fresh start would.
    /// Needs Accessibility access; without it nothing happens.
    private static func unminimizeWindows(of apps: [NSRunningApplication]) {
        guard ShutdownInterceptor.isTrusted(prompt: false) else { return }
        for app in apps where !app.isTerminated {
            let el = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(el, 0.5)
            for window in AX.elements(el, kAXWindowsAttribute)
            where (AX.value(window, kAXMinimizedAttribute) as? Bool) == true {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
        }
    }

    @objc private func screenUnlocked() {
        // Unlocked while the boot animation still covers everything (e.g. Touch ID):
        // leaveCover() picks this up once the cover is gone.
        guard phase == .idle, !hiddenApps.isEmpty else { return }
        if restoreAfterUnlock {
            restoreApps()
        } else {
            hiddenApps = [] // "Reopen windows" was unticked: apps stay hidden, like after a real restart.
        }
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
        Cursor.hide()
        KeyboardBacklight.turnOff()
        darkTimer?.invalidate()
        darkTimer = Timer.scheduledTimer(withTimeInterval: Config.darkEnforceInterval, repeats: true) { [weak self] _ in
            Cursor.enforce()
            KeyboardBacklight.enforce()
            if self?.phase == .armed { DisplayBrightness.enforce() }
        }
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
        darkTimer?.invalidate()
        darkTimer = nil
        Cursor.show()
        KeyboardBacklight.restore()
        DisplayBrightness.restore()
        StayAwake.end()
        if !wasMuted { Audio.setMuted(false) }
        phase = .idle
        // Interception stays on: get ready for the next Shut Down / Restart.
        if interceptor.isRunning { interceptor.rearm() }
        // Already signed in while the animation was still running: bring the apps back now.
        if !System.isScreenLocked { screenUnlocked() }
    }

    // MARK: Event monitors

    /// Secret cancel before sleep: hold Control + Option. Brings everything back right away.
    private func installSecretCancel() {
        let handler: (NSEvent) -> Void = { [weak self] event in
            guard let self else { return }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags == [.control, .option] {
                guard holdTimer == nil else { return }
                holdTimer = Timer.scheduledTimer(withTimeInterval: Config.secretHold, repeats: false) { [weak self] _ in
                    guard let self, phase == .armed else { return }
                    holdTimer = nil
                    restoreApps() // before leaveCover(), which would otherwise apply "Reopen windows"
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

    /// While "off": Escape switches the Mac "on" (fake boot, then the lock screen).
    /// Every other key and the mouse do nothing, like on a Mac that is really off.
    private func installPowerOnKey() {
        let handler: (NSEvent) -> Void = { [weak self] event in
            guard event.keyCode == 53 else { return } // Escape
            DispatchQueue.main.async {
                guard let self, self.phase == .armed else { return }
                self.startBoot()
            }
        }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { handler($0); return nil }) {
            monitors.append(m)
        }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: handler) {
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
//   PokerFace --render out.png [width] [height] [progress] [own image]

if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "--render" {
    let args = CommandLine.arguments
    let w = args.count > 3 ? Double(args[3]) ?? 1470 : 1470
    let h = args.count > 4 ? Double(args[4]) ?? 956 : 956
    let p = args.count > 5 ? Double(args[5]) ?? 0.4 : 0.4
    // Without an image: always the system logo, whatever is set in the app.
    BootImage.file = URL(fileURLWithPath: args.count > 6 ? args[6] : "/dev/null/none")
    let view = BootView(frame: NSRect(x: 0, y: 0, width: w, height: h))
    view.showLogo = true; view.showBar = true; view.progress = p
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
    exit(0)
}

#if UPDATE_TEST
// Runs the real check and install without UI: PokerFace --update-test (feed: POKERFACE_FEED)
if CommandLine.arguments.contains("--update-test") {
    Task {
        do {
            if let release = try await UpdateCore.check() {
                print("found \(release.version)")
                try await UpdateCore.install(release)
                print("installed")
            } else {
                print("up to date")
            }
            exit(0)
        } catch {
            print("error: \(error)")
            exit(1)
        }
    }
    RunLoop.main.run()
}
#endif

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
