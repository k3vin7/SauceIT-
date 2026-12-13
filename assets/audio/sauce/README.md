# Sauce foley

Original mono PCM clips, synthesized from physical models by `tools/sfx/sauce.py` (no recorded samples). Rebuild every sound effect with `python tools/sfx/build_all.py` (needs numpy, scipy, soundfile, matplotlib), then reopen the project in Godot so it reimports them.

- `start` / `spray_loop` / `end`: squeeze onset, continuous nozzle flow, release.
- `contact`: first contact and stronger threshold accents.
- `contact_loop`: lower, denser liquid texture while landing on a live enemy.
- `splat_1..3`: randomized sustained impacts.
- `defeat`: longer, lower impact for the collapse.
- `air_puff_1..3`: an empty bottle coughing air (each under 0.11 s, because it repeats every 0.12 s).
- `shot_burst` / `shot_sniper` / `cannon` / `mortar`: the nozzle parts' launch reports.

Godot configures loop points on per-world copies of the loop resources. `M` mutes all audio.
