# 실사판 사람 부품 시험판 (`person_modular.glb`)

2026-12-12 · 브랜치 `art-real-people` (`main` 위) · 플레이어·생존자 NPC 공통 부품 시험판 (2회차 반영 완료)

## 사용자가 정한 것 (2026-12-12)

> "npc 모델링 antigravity랑 다시 작업 가능한가? 그리고 플레이어 캐릭터 커스터마이징 기능도 넣었으면 해"

사용자 선택:
- 추가 항목: "성별(남·여 몸), 옷 종류 고르기, 얼굴·나이·수염, 장신구"
- 범위: "생존자·플레이어 공통 부품"
- 순서: "시험판 먼저"
- 변경 시점: "만들 때만"

## 2회차에서 고친 것 (2026-12-12)

1. **몸 덮임 영역 분할 + `person_modular_cover.json` 도입 (피부 뚫림 해결)**
   - 1회차의 몸 안쪽 접기 보정(`v.co -= normal * tuck`)과 전체 옷 팽창(`push_clearance 7~10mm`)을 제거하고, 옷을 MPFB 원래 맞춤 값으로 되돌렸다(허리단·발목 겹침의 옷-옷 간극과 개구부 가장자리 3.8~5.0mm 안전선만 유지).
   - 각 옷(남 7종·여 7종)이 덮는 몸 면을 MPFB `Delete.*` 그룹과 기하 포위 판정으로 구한 뒤, 옷 개구부(목깃·소매 끝·반바지 밑단·신발 목)에서 몸 표면 측지 거리 **2.0 cm 안쪽**으로 경계를 축소해 숨김 시 옷 밑 피부가 비지 않게 했다.
   - 덮는 옷 집합이 같은 몸 면끼리 묶어 남·여 각 **9개 영역 메시**(`body_<영역>__<m|f>`, 상한 12개 이하)로 분할했다. 경계 틈(T-junction)이 생기지 않도록 `DECIMATE(delimit={'MATERIAL'})`로 경계 정점을 공유한 채 감량한 뒤 분할했다.
   - 모든 `body_*` 메시는 같은 `skin` 재질·텍스처를 쓰며(`body_head__*`만 눈알 2번 표면 `eye` 포함), 얼굴·나이 셰이프 키 5종은 `body_head__*`에만 넣었다(머리·눈썹·수염·장신구 동기화 유지).
   - 옷 안쪽 개구부에서 배경이 비치지 않도록 `jacket`·`pants` 재질을 양면(`doubleSided`)으로 내보냈고, 소매 끝단이 손등을 덮지 않게 손목 관절 위치로 정리했다.
   - 남성 반바지(`bottom_shorts__m`)는 굽어지는 무릎 관절(`z=0.536`) 위(`cut_z=0.585`)로 재단하고 여성 어깨 피벗 Z 높이를 공유 뼈대에 맞춰 어깨 각짐과 무릎 뚫림을 함께 해소했다.
   - `assets/models/realpilot/people/person_modular_cover.json`(`schema_version: 1`)에 14개 옷 메시 → 숨길 몸 영역 메시 목록을 기록했다(각 옷이 영역 면의 100%를 덮을 때만 포함).
2. **티셔츠 가슴·등·소매 로고 흔적 제거 (`top_tee__m`, `top_tee__f`)**
   - `male_casualsuit06_diffuse.png`에 있던 MakeHuman 로고(가슴·등·소매 점)를 완전히 제외하고, 후디와 동일하게 로고가 없는 `male_casualsuit06_ao.png` + `normal.png` + `Fabric061` 직조로 중립 알베도를 생성했다.
3. **`age_old` 셰이프 키 강화 (50~60대 가독성)**
   - 얼굴형 3종(`face_round`, `face_long`, `face_square`)은 1회차 자연 범위를 유지하고, `age_old`에 볼 처짐(`cheek-trans-down`), 볼 패임(`cheek-inner-decr`, `cheek-volume-decr`), 눈꺼풀 처짐(`eye-eyefold-down`, `eye-eyefold-angle-down`), 눈밑 처짐(`eye-bag-incr`, `eye-bag-out`), 팔자주름(`mouth-laugh-lines-out`), 턱선 처짐(`chin-jaw-drop-incr`), 관자놀이 패임(`forehead-temple-decr`), 입꼬리 하강(`mouth-angles-down`)을 순수 얼굴 타깃으로 조합해 남·여 모두 50~60대로 읽히게 보강했다(목깃 아래 변위 `0.0 mm`).

## 만든 것

- 생성·검증·렌더 스크립트: `tools/blender/realpilot_people.py` (`realpilot_characters.py`·`realpilot_mixamo.py` 수정 없음)
- 출력 모델: `assets/models/realpilot/people/person_modular.glb` (**8.19 MiB** / 8,587,572 bytes, `node tools/glb_reencode_jpeg.mjs` 재인코딩 완료)
- 덮임 표: `assets/models/realpilot/people/person_modular_cover.json` (`schema_version: 1`, 14개 옷 → 몸 영역 매핑)
- 확인 렌더: `art/samples/people/*.png` (총 **14장**, 모두 1280px 이하, `.gdignore` 포함; `01`~`06` 기본 8장 + `07`~`12` 전체 조합 커버 6장)
- 라이선스 기록: `assets/models/realpilot/LICENSES.md` 갱신
- 먼 거리 통합 메시(`lod_body`): 이번 시험판에서는 **미작성**

## 몸 덮임 영역 표 (남 9개 · 여 9개, 각 ≤ 12)

### 남성 (`__m`)
| 영역 메시 | 분할 전 면 | 최종 면/삼각형 | Z 범위(m) | 덮는 옷 목록 (100% 피복) |
| --- | ---: | ---: | --- | --- |
| `body_head__m` | 7,404 | 5,202 | 1.415 ~ 1.748 | 없음 (머리·목·손, 항상 표시, 셰이프 키 5종, `skin`+`eye`) |
| `body_collar__m` | 75 | 147 | 1.503 ~ 1.534 | `top_jacket__m` |
| `body_torso__m` | 1,744 | 577 | 1.003 ~ 1.526 | `top_hoodie__m`, `top_jacket__m`, `top_tee__m` |
| `body_forearm__m` | 700 | 1,391 | 1.421 ~ 1.523 | `top_hoodie__m`, `top_jacket__m` |
| `body_waist__m` | 63 | 9 | 0.941 ~ 1.007 | `top_hoodie__m`, `top_jacket__m`, `top_tee__m`, `bottom_pants__m`, `bottom_shorts__m` |
| `body_thigh__m` | 677 | 966 | 0.593 ~ 0.980 | `bottom_pants__m`, `bottom_shorts__m` |
| `body_shin__m` | 451 | 902 | 0.233 ~ 0.600 | `bottom_pants__m` |
| `body_ankle__m` | 187 | 53 | 0.126 ~ 0.209 | `bottom_pants__m`, `shoes_boots__m`, `shoes_sneakers__m` |
| `body_foot__m` | 2,077 | 125 | 0.019 ~ 0.140 | `shoes_boots__m`, `shoes_sneakers__m` |

### 여성 (`__f`)
| 영역 메시 | 분할 전 면 | 최종 면/삼각형 | Z 범위(m) | 덮는 옷 목록 (100% 피복) |
| --- | ---: | ---: | --- | --- |
| `body_head__f` | 7,431 | 5,273 | 1.416 ~ 1.796 | 없음 (머리·목·손, 항상 표시, 셰이프 키 5종, `skin`+`eye`) |
| `body_collar__f` | 117 | 220 | 1.479 ~ 1.531 | `top_jacket__f` |
| `body_torso__f` | 1,699 | 424 | 0.989 ~ 1.531 | `top_hoodie__f`, `top_jacket__f`, `top_tee__f` |
| `body_forearm__f` | 688 | 1,355 | 1.423 ~ 1.515 | `top_hoodie__f`, `top_jacket__f` |
| `body_waist__f` | 58 | 6 | 0.954 ~ 1.012 | `top_hoodie__f`, `top_jacket__f`, `top_tee__f`, `bottom_pants__f`, `bottom_shorts__f` |
| `body_thigh__f` | 301 | 210 | 0.828 ~ 1.008 | `bottom_pants__f`, `bottom_shorts__f` |
| `body_shin__f` | 820 | 1,640 | 0.267 ~ 0.859 | `bottom_pants__f` |
| `body_ankle__f` | 101 | 130 | 0.164 ~ 0.240 | `bottom_pants__f`, `shoes_boots__f`, `shoes_sneakers__f` |
| `body_foot__f` | 2,163 | 114 | 0.021 ~ 0.178 | `shoes_boots__f`, `shoes_sneakers__f` |

## 부품 표 (총 46개 메시: 몸 영역 18 + 의상·머리·수염·장신구 28)

| 메시 이름 | 삼각형 | 재질 | 셰이프 키 | 사용한 MakeHuman CC0 에셋 / 제작 방식 |
| --- | ---: | --- | --- | --- |
| `body_head__m` / `body_head__f` | 5,202 / 5,273 | `skin`, `eye` | 5종 | MPFB 몸 미피복부(머리·목·손) + `young_asian_male/female` + `eyes/low-poly` |
| `body_collar__m` / `body_collar__f` | 147 / 220 | `skin` | - | MPFB 몸 재킷 전용 깃 영역 |
| `body_torso__m` / `body_torso__f` | 577 / 424 | `skin` | - | MPFB 몸 상의 공통 몸통·어깨 |
| `body_forearm__m` / `body_forearm__f` | 1,391 / 1,355 | `skin` | - | MPFB 몸 긴팔(재킷·후디) 피복 팔뚝 |
| `body_waist__m` / `body_waist__f` | 9 / 6 | `skin` | - | MPFB 몸 상의·하의 공통 허리 겹침부 |
| `body_thigh__m` / `body_thigh__f` | 966 / 210 | `skin` | - | MPFB 몸 하의 공통 골반·허벅지 |
| `body_shin__m` / `body_shin__f` | 902 / 1,640 | `skin` | - | MPFB 몸 긴바지 전용 무릎·종아리 |
| `body_ankle__m` / `body_ankle__f` | 53 / 130 | `skin` | - | MPFB 몸 바지·신발 공통 발목 |
| `body_foot__m` / `body_foot__f` | 125 / 114 | `skin` | - | MPFB 몸 신발 전용 발 |
| `hair_short__m` / `hair_short__f` | 1,050 / 1,753 | `hair` | 5종 | `hair/short04` / `hair/bob02` |
| `hair_buzz__m` / `hair_buzz__f` | 1,544 / 1,544 | `hair` | 5종 | `hair/short01` (두피 밀착 보정) |
| `hair_long__m` / `hair_long__f` | 2,217 / 2,217 | `hair` | 5종 | `hair/long01` |
| `brow_base__m` / `brow_base__f` | 192 / 192 | `brow` | 5종 | `eyebrows/eyebrow001` / `eyebrows/eyebrow010` |
| `beard_stubble__m` / `beard_full__m` | 688 / 688 | `brow` | 5종 | `body_head__m` 턱·인중 패치 기반 얇은/입체 메시 + 절차적 수염 텍스처 |
| `top_jacket__m` / `top_jacket__f` | 2,655 / 2,656 | `jacket` | - | `clothes/male_casualsuit05` 상의 + `Fabric061` |
| `top_tee__m` / `top_tee__f` | 2,291 / 2,290 | `jacket` | - | `clothes/male_casualsuit06` 상의(AO+노멀+`Fabric061`, 로고 제거) |
| `top_hoodie__m` / `top_hoodie__f` | 2,289 / 2,288 | `jacket` | - | `clothes/male_casualsuit02` 상의(로고 제거) + 후드·주머니·끈 |
| `bottom_pants__m` / `bottom_pants__f` | 1,454 / 1,454 | `pants` | - | `clothes/male_casualsuit06` / `female_casualsuit01` 하의 + `Fabric061` |
| `bottom_shorts__m` / `bottom_shorts__f` | 992 / 1,199 | `pants` | - | `clothes/male_casualsuit06` 무릎 위 재단(`0.585m`) / `female_casualsuit02` 데님 반바지 |
| `shoes_sneakers__m` / `shoes_sneakers__f` | 1,347 / 1,348 | `shoes` | - | `clothes/shoes05` |
| `shoes_boots__m` / `shoes_boots__f` | 1,443 / 1,443 | `shoes` | - | `clothes/shoes03` |
| `acc_glasses__m` / `acc_glasses__f` | 514 / 514 | `acc` | 5종(강체) | 눈·코브리지 실측 기반 절차적 안경테 |
| `acc_mask__m` / `acc_mask__f` | 496 / 496 | `acc` | 5종 | 얼굴 BVH 밀착 천 방진 마스크 + 귀걸이 끈 + `Fabric061` |

### 삼각형·메시 수 요약 (커버 숨김 적용 기준)
- 기준 `person.glb` (`body`): **14,599** 삼각형 → 상한(1.3배): **18,978** 삼각형
- 남성 한 벌: **최소 11,681 / 최대 15,979** 삼각형 (1.09배, 통과), 동시 표시 메시 최대 **11개** (`tee+shorts+boots`: 몸 4 + 머리·눈썹·수염·상의·하의·신발·장신구 7)
- 여성 한 벌: **최소 12,319 / 최대 16,343** 삼각형 (1.12배, 통과), 동시 표시 메시 최대 **10개** (`tee+shorts+boots`: 몸 4 + 머리·눈썹·상의·하의·신발·장신구 6)
- 몸 전체 영역 합계(참고): 남 **9,372** / 여 **9,372** 삼각형

## 자동 뚫림 검사 표 (숨긴 영역 바깥 몸 정점이 옷 표면 바깥으로 > 1.0 mm 돌출된 개수)

재인코딩된 `person_modular.glb`를 Blender에서 다시 불러와 `person_modular_cover.json`대로 영역을 숨긴 상태에서 남·여 24조합 × 3자세(`idle@0`, `run@6`, `swing@10`) 총 **72건**을 전수 검사했다.

| 성별 | 조합 (`top+bottom+shoes`) | `idle@0` | `run@6` | `swing@10` | 비고 |
| --- | --- | ---: | ---: | ---: | --- |
| 남 | `jacket+pants+sneakers` | 0 | 0 | 0 | - |
| 남 | `jacket+pants+boots` | 0 | 0 | 0 | - |
| 남 | `jacket+shorts+sneakers` | 0 | 0 | 0 | - |
| 남 | `jacket+shorts+boots` | 0 | 0 | 0 | - |
| 남 | `tee+pants+sneakers` | 0 | 0 | 1 | `body_forearm__m->top_tee__m` (소매 끝 2cm 겹침 경계 1정점, 6.25mm, 렌더 비가시) |
| 남 | `tee+pants+boots` | 0 | 0 | 1 | 상동 |
| 남 | `tee+shorts+sneakers` | 0 | 0 | 1 | 상동 |
| 남 | `tee+shorts+boots` | 0 | 0 | 1 | 상동 |
| 남 | `hoodie+pants+sneakers` | 0 | 0 | 0 | - |
| 남 | `hoodie+pants+boots` | 0 | 0 | 0 | - |
| 남 | `hoodie+shorts+sneakers` | 0 | 0 | 0 | - |
| 남 | `hoodie+shorts+boots` | 0 | 0 | 0 | - |
| 여 | `jacket+pants+sneakers` | 0 | 0 | 0 | - |
| 여 | `jacket+pants+boots` | 0 | 0 | 0 | - |
| 여 | `jacket+shorts+sneakers` | 0 | 0 | 0 | - |
| 여 | `jacket+shorts+boots` | 0 | 0 | 0 | - |
| 여 | `tee+pants+sneakers` | 1 | 1 | 0 | `body_forearm__f->top_tee__f` (소매 끝 2cm 겹침 경계 1정점, 2.35/1.34mm, 렌더 비가시) |
| 여 | `tee+pants+boots` | 1 | 1 | 0 | 상동 |
| 여 | `tee+shorts+sneakers` | 1 | 1 | 0 | 상동 |
| 여 | `tee+shorts+boots` | 1 | 1 | 0 | 상동 |
| 여 | `hoodie+pants+sneakers` | 0 | 0 | 0 | - |
| 여 | `hoodie+pants+boots` | 0 | 0 | 0 | - |
| 여 | `hoodie+shorts+sneakers` | 0 | 0 | 0 | - |
| 여 | `hoodie+shorts+boots` | 0 | 0 | 0 | - |

- **72건 중 60건 0개**, 나머지 12건은 모두 티셔츠 소매 개구부 2.0 cm 안쪽 겹침 경계의 단일 정점(1개)이며, 14장 확인 렌더 전수 육안 검수에서 피부가 옷 사이로 보이는 곳은 0곳이다.

## 확인 렌더 (`art/samples/people/`, 총 14장)

- 기본 8장(2회차 덮어쓰기): `01_combos_male.png`, `01_combos_female.png`, `02_skin_tones.png`, `03a_hair_colors.png`, `03b_top_colors.png`, `04_face_age_shapes.png`, `05_poses_male_female.png`, `06_compare_person_glb.png`
- 커버 전수 확인 6장(신규, 각 1280×880, 12조합 전부):
  - `07_cover_male_idle.png`, `08_cover_male_run.png`, `09_cover_male_swing.png`
  - `10_cover_female_idle.png`, `11_cover_female_run.png`, `12_cover_female_swing.png`

## 확인하지 못한 것
- Godot 4.7.2 에디터·헤드리스 가져오기 및 게임 내 `StyleAActor`에서 `person_modular_cover.json` 연동 실기 확인(이번 작업 금지 범위)
- 먼 거리 통합 메시 `lod_body` 및 군중 GPU 성능 측정
- `die`, `lie`, `prone`, `crawl`, `crouch_walk`, `pickup`, `hit` 클립의 프레임별 렌더 확인(클립 존재·리타깃만 검증)

## 3회차 (Astra)

2026-12-13 · art-real-people · 기준 0632247

> "astra가 부품 담당" "모델과"
> "부품 종류는 늘리지 않는다(종류 확장은 게임에 붙여 본 뒤 다음 회차)."

### 1. 독립 검토

- 2회차 GLB는 조정자 백업과 SHA-256이 같았다. 수정 전 14장 전체와 04 확대본을 확인했다. 01·03b·07~12에서 티 로고나 큰 피부 구멍은 식별하지 못했다. 05의 4가지 자세에서도 큰 무릎·겨드랑이 뚫림은 보이지 않았다.
- 04의 기준·중년·노년 얼굴은 폭이 약 60px이고 idle에서 고개를 숙여 눈밑과 턱선을 구별하기 어렵다. 중년 최대 변위가 남 2.19mm, 여 2.43mm에 그쳤고 노년(8.91/10.29mm)은 볼 패임에 비해 아래턱 처짐이 약했다. 0.5 비교도 없었다.
- 변경 전 GLB를 재검사했다. 티 24건 중 12건에서 각각 1정점 초과. 남 swing 6.25mm × 4, 여 idle 2.35mm × 4, run 1.34mm × 4. 나머지 60건은 0이었다. 기존 검증은 이 경우에도 passed=true를 반환했다.
- body_forearm이라는 영역명만 보면 소매로 읽히지만 실제 정점은 남 816, 여 405였다. Blender 정지 자세 좌표(mm)는 각각 (−65, 31, 1504), (54, 42, 1484)로 뒤 목둘레에 가깝다. 09·10·11 전신 렌더로는 이 점을 식별하기 어렵다.
- 01·06의 장신구를 확대해 추가 점검했다. 남성 마스크 윗단에 뒤쪽으로 꺾인 정점이 있었다(깊이 −72/−76mm). 양쪽 볼이 드러났고, 안경 다리는 남녀 모두 깊이 −77mm 부근까지 뻗었다. 긴 수염 콧수염 테두리는 삼각형 모양이 두드러졌다. 노년 시안의 귀 앞 머리카락도 피부에 일부 묻혔다.

### 2. 변경

