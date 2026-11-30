# 그림체 A 마당과 진입로

브랜치 `art-yards`, 기준 `3236d92`. 결정 기록 2026-11-30.

> 맵 크기도 엄청 크게 집도 엄청 모양 다양하게, 트레일러 집도 있고 여러 종류로 빌라촌, 주택촌 다양하게
>
> 계속 작업해 속도 높이면 좋고
>
> 다른 작업 계속

주택촌·빌라촌·트레일러 파크와 중심가·공업 구역의 생성 건물에 마당을 표시한다. 건물 ID와 셀로 모델 조합과 위치를 반복해서 같은 값으로 정한다. 생성 계획의 실제 발자국과 문, 지형의 도로·자갈 통로·물·다리·나무 타일을 사용한다. 자른 발자국의 빈 공간에는 잔디를 놓을 수 있다. 평평한 포장과 잔디는 문턱까지 이어질 수 있고, 울타리와 소품은 폭 2.1m 이상인 출입 통로와 외벽 앞 0.65m를 비운다. 공간이 빠듯한 곳은 안전하게 들어가는 장식만 놓는다.

시야 반경 1셀 안에서 기존 건물 상세 배치와 함께 셀과 모델별로 묶어 그린다. `yard_pieces_per_cell` 기본값은 144이며 0으로 끌 수 있다. 주택촌의 한 셀에서는 남은 예산을 집 사이에 나눠 뒷순서 집에도 진입로와 우편함을 우선 배치한다. 누락된 모델은 건너뛴다. 세 울타리 모델은 0.606~0.820m 높이다. 플레이어는 화면 장식인 울타리와 담장을 지나갈 수 있다.

## 모델 및 견본

Blender 5.3의 절차 모델 17개, 2,672삼각형, GLB 전체 229,936바이트. 한 모델은 1단위가 1m인 단일 메시와 정점 색 재질을 사용한다. 나무·블록·철망 패널의 길이는 2m, 잔디와 진입로 틀의 폭과 길이는 1m다.

| 분류 | 개수 | 모델 키 |
| --- | ---: | --- |
| 울타리와 담장 | 3 | `wood_fence`, `block_wall`, `chain_fence` |
| 지면과 진입로 | 3 | `lawn`, `gravel_drive`, `concrete_drive` |
| 주택촌 소품 | 3 | `mailbox`, `shrub`, `small_tree` |
| 빌라 소품 | 3 | `flowerbed`, `bike_rack`, `trash_bin` |
| 트레일러 소품 | 3 | `clothesline`, `plastic_chair`, `gas_cylinder` |
| 중심가·공업 소품 | 2 | `cargo_container`, `pallet_stack` |

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup --python-exit-code 1 --python tools/blender/assets_style_a_yards.py -- --out assets/models/style_a/yards
```

| 1600×900 견본 | 직접 확인한 화면 |
| --- | --- |
| `art/samples/assets_style_a/yards_overview_housing.png` | 서로 다른 지붕의 두 집, 낮은 나무 울타리에 열린 입구, 우편함, 잔디와 두 종류의 진입로 |
| `art/samples/assets_style_a/yards_overview_villa.png` | 여러 문 앞에 따로 열린 담장과 콘크리트 진입로, 벽돌 외장 앞 화단, 거치대와 쓰레기통 |
| `art/samples/assets_style_a/yards_overview_trailer.png` | 낮은 철망, 좁은 트레일러 계단 옆 의자와 가스통, 빨랫줄 아래 빈 마당 |
| `art/samples/assets_style_a/yards_gameplay_housing.png` | 시드 777의 주택 셀 (16, -3). 게임 창에서 처마 아래 창 앞 여백, 포장된 진입로, 우편함과 열린 나무 울타리 사이에 선 플레이어를 확인했다. |

## 검사와 측정

- Godot 4.7.2 헤드리스 import의 종료 코드는 0이었다. Windows 인증서 저장소 읽기 메시지가 있었으며 검증 사본의 실행에는 로컬 Git CA 번들을 지정했다. `tools/run_tests.sh --files=decor,visual,presentation,project_scripts_compile`는 12개 파일에서 119개를 통과했다. 테스트 로그에 스크립트 오류와 `resources still in use`가 없었다.
- 시드 777의 주택 9채 셀 (20, -3)을 메시 캐시를 채운 상태에서 다시 준비했다. 각 설정의 첫 시도를 제외한 7회 중앙값이며, 시간은 지붕과 기존 장식 준비를 포함한다.

| 셀당 상한 | 조각 / 마당 MultiMesh | 셀 준비 CPU 중앙값 | 가장 긴 갱신 |
| ---: | ---: | ---: | ---: |
| 0 | 0 / 0 | 13.400ms | 3.878ms |
| 96 | 96 / 7 | 13.800ms | 4.051ms |
| 144 | 144 / 7 | 15.942ms | 4.305ms |
| 256 | 213 / 7 | 16.435ms | 4.673ms |

144는 96보다 패널과 마당 조각을 48개 더 표시하면서 배치 7개를 유지했고, 장식을 끈 경우와의 셀 준비 차이는 2.542ms였다. 256으로 올리면 이 셀에 조각 69개가 추가되므로 144를 기본으로 골랐다. 반경 3셀을 그린 별도 실행에서 시드 777의 (23, -2) 주변 49셀 준비는 75회 갱신, 총 218.406ms, 갱신당 최대 5.735ms였다. 그 실행의 근거리 마당은 16조각과 6개 배치였다.

- Windows Vulkan Forward+의 RTX 2060에서 `tools/capture_view.gd`의 검증 사본을 사용했다. 연결한 주택촌 장면을 고정한 뒤 마당 배치의 표시 여부만 바꿔 각각 60프레임을 쟀다. 셀 주변의 마당은 347조각과 20개 배치였고, 표시 패스 드로 콜은 184 → 204회, 뷰포트 GPU 중앙값은 1.000 → 1.374ms였다. 이 값은 1600×900의 한 장면에서 잰 수치다.

전체 `tools/check.sh`와 여러 기기에서 이동하며 재는 GPU 프레임 비용은 확인 전이다. 조정자가 전체 검사를 실행하고 게임 화면을 다시 확인한다.
