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
| `people/person_modular.glb`, `people/person_modular_cover.json` | `tools/blender/realpilot_people.py` (MPFB 2.0.18 남·여 몸 덮임 영역 분할 + MakeHuman CC0 시스템 에셋 + 절차적 수염·후드·장신구 + Mixamo 동작 굽기) | 몸(MPFB 기본 메시·얼굴/나이 타깃), 피부 `young_asian_male`·`young_asian_female`, 눈 `low-poly`(`brown`), 눈썹 `eyebrow001`·`eyebrow010`, 머리 `short04`·`bob02`·`short01`·`long01`, 옷 `male_casualsuit05`(재킷)·`male_casualsuit06`(티셔츠·남성 바지/반바지)·`male_casualsuit02`(후디 기반)·`female_casualsuit01`(여성 바지)·`female_casualsuit02`(여성 반바지), 신발 `shoes05`·`shoes03`, ambientCG `Fabric061`(1K-JPG Color/NormalGL/Roughness). 원본 소재는 `<downloads>`에만 보관 | 메시·텍스처·커버 표 CC0, 동작 클립은 아래 Mixamo 조건 |
| `people/person_modular_far.glb`, `people/person_modular_far_layers.png` | `tools/blender/build_far_people.py` | 위 `people/person_modular.glb`의 메시를 줄이고 그 텍스처와 좀비 텍스처를 한 장에 모았다. 동작 클립은 없다 | CC0 |

people의 10회차 좀비 텍스처는 스크립트로 만든 자체 제작이며, 흐린 눈은 위 CC0 눈 텍스처를 바탕으로 가공했다.

### 사람 체형 추출용 소재 (9a회차, 2026-12-14)

`--export-body-deltas`는 MPFB 번들 MakeHuman 매크로 타깃(`<mpfb-data>/targets/macrodetails/`의 `universal-*-*muscle-*weight.target.gz` 계열 포함, CC0)을 읽는다. 9b의 `--round-nine`은 이 변위를 몸과 부품에 보간하고 옷의 경계와 실루엣을 보정해 `body_thin`·`body_heavy`·`body_muscle`로 저장한다.

### 사람 부품 8회차 추가 소재 (2026-12-14)

`people/person_modular.glb`에 사용한 MakeHuman 시스템 에셋. 원본은 `<downloads>/makehuman_system_assets/extracted`에서 읽었다.

| 부품 | 원본 | 라이선스 |
|---|---|---|
| 머리 crop / parted / afro | `short02` / `short03` / `afro01` 메시와 diffuse | 각각 CC0 |
| 눈썹 arched / fine / thick / natural | `eyebrow002` / `eyebrow006` / `eyebrow009` / `eyebrow012` 메시와 텍스처 | 각각 CC0 |
| 수염 stubble / full / mustache / goatee | 직접 생성한 메시와 절차식 텍스처 | CC0 |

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

## Mixamo 동작 (2026-11-30 추가)

`person.glb`와 `zombie.glb`의 동작 클립은 Mixamo(Adobe) 동작을 시험판 뼈대에 옮겨 구운 것이다. 원본 FBX 17개는 사용자가 Adobe 계정으로 직접 받았고 `C:/Users/박서준/Desktop/클로드/Project-ZSS-downloads/mixamo/`에만 있다. 저장소에는 원본 FBX를 넣지 않았다.

| 항목 | 내용 |
| --- | --- |
| 출처 | https://www.mixamo.com (Adobe 계정 로그인 필요, 사용자가 받음) |
| 받은 설정 | FBX Binary, Without Skin, 30fps, keyframe reduction none |
| 라이선스 | CC0가 아니다. Adobe의 Mixamo 이용 조건을 따른다 |
| 확인한 문구 | https://helpx.adobe.com/creative-cloud/faq/mixamo-faq.html — "You can use both characters and animations royalty free for personal, commercial, and non-profit projects including: … Create video games." (2026-11-30 확인) |
| 확인하지 못한 것 | "동작 파일만 따로 재배포 금지" 조항은 위 FAQ 페이지에서 찾지 못했다. Adobe 일반 이용 약관까지는 읽지 않았다. 그래서 조심하는 쪽으로 원본 FBX는 저장소에 넣지 않았다 |
| 주의 | GLB 안에는 구운 동작 데이터가 들어 있다. 이 저장소를 공개 저장소로 올리거나 모델 파일만 따로 나눠 줄 계획이 생기면 그 전에 Adobe 약관을 다시 확인해야 한다 |

쓴 동작(파일 이름 → 게임 클립 이름)

- 사람: Breathing Idle → `idle`, Male Standard Walk → `walk`, Unarmed Run Forward → `run`, Axe Attack Right To Left → `swing`, Hit Reaction → `hit`, Dying Falling Backward → `die`·`lie`, Prone Forward → `prone`·`crawl`, Crouch Walk Forward → `crouch_walk`, Pick Up One Hand → `pickup`
- 좀비: Zombie Standing Idle → `idle`, Zombie Walk → `walk`, Zombie Running → `run`, Zombie Swipe Attack → `attack`, Zombie Reaction Hit Stumble Back → `hit`, Dying Falling Backward → `die`·`lie`, Zombie Biting Ground → `bite`
- 쓰지 않은 파일: `Zombie Dying Forward.fbx`, `Zombie Crawl.fbx` — 두 파일 모두 안에 든 동작이 `Zombie Reaction Hit Stumble Back.fbx`와 완전히 같다(아래 노트 참고).

2026-11-30 추가: 사용자가 `Zombie Dying Forward.fbx`(640,416바이트)와 `Zombie Crawl.fbx`(731,936바이트)를 다시 받았다. 이번 파일은 이름대로의 동작이어서 좀비 `die`·`lie`는 Zombie Dying Forward, 좀비 `crawl`은 Zombie Crawl로 구웠다. 조건과 출처는 위 표와 같다.

2026-12-21 추가: 사용자가 로그인한 Mixamo에서 `Zombie Stand Up.fbx`(615,472바이트, 설명 "Zombie Laying On Back To Standing Up", 받은 설정은 위 표와 같다)를 받아 `Zombie Stand Up From Back.fbx`로 이름을 바꿔 두었다. `tools/blender/add_zombie_rise.py`가 `zombie_rise`로 구워 `people/person_modular.glb`, `survivors/*.glb`, `survivor_parts/*.glb`에 더했다. 조건은 위 표와 같고 원본 FBX는 저장소에 없다.
