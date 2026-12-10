# BOXING DEN — Roadmap

Small, testable milestones. A box is ticked only when the thing has been run and checked.

## Milestone 1 — First playable (current)

Goal: watching two AI boxers fight is entertaining, and corner decisions measurably change fights.

### 1a. Simulation core
- [x] Deterministic tick simulation — tests pass in Godot 4.7.2
- [x] Two styles (out-boxer, swarmer) — tests pass in Godot 4.7.2
- [x] Stamina, damage, cuts, swelling, knockdowns, stoppages — tests pass in Godot 4.7.2
- [x] Three judges, 10-point must — tests pass in Godot 4.7.2
- [x] Tactics with compliance — tests pass in Godot 4.7.2
- [x] Corner effect rules, CPU corner, dialogue logic — tests pass in Godot 4.7.2
- [x] Headless runner and automated tests — tests pass in Godot 4.7.2
- [ ] Balance pass — first batch measured, first change made, not yet re-measured (see TEST_PLAN.md)

### 1b. 3D fight — written, not yet run
- [ ] Ring and arena lighting from primitives (`presentation/ring_builder.gd`)
- [ ] Two placeholder fighters, animated in code with IK (`presentation/fighter_rig.gd`). Placeholders, not production assets.
- [ ] Punches, defence, hit reactions, clinch, knockdown and get-up driven by sim events
- [ ] Broadcast cameras: wide, ringside, close-up on knockdowns
- [ ] HUD: clock, round, stamina, punch counts, unofficial card, commentary text

### 1c. Corner mode — written, not yet run
- [ ] First-person corner view, 60-second real-time clock
- [ ] Cut, swelling, hydration and breathing minigames, each with auto-assist
- [ ] Motivation choices, tactics panel (nine sliders), towel
- [ ] Fighter dialogue and voice-event requests through `AudioEvents`

### 1d. Flow — written, not yet run
- [ ] Main menu (only Exhibition and Exit active; the rest greyed out)
- [ ] Three-round exhibition, choose your corner
- [ ] Results screen with scorecards and punch stats

"Written, not yet run" means exactly that: the scripts parse, but nobody has seen them on screen yet.
`tools/dev_agent.tscn` is a developer helper: while it is running in Godot it lets test runs and screenshots
be started from files in `test_output/agent/`, so the editor does not have to be clicked for every run.

## Later milestones (order may change)

2. **Fight quality:** remaining styles, real animation set from Blender, commentary events, replays, entrances.
3. **Fighters:** procedural generation, appearance variation, ageing, attribute growth and decline.
4. **Gym:** finances, staff, contracts, scouting, training camps, recovery.
5. **Manager RPG:** experience and the Cutman, Tactician and Motivator trees.
6. **World:** 17 divisions, about 2,000 boxers, four sanctioning bodies, rankings, titles, rival gyms, Hall of Fame.
7. **Presentation:** photoreal characters, arenas, full broadcast package, voiced corner lines.

## Known blockers

- Balance: doctor stoppages, connect rate and punch volume were off in the first measured batch. One change
  is in; it has not been re-measured.
- Simulation speed (3.7 fights/s in the editor) needs work before the league milestone.
- No animations or character models exist. See `docs/ASSET_MANIFEST.json`.
- The website has no in-game screenshots because there is no 3D fight yet.
