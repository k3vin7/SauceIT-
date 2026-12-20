# 텍사스 주 박람회 · 딸꾹 칠리독

[Blender 원본](source/Stage3_Hiccup_v3.blend)에서 한 번 헛딸꾹질한 뒤 빵 속 칠리를 통째로 쏘는 세 번째 디자인을 사용한다. 발사 뒤에는 번 가장자리에 소스만 조금 남는다. 뒤쪽에서 두 번에 걸쳐 칠리가 다시 차오른다.

## 게임용 리소스

- `Hiccup.scn`은 바닥 중앙이 원점이며 Godot의 -Z를 바라본다. `AnimationPlayer`가 바로 아래에 있고 몸통은 정점 색상을 가진 단일 서피스로 묶었다. 생성할 때 버거와 같은 `EnemyInk.apply(rig, true)`를 적용한다.
- `Chili.scn`의 루트는 `MeshInstance3D`다. 칠리 덩어리의 비행 크기와 정점 색상 셰이더가 적용돼 있다. 로컬 원점이 투사체의 중심이며 착탄 직전의 바닥 높이 차는 약 0.35m다.

| 동작 | 원본 전체 동작 기준 | 기본 속도 |
| --- | --- | --- |
| `Waddle` | 1~33프레임 | 1.067초 반복 |
| `ChiliLob` | 33~241프레임 | 6.933초 1회 |
| 칠리 발사 | 83프레임 | 공격 시작 후 1.667초 |
| 칠리 재충전 완료 | 213프레임 | 공격 시작 후 6초 |

게임에서는 발사 순간부터 `Dollop` 뼈가 맡는 칠리를 숨기고 별도로 움직이는 `Chili.scn`에 비행과 착탄을 넘긴다. 발사 위치는 적 발밑을 기준으로 `Vector3(0.009727, 2.342414, -0.234269)`이다. 정면 발사 때 칠리의 X축 회전은 49°다. 원본 미리보기의 비거리는 9.2m, 비행 시간은 1.733초다.

## 텍사스 맵 배치와 공격

`scripts/texas_fair_routes.gd`의 `CHILI_DOGS`에 입구 먹거리 거리, 에스플러네이드, 축사, 미드웨이, 코튼 볼 순으로 한 마리씩 배치한다. 기존 도넛과 버거 다음에 등록하며 매대에서 나오는 추가 적에는 포함하지 않는다.

플레이어가 16m 안에 들어오면 딸꾹질을 시작할 때 발밑을 조준한다. 가까운 발사의 기존 궤적을 유지하고 먼 거리에서는 비행 시간을 약 2.27초까지 늘린다. 발사 전 칠리독을 처치하면 공격이 취소된다. 공중에 뜬 칠리는 칠리독이 사라져도 목표 지점까지 날아간다. 착탄 지점에는 반경 1.25m의 장판이 3초 남고, 착탄 순간부터 0.75초마다 피해 5를 준다. 피해 판정은 호스트가 맡는다.

발사되는 칠리에는 잘게 썬 소고기와 양파, 붉은 고추 조각을 넣었다. 착탄할 때 `boiling_chili.gdshader`가 `TexasRed.res`의 적갈색 소스와 고추기름을 입힌다. 텍스처의 RGB에는 색, 알파에는 표면의 높낮이를 저장한다. 투사체의 U 좌표에는 소스 위로 드러나는 재료의 높이가 들어 있어 장판이 퍼져도 고기 조각이 두께를 유지한다.

`scripts/texas_chili_boil.gd`에서 9곳의 기포와 터질 때 튀는 방울을 한 번에 그린다. 끓는 소리는 `assets/audio/combat/chili_sizzle.wav`를 착탄 지점에서 3초 동안 재생한다. 8m 밖에서는 들리지 않고, 도중에 합류하면 남은 부분만 들린다.

## 재생성

장판의 소스 텍스처를 다시 만들려면 Godot 프로젝트 루트에서 `./tools/Invoke-GodotCheck.ps1 -Script res://tools/bake_texas_chili.gd`를 실행한다. 색과 입자 크기를 조정해도 같은 시드로 배치된다.

`source/`는 Godot 임포트에서 제외한다. 원본을 처음부터 다시 만들 때만 Blender 5.2에서 `source/Stage3_Hiccup_v3_build.py`를 실행한다. 이 과정은 같은 폴더의 편집용 모델을 새로 쓴다.

기존 모델을 게임용으로 내보낼 때는 Godot 프로젝트 루트에서 아래 두 명령을 차례로 실행한다. `<staging>`에는 프로젝트 밖의 같은 임시 폴더 절대 경로를 사용한다.

```
blender --background --factory-startup --python-exit-code 1 --python assets/enemies/Stage3_Hiccup/source/export_runtime.py -- <staging>
godot --headless --audio-driver Dummy --script res://assets/enemies/Stage3_Hiccup/source/pack_runtime.gd -- <staging>
```
