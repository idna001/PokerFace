# Architecture

PokerFace is a single Swift file ([`main.swift`](../main.swift)) with no dependencies besides AppKit and ApplicationServices. The app icon is drawn by a separate script ([`tools/make-icon.swift`](../tools/make-icon.swift)). This document describes the flow, the states and why some decisions were made the way they were.

## Building blocks

| Type | Responsibility |
|---|---|
| `Config` | All timings, sizes and the progress bar curve |
| `L10n` | Menu titles and alerts in English and German |
| `Audio` | Mute and restore via `NSAppleScript` |
| `System` | Lock the screen (`SACLockScreenImmediate`) and sleep (`pmset sleepnow`) |
| `AX` | Thin wrappers around the Accessibility C API |
| `ShutdownInterceptor` | Event tap and polling that catch the real Shut Down / Restart dialog |
| `BootView` | Draws black, the Apple logo and the progress bar. Hides the cursor and detects the corner double-click. |
| `CoverWindow` | Borderless window per screen, above the lock screen |
| `AppDelegate` | Menu bar item, URL scheme, state machine, hiding and restoring apps, event monitors |

## State machine

```
                fakePowerOff()          apps hidden               didWake / restart timer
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
- **armed:** cover window black, kiosk mode on, sound muted. For Shut Down, `pmset sleepnow` runs after `fadeToBlack + sleepDelay`, and `didWakeNotification` triggers the animation. For Restart, the animation starts after `fadeToBlack + restartBlack`.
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
t=0        click "Shut Down"     dialog cancelled, apps hidden (≤ 2 s)
+0.4 s                           fade to black (1.2 s)
+2.5 s     pmset sleepnow        ── asleep ──
           didWake               lockScreen(), windows to the front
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

### Real sleep instead of preventing sleep
The Mac really sleeps. That way the lid, keys and power button behave like on a Mac that is off: any of them "starts" it. Power usage stays minimal.

### No `sudo`
Sleeping, hiding apps and locking all work without admin rights. Only Accessibility access is needed, and only for interception.

### Skipping during the animation
While the lock screen is active, key presses often don't reach the app because of *Secure Input*. That's why there is a corner double-click in addition to pressing Escape twice. Mouse events go to the topmost window under the cursor.

### One-shot
After every run or cancel, the state is back to `idle` and interception is off (`Config.interceptOnce`). No system setting is left changed. Only the sound is set back to its previous state.

## Private and undocumented APIs

| What | Source | Purpose | If it changes |
|---|---|---|---|
| `SACLockScreenImmediate` | `/System/Library/PrivateFrameworks/login.framework` | Lock the screen immediately | Logs a message, doesn't lock |
| `com.apple.screenIsUnlocked` | distributed notification | Know when to show apps again | Apps stay hidden until clicked |
| `loginwindow` dialog layout | Accessibility tree | Find the Shut Down / Restart / Cancel buttons and the checkbox | Dialog isn't caught, macOS really shuts down |

These can change with any macOS update. A replacement for locking using public APIs could be "require password immediately" combined with `pmset displaysleepnow`, but that turns the display off.

## App icon

`tools/make-icon.swift` draws an ace of spades on green felt into a 1024 × 1024 space using `NSBezierPath`: a rounded square with drop shadow, a felt gradient with a soft highlight, and a tilted card whose spade is built from a pointed top, two circular lobes and a flared stem. It renders every size for an `.iconset`, which `build.sh` packs into `AppIcon.icns` with `iconutil`.
