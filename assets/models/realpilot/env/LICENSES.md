# 2단계 시험판 환경(건물·땅·나무) — 출처와 라이선스

2026-11-30 · 브랜치 `art-real-env` · 비교용 시험판(메인에 넣지 않음)

`textures/` 폴더의 파일은 `tools/blender/realpilot_env_textures.py`가 아래 CC0 소재로 만든 결과물이다. 원본 소재(zip, 1K JPG)는 저장소에 넣지 않았고 `C:/Users/박서준/Desktop/클로드/Project-ZSS-downloads/`의 `ambientcg/`, `polyhaven/`에만 있다. 저장소에 들어온 것은 가공한 텍스처뿐이며 모두 CC0 소재만으로 만들었다. 로그인이 필요한 곳에서는 아무것도 받지 않았다.

다시 만드는 명령(저장소 루트에서):

```
"/c/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python tools/blender/realpilot_env_textures.py -- "C:/Users/박서준/Desktop/클로드/Project-ZSS-downloads" assets/models/realpilot/env/textures
```

## 모델 (GLB)

아래 표의 GLB(`*.glb`, `buildings/`, `yards/`)는 Blender 5.3에서 스크립트가 처음부터 만든 도형이다. 외부 모델을 가져오지 않았고 GLB 안에 텍스처가 없다(재질 이름 `rp_opaque`·`rp_cutout`과 정점 색 알파의 층 번호만 있고, 게임이 `layers.json` 순서대로 `textures/`의 텍스처를 입힌다). 저작권이 걸린 외부 소재는 아래 텍스처뿐이며 모두 CC0다.

| 파일 | 만든 스크립트 |
| --- | --- |
| `buildings/`의 외벽 12개, 모서리 기둥 6개(`*_corner`), 문 둘레 6개(`*_door`), 바닥 3개, `dev_wall`, `window_wall`, `dev_door`, `door_leaf`, `dev_floor` | `tools/blender/realpilot_env_walls.py` |
| `buildings/roof_*` 6개, `buildings/villa_parapet` | `tools/blender/realpilot_env_roofs.py` |
| `tree_broadleaf`, `tree_conifer`, `tree_pine`, `tree_zelkova`(뒤의 둘은 2026-12-28에 더함), `bush`, `rock` | `tools/blender/realpilot_env_nature.py` |
| `buildings/bed`, `table`, `chair`, `shelf`, `sofa`, `kitchen`, `counter`, `dev_cabinet`, `dev_crate`, `dev_storage_box`, `dev_storage_box_container` | `tools/blender/realpilot_env_furniture.py` |
| `yards/` 17개, `buildings/trailer_step`, `trailer_running_gear`, `repair_roller_door`, `bricks`, `bridge_rail` | `tools/blender/realpilot_env_yards.py` |
| `workbench`(2026-12-31, 플레이어가 짓는 작업대) | `tools/blender/workbench.py` |
| `fence`, `fence_gate`, `fence_gate_leaf`(2027-01-01, 플레이어가 짓는 울타리와 문) | `tools/blender/fence.py` |
| `barricade`(2027-01-01, 플레이어가 짓는 바리케이드) | `tools/blender/fence.py` |
| `items/` 54개(`gun_*` 35 + 내장 `socket_*` 빈 오브젝트, `att_*` 13, `ammo_*` 6 — 외부 모델·새 텍스처 없음, 기존 `layers.json` 층만 사용) | `tools/blender/realpilot_guns_rp.py` |

## 텍스처 (`textures/`)

공통 가공: 1K 원본을 512x512로 줄이고(상자 평균), 채도·대비·색조를 조정한 뒤 평균 밝기(sRGB)를 흐린 날 분위기에 맞게 맞췄다. 2차 작업(2026-11-30, "일단 그래픽 부담 없이 만들어봐")부터 모든 파일이 512x512다(게임이 전부를 텍스처 배열 하나에 층으로 넣는다). 불투명은 JPG, 구멍 뚫린 세 장(`leaves`, `needles`, `chain_link`)만 RGBA PNG다. 노멀 맵은 더 쓰지 않아서 22장을 모두 지웠고 스크립트도 만들지 않는다. 이어 붙는 성질은 그대로다(픽셀별 색 조정, 주기 블러, 통째 90도 회전, 감싸기 합성, 반복 수가 정수인 줄무늬 그리기만 썼다).

