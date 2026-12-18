# Sauce It 3D 맵 편집

## 에디터에서 열기

| 스테이지 | 전체 배치 씬 | 개별 편집 |
|---|---|---|
| 1 · 페스티벌 거리 | `res://maps/festival_street/festival_street_map.tscn` | `Buildings`, `FoodStalls`, `VendingMachines`, `Landmarks` 인스턴스의 원본 씬을 연다. `Ground`와 `EnemySpawns`는 전체 씬에 있다. |
| 2 · 토마티나 | `res://maps/tomatina/tomatina_map.tscn` | `streets_leg0.tscn`부터 `streets_leg3.tscn`까지 각각 직접 연다. 전체 씬에서 `Floor`, `Walls`, `Routes`, `SafeRooms`, `Props`, `Enemies`, `Spawns`와 장식을 편집한다. `Art/Signs`의 원본 `route_signs.tscn`에서 표지 위치와 문구를, `waymark.tscn`에서 공통 벽면 표지판을 편집한다. |
| 3 · 텍사스 주 박람회 | `res://maps/texas_fair/texas_fair_map.tscn` | `shared.tscn`, `sector_0.tscn`부터 `sector_4.tscn`, `stage_3_midway_festival.tscn`, `service_roads.tscn`, `shortcuts.tscn`의 원본을 연다. 전체 씬은 구역을 한 번에 확인하는 조립 씬이다. |

인스턴스 옆 씬 아이콘을 클릭하면 원본을 연다. 편집 씬에서 프랍 노드를 선택해 이동·회전·크기 조절하고, Ctrl+D로 복제하거나 Delete로 삭제한다. Ctrl+S로 현재 탭을 저장한다. 플레이 확인에는 프로젝트에서 정상 출격하거나 각 `stage_*.tscn`을 실행한다.

텍사스에서 `Walk_*`·`Solid_*` 노드는 지형과 프랍의 충돌 원본이며, `PaintGroundSurface`·`PaintWalk_*`는 오염 레이어에 쓰인다. 시각 모델과 별도 충돌 원본을 함께 옮겨야 하는 배치는 둘 다 선택한다. 미션과 상점 표식, `FairGuest_*` 이름은 런타임에서 사용한다. 구역 출입문 및 원거리 LOD는 기존 스트리밍 코드에 있다. 전체 씬의 구역 인스턴스 변환은 에디터 조립에만 적용되므로 게임에서 바꿀 배치는 구역 파일 자체를 편집한다.

### 텍사스 도로와 지름길

- `shared.tscn`에 시작점과 미션 목표, 각 목표물 주변의 순환 경로가 있다. 중앙 대피소의 네 출입문은 `texas_fair_sectors.gd`에서 관리한다.
- `service_roads.tscn`의 FoodStreet, Esplanade, Stockyard, Midway에서 도로 폭, 울타리 시작·끝 좌표, 그늘막 벤치와 표지판의 위치·회전을 편집한다. `trailheads`는 목표 쪽과 대피소 쪽 순서다. 같은 씬의 `outbound`와 `shortcut`에 저장한 길 중심선을 도로 포장과 주변 식재가 함께 사용한다. 서쪽 급수장과 동쪽 무전 부스는 서로 독립적으로 옮긴 배치다. 다시 옮길 때는 목표 주변의 순환 경로, `texas_fair_layout.gd`의 원본 오염 표면과 식재 이동량, `texas_fair_bake.gdshaderinc`의 바닥·그림자 좌표도 맞춘다.
- `Esplanade.reservoirs`가 펌프 뒤의 물탱크 위치를 정한다. `Stockyard/PumpGenerator`는 재사용한 발전기 모델이다. 축사 남쪽 울타리에서 서쪽 개구부는 일반 진입로이며 동쪽 개구부는 발전기 작동 후 열리는 지름길이다. `texas_fair_stock_fence.gd`가 울타리의 보이는 부분과 충돌을 같은 위치에서 자른다.
- `shortcuts.tscn`의 WaterGate, PowerGate, RadioGate는 로컬 +Z가 목표 쪽이다. 해당 임무의 완료 보고가 대기 상태가 되면 셔터가 열리고 양쪽 표지판이 바뀐다. 대피소 보고 후에도 개방 상태를 유지한다.
- `tests/probe_texas_fair_routes.gd`는 도로와 순환 경로에서 플레이어 충돌체를 양방향으로 이동시키고, 구역 입구와 목표 사이를 1m 격자로 탐색해 개방 전후 거리를 비교한다. `tests/probe_texas_fair_shortcuts.gd`는 셔터 충돌과 상태 복원을 검사한다.

