# 텍사스 주 박람회 · 팝로테

[Blender 원본](source/Stage3_PopLote.blend)에 팝로테 리그와 독립 메시 데이터 `Popcorn`이 들어 있다. 단위는 미터다. 발바닥 가운데가 원점이며 Blender의 -Y가 Godot의 -Z에 대응한다.

## 동작과 지뢰

`PopLote.scn`의 루트 회전은 정면을 맞추기 위한 것이므로 회전 방향을 바꿀 때는 부모를 돌린다. 몸체와 팝콘은 각각 단일 서피스에 정점 색상을 사용한다. 팝로테에는 다른 박람회 적과 같이 `EnemyInk.apply(rig, true)`를 적용한다. 팝콘에는 이미 같은 재질이 들어 있다.

| 동작 | 시간 | 재생 방식 |
| --- | --- | --- |
| `Shake` | 원본 5.2초, 게임 1.625초 | 최초 출현 때 한 번. 30fps 기준 22~110프레임에 알이 떨어지고 옥수수 대가 드러난다. |
| `Waddle` | 2/3초 | 알이 다 떨어진 뒤 반복. 원래 속도는 1.65m/s다. |

매복 중에는 `Shake`의 첫 자세를 유지한다. 라임의 최고점은 2.683m, 나머지 부분은 최대 2.399m다. 매복과 지상으로 솟는 높이는 게임 코드에서 처리한다.

`scatter.gd`의 `DROPS` 36개는 몸을 털 때 실제 변형된 알의 좌표에서 추출했다. 순서대로 공격 시작 후 경과 시간(초), 발밑 기준 시작점, 첫 바닥 접점, 비행 시간(초), 알 반경(m)이다. 각 항목에서 독립된 `Popcorn.scn` 또는 그 메시를 사용한다. 본체의 공격 애니메이션은 외피만 제거하므로 게임에서 생성한 팝콘과 겹치지 않는다. 보행 동작만 바로 재생해도 알이 다시 붙지 않는다.

## 텍사스 맵 동작

`scripts/texas_fair_routes.gd`의 `POPLOTES`가 다섯 동선에 한 마리씩 배치한다. 매복 중에는 라임의 끝만 보이고 몸통은 통행과 사격을 막지 않는다. 플레이어가 반경 3m 안에 들어오면 0.32초에 걸쳐 솟아올라 한 번만 몸을 턴다. 이후에는 알이 없는 상태로 초당 1.65m씩 접근하며 다시 매복하거나 살포하지 않는다.

게임에서는 몸을 터는 동작과 팝콘이 떨어지는 시점을 함께 3.2배로 빠르게 재생한다. 솟아오른 뒤 약 0.22초에 첫 알이 튀고 1.14초에 마지막 알이 튄다. 36알이 흩어지는 데 약 0.92초가 걸린다. 비행 시간은 원본의 70%로 줄이고 궤적과 착지 위치는 유지한다.

팝콘은 각각 처음 바닥에 닿을 때부터 밟을 수 있다. 수명은 각 알이 몸에서 떨어져 나온 시각부터 30초이며 마지막 3초 동안 깜빡이고 줄어든 다음 폭발 없이 사라진다. 도중에 팝로테를 처치해도 이미 떨어져 나온 알은 유지된다. 지뢰 하나당 피해는 12이며 수평 14m/s, 위쪽 9m/s의 초기 속도로 플레이어를 날린다. 같은 순간에는 하나만 터지고, 착지한 곳에 지뢰가 있으면 다시 발동한다.

공격과 수명은 `tests/probe_texas_poplote.gd`, 협동 플레이의 적 상태와 지뢰 복원은 `tests/probe_texas_fair_encounter_network.gd`로 확인한다.

## 다시 만들기

프로젝트 루트에서 PowerShell로 실행한다. 첫 번째 Blender 명령은 편집용 모델과 낙하 데이터를 다시 생성한다. 기존 모델의 메시만 수정했다면 두 번째 Blender 명령부터 실행한다.

```powershell
$source = 'assets/enemies/Stage3_PopLote/source'
$staging = Join-Path $PWD '../outputs/pop_runtime_work'
$blender = 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe'
& $blender --background --factory-startup --python-exit-code 1 --python "$source/Stage3_PopLote_build.py" -- $staging proof
& $blender --background --factory-startup --python-exit-code 1 --python "$source/export_runtime.py" -- $staging
./tools/Invoke-GodotCheck.ps1 -Script "res://$source/pack_runtime.gd" -ScriptArgs @($staging)
```

`proof`는 초기 모습과 털기 도중, 알이 모두 떨어진 뒤의 모습을 `Spent.png`로 저장한다. `pack_runtime.gd`는 두 게임용 씬을 만들고 다시 불러서 보행, 털기, 보행 전환 때 외피와 라임 상태를 검사한다.
