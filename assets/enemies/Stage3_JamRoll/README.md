# 텍사스 주 박람회 · 돌진 도넛 3종

가운데 구멍과 바깥 둘레의 틈에 깨진 설탕 조각이 이빨처럼 박혀 있다. 가운데 입이 오므라들면 바깥 틈이 벌어진다. 돌진을 정면에서 봐도 움직임을 알아볼 수 있다. Blender의 `Jaw`와 `Split` 뼈에 적용한 변형을 게임에서는 셰이더의 `bite` 값으로 조절한다.

도넛은 제자리에서 헛돌다가 예열 시작 시점의 플레이어 위치를 향해 직선으로 굴러간다. 양옆 아이싱의 혹이 이동 거리에 따라 세 무리로 나뉘어 부푼다. 양쪽의 위치와 크기가 다르고 큰 혹이 먼저 부풀어 오른다. 몸통의 지름과 회전 반경, 충돌 범위는 유지된다.

- 플레이어와 접촉하면 그 자리에서 폭발한다.
- 빗나가면 19 m 끝에서 폭발한다. 벽이 가로막은 길에서는 벽 앞이 끝 지점이다.
- 예열 중이든 돌진 중이든 소스로 체력을 다 깎으면 폭발 피해 없이 사라진다. 체력이 남아 있으면 계속 굴러간다.

## 출현과 모델

텍사스 5개 구역에 도넛 11마리가 고정 배치된다. 경로별 증원 지점 27곳에서는 각각 도넛 한 마리가 등장한다. 세 디자인은 모두 `TexasFairEncounters.R.DONUT`의 전투 로직을 공유한다. 생성 번호에 디자인을 포함해 나중에 접속한 플레이어도 같은 모델을 불러온다.

| 디자인 | 모델 | 생성 번호의 하위 슬롯 | 출현 구역 | 초기 수 |
| --- | --- | --- | --- | --- |
| 딸기잼 | JamRoll | 11 | 진입로, 미드웨이 | 4 |
| 초코쿠키 | CookieRoll | 12 | 급수장, 코튼 볼 | 5 |
| 메이플 베이컨 | MapleRoll | 13 | 축사 | 2 |

## 이동 표시

호스트는 물리 틱 사이의 이동과 회전을 보간한다. 협동 클라이언트는 다음 위치까지 이동하는 동안 화면에 실제로 표시한 거리만큼 회전한다. 첫 접속이나 먼 거리의 위치 보정은 회전 거리에 포함하지 않는다. 예열과 돌진 중의 부스러기는 도넛마다 입자 방출기 하나를 재사용한다.

## 초기 설정

| 항목 | 값 |
| --- | --- |
| 높이 | 몸통 1.19 m로 고정 |
| 체력 | 32 |
| 예열 | 0.70초 |
| 공격 개시 거리 | 16 m |
| 직선 이동 한도 | 19 m |
| 돌진 속도 | 감속 효과가 없을 때 16.74 m/s |
| 폭발 | 반경 2.8 m 안에서 1회 피해 24와 밀치기 |

피해는 호스트가 판정한다. 엄폐물과 대피소를 확인하고, 다른 플레이어가 폭발을 막지는 않는다. 기존 텍사스 적 제거 신호와 별도로 폭발 효과를 전송한다.

## 제작과 검사

`source/Stage3_<모델>.blend`를 열면 19 m를 주파하는 `InflateRush` 동작이 선택된다. `Windup`, `Roll`, `Pop`도 개별 동작으로 남겨 두었다. Blender의 셰이프 키 `Blisters.0`, `Blisters.1`, `Blisters.2`는 양옆에 9개씩 있는 혹의 정점만 움직인다. Godot에서는 메시의 `CUSTOM0.xyz`에 저장된 이동량과 `CUSTOM0.w`의 그룹 번호를 사용한다. `CUSTOM1.xyz`는 완전히 부푼 표면의 법선이고, `CUSTOM1.w`는 혹이 붙은 위치에서 회전축까지의 거리다. 혹 전체가 뿌리와 같은 비율로 입의 움직임을 따라간다. 호스트는 적 상태 패킷으로 돌진 진행률을 보내며 각 도넛의 `pressure` 값은 독립적이다.

프로젝트 루트에서 아래 명령으로 세 모델을 다시 생성한다. Blender 명령은 같은 이름의 원본을 덮어쓴다. 각 모델을 변환한 뒤 해당 `*_frames.json` 중간 파일은 필요 없다.

```powershell
$dir = 'assets/enemies/Stage3_JamRoll'
$models = @{ berry='JamRoll'; cookie='CookieRoll'; maple='MapleRoll' }
foreach ($flavour in $models.Keys) {
    $model = $models[$flavour]
    blender --background --factory-startup --python-exit-code 1 --python "$dir/source/Stage3_JamRoll_build.py" -- $flavour clip
    if ($LASTEXITCODE) { throw "Blender failed for $model" }
    godot --headless --audio-driver Dummy --script "res://$dir/source/bake.gd" -- "res://$dir/${model}_frames.json" $model
    if ($LASTEXITCODE) { throw "Godot failed for $model" }
}
godot --headless --audio-driver Dummy --script res://tests/probe_texas_fair_encounters.gd
```

전투 검사에서 직격, 옆으로 회피, 선제 처치, 벽에 가로막힌 폭발, 사거리 끝에서의 범위 피해, 중복 피해 방지, 충돌 범위 고정과 원격 상태 복원을 확인한다.
