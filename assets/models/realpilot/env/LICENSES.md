# 2단계 시험판 환경(건물·땅·나무) — 출처와 라이선스

2026-11-30 · 브랜치 `art-real-env` · 비교용 시험판(메인에 넣지 않음)

`textures/` 폴더의 파일은 `tools/blender/realpilot_env_textures.py`가 아래 CC0 소재로 만든 결과물이다. 원본 소재(zip, 1K JPG)는 저장소에 넣지 않았고 `C:/Users/박서준/Desktop/클로드/Project-ZSS-downloads/`의 `ambientcg/`, `polyhaven/`에만 있다. 저장소에 들어온 것은 가공한 텍스처뿐이며 모두 CC0 소재만으로 만들었다. 로그인이 필요한 곳에서는 아무것도 받지 않았다.

다시 만드는 명령(저장소 루트에서):

```
"/c/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python tools/blender/realpilot_env_textures.py -- "C:/Users/박서준/Desktop/클로드/Project-ZSS-downloads" assets/models/realpilot/env/textures
```

## 모델 (GLB)

이 폴더의 GLB 53개(`*.glb`, `buildings/`, `yards/`)는 Blender 5.3에서 스크립트가 처음부터 만든 도형이다. 외부 모델을 가져오지 않았고 GLB 안에 텍스처가 없다(재질 이름 `rp_<키>`만 있고, 게임이 `textures/`의 같은 키 텍스처를 입힌다). 저작권이 걸린 외부 소재는 아래 텍스처뿐이며 모두 CC0다.

| 파일 | 만든 스크립트 |
| --- | --- |
| `buildings/`의 외벽 12개와 바닥 3개, `dev_wall`, `window_wall`, `dev_door`, `door_leaf`, `dev_floor` | `tools/blender/realpilot_env_walls.py` |
| `buildings/roof_*` 6개, `buildings/villa_parapet` | `tools/blender/realpilot_env_roofs.py` |
| `tree_broadleaf`, `tree_conifer`, `bush`, `rock` | `tools/blender/realpilot_env_nature.py` |
| `yards/` 17개, `buildings/trailer_step`, `trailer_running_gear`, `repair_roller_door`, `bricks`, `bridge_rail` | `tools/blender/realpilot_env_yards.py` |

## 텍스처 (`textures/`)

공통 가공: 1K 원본을 표의 크기로 줄이고(상자 평균), 채도·대비·색조를 조정한 뒤 평균 밝기(sRGB)를 흐린 날 분위기에 맞게 맞췄다. 노멀은 원본 NormalGL(OpenGL 방식)을 512로 줄이고 다시 정규화했다. 이어 붙는 성질은 그대로다(픽셀별 색 조정, 주기 블러, 통째 90도 회전, 감싸기 합성만 썼다).

