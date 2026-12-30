# Changelog

## [Unreleased]

- Added Scroll every notch: each wheel notch scrolls a set number of lines, however slowly you turn it, so a slow notch is never lost to macOS's scroll acceleration or a smooth-scrolling app. Off to start.
- Every button now starts on Default: nothing is remapped until you pick an action. Settings you already have are kept.
- With the standalone MX Tune app running too, only one of them ever uses the mouse, so a press can't fire twice. The other takes over when that one quits.
- Fixed: switching MX Tune off while holding a remapped button could, in rare cases, press it again and leave it stuck.

## [1.0.0] - 2026-12-19

- Added the MX Tune shelf widget: a drawing of the mouse where tapping a button opens a menu to remap it, Slow, Normal and Fast speed presets, haptic strength from off to strong, and the battery level. It has a compact layout for when it shares a row with another widget.
- Added a settings page: remap the middle, back, forward, gesture, wheel mode and haptic thumb panel buttons, set the three speed presets, SmartShift, free-spin threshold, ratchet force and haptic strength.
- Added haptic ticks as the pointer moves between slices of Droppy's Action Ring.
- Settings are applied again when the mouse wakes or reconnects.
