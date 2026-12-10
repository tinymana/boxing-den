# BOXING DEN — Roadmap

Small, testable milestones. A box is ticked only when the thing has been run and checked.

## Milestone 1 — First playable (current)

Goal: watching two AI boxers fight is entertaining, and corner decisions measurably change fights.

### 1a. Simulation core
- [ ] Deterministic tick simulation — *written, not yet run*
- [ ] Two styles (out-boxer, swarmer) — *written, not yet run*
- [ ] Stamina, damage, cuts, swelling, knockdowns, stoppages — *written, not yet run*
- [ ] Three judges, 10-point must — *written, not yet run*
- [ ] Tactics with compliance — *written, not yet run*
- [ ] Corner effect rules, CPU corner, dialogue logic — *written, not yet run*
- [ ] Headless runner and automated tests — *written, not yet run*
- [ ] Balance pass using the headless runner — *blocked until the engine can be run*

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

- The simulation has been syntax-checked but not executed, because the Godot engine has not been run in the
  build environment yet. Balance numbers in `data/balance.json` are first estimates.
- No animations or character models exist. See `docs/ASSET_MANIFEST.json`.
