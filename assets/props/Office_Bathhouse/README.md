# 사무실 목욕탕

사무실 중앙 홀에서 녹색 선을 따라가면 목욕탕이 나온다. `maps/command.tscn`에서 배치를 편집하고 `maps/command_runtime.scn`을 게임에서 사용한다.

| 편집 위치 | 담당 요소 |
| --- | --- |
| `HallDoor/Label`, `Annex/Hub/ShowerSign` | 복도 안내와 출입구 간판 |
| `Annex/ShowerRoom` | 타일 벽과 바닥, 벤치, 수건, 세면대, 옷차림 확인 거울 |
| `Annex/ShowerRoom/Bathhouse` | 온탕과 냉탕의 테두리, 산수화, 세신대, 고정 장식 |
| `Bathhouse/Hot`, `Bathhouse/Cold` | 계단, 수면, 급수구 물줄기, 이름과 온도 표지. 김은 온탕에서만 올라온다. |
| `Bathhouse/Access` | 걷기용 경사면, 난간과 의자 충돌. 소스와 호스는 실제 표면까지 통과한다. |
| `ShowerBooth` | 커튼과 샤워기. 소스 세척과 협동 동기화는 기존 샤워기에서 처리한다. |

## 수정과 확인

- `Office_Bathhouse_build.py`가 블렌더 원본과 게임용 GLB를 만든다. `Bathhouse`가 원점이며 블렌더의 `(u, d, h)`가 사무실의 `(-9-d, h, 15-u)`가 된다. 급수구 위치를 바꾸면 `Cascade`도 옮긴다. 파문 중심은 게임이 급수구에서 구한다.
- 온탕과 냉탕 수면의 앞뒤 길이는 6.56m다. 사무실 바닥보다 40cm 낮은 `FloorPools` 위로 물을 1.135m 채웠다. 바닥 변경 시 `Access`의 두 경사면과 `scripts/practice_range.gd`의 `BATH_FLOOR`, `BATH_DROP`을 맞춘다. 방의 외곽선은 `BUILDING`에 반영한다.
- `scripts/office_bath_water.gd`가 각 탕의 수면 정점마다 높이를 계산한다. 발이 수면을 통과하거나 걸음을 옮기면 파동이 생긴다. 협동에서는 각 화면이 기존 위치 정보로 계산한다. 마지막 움직임에서 5초 후에는 계산과 텍스처 전송을 멈춘다.
- 샤워 입구는 두 벽 사이가 2.125m이고 커튼을 열면 1.92m가 보인다. `CurtainRail`이 완전히 닫은 커튼의 폭과 중심을 결정한다. 물은 `ShowerHead` 밑에서 나오고 조작 안내는 `Valve`에 붙는다.
- `Fittings/Office_Bathhouse`는 정점 색상을 쓰는 단일 메시다. `paint_cell_size`는 베이크 시 소스가 묻는 삼각형을 나눌 한 구역의 길이다. GLB를 다시 가져온 후 방을 구워야 새 표면에 자국이 맞는다.
- 한글 문구는 씬의 `Label3D`에 두고 번역은 `scripts/i18n/messages.gd`, 간판의 인쇄 가능 범위는 `scripts/office_lobby.gd`의 `SIGN_AREAS`에서 조정한다.
- 계단은 플레이어 지름 1.28m를 기준으로 설계했다. 이동 검사는 복도에서 출발해 온탕, 냉탕, 샤워 부스와 거울을 거쳐 돌아온다.

프로젝트 루트에서 씬을 다시 굽고 검사한다.

```powershell
./tools/Invoke-GodotCheck.ps1 -Script res://tools/bake_office_room.gd
./tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_office_bathhouse.gd
./tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_office_curved_paint.gd
./tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_practice_range.gd
./tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_festival_rewards.gd
```