| 파일 | 크기 | 만든 방법 | 들어간 소재 | 라이선스 |
| --- | --- | --- | --- | --- |
| `siding_albedo.jpg` | 512x512 | 채도 낮춤·밝기 맞춤, Leaking003 얼룩 곱하기 | ambientCG `WoodSiding009`, ambientCG `Leaking003` | CC0 |
| `brick_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Bricks097` | CC0 |
| `panel_albedo.jpg` | 512x512 | 채도 낮춤·밝기 맞춤, Leaking003 얼룩 곱하기 | Poly Haven `painted_plaster_wall`, ambientCG `Leaking003` | CC0 |
| `logs_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Wood076` | CC0 |
| `metal_siding_albedo.jpg` | 512x512 | 합성: 푸른 기 도는 흰 페인트 바탕(원본 사진의 잔무늬만 남김)에 가로 이음매 6줄을 그리고(홈 2줄·그늘·밝은 턱), 원본 사진의 녹을 이음매 아래로 모아 흘러내리게 섞음, Leaking003 녹물 얼룩 | Poly Haven `rusty_metal_02`, ambientCG `Leaking003` | CC0 |
| `corrugated_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | Poly Haven `worn_corrugated_iron` | CC0 |
| `plaster_albedo.jpg` | 512x512 | 대비 올림·밝기 맞춤, Leaking003 얼룩 약하게 | ambientCG `PaintedPlaster017`, ambientCG `Leaking003` | CC0 |
| `trim_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `PaintedWood009C` | CC0 |
| `door_albedo.jpg` | 512x512 | 문짝만 잘라 512로, 유리 여섯 칸을 같은 문의 아래 널 무늬로 메워 나무 패널로 바꿈 | ambientCG `Door001` | CC0 |
| `roof_tile_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `RoofingTiles014B` | CC0 |
| `roof_slate_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | Poly Haven `grey_roof_tiles_02` | CC0 |
| `roof_tar_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | Poly Haven `bitumen` | CC0 |
| `floor_wood_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `WoodFloor067B` | CC0 |
| `floor_tile_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Tiles141` | CC0 |
| `concrete_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Concrete040` | CC0 |
| `grass_albedo.jpg` | 512x512 | 채도 낮춤(올리브색), Ground037 맨땅을 낮은 주파수 마스크로 섞음 | ambientCG `Grass004`, ambientCG `Ground037` | CC0 |
| `forest_floor_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Ground023` | CC0 |
| `dirt_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Ground054` | CC0 |
| `asphalt_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Asphalt027C` | CC0 |
| `sidewalk_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `PavingStones136` | CC0 |
| `gravel_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Gravel022` | CC0 |
| `bark_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Bark012` | CC0 |
| `rock_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Rock057` | CC0 |
| `planks_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Planks012` | CC0 |
| `rust_metal_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `PaintedMetal013` | CC0 |
| `ext_tile_albedo.jpg` | 512x512 | 90도 돌림(타일이 가로로 눕게), 채도 낮춤·아이보리 색조, Leaking003 물때 얼룩 | Poly Haven `long_white_tiles`, ambientCG `Leaking003` | CC0 |
| `dryvit_albedo.jpg` | 512x512 | 따뜻한 크림색 색조·대비 조정, `concrete_wall_003`의 밝기 무늬(얼룩·잔금)를 약하게 곱함, Leaking003 물때 얼룩 | Poly Haven `white_stucco_02`, Poly Haven `concrete_wall_003`, ambientCG `Leaking003` | CC0 |
| `roof_green_albedo.jpg` | 512x512 | 평균 색을 옥상 방수 녹색(sRGB 60,120,80) 쪽으로 70% 당기고 채도·대비 낮춤 | Poly Haven `painted_concrete` | CC0 |
| `fabric_albedo.jpg` | 512x512 | 색을 빼고(원본은 파란 리넨) 밝은 회베이지 색조, 대비 올림 | Poly Haven `rough_linen` | CC0 |
| `wood_furniture_albedo.jpg` | 512x512 | 채도 조금 낮춤, 밝기 맞춤(결은 그림의 가로 방향) | Poly Haven `walnut_veneer_02` | CC0 |
| `leaves_albedo.png` | 512x512 | 잎 9장을 감싸기(wrap) 방식으로 흩뿌려 만든 이어지는 잎 면, 알파 = Opacity, 투명 부분에 색 번짐 | ambientCG `LeafSet024` | CC0 |
| `needles_albedo.png` | 512x512 | 가지 3개를 아래로 늘어지게 흩뿌려 만든 이어지는 침엽 면, 알파 = Opacity, 색 번짐 | ambientCG `LeafSet019` | CC0 |
| `chain_link_albedo.png` | 512x512 | Opacity를 알파로(철사 굵게), 철사 색을 투명 부분에 번짐 | ambientCG `Fence003` | CC0 |

## 받은 원본 (쓴 것)

모두 2026-11-30에 받았다. ambientCG 파일은 `ambientcg/<AssetId>_1K-JPG/` 폴더 안에 zip과 푼 그림이 같이 있다(`Ground054`, `Leaking003`은 캐릭터 작업 때 받은 것을 다시 썼고 zip이 `ambientcg/` 바로 아래에 있다). Poly Haven은 zip이 아니라 1K JPG 색 그림 한 장을 `polyhaven/<이름>/`에 받았다(1차 때 같이 받은 OpenGL 노멀 그림은 이제 쓰지 않아 아래 "쓰지 않은 것"으로 옮겼다).

