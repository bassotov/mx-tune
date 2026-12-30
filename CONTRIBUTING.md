# Contributing

Issues and pull requests are welcome. This is a small project, so keep changes small too.

## Try another mouse

The most useful report is a device that works, or one that does not. Open an issue with:

- the mouse's name and its product ID (System Information → Bluetooth shows it for a connected device)
- what worked and what did not
- the log lines from `log stream --predicate 'subsystem == "dev.pasha.mxtune"'` while the mouse connects

## Build

```sh
swift build                 # menu bar app, debug
cd Droplet && droppykit build   # the droplet; needs the droppykit command from DroppyKit
```

You need macOS 26 and a Swift 6.2 toolchain. `scripts/install.sh` builds, signs and installs the menu bar app, and relaunches it, so quit it first if you are testing a change.

## Code

- `Sources/MXTune/` is the standalone app. Most of it is shared with the droplet: the files in `Droplet/Sources/Mxtune/` that are symlinks must stay symlinks, and edits go to the originals.
- Keep the shared files free of `DroppyKit` imports. Only `MxtuneDroplet.swift` and `MxtuneSettings.swift` may use it.
- The package builds in Swift 5 language mode.
- Only one copy (menu bar app or droplet) gets the mouse at a time. Quit the other one before you test a change, or yours will sit waiting.
- If you touch how buttons are taken, released or handed back, run `swift test` and `scripts/handover-test/run.sh`.

## Licence

By contributing you agree that your contribution is licensed under the MIT licence in [LICENSE](LICENSE).
