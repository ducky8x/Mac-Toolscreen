# MTS

MTS is a native macOS prototype for reading Minecraft profiler pie charts from the screen.

It can:

- show up as a regular macOS app,
- read the full screen or selected number zones,
- use `Zone Mode` to read a bottom legend area with colored rows and percentages,
- use `Individual Mode` to read up to three separately boxed item rows,
- color slices from the observed text colors,
- project the result in a separate movable piechart window,
- keep the projector window always on top when desired.

## Run

```sh
swift run MTS
```

macOS may ask for Screen Recording permission when using Start.

You can also double-click `run-mts.command` in Finder.

For live projection:

1. Click `Start`.
2. Pick `Zone Mode` or `Individual Mode`.
3. In `Zone Mode`, add one or more watched zones where the colored rows and percentages appear.
4. In `Individual Mode`, add up to three boxes over the first three item rows.
5. Move or resize the projected piechart window wherever you want it.
6. Use the `Always On Top` toggle if you want the projector window to float above other windows.

Press `Esc` while selecting a zone to cancel selection.

The projected piechart window is masked out of each capture pass so the app keeps reading Minecraft instead of rereading its own output. If nothing is read, the projector shows an empty pie on a black background.

To build a normal Mac app bundle:

```sh
./scripts/build-app.sh
open dist/MTS.app
```

You can run the launcher manifest directly:

```
swift Package.swift
```
