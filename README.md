# BOXING DEN

*Champions aren't born. They're built.*

Professional boxing management RPG and 3D sports simulation by Tiny Mana Studios.
Godot 4.x, GDScript, Blender → glTF → Godot. PC first, single-player.

You run the gym and work the corner. You never throw a punch: every fight is CPU vs CPU,
and you shape it through preparation, tactics and corner work between rounds.

## Status

First playable milestone, in progress. See `docs/ROADMAP.md` for exactly what exists and what does not.

| Area | State |
| --- | --- |
| Deterministic fight simulation, boxing AI, judges | Written, **not yet run** (see `docs/TEST_PLAN.md`) |
| Corner effects, CPU corner, fighter dialogue logic | Written, **not yet run** |
| Headless batch runner and automated tests | Written, **not yet run** |
| 3D ring, fighters, animation, broadcast camera | Not started |
| Corner mode UI and minigames | Not started |
| Menus and results screen | Not started |

## Running the simulation without graphics

```
godot --headless --import
godot --headless -s tests/run_tests.gd
godot --headless -s tools/headless_sim.gd -- --fights 500 --seed 1 --rounds 3
```

## Layout

```
sim/        fight simulation, AI, judges (no rendering, no UI)
corner/     corner-work rules and fighter dialogue (logic only so far)
data/       balance values, styles, fighters, dialogue (all tunable, nothing hardcoded)
tools/      headless batch runner
tests/      automated simulation tests
blender/    Blender Python scripts for the asset pipeline
docs/       design, architecture, roadmap, asset spec, test plan
```
