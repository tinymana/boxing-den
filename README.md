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
| Deterministic fight simulation, boxing AI, judges | Running; 23 of 23 tests pass in Godot 4.7.2; balance in progress |
| Corner effects, CPU corner, fighter dialogue logic | Running, tested |
| Batch runner and automated tests | Running (`tests/dev_report.tscn` in the editor) |
| Launch website | First version in `website/` |
| 3D ring, placeholder fighters, animation, broadcast camera | Written, **not yet run** |
| Corner mode UI and minigames | Written, **not yet run** |
| Menus and results screen | Written, **not yet run** |

## Running the simulation without graphics

```
godot --headless --import
godot --headless -s tests/run_tests.gd
godot --headless -s tools/headless_sim.gd -- --fights 500 --seed 1 --rounds 3
```

## Layout

```
sim/          fight simulation, AI, judges (no rendering, no UI)
corner/       corner rules, fighter dialogue, corner screen and minigames
presentation/ 3D fight: ring, placeholder fighters, cameras, HUD
ui/           main menu, results, shared look
core/         autoloads: game state, audio event bus
data/       balance values, styles, fighters, dialogue (all tunable, nothing hardcoded)
tools/      headless batch runner
tests/      automated simulation tests
blender/    Blender Python scripts for the asset pipeline
docs/       design, architecture, roadmap, asset spec, test plan
```
