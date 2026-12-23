# Architecture

PokerFace is two Swift files ([`main.swift`](../main.swift) for the app, [`Updater.swift`](../Updater.swift) for updates) with no dependencies besides AppKit and ApplicationServices. The app icon is drawn by a separate script ([`tools/make-icon.swift`](../tools/make-icon.swift)). This document describes the flow, the states and why some decisions were made the way they were.

## Building blocks

| Type | Responsibility |
|---|---|
| `Config` | All timings, sizes and the progress bar curve |
| `L10n` | Menu titles and alerts in English and German |
| `Audio` | Mute and restore via `NSAppleScript` |
| `System` | Lock the screen (`SACLockScreenImmediate`) and optionally sleep (`pmset sleepnow`) |
| `Prefs`, `LoginItem` | Saved settings and Open at Login (`SMAppService`) |
| `Cursor`, `KeyboardBacklight`, `DisplayBrightness`, `StayAwake` | Make the Mac look off while it keeps running |
| `AX` | Thin wrappers around the Accessibility C API |
| `ShutdownInterceptor` | Event tap and polling that catch the real Shut Down / Restart dialog |
| `BootView` | Draws black, the system's Apple logo or the user's own image (`BootImage`), and the progress bar. Hides the cursor and detects the corner double-click. |
| `CoverWindow` | Borderless window per screen, above the lock screen |
| `AppDelegate` | Menu bar item, URL scheme, state machine, hiding and restoring apps, event monitors |

## State machine

```
                fakePowerOff()          apps hidden          Escape / didWake / restart timer
   idle ─────────────────────▶ shuttingDown ─────────▶ armed ────────────────────────────▶ booting
    ▲                                                     │                                    │
    │                Ctrl+Opt 3 s (apps restored)          │                                    │
    └─────────────────────────────────────────────────────┘                                    │
    ▲                                                                                          │
    │      animation done / Esc twice / corner double-click  (apps restored after unlock)      │
    └──────────────────────────────────────────────────────────────────────────────────────────┘

   testBoot(): idle ──▶ booting (no apps hidden, no sleep)
```

- **idle:** nothing active. The Mac behaves normally. Interception may be armed.
- **shuttingDown:** apps are being hidden one by one.
- **armed:** cover window black, kiosk mode on, sound muted. For Shut Down, the display brightness goes to 0 after `fadeToBlack + backlightOffDelay` and the Mac stays awake until Escape triggers the animation. (With `Config.sleepWhenOff`, `pmset sleepnow` runs instead and `didWakeNotification` triggers it.) For Restart, the animation starts after `fadeToBlack + restartBlack`.
- **booting:** lock, logo, progress bar, black, reveal. The Escape monitor and the corner double-click are active.

Every delayed step (`asyncAfter`, timers) checks the current state before running. Cancelling in the middle therefore never cleans up twice.

## Catching the dialog

```
 Apple menu → Shut Down…
       │
       ▼
 loginwindow shows its dialog  ◀── poll (0.5 s): AX windows of com.apple.loginwindow
       │                              with a "Shut Down" / "Restart" button?
       │                              → dialogVisible, start 57 s timer if it's the default button
       ▼
 User clicks "Shut Down"  ──▶ event tap (leftMouseDown):
                                 AXUIElementCopyElementAtPosition → loginwindow button with that title?
                                 → swallow mouseDown + mouseUp
 User presses Return      ──▶ event tap (keyDown 36/76) → dialog's default button is Shut Down / Restart?
                                 → swallow
 Countdown nearly over    ──▶ poll timer → same as a click on the default button
       │
       ▼
 read "Reopen windows" checkbox → press AXCancelButton → onIntercept(action, reopen)
```

The tap only does AX hit-testing while such a dialog is visible, so normal clicks are not slowed down. Messaging timeouts for AX calls are set to 0.25 s so a busy `loginwindow` can't stall the tap. If macOS disables the tap (timeout or user input), it is re-enabled right away.

## Timeline (Shut Down)

```
t=0        click "Shut Down"     dialog cancelled, apps hidden (≤ 6 s)
+1.5 s                           fade to black (2.5 s)
+0.8 s     brightness 0          ── looks off, stays awake ──
           Escape                lockScreen(), windows to the front
+1.8 s                           logo appears
+0.6 s                           progress bar appears
+12.6 s                          bar full, held for 0.7 s
+1.1 s                           black, then 0.9 s reveal → lock screen
           screenIsUnlocked      apps shown again, 0.15 s apart
```

