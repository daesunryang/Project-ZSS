# Credits

## Map data (real Busan map, optional world)

- Map data © OpenStreetMap contributors, available under the Open Database License (openstreetmap.org/copyright). Roads, coastline, land use and stairs (no buildings). Conversion scripts: `tools/busan/`. The intermediate data is available on request.
- Terrain heights: SRTM, NASA (public domain); SRTM terrain data courtesy of the U.S. Geological Survey.
- 건물 데이터: 국토교통부 GIS건물통합정보(브이월드), CC BY. Building footprints, storeys, basement levels and use codes: Ministry of Land, Infrastructure and Transport "GIS building integrated information" (V-World, dataset AL_D010, Busan, reference date 2026-11-09), CC BY. Every building of the map comes from this data set; no OpenStreetMap building is used.

이 게임의 가게 이름과 사람은 모두 지어낸 것이다.

## 3D models and a texture from Fab (CC BY 4.0)

네 작품 모두 Creative Commons Attribution 4.0 International (CC BY 4.0, https://creativecommons.org/licenses/by/4.0/) 로 공개된 것이다. 원본 파일은 이 저장소에 없다. 저장소에 있는 것은 아래처럼 줄이고 고친 것뿐이다. 제작자가 이 게임을 보증하거나 추천한다는 뜻은 아니다.

| 작품 (Title) | 제작자 (Author) | 원본 (Source) | 라이선스 | 여기서 나온 파일 | 바꾼 내용 (Changes) |
| --- | --- | --- | --- | --- | --- |
| Aged 4-Piece Furniture Set | Glowbox3D | https://www.fab.com/listings/9846a420-675a-40e1-961c-cb827de71272 | CC BY 4.0 | `assets/models/realpilot/env/buildings/table.glb` | 원탁 하나만 씀. 7,012 → 380 삼각형으로 줄임(덧붙인 것까지 538), 식탁 자리(1.32 x 0.88 x 0.80 m)에 맞게 타원으로 늘림, 원본 텍스처·재질을 빼고 게임 공용 나무결 층과 정점 색(얼룩·먼지·접촉 그림자)을 입힘, 그릇·신문·컵을 덧붙임 |
| Office furniture | a9908244 | https://www.fab.com/listings/9807dc0b-9d7d-4f3a-bcdc-a403bfdded68 | CC BY 4.0 | `assets/models/realpilot/env/dev_cabinet.glb`, `assets/models/realpilot/env/buildings/wall_display.glb` | 사이드보드와 책장만 씀(스탠드는 쓰지 않음). 사이드보드 2,466 → 664 삼각형, 0.81 x 0.51 x 1.24 m 로 줄임. 책장은 1.70 x 0.50 x 1.77 m 로 줄이고 면을 나눔(540 → 612 삼각형, 물건까지 884), 선반에 남은 물건을 덧붙임. 둘 다 원본 텍스처·재질을 빼고 공용 층과 정점 색을 입힘 |
| Abandoned & junk Car | PLEXUS GAME ASSETS | https://www.fab.com/listings/ee5cffe5-c01f-4129-b56b-70871730b5de | CC BY 4.0 | `assets/models/realpilot/env/buildings/repair_car.glb` | 29,406 → 약 3,560 삼각형으로 줄임, 3.61 x 1.71 m 로 줄이고 받침 블록 네 개를 덧붙여 올림, 원본 텍스처를 빼고(밝기만 읽어 정점 색으로 옮김) 공용 녹슨 철 층을 입힘 |
| Abandoned Room Interior | Jimbogies | https://www.fab.com/listings/f64db0d5-d098-412b-9a93-92114d915af2 | CC BY 4.0 | `assets/models/realpilot/env/textures/enamel_aged_albedo.jpg`, `art/samples/realpilot/furniture/layer_candidates_r3.png` | 모델은 쓰지 않음. 벽 칠 색 그림(4096px) 하나를 512px 로 줄이고 색을 빼고 대비를 올려 "갈라지고 벗겨진 칠" 층으로 씀. 후보 그림은 벽 칠 둘과 바닥을 512px 로 줄여 나란히 놓은 것 |

`art/samples/realpilot/furniture/` 의 `*_r3_*` 그림에는 위 조각들이 찍혀 있다. 만드는 스크립트: `tools/blender/realpilot_env_furniture_fab.py`, `tools/blender/realpilot_env_textures_fab.py`. 자세한 기록: `assets/models/realpilot/env/LICENSES.md` 의 "가구 3차".

## Campfire flames and smoke (Eteru-ThreeJS-VFX)

- Eteru-ThreeJS-VFX, author SunneV, https://github.com/SunneV/Eteru-ThreeJS-VFX (commit 7bff263), Apache License 2.0. The license text: `assets/textures/campfire/LICENSE-Eteru-ThreeJS-VFX.txt`.
- `assets/textures/campfire/flames.png` (effect 203 Campfire) and `smoke.png` (effect 113 Chimney Smoke) are pictures rendered with that editor. No music or sound of it is used.
- `assets/textures/explosion/blast.png` is effect 221 Powder Keg rendered with that editor (its floor marks left out, brown dust, smaller in the picture); `assets/shaders/explosion.gdshader` uses the same changed playback shader.
- The sounds in `assets/audio/campfire/` and `assets/audio/explosion/` are made by this project (`tools/audio/campfire_sounds.mjs`, computed noise): no recording and nobody else's work.
- `assets/shaders/campfire.gdshaderinc`, `campfire_flames.gdshader` and `campfire_smoke.gdshader` are changed from its exported Godot playback shader: the quad turns to the camera, every fire has its own phase, the top edge fades out and the smoke takes the light of the scene.

## Gun sounds (The Free Firearm Sound Library)

- "The Free Firearm Sound Library" by Ben Jaszczak, Brian Nelson, Kevin Heras and Matthew Nanney, https://opengameart.org/content/the-free-firearm-sound-library, CC0 1.0 (public domain). No credit is required; this line is the record (downloaded 2026-12-28).
- `assets/audio/firearm/` is cut out of its near recordings by `tools/audio/gun_sounds.mjs`: single shots, one channel, evened out; the long guns (.45 SMG, rifles, shotguns) are mixed from several of its recordings by `tools/audio/long_gun_mix.mjs`; `*_suppressed_*` is the same shot made dull and short. `slam`, `seat` and `round` are its Winchester Model 12 worked by hand, `click` is its Ruger Single Six cocked. The recordings themselves are not in this repository.

## Reload sounds (freesound.org)

- `ar_*`, `kr_*`, `rifle_*`, `ak_*`, `smg_*`, `bolt_*`, `lever_*`, `pump_*`, `double_*` and `hands_*` in `assets/audio/firearm/` that end in `out`, `click`, `round`, `seat`, `back`, `forward`, `slam`, `shut`, `down`, `pouch`, `shells` or `up` (and a number) are cut by `tools/audio/reload_sounds.mjs` out of the recordings below. Every page said CC0 1.0 (public domain) on 2026-12-31. No credit is required; this list is the record. The recordings themselves are not in this repository (the public preview files were used).
- "AR15 Various Sounds" by wadaltmon, https://freesound.org/people/wadaltmon/sounds/263513/ (`rifle_*`, `ar_*`)
- "AR15 chambering 2.aif" by ceremonialchapstick, https://freesound.org/people/ceremonialchapstick/sounds/142893/ (`ar_slam`)
- "AR15 pistol load and chamber" by michorvath, https://freesound.org/people/michorvath/sounds/427599/ (`ar_out`, `ar_slam`)
- "LoadMagazine.wav" (an AR-15) by TampaJoey, https://freesound.org/people/TampaJoey/sounds/588734/ (`ar_seat`)
- "Wasr RPK Charge Foreward1.mp3" by Pjkasinski3, https://freesound.org/people/Pjkasinski3/sounds/171631/ (`kr_slam`)
- "Wasr RPK Charge Back1.mp3" by Pjkasinski3, https://freesound.org/people/Pjkasinski3/sounds/171632/ (`kr_back`)
- "AK-47 Assault Rifle being unloaded and reloaded" (airsoft) by serøutōnin--deprivəd, https://freesound.org/people/ser%C3%B8ut%C5%8Dnin--depriv%C9%99d/sounds/674742/ (`kr_out`, `kr_seat`)
- "A rifle being moved around and handled w/ magazine removals" (airsoft) by serøutōnin--deprivəd, https://freesound.org/people/ser%C3%B8ut%C5%8Dnin--depriv%C9%99d/sounds/725403/ (`kr_out`, `kr_seat`)
- "UZI Reloading" by KeshaFilm, https://freesound.org/people/KeshaFilm/sounds/628693/ (`smg_*`)
- "Mosin Nagant Bolt Action Cycle" by Zott820, https://freesound.org/people/Zott820/sounds/370345/ (`bolt_click`, `bolt_back`, `bolt_forward`, `bolt_shut`)
- "Bolt Action Rifle Reload" (Mauser K98) by AugustSandberg, https://freesound.org/people/AugustSandberg/sounds/508747/ (`bolt_round`)
- "winchester 30-30 lever action EJECT.aif" by ceremonialchapstick, https://freesound.org/people/ceremonialchapstick/sounds/142895/ (`lever_*`)
- "Remington 870 12 gauge shotgun pump racking cha chock" by TotallyPhilip, https://freesound.org/people/TotallyPhilip/sounds/755495/ (`pump_back`, `pump_forward`)
- "Loading Shotgun.wav" by Dentrabert, https://freesound.org/people/Dentrabert/sounds/673317/ (`pump_round`, `double_round`)
- "Single Barreled Shotgun Loading.wav" by sentryx86, https://freesound.org/people/sentryx86/sounds/52202/ (`double_click`, `double_seat`)
- "AK47 chambering.aif" by ceremonialchapstick, https://freesound.org/people/ceremonialchapstick/sounds/142892/ (`ak_*`, `kr_back`, `kr_slam`)
- "EQUIPTact_DumpPouch_DropMagazine_05" by mosszaaa, https://freesound.org/people/mosszaaa/sounds/736382/ (the dull knock under all of the above, `hands_pouch`)
- "Foley_Cloth_Movement_Jacket_96khz.wav" by Nox_Sound, https://freesound.org/people/Nox_Sound/sounds/555307/ (`hands_down`, `hands_up`)
- "Nylon Jacket or Raincoat" by IENBA, https://freesound.org/people/IENBA/sounds/658410/ (`hands_pouch`, `hands_shells`)
- "A rifle being moved around and rattled constantly. Bright sounding" by serøutōnin--deprivəd, https://freesound.org/people/ser%C3%B8ut%C5%8Dnin--depriv%C9%99d/sounds/719241/ (`hands_down`, `hands_pouch`, `hands_up`)
- "GUNMech_M1 GARAND HANDLING_MP.wav" by MPierluissi, https://freesound.org/people/MPierluissi/sounds/460850/ (`hands_down`, `hands_up`)
- "Hunting Rifle" by Kohnn, https://freesound.org/people/Kohnn/sounds/701049/ (`hands_down`, `hands_up`)
- "223 SnapCaps into Metal Mag Handling" by loganzsound, https://freesound.org/people/loganzsound/sounds/870997/ (`hands_pouch`, `hands_shells`)

## Blows on wood (freesound.org)

- `assets/audio/structure/` is mixed by `tools/audio/wood_blows.mjs` out of the recordings below. Every page said CC0 1.0 (public domain) on 2027-01-01. No credit is required; this list is the record. The recordings themselves are not in this repository (the public preview files were used).
- "Door pounding - increasing intensity" by jhumbucker, https://freesound.org/s/250539/ (`blow_*`, `break_1`)
- "Body Hitting Wooden Door" by FlatHill, https://freesound.org/s/211450/ (`blow_4`, `break_2`)
- "Door bangs, wood, 2011.wav" by TRP, https://freesound.org/s/577276/ (`blow_3`)
- "DCA Wood Block Break and Fall.wav" by darcyadam, https://freesound.org/s/651473/ (`blow_1`, `blow_2`)
- "Wooden Door breaks" by Saladsounds, https://freesound.org/s/723974/ (`break_*`)
- "WOODBrk_Layered Cracking Thin Plywood Board Splinters x 7" by harrisonlace, https://freesound.org/s/873248/ (`break_*`)
- "wood destruction" by ssierra1202, https://freesound.org/s/391961/ (`break_2`)

## Garden (freesound.org)

- `assets/audio/garden/` is mixed by `tools/audio/garden_sounds.mjs` out of the recordings below. Every page said CC0 1.0 (public domain) on 2027-01-02. No credit is required; this list is the record. The recordings themselves are not in this repository (the public preview files were used).
- "Hand digging dirt, leaves crunch.wav" by SpliceSound, https://freesound.org/s/260130/ (`dig_*`)
- "Shovel_dirt.wav" by dr19, https://freesound.org/s/353907/ (`dig_*`)
- "Plant Growing" by IENBA, https://freesound.org/s/648958/ (`pick_*`)
- "Pull Plant" by Jofae, https://freesound.org/s/387083/ (`pick_*`)
- "13-1 Watering, kettle" by 16GPanskaKomarkova_Marina, https://freesound.org/s/496739/ (`pour_*`)
- "Watering Plants" by Ultra-Edward, https://freesound.org/s/839096/ (`pour_*`)
- "Filling up a water bottle.wav" by asagatov, https://freesound.org/s/323003/ (`draw_1`)
- "Water pouring into bottle" by GreenHill08, https://freesound.org/s/871007/ (`draw_2`)

## Padlock (freesound.org)

- `assets/audio/padlock/` is mixed by `tools/audio/padlock_sounds.mjs` out of the recordings below. Every page said CC0 1.0 (public domain) on 2027-01-03. No credit is required; this list is the record. The recordings themselves are not in this repository (the public preview files were used).
- "Lock 1 - Close Lock 3.wav" by SpaceJoe, https://freesound.org/s/342618/ (`lock_1`)
- "Lock 1 - Close Lock 2.wav" by SpaceJoe, https://freesound.org/s/342619/ (`lock_2`)
- "Turning the key in a steel padlock" by ani_music, https://freesound.org/s/632480/ (`unlock_*`)
- "Lock 1 - Remove Key 2.wav" by SpaceJoe, https://freesound.org/s/342631/ (`unlock_2`)

## Muzzle flames (Kenney Particle Pack)

- "Particle Pack" 1.1 by Kenney, https://kenney.nl/assets/particle-pack, CC0 1.0 (public domain). No credit is required; this line is the record.
- `assets/textures/firearm/muzzle_flash.png` is its `muzzle_02` to `muzzle_05` made smaller, side by side and coloured (pale core, orange edge).

## Cooking pot (Poly Haven)

- "Pot Enamel 01" by Kuutti Siitonen, https://polyhaven.com/a/pot_enamel_01, CC0 1.0 (public domain, downloaded 2026-12-31). No credit is required; this line is the record.
- `assets/models/style_a/items/cooking_pot.glb` is that model made simpler (11,416 to 2,854 triangles) by `tools/blender/crafting_items.py`. The other items of that script (stew, fried rice, salad, jam, wire, cooked ramen, mixed grill, frying pan, ramen pot, kettle, grill grate, scrap metal) are made by this project.
