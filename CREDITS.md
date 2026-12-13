
## Nature, weapons and items (Poly Haven, CC0)
From https://polyhaven.com (CC0, free for any use; thanks to the Poly Haven artists):
rock_07, rock_09, stone_01, rock_moss_set_01, grass_medium_02, grass_bermuda_01, shrub_03, shrub_04 (leaf sheet),
fern_02 (fir fronds), bark_brown_02 and pine_bark textures, bolt_action_rifle_7_62, service_pistol, baseball_bat,
crowbar_01, hatchet, machete, sledgehammer_01, medical_box, ammo_box, russian_food_cans_01, long_life_food,
can_rusted, plastic_bottle_gallon, medical_tape, pastic_torch_6v, food_apple_01, metal_jerrycan, cardboard_box_01,
wooden_crate_01, cross_pein_hammer, flathead_screwdriver, handsaw_wood, vintage_lighter, vintage_radio_transceiver,
wooden_bucket_01, alarm_clock_01, portable_generator, food_pears_asian_01, sweet_potato, garden_gloves_01, rubber_boots,
old_tyre, adjustable_wrench, spray_paint_bottles_02, metal_toolbox, propane_torch_02, binder_notebook. Simplified for the game with tools/assets/prep.mjs (glTF-Transform + meshoptimizer).

## Trees, bushes and grass (13 Dec 2026)
- `assets/nature/trees/broad_a`, `broad_b` (and `_far`): made in Blender (tools/blender/tree_build.py) from Poly Haven's
  jacaranda_tree (trunk and branches) and island_tree_02 (the leaf picture). CC0, by the Poly Haven artists.
- `assets/nature/trees/fir_a`, `fir_b` (and `_far`): made the same way from Poly Haven's fir_tree_01 (LOD0 a and b). CC0.
- `assets/nature/bush_a.glb`: leaf cards made in Blender (tools/blender/plants.py) with the island_tree_02 leaf picture. CC0.
- `assets/nature/grass_strip.png`: grass blades drawn by tools/blender/plants.py (our own work, no outside asset).
- Bark simplified with meshoptimizer (MIT) through glTF-Transform (MIT): tools/assets/wood_simplify.mjs.
- Blender 5.3 (GPL) is used as a tool only; nothing of Blender is shipped with the game.

## City homes (13 Dec 2026)
- Porches and door steps: built in code (scripts/house_dress.gd), our own work.
- Things left on the floors (`assets/props/home/`): Poly Haven, CC0: cardboard_box_01 (Rahul Chaudhary),
  WoodenChair_01 (Jake Mobley), trashbag (Benny Weimer), wine_bottles_01 (Rico Cilliers, Jurita Burger),
  throw_pillows_01 (Serhii Khromov). Simplified with tools/assets/prep.mjs.
