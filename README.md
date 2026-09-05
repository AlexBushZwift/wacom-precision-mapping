# Wacom Precision Mapping

[![macOS tests](https://github.com/AlexBushZwift/wacom-precision-mapping/actions/workflows/tests.yml/badge.svg)](https://github.com/AlexBushZwift/wacom-precision-mapping/actions/workflows/tests.yml)

A lightweight native macOS menu-bar utility that maps a Wacom pen tablet to an
arbitrary rectangle on any connected display.

Press `Control-Option-Command-P`, drag a region as you would with the macOS
screenshot tool, and the tablet's full active surface maps to that region. The
default selection ratio is 8:5, matching the Wacom Intuos CTL-4100WL active
area.

This project is independent software and is not affiliated with or endorsed by
Wacom.

## Features

- Native AppKit selection overlay with no screen-recording permission required
- Global `Control-Option-Command-P` hotkey suitable for a Wacom ExpressKey
- 8:5 selection lock, with Option for temporary freeform selection
- Escape cancellation and automatic full-display recovery
- Wacom Display Toggle and extended-display targeting
- Resolution, scaling, and display-topology change handling
- Brief display-identification toast
- Menu-bar controls, one-click driver restart, and automatic startup after login
- Disconnected startup support without focus changes or relaunch loops
- Verified mapping writes with immediate driver readback

## Requirements

- macOS 13 or later
- A Wacom tablet supported by Wacom's current macOS driver
- Apple Events automation permission for `TabletDriver`
- Xcode command-line tools or Xcode to build from source

The current release was developed and hardware-tested on Apple Silicon with:

- macOS 26 Tahoe
- Wacom driver 6.4.13-4
- Wacom Intuos BT S / CTL-4100WL

Other Wacom models and macOS versions have not yet been validated.

## Install

Clone the repository and run:

```sh
git clone https://github.com/AlexBushZwift/wacom-precision-mapping.git
cd wacom-precision-mapping
./Scripts/install-app.sh
```

The installer builds and ad-hoc signs `Precision Mapping.app`, installs it in
`~/Applications`, and registers a per-user LaunchAgent. The app starts at login
and displays a scope icon in the menu bar.

On the first driver request, macOS may ask for permission to automate
`TabletDriver`. If access was previously denied, enable it under **System
Settings > Privacy & Security > Automation**.

Assign a Wacom ExpressKey to emit `Control-Option-Command-P` after confirming the
keyboard shortcut works.

## Use

1. Press `Control-Option-Command-P`.
2. Drag over the screen region you want the tablet to control.
3. Release to apply the mapping.

The tablet returns to full-display mapping before every new selection. During
selection:

- Hold Option to disable the 8:5 aspect-ratio lock.
- Press Escape to cancel and remain at full-display mapping.
- Very small selections are rejected so they cannot strand the pointer.

The menu-bar item also provides:

- **Select Mapping Area…**
- **Reset to Full Display**
- **Restart Wacom Driver**
- **Current Mapping**
- **Quit Precision Mapping**

## Multiple displays

The selector opens on the display containing the pointer, so it follows the
cursor moved through Wacom Display Toggle. This pointer signal takes precedence
when the driver's readable mapping still describes its stale Desktop slot.

An AirPlay or wired television configured as an extended display is a separate
mapping target. A mirrored display is not.

If display resolution, scaling, or topology changes while the selector is open,
the in-progress drag is discarded and the overlay rebuilds from current display
bounds.

### Display Toggle driver behavior

Wacom Display Toggle can leave a display-specific mapping slot active. With
driver 6.4.13-4, those slots accept a `pMapScreenArea` Apple Event but immediately
reassert their full-display rectangle.

Because `pMapDisplayNum` is write-only, the utility resolves a hotkey selection
from the pointer's display before selecting Wacom's global Desktop slot through
`pMapDisplayNum = 0` and applying the custom rectangle. This preserves Display
Toggle targeting while allowing the custom mapping to persist.

## Command-line tools

Build the executable:

```sh
swift build -c release
```

Available diagnostic and recovery commands:

```sh
.build/release/wacom-map status
.build/release/wacom-map map-test
.build/release/wacom-map map-full
.build/release/wacom-map restart-driver
```

- `status` reports connected tablets, transducers, modes, and mappings.
- `map-test` maps the selected tablet to the center half of the primary display.
- `map-full` restores full-primary-display mapping.
- `restart-driver` restarts Wacom's driver service for the current macOS user.

Keep a mouse or trackpad available during initial hardware testing.

## Development

Run the test suite with:

```sh
swift test
```

Launch a one-shot development selector:

```sh
./Scripts/run-selector.sh
```

Launch or stop the resident development app:

```sh
./Scripts/run-hotkey-app.sh
./Scripts/stop-hotkey-app.sh
```

The utility communicates with Wacom's documented macOS Driver Request Interface
using Apple Events. It does not edit Wacom preference files. Raw transducer
routing is intentional because application contexts stop affecting tablet
mapping when their owner moves to the background.

## Uninstall

```sh
./Scripts/uninstall-app.sh
```

The uninstaller stops the app, unloads its LaunchAgent, and moves both installed
files to Trash so they remain recoverable.

## License

Released under the [MIT License](LICENSE). Wacom-derived protocol constants and
routing details retain their original notice in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
