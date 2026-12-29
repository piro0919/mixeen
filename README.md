# Mixeen

A tiny macOS menu bar app that sets the volume of each app separately. Click the
icon and the apps that are making sound right now are listed, one row each: an
icon, a name and a slider. That is all there is.

- Only apps that are playing are listed. An app that stops stays in the list,
  dimmed, for five minutes, so you can still adjust something you paused
- Volumes are remembered, and apply from the first moment an app plays again
- An app left at full volume is not touched at all. Mixeen only handles the
  sound of the apps you turn down

There is no mute button, no master volume, no output switching and no equalizer.
Mixeen only turns apps down; it never makes one louder than it was.

## Build

There is no download yet, so build it yourself. Mixeen runs on Apple Silicon with
macOS 14.2 or later, but building it needs the macOS 27 SDK. Xcode is not
required: the Command Line Tools for macOS 27 are enough.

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

## Right-click menu

Launch at Login, and Quit.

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

`--probe` prints the apps macOS says are using audio, and `Tools/tone` builds
small apps that play a test tone to a chosen device.

## License

MIT