## Design decisions

### Catching the click instead of the quit event
When macOS shuts down, `loginwindow` asks every app to quit. An app could refuse, which cancels the shutdown, but by then other apps have already quit and macOS shows an "interrupted by PokerFace" message. So PokerFace steps in one step earlier, at the dialog's button. Nothing has been quit at that point.

### The real dialog instead of a replica
PokerFace doesn't replace the Apple menu or draw its own dialog. The user sees and uses the real one, including countdown and checkbox. PokerFace only decides what happens when it's confirmed.

### Hiding instead of quitting
Apps are hidden with `NSRunningApplication.hide()`, never quit. Nothing can get lost, no app asks to save, and signing in brings everything back immediately.

### The real lock screen instead of a replica
A replica login screen would have to accept a password. That would be a security risk and look like phishing. So PokerFace really locks the Mac and only draws the animation on top. At the end the animation fades out and the real lock screen stays.

### Window level above `CGShieldingWindowLevel`
The macOS lock screen sits at the shielding level (`CGShieldingWindowLevel()`, 2147483628 on macOS 26). The cover window sits one level above it (2147483629), which is still below the cursor level (2147483630). That's the only way for the animation to be visible over a lock that is already active, for example when macOS locked itself when going to sleep.

### Staying awake instead of real sleep
Earlier versions put the Mac to sleep. With "Require password immediately", macOS then locks at once, and any key or mouse move showed the real lock screen before the boot animation. Now the Mac stays awake behind the cover with display and keyboard backlight at 0, and only Escape "starts" it. The price is power usage. `Config.sleepWhenOff = true` brings the old behavior back.

### No `sudo`
Sleeping, hiding apps and locking all work without admin rights. Only Accessibility access is needed, for interception and for restoring minimized windows.

### Skipping during the animation
While the lock screen is active, key presses often don't reach the app because of *Secure Input*. That's why there is a corner double-click in addition to pressing Escape twice. Mouse events go to the topmost window under the cursor.

### Staying armed
After every run or cancel, the state is back to `idle`, and interception stays on until it is switched off (`Config.interceptOnce = true` makes it one-shot). Sound, display brightness and keyboard backlight are set back to their previous state.

## Private and undocumented APIs

| What | Source | Purpose | If it changes |
|---|---|---|---|
| `SACLockScreenImmediate` | `/System/Library/PrivateFrameworks/login.framework` | Lock the screen immediately | Logs a message, doesn't lock |
| `KeyboardBrightnessClient` | CoreBrightness private framework | Keyboard backlight off | Backlight stays on |
| `DisplayServicesSetBrightness` | DisplayServices private framework | Display brightness to 0 | Black screen glows faintly |
| `CGSSetConnectionProperty` | CoreGraphics | Hide the cursor in the background | Cursor may show on the black screen |
| `com.apple.screenIsUnlocked` | distributed notification | Know when to show apps again | Apps stay hidden until clicked |
| `loginwindow` dialog layout | Accessibility tree | Find the Shut Down / Restart / Cancel buttons and the checkbox | Dialog isn't caught, macOS really shuts down |

These can change with any macOS update. A replacement for locking using public APIs could be "require password immediately" combined with `pmset displaysleepnow`, but that turns the display off.

## App icon

`tools/make-icon.swift` draws the silver spade from the logo (`docs/brand/logo.svg`) on a dark tile into a 1024 × 1024 space using `NSBezierPath`. The spade uses the logo's own path data and gradient. It renders every size for an `.iconset`, which `build.sh` packs into `AppIcon.icns` with `iconutil`.

## Updates

`Updater.swift` has two parts. `UpdateCore` checks, downloads, verifies and replaces without any UI. `Updater` owns the menu item, the notification and the dialogs.

- **Source:** GitHub's `releases/latest` for this repository. The version is the tag (`v1.5.0`), the file is `PokerFace.zip`. Only plain, higher version numbers count as an update.
- **Checks before the swap:** download URL belongs to this repository, SHA-256 equals the digest GitHub reports, same bundle identifier, expected version, intact code signature. If one fails, the installed app is not touched.
- **Swap:** `FileManager.replaceItemAt` on the same volume, then the new version is opened and the old process quits.
- **Never during a bluff:** checks, dialogs and the restart wait until the phase is `idle`.
- **Accessibility:** the ad hoc signature makes each build a different app to macOS. On the first start of a new version that was armed but lost its permission, PokerFace removes its own stale entry with `tccutil`, asks again and arms itself once allowed.
