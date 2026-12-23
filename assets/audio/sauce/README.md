# Sauce foley

The synthesized mono PCM clips come from `tools/sfx/sauce.py` and `tools/sfx/combat.py`. Rebuild those with `python tools/sfx/build_all.py` (needs numpy, scipy, soundfile, matplotlib), then reopen the project in Godot so it reimports them.

Three effects come from [Wyzowl SFX Kit 1.0.0](https://github.com/wyzowl/sfx-kit/tree/92780e7ab0cdfb557497a988089c47f46e8c7412) (CC0 1.0). All keep the original speed and 48 kHz sample rate. The first two use 16-bit PCM.

- `part_equip.wav` uses `mechanical-latch-heavy` (+3 dB) for local nozzle changes.
- `../combat/donut_burst.wav` uses `appear-burst` (+1.5 dB) for the Texas donut explosion.
- `../item_pickup.wav` uses a filtered 130 ms excerpt of `foley-fabric-slide` in 24-bit PCM. Keep normalization and trimming off so the quiet sleeve sound starts 250 ms into the pickup, as the hands pull back.

- `start` / `spray_loop` / `end`: squeeze onset, continuous nozzle flow, release.
- `contact`: first contact and stronger threshold accents: one heavy "철벅" (`slosh`).
- `contact_loop`: the stream landing on a live enemy, "철벅철벅": irregular wet slaps over sauce sloshing down the body.
- `splat_1..3`: randomized sustained impacts, each a "철벅" of a different weight.
- `defeat`: longer, lower impact for the collapse.
- `air_puff_1..3`: an empty bottle coughing air (each under 0.11 s, because it repeats every 0.12 s).

Each projectile plays one clip. In `combat.py`, `sauce_jet` uses the continuous spray's wet texture, a low pressure pulse under the first glob and two smaller pops as the nozzle closes.

- `shot_burst` fits one 96 ms squeeze into each 100 ms firing interval.
- `mortar` adds a hollow gulp and a rising spray.
- `cannon` pushes two heavy globs out in one long squeeze.
- `shot_sniper` layers a deep pressure pulse and a low wet gulp under the fast jet, which tapers into fine droplets.

To rebuild just these four, run `python combat.py sauce/shot_burst sauce/mortar sauce/cannon sauce/shot_sniper` in `tools/sfx/` and copy the four WAVs from `out/sauce/` here.

Godot configures loop points on per-world copies of the loop resources. `M` mutes all audio.
