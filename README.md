# MX Tune

A small macOS app that tunes and remaps a Logitech MX Master 4 over Bluetooth, so you can quit Logi Options+.

![MX Tune in Droppy's notch: the mouse, speed presets and haptic strength](Droplet/Assets/Screenshot-2.png)

MX Tune talks to the mouse directly with Logitech's HID++ 2.0 protocol. It sets pointer speed, the scroll wheel and haptics, and it remaps the buttons, including per-app overrides. It also plays haptic ticks as you move between slices of [Droppy](https://getdroppy.app)'s Action Ring. It needs no Logitech software, makes no network connections and keeps its settings in one JSON file.

It runs two ways: as a standalone menu bar app, or as a droplet inside Droppy. Pick one. See [Install](#install).

## Why I made this

I bought a new mouse, an MX Master 4 SE. I wanted to remap one button and adjust the sensitivity.

Instead I downloaded a 2 GB Mac app. It installed plugins along with it, and I ended up keeping three Logitech apps, about 5 GB altogether, running in the background... just for one button remap.

So I wiped it and made a simple Swift app to handle the button and the sensitivity. It's 3.4 MB on disk and uses about 38 MB of memory while it runs.

Then I thought: well, this looks like a nice plugin, maybe I can make it look better. And then: why should it be a separate app at all? I already use Droppy to replace a bunch of apps with one. So I made it a droplet too.

I ended up with a super light MX Master fine-tuning app that replaces Logi Options+, which does way more than I need. Maybe you'll like it too ;)

## What it looks like

<table>
  <tr>
    <td width="50%"><img src="Droplet/Assets/Screenshot-1.png" alt="The MX Tune widget on Droppy's island on an external display"></td>
    <td width="50%"><img src="docs/screenshots/03-shelf.png" alt="The MX Tune widget in the notch of a MacBook"></td>
  </tr>
  <tr>
    <td>On an external display, as Droppy's island.</td>
    <td>On a MacBook, under the notch.</td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/01-buttons.png" alt="Every button on the mouse drawing, each with its own action"></td>
    <td><img src="docs/screenshots/02-tuning.png" alt="Speed presets, the scroll wheel and haptics in settings"></td>
  </tr>
  <tr>
    <td>Every button, drawn on the real mouse shape. Click one to remap it.</td>
    <td>Speed presets, SmartShift and haptic strength in Droppy's settings.</td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/04-menubar.png" alt="MX Tune's standalone menu bar panel"></td>
    <td><img src="Droplet/Assets/Screenshot-3.png" alt="Tapping a button on the shelf opens Droppy's menu of actions"></td>
  </tr>
  <tr>
    <td>No Droppy? The same controls live in the menu bar.</td>
    <td>Remap on the spot: tap a button, pick an action.</td>
  </tr>
</table>

![MX Tune's settings in Droppy: speed, scroll wheel and haptics](Droplet/Assets/Screenshot-4.png)

## Features

- **Pointer speed.** DPI from 200 to 8000 in steps of 50 (the range and step come from the mouse).
- **Scroll wheel.** SmartShift on or off, the free-spin threshold, and the ratchet force.
- **Scroll every notch.** Off unless you switch it on. macOS turns a slow single notch into a tenth of a line, and a smooth-scrolling app on top (Droppy's Liquid Mouse, for one) can shrink that to nothing, so the page moves only every few notches. With this on, MX Tune takes the wheel from macOS and scrolls a set number of lines (1 to 10, 3 to start) for every notch. Smooth scrolling still glides each one.
- **Haptics.** Haptic feedback on or off and its strength, on mice with a haptic motor (the MX Master 4 thumb panel). Changing the strength plays a pulse so you can feel it.
- **Button remapping.** Six controls can be remapped: middle click, back, forward, the gesture button, the wheel mode button and the haptic thumb panel. Each can do one of these:
  - leave the button alone (the mouse does what it does by itself)
  - do nothing
  - send a mouse button (middle, back, forward)
  - send a keyboard shortcut (the menu bar app can record one)
  - open Mission Control, App Exposé or Show Desktop
  - go to the previous or next Space
- **Per-app overrides.** Give a control a different action while a specific app is frontmost. Useful if you set back and forward to ⌘[ and ⌘]: those mean outdent and indent in Xcode, VS Code and Cursor, so give them other shortcuts there. Overrides live in the config file, and the [example](#configuration) has Xcode's.
- **Nothing changes until you say so.** Every button starts on Default, so the mouse works as before until you pick an action. To open Droppy's Action Ring, set the gesture button to "Mouse forward button" (mouse button 5).
- **Haptic ticks for Droppy's Action Ring.** With Droppy running and haptics on, the mouse ticks each time the pointer moves into a new slice of the open ring. See [How it works](#how-it-works) for how this is done and its limits.
- **Survives reconnects.** The mouse forgets DPI, wheel and button settings when it sleeps or reconnects. MX Tune applies them again on every connect and wake.
- **Battery level** in the panel and on the shelf widget.
- **Clean exit.** When MX Tune quits, every button goes back to the mouse.

## Supported devices

| Device | Connection | Status |
| --- | --- | --- |
| MX Master 4 SE (product ID `0xB042`) | Bluetooth LE | Tested |
| MX Master 4 | Bluetooth LE | Untested |
| Other Logitech MX mice with HID++ 2.0 | Bluetooth LE | Untested, partial at best |

For another mouse, MX Tune shows only the features and buttons the mouse reports. It skips any mouse that lacks adjustable DPI (`0x2201`) or reprogrammable controls (`0x1B04`). Mice without a haptic motor get no haptics section. The mouse drawing appears only when the mouse reports the haptic thumb panel; other mice get a plain list of buttons.

Not supported: the Logi Bolt and Unifying receivers. MX Tune addresses the mouse directly over Bluetooth.

If you try another mouse, please open an issue with what worked. See [CONTRIBUTING.md](CONTRIBUTING.md).

Requirements: macOS 26 (the UI uses Liquid Glass) and a Swift 6.2 toolchain (Xcode 26 or newer). `scripts/install.sh` builds for Apple silicon only.

Do not run MX Tune next to Logi Options+. Both want to control the same buttons and settings, so quit Options+ first.

## Install

Both options build from source. There are no prebuilt or notarized releases.

### Menu bar app

```sh
git clone https://gitlab.com/bassotov/mx-tune.git
cd mx-tune
./scripts/install.sh
```

The script builds a release binary, signs `MX Tune.app`, quits any running copy, installs to `~/Applications` and opens it. The app lives in the menu bar and has no Dock icon. The panel has an "Open at login" switch.

Signing: the script uses the first "Apple Development" identity in your keychain, or the one in `SIGN_IDENTITY`:

```sh
SIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./scripts/install.sh
```

With no identity it signs ad hoc. macOS ties the Accessibility grant to the code signature, so an ad hoc build needs the grant again after every rebuild. A free Apple Development certificate (Xcode, Settings, Accounts) avoids that.

### Droppy droplet

You need [Droppy](https://getdroppy.app) (a release that ships DroppyKit 1.36; `minAppVersion` in `Droplet/droplet.json` names the first one) and [DroppyKit](https://gitlab.com/droppyformac1/droppykit) for its `droppykit` command.

```sh
git clone https://gitlab.com/droppyformac1/droppykit.git
export PATH="$PWD/droppykit/Scripts:$PATH"

git clone https://gitlab.com/bassotov/mx-tune.git
cd mx-tune/Droplet
droppykit build
```

That writes `Droplet/.build/Mxtune.droplet`. Drag it onto Droppy, in Settings → Store → Local droplets. Droppy asks before it runs a build it did not sign. Then open the shelf, press the grid button and pick MX Tune to add the widget. Its settings page is in Droppy's Settings.

The droplet's shelf widget is where you use it: tap a button on the mouse to remap it in Droppy's menu, pick Slow, Normal or Fast, switch haptics, with the battery in the header. Its settings pane has the detail: every button, the current speed and the three preset speeds, the wheel and haptic strength. The pane picks from the preset actions; recording a custom shortcut is a menu bar app feature, so for the droplet put custom shortcuts in the config file.

You only need one. If the menu bar app and the droplet are both running, the first to start takes the mouse, so a press never fires twice. The other one says who has it and takes over within a few seconds once that copy quits.

The icon in `Droplet/.droppykit/Mxtune.icon` is only for local builds. The icon for a Droppy Store listing is made by Droppy, and a Store submission does not carry one.

More in [Droplet/README.md](Droplet/README.md).

## Permissions

macOS asks for two permissions, for MX Tune or, in droplet mode, for Droppy:

- **Input Monitoring.** Opening the mouse's HID interface counts as listening to input devices, so macOS requires it. MX Tune uses it only to exchange HID++ messages with the mouse.
- **Accessibility.** Needed to post the keyboard shortcuts and mouse clicks your remapped buttons send. Without it macOS drops them. DPI, wheel and haptics settings do not depend on it.

The panel shows a Permissions card with an Open button until both are granted. MX Tune polls for both and picks them up as soon as they are granted.

## Configuration

Everything you set in the UI is saved to:

```
~/Library/Application Support/MX Tune/config.json
```

The menu bar app has a "Config file" button that reveals it in Finder. The file is read at launch and again when the panel (or the droplet's settings page) opens, so edit it, then reopen the panel. There is no file watcher, and changing a setting in the UI rewrites the whole file.

```json
{
  "dpi": 1500,
  "wheel": { "smartShift": true, "sensitivity": 12, "force": 65 },
  "haptics": { "enabled": true, "level": 40 },
  "ringTicks": true,
  "buttons": {
    "back": { "shortcut": { "_0": { "display": "⌘[", "keyCode": 33, "modifiers": 1048576 } } },
    "forward": { "shortcut": { "_0": { "display": "⌘]", "keyCode": 30, "modifiers": 1048576 } } },
    "gesture": { "mouseButton": { "_0": 4 } },
    "hapticPanel": { "missionControl": {} }
  },
  "appOverrides": {
    "com.apple.dt.Xcode": {
      "back": { "shortcut": { "_0": { "display": "⌃⌘←", "keyCode": 123, "modifiers": 1310720 } } },
      "forward": { "shortcut": { "_0": { "display": "⌃⌘→", "keyCode": 124, "modifiers": 1310720 } } }
    }
  }
}
```

| Key | Meaning |
| --- | --- |
| `dpi` | Pointer speed. Leave it out and MX Tune does not set it. |
| `wheel` | `smartShift` (on or off), `sensitivity` (free-spin threshold, 1 to 50), `force` (ratchet force, 1 to 100). |
| `scrollLines` | Scroll every notch: lines per notch, 1 to 10. Leave it out and macOS reads the wheel itself. |
| `haptics` | `enabled`, and `level` (strength, 1 to 100). |
| `ringTicks` | Haptic ticks across Droppy's Action Ring. On unless set to `false`. |
| `buttons` | Control name to action. A control you leave out is not touched. |
| `appOverrides` | App bundle ID to control name to action. Wins over `buttons` while that app is frontmost. |

Control names: `middle`, `back`, `forward`, `gesture`, `modeShift`, `hapticPanel`.

Actions are written the way Swift encodes them, so the payload sits under a `_0` key:

| Action | JSON |
| --- | --- |
| Leave the button alone | `{ "native": {} }` |
| Swallow the press | `{ "nothing": {} }` |
| Mouse button | `{ "mouseButton": { "_0": 2 } }`: 2 is middle, 3 back, 4 forward |
| Keyboard shortcut | `{ "shortcut": { "_0": { "keyCode": 33, "modifiers": 1048576, "display": "⌘[" } } }` |
| System actions | `{ "missionControl": {} }`, `{ "appExpose": {} }`, `{ "showDesktop": {} }`, `{ "spaceLeft": {} }`, `{ "spaceRight": {} }` |

For a shortcut, `keyCode` is a macOS virtual key code, `modifiers` is the sum of shift `131072`, control `262144`, option `524288` and command `1048576`, and `display` is only the label shown in the UI. The easiest way to get one right is to record it in the menu bar app ("Record shortcut…" in a button's menu) and copy it from the file.

Find an app's bundle ID with `osascript -e 'id of app "Xcode"'`.

Keep `buttons` and `appOverrides` in the file, even as `{}`. If the file does not parse, MX Tune ignores it and uses the defaults, and the next change from the UI overwrites it.

`previous Space` and `next Space` send ⌃← and ⌃→, so macOS's own "Move left a space" and "Move right a space" shortcuts must be enabled.

## How it works

MX Tune finds the mouse with `IOHIDManager`, matching Logitech's vendor ID `0x046D` and the vendor usage page `0xFF43` (usage `0x0202`, the HID++ long-report collection). It then speaks HID++ 2.0 to the mouse directly, with device index `0xFF`, which is how a Bluetooth LE mouse is addressed.

Each setting is a HID++ feature, looked up by ID on the device:

| Feature | ID | Used for |
| --- | --- | --- |
| Adjustable DPI | `0x2201` | Pointer speed |
| SmartShift | `0x2111` | Wheel mode, free-spin threshold, ratchet force |
| Reprogrammable controls | `0x1B04` | Button remapping |
| Haptics | `0x19B0` | Strength, on or off, and playing a pulse |
| Hi-res wheel | `0x2121` | Scroll every notch: wheel movement sent to MX Tune, one count per notch |
| Battery | `0x1004` | Battery level |
| Wireless status | `0x1D4B` | Noticing that the mouse woke up or reconnected |

Remapping works by diverting a control. A diverted button stops doing its normal job and reports its press to MX Tune, which turns it into the configured action by posting synthetic keyboard or mouse events. Controls nobody has remapped stay undiverted, so the mouse handles them itself. Which action applies is decided at press time from the frontmost app's bundle ID.

Scroll every notch works the same way for the wheel. MX Tune sets the hi-res wheel feature to send wheel movement over HID++, one count per notch, instead of in the mouse report macOS reads. For each notch it posts a scroll of the set number of lines, flipped when macOS's Natural scrolling is on, because posted events skip that step. Turning the setting off, quitting, or deactivating the droplet gives the wheel back in the mode the mouse had. The mouse forgets the setting when it sleeps or reconnects, so after a crash the wheel comes back by itself at the latest then.

Mission Control, App Exposé and Show Desktop use public routes only. Mission Control opens macOS's own Mission Control app. App Exposé and Show Desktop press the keyboard shortcuts set for "Application windows" and "Show Desktop" in System Settings, so a shortcut you changed still works, and one you switched off does nothing.

Ring ticks are an approximation. Droppy has no API that says which slice of the Action Ring is selected, so MX Tune copies its geometry. When the gesture button (or whichever control you set) sends the mouse button that Droppy's ring is bound to, MX Tune reads Droppy's preferences (`ring_outerActions` for the slice count and `ringShortcut` for the trigger, domain `iordv.Droppy`) and, while the ring is open, watches pointer movement and clicks with `NSEvent` monitors, which can see events but not block or change them for other apps. It picks the slice from the direction you have moved since the ring opened and plays a short pulse when that changes. The monitors are on only while the ring is open and stop after 10 seconds at most. If Droppy changes how its ring works, the ticks can drift from what you see.

The code is in `Sources/MXTune/`:

- `HIDPP.swift`: HID++ transport and the feature calls.
- `MouseManager.swift`: the HID thread, connect and reconnect handling, button events to actions.
- `HeldButtons.swift`: which remapped buttons are down, so every press gets exactly one release.
- `Synth.swift`: synthetic keys, clicks, scrolls and Dock actions.
- `Config.swift`: controls, actions and the config file.
- `RingHaptics.swift`: the Action Ring ticks.
- `SettingsView.swift`, `Theme.swift`: the menu bar panel.
- `MouseSketch.swift`: the line-art MX Master, traced over a photo; every remappable button is its own tap target.
- `MouseGlyph.swift`: the plain mouse mark in the menu bar.

The menu bar app and the droplet are one project. `Droplet/Sources/Mxtune/` links the shared files above (relative symlinks), so the mouse drawing, the config and the HID code change in one place for both. The icon has one source too, `Droplet/.droppykit/Mxtune.icon`: `droppykit build` compiles it into the droplet and `scripts/install.sh` into the app.

## Tests

`swift test` covers the press and release bookkeeping. `scripts/handover-test/run.sh` checks the real thing: it switches one copy off while you hold a mouse button and has a second copy take over. It needs you at the mouse and says out loud what to press.

## Re-rendering screenshots

```sh
scripts/screenshots/render.sh
```

Details are in [scripts/screenshots/README.md](scripts/screenshots/README.md).

## Privacy

MX Tune works entirely on your Mac. The code contains no networking, no analytics and no crash reporting, and it never sends anything anywhere.

What it reads: the mouse (over Bluetooth, through HID++), which app is frontmost (a bundle ID, to pick per-app overrides), and Droppy's preferences for the Action Ring (read only, and only when Droppy is installed). Pointer movement is looked at only while the Action Ring is open, to choose a slice, and is not recorded or stored.

What it writes: `~/Library/Application Support/MX Tune/config.json`, a `mouse.lock` file next to it (which copy has the mouse), and a few lines to the system log (the mouse's name, and errors) under the subsystem `dev.pasha.mxtune`.

To remove it, quit the app, delete `~/Applications/MX Tune.app` and delete `~/Library/Application Support/MX Tune/`.

## Credits and disclaimer

MX Tune is not affiliated with, endorsed by or sponsored by Logitech. "Logitech", "MX Master" and "Logi Options+" are trademarks of Logitech. They are used here only to say which hardware and software this project works with or replaces.

[Droppy](https://getdroppy.app) is by Jordy. MX Tune is not made by or endorsed by Droppy. The droplet is built with [DroppyKit](https://gitlab.com/droppyformac1/droppykit), which has its own licence and is not part of this repository. The generated agent files `Droplet/AGENTS.md` and `Droplet/CLAUDE.md` come from the DroppyKit scaffold.

The backgrounds in the screenshots are from Droppy's press and creator kit (© Droppy, https://getdroppy.app/press). They are not covered by the MIT licence.

## Licence

MIT. See [LICENSE](LICENSE). Copyright (c) 2026 Pasha Barbashin.

The MIT licence covers the code in this repository. It does not cover the screenshot backgrounds above, DroppyKit, or any trademark named in this file.