## 레벨 편집 Dock

프로젝트 설정 → 플러그인에서 **레벨 편집**를 켤 수 있다. 저장소 기본값은 활성화다.

- **선택한 구역 열기**은 선택한 Leg의 원본을 연다.
- **선택 구역 재생성**은 저장한 토마티나 바닥과 경로로 거리 배치 초안을 계산한다. 열린 Leg에서 생성 당시의 모델·변환·가시성이 유지된 항목 중 대응하는 노드만 갱신한다. 이미 삭제한 프랍을 다시 만들지 않으며, 이동한 분류 폴더와 잠금 설정을 보호한다.
- **선택 프랍 잠금 전환**는 `map_locked` 메타데이터를 전환한다. Godot의 Transform 잠금과 독립적이며 자동 작업에 적용된다. 선택한 부모의 잠금은 자식에게도 적용된다.
- **현재 구역의 같은 모델 교체**은 선택한 프랍 모델과 같은 자동 생성 프랍을 현재 구역에서 팔레트의 모델로 바꾼다. 수동 추가·수정·잠금 항목은 건너뛴다.
- **Shift+클릭으로 프랍 배치**을 켜고 모델을 고르면 현재 토마티나 거리 구역에 배치할 수 있다. 분류 노드를 선택하면 그 아래에 배치한다. 브러시 밀도, 최소 중심 거리, 지형 높이, 회전, 스케일, 시드를 조절한다. `토마토 졸개 (스폰 마커)`는 토마티나 전체 씬의 `Enemies`에 게임 시작 때 등장하는 적을 추가한다.
- **선택한 경로를 따라 배치**는 지정한 간격마다 선택 모델을 배치한다. 길이나 폭은 GridMap에서 바닥 셀을 편집하고 경로의 Path3D 점과 필요한 벽을 직접 조절한다. 경로를 변경해도 기존 프랍의 스케일은 유지된다.
- **씬에 저장**은 현재 활성 탭을 저장한다. 배치, 잠금, 구역 갱신, 모델 교체는 Godot의 실행 취소/다시 실행 기록에 들어간다.
- **이동 가능 영역 검사**은 페스티벌 거리와 토마티나의 걷기 가능 칸 및 그리드 밖에 있는 적 마커 수를 검사한다. 입체 발판 위의 적은 해당 발판도 확인한다.

## 토마티나 바닥 편집

`res://maps/tomatina/tomatina_map.tscn`을 열면 기본으로 실제 포장과 경사를 미리 본다.
- 도로를 넓히거나 줄일 때는 **바닥 격자 전환**을 눌러 `Floor`를 선택한다. Godot GridMap 도구에서 지면 층(Y=0)의 타일을 칠하거나 지운다. 다시 **바닥 격자 전환**을 눌러 포장과 경사를 확인하고 씬을 저장한다. 도로 가장자리를 넓힐 때 통행을 막는 기존 `Walls`도 필요에 따라 이동한다.
- 오르막이나 내리막을 만들 때는 **Shift+클릭으로 높이점 추가**를 켜고 도로를 Shift+클릭한다. `GroundHeights` 아래에 생긴 마커의 **Transform → Position → Y**로 중심 높이를 조절한다. 스크립트의 **Radius**(반경)는 주변 지면과 이어지는 거리다. 높이점을 움직이면 지형 미리보기가 갱신되고, 높이점을 삭제하면 해당 지점의 변화가 제거된다.
- 저장한 높이점은 게임에서 렌더링되는 바닥과 물리 충돌에 함께 반영된다. 기존 프랍과 벽은 별도 노드이므로 경사를 크게 바꾼 곳에서는 지면과 맞닿는지 확인한다. `res://stage_2_tomatina.tscn`을 F6으로 실행해 실제 이동을 확인한다.

