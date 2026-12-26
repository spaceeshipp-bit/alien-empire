# Filming kit for the troops

Made on 2026-12-26 to show armies on the march. None of it belongs in the game. Every path in the scripts is that of the old machine: `S` is a scratch folder, so set it again first.

| Folder | What is in it |
| --- | --- |
| `clips/` | Small copies of the four clips the owner saw: the real troops and the stealth shell set, each close up and on the map |
| `cells/` | The map pictures as sheets of 96-pixel cells, 32 columns by 104 rows. `army_sheet.webp`: the four real first evolutions in all 16 directions. `stealth_sheet.webp`: the stealth shell set, **directions 8 to 11 only**, enough for the film |
| `closeup/` | The close-up scene. `bake.py` works out the poses, `army.gd` films, `run.sh <first> <count>` starts it. The `_stealth` files are the same for the stealth set. It needs `ground.png` and `sky.png`, made from `client/art/region/ground.webp` and `sky.webp`, and any empty Godot project |
| `map/` | The map film. `columns_film.patch` and `scene_w.*` go into a **test copy** of the game, never into this branch; `film.sh` films, `join.py` and `map.sh` build the sheets |

Rows in the sheets: 0 to 7 the game's own, 8 to 39 the Walker (left) and the scout (right), 40 to 71 the Bulwark (left) and the Breacher (right), 72 to 103 the Hornet (left).

## The stealth shell set's own numbers

`map/ust.py` is `tools/art/region/units.py` changed for this set: ring positions, wheels, rotors, no drill, darker plates, and a Bulwark without arm bones. Run it with `<kind> <glb> <out.webp> [directions]` and `tools/art/region` on `PYTHONPATH`, in Blender's Python. Leave the directions out for all 16.

- Walker: `sw_b`, bound with a cut of 0.25, stride 0.33.
- Bulwark: `sk_b`, cut 0.06, then `fix.py`, which ties the front of the closed shields to the body.
- Breacher and Hornet have no skeleton: wheels and rotors are cut by place.
- In the repo these are `tools/art/source/stealth_*/stealth_*.glb`, already bound.

`go.sh` holds the words the models were made with, `flow.sh` and `bind.sh` the steps from Hyper3D to a walking model, and the `.desc` files the skeletons' descriptions.
