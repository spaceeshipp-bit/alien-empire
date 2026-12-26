# Units from Higgsfield and Hyper3D

How a moving unit is made (D-120). First done for the Aegis Walker.

1. **Three pictures in Higgsfield** (`auto`, plain light gray background, whole body, no floor clutter): three-quarter, straight front, straight side. The front and side use the three-quarter one as their reference, so all three show the same machine.
2. **Model:** `hyper3d generate --image front.png --image side.png --image three_quarter.png --prompt "..." --tier Gen-2.5-High --mesh-mode Quad --quality 18000 --format glb`. Leave out `--texture-delight`: it washes dark steel out to pale gray.
3. **Skeleton.** A machine: `hyper3d rigging <id> --bone-template custom --skinning-method core --format glb --skeleton-description "..."`, naming every rigid part, its parent and the joint it turns on. A person: `--bone-template human` with up to ten `--animation-preset`.
4. **Stiff metal:** `python3 -I rigid.py base_basic_shaded.glb out.glb` binds every point to one bone. The heights that part hips from body in it are the Walker's own; look at each new unit.
5. **Animation:** `walk.gd` sets the Walker's steps from its joints (feet planted for 60% of a step) and renders them:
   `godot --path <any project> --rendering-driver opengl3 --resolution 1840x920 -s walk.gd -- <glb> <out> 8 grid 60 12`, or `film` for single frames.

Prices seen on 2026-12-25: 0.5 credit a model. Rigging costs a few credits; read the balance before and after.

`walker.json` has the prompts and ids. The Walker's model is in `tools/art/source/walker/`, and `tools/art/region/walker.py` draws the map's sheet from it: 32 frames a step, from 16 sides.

Every later model has its own file here (`walker_a2.json` and so on) and its folder in `tools/art/source/`. `slim.py` stores its picture as JPEG, which halves the file. What only rolls or spins needs no skeleton: `tools/art/region/units.py` finds the Breacher's wheels and drill and the Hornet's rotors by where they are, and draws the map cells of those two and the Bulwark. Energy shields, rings and domes are left out of the pictures and added as light.
