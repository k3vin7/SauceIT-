# Sauce IT! 캐릭터 애니메이션

게임은 `res://assets/motion/`의 애니메이션 라이브러리 96개와 소스병 변형용 메시 2개를 읽는다. 원본 Blender 파일, 중간 데이터와 검토 영상은 실행에 필요하지 않다. 리소스 이름은 코드에서 동적으로 조합하므로 파일을 선별해 내보낼 때는 이 폴더 전체를 포함한다.

## 구성

| 대상 | 게임에서 사용하는 동작 |
| --- | --- |
| 플레이어 4명 | 대기, 제자리 분사와 후속 동작, 보행. 달리기는 같은 보폭의 주기를 줄인다. 첫인칭 목업의 압력 곡선은 손과 소스병에 사용한다. |
| 적과 투사체 23종 | 거리의 적 3종, 토마티나 12종, 텍사스 8종. 토마토 외형과 롤 맛을 따로 세고 굴러가는 토마토를 포함한다. |
| NPC 39명과 동물 3종 | 광장 손님 6명, 구조대 2명, 토마티나 대피소 12명, 텍사스 대피소 18명, 홀로그램 박사, 돼지·닭·소. |
| 공용 배역 27개 | 손님 외형 24개와 이네스, 구조대 2명의 공용 동작 304개. 위 역할과 겹친다. |

69개 대상에 대기와 주요 동작을 하나씩 배정하고 보행 4개와 배식 2개, 박사 대사 32개를 더한 전용 동작이 176개다. 여기에 공용 동작 304개와 실제 광장의 배우에게 맞춘 던지기·피격·시선 5개를 합쳐 총 485개다. 한 장면의 여러 배역에 맞춘 동작도 개별 클립으로 센다.

## 원본에서 다시 만들기

작업 공간 루트에서 실행한다. 승인본 `outputs/Cast_Motion/`에 원본과 `source/roster.py`, `source/event_list.py`가 필요하다. 경로에 공백이 있으므로 실행 파일 이름을 따옴표로 감싼다. 두 번째 명령은 게임의 변환 결과를 갱신한다.

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup -t 4 --python-exit-code 1 --python './SauceIT-/tools/cast_motion/export_motion.py' -- all
./SauceIT-/tools/Invoke-GodotCheck.ps1 -Script res://tools/cast_motion/bake_motion.gd -ScriptArgs all
./SauceIT-/tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_cast_motion.gd
```

일부만 고칠 때는 두 단계에서 같은 리소스 이름을 명시한다. 소스병 자체의 형상을 바꾼 경우에는 두 번째 명령에 `tube`를 더한다.

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup -t 4 --python-exit-code 1 --python './SauceIT-/tools/cast_motion/export_motion.py' -- TX_Flop P3
./SauceIT-/tools/Invoke-GodotCheck.ps1 -Script res://tools/cast_motion/bake_motion.gd -ScriptArgs 'TX_Flop','P3','tube'
```

- 박사의 대사별 동작은 `office_doctor.py`가 대사에 지정한 음성과 몸짓을 연결해 만든다. `Office_Doctor`를 내보낼 때 원본을 유지하고 `outputs/Office_Doctor/Office_Doctor.blend`에 편집용 사본을 저장한다.
- `export_motion.py`가 제약을 계산한 변형 행렬, 추가 형상, 변경된 가중치와 압력 곡선을 `outputs/Cast_Integration/raw/`에 기록한다.
- `bake_motion.gd`가 실제 게임 리그의 기준 자세로 변환하고 저장한 결과를 다시 읽는다. 상위 관절의 비균일 축척으로 생긴 전단은 보조 관절에 회전과 크기를 나눠 담는다. 일부 텍사스 손님은 벤치 높이에 맞게 앉은 자세를 조정한다.
- 전체 변환에 성공하면 `CAST_EXTRACT_OK`와 `CAST_BAKE files=96 errors=0` 및 `clips=485`이 출력된다. 동작 검사 결과는 `actors=69 shared=304 clips=480 plaza=5 failures=0`이다.

## 게임 연동 기준

- `scripts/cast_motion.gd`에서 인스턴스별로 교체한 애니메이션 목록을 사용한다. GLB에서 가져온 원본 라이브러리는 유지한다. `native`는 기존 걷기·사망·연출로 돌아올 때 추가 관절과 이펙트를 초기화한다.
- `scripts/cast_spray.gd`는 플레이어와 두 시점의 소스병 압력을 함께 갱신한다. 누르고 있을 때 얼굴과 몸만 힘주는 구간을 조금 앞뒤로 읽는다. 조준점은 분사구를 회전 중심으로 삼아 유지한다. 실제 분사 줄기와 피격 이펙트는 게임이 담당한다.
- `scripts/player_procedural_motion.gd`에서 조준과 손의 위치를 유지하면서 다리만 이동 방향으로 돌린다. 걷기·달리기는 실제 속도에 맞추고 뒷걸음은 같은 동작을 역재생한다.
- `scripts/enemy.gd`는 기존 스냅샷의 자세 값에 접근 동작과 타격 진행률을 담는다. 일반 적이 살아 있을 때만 음수 구간을 사용하며 브루트의 돌진, 볼링 투척 및 도화선 표시는 기존 규약을 유지한다. 협동 검사는 호스트와 게스트 모두 갱신된 프로젝트로 실행한다.
- 스피터의 노즐, 볼링 토마토, 히컵의 칠리, 팝로테의 방출 지점은 실제 발사 시각과 연결한다. 플레이어 또는 적에게 피해를 주는 판정은 게임 전투 코드가 계산한다. `cast_layer=accent`는 도색·판정에서 제외한다.
- 광장 동작은 기존 축제 시간표를 사용한다. 급식소의 두 배우는 배식 동작을 함께 시작하며 대화가 우선한다. 박람회의 소스 받아먹기는 근처에 방해받지 않는 버거가 있을 때 발생하고 공격 개시 시 취소된다.

## 추가 검사

```powershell
./SauceIT-/tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_shelter_guests.gd
./SauceIT-/tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_tomatina_enemy_rigs.gd
./SauceIT-/tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_texas_fair_encounter_network.gd
./SauceIT-/tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_tomatina_party_sync.gd -ScriptArgs '--players=2'
./SauceIT-/tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_nozzle_alignment.gd -Render -FixedFps 120
./SauceIT-/tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_bottle_stability.gd -Render -ScriptArgs '--no-capture'
```

화면 검사는 비대화형 환경으로 격리된 위 도구를 사용한다. `-FixedFps`는 검사 장면의 시간 간격을 고정한다.
