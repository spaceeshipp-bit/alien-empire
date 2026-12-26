# bind.sh name cut : bind stiffly and look at 8 moments of the walk
S=/tmp/claude-0/s/892799492259/scratchpad; cd $S/r20/m; H=/home/user/alien-empire/tools/art/hyper3d; export PATH=$S/env/godot-4.7.2-stable/bin:$PATH
python3 -I $H/rigid.py $1_rig.glb $1_b.glb ${2:-0.25} > $1.bind 2>&1; cat $1.bind
XDG_DATA_HOME=$(mktemp -d -p $S) timeout 100 xvfb-run -a -s "-screen 0 1840x920x24" godot --path ${P:-$S/r20/w3d} --rendering-driver opengl3 --resolution 1840x920 -s $H/walk.gd -- $S/r20/m/$1_b.glb $S/r20/m/$1_walk 8 grid ${3:-60} 12 ${4:-0.33} 2>&1 | grep -iv "^$\|godot\|opengl" | tail -5; ls $1_walk*
