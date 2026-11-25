# PokerFace ♠︎

**Your Mac keeps a straight face: it looks off, but it never was.**

PokerFace is a tiny menu bar app for macOS. One click and your Mac pretends to shut down. The screen goes black and the Mac goes to sleep. The next time someone wakes it, PokerFace plays a fake boot: Apple logo, progress bar, then the login screen. In reality the Mac was only sleeping. Once you sign in, every app and window is exactly where you left it.

The mode only ever applies to **a single wake-up**. After that your Mac behaves completely normally again.

<p align="center">
  <img src="docs/screenshots/boot-screen.png" alt="Fake boot screen with Apple logo and progress bar" width="640">
</p>

> **Status: testing phase.** PokerFace has not been tried on many machines yet. See [Known limitations](#known-limitations) and [Testing](#testing).

---

## Contents

- [How it works](#how-it-works)
- [Requirements](#requirements)
- [Installation](#installation)
- [Usage](#usage)
- [Cancelling](#cancelling)
- [Shortcuts and URL scheme](#shortcuts-and-url-scheme)
- [Configuration](#configuration)
- [Testing](#testing)
- [Known limitations](#known-limitations)
- [Troubleshooting](#troubleshooting)
- [Under the hood](#under-the-hood)
- [Security and privacy](#security-and-privacy)
- [Project layout](#project-layout)
- [Contributing](#contributing)
- [License and trademarks](#license-and-trademarks)

---

## How it works

```
 "Fake Shutdown"
       │
       ▼
 Screen fades to black, sound muted, Dock / menu bar / cursor hidden
       │   (after ~4 s, or when you close the lid)
       ▼
 Mac goes to sleep  ── looks like it's off
       │
       │   Wake: open the lid, press a key or the power button
       ▼
 Black (~1.8 s) → Apple logo + progress bar (~13 s, stalls realistically)
       │
       ▼
 Black (~1 s) → the real macOS lock screen fades in
       │
       ▼
 Mode is off again. After signing in, everything is as you left it.
```

## Requirements

| | |
|---|---|
| macOS | 13 Ventura or later (developed on macOS 26) |
| Processor | Apple silicon (M1 and later). Intel builds are not set up yet, see [Contributing](#contributing). |
| To build | Xcode or the Command Line Tools (`xcode-select --install`) |
| Account | A user account with a password, otherwise there is no lock screen |

## Installation

### Build from source

```bash
git clone https://github.com/idna001/PokerFace.git
```

```bash
cd PokerFace && ./build.sh
```

```bash
ditto PokerFace.app /Applications/PokerFace.app
```

```bash
open /Applications/PokerFace.app
```

`build.sh` compiles `main.swift` with `swiftc`, creates the app bundle including its `Info.plist`, and signs it ad hoc (`codesign --sign -`). No Xcode project is needed.

### Launch at login

**System Settings → General → Login Items → "+"**, then pick `PokerFace.app`.

### Other Macs

Copy `PokerFace.app` to the other Mac and put it in `/Applications`. If you transfer it via AirDrop, mail or a download, macOS marks it as quarantined. In that case, open it the first time with right-click → **Open**.

## Usage

Once running, a spade icon (♠︎) appears in the menu bar:

| Menu item | What it does |
|---|---|
| **Fake Shutdown** | Starts the sequence above. Applies to exactly one wake-up. |
| **Test: Boot Animation over Lock Screen** | Locks the Mac right away and plays the boot animation, without sleeping. Good for trying it out. |
| **Quit PokerFace** | Quits the app. |

The menu is in German when German is your Mac's preferred language, otherwise in English.

The first time PokerFace mutes the sound, macOS may ask whether it may send Apple events. That is only used for the volume.

## Cancelling

| When | How | Result |
|---|---|---|
| Screen is black, Mac not asleep yet | Hold **Control + Option** together for **3 seconds** | Back to the normal desktop |
| During the boot animation | Press **Escape twice** quickly (within 0.7 s) | Lock screen right away |
| During the boot animation (fallback) | **Double-click in the top-left corner** (150 × 150 pt). The cursor is hidden, so push your finger far to the top left first. | Lock screen right away |

> **About Escape:** If the Mac locked itself when going to sleep, the keyboard belongs to the lock screen's password field when it wakes. For security reasons macOS then doesn't pass key presses on to other apps (*Secure Input*). In that case only the corner double-click works. Mouse clicks always go to the topmost window, and that's the animation.

## Shortcuts and URL scheme

PokerFace registers the `pokerface://` URL scheme:

| URL | What it does |
|---|---|
| `pokerface://activate` | same as **Fake Shutdown** |
| `pokerface://test` | same as **Test: Boot Animation …** |

**Shortcuts app:** create a new shortcut and add the **Open URLs** action with `pokerface://activate`. Tip: add a **Set Focus** action before it, so no notifications show up on the lock screen. A Mac that has just booted wouldn't have any.

**Terminal:**

```bash
open "pokerface://activate"
```

## Configuration

All timings and sizes live at the top of [`main.swift`](main.swift) in `enum Config`. After changing them, rebuild and replace the app in `/Applications`.

| Setting | Default | Meaning |
|---|---|---|
| `fadeToBlack` | 1.2 s | Duration of the fade to black |
| `sleepDelay` | 2.5 s | Time on black before the Mac goes to sleep by itself |
| `blackBeforeLogo` | 1.8 s | Black after waking, before the logo appears |
| `progressKeyframes` | 12.6 s | Progress bar curve as (time, progress) pairs, smoothly interpolated in between |
| `barAppearsAt` | 0.6 s | When the bar appears below the logo |
| `holdAfterFull` | 0.7 s | How long the full bar stays visible |
| `blackBeforeLogin` | 1.1 s | Black between the logo and the login screen |
| `revealFade` | 0.9 s | Fade-in of the lock screen |
| `secretHold` | 3 s | How long to hold Control + Option |
| `doubleEscapeWindow` | 0.7 s | Maximum gap between the two Escape presses |
| `cornerSize` | 150 pt | Size of the corner for the double-click skip |

### Preview without locking

You can render the boot screen to a PNG without locking anything:

```bash
./PokerFace.app/Contents/MacOS/PokerFace --render preview.png 1470 956 0.45
```

The arguments are width, height (in points) and progress (0 to 1).

## Testing

Because the app locks the screen and puts the Mac to sleep, there are no automated tests. Please go through this checklist by hand:

- [ ] **Test menu item:** the logo and progress bar appear *over* the lock screen, then the lock screen fades in.
- [ ] **Full run, lid:** activate, close the lid, open it. The boot animation appears and the desktop never flashes.
- [ ] **Full run, key / power button:** activate, wait for sleep, press a key.
- [ ] **Cancel before sleep:** hold Control + Option for 3 s. The desktop comes back, and the Dock, menu bar, cursor and sound are restored.
- [ ] **Escape twice** during the animation
- [ ] **Double-click top-left** during the animation
- [ ] **One-shot:** after one run, the Mac sleeps and wakes completely normally again.
- [ ] **Sound:** if sound was on before, it's on afterwards. If it was muted, it stays muted.
- [ ] **External display:** every screen is covered.

Please report results as an issue, including your Mac model and macOS version.

## Known limitations

A careful observer can tell the difference from a real boot:

| Difference | Real boot | PokerFace |
|---|---|---|
| Touch ID on the lock screen | Only after entering the password | Works right away |
| Startup chime | Usually plays on Apple silicon (unless turned off) | No sound |
| Notifications on the lock screen | None | Possible, see the Focus tip above |
| After signing in | Apps closed (unless "Reopen windows" is on) | Everything still open |
| Holding the power button for 10 s | Mac starts | Forces a real shutdown, unsaved work is lost |
| Keyboard backlight | Off while booting | May light up briefly on wake |
| Battery | No drain | Sleep uses very little power |

Also:

- **Animation over the lock screen:** the window sits one level above `CGShieldingWindowLevel`. This works on macOS 26 as designed, but Apple could prevent it in a future release. The *Test* menu item would then show the lock screen right away.
- **Locking** uses the undocumented function `SACLockScreenImmediate` from the private `login.framework`. It's the same function behind **Ctrl + Cmd + Q**. If it's missing, PokerFace only logs a message and doesn't lock.
- **Managed Macs (MDM):** company policies can control screen lock and sleep differently, so behavior may vary.

## Troubleshooting

| Problem | Fix |
|---|---|
| Screen stays black and nothing happens | Hold Control + Option for 3 s. The next wake ends the mode at the latest. In an emergency, hold the power button for 10 s. |
| Lock screen shows up instead of the animation | macOS doesn't allow windows above the lock screen. Please open an issue with your macOS version. |
| Sound stays muted | Press a volume key or go to System Settings → Sound. Apple events permission may have been denied: System Settings → Privacy & Security → Automation. |
| "App is damaged" / won't open | Remove the quarantine flag: `xattr -dr com.apple.quarantine /Applications/PokerFace.app` |
| Mac doesn't go to sleep after activating | Something is preventing sleep (e.g. Amphetamine, a presentation, a running download). Just close the lid. |
| View the log | `log stream --predicate 'process == "PokerFace"'` |

## Under the hood

One file, [`main.swift`](main.swift), AppKit only, no dependencies.

1. **Cover window** (`CoverWindow`): a borderless black window per screen. It sits at level `CGShieldingWindowLevel() + 1`, which is above the lock screen. It's visible on all Spaces and has `canBecomeVisibleWithoutLogin = true`. The cursor is hidden with a blank `NSCursor` image and `NSCursor.hide()`.
2. **Kiosk mode:** while the screen is black, `NSApp.presentationOptions` hides the Dock and menu bar and blocks app switching, Force Quit, logging out and the Apple menu.
3. **Sound:** `set volume output muted` via `NSAppleScript`. The previous state is remembered and restored at the end.
4. **Sleep:** `/usr/bin/pmset sleepnow`. This needs no admin rights.
5. **Wake:** `NSWorkspace.didWakeNotification` starts the boot animation, but only if the mode is armed.
6. **Lock:** `SACLockScreenImmediate()` is loaded via `dlopen`/`dlsym`, so the real lock screen is guaranteed to be underneath the animation.
7. **Boot animation** (`BootView`): the `applelogo` SF Symbol tinted white. The progress bar is interpolated between keyframes with smoothstep at 30 fps.
8. **Reveal:** the window fades out and the real lock screen appears underneath. The state goes back to `idle`.

States: `idle → armed → booting → idle` (or `armed → idle` via the secret cancel). See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for details.

## Security and privacy

- PokerFace **never asks for a password and never shows a fake login screen.** Signing in always happens on the real macOS lock screen.
- It collects and sends no data, and it has no network access.
- Keyboard monitoring is only active while the cover window is visible. It only reacts to Control + Option and Escape.
- The cover window is **not a security boundary** and doesn't replace a screen lock. What protects the Mac is the real lock screen underneath.

## Project layout

```
.
├── main.swift            # the whole app
├── build.sh              # builds and signs PokerFace.app
├── docs/
│   ├── ARCHITECTURE.md   # flow, states, design decisions
│   └── screenshots/      # images for this README
├── CHANGELOG.md
├── LICENSE
└── README.md
```

## Contributing

Ideas and open items:

- Universal build (Intel + Apple silicon)
- Optional startup chime
- Suppress the keyboard backlight on wake
- A settings window instead of constants in code
- Match the look on more Mac models (logo size, bar position)
- A proper app icon

Pull requests and issues are welcome. For visual changes, please include before/after images (`--render` helps).

## License and trademarks

The source code is released under the [MIT License](LICENSE).

Apple, the Apple logo and macOS are trademarks of Apple Inc. This project is not affiliated with or endorsed by Apple. The logo is drawn at runtime from the system's `applelogo` SF Symbol and is **not** included in this repository. The SF Symbols license only allows limited use of symbols that depict Apple marks. Before publishing, check whether this use is acceptable, or make the logo optional or replaceable.
