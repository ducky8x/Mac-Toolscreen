# Better Piechart

A native macOS app for capturing a Minecraft profiler pie chart from the screen, aligning it to an ellipse template, and projecting a corrected circular version as an overlay.

> **This project is archived and no longer maintained. For more updates, check this repository:**
> **(https://github.com/ducky8x/Mac-Speedrunning-Tools**

## Features

- Places a transparent alignment window over the in-game pie
- Tune **Template Height**, **Crop Size**, and **Circle Fit**
- Projects the corrected pie in a separate always-on-top overlay window
- Toggle the projector titlebar on/off — hides it entirely and ignores mouse input when off
- Auto-detects whether a pie chart is visible
- Optional keybind to toggle the projector
- Settings persist across quit and relaunch

## Requirements

- macOS 14 or later

## Run

```sh
swift run BetterPiechart
```

You can also double-click `run-better-piechart.command` in Finder.

> **First launch:** macOS may ask for Screen Recording permission when clicking **Start**.

## Usage

1. Click **Select Pie**.
2. Move and resize the alignment window so its ellipse matches the in-game pie.
3. Adjust:
   - **Template Height** — matches the pie's vertical squash
   - **Crop Size** — tightens or loosens the capture area
   - **Circle Fit** — fine-tunes the final unsquash
4. Choose a projector trigger mode:
   - **Auto piechart detection** — shows the projector only when a pie chart is visible
   - **Keybind toggle** — assign a key to toggle the projector while capture is running
5. Click **Start**.

If no pie chart is detected, the projector hides itself automatically.

## Build as a Mac app

```sh
./scripts/build-app.sh
open "dist/Better Piechart.app"
```

## License

Copyright © 2026 ducky8x.

This project is licensed under the GNU GPL v3.0. You're free to use, modify, and distribute this code, but any project that uses it must also be open source and released under the same license. See the [LICENSE](./LICENSE) file for details.
