# Screenshots

One command re-renders every marketing screenshot from the current UI:

```bash
scripts/screenshots/render.sh
```

It builds a small Swift tool, renders the droplet's settings pane, its shelf widget and the
standalone menu bar panel offscreen with sample data (no mouse, no permissions, nothing on
screen), then frames each capture on a Droppy wallpaper with a caption. A run takes about ten
seconds once the wallpapers are cached.

| Option | Does |
| --- | --- |
| `--compose` | Reuses the last captures. Use it when only `scenes.json` changed. |
| `--validate` | Runs `droppykit validate` on the droplet afterwards. |

## Where things go

| Path | What | In git |
| --- | --- | --- |
| `docs/screenshots/0N-name.png` | The README's scenes, 2560×1600, captioned. | yes |
| `Droplet/Assets/Screenshot-N.png` | The scenes marked `"store": true`, in order: three 3200×768 bands (4.2:1, the shape of a Store page's hero band), no words. | yes |
| `.cache/screens/store/` | Store-only scenes (`"docs": false`) before they are copied into Assets. | no |
| `Droplet/droplet.json` → `screenshots` | Rewritten to list exactly those files. The first is the Store card. | yes |
| `.cache/screens/raw/` | The raw UI captures, at 4 pixels per point. | no |
| `.cache/backgrounds/` | The downloaded wallpapers. | no |

## Changing captions, backgrounds and layout

Everything a scene says or shows lives in `scenes.json`; no code changes are needed.

- `title`, `subtitle`: sentence case, no em dashes. `\n` in a title forces a line break.
- `background`: a key of `backgrounds` (name to URL). Only the wallpapers scenes use are downloaded.
- `capture`: `settings-pane`, `shelf-notch` (the widget alone under a notch, header wrapped beside the camera),
  `shelf-notch-remap` (the same with the gesture button's remap menu open) or `menubar-panel`.
- `sections`: for the settings pane, the first and last section to show, counted from 0
  (0 Buttons, 1 Pointer, 2 Scroll wheel, 3 Haptics). Sections are found in the image, so a
  pane that grows a section needs only these numbers changed.
- `layout`: `band` (the Store's lead format: the shelf flush with the top of a wide wallpaper band, no
  words, any overlay such as the open menu laid on glass), `band-panes` (settings sections side by side
  on a band, `crops` lists them), `top` (caption above), `left` / `right` (caption beside), `notch` (UI flush with the
  top edge, caption below).
- `zoom`: the largest size for the UI, in canvas pixels per UI point (2 is life size on a Retina
  Mac). The tool never scales a capture's pixels up, so the UI stays sharp.
- `store`: whether the Droppy Store gets the scene (eight at most). `docs: false` keeps it out of `docs/`.
- `canvas`: a scene's own size in pixels (the bands); `backgroundFocusY`: which strip of the wallpaper a
  band keeps, 0 top to 1 bottom.
- `titleSize`, `textWidth`, `corner`, `plate`: per-scene overrides; `style` holds the defaults.

Output names come from `file`. The README links `01-buttons.png` to `04-menubar.png`, so keep
those names when you edit a scene.

## The sample state

The captures use `Config.sample` and `MouseManager.loadPreview()` in `Sources/MXTune`: an
"MX Master 4 SE" at 80% battery and 1600 DPI (the Normal preset), SmartShift on, the gesture button set to Mission
Control. While a preview is loaded the app never reads or writes the real config file. Change
the sample there; `MXTune --snapshot out.png dark` renders the menu bar panel from the same state.

## How it works

`MXTuneShots` (this package) compiles the droplet's own sources (`Sources/MXTuneShots/Droplet`
is a symlink to `Droplet/Sources/Mxtune`) and the app's panel (`Shared/`) into one module, so it
can load the sample state and host each surface by itself: the settings pane in a grouped Form
on Droppy's settings paper, the widget in Droppy's notch silhouette built from DroppyKit's public
metrics. The DroppyKit harness draws its own sidebar and stages around every surface, which is
right for development and wrong for a Store page. The tool lives outside `Droplet/` because the
Store takes no executables besides the harness; nothing here is submitted. The open remap menu
is a picture of Droppy's Liquid menu: its rows drawn with the numbers DroppyKitHarness mirrors from
Droppy (36pt rows, 20pt glyph slot, 13pt titles), placed where the harness places a menu opened
from a control, on glass the compositor makes from what is behind it. The real menu is Droppy's
and cannot be drawn outside it.

Captures go through `Snapshot.render` (`Sources/MXTune/Snapshot.swift`), which draws the layer
tree with CARenderer in a window ordered far offscreen, so Liquid Glass and control tints render
as they do on screen. `render.sh` warns when this package and the droplet pin different
DroppyKit versions.

## Licence of the backgrounds

The wallpapers are Droppy's creator-kit and press-kit art, © Droppy, and not covered by this
repository's MIT licence. They are downloaded at render time into `.cache/backgrounds/` and never
committed. The finished screenshots do contain them as backgrounds; check Droppy's creator-kit
terms (getdroppy.app/press) before using those images outside this README and the Store listing.