## 코드로 제작하기

Godot 4.7.2 일반판에서 다음 스크립트를 실행한다. 기본 출력은 .godot 내부의 초안 폴더에 생성된다. `-- --create-production`은 각각의 운영 출력 폴더를 최초로 만들며 이미 폴더가 있으면 중단한다.

~~~powershell
& $godot --headless --path . --audio-driver Dummy --script res://tools/bake_festival_street_map.gd
& $godot --headless --path . --audio-driver Dummy --script res://tools/bake_tomatina_map.gd
& $godot --headless --path . --audio-driver Dummy --script res://tools/bake_texas_fair_map.gd
~~~

새 맵은 대응하는 초안을 다른 이름의 .tscn으로 복사하거나 기존 씬을 기반으로 시작한다. 변경 작업은 대상 원본 .tscn만 편집하거나 `PackedScene.instantiate()`로 읽어 필요한 노드를 수정한 뒤 `owner`를 지정하고 `PackedScene.pack()`, `ResourceSaver.save()`로 저장한다. 임시 경로에 먼저 저장해 다시 열고 검증할 수 있다. 토마티나 신규 프랍은 `tomatina_art_piece.tscn`을 인스턴스화하면 기존 모델을 재사용할 수 있다.

## 엔진과 게임 진입점

- Godot 4.7 / GL Compatibility 프로젝트이며 확인한 실행 파일은 4.7.2다. `StageRegistry`가 출격 씬을 선택한다. 페스티벌 거리와 토마티나는 수치 배치 생성기를 사용했고, 텍사스는 Blender에서 내보낸 GLB와 구역 스트리밍을 사용했다.
- 페스티벌 거리의 매대/자판기 조립은 기존 빌더에서 Bake한다. 실행 시 저장된 정적 노드에 소스 오염 충돌·매대 지붕을 설정하며, 보급 마커와 적 마커를 읽는다. 내비게이션은 저장한 바닥과 장애물로 AStarGrid2D를 초기화한다.
- 토마티나는 저장된 바닥/길/벽/프랍/적 데이터를 기존 `TomatinaMap`에 전달한다. 편집 중에는 모델마다 노드가 있으며, 실행할 때 기존 묶음 렌더링과 구역 전환을 적용한다. 입구와 컷신, 포함된 전투 및 상호작용 로직은 기존 월드가 관리한다.
- 텍사스는 저장된 구역 씬을 기존 비동기 로더로 읽는다. 소스 GLB 메시 참조를 공유하고 각 변환을 .tscn에 저장한다. 메시 이름으로 기존 충돌·오염·미션 표식을 읽는다. 나무·잔디 같은 배치 묶음, 원거리 LOD, 특수 상호작용, 동적 전투 배치는 기존 런타임에 있다.
- 네트워크는 기존 ENet, 상태 스냅샷과 씬 내 배열 인덱스를 사용한다. 협동 테스트에서 호스트와 게스트는 같은 맵 리비전을 사용한다.

## GitHub 공유

구역 .tscn과 이를 참조하는 스크립트, .uid, .tres, .res, 모델 및 모델의 import 설정을 함께 반영한다. 기존 .gitattributes의 텍사스 GLB LFS 항목을 유지한다. 팀원은 같은 리비전을 Pull하고 LFS 자산을 받은 뒤 맵 씬을 바로 열 수 있다. 이미 생성된 운영 씬은 프로젝트에 들어 있으며, 팀원이 다시 Bake할 필요는 없다. 새 파일은 이 작업에서 Git 인덱스에 추가하지 않았다.

