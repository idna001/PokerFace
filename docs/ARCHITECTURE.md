# Architecture

PokerFace is a single Swift file ([`main.swift`](../main.swift)) with no dependencies besides AppKit. This document describes the flow, the states and why some decisions were made the way they were.

## Building blocks

| Type | Responsibility |
|---|---|
| `Config` | All timings, sizes and the progress bar curve |
| `L10n` | Menu titles in English and German |
| `Audio` | Mute and restore via `NSAppleScript` |
| `System` | Lock the screen (`SACLockScreenImmediate`) and sleep (`pmset sleepnow`) |
| `BootView` | Draws black, the Apple logo and the progress bar. Hides the cursor and detects the corner double-click. |
| `CoverWindow` | Borderless window per screen, above the lock screen |
| `AppDelegate` | Menu bar item, URL scheme, state machine, event monitors |

## State machine

```
            activate()                       didWake
   idle ───────────────▶ armed ─────────────────────────▶ booting
    ▲                      │                                 │
    │   Ctrl+Opt 3 s       │                                 │ animation done
    └──────────────────────┘                                 │ or Esc twice
    ▲                                                        │ or corner double-click
    └────────────────────────────────────────────────────────┘
                       leaveCover()

   testBoot(): idle ──▶ booting (no sleep)
```

- **idle:** nothing active. The Mac behaves normally.
- **armed:** cover window black, kiosk mode on, sound muted. After `fadeToBlack + sleepDelay`, `pmset sleepnow` runs. `didWakeNotification` only triggers the animation in this state.
- **booting:** lock, logo, progress bar, black, reveal. The Escape monitor and the corner double-click are active.

Every delayed step (`asyncAfter`, timers) checks the current state before running. Cancelling in the middle of the animation therefore never cleans up twice.

## Timeline

```
t=0        activate()           fade to black (1.2 s)
t≈3.7 s    pmset sleepnow       ── asleep ──
           didWake              lockScreen(), windows to the front
+1.8 s                          logo appears
+0.6 s                          progress bar appears
+12.6 s                         bar full, held for 0.7 s
+1.1 s                          black, then 0.9 s reveal → lock screen
```

## Design decisions

### The real lock screen instead of a replica
A replica login screen would have to accept a password. That would be a security risk and look like phishing. So PokerFace really locks the Mac and only draws the animation on top. At the end the animation fades out and the real lock screen stays.

### Window level above `CGShieldingWindowLevel`
The macOS lock screen sits at the shielding level (`CGShieldingWindowLevel()`, 2147483628 on macOS 26). The cover window sits one level above it (2147483629), which is still below the cursor level (2147483630). That's the only way for the animation to be visible over a lock that is already active, for example when macOS locked itself when going to sleep.

### Real sleep instead of preventing sleep
The Mac really sleeps. That way the lid, keys and power button behave like on a Mac that is off: any of them "starts" it. Power usage stays minimal.

### No `lidwake`, no `sudo`
An earlier idea was to stop the lid from waking the Mac (`pmset lidwake 0`). That needs admin rights and doesn't match the desired behavior: a MacBook that is off (2016 and later) boots when you open the lid. PokerFace therefore needs no root rights at all.

### Skipping during the animation
While the lock screen is active, key presses often don't reach the app because of *Secure Input*. That's why there is a corner double-click in addition to pressing Escape twice. Mouse events go to the topmost window under the cursor.

### One-shot
After every run or cancel, the state is back to `idle`. No system setting is left changed. Only the sound is set back to its previous state.

## Private APIs

| Symbol | Source | Purpose | If it's missing |
|---|---|---|---|
| `SACLockScreenImmediate` | `/System/Library/PrivateFrameworks/login.framework` | Lock the screen immediately | Logs a message, doesn't lock |

Private APIs can change with any macOS update. A replacement using public APIs could be "require password immediately" combined with `pmset displaysleepnow`, but that turns the display off.
