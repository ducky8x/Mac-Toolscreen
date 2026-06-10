# Better Piechart

Better Piechart is a native macOS app for capturing a Minecraft profiler pie chart from the screen, aligning it to an ellipse template, and projecting a corrected circular version as an overlay.

It can:

- show up as a regular macOS app,
- let you place a transparent alignment window over the in-game pie,
- tune `Template Height`, `Crop Size`, and `Circle Fit`,
- project the corrected pie in a separate overlay window,
- keep the projector always on top,
- hide or show the projector titlebar,
- ignore mouse input when the titlebar is off,
- auto-detect whether a piechart is visible,
- optionally use a keybind to toggle the projector,
- remember its settings across quit and relaunch.

## Run

```sh
swift run BetterPiechart
```

macOS may ask for Screen Recording permission when using Start.

You can also double-click `run-better-piechart.command` in Finder.

## How It Works

1. Click `Select Pie`.
2. Move and resize the transparent alignment window so its ellipse matches the flattened in-game pie.
3. Adjust:
   - `Template Height` to match the pie's vertical squash,
   - `Crop Size` to tighten or loosen the capture around the pie,
   - `Circle Fit` to fine-tune the final unsquash.
4. Choose a projector trigger mode:
   - `Auto piechart detection`: only shows the projector when the app thinks a piechart is visible.
   - `Keybind toggle`: lets you assign a key that toggles the projector on and off while live capture is running.
5. Click `Start`.

If no piechart is detected, the projector hides itself.

## Notes

- macOS may ask for Screen Recording permission.
- The projector window is masked out of the capture pass so the app does not reread its own output.
- When the titlebar is off, the projector becomes a non-interactive overlay.
- Settings like the selected pie area, fit controls, trigger mode, and keybind are saved automatically.

To build a normal Mac app bundle:

```sh
./scripts/build-app.sh
open "dist/Better Piechart.app"
```

You can run the launcher manifest directly:

```
swift Package.swift
```
