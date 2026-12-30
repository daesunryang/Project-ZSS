# gun-fixes: 총의 남은 문제 (2026-12-30)

`notes/gun-reload.md`의 "남은 것" 가운데 넷을 고친다. 사용자 말(2026-12-30): "일단 다른작업들 먼저 진행해". 장전 소리는 사용자가 고를 때까지 그대로 둔다.

## 1. 겨눈 채 같은 종류의 총으로 바꾸기

- 원인: 화면이 총의 종류만 보고 "같은 총"으로 여겨, 슬라이드가 열린 모습과 진행 중인 장전이 앞 총의 것으로 남았다.
- 고침: 내 총은 아이템 번호로 구별한다(`FirearmView.set_aim`의 `item_id`). 남의 총은 총을 들었다는 소식마다 그 총이 비었는지를 다시 읽는다.

## 2. 몇 발만 넣고 멈춘 펌프·레버·볼트

- 원인: 방아쇠로 장전을 멈추면 자세만 돌아가서, 빈 약실에 탄을 넣는 동작 없이 쏘았다.
- 고침: 서버의 취소 소식에 `emptied`를 더했다. 탄이 들어 있으면 `ReloadMotion`이 멈춘 자리에서 이어 약실을 채운다. 0.4초(`reload_stop_sec`) 안에 끝난다.
- 짧은 시간에 끝내느라 손이 한 프레임에 최대 12cm까지 간다(보통 장전은 8.5cm까지). 가슴은 한 프레임에 2.7도까지 돈다.

## 3. 바닥에 놓인 총의 부착물

- 원인: 바닥 아이템 소식에 부착물이 없었고, 화면은 총 모델만 그렸다.
- 고침: 소식에 `attachments`를 더했다(있을 때만). 화면은 손에 든 총과 같은 함수로 붙인 뒤 조각별로 묶어 그린다.
- 총 다섯을 맨 것과 붙인 것으로 나란히 놓고 사진으로 보았다(`C:\LAST-HAVEN\zss-checks\gunfixes\shots\ground.png`). 처음에는 확장 탄창이 없는 총이 그려지지 않았다. 사진에서 찾아 고치고 시험에 넣었다.

## 4. 긴 총의 개머리판과 두꺼운 옷

- 재 보니 소매가 아니라 재킷의 어깨와 깃, 후드가 개머리판을 덮고 있었다.
- 고침: 겨눈 총을 목 쪽으로 3cm, 위로 4cm, 앞으로 4cm 옮겼다(`AimPose.BUTT_AT_M`). 총 위치 36곳을 네 가지 옷차림에서 재고, 후보 셋을 그려서 골랐다. 겹침이 가장 적은 후보는 총이 목 옆에 떠 보여 쓰지 않았다.
- 개머리판 끝 3cm를 뺀 부분에 들어온 옷의 점(총 셋 합계): 남자 재킷 4,758 → 986, 여자 재킷 4,148 → 2,651, 남자 후드티 11,813 → 3,198, 여자 후드티 11,779 → 3,116. 없어진 것은 아니다.
- 조준기가 눈높이에 가까워졌다. 볼은 남자가 BP3과 S24를 겨눌 때 총에 최대 2.6mm 닿는다. 나머지 긴 총 24정과 여자는 0이다.
- 총이 앞으로 가서 두 가지를 맞췄다. 장전 동작은 예전 자리에서 하고(`ReloadMotion.NEARER_M`), 수직 손잡이가 멀 때 가슴을 더 트는 기준을 36cm에서 30cm로 당겼다(`FAR_GRIP_Z`).
- 전후 사진: `C:\LAST-HAVEN\zss-checks\gunfixes\shots\before_after.png`. 보기 좋은지는 사용자가 정한다.

## 검사

- `reload_pose_test` 13개, `firearm_view_test` 22개, `shot_pose_test` 8개, `firearm_net_test` 13개 통과.
- 바닥 총: `ground_transfer_presentation_test` 15개, `inventory_transactions_test` 15개, 통합 시험 셋(`ground_transfer_view`, `interest_view`, `container_view`) 통과. 결함 7개를 모두 잡는다(처음에 놓친 둘은 시험을 고쳤다).
- 자세: `aim_pose_test` 9개, `reload_pose_test` 13개, `shot_pose_test` 8개, `attachment_pose_test` 11개, `survivor_hands_test` 12개, `firearm_attachment_test` 12개 통과. 옷과 개머리판의 겹침을 지키는 시험은 없다(재는 도구는 `zss-checks\gunfixes\sleeve_now.gd`).
- 결함 10개를 하나씩 넣었다. 처음에 놓친 하나(멈출 때 몸통이 한 번에 돌아옴)는 시험을 더해 모두 잡는다.
