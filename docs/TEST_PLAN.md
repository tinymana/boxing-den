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
| `tests/run_tests.gd` | **Not run yet** |
| `tools/headless_sim.gd` | **Not run yet** |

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