| 파일 | 크기 | 만든 방법 | 들어간 소재 | 라이선스 |
| --- | --- | --- | --- | --- |
| `siding_albedo.jpg` | 1024x1024 | 채도 낮춤·밝기 맞춤, Leaking003 얼룩 곱하기 | ambientCG `WoodSiding009`, ambientCG `Leaking003` | CC0 |
| `siding_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `WoodSiding009` | CC0 |
| `brick_albedo.jpg` | 1024x1024 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Bricks097` | CC0 |
| `brick_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Bricks097` | CC0 |
| `panel_albedo.jpg` | 1024x1024 | 채도 낮춤·밝기 맞춤, Leaking003 얼룩 곱하기 | Poly Haven `painted_plaster_wall`, ambientCG `Leaking003` | CC0 |
| `panel_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | Poly Haven `painted_plaster_wall` | CC0 |
| `logs_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Wood076` | CC0 |
| `logs_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Wood076` | CC0 |
| `metal_siding_albedo.jpg` | 512x512 | 90도 돌림(골이 가로), Displacement로 골 음영 굽기, Leaking003 녹물 얼룩 | ambientCG `CorrugatedSteel003`, ambientCG `Leaking003` | CC0 |
| `metal_siding_normal.jpg` | 512x512 | NormalGL을 512로 줄임, 그림과 벡터를 함께 90도 돌림 | ambientCG `CorrugatedSteel003` | CC0 |
| `corrugated_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | Poly Haven `worn_corrugated_iron` | CC0 |
| `corrugated_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | Poly Haven `worn_corrugated_iron` | CC0 |
| `plaster_albedo.jpg` | 512x512 | 대비 올림·밝기 맞춤, Leaking003 얼룩 약하게 | ambientCG `PaintedPlaster017`, ambientCG `Leaking003` | CC0 |
| `plaster_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `PaintedPlaster017` | CC0 |
| `trim_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `PaintedWood009C` | CC0 |
| `door_albedo.jpg` | 512x512 | 문짝만 잘라 512로, 유리 여섯 칸을 같은 문의 아래 널 무늬로 메워 나무 패널로 바꿈 | ambientCG `Door001` | CC0 |
| `roof_tile_albedo.jpg` | 1024x1024 | 채도·대비 조정, 밝기 맞춤 | ambientCG `RoofingTiles014B` | CC0 |
| `roof_tile_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `RoofingTiles014B` | CC0 |
| `roof_slate_albedo.jpg` | 1024x1024 | 채도·대비 조정, 밝기 맞춤 | Poly Haven `grey_roof_tiles_02` | CC0 |
| `roof_slate_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | Poly Haven `grey_roof_tiles_02` | CC0 |
| `roof_tar_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | Poly Haven `bitumen` | CC0 |
| `roof_tar_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | Poly Haven `bitumen` | CC0 |
| `floor_wood_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `WoodFloor067B` | CC0 |
| `floor_wood_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `WoodFloor067B` | CC0 |
| `floor_tile_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Tiles141` | CC0 |
| `floor_tile_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Tiles141` | CC0 |
| `concrete_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Concrete040` | CC0 |
| `concrete_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Concrete040` | CC0 |
| `grass_albedo.jpg` | 1024x1024 | 채도 낮춤(올리브색), Ground037 맨땅을 낮은 주파수 마스크로 섞음 | ambientCG `Grass004`, ambientCG `Ground037` | CC0 |
| `grass_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Grass004` | CC0 |
| `forest_floor_albedo.jpg` | 1024x1024 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Ground023` | CC0 |
| `forest_floor_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Ground023` | CC0 |
| `dirt_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Ground054` | CC0 |
| `dirt_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Ground054` | CC0 |
| `asphalt_albedo.jpg` | 1024x1024 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Asphalt027C` | CC0 |
| `asphalt_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Asphalt027C` | CC0 |
| `sidewalk_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `PavingStones136` | CC0 |
| `sidewalk_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `PavingStones136` | CC0 |
| `gravel_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Gravel022` | CC0 |
| `gravel_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Gravel022` | CC0 |
| `bark_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Bark012` | CC0 |
| `bark_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Bark012` | CC0 |
| `rock_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Rock057` | CC0 |
| `rock_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Rock057` | CC0 |
| `planks_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `Planks012` | CC0 |
| `planks_normal.jpg` | 512x512 | NormalGL을 512로 줄임 | ambientCG `Planks012` | CC0 |
| `rust_metal_albedo.jpg` | 512x512 | 채도·대비 조정, 밝기 맞춤 | ambientCG `PaintedMetal013` | CC0 |
| `leaves_albedo.png` | 512x512 | 잎 9장을 감싸기(wrap) 방식으로 흩뿌려 만든 이어지는 잎 면, 알파 = Opacity, 투명 부분에 색 번짐 | ambientCG `LeafSet024` | CC0 |
| `needles_albedo.png` | 512x512 | 가지 3개를 아래로 늘어지게 흩뿌려 만든 이어지는 침엽 면, 알파 = Opacity, 색 번짐 | ambientCG `LeafSet019` | CC0 |
| `chain_link_albedo.png` | 512x512 | Opacity를 알파로(철사 굵게), 철사 색을 투명 부분에 번짐 | ambientCG `Fence003` | CC0 |

## 받은 원본 (쓴 것)

