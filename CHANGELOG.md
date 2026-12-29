# Changelog

Notable changes to Mixeen. `release.sh` publishes the section for the version being released as
its release notes, and stops if that section is missing or empty — so before releasing, rename
`Unreleased` to `[x.y.z] - YYYY-MM-DD` and commit.

## [0.2.0] - 2026-12-30

- The volume of the whole Mac is the top row of the list, with its own mute button. It is the same
  volume the keyboard and Control Center change, and it is there even when no app is playing

## [0.1.0] - 2026-12-30

First release.

- Set the volume of each app separately from the menu bar. Only apps that are playing are
  listed, and an app that stops stays for five minutes
- Mute an app and bring it back at the volume it had
- Volumes and mutes are remembered, and apply from the first moment an app plays again
- Settings window: launch at login, language (Japanese / English), checking for updates, and the
  version
- Checks for a new version once at launch, and shows a window only when there is one