## 현재 범위

토마티나의 부분 재생성은 거리 장식에 적용된다. 페스티벌 거리와 텍사스에서는 각 구역 .tscn을 직접 편집하거나 배치 스크립트를 사용한다. 거리 편집 시 벽과 프랍의 충돌, 경로, 적 스폰 위치는 자동으로 함께 이동하지 않으므로 동일한 변경에서 필요한 항목을 편집한다. 브러시 중첩 검사는 중심 거리와 선택적인 메시 경계 상자 검사를 지원한다. 정밀 충돌은 게임에서 확인한다. 텍사스 원거리 LOD는 상세 구역 변경을 자동 추적하지 않는다.

## 변경 파일과 노드

| 범위 | 변경 파일 및 주요 노드 |
|---|---|
| 정적 맵 | 페스티벌 거리 5개, 토마티나 7개(안내판 2개 포함), 텍사스 8개 .tscn. `maps/tomatina/`의 바닥 타일 라이브러리와 깃발 줄 메시도 함께 추가했다. |
| 출격·초기화 | `stage_1_festival.tscn`, `stage_2_tomatina.tscn`, `scripts/mayo_prototype.gd`, `scripts/festival_street_layout.gd`. 페스티벌 거리의 `Ground`, `EnemySpawns`, `FoodStalls/*/Refill`, 토마티나의 `Art/Streets/Leg0–3`과 `Art/Signs`를 읽는다. |
| 토마티나 배치 데이터 | `scripts/tomatina_authored_map.gd`, `tomatina_map.gd`, `tomatina_map_editor.gd`, `tomatina_map_enemy.gd`, `tomatina_village_art.gd`. |
| 텍사스 스트리밍 | `scripts/texas_fair.gd`, `scripts/texas_fair_sectors.gd`. 상세 구역과 미드웨이 배치 경로를 연결했다. |
| 제작 도구·검증 | `project.godot`, `addons/level_designer/`와 스크립트 .uid, 위의 Bake 스크립트 3개, `tests/probe_authored_stage_maps.gd`, `tests/probe_tomatina.gd`, `AGENTS.md`, 이 문서. |

## 검증 결과

- 기존 코드와 저장 씬의 페스티벌 거리 바닥·경계·걷기 가능 칸 전체가 일치했다. 테스트용으로 저장한 구역 이동을 출격 씬에서 읽었고 충돌체도 함께 이동했다.
- 토마티나 바닥·입구·이동 차단 셀·적 배치의 기준 데이터가 일치했다. 거리 프랍 이동·회전·복제·삭제 및 잠금을 테스트 파일에 저장해 다시 열었고, 잠금과 수동 변환을 자동 수정 대상에서 제외하는 조건을 검사했다.
- 텍사스의 상세 씬에서 기존 모델을 참조하는 메시 955개를 로드했다. 텍사스 퀘스트와 로컬 협동 구역 검사, 토마티나 로컬 협동 구역 검사가 통과했다.
- 토마티나 종합 검사에는 시작 적 수와 일부 협동 동기화 실패가 있었다. 동일 테스트를 기존 절차 생성 배치에 연결했을 때도 적 수·지원군·오염·공유 코인 관련 실패가 재현됐다. 전체 협동 플레이 검증은 미완료다.
- 현재 작업본에서 맵 씬 18개와 직접 참조 61개를 확인했다. .godot 캐시 제외와 텍사스 GLB의 LFS 속성도 유지됐다. 원격 저장소에서 새로 Pull하는 검증은 수행하지 않았다.

일반 Windows 사용자 환경의 Godot 에디터에서 토마티나 전체 씬을 열어 3D 뷰포트와 레벨 편집 Dock을 확인했다. Codex 샌드박스에서 연 에디터의 사용자 캐시 쓰기 경고는 일반 실행에서 재현되지 않았다. 실제 마우스 편집과 Dock 버튼 실행은 자동 검증에서 제외했고, 저장 및 재열기 동작은 테스트 씬에서 검증했다.
