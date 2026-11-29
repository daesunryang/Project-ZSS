# 그림체 A 주거 구역

## 2026-11-30

> "맵 크기도 엄청 크게 집도 엄청 모양 다양하게, 트레일러 집도 있고 여러 종류로 빌라촌, 주택촌 다양하게"
>
> "게임의 건물, npc, 등등 에셋들을 블렌더로 만들어줄래m"
>
> "A스타일로 가자"
>
> "고칠 점은 없고 모든 모델들 다 작업해"

`art-housing`의 기준은 F-35를 병합한 `5c54693`이다. 바깥 도면의 타일 발자국을 그대로 사용한다. 박공 이음새는 건물의 긴 축과 처마를 공유하고, 잘라낸 곳 및 이음새에서는 처마를 돌출시키지 않는다. 빌라 난간은 옥상 둘레에만 두어 옥상 판 사이가 막히지 않는다.

빌라·듀플렉스는 바깥문이 연결된 각 세대에, 아파트는 복도를 경계로 나눈 각 세대에 가구를 배치한다. 벽과 보관함의 접근 경로를 확인한 뒤 가구를 놓으므로 공간이 부족한 방에서는 일부 소품이 생략될 수 있다. 정비소 셔터는 기존 벽을 꾸미는 외형이다. 차량과 창 모듈도 장식이다.

건물 ID로 외장 및 지붕의 색조 세 가지 중 하나를 선택한다. 트레일러 파크의 자갈 띠는 첫 트레일러의 긴 변과 직각이며, 트레일러가 배정된 블록에서 그 방향을 얻는다. 지붕은 기본 반경 3셀, 외장·바닥·가구는 반경 1셀에서 셀·모델별 MultiMesh로 그린다. 전용 지붕을 읽지 못하면 기존 박공·평지붕을 사용한다. 전용 외장이 빠지면 기존 벽이 보이고, 전용 실내 모델이 빠지면 기존 가구나 비어 있는 공간으로 표시한다.

## 모델 및 재생성

Blender 5.3.0에서 1 단위 = 1m로 생성한다. 지붕의 바닥 면과 외장·난간의 폭은 1m 기준이다. 하나의 GLB는 하나의 메시와 정점 색 재질을 쓴다. 스크립트는 기존 A스타일의 메시와 조명 헬퍼를 사용해 형상을 생성한다.

| 분류 | 개수 | 모델 이름 |
| --- | ---: | --- |
| 지붕 | 4 | `roof_trailer`, `roof_villa`, `roof_apartment`, `villa_parapet` |
| 외장과 창 | 12 | `house_siding`, `villa_brick`, `apartment_panel`, `trailer_metal`, `cabin_logs`, `workshop_metal` 및 각 `_window` |
| 외부 소품 | 3 | `trailer_running_gear`, `trailer_step`, `repair_roller_door` |
| 내부 소품 | 7 | `trailer_bed`, `trailer_kitchen`, `trailer_table`, `cabin_stove`, `workbench`, `tool_rack`, `repair_car` |

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup --python-exit-code 1 --python tools/blender/assets_style_a_housing.py -- --out assets/models/style_a/buildings
```

Blender 견본은 위 스크립트가 만드는 시연용 배치이며 1600×900이다.

| 파일 | 직접 확인한 내용 |
| --- | --- |
| `art/samples/assets_style_a/housing_overview_trailer_park.png` | 낮은 지붕, 얇은 금속 줄무늬, 바퀴 가림과 계단, 자갈길과 절개한 좁은 실내 |
| `art/samples/assets_style_a/housing_overview_villa_and_footprints.png` | 벽돌 빌라의 세대 출입구와 옥상 난간, 아파트의 평지붕과 설비, L·U 주택의 열린 마당과 박공 |
| `art/samples/assets_style_a/housing_overview_cabin_and_shops.png` | 통나무 외장과 난로, 작업대와 공구 선반, 정비소 셔터와 소형차 |

## 확인 결과

- Blender 5.3.0으로 GLB 26개를 내보내고 다시 읽었다. 전체 2,814삼각형, 242,572바이트이며 각 모델에서 메시 한 개, 재질 한 개, 평평한 면 법선과 정점 색을 확인했다. 크기와 파일 바이트 수는 생성 스크립트의 `[verify]` 줄에 출력한다.
- Godot 4.7.2 헤드리스 import는 종료 코드 0을 반환했다. Windows 인증서 저장소 읽기 오류가 발생해 테스트용 사본에는 로컬 Git CA 번들을 지정했다. `tools/run_tests.sh --files=decor,visual,presentation,project_scripts_compile`의 11개 파일에서 115개가 통과했다. 종료 코드 0이며 테스트 로그에 `resources still in use`가 없었다.
- 시드 777의 마을 셀 (23, -2)에서 반경 3셀을 그렸다. 49셀의 지붕 187채·조각 547개를 MultiMesh 73개에 담았다. 근거리에는 외장 286조각, 바닥 23채, 가구 247개를 그렸다. 최종 헤드리스 CPU 측정은 합계 161.950ms, 63회 갱신, 갱신 한 번 최대 6.688ms였다.
- 시드 777의 8km 도면을 추가 검사했다. 정비소 101채 모두 차를 배치했다. 통나무 오두막 175채 모두 난로를 배치했다. 트레일러 1,264채 중 단폭 트레일러 한 채는 접근 경로를 확보하면서 2타일짜리 부엌을 놓을 자리가 없었다.
- Windows Vulkan 검증 창에서 실제 생성된 트레일러 셀을 렌더했다. 초점을 안으로 옮겼을 때 해당 지붕의 인스턴스 한 개만 사라지고 실내 바닥과 가구가 보였다. 초점을 밖으로 옮겼을 때 지붕이 되돌아왔다. 화면 비교는 `art/samples/assets_style_a/housing_gameplay_trailer.png`에 있다.
- 실서버 접속과 조밀한 마을의 GPU 프레임 시간은 별도 확인이 필요하다. 전체 `tools/check.sh`는 조정자가 실행한다.
