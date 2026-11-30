# 2단계 시험판 캐릭터 — 출처와 라이선스

2026-11-30 · 브랜치 `art-real-pilot` · 비교용 시험판(메인에 넣지 않음)

이 폴더의 파일은 `tools/blender/realpilot_characters.py`가 아래 소재로 만든 결과물이다. 원본 소재는 저장소에 넣지 않았고 `C:/Users/박서준/Desktop/클로드/Project-ZSS-downloads/`에만 있다. 저장소에 들어온 것은 가공한 결과물(GLB 2개, Godot이 GLB에서 꺼낸 PNG 4개)뿐이며, 모두 CC0 소재만으로 만들었다.

## 이 폴더의 파일

| 파일 | 만든 방법 | 들어간 소재 | 라이선스 |
| --- | --- | --- | --- |
| `person.glb` | MPFB 2.0.18로 만든 몸 + MakeHuman 시스템 에셋 | 몸(MPFB 기본 메시·타깃), `young_asian_male` 피부, `male_casualsuit05`, `shoes03`, `short04`, `eyebrow001`, `eyelashes01`, `low-poly` 눈(`brown`), ambientCG `Fabric061` | CC0 |
| `zombie.glb` | 같은 방법, 마른 몸 | 몸, `young_asian_male` 피부(색 보정), `male_casualsuit04`, `shoes02`, `short02`, `eyebrow006`, `eyelashes01`, `low-poly` 눈, ambientCG `Leaking003`·`Ground054`·`Fabric061` | CC0 |
| `person_rp_person_skin.png`, `person_rp_person_outfit.png` | Godot이 `person.glb`에서 꺼낸 1024×1024 텍스처 | 위와 같음 | CC0 |
| `zombie_rp_zombie_skin.png`, `zombie_rp_zombie_outfit.png` | Godot이 `zombie.glb`에서 꺼낸 1024×1024 텍스처 | 위와 같음 | CC0 |

## 받은 원본

| 받은 파일 | 출처 주소 | 라이선스 | 받은 날 | 확인한 곳 |
| --- | --- | --- | --- | --- |
| `mpfb/add-on-mpfb-v2.0.18.zip` (45,956,992바이트, sha256 `c075b3e9…28a2dad`) | https://extensions.blender.org/add-ons/mpfb/ (확장 목록 API의 `archive_url`) | 도구 코드 GPL-3.0-or-later. 도구는 저장소에 넣지 않았다. 만든 결과물에는 GPL이 붙지 않는다(확장 페이지: "The addon is GPL and the asset packs are CC0 or CC-BY, so what you make is yours, commercial work included"). 번들 기본 메시·타깃은 CC0(https://static.makehumancommunity.org/about/license.html: "All core assets are shared under Creative Commons, CC0") | 2026-11-30 | 확장 페이지, MakeHuman 라이선스 페이지 |
| `makehuman_system_assets/makehuman_system_assets_cc0.zip` (280,737,770바이트, sha256 `b542127a…28a0107`) | https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip (안내 페이지 https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) | CC0 | 2026-11-30 | 안내 페이지의 에셋별 표(모두 CC0), 압축 안 `.mhclo`·`.mhmat`·`.proxy` 147개 머리말 전부 "explicitly released as CC0" |
| `ambientcg/Leaking003_1K-JPG.zip` (sha256 `d3c3d45b…dec9fa`) | https://ambientcg.com/get?file=Leaking003_1K-JPG.zip | CC0 1.0 | 2026-11-30 | https://docs.ambientcg.com/license/ |
| `ambientcg/Ground054_1K-JPG.zip` (sha256 `b325ec2f…0c563e`) | https://ambientcg.com/get?file=Ground054_1K-JPG.zip | CC0 1.0 | 2026-11-30 | 같은 곳 |
| `ambientcg/Fabric061_1K-JPG.zip` (sha256 `537a84d3…508eb2`) | https://ambientcg.com/get?file=Fabric061_1K-JPG.zip | CC0 1.0 | 2026-11-30 | 같은 곳 |

## 쓰지 않은 것

- CC-BY나 그 밖의 라이선스 에셋: 받지 않았다. 시스템 에셋 묶음 147개가 모두 CC0라서 건너뛴 파일이 없다. MakeHuman 커뮤니티의 다른 묶음(일부 CC-BY)은 받지 않았다.
- Mixamo(Adobe 로그인 필요), Poly Haven, AI 생성 서비스, 유료 에셋: 쓰지 않았다.
- 시스템 에셋 가운데 쓰지 않은 것: 이빨(`teeth_base`, 7,120삼각형이라 예산 때문에 뺌), 혀, 옷의 노멀·AO 텍스처.
