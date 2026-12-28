"""Sauce IT! 효과음을 전부 다시 만든다. 녹음 샘플 없이 물리 모델로 합성한다.

필요한 것: Python 3.9 이상, numpy, scipy, soundfile, matplotlib(검사용 그림).
    pip install numpy scipy soundfile matplotlib

이 폴더에서 실행한다.
    python build_all.py            # out/에 만들고 게임 폴더의 자리에 덮어쓴다
    python build_all.py --no-copy  # out/에만 만든다
각 스크립트는 out/에 WAV를, 이 폴더에 파형·스펙트로그램 그림(*_sheet.png)을 남긴다.
스크립트 하나만 돌릴 수도 있다(combat.py는 이름을 주면 그것만 만든다: python combat.py boss/roar. 그 앞의
소리도 계산은 하므로 통째로 만들 때와 같은 파일이 나온다).
복사한 뒤 Godot 에디터를 열면 바뀐 소리를 다시 가져온다.

- sfx.py: 공통 도구(잡음, 필터, 거품·모드 합성, 공간감, 음량 맞추기, 검사 그림)
- voice.py: 사람 목소리(성대 펄스와 모음 포먼트)
- sauce.py: 소스 병(누르기, 분사, 놓기, 맞는 소리, 쓰러지는 소리, 바닥난 병의 공기)
- intro.py: 토마티나 오프닝(군중, 호스, 트럭 엔진, 짐칸 걸쇠, 토마토 울음, 숨소리)
- misc.py: 동전, 토스터, 스튜, 튜토리얼 발소리·충돌, 토마토 폭발, 승합차 경적
- combat.py: 파츠 발사음, 적의 공격 준비, 호스, 치즈 줄, 보스, 토마티나·튜토리얼 사건음
- livestock.py: 텍사스 2구역 가축 대표들의 목소리(돼지 꿀꿀·퉤·꺼억·씹기, 닭, 소)와 접시 내려놓는 소리
"""
import os
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
SCRIPTS = ["sauce.py", "intro.py", "misc.py", "combat.py", "livestock.py"]


def destinations() -> dict:
    m = {}
    for k in ["spray_loop", "contact_loop", "start", "end", "contact", "splat_1", "splat_2", "splat_3",
              "defeat", "air_puff_1", "air_puff_2", "air_puff_3"]:
        m[f"out/{k}.wav"] = f"assets/audio/sauce/{k}.wav"
    for k in ["shot_burst", "shot_sniper", "cannon", "mortar"]:
        m[f"out/sauce/{k}.wav"] = f"assets/audio/sauce/{k}.wav"
    for k in ["lever", "win_small", "jackpot"]:
        m[f"out/{k}.wav"] = f"assets/audio/slot/{k}.wav"
    for k in ["crowd", "hose", "bongo_engine", "bongo_latch", "tomato_growl", "panic_breath"]:
        m[f"out/{k}.wav"] = f"assets/audio/tomatina_intro/{k}.wav"
    m["out/stew_simmer.wav"] = "assets/props/Stage3_TexasFair/RationStation/stew_simmer.wav"
    for d in ["combat", "boss", "tomatina", "tutorial", "livestock"]:
        folder = HERE / "out" / d
        if folder.is_dir():
            for f in sorted(os.listdir(folder)):
                m[f"out/{d}/{f}"] = f"assets/audio/{d}/{f}"
    m["out/tutorial_stomp.wav"] = "assets/audio/tutorial/stomp.wav"
    m["out/tutorial_wedge.wav"] = "assets/audio/tutorial/wedge_slam.wav"
    m["out/barricade_smash.wav"] = "assets/audio/tutorial/barricade_smash.wav"
    m["out/toast_pop.wav"] = "assets/audio/tutorial/toast_pop.wav"
    m["out/tomato_blast.wav"] = "assets/audio/combat/tomato_blast.wav"
    m["out/truck_horn.wav"] = "assets/audio/tomatina/truck_horn.wav"
    return m


def main() -> None:
    for script in SCRIPTS:
        print("==", script, flush=True)
        subprocess.run([sys.executable, script], cwd=HERE, check=True)
    if "--no-copy" in sys.argv:
        return
    for src, dst in destinations().items():
        target = PROJECT / dst
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(HERE / src, target)
        print(dst)


if __name__ == "__main__":
    main()
