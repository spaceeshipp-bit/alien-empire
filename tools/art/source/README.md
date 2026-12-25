# Source paintings

The paintings the game's art was cut from, kept so a building can be made again without painting it anew. Not part of the game. WebP at quality 88; the guides (`f_*`, `plan_*`) are lossless.

- `base/`: what `tools/art/base/stand.py` reads: the ground, all 29 kinds of building, and their cut-outs in `set/`. It expects `.png` names, so convert a copy first.
- `falls/`: the energy falls, for `tools/art/base/falls.py`.
- `walker/`: the Aegis Walker from three sides, and its model with a skeleton (`walker.glb`); see `tools/art/hyper3d`.

Made on the owner's Higgsfield and Hyper3D accounts; the prompts are in `tools/art/base/prompts.json` and `tools/art/hyper3d/walker.json`. See `docs/ASSET_LOG.md` for the terms still to confirm before release.