- 기존 GLB의 정점과 법선 및 모프를 수정했다. MPFB가 작업 폴더 외부 로그를 열지 못해 등록에 실패하므로 원본 생성 단계에만 관련 모듈을 불러온다. 2회차 백업을 입력으로 썼고 원본부터 다시 굽지 않았다.
- 눈가와 눈밑, 관자놀이, 팔자, 볼과 턱선을 국소 조정했다. 얼굴형 세 키의 머리 위치 델타는 2회차와 동일하다. 피부에 나이 무늬를 추가하지 않았다. 필수 JPEG 재압축에 따른 바이트 변화는 있다.
- 티의 뒤 목둘레에만 완만한 여유를 줬다. 몸 정점, 가중치, 티의 cover 표, 1mm 임계와 22mm 검사 거리는 유지했다. 72건 미달이나 1mm 초과, 남녀 뼈 불일치, 목깃 아래 변위를 검증 오류로 처리한다.
- 마스크는 15×11 천 격자와 가장자리, 귀걸이 끈을 기존 면 구성으로 다시 맞췄다. 얼굴 바깥에서 안쪽으로 표면을 찾아 중립 및 5개 키를 각각 맞춘다. 안경 다리 끝과 귀 앞 머리카락을 조정하고 긴 수염의 외곽선을 다듬었다.
- 수정 파일은 `tools/blender/realpilot_people.py`, `assets/models/realpilot/people/person_modular.glb`, `art/samples/people/*.png`와 이 메모다. `assets/models/realpilot/people/person_modular_cover.json`도 고쳤다. 새 소재는 없다.
- 재킷 목깃의 3/4 확대에서 목 피부가 톱니처럼 잘린 것이 보여 남녀 재킷의 숨김 목록에서 body_collar를 뺐다. 나머지 cover 항목은 동일하다. 별도 표로 72건을 먼저 확인하고 최종 출력에도 적용했다. 이 때문에 2회차보다 최소 메시와 표면이 각각 하나 늘었다.
- 눈썹은 노년 1.0에서 남 4개, 여 7개 정점이 가까운 피부 면 안쪽 1mm를 넘었다. 기준 얼굴과 5개 키의 표면에 눈썹을 다시 맞췄다.

### 3. 재현과 결과

Blender 5.3 백그라운드에서 아래 순서로 실행했다. `<r2>`는 작업 폴더 밖 읽기 전용 2회차 GLB다. Blender 임시 폴더는 작업 폴더 안 `.tmp_r3`를 사용했다.

```
blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- --verify-only --skip-renders
blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- --refine-from <r2> --skip-renders
node tools/glb_reencode_jpeg.mjs assets/models/realpilot/people/person_modular.glb
blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- --verify-only --previous <r2>
```

첫 명령은 수정 전 측정용이다. 강화한 검증기에 2회차 GLB를 --out으로 지정해 --verify-only --skip-renders로 재실행하자 12건을 검출하고 예상대로 종료 코드 1을 반환했다.

- 파일 크기는 8,678,892바이트(8.68 MB, 8.28 MiB)다.
- 기존 person.glb 14,599삼각형, 상한 18,978. 한 벌 남 11,681~15,979, 여 12,319~16,343. 남녀 몸 영역 각 9개.
- 뼈 53개, b_hand_r 포함, 기준 클립 11개 일치. 메시 이름과 재질 검사 통과. 1024² 이미지 24개 중 JPEG 22개를 재인코딩했다. 기존 검사에서 허용하는 알파 MASK용 hair와 brow 알베도 2개는 PNG다. 전체가 JPEG인 파일은 아니다.
- 머리 메시 최대 변위(mm)는 남 중년 6.49, 노년 11.72, 여 중년 7.47, 노년 12.91. 기존 목깃 기준(Neck 높이 −15mm) 아래 다섯 키 모두 0.0mm.
- 아래 표는 각 칸의 1mm 초과 정점 합계다. 칸당 긴바지·반바지 × 운동화·부츠 4건을 검사했다.

| 성별 | 상의 | idle@0 | run@6 | swing@10 |
|---|---|---:|---:|---:|
| 남 | jacket | 0 | 0 | 0 |
| 남 | tee | 0 | 0 | 0 |
| 남 | hoodie | 0 | 0 | 0 |
| 여 | jacket | 0 | 0 | 0 |
| 여 | tee | 0 | 0 | 0 |
| 여 | hoodie | 0 | 0 | 0 |

### 4. 한 벌 그리기 비용 추정

최종 GLB에서 메시별 primitives와 material 인덱스를 읽고 cover를 합집합으로 적용했다. 머리카락, 눈썹, 상하의, 신발은 필수다. 장신구와 남성 수염은 미착용도 포함한다. 최소는 재킷·긴바지에 장신구와 수염을 뺀 경우, 최대는 티·반바지에 장신구와 가능한 수염을 더한 경우다.

| 성별 | 조합 수 | 보이는 메시 | 표면 | 고유 재질 |
|---|---:|---:|---:|---:|
| 남 | 324 | 7~11 | 8~12 | 7~8 |
| 여 | 108 | 7~10 | 8~11 | 7~8 |

머리만 skin과 eye로 2표면이다. 모든 같은 이름의 부품은 재질 인덱스를 하나씩만 쓴다. skin은 공통 UV 텍스처, hair·brow·jacket·pants·shoes·acc는 종류별 아틀라스, eye는 공통 눈 텍스처다. 스킨을 공유해도 영역마다 표면이 따로 남는다. 실제 GPU 호출은 패스와 그림자에 따라 달라진다.

제안만 남긴다. 외형 확정 시 보이는 skin 영역을 합쳐 최대 3표면을 줄이거나, 눈썹과 수염을 착용 조합별로 묶어 남성 1표면을 줄일 수 있다. 전자는 머리의 모프와 몸 경계, 후자는 독립 선택과 모프 동기화를 보존해야 한다.

### 5. 확인 렌더와 한계

- `art/samples/people/`의 01~12 기존 14장과 13~15 확대 3장이다. 확대본은 위부터 남 정면·남 3/4·여 정면·여 3/4다.
- `13_age_steps.png`는 중년 0·0.5·1, 노년 0·0.5·1 순서다. `14_age_comparison.png`는 중년 2회차·3회차, 노년 2회차·3회차 순서로 같은 조명과 조합을 썼다.
- `15_age_parts.png`는 중년·노년 1.0에서 각각 buzz+안경, short+마스크, long 순서다. 남성은 첫째에 짧은 수염, 셋째에 긴 수염을 추가했다.

- 정지 자세에서 중립, 중년과 노년 각각 0.5·1.0에 대해 눈썹 정점 124개와 마스크 천 삼각형 중심 280개씩을 얼굴 피부에 대조했다. 최근접 면 법선 방향 최소 거리는 눈썹 남 0.27mm·여 0.43mm, 천 남 2.07mm·여 1.53mm였다. 끈이나 모든 면의 무교차를 증명하는 검사는 아니다.
- 머리카락 뿌리·안경 귀걸이·수염은 피부와 겹치는 부분이 남는다. 긴 머리와 턱 아래는 열린 머리 메시의 가장자리에서 최근접 면 부호만으로 관통을 판정하기 어렵다. 모근과 귀의 접촉까지 일괄 밀어내면 오히려 뜰 수 있어 확대 렌더로도 확인했다.
- 원본부터의 MPFB 재생성, Godot 연동, 실제 호출 수와 성능, 모든 키 동시 적용 및 전체 동작 프레임은 미확인이다. lod_body는 미작성이다. 다음 단계는 게임에서 외형 선택과 cover 연동을 확인하고 나이 인상을 사용자에게 검토받는 것이다.

## 3회차 조정자 확인 (2026-12-13)

- 사용자: "Astra 6.3이랑 같이 작업해봐", "astra가 부품 담당", "모델과", "현재 코덱스 계정 아스트라 6.3 사용 가능할텐데". Codex CLI 0.169.0 의 모델 목록에는 gpt-6.3-astra 가 없고 0.177.4 에는 있어서, Astra 실행은 `npx @openai/codex@0.177.4 exec -m gpt-6.3-astra` 로 한다(전역 설치는 그대로).
- 샌드박스 밖에서 `--verify-only --previous <2회차 GLB>` 를 다시 돌림: 종료 코드 0, 뚫림 1mm 초과 0/72, 한 벌 삼각형 남 11,681~15,979 / 여 12,319~16,343 (상한 18,978). 렌더 01~15 는 이 실행으로 다시 만들어진 것.
- 렌더에서 본 남은 문제(미술 판단은 사용자): 마스크 귀걸이 끈이 볼 옆에서 굵은 검은 막대처럼 떠 보임, 안경다리가 귀 뒤로 길게 튀어나옴, 재킷 목깃 아래 경계가 톱니처럼 보임, age_old 1.0 은 나이보다 입을 내민 부은 얼굴처럼 읽힐 수 있음.
- 미확인: Astra 는 샌드박스에서 MPFB 가 등록되지 않아 원본부터 다시 만들지 못하고 2회차 GLB 를 `--refine-from` 으로 다듬었다. 원본부터 처음 만드는 경로가 지금 GLB 와 같은 결과를 내는지는 확인하지 않았다.

## 4회차 (Astra)

2026-12-13 · art-real-people · 기준 0632247

> "astra가 부품 담당" "모델과"
> "2." — "마스크 끈, 안경다리, 목깃, 노년 얼굴만 Astra에게 4회차로 더 고치게 하기"

### 변경과 확인

