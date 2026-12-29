#!/bin/bash
# build.sh <gun module> <work folder> [size] [samples] : makes <work folder>/<gun id>.glb (Blender 5.3, ImageMagick).
# One Blender for every picture: with several large ones in a row, or two at a time, it crashes; each is tried again.
# Then: node tools/glb_reencode_jpeg.mjs <glb>, and import the project. ONLY_PARTS=1 / ONLY_BAKE=1: half of it.
HERE="$(cd "$(dirname "$0")" && (pwd -W 2>/dev/null || pwd))"
GUN=$1; WORK=$2; SIZE=${3:-2048}; SAMPLES=${4:-6}
B=${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.3/blender.exe}
mkdir -p "$WORK"
step() { # name, script, arguments
  local log="$WORK/${GUN}_log_$1.txt" name=$1 rc try; shift
  for try in 1 2 3; do
    timeout 170 "$B" -b --factory-startup --python-exit-code 1 -P "$HERE/$1" -- $GUN "$WORK" "${@:2}" </dev/null >"$log" 2>&1; rc=$?
    [ $rc = 0 ] && break; echo "$name, try $try: rc=$rc"; grep -q "script failed" "$log" && break
  done
  grep -hE "^\[$GUN .*(folded|triangles|filled|covered|done)|Error|line [0-9]+" "$log" | grep -v HIP
  return $rc
}
bake() { rm -f "$WORK/${GUN}_raw_$1_$SIZE.npy"; step $1 bake.py $SIZE $SAMPLES $1; }
if [ -z "$ONLY_BAKE" ]; then step parts parts.py || exit 1; fi
[ -n "$ONLY_PARTS" ] && exit 0
for way in mask bc orm nrm; do bake $way || exit 1; done
step join bake.py $SIZE $SAMPLES join
