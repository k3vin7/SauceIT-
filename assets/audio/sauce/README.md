# Sauce foley

Original mono PCM clips, synthesized from physical models by `tools/sfx/sauce.py` (no recorded samples). Rebuild every sound effect with `python tools/sfx/build_all.py` (needs numpy, scipy, soundfile, matplotlib), then reopen the project in Godot so it reimports them.

- `start` / `spray_loop` / `end`: squeeze onset, continuous nozzle flow, release.
- `contact`: first contact and stronger threshold accents: one heavy "철벅" (`slosh`).
- `contact_loop`: the stream landing on a live enemy, "철벅철벅": irregular wet slaps over sauce sloshing down the body.
- `splat_1..3`: randomized sustained impacts, each a "철벅" of a different weight.
- `defeat`: longer, lower impact for the collapse.
- `air_puff_1..3`: an empty bottle coughing air (each under 0.11 s, because it repeats every 0.12 s).
- `shot_burst` / `shot_sniper`: the burst valve and the sniper nozzle squirting one gob of sauce (`tools/sfx/combat.py`,
  `squirt_shot`): air spitting out first, the thick sauce splurting through the lip, the valve closing on a last pop.
  Not gunshots: no crack and no room tail.
- `cannon` / `mortar`: the other parts' launch reports.

Godot configures loop points on per-world copies of the loop resources. `M` mutes all audio.
