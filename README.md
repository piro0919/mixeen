<img src="assets/AppIcon.png" width="128" alt="">

# Mixeen

A tiny macOS menu bar app that sets the volume of each app separately, and of the
whole Mac. Click the icon and the Mac comes first, then the apps that are making
sound right now, one row each: an icon, a name, a slider and a mute button. That
is all there is.

- Only apps that are playing are listed. An app that stops stays in the list,
  dimmed, for five minutes, so you can still adjust something you paused
- Volumes are remembered, and apply from the first moment an app plays again
- Unmuting an app, or moving its slider, brings it back. Mutes are remembered too
- An app left at full volume is not touched at all. Mixeen only handles the
  sound of the apps you turn down or mute

The top row is the volume of the whole Mac, the same one the volume keys change.
On an output that has no volume of its own, such as a Multi-Output Device, that
row is dimmed and cannot be moved.

There is no output switching and no equalizer.
The app rows only turn apps down; they never make one louder than it was.

## Install

```bash
brew install --cask piro0919/tap/mixeen
```

Or download the DMG from [Releases](https://github.com/piro0919/mixeen/releases/latest)
and drag Mixeen into Applications. Apple silicon, macOS 14.2 or later.

The first launch is blocked: Mixeen is signed with a self-signed certificate, not
an Apple Developer ID. Open System Settings → Privacy & Security, scroll to the
bottom and click Open Anyway. You only do this once.

## Build

Building needs the macOS 27 SDK. Xcode is not required: the Command Line Tools
for macOS 27 are enough. Sparkle, used for updates, is fetched into `Vendor/` on
the first build.

```bash
./build.sh
open Mixeen.app
```

The build signs with a certificate named `Okigae Dev`. Set `MIXEEN_SIGN_IDENTITY`
to use another one. Without a certificate it falls back to an ad hoc signature,
and macOS then asks for permission again after every build.

## Permission

macOS asks once to allow system audio recording. Mixeen needs it to take the
sound of an app you turned down and play it back quieter. Nothing is saved or
sent anywhere. To change the answer later, open System Settings → Privacy &
Security → Screen & System Audio Recording.

If Mixeen quits or crashes, every app goes back to its own volume.

Mixeen checks the permission again only when you open the list. If you withdraw
it, quit Mixeen as well.

## Settings

Right-click the icon for Settings and Quit. The settings window has launch at
login, the language (Japanese / English), checking for updates, and the version.

The language follows the system: Japanese on a Japanese Mac, English everywhere
else.

Mixeen looks for a new version once, when it starts. That is the only time it
goes online by itself.

## Good to know

- An app that keeps an audio stream open while silent counts as playing, because
  that is what macOS reports
- When you start turning an app down from full volume, its sound skips once by a
  few milliseconds as Mixeen takes over
- On an output with more than two channels that is part of a Multi-Output Device,
  an app you turn down is mixed to stereo

- An app that sends different sound to two devices at once, such as DJ software
  with a separate cue output, has both mixed together while it is turned down
- It has only been used on macOS 27 so far. Bluetooth headphones and turning down
  an app during a call are untested

## Checking it

```bash
./Mixeen.app/Contents/MacOS/Mixeen --selftest
```

`--settings` opens the app with its settings window. `--probe` prints the apps macOS says are using audio, and `Tools/tone` builds
small apps that play a test tone to a chosen device.

The app icon is drawn from `assets/icon-source.png` by `Tools/make-icon.py`.

## Landing page

`lp/` holds the site for <https://mixeen.kkweb.io>: Next.js with next-intl, in
Japanese and English.

```bash
pnpm install
pnpm lp:dev
```

## License

MIT