| 받은 파일 | 출처 주소 | 라이선스 | 받은 날 | 확인한 곳 | 크기(바이트) | sha256 |
| --- | --- | --- | --- | --- | --- | --- |
| `ambientcg/Asphalt027C_1K-JPG/Asphalt027C_1K-JPG.zip` | https://ambientcg.com/get?file=Asphalt027C_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Asphalt027C (API `full_json?id=`로 존재 확인) | 9203228 | `a172934828a013f3c1d481bed11c068871484a15621e9878d1ca4bfd657b56ce` |
| `ambientcg/Bark012_1K-JPG/Bark012_1K-JPG.zip` | https://ambientcg.com/get?file=Bark012_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Bark012 (API `full_json?id=`로 존재 확인) | 10336310 | `6e26e4c24fe53cf564909b371afbfc84041d9077f39bf8eb4ae16951df1c4763` |
| `ambientcg/Bricks097_1K-JPG/Bricks097_1K-JPG.zip` | https://ambientcg.com/get?file=Bricks097_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Bricks097 (API `full_json?id=`로 존재 확인) | 5172084 | `97b5df360161e48bcfed609aef361e8115b680ddc0aea4ad9321d4b00e222ad0` |
| `ambientcg/Concrete040_1K-JPG/Concrete040_1K-JPG.zip` | https://ambientcg.com/get?file=Concrete040_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Concrete040 (API `full_json?id=`로 존재 확인) | 9104196 | `24af2b6826d114cc6c55106d9a49bf71b6bf32f710111708dadce0152e28677f` |
| `ambientcg/Door001_1K-JPG/Door001_1K-JPG.zip` | https://ambientcg.com/get?file=Door001_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Door001 (API `full_json?id=`로 존재 확인) | 2557547 | `025747c11257878c487824811ed0668440d6db089cd9e4a2c0c925c914330145` |
| `ambientcg/Fence003_1K-JPG/Fence003_1K-JPG.zip` | https://ambientcg.com/get?file=Fence003_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Fence003 (API `full_json?id=`로 존재 확인) | 6676516 | `235f74060d50f379ab0154d7130178fff65ceaf6a6f8e5615260d57ec0f3e1f2` |
| `ambientcg/Grass004_1K-JPG/Grass004_1K-JPG.zip` | https://ambientcg.com/get?file=Grass004_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Grass004 (API `full_json?id=`로 존재 확인) | 11003149 | `4b63495f459db8481f4d5144e4e9069345c81cf898cc71f2216f5dd3bb344469` |
| `ambientcg/Gravel022_1K-JPG/Gravel022_1K-JPG.zip` | https://ambientcg.com/get?file=Gravel022_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Gravel022 (API `full_json?id=`로 존재 확인) | 10076010 | `7049ff2bd4d8f87317c26bbffb8c5621208fbfcc615765038eef92fd227c220f` |
| `ambientcg/Ground023_1K-JPG/Ground023_1K-JPG.zip` | https://ambientcg.com/get?file=Ground023_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Ground023 (API `full_json?id=`로 존재 확인) | 10511615 | `ba1b8ccaf4558b6f72e3e6af98189f33a35e9757e721ef20eaec1297f306ddc2` |
| `ambientcg/Ground037_1K-JPG/Ground037_1K-JPG.zip` | https://ambientcg.com/get?file=Ground037_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Ground037 (API `full_json?id=`로 존재 확인) | 10574958 | `4e69db2b7251b1736fa70fe6fe4ab80d64bd220117dd5dd4c7caaead51c2574e` |
| `ambientcg/Ground054_1K-JPG.zip` | https://ambientcg.com/get?file=Ground054_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Ground054 (API `full_json?id=`로 존재 확인) | 8674949 | `b325ec2f167dce95a0fabc61a2104641288cf20915419578c3efdb46200c563e` |
| `ambientcg/LeafSet019_1K-JPG/LeafSet019_1K-JPG.zip` | https://ambientcg.com/get?file=LeafSet019_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/LeafSet019 (API `full_json?id=`로 존재 확인) | 5544781 | `3654e5cd156ee99192ca0d006f08bdb6d1470f6a9686be2dfad625b37a135d55` |
| `ambientcg/LeafSet024_1K-JPG/LeafSet024_1K-JPG.zip` | https://ambientcg.com/get?file=LeafSet024_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/LeafSet024 (API `full_json?id=`로 존재 확인) | 4744373 | `5038f0dfb53647b2eed16adb9043f530f82a4fde3321f91ae59df74ba2f7ace1` |
| `ambientcg/Leaking003_1K-JPG.zip` | https://ambientcg.com/get?file=Leaking003_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Leaking003 (API `full_json?id=`로 존재 확인) | 4050906 | `d3c3d45b1db3369ef755ff0d92e9e7b5f8bf6e832309f4970ed99f3d45dec9fa` |
| `ambientcg/PaintedMetal013_1K-JPG/PaintedMetal013_1K-JPG.zip` | https://ambientcg.com/get?file=PaintedMetal013_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/PaintedMetal013 (API `full_json?id=`로 존재 확인) | 10344261 | `4411d866bae2da2765ba16648577c12e0482bd6bc376e46f6665fb8cd8b7655f` |
| `ambientcg/PaintedPlaster017_1K-JPG/PaintedPlaster017_1K-JPG.zip` | https://ambientcg.com/get?file=PaintedPlaster017_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/PaintedPlaster017 (API `full_json?id=`로 존재 확인) | 4721132 | `bae0380d82b6ccac8943b4980417cb3c9de5c896218339c108056f1dfb8e886c` |
| `ambientcg/PaintedWood009C_1K-JPG/PaintedWood009C_1K-JPG.zip` | https://ambientcg.com/get?file=PaintedWood009C_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/PaintedWood009C (API `full_json?id=`로 존재 확인) | 7651990 | `8cf82da3036a33a681dceb8c25a7e3f203d08d687f719969f7c060d3f09f0997` |
| `ambientcg/PavingStones136_1K-JPG/PavingStones136_1K-JPG.zip` | https://ambientcg.com/get?file=PavingStones136_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/PavingStones136 (API `full_json?id=`로 존재 확인) | 6477861 | `a0934b008683333265e061319aa1ceb018b3a721969147606415033b27a13ae3` |
| `ambientcg/Planks012_1K-JPG/Planks012_1K-JPG.zip` | https://ambientcg.com/get?file=Planks012_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Planks012 (API `full_json?id=`로 존재 확인) | 8489110 | `250b8a2e770342e761d55361ae664b76db07a4ad8aaa5248cafdb64c6e9075d5` |
| `ambientcg/Rock057_1K-JPG/Rock057_1K-JPG.zip` | https://ambientcg.com/get?file=Rock057_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Rock057 (API `full_json?id=`로 존재 확인) | 5040666 | `2a1da623c7acfb56060b961bb0a4792ffb519466b3195a2a9f269032db58215c` |
| `ambientcg/RoofingTiles014B_1K-JPG/RoofingTiles014B_1K-JPG.zip` | https://ambientcg.com/get?file=RoofingTiles014B_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/RoofingTiles014B (API `full_json?id=`로 존재 확인) | 6481693 | `62a52cd30b95a91b159fedf3b7f056f88316f16ec479daae285937052fe181f9` |
| `ambientcg/Tiles141_1K-JPG/Tiles141_1K-JPG.zip` | https://ambientcg.com/get?file=Tiles141_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Tiles141 (API `full_json?id=`로 존재 확인) | 4974199 | `6ee56eba21592b9c02c6ee78dd93c6b585b62a2558d143d53e19457c82379d52` |
| `ambientcg/Wood076_1K-JPG/Wood076_1K-JPG.zip` | https://ambientcg.com/get?file=Wood076_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Wood076 (API `full_json?id=`로 존재 확인) | 8736004 | `7b3ef3993f9e320be5f4409d7d63c6d9194773ace68b31cafbffb934e3626ae1` |
| `ambientcg/WoodFloor067B_1K-JPG/WoodFloor067B_1K-JPG.zip` | https://ambientcg.com/get?file=WoodFloor067B_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/WoodFloor067B (API `full_json?id=`로 존재 확인) | 7223484 | `508256c8adcd67060ef2510eceaabca040bef02d7eb1c5b54e7cd69c4888bc82` |
| `ambientcg/WoodSiding009_1K-JPG/WoodSiding009_1K-JPG.zip` | https://ambientcg.com/get?file=WoodSiding009_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/WoodSiding009 (API `full_json?id=`로 존재 확인) | 4257092 | `58512fc4df9b7ff0d9adb49bb562e8e7f65b510de6231afadf124505b6274de4` |
| `polyhaven/bitumen/bitumen_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/bitumen/bitumen_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/bitumen (API `files/bitumen`의 md5와 일치) | 451335 | `fa09ed33d59c3bb90ef70d36352207e2e1ca5564cfc61295c0124d1a7d785808` |
| `polyhaven/grey_roof_tiles_02/grey_roof_tiles_02_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/grey_roof_tiles_02/grey_roof_tiles_02_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/grey_roof_tiles_02 (API `files/grey_roof_tiles_02`의 md5와 일치) | 402212 | `3f001b2f07b5b1f4f8475187ed8fde2699319b15dfcf72ea4741570679560fe7` |
| `polyhaven/painted_plaster_wall/painted_plaster_wall_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/painted_plaster_wall/painted_plaster_wall_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/painted_plaster_wall (API `files/painted_plaster_wall`의 md5와 일치) | 686726 | `440310f05af089f2c93353167573403cbc3f805948203237b5d26431eeb9e19c` |
| `polyhaven/worn_corrugated_iron/worn_corrugated_iron_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/worn_corrugated_iron/worn_corrugated_iron_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/worn_corrugated_iron (API `files/worn_corrugated_iron`의 md5와 일치) | 868207 | `8980bec97815510c828cb6b3d840c05345eb44212e34c212c39ec54c0abecaa3` |
| `polyhaven/concrete_wall_003/concrete_wall_003_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/concrete_wall_003/concrete_wall_003_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/concrete_wall_003 (API `files/concrete_wall_003`의 md5와 일치) | 264756 | `7d1d4b9f5ed1aa3e6385ef3232e26e123a3dac5f364e44f9f34784e39bf8d6bb` |
| `polyhaven/long_white_tiles/long_white_tiles_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/long_white_tiles/long_white_tiles_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/long_white_tiles (API `files/long_white_tiles`의 md5와 일치) | 619644 | `0aa70e14117e9b1fbf726868675f6afa8fd62a2691f7ba3964f47796df06cd9c` |
| `polyhaven/painted_concrete/painted_concrete_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/painted_concrete/painted_concrete_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/painted_concrete (API `files/painted_concrete`의 md5와 일치) | 995059 | `eac7181921fdafb99aa46be75b664b32387c203e11e11b69ef352ad2aaae1203` |
| `polyhaven/rough_linen/rough_linen_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rough_linen/rough_linen_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/rough_linen (API `files/rough_linen`의 md5와 일치) | 835801 | `04897d7611d7390ddf5b2c6f7273f448dfc48341fdbd1f4f207fa30b331d7f57` |
| `polyhaven/rusty_metal_02/rusty_metal_02_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rusty_metal_02/rusty_metal_02_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/rusty_metal_02 (API `files/rusty_metal_02`의 md5와 일치) | 564932 | `adaf094391518b6afe787a123942110aa88ef521c844f970b124420f5ed5d3d9` |
| `polyhaven/walnut_veneer_02/walnut_veneer_02_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/walnut_veneer_02/walnut_veneer_02_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/walnut_veneer_02 (API `files/walnut_veneer_02`의 md5와 일치) | 592833 | `0e066c9876dc2517f2571f3d177e892b5631020d27b16cfd385a80a69493fdea` |
| `polyhaven/white_stucco_02/white_stucco_02_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/white_stucco_02/white_stucco_02_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/white_stucco_02 (API `files/white_stucco_02`의 md5와 일치) | 704132 | `1bd4c13b65d5a56615ef14d077f39b8907a71ea7cea6c2414cf55f900d03adbc` |

## 쓰지 않은 것

- 후보로 받아서 눈으로 비교한 뒤 쓰지 않은 것(모두 CC0, 같은 날 같은 방법으로 받았고 내려받기 폴더에만 남아 있다):
  - ambientCG: `Asphalt019`, `Asphalt026C`, `Bark006`, `Bricks085`, `Bricks090`, `Concrete032`, `Concrete036`, `CorrugatedSteel003`(1차 때 `metal_siding`에 썼으나 2차에서 바꿈), `CorrugatedSteel005`, `CorrugatedSteel007A`, `CorrugatedSteel009`, `Fabric061`, `Fence001`, `Fence006`, `Grass001`, `Grass007`, `Gravel040`, `Ground038`, `Ground070`, `LeafSet010`, `LeafSet016`, `LeafSet022`, `PaintedMetal006`, `PaintedMetal012`, `PaintedPlaster006`, `PaintedWood005`, `PavingStones142`, `PavingStones144`, `PineNeedles001`, `Planks020`, `Planks038`, `Plaster007`, `Rock059`, `RoofingTiles001`, `RoofingTiles005`, `RoofingTiles015C`, `Tiles133D`, `Tiles142`, `Wood035`, `WoodFloor065B`, `WoodSiding005`
  - Poly Haven(2차 후보, 색 그림 1K 한 장씩): `blue_metal_plate`, `concrete_floor_painted`, `concrete_wall_004`, `interior_tiles`, `mocha_oak_veneer`, `natural_walnut_veneer`, `oak_veneer_05`, `painted_metal_shutter`, `rounded_square_tiled_wall`, `rusty_metal_sheet`, `rusty_metal_shutter`, `white_stucco`
  - Poly Haven: `clay_roof_tiles_02`, `dirty_concrete`, `forest_leaves_02`, `grey_plaster_02`, `plastered_wall_02`, `roof_slates_02`, `rusty_corrugated_iron`, `rusty_painted_metal`, `tarred_gravel`, `weathered_plank_siding`, `white_planks_clean`, `wood_peeling_paint_weathered`, `worn_plaster_wall`
- 원본의 노멀(NormalGL·NormalDX, Poly Haven `*_nor_gl_1k.jpg` 5장: `bitumen`, `grey_roof_tiles_02`, `painted_plaster_wall`, `worn_corrugated_iron` 등 1차 때 받은 것)·Roughness·AmbientOcclusion·Displacement·Metalness 맵: 쓰지 않는다. 노멀 맵은 1차 때 22장을 만들었다가 2차에서 지웠다(게임이 쓰지 않음).
- `glass`, `plastic` 재질: 텍스처 없음(게임 쪽에서 처리). `planks_v`는 `planks_albedo.jpg`를 게임이 돌려 쓰는 것이라 파일이 따로 없다.
- 로그인이 필요한 곳(Sketchfab, Fab/Quixel 등), CC-BY·비상업 라이선스 소재, AI 생성 서비스, 유료 에셋: 받지 않았다.
- 다른 사이트: 쓰지 않았다. 요청한 곳은 `ambientcg.com`(API와 `get?file=`, 이 주소는 ambientCG 자체 내려받기 서버 `acg-download.struffelproductions.com`으로 넘겨 준다), `docs.ambientcg.com`, `api.polyhaven.com`(2차에서는 `assets?t=textures` 목록과 `files/<이름>`), `dl.polyhaven.org`, `polyhaven.com/license`뿐이다. ambientCG 미리보기 그림은 받지 않았다.

## 한국식 재질 — 딱 맞는 CC0가 없던 것

- 외장 타일(`ext_tile`): ambientCG·Poly Haven에 한국 빌라·아파트 외장 타일 그대로인 소재는 없다. 가장 가까운 Poly Haven `long_white_tiles`(길쭉한 흰 타일, 줄눈 있음)를 눕혀서 썼다. 2 m 반복에 타일 24단 × 6장(한 장 약 8 × 33 cm)이라 실제 외장 타일(약 6 × 23 cm)보다 조금 크다.
- 드라이비트(`dryvit`): 전용 소재는 없다. 흰 스터코(`white_stucco_02`)에 얼룩·잔금 무늬와 물때를 합성한 대용이다. 땜질 자국은 뚜렷하지 않다.
- 옥상 녹색 우레탄(`roof_green`): 전용 소재는 없다. 녹색 페인트가 벗겨진 콘크리트(`painted_concrete`)를 옥상 방수 녹색으로 맞춘 대용이다.
- 컨테이너 사무실 철판(`metal_siding`): 흰 페인트 골 철판 사진이 없어서 이음매를 그려 합성했다.

## 확인하지 못한 것

- 라이선스는 사이트 전체 안내(ambientCG 라이선스 문서, Poly Haven 라이선스 페이지)로 확인했다. 두 사이트의 API 응답에는 에셋별 라이선스 항목이 따로 없어서 에셋마다 문구를 대조하지는 못했다.
- 텍스처는 Blender로 만든 2×2 이어 붙이기 견본과 이음매 수치로만 확인했다. Godot 안에서, 게임 카메라 거리와 조명으로는 보지 않았다(2차 작업도 같다).
- 2차에서 고른 Poly Haven 7개는 API `files/<이름>`의 md5와 받은 파일이 일치하는 것까지 확인했다. 에셋 페이지 자체는 열어 보지 않았다.
- `Fabric061`은 이 작업 전에 내려받기 폴더에 이미 있던 것이라 출처·날짜를 직접 확인하지 못했고, 쓰지도 않았다.

## 2026-12-04 부산 맵 작업에서 더한 것 (브랜치 art-real-busan)

원본은 저장소에 넣지 않았다. 위치는 `D:/LAST-HAVEN/Project-ZSS-downloads/` 아래다(2026-12-03부터 작업 폴더가 D 드라이브로 옮겨졌다. 위 표의 상대 경로도 이 폴더 기준이다). 2026-11-30 것은 앞선 작업이 후보로 받아 둔 것이고, 2026-12-04 것은 사용자가 내려받기를 승인해 조정자가 받아 둔 것이다(md5 확인은 조정자가 했다). 이 작업에서는 아무것도 내려받지 않았고 로그인하지 않았다. 색 그림만 썼다(노멀·거칠기 맵은 쓰지 않음). 모두 `tools/blender/realpilot_env_textures.py`가 512×512로 줄이고 이어 붙여 만든다.

| 만든 파일 | 원본 | 에셋 페이지 | 라이선스 | 받은 날 | 원본 크기(바이트) | 원본 SHA-256 |
| --- | --- | --- | --- | --- | --- | --- |
| `textures/shutter_albedo.jpg` | `polyhaven/painted_metal_shutter/painted_metal_shutter_diff_1k.jpg` | https://polyhaven.com/a/painted_metal_shutter | CC0 | 2026-11-30 | 627333 | `278394aabcb5a5bd560d9904358682acc5af23666b22bd1f12558789da4aa4d2` |
| `textures/conc_wall_albedo.jpg` | `polyhaven/concrete_wall_004/concrete_wall_004_diff_1k.jpg` | https://polyhaven.com/a/concrete_wall_004 | CC0 | 2026-11-30 | 531968 | `446261c8d9ae49e5ca9858fe590a71a53cbd3c3b5fcf54f6adcc5c14a649c14f` |
| `textures/dirty_conc_albedo.jpg` | `polyhaven/dirty_concrete/dirty_concrete_diff_1k.jpg` | https://polyhaven.com/a/dirty_concrete | CC0 | 2026-11-30 | 666452 | `322c588a5e883c27743c9555833ca3c4e95fbb20796a81559bb082a94569ce2c` |
| `textures/asphalt_fine_albedo.jpg` | `polyhaven/tarred_gravel/tarred_gravel_diff_1k.jpg` | https://polyhaven.com/a/tarred_gravel | CC0 | 2026-11-30 | 729189 | `7b866b32d73f74f2e493f98828391587aed5b2cd24c47619ce7188b40079e627` |
| `textures/brick_red_albedo.jpg` | `ambientcg/Bricks085_1K-JPG/Bricks085_1K-JPG.zip` | https://ambientcg.com/a/Bricks085 | CC0 1.0 | 2026-11-30 | 4835502 | `93202c41a65e6932e77c7c42519ee5433b90150427ae726042c616c188e570a0` |
| `textures/paver_albedo.jpg` | `ambientcg/PavingStones142_1K-JPG/PavingStones142_1K-JPG.zip` | https://ambientcg.com/a/PavingStones142 | CC0 1.0 | 2026-11-30 | 8528952 | `13f354afee9eb22c73257610ca0cf2b4fe24db97f990b524c36bcdc7202c2ead` |
| `textures/tile_brown_albedo.jpg` | `polyhaven/rectangular_facade_tiles_02/rectangular_facade_tiles_02_diff_2k.jpg` | https://polyhaven.com/a/rectangular_facade_tiles_02 | CC0 | 2026-12-04 | 2818495 | `74aed3c4f535a47d6d68d91d9682b2fead263275bf8b96b52fab0d6f435413d3` |
| `textures/tile_stripe_albedo.jpg` | `polyhaven/square_tiled_wall/square_tiled_wall_diff_2k.jpg` | https://polyhaven.com/a/square_tiled_wall | CC0 | 2026-12-04 | 2211553 | `4738c360c14c7b04f5dee07ef5ba724ab6ed8aeb0627ba0491468a79ba006314` |
| `textures/tile_olive_albedo.jpg` | `polyhaven/rectangular_facade_tiles/rectangular_facade_tiles_diff_2k.jpg` | https://polyhaven.com/a/rectangular_facade_tiles | CC0 | 2026-12-04 | 2288265 | `a8d604be82d451f08094c628e9a49d88aaa9e981bbdd3363d67df48e5643c542` |
| `textures/precast_albedo.jpg` | `polyhaven/precast_concrete_wall/precast_concrete_wall_diff_2k.jpg` | https://polyhaven.com/a/precast_concrete_wall | CC0 | 2026-12-04 | 3212562 | `0558dbb8fb0ad824249069b44ac31f0ae2d31c25151d7c84b369648483cc9e7e` |
| `textures/asphalt_road_albedo.jpg` | `polyhaven/asphalt_04/asphalt_04_diff_2k.jpg` | https://polyhaven.com/a/asphalt_04 | CC0 | 2026-12-04 | 3999385 | `e02ac16d23ea97008c2507cf58bfad7c18a3b5933b5bdea14f7f90f33a784976` |
| `textures/leather_albedo.jpg` | `polyhaven/brown_leather/brown_leather_albedo_2k.jpg` | https://polyhaven.com/a/brown_leather | CC0 | 2026-12-04 | 2137518 | `b0de2403a31efa31e501b0028c0bd8e504d5bd6318f4a5ce90c550c3067f96d8` |

- `ext_tile_s` 층은 새 파일이 없다. `ext_tile_albedo.jpg`를 1.45m 반복으로 다시 쓴다.
- 가구 브랜치가 쓸 층(조정자 요청, 이 브랜치에서는 층 목록 끝에만 붙였다. 새로 내려받은 것 없음):
  - `leather`: 위 표의 Poly Haven `brown_leather`.
  - `cardboard`(`textures/cardboard_albedo.jpg`): 이미 위 표에 있는 Poly Haven `rough_linen`(CC0, `fabric`의 원본)의 색을 빼고 골판지 갈색으로 칠했다.
  - `straw`(`textures/straw_albedo.jpg`): ambientCG `Grass001`(https://ambientcg.com/a/Grass001, CC0), 원본 `ambientcg/Grass001_1K-JPG/Grass001_1K-JPG_Color.jpg`, 1764300바이트, SHA-256 `b9b6d61bc3b6137b868a3447eef18737896acd26d58fe2f4b83ce8c0e9d3f8ad`. 앞선 작업이 후보로 받아 둔 것이다(위 "쓰지 않은 것" 목록에 있지만 이제는 쓴다). 색을 빼고 짚 색으로 칠했다.
  - `steel`(`textures/steel_albedo.jpg`): 사진 없이 스크립트가 만든 결 무늬(잡음을 가로로 늘림). 외부 소재 없음.
  - `enamel`, `rubber`: 텍스처 없는 단색 층. `wood_furniture_r`: `wood_furniture_albedo.jpg`를 90도 돌려 다시 쓴다(새 파일 없음).
- `busan/`의 GLB 18개(창 4종, 실외기, 배수관, 가스관, 계량기, 캐노피, 상자, 세로 간판, 가게 유리, 셔터 2종, 물탱크 2종, 옥탑 계단실, 전봇대)는 `tools/blender/realpilot_env_busan.py`가 Blender 5.3에서 처음부터 만든 도형이다. 외부 모델을 가져오지 않았고 텍스처가 들어 있지 않다.
- 받아 두었지만 쓰지 않은 것(모두 CC0, 내려받기 폴더에만 있음): Poly Haven 텍스처 `brick_wall_13`, `worn_shutter`, `concrete_tile_facade`, 모델 `exterior_aircon_unit`, `rollershutter_door`, `rollershutter_window_01`, `utility_box_01`, `utility_box_02`, `power_box_01`, `modular_pipes`, `modular_pipes_plastic_01`, `street_lamp_01`.
- 구글 스트리트 뷰 등 거리 사진은 소재로 쓰지 않았다. 가게 이름은 지어낸 이름 그대로다.
- 확인하지 못한 것: 에셋 페이지를 직접 열어 라이선스 문구를 대조하지 않았다(Poly Haven·ambientCG 사이트 전체 안내가 CC0이다).

## 가구 2차 (2026-12-04, 브랜치 `art-real-furniture`)

실내 가구·소품 GLB 45개. 모두 Blender 5.3에서 스크립트가 처음부터 만든 도형이고 GLB 안에 텍스처가 없다(기존 층 33개와 정점 색만 쓴다). 외부 모델은 들어가지 않았다. 앞 표의 가구 11개(`tools/blender/realpilot_env_furniture.py`)는 이 스크립트들이 같은 이름으로 다시 만든 것으로 바뀌었다.

| 파일 | 만든 스크립트 |
| --- | --- |
| `buildings/bed`, `sofa`, `table`, `chair`, `kitchen`, `shelf`, `counter`, `stacked_boxes`, `trailer_bed`, `trailer_kitchen`, `trailer_table`, `cabin_stove`, `desk`, `dev_cabinet`, `dev_crate`, `dev_storage_box`, `dev_storage_box_container` | `tools/blender/realpilot_env_furniture2.py` |
| `buildings/market_shelf`, `wall_display`, `medicine_shelf`, `pharmacy_counter`, `checkout`, `cart`, `display_case`, `school_desk`, `board`, `lockers`, `pew`, `altar`, `clinic_bed`, `curtain`, `bars`, `hose_rack` | `tools/blender/realpilot_env_furniture3.py` |
| `buildings/workbench`, `tool_rack`, `machine`, `conveyor`, `drums`, `lumber`, `hay_bales`, `pen`, `pump`, `canopy`, `repair_car`, `fire_engine` | `tools/blender/realpilot_env_furniture4.py` |

공통 도구는 `tools/blender/realpilot_env_furniture_kit.py`다.

### Poly Haven 모델 (받았지만 쓰지 않음)

사용자가 승인해 조정자가 받아 둔 CC0 Poly Haven 모델 16개(`sofa_02`, `sofa_03`, `electric_stove`, `drawer_cabinet`, `wooden_bookshelf_worn`, `modern_wooden_cabinet`, `plastic_monobloc_chair_01`, `metal_office_desk`, `SchoolDesk_01`, `SchoolChair_01`, `cardboard_box_01`, `plastic_crate_01`, `trashbag`, `metal_trash_can`, `medical_box`, `old_bed_frame`; 각 https://polyhaven.com/a/<이름>, `D:/LAST-HAVEN/Project-ZSS-downloads/polyhaven/models/`)는 저장소의 어떤 GLB에도 들어가지 않았다. `sofa_02`와 `SchoolDesk_01`+`SchoolChair_01`을 `tools/blender/realpilot_env_furniture_ph.py`로 줄여서 시험해 봤으나 직접 만든 것보다 못해서 버렸다(이유는 `notes/art-real-furniture.md`). 시험 그림 `art/samples/realpilot/furniture/polyhaven_trial_not_used.png`만 그 두 모델(CC0)에서 나온 것이다. 이번 작업에서 새로 받은 파일은 없다.

## 가구 2차 다듬기 (2026-12-04, 브랜치 `art-real-busan`)

가구 GLB 45개를 같은 스크립트(`realpilot_env_furniture2.py`·`3.py`·`4.py`, `realpilot_env_furniture_kit.py`)로 다시 만들었다. 달라진 것은 조각이 가리키는 층 번호와 정점 색, 일부 도형뿐이다(가구용 층 `leather`·`enamel`·`steel`·`cardboard`·`straw`·`rubber`·`wood_furniture_r`과 `shutter`를 쓴다. 층의 텍스처와 출처는 위 건물 쪽 절에 있다). 외부 모델·새 텍스처·새로 받은 파일은 없다. Poly Haven 모델과 Fab 파일은 쓰지 않았다. `art/samples/realpilot/furniture/`의 `*_r2_*` 그림은 모두 이 저장소의 조각을 Godot에서 찍은 것이다.

## 가구 3차 (2026-12-05, 브랜치 `art-real-busan`): Fab 의 CC BY 4.0 작품 넷

사용자 결정(2026-12-05 "가", `docs/15_risks_and_open_questions.md` 35.7): Fab 에서 받은 것 가운데 CC BY 4.0 넷만 쓴다. Standard 라이선스 넷(Old & Worn Furniture Pack, Neighborhood Market Kit, Gas Station Drink Cooler, Dirty Plastic Crate)은 쓰지 않았고, 모양을 본뜨지도 않았다. 이 저장소의 어떤 파일에도 들어 있지 않다.

라이선스: Creative Commons Attribution 4.0 International, https://creativecommons.org/licenses/by/4.0/ (제작자·작품 이름·원본 주소·라이선스·바꾼 내용을 밝히면 고쳐서 다시 나눠 줄 수 있다). 원본(GLB·FBX·4K 텍스처)은 저장소에 넣지 않았다. 받은 곳과 날짜: Fab, 2026-12-04, 사용자 계정(조정자가 받음). 이 작업에서 새로 받은 파일은 없다.

| 만든 파일 | 작품 · 제작자 | 원본 주소 | 쓴 원본 파일 | 크기(바이트) | SHA-256 | 바꾼 내용 |
| --- | --- | --- | --- | --- | --- | --- |
| `buildings/table.glb` | Aged 4-Piece Furniture Set · Glowbox3D | https://www.fab.com/listings/9846a420-675a-40e1-961c-cb827de71272 | `aged_4_piece_furniture_set.glb`(Fab 변환본)의 원탁(`Cylinder.001`) | 26308956 | `74a7378248f82e9bac9fb17bb03632207b0b74c10db41d141662b36387c947a0` | 7,012 → 380 삼각형(이음매 붙이기 + collapse decimate), 덧붙인 것까지 538, 1.23 m 원탁을 1.32 x 0.88 x 0.80 m 타원으로 늘림, 재질·텍스처 제거, `wood_furniture`·`wood_furniture_r` 층, 정점 색 얼룩·AO, 그릇·신문·컵 덧붙임 |
| `dev_cabinet.glb` | Office furniture · a9908244 | https://www.fab.com/listings/9807dc0b-9d7d-4f3a-bcdc-a403bfdded68 | `office-furniture.zip` 의 `source/Furniture.glb` 가운데 `Sideboard` | 11190996 | `29e69fa236c9772902251c28c672bc50d3a1dcbea74f54140b0b04082aa9c133` | 2,466 → 664 삼각형, 1.33 x 0.79 x 1.45 m 를 0.81 x 0.51 x 1.24 m 로 줄임, 재질·텍스처 제거, 나무결 층 + 유리는 어두운 `enamel` + 손잡이는 `steel`, 정점 색 얼룩·AO |
| `buildings/wall_display.glb` | 같은 작품 | 같음 | 같은 파일의 `Bookshelf` | 같음 | 같음 | 540 삼각형을 격자로 나눠 612(물건까지 884), 2.0 x 0.42 x 2.5 m 를 1.70 x 0.50 x 1.77 m 로 줄임, 재질·텍스처 제거, 나무결 층, 정점 색 얼룩·AO, 선반 위 물건(직접 만든 상자·깡통) 덧붙임 |
| `buildings/repair_car.glb` | Abandoned & junk Car · PLEXUS GAME ASSETS | https://www.fab.com/listings/ee5cffe5-c01f-4129-b56b-70871730b5de | `abandoned-junk-car.zip` 의 `source/SM_JUNKCAR1_DEFORMED2.fbx` (+ `textures/JUNKCAR1_SUBSTANCE_Material__9077_BaseColo.png` 은 밝기만 읽음) | 1660288 (+ 15657469) | `6bf2e2db6229dbe51f01220ec719ee1b385cfadf33d4f2e121e73b6e4feb7dbf` (+ `e0fb6893daa6f8eb442ace5c61b0281ed4117b083930467c13d50d6ce471ae12`) | 29,406 → 약 3,560 삼각형, 4.46 x 1.82 x 1.12 m 를 3.61 x 1.71 m 로 줄이고 0.30 m 올림, 받침 블록 넷(직접 만든 도형) 덧붙임, 재질·텍스처 제거, `rust_metal` 층 + 원본 색 그림의 밝기를 흐리게 읽어 정점 색(그을음·녹·재)으로 옮김, AO |
| `textures/enamel_aged_albedo.jpg` | Abandoned Room Interior · Jimbogies | https://www.fab.com/listings/f64db0d5-d098-412b-9a93-92114d915af2 | `abandoned_room_interior_style_5.glb`(Fab 변환본) 안 재질 `WallPaint01` 의 색 그림(4096x4096 JPEG) | 159848296 | `cddfb79664c3a1ea2cdc115b64c443e74a6bddb12b81ea447482e8dc2f719a6f` | 512x512 로 줄임, 채도 0.30배, 대비 2.4배, 평균 밝기 0.80 으로 맞춤. 층 `enamel_aged`(층 목록 끝에 덧붙임, 불투명 53번째) |

- 만드는 스크립트: `tools/blender/realpilot_env_furniture_fab.py`(조각 넷), `tools/blender/realpilot_env_textures_fab.py`(텍스처와 후보 그림). 둘 다 원본이 없으면 메시지를 내고 아무것도 바꾸지 않는다. Blender 는 `-b --disable-autoexec --factory-startup` 으로 돌렸다(받은 파일 안의 스크립트는 실행되지 않는다. 방 GLB 는 장면으로 열지 않고 JSON 과 JPEG 바이트만 읽는다).
- 네 조각은 기존 조각과 같은 이름·원점·크기(Style A 상자에 맞춤)이고 불투명 그리기 1번, GLB 안에 텍스처가 없다. `realpilot_env_furniture2.py`·`3.py`·`4.py` 를 다시 돌리면 직접 만든 옛 모양으로 되돌아가므로 그 뒤에 `realpilot_env_furniture_fab.py` 를 돌려야 한다.
- `enamel_aged` 층을 쓰는 조각(직접 만든 도형 그대로, 가리키는 층만 바뀜): `buildings/kitchen`(문짝·몸통), `market_shelf`, `medicine_shelf`, `pharmacy_counter`, `checkout`, `lockers`.
- `art/samples/realpilot/furniture/layer_candidates_r3.png`: 같은 GLB 의 `WallPaint01`·`WallPaint02`·`Floor` 색 그림을 512px 로 줄여 나란히 놓은 것(1536x512). `WallPaint02`(녹색 벗겨진 칠)와 `Floor`(더러운 마룻바닥)는 층으로 넣지 않았다.
- 쓰지 않은 것: 같은 작품들의 신발장·벽선반·TV장(Aged 4-Piece), 스탠드(Office furniture), 방 모델과 나머지 텍스처(Abandoned Room Interior). 맞는 기존 조각이 없어서다.
- 확인하지 못한 것: Fab 페이지의 라이선스 표시는 조정자가 2026-12-05 에 다시 본 것(35.7)을 따랐고 이 작업에서 페이지를 직접 열지 않았다. 제작자가 따로 정한 표기 문구가 있는지는 확인하지 못했다.

## 건물 2차 (2026-12-05, 브랜치 `art-real-busan`): 가게 앞과 길 바닥

새로 받은 파일은 없다. 지도·로드뷰를 열거나 받거나 본뜨지 않았다. 실제 상호·로고는 없다(간판 글자는 게임이 지어낸 이름을 `Label3D` 로 쓰는 예전 방식 그대로이고, 텍스처로 구운 글자는 없다).

- 직접 만든 조각 8개(`tools/blender/realpilot_env_busan.py`, Blender 5.3 `-b --factory-startup`, 도형만 있고 GLB 안에 텍스처 없음) → `busan/shop_bay.glb`(18 삼각형), `shop_bay_shut.glb`(20), `shop_bay_half.glb`(26), `shop_door_frame.glb`(38), `awning.glb`(8), `awning_end.glb`(14), `a_frame_sign.glb`(20), `crate_stack.glb`(50). 쓰는 층은 이미 있던 `plastic`(텍스처 없는 단색)·`glass`·`shutter`·`fabric`·`cardboard` 뿐이고, 스크립트가 놓는 간판 띠·발판은 `enamel_aged`·`concrete` 층의 상자다(층의 텍스처와 출처는 위 절들에 있다).
- 간판 띠는 `enamel_aged` 층(가구 3차 표의 CC BY 4.0 텍스처)을 건물 조각에도 쓴다. 표기 의무는 위 표 그대로다.
- 길 바닥의 차선·횡단보도·정지선·주차선·맨홀·빗물받이는 그림 파일이 아니라 `assets/shaders/busan_ground_real.gdshader` 가 계산해 그린다. 보도는 이미 있던 `sidewalk` 층, 마당은 `dirty_conc`·`gravel`, 공터는 `gravel`·`dirt` 층이다. 새 층은 없다(불투명 53 + 오려내기 3 = 56 그대로).

## 텃밭 상자와 빗물통 (2027-01-02, 브랜치 `f7-farming`)

- `garden_bed.glb`, `rain_barrel.glb`: `tools/blender/garden.py`(Blender 5.3 `-b --factory-startup`)가 도형으로 직접 만들었다(558, 1124 삼각형, GLB 안에 텍스처 없음). 재질은 위 표들에 있는 공유 텍스처 층을 쓴다. 새로 받은 파일은 없다. 같은 스크립트가 작물(`style_a/crops/` 39개)과 씨앗·채소 아이템(`style_a/items/` 22개)도 만든다(작물 24개와 아이템 14개는 브랜치 `f7-farming-2`). 그 그림은 스크립트가 직접 그려 구운 것이다.

## 모닥불 받침 (2026-12-27, 브랜치 `campfire`)

- `campfire.glb`: `tools/blender/campfire.py`(Blender 5.3 `-b --factory-startup`)가 도형으로 직접 만들었다(624 삼각형, GLB 안에 텍스처 없음). 받은 파일은 없다. 불꽃과 연기 그림의 출처는 `CREDITS.md`의 Eteru 절에 있다.
