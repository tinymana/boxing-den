# BOXING DEN — Test Plan

## How to run

```
godot --headless --import
godot --headless -s tests/run_tests.gd          # exit code 0 = pass
godot --headless -s tools/headless_sim.gd -- --fights 500 --seed 1
```

Or, without a terminal: open `tests/dev_report.tscn` in the Godot editor and press F6. It runs the tests and
200 fights, shows the result and writes it to `test_output/report.txt`.

## Actual results so far

| Check | Result |
| --- | --- |
| GDScript syntax (gdparse) on every script | Pass |
| JSON data files parse | Pass |
| Simulation tests, run in the Godot 4.7.2 editor through `tests/dev_report.tscn` (2026-12-09) | **23 passed, 0 failed** |
| 200-fight batch, same run | Completed in 53.8 s (3.7 fights/s in an editor debug run) |
| Tests and batch after the first balance change | **Not run yet** |
| Website in a headless browser at 1440 px and 390 px | No console errors, no horizontal overflow, corner demo plays through |
| `blender/validate_and_export.py` | Not run against Blender yet |

### Batch run 1 (before any tuning), seeds 1–200, three rounds

| Measure | Result | Target |
| --- | --- | --- |
| Vale wins / Brask wins / draws | 47.5 % / 39.5 % / 13 % | 40–60 % each, draws under 10 % |
| Doctor stoppages | 31.5 % | far too high |
| KOs | 11.5 % | fine |
| Knockdowns per fight | 0.34 | 0.3–0.7 |
| Vale per round | 59 thrown, 36 landed (61 %) | connect rate too high |
| Brask per round | 105 thrown, 25.5 landed (24 %) | volume too high |

Measured tactic effects from the tests: "stay busy" 71.6 vs 38.3 punches thrown per round; "target the body"
6.2 vs 2.1 body punches landed; "fight inside" 127 vs 83 pressure ticks.

**Balance change 1** (in `data/balance.json`, not yet re-measured): lower base accuracy and rating spread, smaller
openings while punching, lower attack rates and slower decisions, fewer cuts and much slower bleeding, narrower
even-round band.

Known issue: 3.7 fights/s is too slow for a 2,000-boxer world. The simulation needs its config lookups cached
before the league milestone.

## Automated tests (`tests/run_tests.gd`)

1. Same seed gives the identical fight (checksum and result).
2. Different seeds give different fights.
3. Every fight reaches a result; every scored round has a 10 and nothing under 6.
4. 4, 6, 8, 10 and 12-round fights finish.
5. Stamina, damage and ring position stay in bounds over 12 rounds.
6. Tactics change behaviour: "stay busy" raises punches thrown, "target the body" raises body punches
   landed, "fight inside" raises forward pressure.
7. Compliance: a tired boxer who distrusts the corner follows less of the plan.
8. Corner effects: cut treatment slows bleeding but the cut remains; poor treatment helps less; swelling
   work eases the effect only; hydration is small and capped; breathing raises composure; the same speech
   lands differently by personality.
9. Corner work can save a fight: an untreated bad cut is stopped by the doctor, the same cut treated is not.
10. The towel ends the fight for the other boxer.
11. Corner dialogue only says what is true.

## Balance targets for the headless runner (three-round exhibition)

First estimates to tune towards; none measured yet.

| Measure | Target |
| --- | --- |
| Punches thrown per round | Out-boxer 45–65, swarmer 60–85 |
| Connect rate | 25–40 % |
| Knockdowns per fight | 0.3–0.7 |
| Stoppages | 15–30 % of fights |
| Win split between the two exhibition boxers | Within 40–60 % |
| Draws | Under 10 % |

## Manual checks once the 3D fight exists

- Boxers visibly manage distance; the swarmer walks the out-boxer down, the out-boxer circles.
- Punches read clearly; hits, blocks and slips look different.
- Knockdown, count and get-up read without the HUD.
- Changing tactics in the corner visibly changes the next round.
- The corner clock forces choices: you cannot do everything.
