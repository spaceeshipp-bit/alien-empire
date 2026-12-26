S=/tmp/claude-0/s/892799492259/scratchpad; cd $S/wt-art; o=$1; shift
export PATH=$S/env/godot-4.7.2-stable/bin:$PATH
XDG_DATA_HOME=$(mktemp -d -p $S) timeout 1500 xvfb-run -a -s "-screen 0 1280x1600x24" godot --path client --rendering-driver opengl3 --resolution 720x1280 res://zz_shot_scouts/w.tscn -- --out $S/r20/mf/$o "$@" > $S/r20/mf/$o.txt 2>&1; echo EXIT $? >> $S/r20/mf/$o.txt
