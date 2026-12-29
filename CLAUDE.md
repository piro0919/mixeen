# CLAUDE.md (Mixeen)

How to work in this repository. The behaviour itself is documented elsewhere; do not restate it here.

## Where the truth lives

- **[SPEC.md](SPEC.md)**: what was decided and why, what was rejected, and what is still open.
  Change the text there before changing the implementation, not after

The layout follows Wacchi (`/Users/piro/Repository/wacchi`): Swift, no Xcode, `build.sh`,
`Localization.swift`, `Settings.swift`, `SelfTest.swift`. When something is missing here, look there first.

## Language

Commit messages, the README, docs and release notes are written in English.
Comments in the source, SPEC.md and the explanations inside shell scripts are in Japanese.

## Signing

Sign with the `Okigae Dev` certificate, as `/Users/piro/Repository/nonja/build.sh` does, not ad hoc.
Mixeen needs the system audio recording permission, and an ad hoc signature loses it on every build.

## Keep it small

The list shows the whole Mac on top, then an icon, a name, a slider and a mute button per app.
Do not add output switching, meters or an equalizer.

## Checking a change

- `./Mixeen.app/Contents/MacOS/Mixeen --selftest` after every build
- Audio changes are measured, not listened to: play `Tools/tone` into BlackHole and record it (see SPEC.md)
- Start the app with `open`, not from the shell. The permission belongs to whichever app launched it
- UI changes are compared against the real Control Center, side by side