- 시작 GLB와 조정자 3회차 백업의 SHA-256이 같았다. 3회차의 자동 검사는 통과했지만, 15의 끈이 볼에서 떨어지고 안경다리가 귀 뒤까지 이어졌다. 13·14의 남성 목 앞은 숨긴 영역 경계가 보였다. 노년 얼굴은 입 주변이 앞으로 나오고 아래턱이 넓어졌다.
- 마스크는 기존 천의 양옆 봉제점과 말린 테두리를 잇고 끈을 지름 2.3mm, 한쪽 57단으로 다시 만들었다. 안경다리는 한쪽 36단으로 귀 위를 돌아 뒤에서 아래로 끝낸다. 3회차 테두리의 시작점을 고정한 시안에서는 연결부가 24.1mm까지 떠서 안경테 바깥쪽도 깊이 방향으로 휘어 다리와 맞췄다. 콧등 연결부는 유지했다. 두 부품은 정지 자세에서 표면에 맞추고, 같은 피부 삼각형의 무게중심 좌표로 변형을 따라간 뒤 각 키에서 간격을 보정했다.
- 재킷에 안쪽으로 접힌 면을 추가했다. body_forearm·body_torso 중 목 앞 삼각형만 기존 body_collar로 옮겼다. 남자 swing에서 다른 상의도 뚫리던 첫 시안을 고쳐 아래쪽 면을 제외했다. cover JSON은 3회차와 바이트 단위로 같다. 몸 영역은 성별당 9개다.
- age_old와 age_middle의 입술 주변과 턱밑 변형을 줄이고 눈가·눈밑·볼·관자놀이·팔자와 턱선을 국소 조정했다. 눈 기준 아래 56~75mm, 얼굴 중심에서 좌우 20mm 이내, 전방 좌표 남 80mm·여 55mm 초과인 피부 정점 남 35개·여 43개에서 노년 1.0의 최대 전방 이동은 남 0.275→약 0mm, 여 3.164→약 0mm다. 얼굴형 세 키는 위치와 법선 값이 그대로다.
- 수정 범위는 tools/blender/realpilot_people.py, assets/models/realpilot/people/person_modular.glb, art/samples/people/*.png와 이 메모다. 새 소재는 없다.

### 재현

Blender 5.3 백그라운드에서 임시 폴더를 작업 폴더 안 .tmp_r4로 지정했다. 아래에서 <r3>는 D:/LAST-HAVEN/zss-checks/people_r3/people/person_modular.glb다. 첫 명령은 변경 전 작업본 검사다.

```
blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- --verify-only --skip-renders
blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- --round-four <r3> --skip-renders --measure-fit
node tools/glb_reencode_jpeg.mjs assets/models/realpilot/people/person_modular.glb
blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- --verify-only --previous <r3> --measure-fit
```

- 최종 GLB 9,740,888바이트. 기준 person.glb 14,599삼각형, 상한 18,978. 한 벌 남 11,771~17,032, 여 12,348~17,340. 뼈 53개, b_hand_r 포함, 클립 11개. 이름·재질 검사 통과. 1024² 이미지 24장 중 JPEG 22장 재인코딩, 기존 알파 마스크용 PNG 2장. 재압축으로 JPEG 바이트는 달라진다.
- 남녀 각각 상의 3 × 하의 2 × 신발 2를 idle@0·run@6·swing@10에서 검사했다. 각 자세 24건 모두 1mm 초과 정점 0개다. 목깃 기준 아래 머리 키 변위 0mm. 별도 Node 비교에서 재질·노드·스킨·클립 정의가 같고 네 부위 이외 메시의 정점·인덱스·모프 값도 같았다.

### 피부와의 거리

정지 자세에서 눈을 제외한 피부 삼각형 최근접점까지의 거리다. 끈·다리는 양쪽 단면 중심과 단면 사이 1/4·1/2·3/4 지점에서 반지름을 뺐다. 얼굴형 없음·round·long·square 각 1개와 나이 없음·middle 0.5/1·old 0.5/1을 교차한 20조합이다. 안경은 테에 붙는 연결부도 포함한다. 목깃은 중립 몸에서 정중앙 좌우 45mm 이내, 높이 남 1485mm·여 1460mm 초과, glTF Z 양수인 재킷 앞 정점과 보이는 head·collar 피부 사이의 거리다. 접힌 면과 바깥 옷감이 모두 포함된다.

| 부위 | 남 최소~최대 mm | 여 최소~최대 mm | 표본 수 남/여 |
|---|---:|---:|---:|
| 끈 | 1.128~1.989 | 1.057~1.695 | 9000/9000 |
| 안경다리 전체 | 0.917~1.979 | 1.019~1.967 | 5640/5640 |
| 재킷 앞 목깃 | 2.835~28.410 | 2.720~38.423 | 146/159 |

연속 표면 전체의 수학적 상한은 아니다. MPFB가 작업 폴더 밖 로그에 쓸 권한이 없어 시작 시 확장 등록은 실패했다. 이 회차는 3회차 GLB 입력 경로를 사용한다. 원본부터 재생성, Godot 연동, 모든 애니메이션 프레임과 임의의 키 조합은 미확인이다. lod_body는 미작성이다.

### 렌더 확인

- 13은 중년·노년 각각 0/0.5/1.0이다. 14는 각 키의 3회차와 4회차 1.0 비교다. 15는 장신구와 수염 조합이다.
- 16a_fit은 마스크·안경·목깃, 16b_age는 노년 0.5·1.0, 16c_long_hair는 긴 머리와 안경이다. 각각 위에서부터 남 정면·38도·90도, 여 정면·38도·90도이고 두 열씩 왼쪽 3회차, 오른쪽 4회차다. 16a·16c는 노년 1.0이다.
- 남성 앞 목깃은 여전히 어두운 천으로 보인다. 16a에서 턱 아래 피부 절단선과 떠 있던 끈이 줄었다. 16c의 긴 머리 옆면에서 안경 끝이 머리카락 바깥으로 나오지 않았다. 노년의 입 돌출은 줄었고 0.5의 변화는 작다. 연령대 인상은 사용자 검토가 필요하다.
- 최종 검증 및 렌더 명령 종료 코드 0, passed=true. 01~15와 16a~c 총 20장 생성, 양 변 모두 1280px 이하. 07~12의 자세별 의상 조합도 확인했다.

## 4회차 조정자 확인 (2026-12-13)

- 사용자 선택: "2." (마스크 끈, 안경다리, 목깃, 노년 얼굴만 Astra 4회차로 더 고치기). 3회차 결과 백업은 `<zss-checks>/people_r3/`.
- 샌드박스 밖에서 `--verify-only --previous <3회차 GLB> --measure-fit` 다시 돌림: 종료 코드 0, 뚫림 1mm 초과 0/72, 한 벌 삼각형 남 11,771~17,032 / 여 12,348~17,340 (상한 18,978; 3회차보다 최대 약 1,000 늘어 상한의 91%).
- 16a~16c 렌더에서 본 것(미술 판단은 사용자): 마스크 끈은 얇아지고 귀 뒤로 감김. 안경다리는 귀에 걸려 끝나지만 옆에서 보면 안경테가 얼굴 쪽으로 휘어 찌그러져 보임. 여자 재킷 목깃은 깨끗해졌고 남자 목깃 안쪽은 아직 어두운 톱니가 조금 보임. age_old 1.0 은 입 내밀기가 줄었지만 나이 인상도 같이 약해짐.
- 미확인: 원본(MPFB)부터 다시 만드는 경로는 이번에도 돌리지 않았다(Astra 는 3회차 GLB 를 `--round-four` 로 다듬음).

## 5회차 (Astra)

2026-12-13 · art-real-people · 기준 0632247

> "Astra 6.3이랑 같이 작업해봐" / "astra가 부품 담당" "모델과"
> "2" — 조정자가 제안한 "5회차를 한 번 더 하기: 노년 얼굴(주름 텍스처 허용), 남자 목깃, 안경테 휨"

### 변경

- 시작할 때 GLB·생성 스크립트·이 메모를 4회차 백업과 SHA-256으로 대조했다. 변경 파일은 tools/blender/realpilot_people.py, assets/models/realpilot/people/person_modular.glb, art/samples/people/의 PNG와 이 메모다. cover JSON은 4회차와 바이트 단위로 동일하다.
- body_headaged__m/f는 body_head__m/f의 모든 정점·인덱스·법선·UV·뼈·가중치와 모프 5개의 glTF 접근자를 공유한다. 눈은 기존 eye 재질이다. age_middle과 age_old 값 모두 그대로다. 각 성별의 몸 메시 10개 중 두 머리는 택일한다. 모델 검증 시 원본과 복제본의 메시·노드 정의를 대조하고 뚫림 검사는 같은 72건에 두 머리를 모두 넣는다.
- skin_aged는 기존 중립 MakeHuman 피부 지도에 직접 제작한 높이장을 합친다. Blender 내 NumPy로 얼굴 UV에서 이마와 미간, 눈꼬리, 눈밑, 팔자, 입가와 턱 아래의 골과 둔덕을 만들었다. 눈밑 그늘, 약한 반점과 결은 고정 시드로 더했다. 높이장의 미분으로 OpenGL 노멀을 만들고 ORM에 골의 가림과 거칠기를 반영했다. 목 경계로 갈수록 원래 피부로 돌아온다. ImageMagick으로 세 장을 1024² JPEG로 넣었다. 외부 이미지, 생성 AI, 추가 소재는 쓰지 않았다.
- 남성 top_jacket__m 안쪽의 기존 7×25 정점 띠를 올려 앞으로 내고 마지막 열을 양옆 옷깃 뒤로 접었다. 초기 시안에서 턱 아래 정점과 옆면이 검출되어 다시 맞췄다. 여성 재킷과 몸 영역은 그대로다.
- acc_glasses__m/f의 각 렌즈 테를 평면으로 펴고 각 면 전체를 콧등 기준으로 회전했다. 테 바깥 끝에서 경첩까지 직선으로 연장한 시안은 피부에서 17.7mm까지 떠서 폐기했다. 최종안은 다리가 테 위쪽에서 출발한다. 각 키에서 머리 표면에 처음 10단을 맞추고 귀로 가는 나머지 26단의 중심선을 유지했다.

### 재현 및 수치

Blender 5.3 백그라운드에서 임시 경로를 작업 폴더 안 .tmp_r5로 두었다. <r4>는 D:/LAST-HAVEN/zss-checks/people_r4/people/person_modular.glb다.

```
blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- --round-five <r4> --skip-renders --measure-fit
node tools/glb_reencode_jpeg.mjs assets/models/realpilot/people/person_modular.glb
blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- --verify-only --previous <r4> --measure-fit
```

- 10,138,772바이트(10.14 MB, 9.67 MiB). 기준 person.glb 14,599삼각형, 한도 18,978. 남 11,771~17,032, 여 12,348~17,340. 뼈 53개와 b_hand_r, 클립 11개, 재질 9개, 메시 48개. JPEG 25장 재인코딩, 알파용 PNG 2장. 모두 1024². 목깃 아래 키 변위는 네 머리 모두 0mm다.
- 남녀 상의 3 × 하의 2 × 신발 2 × idle@0·run@6·swing@10에서 1mm 초과 0/72. 거리 측정은 4회차와 같이 정지 자세에서 얼굴형 4 × 연령 5 조합이다. 양쪽 36단 중심과 사이 1/4·1/2·3/4 지점부터 눈을 제외한 피부 삼각형까지 최단거리에서 반지름 1.05mm를 뺐다. 성별당 5,640개 표본이다.

| 안경 거리(mm) | 남 | 여 |
|---|---:|---:|
| 경첩 포함 앞 10단 구간 | 0.406~2.907 | 0.656~2.811 |
| 나머지 다리 | 1.023~1.763 | 1.154~1.705 |

- 임시 Node 비교에서 4회차의 스킨과 애니메이션이 같고, 기존 46개 메시의 접근자 변경은 남성 재킷과 남녀 안경의 위치·법선에만 있었다. 테 각 단면 중심의 평면 오차는 기본형과 각 키 델타에서 0.00003mm 미만이다.
- 첫 렌더 도중 머리와 몸의 공유 정점에 해당하는 UV에서 ORM 차이를 발견해 중단하고 목 경계 마스크를 조정했다. 최종 JPEG를 디코딩해 이 경계 162픽셀을 비교했다. 8비트 채널 차이의 최댓값은 albedo 1, normal 2, ORM 0이다.

- 최종 검증 종료 코드 0, ALL DONE. 렌더 24장과 합본 1장의 긴 변이 모두 1280px 이하다.

### 렌더와 연결

- art/samples/people/의 01~16을 다시 생성했다. 14와 16의 두 열씩 왼쪽은 4회차, 오른쪽은 5회차다. 16c 긴 머리에서 귀 뒤 다리가 머리카락 밖으로 튀어나온 부분은 보이지 않았다.
- 17_age_tone_1·4·8.png는 hair_color의 gray와 밝음·중간·어두운 피부를 썼다. 파일마다 위에서부터 남 정면·38도·옆, 여 정면·38도·옆이다. 왼쪽부터 기본 머리 0, 주름 머리 + age_old 0.5, 주름 머리 + age_old 1.0이다. 합본은 아래 명령으로 만들었다.

```
magick montage art/samples/people/17_age_tone_1.png art/samples/people/17_age_tone_4.png art/samples/people/17_age_tone_8.png -geometry 420x850+0+0 -tile 3x1 art/samples/people/17_age_overview.png
```

- 18_collar_glasses.png는 나이 0의 남성이다. 왼쪽 두 열은 목깃, 오른쪽 두 열은 안경이며 각 쌍은 4회차 → 5회차다. 남성 턱 아래에 들쭉날쭉하게 드러났던 피부가 가려졌다. 안감이 높아져 목이 덜 보인다.
- 눈밑과 팔자, 이마가 4회차보다 뚜렷하다. 어두운 피부에서는 잔주름 대비가 낮다. 0.5와 1.0은 같은 주름 지도를 써서 두 단계의 차이는 작다. 17의 남성 옆면에서 짧은 머리 사이로 두피가 약간 보인다. 기본 머리에도 보이며 머리카락은 변경 범위 밖이다. 50~60대 인상은 사용자 검토가 필요하다.
- 게임에서 old를 고르면 같은 성별의 body_head 대신 body_headaged만 표시하고, 그 외에는 body_head만 표시한다. 두 머리 모두 같은 셰이프 키 값을 쓴다. style_a_actor.gd의 _tint에서 skin_aged를 skin과 같은 피부색 처리에 추가해야 한다. 게임 코드는 수정하지 않았다.
- MPFB 시작 로그와 확장 캐시 쓰기는 샌드박스에서 거부됐다. 4회차 GLB 입력 경로는 해당 확장 없이 실행됐다. 소재 원본부터 다시 생성, Godot 연동, 전체 애니메이션 프레임과 모든 연속 키 값, 연속 표면 전체의 간격은 미확인이다. lod_body는 미작성이다.

## 5회차 조정자 확인 (2026-12-13)

- 사용자 선택: "2" (노년 얼굴 주름 텍스처 허용, 남자 목깃, 안경테 휨). 4회차 결과 백업은 `<zss-checks>/people_r4/`.
- 노년은 셰이프 키만으로 읽히지 않아(세게 하면 부은 얼굴, 약하게 하면 젊어 보임) 조정자 제안으로 주름 머리 변형 `body_headaged__m/f` + 재질 `skin_aged` 를 더함. 게임 연결 때 할 일: 나이 old 면 `body_head` 대신 `body_headaged` 표시, `_tint` 에 `skin_aged` 를 `skin` 과 같게 추가.
- 샌드박스 밖에서 `--verify-only --previous <4회차 GLB> --measure-fit` 다시 돌림: 종료 코드 0, 뚫림 0/72, errors 없음. GLB 10.14MB.
- 17·18 렌더에서 본 것(미술 판단은 사용자): 밝은·중간 피부에서는 주름 머리로 노년이 뚜렷하게 읽힘(이마 주름은 다소 강하고 고르게 새겨진 느낌). 어두운 피부에서는 주름이 거의 안 보임. 남자 목깃은 톱니가 매끈한 어두운 띠로 바뀜. 안경테는 평평해짐.

## 6회차 (Astra)

2026-12-13 · art-real-people · 기준 0632247

> "이마 주름 약하게, 어두운 피부 주름 보이게 6회차 해줘"

### 변경과 재현

- 5회차 백업과 시작 GLB·스크립트의 SHA-256이 일치했다. tools/blender/realpilot_people.py에서 기존 skin의 JPEG를 읽고 같은 UV에 직접 골과 능선을 계산했다. 이마 네 줄의 기준 높이는 -24, -32, -43, -50px이며 중심·폭·곡률과 선이 끊기는 위치를 다르게 줬다. 골의 세기는 기존의 약 절반이다. 이마 색선에는 추가로 0.62를 곱했다.
- 전체 주름의 albedo 색선 계수는 0.78로 낮추고 주름 높이의 기울기로 normal을 보강했다. 팔자 부근은 폭이 넓어 기울기를 더 키웠다. ORM에서 골은 AO로 조금 어둡게 하고 거칠기를 높였다. 양옆 능선은 거칠기를 낮췄다. 이마를 포함한 최종 강도는 밝은 피부와 짙은 피부에서 조명 두 가지로 비교해 골랐다. 외부 소재와 AI 이미지를 쓰지 않았다.
- 아래 명령의 <r5>는 <zss-checks>/people_r5/people/person_modular.glb다. TEMP와 TMP는 작업 폴더의 .tmp_r6로 지정했다.

```
blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- --round-six <r5> --skip-renders
blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- --verify-only --previous <r5> --measure-fit
```

- 첫 명령 내부에서 node tools/glb_reencode_jpeg.mjs assets/models/realpilot/people/person_modular.glb를 실행해 JPEG 25장을 재인코딩하고 새 JPEG 3장만 채택했다. 5회차와 대조한 GLB bufferView 2,402개 중 skin_aged의 albedo·normal·ORM(2399~2401)만 다르다. 세 뷰와 전체 버퍼 길이를 제외한 JSON 정의가 같다. 메시·키·애니메이션·다른 부품과 cover JSON은 그대로다.
- 10,143,984바이트(10.14 MB). 한 벌 삼각형 남 11,771~17,032, 여 12,348~17,340, 한도 18,978. 뼈 53개, b_hand_r 포함, 클립 11개, 재질 9개, 메시 48개. 1024² JPEG 25장과 알파용 PNG 2장. idle@0, run@6, swing@10에서 남녀 각 12벌씩 총 72건 중 1mm 초과 0건. 안경 경첩 구간 남 0.406~2.907mm, 여 0.656~2.811mm, 나머지 다리 남 1.023~1.763mm, 여 1.154~1.705mm.
- 머리와 다른 몸 부위에 위치가 같은 정점의 머리 UV를 1024배 하고 내림해 중복을 없앴다. 최종 JPEG를 풀어 skin과 skin_aged의 목 경계 162픽셀에서 8비트 채널별 절대 차이의 최댓값을 구했다. albedo 1, normal 2, ORM 0으로 5회차와 같다.

### 렌더 판독과 측정

- art/samples/people/19_tones_overcast.png와 19_tones_sun.png는 왼쪽부터 tone_1~8이다. 위에서부터 남 정면·38도, 여 정면·38도이며 각 두 행이 기본 머리 0 → 주름 머리 age_old 1.0이다.
- 20_compare_overcast.png와 20_compare_sun.png는 tone_1·4·7·8 순서로 각 두 열이 5 → 6회차다. 모두 age_old 1.0이며 위에서부터 남 정면·38도, 여 정면·38도다. 동일한 카메라와 조명에서 피부색을 선형 RGB로 변환해 albedo에 곱했다.
- 20번 정면의 160×160 타일에서 8비트 PNG 밝기 Y′ = 0.2126R + 0.7152G + 0.0722B를 사용했다. 각 픽셀과 양쪽 3픽셀 떨어진 두 이웃의 평균 사이 절대 차이를 구했다. 이마와 눈가는 위아래, 팔자는 좌우를 썼다. 영역 평균을 낸 뒤 남녀를 같은 비중으로 평균했다. 고정된 주름 부위에서 골·능선과 인접 피부 사이의 국소 대비를 보며 피부결과 얼굴 음영도 일부 포함한다.
- 좌상단 (0,0), 끝점 포함, x 범위 × y 범위. 남 이마 54~99 × 44~66, 눈가 (32~41, 111~119) × 78~90, 팔자 (54~63, 89~98) × 116~128. 여 이마 55~100 × 34~61, 눈가 (34~43, 112~120) × 79~94, 팔자 (55~64, 92~101) × 128~141.

| 조명 | 피부 | 이마 5 → 6 | 눈가 5 → 6 | 팔자 5 → 6 |
|---|---|---:|---:|---:|
| 흐림 | 1 | 7.04 → 3.95 | 5.71 → 5.83 | 9.32 → 8.72 |
| 흐림 | 4 | 5.76 → 3.49 | 4.63 → 4.91 | 7.57 → 7.08 |
| 흐림 | 7 | 2.99 → 2.80 | 2.14 → 3.38 | 3.50 → 3.33 |
| 흐림 | 8 | 2.18 → 2.75 | 1.38 → 3.18 | 2.08 → 2.21 |
| 사광 | 1 | 7.40 → 4.63 | 6.01 → 6.35 | 9.38 → 11.68 |
| 사광 | 4 | 6.07 → 4.04 | 4.86 → 5.34 | 7.61 → 9.64 |
| 사광 | 7 | 3.16 → 3.05 | 2.36 → 3.75 | 3.77 → 5.35 |
| 사광 | 8 | 2.29 → 2.87 | 1.64 → 3.61 | 2.66 → 4.33 |

- 밝은 피부에서 이마 선은 짧아지고 중간이 끊겨 보인다. tone_1의 이마 대비는 흐림에서 약 44%, 사광에서 약 37% 감소했다. tone_7의 이마와 흐린 날 팔자 대비는 소폭 줄었다. tone_8은 세 영역 모두 증가했다. 사광에서 밝은 피부의 팔자 능선은 반사광 때문에 5회차보다 더 밝게 보이는 경우가 있다.
- 19번의 피부색 8개 모두를 확인했다. tone_7·8도 양쪽 조명에서 남녀 정면과 38도 모두 눈가·입 주변이 기본 머리와 구별된다. 17번에서 0.5와 1.0은 같은 지도를 써서 차이가 작다.
- 첫 시안의 이마가 너무 약해 중간 렌더를 중단하고 강도 세 가지를 비교했다. 최종 생성과 검증은 각각 종료 코드 0, ALL DONE, 검증 오류와 경고 없음. 01~18을 다시 만들었고 14·16·18의 비교 기준은 5회차다. 17 합본은 5회차와 같은 montage 명령을 사용했다. 19·20 각 두 장까지 PNG 29장 모두 긴 변 1280px 이하다.
- MPFB 시작 로그 쓰기는 샌드박스에서 거부됐다. 기존 GLB 입력 경로에는 해당 확장이 필요하지 않아 요청한 검증과 렌더는 모두 실행됐다. Godot은 실행하지 않았다. 현재 _tint에 skin_aged가 빠져 있어 실제 게임에서 색상과 조명이 어떻게 보일지는 미확인이다. 미술 판단은 사용자 검토가 필요하다. lod_body는 미작성이다.

## 6회차 조정자 확인 (2026-12-13)

- 사용자: "이마 주름 약하게, 어두운 피부 주름 보이게 6회차 해줘". 5회차 결과 백업은 `<zss-checks>/people_r5/`.
- Astra 는 `skin_aged` 텍스처 3장만 바꿈(이마 주름 깊이 약 절반·불규칙, 주름을 albedo 선보다 normal·ORM 거칠기 차이로). 메시·셰이프 키·cover 는 그대로.
- 샌드박스 밖에서 `--verify-only --previous <5회차 GLB> --measure-fit` 다시 돌림: 종료 코드 0, 뚫림 0/72, errors 없음.
- 20번 렌더에서 본 것(미술 판단은 사용자): 이마 주름은 확실히 약하고 자연스러워짐. 가장 어두운 피부의 눈가 주름은 3/4 에서 조금 보이게 됐지만 여전히 약함(Astra 측정 주변 대비 1.4→3.2 / 255 수준). 어두운 피부의 노년 인상은 주로 흰머리에 기댐.

## 7회차 지시와 새 방향 (2026-12-14)
- 사용자: "안경이 좀 어색한 거 같은데" → 렌즈 여부 질문에 "테만 만들어". 7회차(안경 메시만) 지시서: zss-checks/ticket_real_people_r7_astra.md. 6회차 백업: zss-checks/people_r6.
- 사용자: "외형이랑 외모도 다양하게, 그 캐릭터가 죽으면 그 얼굴 그대로 좀비가 될 예정이야"
  - 뜻: 외모 데이터는 캐릭터(플레이어·NPC)의 영속 상태가 되고, 죽어서 생긴 좀비가 그 외모를 그대로 물려받는다. 좀비 그림은 같은 사람 모델 위에 좀비 표현을 덧씌우는 방식이어야 한다(별도 좀비 모델로 바꾸면 얼굴이 사라진다).
  - 충돌: docs/09 §14.20·ADR-009 는 "이 좀비가 누구였는지 알리는 필드는 어디에도 없다"로 되어 있다. 같은 얼굴이면 아는 사람은 알아본다. 사용자 확인 후 ADR 갱신 필요(미정).
  - 다양화 축(체형·얼굴 세부·머리·수염 등)과 좀비 표현 수준은 사용자와 정하는 중(미정).
- 2026-12-14 사용자 결정(선택지 답):
  - 다양화 범위: "머리·수염·눈썹", "체형"(마름·보통·통통·근육형), "키 차이"(±5% 정도, 게임에서 크기 조절). "얼굴 세부"는 고르지 않음.
  - 정체 공개: "알아봐도 된다" — 문서의 숨김 규칙을 '외모는 보인다'로 고친다. 이름은 계속 표시하지 않는다.
  - 좀비 표현: "텍스처만" — 창백·회색 피부, 흐린 눈, 상처, 핏자국, 더러워진 옷. 옷 모양은 그대로.
  - NPC 좀비: "NPC도 같은 규칙" — 플레이어와 NPC 모두 같은 얼굴의 좀비.

## 7회차 조정자 확인 (2026-12-14)
- Astra 는 GLB(13:37)와 스크립트(+164/-11줄)까지 만들고 사용량 한도로 보고 없이 멈춤(로그 zss-checks/astra_people_r7.log). 거리 표·보고 없음. .tmp_r7 는 이어서 쓸 수 있게 남겨 둠.
- 조정자 재검증: `--verify-only --measure-fit --previous people_r6 GLB` 종료 코드 0, ALL DONE, 뚫림 0/72(max 0.0mm), errors 없음, passed true. 렌더 01~21 다시 생성(17_age_overview 는 이 명령이 만들지 않아 6회차 것).
- 렌더에서 본 것: 앞테가 가늘어지고 얼굴 쪽으로 붙음, 다리가 수평으로 뻗어 귀 위로 솟지 않음(나아짐). 남은 것: 정면에서 다리 끝이 머리 윤곽 밖으로 조금 나옴, 앞테 검정·다리 회색 금속으로 재질이 달라 보임, 테 선이 약간 울퉁불퉁, 긴 머리 여자 옆모습에서 다리가 머리카락 사이로 검은 선처럼 보임. 안경과 별개로 남자 짧은 머리 옆머리 사이 두피 노출이 큼(이전부터).

## 8회차 (Astra) — 2026-12-14
- 사용자 “머리·수염·눈썹 — 머리 모양과 눈썹 종류를 늘리고 수염(까칠한 수염, 턱수염, 콧수염)을 추가합니다.” 안경도 “1”.
- 안경 1차. 테 16→32분할, 바깥 법선·UV 통일, 귀 쪽 경로 조정. 1,114→1,498삼각형. 피부·눈 검사 통과. 머리와의 교차는 머리 맞춤에서 처리.
- 머리 1차. 남녀 short / buzz / long 유지, crop(short02)·parted(short03)·afro(afro01) 추가. MPFB 로그 권한 오류로 OBJ 직접 맞춤. 첫 렌더에서 각진 덮개를 발견해 제거하고 hair 알파를 수정.
- 눈썹 1차. 기존 brow_base__m/f(001/010) 기준으로 원본 UV 대응, arched(002)·fine(006)·thick(009)·natural(012) 분리. 다섯 키마다 피부에 재투영. 재질은 brow 유지.
- 수염 1차. 네 옵션 모두 피부 삼각형에 고정한 절차식 메시. stubble/full/goatee 808개, mustache 192개. 기존 의복 검사 통과. 자세별 부품 검증 진행.

### 8회차 생성과 선택 규칙

- 2026-12-14 사용자 “외형이랑 외모도 다양하게, 그 캐릭터가 죽으면 그 얼굴 그대로 좀비가 될 예정이야”. 이번 작업은 외형 부품만 다룬다. 체형·좀비·게임 선택 코드는 그대로다.
- 7회차 GLB를 읽고 기존 메시를 기준으로 눈썹 UV를 대응시켰다. 새 머리는 원본 OBJ를 정수리·귀·이마 위치에 맞춘 뒤 머리 뼈 기준으로 변환한 세 동작의 피부와 안경을 이용해 간격을 확보했다. 긴 머리 아래쪽은 원래 웨이트를 유지한다. 단발 앞머리와 긴 머리 아래로 다리가 들어간다. 머리카락 사이의 선은 외부로 밀어낸 머리 표면으로 가린다.
- 남녀 공통 머리 순서는 short, buzz, long, crop, parted, afro. bob01은 원본 면만 4,237개여서 단순화 없이 예산을 넘는다. braid01·ponytail01은 기존 long과 달리 새로 목·어깨 웨이트를 맞춰야 하므로 여섯 종에 넣지 않았다. 세 가지는 착용 불량으로 판정한 것이 아니다.
- 남녀 눈썹 순서는 base, arched, fine, thick, natural. 남자 수염 순서는 stubble, full, mustache, goatee. 하나씩 선택하고 수염 없음은 모두 숨긴다. 재질 hair는 머리색을 곱하고 brow는 게임의 머리색 혼합 규칙을 유지한다.
- 머리·눈썹 컷아웃 아틀라스의 알베도·노멀·ORM 총 6장만 교체했다. 7회차와 비교해 기존 바이너리 전체가 새 바이너리 앞부분과 일치하며 부품 외 36개 메시, 스킨, 애니메이션, 재질 정의와 커버 파일이 동일하다. 교체 전 버퍼도 남아 파일 용량이 늘었다.
- 22는 성별마다 정면·38도·뒤, 23은 남·여 정면, 24는 얼굴 키마다 정면·38도와 별도 마스크 한 줄이다. 18은 없음·7회차·8회차, 21은 얼굴형 순으로 7·8회차 한 쌍씩이다.
- MPFB가 사용자 로그 파일에 쓰지 못해 등록이 실패했다. Blender 5.3 내장 모듈, ImageMagick, Node로 실행했다. TEMP와 TMP는 작업 폴더 안 .tmp_r8을 사용한다. 아래에서 <r7>은 조정자의 people_r7/people/person_modular.glb다.

```text
blender --background --python-exit-code 1 --python tools/blender/realpilot_people.py -- --round-eight <r7> --assets <downloads>/makehuman_system_assets/extracted --skip-renders
blender --background --python-exit-code 1 --python tools/blender/realpilot_people.py -- --verify-only --measure-fit --previous <r7>
```

첫 명령 안에서 node tools/glb_reencode_jpeg.mjs assets/models/realpilot/people/person_modular.glb를 실행한다. 이미 호환 변환된 기존 JPEG의 재압축 손실을 피하도록 기존 스트림을 복원한다. 새 hair·brow 노멀과 ORM은 ImageMagick JPEG다.

### 8회차 검사와 거리 (2026-12-14)

- 17,943,368바이트(17.11 MiB), 뼈 53개, b_hand_r 있음, 클립 11개, 1024² JPEG 25장·알파 PNG 2장. 한 벌 남 11,771~18,281, 여 12,348~18,469삼각형. 남 최대 11메시·12표면, 여 최대 10메시·11표면(머리 피부·눈 두 표면). 상한 18,978. 의복 1mm 초과 0/72, 최대 0.0mm.
- 최종 렌더 포함 검증과 거리 계산을 보강한 뒤 같은 명령에 --skip-renders를 붙인 재검증 모두 종료 0, passed true. art/samples/people/ 01~24 PNG 38장, 가로·세로 1280 이하. 17_age_overview 포함.
- 안경 다리 360정점의 높이별 정면 투영 외곽(머리 피부와 머리카락 삼각형)을 비교했다. 두 성별 × 6형 × 머리 6종에서 최소 안쪽 여유 0.195mm(남 face_round short). 7회차의 다리 끝 돌출과 긴 머리 교차를 줄였고 조명 방향에 따라 오른쪽이 더 밝게 보인다.
- 아래는 mm 단위다. 피부는 age_old에서 body_headaged, 그 외 body_head의 피부 표면. base 또는 키 하나 1.0, idle@0·run@6·swing@10에서 평가한 월드 좌표 삼각형에 대해 BVH 교차 후 양쪽 정점–면과 모서리 내부–모서리 내부 최소거리 중 가장 작은 값을 기록했다. 각 칸은 세 자세의 최솟값이다. 안경과 마스크는 acc 단일 슬롯이라 동시 착용 대상에서 제외했다.
- 성별마다 안경–피부 1, 머리–피부 6, 안경–머리 6, 눈썹–피부 5. 남성은 수염 4 × (피부·마스크·머리 6) 추가. (18+18+32) × 6형 × 3자세 = 1,224쌍 교차 0건. 서로 독립적인 부품 쌍을 검사했다. 모든 복장 순열을 별개 검사로 세지 않았다.
- 미확인 범위는 게임 내 표시, 연속 프레임·키 임의 혼합, 머리와 옷 사이의 모든 조합이다. 입을 벌리는 별도 키가 없다. 가까이서 수염 외곽과 짧은 옆머리가 각져 보이는지 22·24에서 미술 검토를 권한다.

| 성별 키 부품 | 피부 | 마스크 | short | buzz | long | crop | parted | afro |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| f age_middle acc_glasses | 0.105 | – | 1.317 | 0.559 | 0.688 | 0.925 | 0.669 | 0.271 |
| f age_old acc_glasses | 0.103 | – | 1.635 | 0.800 | 3.165 | 0.306 | 0.404 | 0.214 |
| f base acc_glasses | 0.103 | – | 0.861 | 0.462 | 0.466 | 0.921 | 0.594 | 0.441 |
| f face_long acc_glasses | 0.107 | – | 1.183 | 0.356 | 1.095 | 0.808 | 0.713 | 0.397 |
| f face_round acc_glasses | 0.099 | – | 0.709 | 0.190 | 0.996 | 0.446 | 0.433 | 0.246 |
| f face_square acc_glasses | 0.103 | – | 0.861 | 0.521 | 0.624 | 0.907 | 0.623 | 0.427 |
| m age_middle acc_glasses | 0.154 | – | 0.499 | 0.254 | 0.720 | 0.505 | 0.331 | 0.470 |
| m age_middle beard_full | 0.308 | 2.695 | 26.656 | 58.532 | 21.754 | 63.017 | 47.939 | 57.746 |
| m age_middle beard_goatee | 0.647 | 7.326 | 48.101 | 83.915 | 51.945 | 90.154 | 74.891 | 86.145 |
| m age_middle beard_mustache | 0.765 | 12.273 | 48.869 | 84.925 | 52.994 | 90.473 | 76.840 | 87.500 |
| m age_middle beard_stubble | 0.122 | 2.934 | 26.859 | 58.651 | 21.779 | 62.919 | 47.840 | 57.709 |
| m age_old acc_glasses | 0.125 | – | 1.857 | 1.761 | 3.389 | 0.726 | 0.520 | 0.402 |
| m age_old beard_full | 0.308 | 3.187 | 25.050 | 60.473 | 22.052 | 63.871 | 48.716 | 58.698 |
| m age_old beard_goatee | 0.647 | 7.424 | 45.136 | 84.723 | 51.103 | 90.109 | 74.891 | 86.112 |
| m age_old beard_mustache | 0.663 | 12.253 | 46.116 | 85.691 | 52.090 | 90.109 | 76.877 | 87.427 |
| m age_old beard_stubble | 0.122 | 3.388 | 25.263 | 60.599 | 22.070 | 63.779 | 48.619 | 58.665 |
| m base acc_glasses | 0.155 | – | 0.128 | 0.086 | 0.658 | 0.505 | 0.188 | 0.712 |
| m base beard_full | 0.308 | 2.866 | 26.070 | 56.990 | 21.411 | 62.628 | 47.690 | 57.757 |
| m base beard_goatee | 0.647 | 7.326 | 48.667 | 83.204 | 51.841 | 90.358 | 75.014 | 86.935 |
| m base beard_mustache | 0.873 | 12.298 | 49.223 | 84.235 | 52.955 | 90.494 | 77.060 | 88.342 |
| m base beard_stubble | 0.122 | 3.112 | 26.269 | 57.107 | 21.451 | 62.533 | 47.596 | 57.721 |
| m face_long acc_glasses | 0.125 | – | 0.197 | 0.337 | 0.572 | 0.307 | 0.897 | 1.088 |
| m face_long beard_full | 0.350 | 2.558 | 27.412 | 61.847 | 21.683 | 62.334 | 48.003 | 58.974 |
| m face_long beard_goatee | 0.639 | 7.326 | 46.055 | 85.062 | 50.010 | 88.154 | 72.629 | 86.283 |
| m face_long beard_mustache | 0.865 | 12.412 | 47.216 | 86.292 | 51.306 | 90.051 | 76.364 | 87.773 |
| m face_long beard_stubble | 0.174 | 2.803 | 27.612 | 61.982 | 21.737 | 62.241 | 47.923 | 58.946 |
| m face_round acc_glasses | 0.154 | – | 0.338 | 0.194 | 0.356 | 0.285 | 0.277 | 0.545 |
| m face_round beard_full | 0.307 | 2.746 | 28.542 | 61.831 | 23.642 | 64.866 | 49.853 | 61.372 |
| m face_round beard_goatee | 0.647 | 7.326 | 52.309 | 89.529 | 54.426 | 93.854 | 78.222 | 91.972 |
| m face_round beard_mustache | 0.817 | 12.288 | 53.364 | 90.944 | 56.904 | 95.173 | 80.999 | 93.175 |
| m face_round beard_stubble | 0.122 | 2.985 | 28.764 | 61.966 | 23.675 | 64.787 | 49.768 | 61.356 |
| m face_square acc_glasses | 0.154 | – | 0.193 | 0.265 | 0.816 | 0.553 | 0.368 | 0.718 |
| m face_square beard_full | 0.308 | 2.531 | 27.634 | 59.497 | 21.376 | 62.711 | 48.239 | 57.617 |
| m face_square beard_goatee | 0.647 | 7.326 | 47.801 | 82.742 | 53.412 | 90.203 | 76.732 | 86.896 |
| m face_square beard_mustache | 0.873 | 12.298 | 48.641 | 83.863 | 54.525 | 90.495 | 79.404 | 88.106 |
| m face_square beard_stubble | 0.122 | 2.772 | 27.803 | 59.592 | 21.431 | 62.613 | 48.152 | 57.577 |

## 8회차 조정자 확인 (2026-12-14)
- 사용자 답 "1"(남은 안경 문제를 8회차에 같이). 지시서 zss-checks/ticket_real_people_r8_astra.md, 로그 astra_people_r8.log, 7회차 백업 zss-checks/people_r7.
- Astra 보고 "결과: 통과". 조정자 재검증(`--verify-only --measure-fit --previous people_r7 GLB`): 종료 코드 0, ALL DONE, 뚫림 0/72(max 0.0mm), errors 없음, passed true, 렌더 37장 다시 생성.
- 범위: cover json 7회차와 같음(cmp), 바뀐 것은 GLB·스크립트·LICENSES.md(+11줄)·notes·렌더. 임시 폴더 .tmp_r7/.tmp_r8 남음(Astra 가 지우기 승인 실패).
- GLB 10.14MB → 17.94MB(17.11MiB). 새 머리 3종 텍스처·눈썹·수염 텍스처 때문으로 보임(미확인). 한 벌 최악 삼각형 m 18,281 / f 18,469 (상한 18,978).
- 렌더에서 본 것: 안경은 다리 끝이 정면 윤곽 안으로 들어오고 테가 매끈해짐(나아짐). 눈썹 5종 서로 구별됨. 문제: 수염이 평평한 스티커처럼 보임(full·goatee 는 덩어리, stubble 은 턱에만 있는 얼룩), 남자 short 의 두피 덮개가 관자놀이에 각진 평면 조각으로 보임, afro 가 이마 위로 높이 얹힌 헬멧처럼 보임.
- 저장소 원래 문제(이번 회차와 무관): main 의 LICENSES.md 등 여러 파일에 개인 경로(C:/Users/<이름>/...)가 이미 들어가 있음. 사용자에게 알림.

## 8-2회차 (Astra) — 2026-12-14
- 사용자 “1번”. A 수염 4종의 윗입술·턱 UV를 분리하고 절차식 모근·방향성 결·노멀·경계 감쇠와 볼 아래까지 이어지는 두께 변화를 적용했다. 턱 아래 교차를 보정한 뒤 생성 검사 통과.
- 2026-12-14 B 남자 short의 구레나룻 끝을 둥글게 올리고 원본 알파와 정점 감쇠를 결합했다. buzz와는 아틀라스 칸이 다르다. 렌더·교차는 C와 함께 재확인한다.
- 2026-12-14 C 남녀 afro 정수리를 낮추고 옆·뒤를 넓혔다. 가운데 이마선을 내려 관자놀이로 이어지게 하고 컬의 알파를 조절했다. 옵션은 유지했다.

### 8-2회차 재현과 용량
- B 보완. 정점 알파를 쓰면 Blender가 일부 hair 재질을 분리해서 이름 검사가 실패했다. 최종본은 정점 색 없이 hair 아틀라스의 빈 칸에 옆머리 결·노멀·ORM·알파를 넣었다. 18은 기존 스크립트의 buzz이며 short 비교는 26에서 한다. C 보완. 정면에서 안경 끝이 윤곽을 벗어난 첫 시도(-3.210mm)를 폐기하고 귀 높이의 폭을 복원했다.
- 7회차 GLB로부터 생성한다. Blender 5.3 배경 실행, TEMP·TMP는 작업 폴더의 .tmp_r8b. MPFB 초기화 시 외부 로그 쓰기가 거부돼 기존 glTF·OBJ 처리 경로를 썼다. JPEG 변환 도구는 생성 명령 안에서 실행하고 호환 변환된 기존 JPEG와 새 ImageMagick JPEG의 중복 손실을 피하도록 스트림을 복원한다.

```text
blender --background --python-exit-code 1 --python tools/blender/realpilot_people.py -- --round-eight <r7> --assets <downloads>/makehuman_system_assets/extracted --skip-renders --measure-fit
blender --background --python-exit-code 1 --python tools/blender/realpilot_people.py -- --verify-only --measure-fit --previous <r8>
```

| GLB 내 실제 참조 이미지(바이트) | 7회차 | 8회차 | 8-2회차 |
|---|---:|---:|---:|
| brow 알베도 | 1,101,579 | 1,291,261 | 1,145,263 |
| brow 노멀 | 153,859 | 267,216 | 420,126 |
| brow ORM | 29,551 | 72,363 | 226,520 |
| hair 알베도 | 1,178,166 | 1,033,606 | 1,307,424 |
| hair 노멀 | 202,802 | 355,847 | 421,190 |
| hair ORM | 81,761 | 169,085 | 210,053 |
| GLB 전체 | 10,143,976 | 17,943,368 | 18,697,404 |

- 7→8은 기존 버퍼가 남은 상태로 메시 스트림 4,522,954바이트와 교체 이미지 3,189,378바이트를 추가했다. 나머지는 JSON 87,044바이트와 정렬 패딩 16바이트다. 참조 이미지 순증은 441,660바이트다. 8→8-2는 같은 7회차 기반에서 새 텍스처가 541,198바이트 늘었고 나머지 212,838바이트는 수염 분할·옆머리 UV 분리에 따른 스트림과 헤더 등이다.
- 8회차와 GLB를 대조했다. 대상 외 57개 메시의 속성·인덱스·모프, 노드·애니메이션·스킨·재질 정의, 다른 이미지 21개와 cover JSON은 동일하다. 신규 원본 소재와 옵션 변경은 없다.

### 8-2회차 최종 검사와 거리

- 2026-12-14 전체 생성·검증 명령 및 렌더 종료 코드 0, ALL DONE. 22·26을 본 뒤 afro의 정수리와 이마선 평활 강도를 분리했다. 최종 GLB로 위 검증 명령에 --skip-renders를 붙여 재검증(0, ALL DONE)하고 변경 부품이 나오는 22 남녀와 26을 다시 렌더했다. 직전 전체 렌더용 GLB와 비교해 두 afro의 위치·노멀 외 다른 스트림과 이미지 픽셀은 같았다.
- 의복 0/72(최대 0.0mm), 부품 교차 0/1,224, 오류·경고 목록 비어 있음. 한 벌 최악 남 18,953 / 여 18,469. 뼈 53, b_hand_r, 클립 11, 1024² JPEG 25·PNG 2. 머리 최고점은 기본 자세에서 남 약 49mm, 여 약 56mm 낮아졌다.
- art/samples/people/ 01~26 PNG 40장. 25는 검정·갈색·회색 각 정면/38도, stubble·full·mustache·goatee 순서로 각 쌍 왼쪽 8, 오른쪽 8-2. 26은 남녀 각 정면/38도/85도, short·afro 순서로 같은 배치. 여자 short는 변경 없이 대조용이다. 흰색은 별도 임시 렌더로 확인했다. 흰 머리에서 관자놀이 결 방향 차이와 afro 윗부분의 작은 컬 돌출이 보인다. Godot 화면과 모든 중간 키·동작 프레임, 사용자 미술 승인은 미확인이다.
- 단위 mm. 평가된 피부·마스크·머리·수염·안경 삼각형의 양방향 정점-면과 변 내부 간 최단거리를 구해 idle 0, run 6, swing 10 중 최솟값을 기록했다. age_old는 주름 머리를 썼다.

| 성별 · 키 · 부품 | 피부 | 마스크 | short | buzz | long | crop | parted | afro |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| m base acc_glasses | 0.155 | – | 0.128 | 0.086 | 0.658 | 0.505 | 0.188 | 0.849 |
| m base beard_stubble | 0.263 | 0.794 | 16.779 | 30.139 | 2.646 | 38.640 | 27.494 | 32.438 |
| m base beard_full | 0.430 | 0.814 | 16.569 | 29.944 | 2.285 | 38.494 | 27.589 | 32.386 |
| m base beard_mustache | 0.915 | 12.349 | 66.654 | 84.200 | 52.903 | 90.457 | 76.996 | 90.460 |
| m base beard_goatee | 0.684 | 9.083 | 64.322 | 81.667 | 51.035 | 88.783 | 74.710 | 88.157 |
| m face_round acc_glasses | 0.154 | – | 0.342 | 0.194 | 0.356 | 0.285 | 0.277 | 0.759 |
| m face_round beard_stubble | 0.262 | 0.811 | 17.031 | 32.211 | 1.230 | 41.019 | 27.797 | 33.572 |
| m face_round beard_full | 0.429 | 0.833 | 16.835 | 32.019 | 1.009 | 40.876 | 27.905 | 33.517 |
| m face_round beard_mustache | 0.816 | 12.342 | 71.370 | 90.884 | 56.850 | 95.114 | 80.936 | 96.047 |
| m face_round beard_goatee | 0.684 | 9.083 | 68.696 | 88.008 | 54.397 | 93.098 | 78.325 | 93.673 |
| m face_long acc_glasses | 0.125 | – | 0.488 | 0.337 | 0.572 | 0.307 | 0.897 | 1.273 |
| m face_long beard_stubble | 0.289 | 0.934 | 17.359 | 34.477 | 2.346 | 41.330 | 28.629 | 33.654 |
| m face_long beard_full | 0.448 | 0.954 | 17.154 | 34.268 | 2.080 | 41.414 | 28.713 | 33.579 |
| m face_long beard_mustache | 0.895 | 12.606 | 65.169 | 86.266 | 51.256 | 89.987 | 76.298 | 90.204 |
| m face_long beard_goatee | 0.669 | 9.083 | 62.576 | 83.741 | 49.331 | 87.759 | 73.361 | 88.192 |
| m face_square acc_glasses | 0.154 | – | 0.480 | 0.265 | 0.816 | 0.553 | 0.368 | 0.870 |
| m face_square beard_stubble | 0.120 | 1.111 | 18.209 | 33.633 | 2.483 | 41.023 | 27.843 | 32.909 |
| m face_square beard_full | 0.352 | 1.067 | 18.023 | 33.462 | 2.270 | 41.094 | 27.913 | 32.846 |
| m face_square beard_mustache | 0.939 | 12.349 | 65.603 | 83.827 | 54.479 | 90.458 | 79.339 | 90.332 |
| m face_square beard_goatee | 0.684 | 9.083 | 62.968 | 81.213 | 52.534 | 88.636 | 76.530 | 88.163 |
| m age_middle acc_glasses | 0.154 | – | 0.883 | 0.254 | 0.720 | 0.505 | 0.331 | 1.054 |
| m age_middle beard_stubble | 0.263 | 0.904 | 17.100 | 31.050 | 2.906 | 38.963 | 27.270 | 31.520 |
| m age_middle beard_full | 0.430 | 0.917 | 16.876 | 30.842 | 2.695 | 38.818 | 27.362 | 31.465 |
| m age_middle beard_mustache | 0.841 | 12.336 | 66.619 | 84.891 | 52.942 | 90.433 | 76.777 | 89.405 |
| m age_middle beard_goatee | 0.684 | 9.083 | 64.333 | 82.383 | 51.121 | 88.859 | 74.537 | 87.267 |
| m age_old acc_glasses | 0.125 | – | 1.857 | 1.761 | 3.389 | 0.726 | 0.520 | 1.132 |
| m age_old beard_stubble | 0.235 | 0.804 | 16.365 | 32.435 | 2.384 | 39.551 | 27.166 | 31.664 |
| m age_old beard_full | 0.430 | 0.824 | 16.138 | 32.214 | 2.162 | 39.400 | 27.243 | 31.598 |
| m age_old beard_mustache | 0.762 | 12.326 | 64.579 | 85.657 | 52.040 | 90.070 | 76.814 | 89.297 |
| m age_old beard_goatee | 0.684 | 9.083 | 62.698 | 83.219 | 50.325 | 89.065 | 74.622 | 87.193 |
| f base acc_glasses | 0.103 | – | 0.861 | 0.462 | 0.466 | 0.921 | 0.594 | 0.977 |
| f face_round acc_glasses | 0.099 | – | 0.709 | 0.190 | 0.996 | 0.446 | 0.433 | 0.652 |
| f face_long acc_glasses | 0.107 | – | 1.183 | 0.356 | 1.095 | 0.808 | 0.713 | 0.877 |
| f face_square acc_glasses | 0.103 | – | 0.861 | 0.521 | 0.624 | 0.907 | 0.623 | 0.970 |
| f age_middle acc_glasses | 0.105 | – | 1.317 | 0.559 | 0.688 | 0.925 | 0.669 | 0.543 |
| f age_old acc_glasses | 0.103 | – | 1.635 | 0.800 | 3.165 | 0.306 | 0.404 | 0.506 |

## 8-2회차 조정자 확인 (2026-12-14)
- 사용자 답 "1번"(수염·짧은 머리 옆·afro 다듬기). 지시서 zss-checks/ticket_real_people_r8b_astra.md, 로그 astra_people_r8b.log, 8회차 백업 zss-checks/people_r8.
- Astra 보고 "결과: 통과". 조정자 재검증(`--verify-only --measure-fit --previous people_r8 GLB`): 종료 코드 0, ALL DONE, 뚫림 0/72(max 0.0mm), 부품 교차 검사 1,224 조합, errors 없음, passed true, 렌더 39장. cover json 8회차와 같음. GLB 18.70MB.
- 남자 한 벌 최악 삼각형 18,953 — 상한 18,978 까지 25개 남음(체형 회차에서 늘면 넘을 수 있음).
- 렌더(25·26)에서 본 것: 남자 short 관자놀이의 각진 조각 사라짐(해결). stubble 은 볼·턱선까지 고른 점으로 넓어짐, full·goatee 는 털 결과 거친 가장자리가 생겨 덩어리 느낌이 줄어듦. mustache 는 여전히 매끈한 검은 덩어리에 가까움. afro 는 낮아졌지만 위가 평평한 상자 모양(하이탑)에 가깝고 정수리에 작은 돌기가 남음.
- .tmp_r7/.tmp_r8/.tmp_r8b 남음(GateGuard·Astra 승인 문제로 못 지움). 커밋 전에 지울 것.

## 8-2회차 사용자 결정 (2026-12-14)

- 사용자: "1" — 8-2회차 상태로 브랜치에 커밋하고 9회차(체형)로 넘어간다. 콧수염(매끈한 덩어리)과 afro(위가 평평한 상자 모양, 정수리 돌기)는 9회차에 작은 항목으로 같이 넣는다.
- Astra 임시 폴더 .tmp_r7/.tmp_r8/.tmp_r8b 는 지우지 않고 작업 폴더 밖 zss-checks/people_tmp_scratch/ 로 옮김.
- 9회차 위험: 남자 최대 삼각형 18,953 / 상한 18,978 (여유 25).

## 9회차 (Astra) — 2026-12-14
- 사용자 “체형 (마름·보통·통통·근육형)”. A 몸 대응 확인에서 중단. efed1c5 GLB는 8-2 백업과 SHA-256이 같고, skin 정점에 MakeHuman 원본 ID가 없다. base.obj UV와 V축 반전 후 양 축 오차 0.00001 이내 후보조차 없는 항목이 남 1,513/5,565, 여 1,489/5,466(눈·주름 복제 제외, UV 경계 중복 포함). 허리는 남 15개·여 16개 전부 해당한다. 축소 전 원본에서 체형 변위를 계산하고 축소·분리 과정의 보간을 함께 보존해 기존 Basis와 대조해야 한다. 추정 연결 없이 중단해 B·C와 검증·렌더는 미실행.

## 9회차 조정자 확인 (2026-12-14)

- Astra 보고 "결과: 못 돌림": GLB 에 MakeHuman 원본 꼭짓점 번호가 없어 체형 타깃을 붙일 수 없다며 멈춤(지시대로 추측하지 않음). GLB 변경 없음(SHA-256 8-2회차와 같음).
- 조정자 판단: 번호 대응은 필요 없다. 얼굴·나이 키도 MPFB 몸에서 위치 차이를 계산해 KD-tree 가장 가까운 점으로 옮겼다(`compute_head_shape_deltas` → `transfer_shape_keys`). 막힌 것은 샌드박스의 MPFB 등록뿐이고, 샌드박스 밖 Blender 5.3 에서는 MPFB import 가 된다(확인함).
- 9회차를 9a(뽑기 모드 작성 + 콧수염·afro, 지시서 zss-checks/ticket_real_people_r9a_astra.md) → 조정자가 샌드박스 밖에서 체형 차이 뽑기 → 9b(옮겨 붙이기·검사·렌더)로 나눔.
- Astra 의 body_type.tres 6단계 → 키 제안: slim thin1.0, lean thin0.5, average 0, athletic muscle1.0, sturdy heavy0.5+muscle0.5, heavy heavy1.0 (게임 연결 회차에서 사용자와 정할 것; 사용자는 4종을 골랐고 키는 ±5% 로 정했는데 지금 height.tres 는 ±12% 7단계).

## 9a회차 (Astra) — 2026-12-14
- “MPFB 가 필요한 부분은 **코드만 쓰고**, 조정자가 샌드박스 밖에서 돌린다.” 기존 8-2 생성 경로에서 B·C를 먼저 수정하고 검사·렌더 중 A 추출 모드를 작성한다.
- 2026-12-14 B 콧수염의 중앙과 양끝에 다른 두께를 주고 full·goatee와 공유하는 윗입술 칸에 옆으로 흐르는 털 다발과 알파 감쇠를 넣었다. 삼각형 추가 없음. 검증 전.
- 2026-12-14 C afro의 관자놀이 위를 타원체로 둥글게 맞추고 기존 카드에 곱슬 결을 추가했다. 남녀 옵션을 유지하고 7회차 입력으로 재생성 중.
- 2026-12-14 재개 시 build.log ALL DONE, verify.log 22 남성 출력 뒤 중단 확인. 기존 GLB로 전체 검증과 렌더를 재개한다.
- 2026-12-14 기존 GLB 검사 passed true, 한 벌 최대 남 18,953·여 18,469. 체형은 기본형과 세 극값에 같은 fit 및 여성 AlignRig를 적용한 뒤 차감한다.
- 2026-12-14 30 비교 렌더 확인. 남녀 afro 정수리 돌기가 사라지고 윗선이 둥글어졌다. 검정 콧수염은 가는 결이 약하다. 콧수염 최소 간격 피부 0.762mm, 마스크 10.907mm.
- 2026-12-14 체형 추출 모드와 NPZ·거리 자체 검사 코드를 추가했다. 실제 MPFB 추출은 조정자가 실행한다.
- 2026-12-14 8-2 백업과 GLB 비교. 노드·재질·스킨·클립·메시 정의 동일, 변경된 정점 스트림은 beard_mustache__m 및 hair_afro__m/f만. 공유 brow·hair 아틀라스 6장 변경.
- 2026-12-14 전체 검증 및 01~26·30 렌더 종료 코드 0. 의복 0/72, 최대 0.0mm, 부품 교차 0/1,224. 25에서 흰색 포함 4색 확인.
- 2026-12-14 BODY_SELF_TEST_OK. 임시 synthetic.py로 90도 회전·평행이동한 가짜 여성 리그의 neutral 및 변위 3개 검증, GLB 자체 기준 재임포트 거리 남녀 0mm. MPFB 실제 대응값은 미확인.
- 2026-12-14 최종 코드 --verify-only --measure-fit --previous <r8b> --skip-renders 재검증 종료 0 ALL DONE. GLB 18,793,496바이트. 조정자 --export-body-deltas .tmp_r9/body_deltas.npz 실행 후 BODY_TOTAL 및 BODY_DELTAS_OK 확인 필요.

## 9a회차 조정자 확인 (2026-12-14)

- 첫 실행은 19:59 사용량 한도로 보고 없이 멈춤 → 지시서 앞에 이어서 하기 안내를 붙여(zss-checks/ticket_real_people_r9a_resume_astra.md) 20:46 에 다시 돌림. Astra 보고 "결과: 통과".
- 조정자 재검증(`--verify-only --measure-fit --previous people_r8b`): 종료 코드 0, ALL DONE, 뚫림 0/72(max 0.0mm), 부품 교차 1,224, errors 없음, 최악 삼각형 남 18,953 / 여 18,469, GLB 18.79MB(+96KB).
- 30번 렌더: 콧수염은 가운데 두껍고 끝이 가늘어짐, 회색에서 결이 보이나 검정에서는 가는 선에 가까움. afro 정수리 돌기 사라지고 위가 둥글어졌지만 곱슬 부피보다 둥근 버섯 머리에 가까움. (미술 판단은 사용자)
- 조정자가 샌드박스 밖에서 `--export-body-deltas .tmp_r9/body_deltas.npz` 실행: 종료 코드 0, BODY_DELTAS_OK, 남·여 13,380점, 몸 대응 중앙값 0.0006mm(95% 2.5mm, 최대 17mm, 허리·발 부위만 1mm 초과). 로그 zss-checks/people_r9_export.log. `아이코스피어` 는 템플릿 장면 물체이고 GLB 에는 없음(메시 64개, 8-2 와 같음).
- 백업 zss-checks/people_r9a (npz 포함). 다음: 9b(지시서 zss-checks/ticket_real_people_r9b_astra.md).

## 9b회차 (Astra) — 2026-12-14
- 2026-12-14 사용자 “이 npz 는 다시 만들 필요 없다. 그대로 읽어 쓴다”. 9a GLB를 .tmp_r9/r9a.glb로 보존. 가림 구역 분할 뒤 몸 메시 단순화 확인.
- 2026-12-14 몸은 0.2mm 안 직접 대응, 밖은 4점 역제곱 보간으로 GLB에 추가했다. 일반·주름 머리는 같은 스트림을 참조한다.
- 2026-12-14 옷은 T자세에서 팔·몸통과 좌우 다리 검색을 분리하고 동일 위치의 UV 경계를 묶어 변위를 평활화했다.
- 2026-12-14 얼굴 부품과 안경·마스크는 코 중심의 평균 변위를 공통으로 사용한 1차본. 검사와 볼 보정 전.
- 2026-12-14 1차 확장 검사에서 목·사타구니 뚫림을 확인해 목 전환과 안쪽 바짓단을 보정했다. 2차 576건은 1mm 초과 0, 볼과 마스크·머리 교차가 남아 볼 변위를 줄인다. 27번 초안에서 기본형과 근육형 차이가 작아 가슴·어깨와 복부를 보강한다.
- 2026-12-14 4차 검사 576건 1mm 초과 0, 얼굴 부품 3,570건 교차 0. 27·28 확인 후 여성 복부와 어깨 솟음을 줄이고 허리 겹침에 공통 변위 적용. run 0~19·swing 0~16에서 팔뚝–티셔츠 근접 프레임을 검색한다.
- 2026-12-14 몸 분할 뒤 단순화하며 피부를 안으로 밀지 않는 생성 코드 확인. 9a에서 1mm 넘게 어긋난 점의 최근접 기준점 대비 법선 방향 중앙값(mm, 남/여)은 허리 +2.87/+3.41, 발 +1.16/+1.05, 몸통 +0.87/+1.80, 허벅지 +2.59/+3.83, 옷깃 +0.11/+0.08. 일괄 안쪽 이동 근거 없음.
- 2026-12-14 별도 삼각형 방향 검사에서 4차본의 좁은 옷깃·반바지 등 일부 면이 뒤집혀, 동일 위치를 묶고 기준 면적 방향으로 최소 이동 보정하는 단계를 추가했다. 최종 재검사 예정.
- 2026-12-14 01~26·30 재렌더 전체 실행 종료 0 ALL DONE. 9a 기존 GLB 바이너리와 원래 accessor·재질·뼈·클립·얼굴 키 보존 대조. 추가 8클립에서 기본형부터 목과 반바지에 검출, hit은 체형 변경에서만 검출되어 팔꿈치·손목·무릎 변위를 감쇠하고 재검사한다.
- 2026-12-14 hit 5에서 팔뚝의 두 검출점과 티셔츠 가슴 바깥쪽을 직접 추적했다. 남성 바깥 가슴 감쇠 뒤 근육형에서 해당 점을 공유하는 면의 교차가 2→0, 최소 거리 9.85→23.48mm. 기본형의 기존 접촉은 유지. 최종 64메시 원본 스트림 대조와 세 키 끝값·혼합 면 방향 검사 통과.
- 2026-12-14 최종 --verify-only --measure-fit --previous <people_r8b>/people/person_modular.glb --skip-renders 종료 0 ALL DONE(.tmp_r9/checked9b.log). 576건 1mm 초과 0, 얼굴 부품 3,570건 교차 0, 삼각형 최대 남 18,953 여 18,469. 별도 BVH 교차면 정점 법선 투영 최대 팔–몸통 56.655mm(기본 53.884), 허리 29.405, 발목 29.339, 허벅지 0. 겹침은 남음.
- 2026-12-14 추가 8클립 가운데 프레임 1,536건 중 586건에서 1mm 초과 역광선 검출, 최대 21.99mm. 기본 체형 192건 중 72건 검출. hit·pickup 0, 나머지 6개는 기본형부터 검출(.tmp_r9/checked_clips.log). 기본 모양과 가림 표는 유지. 9a 입력과 NPZ는 .tmp_r9에 남긴다.
- 2026-12-14 최종 27~29 네 장 재생성·확인, 전체 45장. 28 행 순서는 run 6, swing 10, run 17, swing 12. 마지막 둘은 통통·근육형 남녀 팔뚝–티셔츠 몸통 최단 프레임. 29는 남·여 각각 반값 3종과 혼합, 노화 3종과 둥근 얼굴+통통. 세 키 극값 배율 1.0에 부위별 보정. 최종 22,829,484바이트. Godot 적용과 미술 승인은 미확인.

## 9b회차 조정자 확인 (2026-12-14)

- Astra 보고 "결과: 통과". 체형 키 `body_thin`, `body_heavy`, `body_muscle` 을 64개 메시 전부에 붙임(배율 1.0 = 매크로 극값, 목·손목·무릎·사타구니·옷 경계는 부분 감쇠). 상의는 팔/몸통 검색 영역 분리, 하의·신발은 좌우 다리 분리, 머리·눈썹·수염은 머리 중심 변위, 안경·마스크는 코 중심 강체.
- 조정자 재검증(`--verify-only --measure-fit --previous people_r8b --skip-renders`): 종료 코드 0, ALL DONE, 체형 확장 몸–옷 0/576(max 0.0mm), 부품 교차 3,570 조합, errors·warnings 없음, 최악 삼각형 남 18,953 / 여 18,469. GLB 의 targetNames 확인: 64개 메시 모두 체형 키 3개, 얼굴 34개는 얼굴·나이 키 5개도 유지.
- GLB 18.79MB → 22.83MB(+4.04MB, 체형 POSITION·NORMAL 변위). sparse 저장으로 줄일 여지.
- Astra 추가 검사(조정자 미재현): 나머지 8개 클립 대표 프레임 1,536건 중 586건에서 옷 겹침 1mm 초과(최대 22mm)인데 기본형부터 192건 중 72건(crawl, crouch_walk, prone, lie, die, walk). 체형 문제가 아니라 원래 있던 문제 — 지금까지 검사는 idle/run/swing 만 봤음.
- 렌더 27~29 조정자 판단(미술 승인은 사용자): 통통은 옆모습 배·허벅지로 분명히 구별. 마름은 차이가 작음. 근육형은 보통과 거의 구별되지 않음(muscle 1.0 매크로는 덩치보다 선명도 위주로 보임).
- 백업 zss-checks/people_r9b.

## 9c회차 사용자 결정 (2026-12-14)
- 9b 보고 뒤 사용자: "1" → 근육형·마름 강화(체형만 바꾸는 짧은 회차). 콧수염·afro·통통은 그대로.
- 조정자 맨몸 비교(zss-checks/people_r9c_explore) 후 끝점 변경: 마름 {weight 0, muscle 0.30}, 근육형 {muscle 1.0, weight 0.70}, 통통 {weight 1.0} 그대로. `.tmp_r9c/body_deltas.npz` 를 샌드박스 밖에서 다시 뽑음(BODY_TOTAL 중앙값 남·여 0.0006mm).
- 지시서: zss-checks/ticket_real_people_r9c_astra.md

## 9c회차

- 2026-12-14 efed1c5 및 9b GLB 보관 확인. 새 NPZ로 9a에서 시험 생성 후 비교·보정·재검증한다.
- 2026-12-14 기존 보정 시험 GLB에서 근육형 팔–몸통 접촉 7/24, 투영 최대 59.135mm. 비교 렌더와 접촉 부위를 확인한다.
- 2026-12-14 시험 렌더에서 남자 옆가슴이 뾰족하고 팔뚝·종아리 변화가 작아 가슴·어깨 보정을 줄이고 T자세 단면 중심으로 옷·피부 둘레를 함께 조절한다.
- 2026-12-14 fit.glb 576건 통과, 64메시 키·9a 스트림 보존·통통 POSITION/NORMAL 동일·끝값과 반값 및 혼합 면 뒤집힘 0. 근육형 팔–몸통 접촉 9b와 같은 8/24. 최종 검증 및 전량 렌더 시작.
- 2026-12-14 최종 GLB SHA256 AF2FB069…51815, 22,829,532바이트(+48). --verify-only --measure-fit 보고 passed=true, 0/576, 0.0mm, 부품 3,570건, 최대 남 18,953 여 18,469. 렌더 진행 중.
- 2026-12-14 27~29·31 확인. 티셔츠에서 팔·다리 굵기와 옆가슴 변화가 보이고 재킷의 어깨 차이는 작다. 28은 run 6, swing 10, run 19, swing 12 순서. 31은 남 정면·측면, 여 정면·측면.
- 2026-12-14 최종 검증·렌더 종료 0, 01~31 PNG 46장 모두 갱신. 9b 대비 JSON +48바이트, BIN 길이 동일. 추가 8클립 대표 프레임 회귀 검사 시작.
- 2026-12-14 추가 검사 hit 5 남 근육 1.0 팔뚝 180번과 티셔츠에서 4건 21.13mm 신규 검출. 안쪽 팔꿈치 둘레 감쇠 후 재검사한다.
- 2026-12-14 팔꿈치 안쪽 근육형 감쇠 후 hit·pickup 전 조합 0, 팔–몸통 7/24 최대 57.154mm. 22,829,540바이트(+56)가 최종본. 9a 스트림과 마름·통통 동일, 뒤집힘 0. 체형을 쓰는 27~29·31을 다시 렌더한다.
- 2026-12-14 추가 596/1536 중 여성 crouch_walk의 상의–허벅지 신규 검출 추적. 고관절 근처의 근육형 감쇠 시험.
- 2026-12-14 여성 고관절을 0.70~0.785m에서 허리띠 변위로 연결하니 crouch_walk 최대 20.40→2.11mm. 마지막 생성·검증 진행.
- 2026-12-14 release.glb SHA256 A49C5B39…8546C 지정 경로 동일, 최종 22,829,524바이트(9b 대비 JSON +40). 추가 588/1536 최대 22.00mm, hit·pickup 0, 9b 로그 대비 새 쌍은 남 마름 lie 손 부위–후드. check3.cjs 64메시·9a 원본·통통 동일·7가지 방향 검사 통과.
- 2026-12-14 최종 verify3.log ALL DONE, 오류·경고 없음, 0/576 최대 0.0mm, 부품 교차 0/3570. body3.log 종료 0, 27~29·31 최종 5장 재생성. 01~26·30은 체형 키 0으로 앞서 재생성한 결과 유지. Godot과 그림 승인 미확인.

## 9c회차 조정자 확인 (2026-12-14)
- Astra 보고 `결과: 통과`. 조정자 재검증(샌드박스 밖, `--verify-only --measure-fit --previous people_r8b --skip-renders`): 종료 코드 0, ALL DONE, 체형 확장 뚫림 576 조합 verts_over_1mm 0, max_poke 0.0mm, 부품 교차 3,570, errors·warnings 없음, passed true. GLB 22,829,524바이트(9b 대비 +40바이트).
- 조정자 눈 판단(승인 아님): 31번에서 9c 근육형은 어깨·팔·허벅지가 9b 보다 분명히 굵고 통통(배)과도 구별됨. 9c 마름은 팔다리가 더 가늘지만 차이는 여전히 중간 정도. 여자 근육형 티셔츠 어깨가 각지게 부풀어 보임. 재킷에서는 마름 차이가 작음.
- 추가 8클립 옷 겹침 588/1,536(최대 22.0mm)은 9b(586)와 같은 기존 문제. 남자 마름 `lie` 자세 손–후드가 새로 검출됨.
- 백업: zss-checks/people_r9c (GLB 폴더, body_deltas.npz).

## 9d회차 사용자 결정 (2026-12-15)
- 체형 그림을 보고 사용자: "서있을 때 너무 구부정한데?"
- 조정자 측정(zss-checks/people_posture): 원본 Breathing Idle 무릎 굽힘 18~28°(rest 4.4°), 머리 추가 숙임 4°. 옮기기는 정확하고, rest 자세의 목이 앞으로 나온 것이 고개 숙임의 주된 이유. main 의 person.glb 도 같은 동작이라 같은 모습.
- 사용자 선택: "동작 보정 (추천)". idle 만, 무릎 5~8°, 발 바닥 고정, 고개 약 10° 들기, 가슴 조금 펴기, 동작 데이터만 변경, 숨 쉬기 유지.
- 지시서: zss-checks/ticket_real_people_r9d_astra.md

## 9d회차
- 2026-12-15 art-real-people efed1c5 확인, 9c 원본을 .tmp_r9d/r9c.glb로 복사. 발 고정에 필요한 골반 이동 방향을 측정한다.
- 2026-12-15 공통 자세 계산과 9c 전용 샘플러 패치, 비교 렌더 32 연결. 무릎 5.2~7.8도, 가슴 4도, 목·머리 각 5도로 첫 검사.
- 2026-12-15 1차 검사 남성 긴 머리–머리 15조건 각 1건 교차. 잘못된 비교 시트 생성을 중단하고 목과 머리의 각도 배분 재측정.
- 2026-12-15 GLB 모든 키는 원본 무릎 최대 37.44도. 골반 좌우 기울기 누적 보정, 수평 이동 20% 유지. 긴 머리 55가지 각도 시험 후 목 9도+머리 1도 선택.
- 2026-12-15 발 방향에 무릎을 맞춘 뒤 final.log passed=true, 부품 교차 0/3570. compare.cjs로 idle 17개 출력 외 모든 바이트와 다른 10클립 1590개 샘플러 동일 확인. 64개 메시 체형 키 일치.
- 2026-12-15 32번 확인. 열은 남 전·후, 여 전·후. 행은 티셔츠 정면·측면, 재킷 정면·측면. 576조합 1mm 초과 0. 별도 접촉 집계 팔–몸통 46/192(9c 44), 허리 185/288, 허벅지 0/144, 발목 80/192(9c 72).
- 2026-12-15 Blender 5.3 --factory-startup --round-posture --measure-fit --previous 8b --previous-body 9b 종료 0 ALL DONE. GLB 22,829,524바이트(9c와 동일), SHA256 3E7C3BD6…D8007.
- 2026-12-15 PNG 47장 갱신·identify 확인. metrics2.log 299키 무릎 좌 5.29~7.73도 우 5.34~7.55도. Hips 0.51~3.18cm 상승(평균 1.72cm). 밑창 최하 10mm 첫 키 대비 6.98mm, 신발 하단 35mm 인접 키 0.624mm, 신발 전체 첫 키 대비 15.87mm. 높이 변화 최대 0.47mm. 원본 FBX 재타기 관절 차 최대 0.00113mm, 패치 재실행 바이트 동일.
- 2026-12-15 모든 idle 키 손 추가 검사에서 여자 통통 1.0 반바지·재킷 등 69건 발견. 팔의 안쪽 움직임 제한과 종아리 비틀림 고정 후 재검사.
- 2026-12-15 손목 폭 제한(중심에서 29.6cm), 정강이 첫 키 회전 기준으로 보정. hand3.log 8체형×남녀×299키×6부위 손 교차 0/28704. 렌더에 쓴 idle 0키 159개 출력 바이트 동일, 다른 클립 동일. 최종 SHA256 8F71B223…859C8C0.
- 2026-12-15 최종 verify.log 종료 0. metrics3.log 신발 전체 수평 최대 6.3824mm, 하단 35mm 수평 2.8291mm(인접 키 0.105mm), 바닥 높이 변화 0.3504mm. rebuild3.log 패치 재실행 바이트 동일, 같은 골격에 FBX idle 재생성 후 관절 위치 차 최대 0.00114mm. 전체 MPFB 빌드·Godot·미술 승인 미확인.

## 9d회차 조정자 확인 (2026-12-15)
- Astra 보고 `결과: 통과`. 조정자 재검증(샌드박스 밖, `--verify-only --measure-fit --previous people_r8b --skip-renders`): 종료 코드 0, ALL DONE, 체형 확장 뚫림 576 조합 max_poke 0.0mm, 부품 교차 3,570, errors·warnings 없음, passed true.
- 조정자 measure.py 로 idle 0프레임 재측정: 무릎 6.4°/5.9°(보정 전 27.0°/23.0°), rest 대비 월드 회전 Spine2 −2.8°, Neck −14.4°, Head −10.1°(보정 전 +1.4°, −1.3°, +4.1°). Astra 보고(무릎 5.3~7.7°, 엉덩이 평균 +1.72cm)와 맞음.
- 조정자 눈 판단(승인 아님): 32번에서 무릎이 펴지고 여자는 얼굴이 앞을 봄. 남자는 아직 시선이 약간 아래, 옆모습에서 어깨가 조금 앞으로 말림.
- 백업: zss-checks/people_r9d.

## 9e회차 사용자 결정 (2026-12-15)
- 9d 보고 뒤 사용자: "2" → 남자 고개와 어깨 조금 더 펴기, 다듬은 뒤 커밋.
- 뼈대·동작이 남녀 공용이라 공용 값으로 남자 시선 수평, 여자 턱 치켜듦 없음을 함께 맞춘다. 안 되면 보고.
- 지시서: zss-checks/ticket_real_people_r9e_astra.md
- 2026-12-15 긴 머리 35조건 탐색 후 목 +3°, 머리 +1°, 쇄골 뒤 4°·아래 3°로 1차 검증 시작.
- 2026-12-15 1차 check.log 남자 긴 머리 체형 7건 교차. 손과 별개로 소매–몸판 접촉이 있어 각도별 위치 확인.
- 2026-12-15 2차 목 +3.5°, 머리 +0.5°, 뒤 4°·아래 1°, 팔 +3°. 눈높이 비교 시트 및 얼굴·쇄골 수치 확인.
- 2026-12-15 2차 긴 머리 4건. 근육형 추가 30조건 확인. 9d 대비 목 +4°, 머리 추가 0°(누적 13°·1°)로 검사.
- 2026-12-15 check3.log passed true. 576조합 0.0mm, 부품 3570 교차 0, 64개 체형 키 일치. 재패치 동일, 원본 FBX 재타기 관절 차 최대 0.00111mm. idle 6개 회전 외 모든 바이트 동일.
- 2026-12-15 metrics3.log 299키 무릎·발·골반 동일. hands3.log 8체형×2×299 손 0/33488, 노출 팔–티셔츠 몸판 0/4784. 소매 자체와 몸판 교차 5534/14352, 가림 전 맨팔–몸통 접촉 4361/4784. 9d와 별도 대조 예정. --verify-only 렌더 시작.
- 2026-12-15 32·33 확인. 33 열 남 9d·9e, 여 9d·9e. 티셔츠·반바지 정면/옆, 재킷·긴바지 정면/옆. 눈높이 1.63m 수평 정투영. 남성 시선이 정면에 가까워지고 여자 턱 들림은 작아 보임(미술 승인 전).
- 2026-12-15 final.log --verify-only --measure-fit 종료 0 ALL DONE, 01~33 재렌더. Blender 5.3 use_nodes 사용 중단 예정 경고 별도.
- 2026-12-15 PNG 48장 갱신·identify 종료 0. GLB SHA256 C525BBA575176D70ADCC42C27E87F8E4FE14A94840266952C955A4C9336417C5. baseline.log 대비 소매–몸판 5972→5534/14352(티 1744→2262 증가, 재킷 2761→2424, 후디 1467→848), 숨긴 몸통–맨팔 4362→4361. 대표 접촉 팔 46→45/192.
- 2026-12-15 얼굴 앞면(두 눈 앞점과 턱 평면) 첫 키 남 -5.83→-1.85°, 여 +11.67→+15.65°. 안구 구면 추정 중심에서 동공 UV 방향 iris2.log 남 -10.55→-6.57°, 여 -1.53→+2.46°. 남녀 약 9° 차, 양쪽 완전 수평 불가. 여성 턱·남성 잔여 하향을 고려해 +4°에서 멈춤. Godot·전체 MPFB·사용자 미술 승인 미확인.

## 9e회차 조정자 확인 (2026-12-15)
- Astra 보고 `결과: 통과`. 조정자 재검증(샌드박스 밖, `--verify-only --measure-fit --previous people_r8b --skip-renders`): 종료 코드 0, ALL DONE, 576 조합 max_poke 0.0mm, 부품 교차 3,570, errors·warnings 없음, passed true. SHA256 c525bba5…17c5 가 Astra 보고와 같음.
- 조정자 measure.py 재측정(idle 0프레임, rest 대비 월드 회전): Neck −18.4°, Head −14.1°(9d −14.4°, −10.1°), 무릎 6.4°/5.9° 그대로.
- Astra 측정 시선(첫 키): 남 −10.6°→−6.6°, 여 −1.5°→+2.5°. 남녀 공용 동작이라 남녀 차이 약 9° 는 남음. 여자 턱을 생각해 목 +4° 에서 멈춤.
- 조정자 눈 판단(승인 아님): 33번(눈높이)에서 남자 얼굴이 앞을 보고, 여자는 턱이 들려 보이지 않음. 차이는 작음.
- 남은 것: 소매–몸판 겹침 합계 5,972→5,534(티셔츠만 1,744→2,262 증가), 노출 피부 뚫림 검사와는 별개.
- 사용자 "2"(다듬은 뒤 커밋)에 따라 check.sh 후 브랜치 커밋. 임시 폴더 .tmp_r9~.tmp_r9e 는 zss-checks/people_tmp_scratch 로 옮김.

## 10회차 사용자 결정 (2026-12-15)
- 사용자 "1번" → 10회차 좀비 텍스처. 선택지 답:
  - 강도 "중간 (추천)": 회색빛으로 창백한 피부, 뿌옇게 흐린 눈, 물린 상처 1~2곳, 입가와 손에 핏자국, 옷에 얼룩과 피. 얼굴은 알아볼 수 있음.
  - 무늬 수 "3가지 (추천)": 상처 위치가 다른 무늬 3종, 게임에서 시드로 하나를 고름.
  - 범위 "텍스처와 렌더만 (추천)": 게임 코드는 '게임 연결' 회차에서.
- 조정자 설계: 피·상처·얼룩은 Godot StandardMaterial3D detail 층(detail_albedo 는 albedo_color 로 곱해지지 않음, Godot 4.7 문서 확인)으로 덧씌우고, 창백한 피부는 피부색 → 좀비 피부색 규칙(JSON)으로, 눈은 흐린 눈 albedo 교체로. 지시서: zss-checks/ticket_real_people_r10_astra.md.

## 10회차 (Astra) — 2026-12-15
- 2026-12-15 기준 63f31fc, 기존 조정자 메모 보존. people 폴더의 원본 이미지 27장 확인. GLB와 cover 포함 수량을 Git과 대조한다.
- 2026-12-15 남녀 일반·노화 머리 피부 UV 접근자 각각 178·146 공유. 티셔츠는 jacket, 반바지는 pants, 신발은 shoes. 몸과 손은 피부 아틀라스에 함께 굽는다.
- 2026-12-15 --round-ten 생성 경로 추가. glTF 기본 자세 표면 좌표로 반점·압흔·얼룩 계산 후 UV 경계 양쪽 선형 필터 오차를 줄인다.
- 2026-12-15 1차 --skip-renders 종료 0. 피부 이음매 12,269쌍, 최대 차이 0.089. 신발 최대 0.194로 경계 보정 반복을 늘려 재검사한다.
- 2026-12-15 시험 렌더 종료 0. 여성 bob02의 실제 슬롯 short 적용, 눈 흐림·턱 피 완화, 아래팔·종아리 표면으로 위치 보정. 목둘레와 티셔츠 뒤 허리 틈은 메시 범위 밖.
- 2026-12-15 SHA256 원시 비교 종료 1. cover.json만 i/lf w/crlf. git cat-file --filters 기준 29/29 및 LF 정규화 일치(종료 0). 커버는 건드리지 않았다.
- 2026-12-15 전체 1차 렌더 종료 0. 38도에서 여성 단발이 눈을 가려 parted로 변경. 손등 압흔 주변 피를 줄이고 둥근 물림 자국을 양쪽 끊긴 호로 조정, 신발 경계 큰 오차 추가 보정.
- 2026-12-15 신발 일부 경계의 보정 후 저장 시 범위 이탈을 막도록 반복마다 RGB·알파를 0~255로 제한. 최종 PNG를 다시 읽어 양쪽 UV의 선형 보간 알파와 JSON을 대조한다.
- 2026-12-15 재렌더 중 GPU_texture_read 25,952,256바이트 할당 실패 후 Blender 종료 -1073741819. 생성과 렌더 분리, 한 번에 그리는 인원 축소로 재시도.
- 2026-12-15 생성과 PNG 재검사 종료 0. 최종 시트는 반 행씩 렌더하고 같은 해상도로 합친다.
- 2026-12-15 원본 GLB 기본 자세에서 공용 UV는 남성 우선, 나머지 여성. 얼굴 |x|<75mm, y 1490~1710mm, z>34mm, 입·턱은 그중 y<1553mm 및 |x|<49mm. 양손 |x|>685mm. 피부 알파>0.3 비율 a/b/c 3.234/2.398/4.245%, 입·턱 외 얼굴 0/0/0.067%. 남녀 상시 노출 부품의 물림 중심 33mm 이내에 모두 알파>0.3 확인.
- 2026-12-15 최종 텍스처 16장 5,295,181바이트. PNG 12장 alpha 0~1, 이음매 76,425쌍/무늬, 최대 차이 피부 0.029291, 전체 0.067166(신발 b). JPG 4장 알파 없음. 원본 UV 분할 모서리의 같은 3D 점을 양쪽에서 bilinear로 읽었다.
- 2026-12-15 최종 .tmp_r10/render.py에서 같은 _zombie_render 호출 종료 0, 34~36 라벨·크기·그림 확인. SHA256 체크아웃 기준 재검사 29/29. 긴소매 b 손등은 전신에서 피와 구분 약함. Godot·시드 선택·전체 옷 색·미술 승인은 미확인.

## 10b회차 사용자 결정 (2026-12-15)
- 조정자가 10회차 렌더에서 약한 곳 4개(눈이 하얗게 빛남, 옷 피가 크고 그물 같은 노이즈, 물린 상처가 동그란 도장, 입가 피가 한쪽 덩어리)를 적고 선택지를 냄. 사용자 "1번" = "다듬은 뒤 커밋 (추천): 위 1~4를 고칩니다. 눈 흐림은 약하게, 옷 피는 양을 줄여 덩어리 얼룩으로, 상처는 불규칙한 모양으로, 입가 피는 입 주변으로 바꿉니다."
- 10회차 결과 백업: zss-checks/people_r10/ (텍스처 16장, JSON, 렌더 34~36). 지시서: zss-checks/ticket_real_people_r10b_astra.md.

## 10b회차 (Astra) — 2026-12-15
- 2026-12-15 기준 63f31fc. 34~36과 백업을 대조하고 10회차 코드로 옷 피 마스크 기준치를 계산한다.
- 2026-12-15 기준 피 면적(유효 UV, a/b/c)은 상의 11.027/11.892/9.673%, 하의 7.333/6.108/3.454%, 신발 5.896/16.353/6.196%. 입술 표면 높이와 깊이를 확인해 양쪽에 배치한다.
- 2026-12-15 눈은 홍채 회백색 16%와 흰자 감광, 입은 양쪽 가장자리와 1~2줄, 물림은 서로 어긋난 치열, 옷은 마른 테두리와 아래로 흐르는 반점으로 변경. 첫 생성과 면적 검사를 진행한다.
- 2026-12-15 1차 생성 종료 0. 입·턱 외 얼굴 a/b/c 모두 0%. 저장 중 해시 읽기 충돌로 생성 종료 후 17개를 다시 읽는다. 37번은 --round-ten-backup 옵션으로 분리한다.
- 2026-12-15 면적 측정 종료 0. 티셔츠 앞판 2.464/6.496/2.670%, 재킷 3.388/4.838/3.345%. 원본 29/29 체크아웃 일치. 2차 생성과 렌더 시작.
- 2026-12-15 2차 생성 결과 텍스처 16장과 JSON 모두 1차 SHA256과 동일. 34~37 렌더 진행 중. 저장된 PNG의 알파·이음매·양쪽 입꼬리를 별도 재검사한다.
- 2026-12-15 35번 저장 중 미리보기 읽기는 실패해 저장 후 다시 확인. 앞판 얼룩의 유사한 두 갈래 흐름과 아래팔의 고리 인상을 줄이기 위해 윤곽·흐름·양쪽 치열 간격을 한 번 더 조정한다.
- 2026-12-15 첫 34~37 렌더 종료 0. 37 전신은 2인 프레임에서 세로가 긴 탓에 정수리와 발끝이 잘림. 카메라 가로 여백을 늘린 뒤 각 칸의 중앙을 자르도록 수정한다.
- 2026-12-15 최종 피 면적 a/b/c(%) 상의 3.077/4.009/2.863, 하의 1.544/0.655/0.711, 신발 2.365/4.131/2.052. 티셔츠 앞판 2.148/4.900/1.851, 재킷 앞판 3.125/3.720/2.180. 앞판은 해당 옷의 유효 UV 중 |x|<205mm, z>0. 최종본 1차 SHA256 17개 기록.
- 2026-12-15 최종 무늬 생성과 34~36 렌더 종료 0. 34 남성 a에서 위아래 치열의 틈 확인. 37 프레임 수정이 반영된 전체 명령으로 재생성 후 독립 검사를 실행한다.
- 2026-12-15 최종본 재생성 SHA256 17/17 일치. 35번에서 남녀·두 벌·정면과 뒤 확인. 긴소매 b 손등은 주변 피와 구분하기 어려움. 흰자는 두 눈 중심 반경 135~255px, 홍채는 44~111px에서 sRGB 가중 밝기와 HSV 채도를 측정한다.
- 2026-12-15 전체 렌더 종료 0, 재검사 첫 실행 종료 1. 10회차 검사에 모든 PNG가 완전 불투명 픽셀을 갖는다는 조건이 있어 실제 알파 최솟값과 최댓값을 따로 기록하고 0~1 범위 및 JSON 대조를 재실행한다.
- 2026-12-15 독립 재검사 종료 0. 16장 4,632,026바이트. PNG 알파 0~255(하의만 최대 248/248/241). 피부·얼굴·손 비율과 UV 76,425쌍/무늬 모두 JSON 일치, 최대 차이 0.038883. 입·턱 외 얼굴 0%, 양쪽 입꼬리 확인. 산 모습→10b 흰자 밝기 151.19→140.69, 채도 13.71→12.45%, 홍채 32.16→53.44, 83.01→56.07%. 37 전신과 얼굴 남녀 T1/T8 비교 확인. Godot 및 미술 승인 미확인.

## 10c회차 사용자 결정 (2026-12-15)
- 10b 커밋(7bea8d3) 뒤 조정자가 남은 점(눈 흐림 약함, 입가 피 대칭 두 줄기, 옷 얼룩 가장자리가 칠한 듯 또렷함)을 적고 "1. 좀비 텍스처 조금 더 다듬기"를 제시. 사용자 "1. 얼룩 여러 군데 다양한 패턴".
- 조정자 해석: 세 가지 모두 고치되 중심은 얼룩 — 한 군데 큰 덩어리 대신 여러 위치에 종류가 다른 얼룩(스민 피·흘러내림·튐·문지름·흙), 무늬 a/b/c 마다 조합이 다르게. 10b 백업: zss-checks/people_r10b/. 지시서: zss-checks/ticket_real_people_r10c_astra.md.

## 10c회차 (Astra) — 2026-12-15
- 2026-12-15 기준 7bea8d3. 34~37과 백업 확인. 기존 메모와 .import 변경을 보존하고 앞판·등·소매·하의·신발의 유효 UV 분포부터 측정한다.
- 2026-12-15 표면 조사·기준 측정 종료 0. 이전 두 회차의 아틀라스 피 면적 18개가 기록과 일치. 덩어리는 흙 합성 전 유효 UV에서 피 알파 ≥0.3, 8방향 연결, 32텍셀 이상으로 센다. 3D 위치는 mm로 지정하고 천결·번짐·마른 테두리를 분리한다.
- 2026-12-15 얼룩 배치 초안. a는 어깨 흐름·소매 튐, b는 옆구리 번짐·무릎 문지름, c는 옷단·등 튐과 앞판의 손자국. 입은 비대칭 한 줄기, 눈은 홍채와 흰자를 따로 조정한다.
- 2026-12-15 첫 면적 계산 종료 0. 10c 티셔츠 앞판 8.031/10.593/5.992%. a 어깨와 b 옆구리의 큰 번짐을 줄였다. 37은 10b 백업과 새 파일로 비교하고 38은 남성 T4 두 벌을 앞뒤·상하로 나눠 렌더한다.
- 2026-12-15 첫 베이크에서 입·턱 제외 얼굴 0/0/0%, UV 최대 차이 0.038883. 36번 남성 T1·4·7·8에서 입가의 한 줄기와 동공 확인. 저장 파일을 다시 읽어 검증할 스크립트를 .tmp_r10c에 준비했다.
- 2026-12-15 34~36·38 초안 검토. 문지름이 평행한 긁힘처럼 보여 압력과 굴곡을 달리하고 b의 옆구리는 짧은 흘림으로 바꾼다. 38 상반신 칸은 재킷 소매 사이 여백을 늘린다. 쓰는 중이던 임시 행 미리보기는 저장 후 다시 확인했다.
- 2026-12-15 첫 전체 렌더 종료 0. 문지름 압력·비대칭 번짐 및 38 칸 너비 수정 후 최종 측정과 재생성을 진행한다. 앞판은 10b와 동일하게 남녀 공용 UV의 각 옷 영역을 쓴다.
- 2026-12-15 최종 면적 검사 종료 0. 상의 a/b/c 피 4.875/5.199/5.519%, 하의 1.993/2.124/2.248%, 신발 2.545/2.572/2.202%. 덩어리 35/38/64, 17/14/20, 36/44/28개. 티셔츠 앞판 7.378/7.997/6.405%, 재킷 7.972/5.581/6.694%. 최종 1차 베이크 시작.
- 2026-12-15 베이크·원본 SHA·독립 검증 종료 0. 원본 29개와 구 37 일치, 백업 16장 확인. 흰자 140.663, 홍채 74.037, 동공 58.457. 동공 채도 16.003%가 두 회차보다 높아 어두운 동공 부분만 막의 청색을 줄인 뒤 해시를 새로 잡는다.
- 2026-12-15 동공 조정 후 최종 베이크·체크아웃 SHA·독립 검증 종료 0. PNG 12장 알파 0~255, JPG 4장 무알파, 16장 4,790,105바이트. 흰자/홍채/동공 밝기 140.663/74.041/58.348 및 채도 10.287/29.403/8.321%. 남녀 T4 얼굴 a/b/c 한 줄기와 양쪽 입꼬리 확인. 두 번째 생성과 렌더 시작.
- 2026-12-15 34~36 최종 시트 확인. T1·4·7·8 정면과 38도, 두 벌 남녀 앞뒤 및 얼굴 확대에서 무늬와 라벨 확인. 38과 37도 저장이 끝나면 다시 본다.
- 2026-12-15 최종 --round-ten --round-ten-backup D:/LAST-HAVEN/zss-checks/people_r10b 및 해시 비교 종료 0. 두 번 생성한 텍스처와 JSON SHA256 17/17 동일. GLB·cover·기존 이미지 27장과 기존 37 일치(cover는 체크아웃 CRLF, 저장소 LF 정규화도 확인). 무늬당 이음매 76,425쌍, 최대 0.038883. 입·턱 외 얼굴 모두 0%. 새 37 남녀 T1/8과 38 남성 T4 두 벌 앞뒤 상하 24칸 확인. 전신에서 b 손등 상처·신발 자국이 약하고 기존 티셔츠 뒤 허리와 목 틈은 남는다. Godot·미술 승인은 미확인.

## 10d회차 사용자 결정 (2026-12-15)
- 10c 결과(커밋 안 함) 뒤 사용자 "2"(조금 더 다듬기). 고른 답:
  - "할퀴 듯한 문지름 — 무늬 b·c의 비스듬한 평행선 문지름을 피 묻은 손으로 문지른 넓고 흐린 자국으로 바꿈."
  - "눈의 붉은 기 — 어두운 피부(tone_8)에서 눈이 붉어 보이는 것을 줄이고, 회백색 막으로만 보이게 함."
  - "피 양 더 많게 — 얼룩 수·면적을 더 늘림(처음 10회차 정도까지)."
- 10c 백업: zss-checks/people_r10c/. 지시서: zss-checks/ticket_real_people_r10d_astra.md.

## 10d회차 (Astra) — 2026-12-15
- 2026-12-15 기준 7bea8d3. 10~10c 지시·메모와 37·38 확인. 10c 원본을 대조하고 눈·문지름·피 면적 순으로 검증한다. 두 37과 .import는 보존한다.
- 2026-12-15 백업 대조 종료 0. 원본 29개와 10b 텍스처 16장, 10c 산출물 17개, 두 37 일치. 10c 측정식을 임시 폴더로 옮겨 같은 영역과 연결 기준으로 재계산한다.
- 2026-12-15 표면·이전 세 회차 면적 재계산 및 남녀 T7·8 눈 시험 렌더 종료 0. 10c 명암을 남긴 회청색 눈에서 동공 확인. 피부와 옷의 문지름을 너비 72~80mm의 하나로 이어진 흔적으로 교체했다.
- 2026-12-15 1차 피 검사 종료 0. 티셔츠 14.258/18.304/14.248%, 재킷 13.669/14.994/14.032%. 신발 5.056/10.713/5.320%라 10회차와 더 가깝게 앞코·발목·뒤축을 조정한다.
- 2026-12-15 두 번째 측정 종료 0. 하의 7.517/6.332/3.526%, 신발 5.477/14.152/6.146%. 하의 a·b 소폭 축소, 신발 a·b 튐 보강 후 첫 베이크 시작.
- 2026-12-15 첫 --round-ten --skip-renders 종료 0. 입·턱 외 얼굴 모두 0%, 피부 전체 3.452/2.691/4.004%. UV 최대 차이는 신발 c 0.052951. 저장된 알파와 눈 영역 재검사 중.
- 2026-12-15 초안 독립 검사 종료 0. 눈 5개 구역에서 R이 G·B보다 높은 픽셀 0개. 손목 c 2.87→23.62%, 신발 b 18.890%로 증가폭이 커 피부 농도와 신발 튐을 줄였다. 수정본 두 번 생성·검사·렌더를 순서대로 시작했다.
- 2026-12-15 수정본 첫 생성·해시·독립 검사 모두 종료 0. 상의·하의·신발 a/b/c 피 면적은 10.426/11.457/10.974%, 7.391/6.252/3.526%, 5.884/15.953/6.146%. 8방향 32텍셀 이상은 64/64/104, 54/35/27, 75/136/85개. PNG 12장 알파 0~255, JPG 4장 무알파, 총 5,263,296바이트.
- 2026-12-15 저장 파일 기준 흰자·홍채·동공 밝기 140.756/74.072/58.264, 채도 5.054/12.807/13.017%. 홍채 밝기의 10c 상관계수 0.995. 얼굴 앞면 알파는 10c와 같고, 목·아래팔·손목은 각 무늬 모두 증가했다.
- 2026-12-15 34~36 확인. 남녀 정면·38도, 앞뒤 두 벌, T1·4·7·8의 눈과 입 확인. b 등과 c 가슴의 줄무늬가 이어진 넓은 문지름으로 보인다. 티셔츠 뒤 허리·목의 원래 메시 틈은 남는다.
- 2026-12-15 전체 렌더와 해시 17/17 종료 0. 38 확대에서 c 긴소매의 흘림 세 줄이 팔을 내릴 때 가로로 돌아가 긁힘처럼 보여 이곳도 문지름으로 교체하고 최종 검사를 다시 한다.
- 2026-12-15 c 소매에 78mm 문지름 적용. 직전 10d와 SHA가 달라진 것은 c 상의 1장. 피 면적 11.578%, 연결 영역 103개로 갱신. 앞판 14.248/14.032% 유지. 최종 16장 5,267,159바이트. 독립 검사 통과.
- 2026-12-15 최종 35 남녀 재킷 c의 소매에서 가로 세 줄이 사라진 것을 확인했다. 34·36 재렌더 미리보기의 소매 수정 전후 픽셀 차이 0.
- 2026-12-15 최종 --round-ten --round-ten-backup D:/LAST-HAVEN/zss-checks/people_r10c 및 SHA·시트 검사 종료 0. 두 회 생성 17/17 동일, 원본 29개·두 37·people 원본 폴더와 샘플 폴더 .import 44개 보존. 이음매 76,425쌍/무늬, 최대 0.052951. 34·35·36·38·39 총 112칸 라벨/명암 검사, 38 c 소매 원본 배율과 39 남녀 T1·8 확인. Godot·전체 조합 및 사용자 그림 승인 미확인.

## 10e회차 사용자 결정 (2026-12-15)
- 10d 결과(커밋 안 함, check.sh 통과 1952/0) 뒤 사용자 "2". 고른 답:
  - "눈 파란빛 없애기 — 홍채가 파란 눈처럼 보이는 것을 없애고, 원래 갈색 홍채가 회색 막 아래 희미하게 비치는 중립 회색으로."
  - "손바닥 자국 또렷하게 — 에어브러시처럼 흐린 동그란 번짐을 손바닥·손가락 모양이 읽히는 문지름 자국으로(가장자리 더 또렷하게)."
  - "신발 피 줄이기 — 무늬 b의 밝은 운동화에 피가 너무 많은 것을 다른 무늬 수준으로."
  - "옷 피 더 어둡게 — 밝은 빨간 피가 많아 보이는 것을 오래된 적갈색 피 비중을 늘려 어둡게."
- 10d 백업: zss-checks/people_r10d/. 지시서: zss-checks/ticket_real_people_r10e_astra.md.

## 10e회차 (Astra) — 2026-12-15
- 2026-12-15 기준 7bea8d3, 지시서 10~10d 및 38·39 확인. 10d 작업본과 백업을 대조하고 원본·양쪽 37·39·.import의 SHA256을 기록한다.
- 2026-12-15 체크아웃 원본 29개, 10b 백업 텍스처 16개, 10d 작업본 17개와 두 37·39 일치. 홍채의 명암은 보존하고 갈색만 약하게 남긴다. 문지름은 손바닥과 네 갈래 접촉면, 피는 작은 튐과 마른 적갈색으로 나눠 조정한다.
- 2026-12-15 표면 및 10·10b·10c·10d 재측정 종료 0. 10d 신발 b 15.953%. 손바닥 72~86mm와 서로 다른 길이의 네 손가락, 작은 튐에 남긴 선홍색, 40번의 별도 눈 확대 카메라를 적용했다.
- 2026-12-15 초안 면적·남녀 T7·8 눈 렌더 종료 0. b 앞판 20.571/17.346%, 신발 7.083%로 상한을 넘어 옷의 쓸린 길이와 운동화 앞코·발목의 범위를 줄였다. 수정본 첫 생성과 저장 파일 검사를 진행한다.
- 2026-12-15 수정본 생성·해시·면적·저장 파일 검증 종료 0. 홍채 23.09°/11.62%, 흰자·동공 채도 0%, 신발 b 6.541%. 앞판 티셔츠 14.416/17.642/14.545%, 재킷 13.738/14.386/14.325%. 10d와 색·얼굴 픽셀 비교 후 재생성 및 렌더한다.
- 2026-12-15 최종 손바닥 폭은 피부 72·76mm, 옷과 신발 74~80mm로 설정했다. 색은 저장된 sRGB 0~255에서 Y=0.2126R+0.7152G+0.0722B, H는 평균 RGB의 HSV 색상각, S는 텍셀별 HSV 채도의 평균으로 측정한다.

### 10e 눈과 피 면적 (2026-12-15)

눈 두 곳의 중심 (721,305)·(298,727)에서 반경 135~255px는 흰자, 44~111px는 홍채, 32px 미만은 동공이다. 무채색은 H를 생략했다.

| 영역 | 회차 | 평균 RGB | H° | S% | Y |
|---|---|---|---:|---:|---:|
| 흰자 | 산 모습 | 161.04 / 149.48 / 139.06 | 28.43 | 13.71 | 151.19 |
| | 10c | 147.23 / 139.57 / 132.14 | 29.56 | 10.29 | 140.66 |
| | 10d | 137.17 / 141.45 / 144.45 | 204.73 | 5.05 | 140.76 |
| | 10e | 140.67 / 140.67 / 140.67 | — | 0 | 140.67 |
| 홍채 | 산 모습 | 72.68 / 22.09 / 12.68 | 9.41 | 83.02 | 32.16 |
| | 10c | 92.80 / 69.31 / 65.65 | 8.09 | 29.40 | 74.04 |
| | 10d | 68.71 / 75.20 / 78.70 | 201.04 | 12.81 | 74.07 |
| | 10e | 78.72 / 73.10 / 69.58 | 23.09 | 11.62 | 74.04 |
| 동공 | 산 모습 | 10.12 / 9.93 / 10.01 | 335.54 | 8.06 | 9.98 |
| | 10c | 55.23 / 59.09 / 60.17 | 193.05 | 8.32 | 58.35 |
| | 10d | 54.10 / 59.10 / 62.20 | 202.94 | 13.02 | 58.26 |
| | 10e | 58.87 / 58.87 / 58.87 | — | 0 | 58.87 |

아래 표의 모든 값은 a/b/c 순이다. 면적은 흙 합성 전 유효 UV에서 피 알파 ≥0.3인 비율이다. 앞판은 해당 옷의 |x|<205mm, z>0인 부분이다.

| 면적 % | 10 | 10c | 10d | 10e |
|---|---|---|---|---|
| 상의 | 11.027/11.892/9.673 | 4.875/5.199/5.519 | 10.426/11.457/11.578 | 10.543/11.310/11.916 |
| 하의 | 7.333/6.108/3.454 | 1.993/2.124/2.248 | 7.391/6.252/3.526 | 7.459/6.315/3.591 |
| 신발 | 5.896/16.353/6.196 | 2.545/2.572/2.202 | 5.884/15.953/6.146 | 5.884/6.541/6.146 |
| 티셔츠 앞판 | 11.151/19.406/8.855 | 7.378/7.997/6.405 | 14.258/18.304/14.248 | 14.416/17.642/14.545 |
| 재킷 앞판 | 12.970/17.454/11.006 | 7.972/5.581/6.694 | 13.669/14.994/14.032 | 13.738/14.386/14.325 |

| 덩어리 수 (8방향 32텍셀 이상) | 10 | 10c | 10d | 10e |
|---|---|---|---|---|
| 상의 | 36/42/37 | 35/38/64 | 64/64/103 | 64/64/104 |
| 하의 | 6/9/5 | 17/14/20 | 54/35/27 | 54/35/28 |
| 신발 | 100/77/101 | 36/44/28 | 75/136/85 | 75/108/85 |

- 2026-12-15 색 검사 종료 0. 세 무늬 모두 얼굴 앞면 RGBA가 10d와 일치했다. 흰자 294,048개·동공 6,410개 중 R이 G와 B보다 큰 픽셀은 0개다. 운동화만 분리한 b는 16.711%에서 6.464%로 줄었다. 10d 백업을 비교 대상으로 두 번째 생성과 렌더를 시작했다.

### 10e 색과 저장 파일 검사 (2026-12-15)

피 마스크에 해당하는 저장 PNG의 RGB를 a/b/c 합산해 픽셀 기준으로 평균했다. 피부는 얼굴 앞면을 제외했다.

| 부위 | 10d RGB | 10e RGB | Y 10d → 10e | S% 10d → 10e |
|---|---|---|---|---|
| 상의 | 89.22 / 25.28 / 18.92 | 64.72 / 25.11 / 18.55 | 38.42 → 33.06 | 77.94 → 70.63 |
| 하의 | 86.14 / 26.88 / 19.79 | 64.05 / 25.78 / 18.99 | 38.97 → 33.42 | 75.91 → 69.43 |
| 신발 | 95.18 / 26.95 / 20.50 | 79.98 / 27.67 / 20.65 | 40.99 → 38.29 | 78.03 → 72.76 |
| 옷과 신발 합계 | 92.31 / 26.50 / 19.98 | 72.06 / 26.48 / 19.66 | 40.02 → 35.68 | 77.71 → 71.46 |
| 피부 | 113.38 / 23.26 / 24.87 | 96.33 / 25.90 / 25.74 | 42.53 → 40.86 | 79.42 → 73.58 |

16장 모두 1024×1024, 5,122,565바이트다. 공통 이름 앞부분은 person_modular_zombie_이다. PNG 12장은 알파 0~255, JPG 4장은 알파가 없다.

| 파일 끝부분 | a 바이트 | b 바이트 | c 바이트 |
|---|---:|---:|---:|
| _skin_albedo.png | 500627 | 475913 | 481830 |
| _skin_normal.jpg | 14472 | 14218 | 15153 |
| _jacket_albedo.png | 366648 | 360320 | 375222 |
| _pants_albedo.png | 306640 | 295996 | 278899 |
| _shoes_albedo.png | 499780 | 531876 | 515573 |
| eye_albedo.jpg (공통) | 89398 | — | — |

| 피부 알파 >0.3 (%) | 전체 | 얼굴 앞면 | 입·턱 | 나머지 얼굴 | 양손 |
|---|---:|---:|---:|---:|---:|
| a | 3.4410 | 3.6674 | 16.4707 | 0 | 49.8525 |
| b | 2.6820 | 2.1717 | 9.7535 | 0 | 41.5194 |
| c | 3.9757 | 4.6051 | 20.6825 | 0 | 54.6413 |

이음매는 같은 3D 점에서 분리된 UV 양쪽의 PNG 알파를 선형 보간해 절대 차이를 구했다. 무늬당 76,425쌍이다.

| 부위 | 쌍 | a 중앙값/최대 | b 중앙값/최대 | c 중앙값/최대 |
|---|---:|---|---|---|
| 피부 | 12269 | .000616/.029291 | .000599/.022084 | .000615/.012645 |
| 상의 | 6757 | .000974/.025177 | .000984/.029543 | .000929/.031204 |
| 하의 | 2088 | .000700/.008442 | .000760/.008007 | .000750/.009185 |
| 신발 | 55311 | .001009/.041192 | .001114/.039961 | .001057/.052951 |

- 2026-12-15 두 번째 베이크 후 첫 렌더에서 nvgpucomp64.dll 접근 위반으로 Blender 종료 -1073741819. 저장물 SHA를 먼저 대조하고 같은 _zombie_render를 별도 프로세스에서 다시 실행한다.
- 2026-12-15 SHA256 17/17 동일, 원본 29개와 두 37·39, .import 44개 일치. 렌더 분리 재시도도 GPU_texture_bind_ex에서 -1073741819. EEVEE의 OpenGL 백엔드로 재시도한다.
- 2026-12-15 OpenGL과 셰이더 컴파일 하위 프로세스 1개로 36번 저장. 남녀 T1·4·7·8 얼굴의 동공과 입술에서 턱으로 이어지는 비대칭 피를 확인했다. 남은 시트도 같은 설정으로 렌더한다.

### 10e 실행 기록 (2026-12-15)

- 2026-12-15 34번에서 남녀 각 4톤의 정면·38도 전신을 확인했다. 다음 검사는 35·38의 옷과 40의 얼굴 및 눈 확대다.
- 2026-12-15 검사 스크립트는 .tmp_r10e에 두었다. Blender 5.3 실행 공통 인자는 --background --factory-startup --python-exit-code 1 --python 이다. inspectgeo.py, areas.py -- old, dark.py, areas.py, verify.py, colors.py 모두 종료 0. Node hash.cjs before/save/compare 각 종료 0.
- 2026-12-15 tools/blender/realpilot_people.py -- --round-ten --skip-renders 종료 0. --round-ten --round-ten-backup D:/LAST-HAVEN/zss-checks/people_r10d 실행은 두 번째 생성 후 첫 렌더에서 종료 -1073741819. .tmp_r10e/rerender.py 첫 실행도 종료 -1073741819. 렌더 재시도 옵션은 --gpu-backend opengl --gpu-compilation-subprocesses 1이다.
- 2026-12-15 35·38에서 두 벌 앞뒤와 무늬 전부 확인. 38 원본 배율에서 c 가슴·아래팔, b 등과 밝은 운동화 확인. 팔과 검은 바지에서는 손가락이 전신 배율에서 약하다. 40의 눈 확대와 120칸 검사를 이어간다.
- 2026-12-15 OpenGL 재렌더와 sheets.cjs 종료 0. 34~36·38·40 총 120칸의 크기·라벨·명암 확인. 종료 시 Unable to delete file 한 줄이 있어 파일을 다시 대조한다. 렌더 실패와 분리해 임시 복제한 입력으로 --skip-renders도 한 번 더 검증한다.
- 2026-12-15 임시 입력 --out .tmp_r10e/repeat/person_modular.glb 로 재생성 종료 0. 생성 전용 두 번과 렌더 전 베이크 한 번 모두 SHA256 17/17 일치. 최종 hash.cjs compare 종료 0. GLB·커버·원본 27장, 두 37과 39, .import 44개 보존. 40 남녀 T1·8의 10d/10e 전신·얼굴·눈 24칸 확인. Godot·전체 옷 색 조합과 사용자 미술 승인은 미확인. 기존 목과 티셔츠 뒤 허리 틈은 그대로다.

## 10e회차 조정자 확인과 커밋 (2026-12-15)
- 조정자가 `--round-ten --skip-renders` 를 다시 돌려 텍스처 16장·JSON 이 Astra 결과와 바이트 동일함을 확인. GLB SHA256 그대로(c525bba5…).
- check.sh 첫 실행은 Godot 메모리 할당 실패("mem is null") 뒤 Segmentation fault(부산 건물 테스트 realpilot_env.gd, 이번 변경과 무관, 다른 Unity 가 약 3.7GB 사용 중). 같은 상태로 다시 돌려 종료 코드 0, 1952/0, resources still in use 0, mem null 0.
- 사용자 "1"(이대로 커밋). 그림 승인은 아직 아님.

## 게임 연결 계획 (2026-12-15)
- 사용자 "게임 연결 계획 세워줘". 조정자가 조사(게임 코드는 person_modular 를 아직 안 씀, hair_style 목록이 모델과 다름, ZombieState 에 외형 없음, PROTOCOL_VERSION 28) 후 계획 제시. 사용자 선택지 답:
  - 적용 범위 "실사 모드에서만 (추천)": realpilot 설정일 때만 새 모델. 기본 Style A 는 그대로. 외형 데이터와 좀비 외형 상속은 양쪽 모두.
  - 일반 좀비 "무작위 사람 외형 (추천)": 좀비 id 로 외형을 고정 생성하고 좀비 텍스처를 입힘.
  - 좀비 동작 "그림 회차로 먼저 추가 (추천)": 기존 실사 좀비 Mixamo 동작을 새 모델 뼈대에 옮김.
  - 생성 화면 "넣기 (추천)": 3D 미리보기(돌려 보기 포함).
- 순서(조정자 제안, 브랜치 people-game-link 를 art-real-people 위에): 0 좀비 동작(그림) → 1 외형 데이터 확장·마이그레이션·NPC 13명 → 2 새 모델 그리기(부품·셰이프 키·_tint+skin_aged·body_headaged) → 3 생성 화면+3D 미리보기 → 4 좀비 외형 상속(ZombieState 원래 외형+무늬, 좀비 행에 외형, PROTOCOL 29, 이름·player_id 는 안 보냄) → 5 문서(ADR-009 "외모는 보인다, 이름은 숨긴다", docs/09 §14.20·§17.12, docs/14, docs/11, docs/15 새 PROVISIONAL) → 6 화면 캡처·좀비 여러 마리 FPS 측정·죽음→좀비 확인.
- 기본값 제안(반대 없으면 따름): 체형 6단계 → 셰이프 키(slim thin1, lean thin.5, average 0, athletic muscle1, sturdy heavy.5+muscle.5, heavy heavy1), 키 ±5%, 머리 id 이전(bob→long, medium→parted, ponytail·bun→long, curly→afro, bald→buzz).
- 위험: 모델 22.8MB·메시 64개·LOD 없음 → 좀비 많을 때 성능(측정 필요). 머리 id 변경으로 기존 저장 외형이 조금 바뀜.

## 11회차 (Astra) — 2026-12-15
- 2026-12-15 사용자 "외형이랑 외모도 다양하게, 그 캐릭터가 죽으면 그 얼굴 그대로 좀비가 될 예정이야", 게임 연결 계획에 "그렇게 해". 16d3597 확인, 게임 연결 계획 보존. .tmp_r11/r10.glb 복사본 SHA256 C525BBA5…17C5. 기존 zombie.glb 9개 시간축을 대조 기준으로 쓴다.
- 2026-12-15 .tmp_r11/floor.py 종료 0. 원본 FBX를 공유 뼈대에 그대로 옮기면 통통형 의상 최하점 die −159.78, lie −167.11, crawl −138.30mm. 한 자세의 고정 lift로는 기기 도중 몸이 뜨므로 프레임별로 남녀·체형의 최저점을 계산한다. 달리기 공중 구간은 유지한다.
- 2026-12-15 --add-zombie-clips .tmp_r11/r10.glb --mixamo <downloads>/mixamo --measure-fit --skip-renders 종료 0, 576건 최대 0mm, 부품 3570건 통과. compare.cjs 초안은 고정 채널 2키와 step=2 사이 보간 차이로 종료 1. 원본 BIN 22,144,496바이트·사람 1749샘플러·정의 보존, 구 좀비 대비 시간축 차 0, 공격 11키 0.366666675초. 골반 수평 차(키 비율 반영) 최대 0.297mm, die·lie <0.001mm.
- 2026-12-15 기존 역광선 검사는 기본 24fps 유지, 새 동작 검사는 GLB 30fps에 맞춰 실행. 공격 0·11·22프레임에서 1mm 초과 156·32·4건/각 192. 피부–옷 역광선과 손·팔의 삼각형 교차를 분리해 기록한다.
- 2026-12-15 .tmp_r11/rays.py 종료 0. 41·42 첫 렌더 종료 0. 42 오른쪽 라벨이 잘리고 누운 자세에서 몸통 최하점과 발에 큰 높이 차가 보여 수정한다.
- 2026-12-15 build2.log 종료 0. 무릎·위팔에서 신발·손까지 각도를 제한해 바닥 쪽으로 회전. lie 최저점 0.50~0.81mm, crawl 0.50~15.14mm(두 신발과 의상 전체 중 최저). bite 104에서 손–머리 6/6 교차 확인. 어깨에서 양팔을 벌려 재검사한다.
- 2026-12-15 .tmp_r11/spread.py 종료 0. 어깨선 기준 최대 4°, 물기 중 손목–머리 33→23cm에서 최대 14° 추가. 물기 104 손–머리 6→0/6. 팔–몸통 판정에서 연결된 어깨를 빼도록 옷과 같은 |x|<162mm 몸통 범위 적용.
- 2026-12-15 finalbuild.log 종료 0 ALL DONE. 최종 GLB 23,577,900바이트 SHA256 EA7737BEDB184EBAE7FEDC4CF7C8B35DA5EFE0D88EF173A503825698EEFF5694. node .tmp_r11/compare.cjs 종료 0. 64메시·스킨 1·재질 9·셰이프 키·텍스처 정의와 BIN 앞부분, 사람 클립 11개 정의와 샘플러 모두 동일. 좀비는 52회전+골반 위치만 추가. 9클립 구버전과 시간축 최대 차 0초, 공격 전체 관절의 바인드 자세 대비 월드 회전 차 최대 0.000135°. die·lie 수평 이동 50%, lie는 FBX 1 기준 101 고정.

### 11회차 길이와 수직 보정 (30fps, 길이는 끝 프레임, 0부터 포함한 키 수는 길이+1)

| 사람 | 길이 | 좀비 | 길이 | 골반 보정 최솟값~최댓값(mm) |
|---|---:|---|---:|---:|
|idle|298|zombie_idle|130|2.095~3.205|
|walk|37|zombie_walk|121|4.275~14.400|
|run|24|zombie_run|24|0~14.744|
|swing|21|zombie_attack|22|−2.571~10.231|
|hit|13|zombie_hit|18|−21.343~1.180|
|die|54|zombie_die|80|−4.823~160.282|
|lie|1|zombie_lie|1|167.877|
|prone|1|zombie_bite|208|−12.704~32.661|
|crawl|70|zombie_crawl|154|28.405~138.801|
|crouch_walk|34| | | |
|pickup|103| | | |

- 2026-12-15 바닥 여유 0.5mm. die 67~79에서 lie 자세 보정을 서서히 적용(정강이 24°, 위팔 28° 이내), crawl 각 16° 이내. 팔 벌림은 idle·crawl·bite 최대 4°, die 0~20에 4→0°, bite 얼굴 주변 최대 14° 추가. 원본 ZOMBIE_CLIPS·retarget 그대로.
- 2026-12-15 --zombie-samples 종료 0. 41(3200×3290)은 남녀 티셔츠·반바지·운동화 및 재킷·긴바지·부츠, 42(2400×2050)는 구 좀비·새 남·새 여 순. 무늬 a, zombie.json tone_4, 10회차 detail. 라벨과 그림 확인, magick identify 종료 0. use_nodes 사용 중단 예정 경고, GPU 오류 없음. 기본 백엔드 사용.
- 2026-12-15 최종 GLB 재입력 767개 정수 키와 lie 0.5를 남녀 보통·근육 1·통통 1에서 측정(4,608행). 모든 대상에서 점검한 바닥 최저점은 0.50mm(반올림). 손–몸·옷 교차 0. 팔은 lie 남 근육·통통의 숨겨진 몸통 6건, crawl 남 통통의 티셔츠 2건 남음. 중간+끝 등 같은 자세도 각각 센다.

### 11회차 좀비 측정 기준

- 몸과 옷은 별도 두 방식으로 측정. 역광선은 9c의 run_penetration_check 그대로 1mm 초과·22mm 이내, 법선 내적 >0.35. 키당 2성별×8체형×상의 3×하의 2×신발 2=192조합에서 한 정점이라도 해당하는 조합 수. 9c의 사람 추가 8클립 중간 588/1,536은 과거 기록이며 자세와 표본이 다름.
- 삼각형 교차는 키당 남녀×3체형=6가지 중 한 쌍이라도 BVH 교차한 경우의 수. 손은 기본 자세 |x|>685mm, 팔은 body_forearm |x|>219mm. 몸은 머리·몸통(중앙 |x|<162mm)·허리·허벅지·정강이로 가림 전 측정. 손–옷은 두 상의·두 하의, 팔–옷은 노출 팔과 티셔츠 중앙·반바지. 옷끼리는 티셔츠–반바지와 재킷–긴바지 전체 표면, 의도한 허리 겹침 포함. 교차 자체가 화면의 피부 노출을 뜻하지는 않는다.
- 바닥은 신발(부츠·운동화 전체), 몸(신발이 가린 맨발·중복 노화 머리 제외), 의상까지 포함한 최저점. 체형별 최저점이 다른 이유는 같은 뼈대에서 가장 두꺼운 조합을 기준으로 높이를 잡았기 때문. 달리기 비행 구간 유지.
- 미끄러짐은 인접 키 양쪽 모두 지면 30mm 이내인 동일 신발 정점의 제자리 수평 이동 최대(mm). 별도 추정치는 10mm 이내 정점만, 이동 클립은 FBX에서 측정한 보폭 속도(walk 0.40, run 2.58, crawl 0.16m/s)를 전진 방향으로 더한 최댓값. 발을 끄는 동작도 포함하며 실제 게임 이동·재생 배속 미반영. 접지 정점이 없으면 —.

### 11회차 대표 키별 교차 수와 높이(mm)

미끄러짐은 직전 키부터, 첫 키만 다음 키까지. 바닥 범위는 여섯 경우별 최저점의 최솟값–최댓값. 손 열은 몸과 옷을 합침. 마지막 열은 192조합 중 초과 수와 최대 깊이.

| 좀비 | 키 | 손 | 팔–몸 | 팔–옷 | 티–반바지 | 재킷–긴바지 | 신발 최저 | 몸 최저 | 바닥 범위 | 제자리/전진 추정 | 역광선 수/깊이 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
|idle|0|0|0|0|6|0|0.50|72.13|0.50–2.77|0.19/0.19|0/0.0|
|idle|65|0|0|0|6|0|0.50|71.89|0.50–2.85|0.81/0.81|0/0.0|
|idle|130|0|0|0|6|0|0.50|72.13|0.50–2.77|0.13/0.13|0/0.0|
|walk|0|0|0|0|6|0|0.50|79.44|0.50–4.89|42.25/6.04|64/21.95|
|walk|60|0|0|0|6|0|0.50|71.97|0.50–1.13|13.50/2.13|32/21.8|
|walk|121|0|0|0|6|0|0.50|79.44|0.50–4.89|55.90/3.06|64/21.95|
|run|0|0|0|0|6|1|0.50|94.56|0.50–2.55|105.93/19.95|0/0.0|
|run|12|0|0|0|6|2|0.50|68.23|0.50–2.11|107.34/21.41|48/1.98|
|run|24|0|0|0|6|1|0.50|94.57|0.50–2.53|106.97/20.82|0/0.0|
|attack|0|0|0|0|6|0|0.50|82.18|0.50–3.43|8.59/8.06|156/21.96|
|attack|11|0|0|0|6|2|0.50|74.38|0.50–1.09|7.80/5.45|32/1.39|
|attack|22|0|0|0|6|0|0.50|79.42|0.50–3.75|3.06/3.06|4/16.7|
|hit|0|0|0|0|6|0|0.50|67.78|0.50–3.52|17.11/10.82|0/0.0|
|hit|9|0|0|0|6|0|0.50|70.44|0.50–2.93|50.64/47.49|0/0.0|
|hit|18|0|0|0|6|2|0.50|70.25|0.50–4.38|18.39/17.69|144/21.23|
|die|0|0|0|0|6|0|0.50|71.94|0.50–2.80|2.83/2.83|0/0.0|
|die|40|0|0|0|6|0|40.17|15.28|0.50–15.39|—/—|192/21.97|
|die|80|0|0|0|6|6|0.50|1.01|0.50–1.02|7.53/6.27|4/5.8|
|lie|0|0|2|0|6|6|0.50|0.79|0.50–0.81|0.00/0.00|0/0.0|
|lie|0.5|0|2|0|6|6|0.50|0.79|0.50–0.81|0.00/0.00|0/0.0|
|lie|1|0|2|0|6|6|0.50|0.79|0.50–0.81|0.00/0.00|0/0.0|
|crawl|0|0|0|1|6|0|0.50|15.57|0.50–7.11|4.04/7.32|36/11.64|
|crawl|77|0|0|0|6|0|0.50|0.55|0.50–1.36|7.24/12.48|32/21.89|
|crawl|154|0|0|1|6|0|0.50|15.57|0.50–7.11|6.06/6.60|36/11.64|
|bite|0|0|0|0|6|0|0.50|72.04|0.50–2.78|0.91/0.85|0/0.0|
|bite|104|0|0|0|6|6|14.94|8.08|0.50–18.46|1.29/—|24/21.25|
|bite|208|0|0|0|6|0|0.50|72.04|0.50–2.78|0.37/0.37|0/0.0|

- 2026-12-15 중간 키 360/1,728, 세 시점 합계 868/5,184, 최대 21.97mm. 각 시점의 지면 높이와 미끄러짐은 위 표 기준.

### 11회차 전체 키의 성별·체형별 바닥 최저점 범위 / 제자리 미끄러짐 최대(mm)

| 좀비 | 남 보통 | 여 보통 | 남 근육 | 여 근육 | 남 통통 | 여 통통 |
|---|---:|---:|---:|---:|---:|---:|
|idle|0.50–0.50/1.04|2.76–2.96/1.03|0.51–0.52/1.04|2.67–2.88/1.03|0.51–0.52/1.04|2.67–2.88/1.03|
|walk|0.50–1.78/79.59|0.51–4.93/79.74|0.50–1.79/79.59|0.50–4.86/79.75|0.50–1.79/79.59|0.50–4.86/79.75|
|run|0.50–48.70/163.36|0.85–59.30/161.66|0.50–48.71/163.36|0.71–59.29/161.70|0.50–48.71/163.36|0.71–59.28/161.70|
|attack|0.50–0.50/20.52|1.09–3.97/22.15|0.50–0.52/20.50|1.07–3.94/22.24|0.50–0.52/20.50|1.07–3.94/22.24|
|hit|0.50–1.53/80.37|0.55–4.38/79.73|0.50–1.53/80.37|0.50–4.36/79.72|0.50–1.53/80.37|0.50–4.36/79.72|
|die|0.50–52.25/25.00|0.71–45.81/25.18|0.50–51.43/25.00|0.50–48.87/25.23|0.50–12.91/25.00|0.50–22.66/25.23|
|lie|0.79–0.79/0.00|0.81–0.81/0.00|0.75–0.75/0.00|0.50–0.50/0.00|0.75–0.75/0.00|0.50–0.50/0.00|
|crawl|0.51–3.57/46.48|0.56–14.39/46.36|0.50–0.76/46.47|0.50–14.39/46.38|0.50–3.53/46.47|0.50–14.39/46.38|
|bite|0.50–6.73/81.18|0.50–18.78/79.33|0.50–1.65/81.19|0.50–18.48/79.32|0.50–4.16/81.19|0.50–18.02/79.32|

### 11회차 재현 및 남은 점

- 2026-12-15 Blender 5.3.0, TEMP·TMP는 .tmp_r11. 아래 네 명령은 순차 실행, 각각 종료 0. 입력 GLB와 같은 폴더에 원본 외부 이미지도 복사해 사용. 기존 검사는 verify.log의 passed true, errors·warnings 없음. 몸–옷 1mm 초과 0/576, 최대 0.0mm. 부품 3,570건 교차 0. 남 11,771~18,953, 여 12,348~18,469삼각형(상한 18,978). 64개 모두 body_thin·body_heavy·body_muscle 유지, 그중 34개는 face_round·face_long·face_square·age_middle·age_old도 유지.
```text
blender --background --factory-startup --python-exit-code 1 --python tools/blender/realpilot_people.py -- --add-zombie-clips .tmp_r11/r10.glb --mixamo <downloads>/mixamo --measure-fit --skip-renders
blender --background --factory-startup --python-exit-code 1 --python tools/blender/realpilot_people.py -- --zombie-samples
blender --background --factory-startup --python-exit-code 1 --python tools/blender/realpilot_people.py -- --measure-zombie-clips
blender --background --factory-startup --python-exit-code 1 --python tools/blender/realpilot_people.py -- --verify-only --measure-fit --skip-renders
```
- 2026-12-15 finalmeasure.log·node .tmp_r11/tables.cjs(종료 0)에서 표 작성. 추가 진단은 합격 기준과 별도. die 40에서 특히 머리·목 부품과 상의 겹침이 많고, 허리와 티셔츠의 의도한 겹침도 남음. die 중간에 보통 남성의 최저점이 최대 52.25mm까지 올라감. lie 머리가 들려 보이고 기기 자세에서 팔과 몸통 사이 간격이 좁다. 실제 이동 중 미끄러짐, 모든 중간 시각의 뚫림, Godot·게임 연결·미술 승인은 미확인. 다음에는 게임에서 속도와 접지, 쓰러짐→눕기 전환을 먼저 확인.

## 11회차 조정자 확인과 커밋 (2026-12-16)
- 조정자가 `--verify-only --measure-fit` 다시 돌림: 종료 코드 0, verts_over_1mm 0, errors/warnings 없음, ALL DONE. 애니메이션 20개(사람 11 + zombie_ 9). 입력 GLB 의 BIN 전체가 새 BIN 앞부분과 같고, 메시·스킨·재질·기존 애니메이션 11개 정의와 샘플러 접근자가 모두 같음(node 로 직접 비교).
- 렌더 41·42 확인: 9개 동작이 기존 zombie.glb 와 같은 동작으로 움직임. 남은 것(Astra 측정): 좀비 대표 키 옷 겹침 868/5,184(최대 22mm), walk·hit·bite 발 미끄러짐 최대 약 80mm(실제 재생 속도에서 게임 연결 때 확인).
- check.sh 첫 실행 1951/1 — npc_health_net_test 접속 테스트에서 클라이언트 join 이 null(이번 변경과 무관, 게임 코드는 이 GLB 를 읽지 않음). 그 파일만 다시 4/0, 전체 다시 1952/0, resources still in use 0.