모두 2026-11-30에 받았다. ambientCG 파일은 `ambientcg/<AssetId>_1K-JPG/` 폴더 안에 zip과 푼 그림이 같이 있다(`Ground054`, `Leaking003`은 캐릭터 작업 때 받은 것을 다시 썼고 zip이 `ambientcg/` 바로 아래에 있다). Poly Haven은 zip이 아니라 1K JPG 두 장(색, OpenGL 노멀)을 `polyhaven/<이름>/`에 받았다.

| 받은 파일 | 출처 주소 | 라이선스 | 받은 날 | 확인한 곳 | 크기(바이트) | sha256 |
| --- | --- | --- | --- | --- | --- | --- |
| `ambientcg/Asphalt027C_1K-JPG/Asphalt027C_1K-JPG.zip` | https://ambientcg.com/get?file=Asphalt027C_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Asphalt027C (API `full_json?id=`로 존재 확인) | 9203228 | `a172934828a013f3c1d481bed11c068871484a15621e9878d1ca4bfd657b56ce` |
| `ambientcg/Bark012_1K-JPG/Bark012_1K-JPG.zip` | https://ambientcg.com/get?file=Bark012_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Bark012 (API `full_json?id=`로 존재 확인) | 10336310 | `6e26e4c24fe53cf564909b371afbfc84041d9077f39bf8eb4ae16951df1c4763` |
| `ambientcg/Bricks097_1K-JPG/Bricks097_1K-JPG.zip` | https://ambientcg.com/get?file=Bricks097_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Bricks097 (API `full_json?id=`로 존재 확인) | 5172084 | `97b5df360161e48bcfed609aef361e8115b680ddc0aea4ad9321d4b00e222ad0` |
| `ambientcg/Concrete040_1K-JPG/Concrete040_1K-JPG.zip` | https://ambientcg.com/get?file=Concrete040_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/Concrete040 (API `full_json?id=`로 존재 확인) | 9104196 | `24af2b6826d114cc6c55106d9a49bf71b6bf32f710111708dadce0152e28677f` |
| `ambientcg/CorrugatedSteel003_1K-JPG/CorrugatedSteel003_1K-JPG.zip` | https://ambientcg.com/get?file=CorrugatedSteel003_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ ("licensed under the Creative Commons CC0 1.0"), 에셋 페이지 https://ambientcg.com/a/CorrugatedSteel003 (API `full_json?id=`로 존재 확인) | 7467813 | `0bad36b34cf9d0e445c06b125fcbb7ea78074505d85051087fabb37acfa18ca1` |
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
| `polyhaven/bitumen/bitumen_nor_gl_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/bitumen/bitumen_nor_gl_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/bitumen (API `files/bitumen`의 md5와 일치) | 691370 | `a584bd64cac6ce37153b48a481612bc20be5d5f1d36cac572119560f67c1c756` |
| `polyhaven/grey_roof_tiles_02/grey_roof_tiles_02_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/grey_roof_tiles_02/grey_roof_tiles_02_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/grey_roof_tiles_02 (API `files/grey_roof_tiles_02`의 md5와 일치) | 402212 | `3f001b2f07b5b1f4f8475187ed8fde2699319b15dfcf72ea4741570679560fe7` |
| `polyhaven/grey_roof_tiles_02/grey_roof_tiles_02_nor_gl_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/grey_roof_tiles_02/grey_roof_tiles_02_nor_gl_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/grey_roof_tiles_02 (API `files/grey_roof_tiles_02`의 md5와 일치) | 570336 | `94a3f9eebe085b0df60efb34dff132caf85bc77b66c8d50c44404cdcbc5c67e7` |
| `polyhaven/painted_plaster_wall/painted_plaster_wall_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/painted_plaster_wall/painted_plaster_wall_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/painted_plaster_wall (API `files/painted_plaster_wall`의 md5와 일치) | 686726 | `440310f05af089f2c93353167573403cbc3f805948203237b5d26431eeb9e19c` |
| `polyhaven/painted_plaster_wall/painted_plaster_wall_nor_gl_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/painted_plaster_wall/painted_plaster_wall_nor_gl_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/painted_plaster_wall (API `files/painted_plaster_wall`의 md5와 일치) | 900461 | `8eb01647d126eb5341e2c325821ad48c8ca11349dbef53447c95422c5d91cc9d` |
| `polyhaven/worn_corrugated_iron/worn_corrugated_iron_diff_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/worn_corrugated_iron/worn_corrugated_iron_diff_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/worn_corrugated_iron (API `files/worn_corrugated_iron`의 md5와 일치) | 868207 | `8980bec97815510c828cb6b3d840c05345eb44212e34c212c39ec54c0abecaa3` |
| `polyhaven/worn_corrugated_iron/worn_corrugated_iron_nor_gl_1k.jpg` | https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/worn_corrugated_iron/worn_corrugated_iron_nor_gl_1k.jpg | CC0 | 2026-11-30 | https://polyhaven.com/license ("Our assets are all licensed as CC0"), 에셋 페이지 https://polyhaven.com/a/worn_corrugated_iron (API `files/worn_corrugated_iron`의 md5와 일치) | 1032507 | `e3972aa29ba1443f44f51a0fd5e5ca178cdbaf0b24b1af93d9e71c7b81c34d95` |

