<p align="center">
  <img src="docs/brand/banner.svg" alt="PokerFace: Bluffing is a feature." width="720">
</p>

# PokerFace ♠︎

**Your Mac never shows its hand.**

PokerFace is a tiny menu bar app for macOS that fakes a shutdown. Arm it, then use the normal **Apple menu → Shut Down…** and confirm the real macOS dialog. Instead of powering off, your apps disappear one by one, the screen goes black and dark, and mouse and keyboard do nothing. When someone presses Escape, PokerFace plays a fake boot: logo, progress bar, then the login screen. In reality the Mac never stopped running. Once you sign in, every app and window comes back exactly where you left it.

Interception stays armed until you switch it off, and even the menu bar icon can be hidden. PokerFace is free and open source under the [MIT License](LICENSE).

<p align="center">
  <img src="docs/screenshots/boot-screen.png" alt="Fake boot screen with a silver spade as its own image and a progress bar" width="640">
</p>

<p align="center"><em>The fake boot screen with <a href="docs/brand/spade.svg">your own image</a>. By default it shows the logo that macOS itself provides.</em></p>

> **Status: testing phase.** PokerFace has not been tried on many machines yet. See [Known limitations](#known-limitations) and [Testing](#testing).

---

## Contents

- [How it works](#how-it-works)
- [Requirements](#requirements)
- [Installation](#installation)
- [Usage](#usage)
- [Intercepting Shut Down and Restart](#intercepting-shut-down-and-restart)
- [Cancelling](#cancelling)
- [Shortcuts and URL scheme](#shortcuts-and-url-scheme)
- [Configuration](#configuration)
- [Testing](#testing)
- [Known limitations](#known-limitations)
- [Troubleshooting](#troubleshooting)
- [Under the hood](#under-the-hood)
- [Security and privacy](#security-and-privacy)
- [Project layout](#project-layout)
- [Help and contact](#help-and-contact)
- [Contributing](#contributing)
- [License and trademarks](#license-and-trademarks)

---

## How it works

```
 Apple menu → Shut Down… → "Shut Down"        or   ♠︎ menu → "Fake Shutdown Now"
 (only while "Intercept" is on)
       │
       ▼
 Real dialog closes, apps vanish one by one (they're only hidden)
       │
       ▼
 Screen fades to black, sound muted, keyboard backlight off, Dock / menu bar / cursor hidden
       │
       ├── Shut Down: display + keyboard backlight at 0 ── looks like it's off
       │       │   Mouse / keys do nothing. Press Escape to "switch it on"
       │       ▼
       └── Restart: stays black for a moment
               │
               ▼
 Black (~1.8 s) → logo or own image + progress bar (~13 s, stalls realistically)
       │
       ▼
 Black (~1 s) → the real macOS lock screen fades in
       │
       ▼
 Sign in → apps reappear one by one, minimized windows come back out of the Dock
```

## Requirements

| | |
|---|---|
| macOS | 13 Ventura or later (developed on macOS 26) |
| Processor | Apple silicon (M1 and later). Intel builds are not set up yet, see [Contributing](#contributing). |
| To build | Xcode or the Command Line Tools (`xcode-select --install`) |
| Account | A user account with a password, otherwise there is no lock screen |
| Permission | **Accessibility**, for intercepting the Apple menu and restoring minimized windows |

## Installation

Download the finished app or build it yourself. Later versions install from inside the app, see [Update](#update).

### Download

1. Download `PokerFace.zip` from the [latest release](https://github.com/idna001/PokerFace/releases/latest) and unpack it.
2. Move `PokerFace.app` to your Applications folder and open it.
3. macOS blocks it the first time, because PokerFace is not notarized by Apple. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
4. Continue with step 6 below.

### Build it yourself

**1. Install Apple's Command Line Tools** (skip this if you have Xcode). A window opens, confirm it and wait until it's done.

```bash
xcode-select --install
```

**2. Download the source code.**

```bash
git clone https://github.com/idna001/PokerFace.git
```

**3. Build the app.**

```bash
cd PokerFace && ./build.sh
```

**4. Copy it to your Applications folder.**

```bash
ditto PokerFace.app /Applications/PokerFace.app
```

**5. Start it.** A spade ♤ appears in the menu bar.

```bash
open /Applications/PokerFace.app
```

**6. Allow Accessibility access.** Click ♤ → **Intercept Shut Down & Restart**. macOS asks for permission: switch PokerFace on under **System Settings → Privacy & Security → Accessibility**, then click the menu item again. The spade is now filled ♠︎ and PokerFace is armed.

**7. Try it safely first.** ♤ → **Test: Boot Animation over Lock Screen** shows the fake boot without the shutdown part. Read [Cancelling](#cancelling) before your first real bluff, so you know the way out.

Something not working? See [Troubleshooting](#troubleshooting) or [get in touch](#help-and-contact).

### Update

PokerFace looks for a new version on GitHub shortly after it starts and then once a day. When there is one, you get a notification. Click it, or choose ♤ → **Install Update …**, and confirm. PokerFace downloads the new version, checks it, replaces itself and starts again. Nothing is installed without your click, and nothing pops up while your Mac pretends to be off.

To look right away, choose ♤ → **Check for Updates…**. To stop the daily check, untick **Check for Updates Automatically**.

**Accessibility after an update:** macOS treats every new version as a new app, so the permission has to be given again. If interception was on, PokerFace tells you, asks for the permission and arms itself again as soon as you allow it. **Until then, Shut Down really shuts down.**

The updater came with version 1.5.0. To update an older version, or one you changed yourself, quit PokerFace and run this in the `PokerFace` folder:

```bash
git pull && ./build.sh && ditto PokerFace.app /Applications/PokerFace.app && open /Applications/PokerFace.app
```

### Uninstall

Switch off ♤ → **Open at Login**, quit PokerFace and move it from Applications to the Trash. Then remove it from the Accessibility list.

### What the build script does

`build.sh` draws the app icon ([`tools/make-icon.swift`](tools/make-icon.swift)), compiles `main.swift` and `Updater.swift` with `swiftc`, creates the app bundle including its `Info.plist`, and signs it ad hoc (`codesign --sign -`). No Xcode project is needed.

### Launch at login

PokerFace adds itself to the login items the first time it starts (♤ → **Open at Login** switches it off again). It shows up under **System Settings → General → Login Items**.

### Other Macs

Copy `PokerFace.app` to the other Mac and put it in `/Applications`. If you transfer it via AirDrop, mail or a download, macOS marks it as quarantined. In that case, try to open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway**. (On macOS 14 and earlier, right-click → **Open** also works.)

## Usage

Once running, a spade appears in the menu bar. It's an outline (♤) normally and filled (♠︎) while interception is on.

| Menu item | What it does |
|---|---|
| **Fake Shutdown Now** | Starts the fake shutdown right away. |
| **Intercept Shut Down & Restart** | Arms PokerFace for the Apple menu (see below). Shows a checkmark while armed. |
| **Test: Boot Animation over Lock Screen** | Locks the Mac right away and plays the boot animation, without sleeping. Good for trying it out. |
| **Boot Image** | What the fake boot screen shows: the Apple logo from macOS (default) or your own image, see [Boot image](#boot-image). |
| **Open at Login** | Starts PokerFace when you sign in. On by default, switch it off here. |
| **Hide Menu Bar Icon** | Hides the spade. PokerFace keeps running. Open PokerFace again (Applications, Spotlight) or `pokerface://show` to bring it back. |
| **Check for Updates…** | Looks for a new version on GitHub. Turns into **Install Update …** when there is one. |
| **Check for Updates Automatically** | Checks once a day. On by default. |
| **Quit PokerFace** | Quits the app. |

The menu is in German when German is your Mac's preferred language, otherwise in English.

The first time PokerFace mutes the sound, macOS may ask whether it may send Apple events. That is only used for the volume.

### Boot image

By default, the fake boot screen shows the logo that macOS itself provides. To use your own picture, choose ♤ → **Boot Image** → **Own Image…**. PNG, SVG, PDF and other common formats work. The screen is black, so a transparent background looks best. PokerFace keeps a copy, so you can move or delete the original. **Apple Logo (from macOS)** switches back.

## Intercepting Shut Down and Restart

1. Click ♤ → **Intercept Shut Down & Restart**. The first time, macOS asks for **Accessibility** access. Allow PokerFace under **System Settings → Privacy & Security → Accessibility**, then switch the option on again.
2. The icon turns into a filled ♠︎.
3. Use the Apple menu as usual: **Shut Down…** or **Restart…**. The real macOS dialog appears, including its countdown and the "Reopen windows when logging back in" checkbox.
4. Click **Shut Down** / **Restart**, press **Return**, or simply wait for the countdown. PokerFace takes over instead of macOS:

| You chose | PokerFace does |
|---|---|
| Shut Down | Hides all apps one by one, fades to black, turns display and keyboard backlight to zero. The Mac stays awake but looks off: mouse and keys do nothing. Press **Escape** to "switch it on": the fake boot plays, then the lock screen appears. |
| Restart | Hides all apps, fades to black, then plays the fake boot right away. |
| "Reopen windows" ticked | Apps reappear after you sign in. |
| "Reopen windows" unticked | Apps stay hidden after you sign in (they're still running, click them in the Dock). |
| Cancel | Nothing. macOS behaves normally and interception stays armed. |

Interception stays armed after it was used, and PokerFace arms it again when it starts, until you switch it off in the menu (or with `pokerface://stop`). To get the old one-shot behaviour, set `Config.interceptOnce = true`.

Also intercepted: the **Shut Down** / **Restart** buttons in the dialog that appears when you press the power button, and on the login window.

## Cancelling

| When | How | Result |
|---|---|---|
| Screen is black | Hold **Control + Option** together for **3 seconds** | Back to the desktop, apps reappear |
| During the boot animation | Press **Escape twice** quickly (within 0.7 s) | Lock screen right away |
| During the boot animation (fallback) | **Double-click in the top-left corner** (150 × 150 pt). The cursor is hidden, so push your finger far to the top left first. | Lock screen right away |

> **About Escape:** If the Mac locked itself when going to sleep, the keyboard belongs to the lock screen's password field when it wakes. For security reasons macOS then doesn't pass key presses on to other apps (*Secure Input*). In that case only the corner double-click works. Mouse clicks always go to the topmost window, and that's the animation.

## Shortcuts and URL scheme

PokerFace registers the `pokerface://` URL scheme:

| URL | What it does |
|---|---|
| `pokerface://activate` | same as **Fake Shutdown Now** |
| `pokerface://restart` | fake restart right away |
| `pokerface://intercept` | switches interception on |
| `pokerface://test` | same as **Test: Boot Animation …** |
| `pokerface://stop` | switches interception off |
| `pokerface://hide` | hides the menu bar icon |
| `pokerface://show` | shows the menu bar icon again |
| `pokerface://update` | same as **Check for Updates…** |

**Shortcuts app:** create a new shortcut and add the **Open URLs** action with one of these URLs. Tip: add a **Set Focus** action before it, so no notifications show up on the lock screen. A Mac that has just booted wouldn't have any.

**Terminal:**

```bash
open "pokerface://intercept"
```

## Configuration

All timings and sizes live at the top of [`main.swift`](main.swift) in `enum Config`. After changing them, rebuild and replace the app in `/Applications`.

| Setting | Default | Meaning |
|---|---|---|
| `appHideInterval` | 0.4 s | Delay between hiding two apps |
| `maxHideDuration` | 6 s | Upper limit for hiding all apps |
| `appRestoreInterval` | 0.15 s | Delay between showing two apps again after sign-in |
| `fadeToBlack` | 2.5 s | Duration of the fade to black |
| `sleepDelay` | 2.5 s | Only with `sleepWhenOff`: time on black before the Mac goes to sleep |
| `restartBlack` | 2.5 s | Fake restart: time on black before the boot animation |
| `blackBeforeLogo` | 1.8 s | Black after waking, before the logo appears |
| `progressKeyframes` | 12.6 s | Progress bar curve as (time, progress) pairs, smoothly interpolated in between |
| `barAppearsAt` | 0.6 s | When the bar appears below the logo |
| `holdAfterFull` | 0.7 s | How long the full bar stays visible |
| `blackBeforeLogin` | 1.1 s | Black between the logo and the login screen |
| `revealFade` | 0.9 s | Fade-in of the lock screen |
| `secretHold` | 3 s | How long to hold Control + Option |
| `doubleEscapeWindow` | 0.7 s | Maximum gap between the two Escape presses |
| `cornerSize` | 150 pt | Size of the corner for the double-click skip |
| `sleepWhenOff` | `false` | `true`: really sleep after the fake shutdown (old behaviour; with "Require password immediately" the real lock screen then appears before the fake boot) |
| `interceptOnce` | `false` | `true`: interception switches off after one use |
| `darkEnforceInterval` | 0.5 s | How often cursor and keyboard backlight are forced off while black |
| `unminimizeDelay` | 0.6 s | Wait after the apps reappear before minimized windows are restored |
| `autoConfirmAfter` | 57 s | Take over before the dialog's 60-second countdown runs out |
| `updateFirstCheck` / `updateInterval` | 20 s / 24 h | First update check after the start, and the time between checks |

### Preview without locking

You can render the boot screen to a PNG without locking anything:

```bash
./PokerFace.app/Contents/MacOS/PokerFace --render preview.png 1470 956 0.45
```

The arguments are width, height (in points) and progress (0 to 1). Add a file as the last argument to preview your own image.

## Testing

Because the app takes over and locks the screen, there are no automated tests. Please go through this checklist by hand.

> ⚠️ **Save your work before testing interception.** If PokerFace fails to catch the dialog, your Mac really shuts down.

- [ ] **Test menu item:** the logo and progress bar appear *over* the lock screen, then the lock screen fades in.
- [ ] **Fake Shutdown Now, lid:** activate, close the lid, open it. The Mac really sleeps with the lid closed, so the real lock screen may show up before the boot animation. The desktop never flashes.
- [ ] **Fake Shutdown Now:** activate, move the mouse and press keys (nothing happens), then press Escape: boot animation, then lock screen.
- [ ] **Apple menu → Shut Down… → click "Shut Down"** while intercepting: apps vanish, black, backlights off.
- [ ] **Apple menu → Restart… → press Return** while intercepting: apps vanish, black, boot animation right away.
- [ ] **Dialog countdown:** open Shut Down…, wait. PokerFace takes over after about 57 s.
- [ ] **Cancel in the dialog:** nothing happens and the ♠︎ stays filled.
- [ ] **Sign in afterwards:** apps reappear. With "Reopen windows" unticked, they stay hidden.
- [ ] **Interception off:** Shut Down really shuts down (careful!).
- [ ] **Cancel while black:** hold Control + Option for 3 s. The desktop and apps come back, as do the Dock, menu bar, cursor and sound.
- [ ] **Escape twice** during the animation
- [ ] **Double-click top-left** during the animation
- [ ] **Stays armed:** after one run, Apple menu → Shut Down… is intercepted again.
- [ ] **Sound:** if sound was on before, it's on afterwards. If it was muted, it stays muted.
- [ ] **External display:** every screen is covered.
- [ ] **Boot image:** choose your own image, run the test, switch back to the Apple logo.
- [ ] **Update:** an older version offers the new one, installs it, starts again and asks for Accessibility access if it was armed.

The update check, download and swap can be tested without UI and without GitHub: build with `SWIFT_FLAGS="-D UPDATE_TEST"`, serve a release JSON on `127.0.0.1`, set `POKERFACE_FEED` to its URL and start the app binary with `--update-test`. Normal builds don't contain this switch.

Please report results as an issue, including your Mac model, macOS version and system language.

## Known limitations

A careful observer can tell the difference from a real shutdown and boot:

| Difference | Real shutdown / boot | PokerFace |
|---|---|---|
| Apps during shutdown | Quit, may ask to save | Only hidden, never ask |
| Touch ID on the lock screen | Only after entering the password | Works right away |
| Startup chime | Usually plays on Apple silicon (unless turned off) | No sound |
| Notifications on the lock screen | None | Possible, see the Focus tip above |
| After signing in | Apps relaunch (if "Reopen windows" is on) | Apps reappear instantly |
| Desktop icons during shutdown | Disappear | Stay until the screen is black |
| Holding the power button for 10 s | Mac starts | Forces a real shutdown, unsaved work is lost |
| Keyboard backlight | Off while booting | Kept off while black and during the boot animation, may flash briefly on wake |
| Battery | No drain | The Mac stays awake behind the black screen and keeps using power |

Not intercepted, these still really shut down or restart:

- **Control + Option + Command + Power** (shut down without a dialog) and **Control + Command + Power** (restart without a dialog)
- `sudo shutdown`, `sudo reboot`, software updates, MDM commands
- **Option** held while choosing Shut Down… / Restart… in the Apple menu (skips the dialog)

Also:

- **Button titles:** PokerFace recognizes the dialog's buttons by their English and German titles. Other system languages are not caught yet.
- **Accessibility permission after rebuilding:** the app is signed ad hoc, so macOS treats every new build as a different app. After rebuilding, remove PokerFace from the Accessibility list and add it again.
- **Animation over the lock screen:** the window sits one level above `CGShieldingWindowLevel`. This works on macOS 26 as designed, but Apple could prevent it in a future release. The *Test* menu item would then show the lock screen right away.
- **Locking** uses the undocumented function `SACLockScreenImmediate` from the private `login.framework`. It's the same function behind **Ctrl + Cmd + Q**. If it's missing, PokerFace only logs a message and doesn't lock.
- **Managed Macs (MDM):** company policies can control screen lock, sleep and Accessibility access differently, so behavior may vary.

## Troubleshooting

| Problem | Fix |
|---|---|
| The Mac really shut down while intercepting | Check System Settings → Privacy & Security → Accessibility. PokerFace must be listed and switched on. After a rebuild, remove it and add it again. Is your system language English or German? |
| "Intercept" won't stay ticked | Accessibility access is missing. PokerFace shows a hint with a button to open the settings. |
| Screen stays black and nothing happens | Hold Control + Option for 3 s. Or press Escape to start the fake boot. In an emergency, hold the power button for 10 s. |
| Lock screen shows up instead of the animation | macOS doesn't allow windows above the lock screen. Please open an issue with your macOS version. |
| Apps don't come back after signing in | "Reopen windows" was unticked in the dialog. Click the apps in the Dock or use Command + Tab. |
| Sound stays muted | Press a volume key or go to System Settings → Sound. Apple events permission may have been denied: System Settings → Privacy & Security → Automation. |
| "App is damaged" / won't open | Remove the quarantine flag: `xattr -dr com.apple.quarantine /Applications/PokerFace.app` |
| Mac doesn't go to sleep while "off" | That's intended: it stays awake and only looks off. Set `Config.sleepWhenOff = true` for a real sleep. |
| View the log | `log stream --predicate 'process == "PokerFace"'` |

## Under the hood

[`main.swift`](main.swift) holds the app, [`Updater.swift`](Updater.swift) the updates. AppKit only, no dependencies.

1. **Catching the dialog** (`ShutdownInterceptor`): while armed, a session event tap watches mouse clicks and the Return key. Every 0.5 s it also looks, via the Accessibility API, for a `loginwindow` window with a **Shut Down** or **Restart** button. If a click lands on such a button, Return is pressed in that dialog, or its countdown is about to end, the event is swallowed. PokerFace then reads the "Reopen windows" checkbox, presses the dialog's **Cancel** button, and starts its own fake.
2. **Hiding apps:** `NSRunningApplication.hide()` for every regular app, one after another. The list is remembered, and after the `com.apple.screenIsUnlocked` notification the apps are shown again in reverse order.
3. **Cover window** (`CoverWindow`): a borderless black window per screen. It sits at level `CGShieldingWindowLevel() + 1`, which is above the lock screen. It's visible on all Spaces and has `canBecomeVisibleWithoutLogin = true`. The cursor is hidden system-wide with `CGDisplayHideCursor`, after enabling the private `SetsCursorInBackground` connection property, so it stays hidden while the lock screen is in front. The keyboard backlight is switched off through the private `KeyboardBrightnessClient` (CoreBrightness) and restored afterwards.
4. **Kiosk mode:** while the screen is black, `NSApp.presentationOptions` hides the Dock and menu bar and blocks app switching, Force Quit, logging out and the Apple menu.
5. **Sound:** `set volume output muted` via `NSAppleScript`. The previous state is remembered and restored at the end.
6. **Looking off:** the display brightness goes to 0 through the private DisplayServices framework, and a power assertion keeps the Mac awake. Only with `Config.sleepWhenOff = true` does it really sleep (`/usr/bin/pmset sleepnow`).
7. **Switching on:** Escape starts the boot animation. So does `NSWorkspace.didWakeNotification`, if the Mac did sleep (e.g. lid closed) while pretending to be off.
8. **Lock:** `SACLockScreenImmediate()` is loaded via `dlopen`/`dlsym`, so the real lock screen is guaranteed to be underneath the animation.
9. **Boot animation** (`BootView`): the system's `applelogo` SF Symbol tinted white, or your own image (a copy in `~/Library/Application Support/PokerFace/boot-image`). The progress bar is interpolated between keyframes with smoothstep at 30 fps.
10. **Reveal:** the window fades out and the real lock screen appears underneath.

States: `idle → shuttingDown → armed → booting → idle`. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for details.

<img src="docs/screenshots/icon.png" alt="PokerFace app icon: a silver spade on a dark tile" width="128">

The app icon, the silver spade from the logo, is drawn by [`tools/make-icon.swift`](tools/make-icon.swift) using plain paths. SF Symbols may not be used in app icons.

## Security and privacy

- PokerFace **never asks for a password and never shows a fake login screen.** Signing in always happens on the real macOS lock screen.
- It collects no data. The only network access is the update check: it asks GitHub for the latest release, once a day if automatic checks are on. As with any request, GitHub sees your IP address.
- **Updates** are only installed if they come from this repository's releases, match the SHA-256 checksum GitHub publishes, and contain PokerFace with an intact signature. The app is signed ad hoc, so this protects against damaged downloads, but not against someone who controls the GitHub account.
- **Accessibility access** is used for two things: catching the shutdown dialog while interception is on, and bringing minimized windows back after you sign in. The event tap only looks at where you click and whether a key is Return or Enter. Nothing is recorded. When interception is off, the tap is removed.
- Other keyboard monitoring is only active while the cover window is visible. It only reacts to Control + Option and Escape.
- The cover window is **not a security boundary** and doesn't replace a screen lock. What protects the Mac is the real lock screen underneath.

## Project layout

```
.
├── main.swift              # the app
├── Updater.swift           # update check and installation
├── build.sh                # draws the icon, builds and signs PokerFace.app
├── tools/
│   ├── make-icon.swift     # draws the app icon
│   └── release.sh          # publishes a new version on GitHub
├── docs/
│   ├── ARCHITECTURE.md     # flow, states, design decisions
│   ├── brand/              # logo, README banner, social preview image
│   └── screenshots/        # images for this README
├── CHANGELOG.md
├── LICENSE
└── README.md
```

## Help and contact

Something doesn't work, looks wrong, or you have an idea? I'm happy to hear from you:

**[Write to me via the IDNA One contact form](https://idna-one.de/en/contact)** ([auf Deutsch](https://idna-one.de/de/contact))

It helps if you include your Mac model, macOS version, system language and what you did right before the problem. If you use GitHub, you can also [open an issue](https://github.com/idna001/PokerFace/issues).

## Contributing

Ideas and open items:

- Universal build (Intel + Apple silicon)
- Recognize the dialog in more system languages
- Optional startup chime
- A settings window instead of constants in code
- Match the look on more Mac models (logo size, bar position)
- Proper code signing, so Accessibility access survives updates

Pull requests and issues are welcome. For visual changes, please include before/after images (`--render` helps).

### Releasing a new version

1. Raise `VERSION` and `BUILD_NUMBER` in `build.sh`, add an entry to `CHANGELOG.md` and merge to `main`.
2. Run `tools/release.sh` on `main`. It builds the app and publishes it as a GitHub release (needs the [GitHub CLI](https://cli.github.com)).

Installed copies find it within a day.

## License and trademarks

PokerFace is open source under the [MIT License](LICENSE): you may use, change and share it, also commercially, as long as the copyright and license notice stays with it. It comes without any warranty.

Apple, the Apple logo and macOS are trademarks of Apple Inc. This project is not affiliated with or endorsed by Apple. The MIT License does not cover Apple's trademarks. PokerFace ships no Apple logo: the default boot screen shows the `applelogo` SF Symbol that is already part of macOS, drawn on your own Mac at runtime. Apple only allows limited use of symbols that depict its marks. If you build on PokerFace, check whether your use is acceptable, or use your own [boot image](#boot-image).
