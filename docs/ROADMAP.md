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

### 1b. 3D fight
- [ ] Ring, arena lighting
- [ ] Two placeholder fighters (clearly placeholders, not production assets)
- [ ] Punch, defence, hit-reaction, knockdown and get-up animation driven by sim events
- [ ] Broadcast camera
- [ ] HUD: timer, round, stamina, punch stats, unofficial card

### 1c. Corner mode
- [ ] First-person corner view, 60-second clock
- [ ] Cut treatment minigame
- [ ] Breathing minigame
- [ ] Swelling and hydration minigames
- [ ] Motivation choices
- [ ] Tactics panel
- [ ] Towel
- [ ] Auto-assist

### 1d. Flow
- [ ] Main menu (only Exhibition Fight, Settings and Exit active)
- [ ] Three-round exhibition
- [ ] Results screen with scorecards and punch stats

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