## 쓰지 않은 것

- 후보로 받아서 눈으로 비교한 뒤 쓰지 않은 것(모두 CC0, 같은 날 같은 방법으로 받았고 내려받기 폴더에만 남아 있다):
  - ambientCG: `Asphalt019`, `Asphalt026C`, `Bark006`, `Bricks085`, `Bricks090`, `Concrete032`, `Concrete036`, `CorrugatedSteel005`, `CorrugatedSteel007A`, `CorrugatedSteel009`, `Fence001`, `Fence006`, `Grass001`, `Grass007`, `Gravel040`, `Ground038`, `Ground070`, `LeafSet010`, `LeafSet016`, `LeafSet022`, `PaintedMetal006`, `PaintedMetal012`, `PaintedPlaster006`, `PaintedWood005`, `PavingStones142`, `PavingStones144`, `PineNeedles001`, `Planks020`, `Planks038`, `Plaster007`, `Rock059`, `RoofingTiles001`, `RoofingTiles005`, `RoofingTiles015C`, `Tiles133D`, `Tiles142`, `Wood035`, `WoodFloor065B`, `WoodSiding005`
  - Poly Haven: `clay_roof_tiles_02`, `dirty_concrete`, `forest_leaves_02`, `grey_plaster_02`, `plastered_wall_02`, `roof_slates_02`, `rusty_corrugated_iron`, `rusty_painted_metal`, `tarred_gravel`, `weathered_plank_siding`, `white_planks_clean`, `wood_peeling_paint_weathered`, `worn_plaster_wall`
- 원본의 Roughness·AmbientOcclusion·Displacement·Metalness 맵, NormalDX: 쓰지 않았다(`CorrugatedSteel003`의 Displacement만 골 음영을 굽는 데 썼다).
- `glass`, `plastic` 재질: 텍스처 없음(게임 쪽에서 단색으로 처리).
- 로그인이 필요한 곳(Sketchfab, Fab/Quixel 등), CC-BY·비상업 라이선스 소재, AI 생성 서비스, 유료 에셋: 받지 않았다.
- 다른 사이트: 쓰지 않았다. 요청한 곳은 `ambientcg.com`(API와 `get?file=`, 이 주소는 ambientCG 자체 내려받기 서버 `acg-download.struffelproductions.com`으로 넘겨 준다), `docs.ambientcg.com`, `api.polyhaven.com`, `dl.polyhaven.org`, `polyhaven.com/license`뿐이다. ambientCG 미리보기 그림은 받지 않았다.

## 확인하지 못한 것

- 라이선스는 사이트 전체 안내(ambientCG 라이선스 문서, Poly Haven 라이선스 페이지)로 확인했다. 두 사이트의 API 응답에는 에셋별 라이선스 항목이 따로 없어서 에셋마다 문구를 대조하지는 못했다.
- 텍스처는 Blender로 만든 2×2 이어 붙이기 견본과 이음매 수치로만 확인했다. Godot 안에서, 게임 카메라 거리와 조명으로는 아직 보지 않았다.
