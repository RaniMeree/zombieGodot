#!/bin/sh
# Rebuilds the game's trees (assets/nature/trees) from the Poly Haven scans in downloads_raw/ph.
# Needs Blender (BLENDER=path) and node with tools/assets/node_modules.
set -e
cd "$(dirname "$0")/../.."
ROOT=$(pwd -W 2>/dev/null || pwd)
B=${BLENDER:-/c/Users/rani-/Apps/blender-5.3.1-windows-x64/blender.exe}
R=$ROOT/downloads_raw/ph; O=$ROOT/downloads_raw/trees_out; G=$ROOT/assets/nature/trees
mkdir -p "$O" "$G"
build() { "$B" -b --factory-startup --python tools/blender/tree_build.py -- "$@" 2>&1 | grep -E "TREE done|Traceback|Error" || true; }
# the broadleaf leaf picture comes from the small scanned tree (ordinary leaves)
[ -f "$O/broadleaf_pic.png" ] || { build "$R/island_tree_02/island_tree_02.gltf" island_tree_02_LOD0 "$O" pic_island broad 0.6; cp "$O/pic_island_leaf.png" "$O/broadleaf_pic.png"; }
[ -f "$O/firleaf_pic.png" ] || { build "$R/fir_tree_01/fir_tree_01.gltf" fir_tree_01_a_LOD0 "$O" pic_fir fir 1.3; cp "$O/pic_fir_leaf.png" "$O/firleaf_pic.png"; }
build "$R/jacaranda_tree/jacaranda_tree.gltf" jacaranda_tree_LOD0 "$O" broad_a broad 3.0 0 7 "$O/broadleaf_pic.png"
build "$R/jacaranda_tree/jacaranda_tree.gltf" jacaranda_tree_LOD0 "$O" broad_b broad 2.8 0 23 "$O/broadleaf_pic.png"
build "$R/fir_tree_01/fir_tree_01.gltf" fir_tree_01_a_LOD0 "$O" fir_a fir 1.8 0 7 "$O/firleaf_pic.png"
build "$R/fir_tree_01/fir_tree_01.gltf" fir_tree_01_b_LOD0 "$O" fir_b fir 1.8 0 5 "$O/firleaf_pic.png"
cd tools/assets
for n in broad_a broad_b; do node wood_simplify.mjs "$O/$n.glb" "$G/$n.glb" 2500 | tail -1; done
for n in fir_a fir_b; do node wood_simplify.mjs "$O/$n.glb" "$G/$n.glb" 1500 | tail -1; done
for n in broad_a broad_b fir_a fir_b; do cp "$O/${n}_far.glb" "$G/"; done
