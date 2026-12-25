S=/tmp/claude-0/s/892799492259/scratchpad; cd $S/wt-art; export PATH=$S/env/godot-4.7.2-stable/bin:$PATH
mkdir -p client/zz_shot $S/r18/out3; cp $S/r18/zz3/w.* client/zz_shot/
xvfb-run -a -s "-screen 0 1280x1600x24" timeout 700 godot --path client --rendering-driver opengl3 res://zz_shot/w.tscn -- --walks $1 --out $S/r18/out3/w$1 $2 $3 > $S/r18/picc$1.txt 2>&1 </dev/null
mv client/zz_shot $S/keep/zz_shot_$(date +%s%N); grep "SAY\|SCRIPT\|gd:" $S/r18/picc$1.txt | head -20
