# Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.6.0] – 2026-12-23

### Added
- **Boot Image** menu: show your own picture on the fake boot screen instead of the Apple logo. The default is still the logo macOS provides.
- README: download instructions for the finished app.

### Changed
- PokerFace is now public as open source under the MIT License.
- The README screenshot shows the PokerFace spade, so the repository no longer shows the Apple logo in its images.

## [1.5.0] – 2026-12-23

### Added
- **Updates from inside the app:** PokerFace checks GitHub once a day, shows a notification when there is a new version, and after a click downloads, checks and installs it and starts again. Also in the menu (**Check for Updates…**, **Check for Updates Automatically**) and as `pokerface://update`.
- After an update, PokerFace says when the Accessibility permission has to be given again, and arms itself as soon as it has it.
- `tools/release.sh` publishes a version as a GitHub release.

### Fixed
- README: three default timings were still those from before 1.4.0.

## [1.4.1] – 2026-12-23

### Added
- PokerFace logo with the slogan "Bluffing is a feature.": README banner and a social preview image in `docs/brand/`.
- README: step-by-step installation, update and uninstall instructions, and a contact section with a link to the IDNA One contact form.

### Changed
- New app icon: the silver spade from the logo on a dark tile, replacing the ace on green felt.

### Fixed
- README and architecture notes still described real sleep and one-shot interception. They now match the current behavior, including what Accessibility access is used for.

## [1.4.0] – 2026-11-26

### Added
- **Open at Login** menu item; PokerFace registers itself as a login item on first start.
- While "off", display brightness goes to zero and the Mac is kept awake (`Config.sleepWhenOff = false`).

### Changed
- Fake shutdown no longer puts the Mac to sleep. Mouse moves and key presses do nothing; only **Escape** starts the fake boot, followed by the lock screen. Before, with "Require password immediately", any input woke the Mac straight into the real lock screen and the boot animation only showed after signing in.
- The fake shutdown is slower: apps disappear 0.4 s apart, a pause on the empty desktop, a 2.5 s fade to black.

## [1.3.0] – 2026-11-26

### Added
- **Hide Menu Bar Icon:** hides the spade while PokerFace keeps running. Open PokerFace again or use `pokerface://show` to bring it back (`pokerface://hide` hides it).
- Keyboard backlight is switched fully off while the Mac pretends to be off, and restored afterwards. Key presses no longer light it up.
- Minimized windows are restored after signing in, together with the hidden apps (needs Accessibility access).
- `pokerface://stop` switches interception off.

### Changed
- **Interception stays armed** after a fake shutdown or restart, and is armed again when PokerFace starts (`Config.interceptOnce` is now `false`).

### Fixed
- The mouse pointer stayed visible on the black screen. It is now hidden system-wide.
- Apps stayed hidden when the Mac was unlocked (e.g. with Touch ID) while the boot animation was still playing.

## [1.2.0] – 2026-11-26

### Added
- **Intercept Shut Down & Restart:** while armed, the real Apple menu dialog is caught (click on Shut Down / Restart, Return, or the 60-second countdown). PokerFace cancels it and fakes the shutdown or restart instead. Needs Accessibility access, switches itself off after one use.
- Fake restart: the boot animation plays right away, without sleep (`pokerface://restart`).
- Apps are hidden one by one during the fake shutdown and reappear after signing in, following the dialog's "Reopen windows" checkbox.
- App icon: an ace of spades on green poker felt, drawn by `tools/make-icon.swift`.
- `pokerface://intercept` to arm interception from Shortcuts.

### Changed
- Menu bar spade is filled while interception is armed.
- Cancelling with Control + Option also brings the hidden apps back.

## [1.1.0] – 2026-11-25

### Changed
- Renamed from ScheinAus to **PokerFace**. This changes the app name, bundle identifier (`io.github.idna001.pokerface`) and URL scheme (`pokerface://activate`, `pokerface://test`).
- Menu bar icon is now a spade.
- README, documentation and code comments are now in English.

### Added
- Menu titles in English and German, chosen by the system language.

## [1.0.0] – 2026-11-25

### Added
- Menu bar app with **Fake Shutdown** and a test mode
- Fade to black, kiosk mode, muted sound, automatic sleep
- Fake boot after waking: Apple logo, realistically stalling progress bar, then the real lock screen
- Secret cancel before sleep: hold Control + Option for 3 s
- Skip the animation: press Escape twice, or double-click in the top-left corner
- URL scheme for use from the Shortcuts app
- `--render` to create a PNG preview of the boot screen
- Build script, no Xcode project needed
