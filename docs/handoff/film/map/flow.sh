# flow.sh name id : waits for the model, downloads it, asks for the skeleton, waits, downloads that
cd /tmp/claude-0/s/892799492259/scratchpad/r20/m; n=$1; i=$2; d=$n.desc
w(){ for k in $(seq 120); do s=$(hyper3d status $1 2>&1 | tr '\n' ' '); case "$s" in *ucceed*|*omplete*) return 0;; *"Status: fail"*|*"Status: error"*) echo "$n FAILED $s"; return 1;; esac; sleep 10; done; echo "$n TIMEOUT $s"; return 1; }
get(){ hyper3d result $1 > $2.res 2>&1; u=$(grep -A4 'base_basic_shaded.glb' $2.res | grep -o 'https://[^ ]*' | head -1); curl -s -o $2.glb "$u"; echo "$2 $(stat -c %s $2.glb)"; }
w $i || exit 1; get $i $n
[ -f $d ] || exit 0
hyper3d rigging $i --bone-template custom --skinning-method core --format glb --skeleton-description "$(cat $d)" > $n.rig 2>&1; r=$(grep -o 'ID: [0-9a-f-]*' $n.rig | head -1 | cut -d' ' -f2); echo "$n rig $r"; [ -n "$r" ] || { cat $n.rig; exit 1; }
w $r || exit 1; get $r ${n}_rig
