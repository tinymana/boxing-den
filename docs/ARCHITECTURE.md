# BOXING DEN — Architecture

## The one rule

**The simulation decides; everything else watches.**
`sim/` has no nodes, no scenes, no cameras, no audio, no input. It advances in fixed 0.1 s ticks and emits
plain event dictionaries. The 3D fight, the headless batch runner, the tests and the future background
league all drive the same `FightSim` class.

```
            data/*.json (balance, styles, fighters, dialogue)
                              │
                         SimConfig
                              │
   BoxingAI ──decision──▶  FightSim  ◀── CornerEffects (between rounds)
                              │
                     events + fighter state
          ┌───────────────────┼─────────────────────┐
   3D presentation      headless runner         tests
   (animation, camera,  (tools/)                (tests/)
    HUD, audio events)
```

## Modules

| Module | Folder | State |
| --- | --- | --- |
| Fight simulation | `sim/fight_sim.gd`, `fighter_state.gd`, `judge.gd` | Written, not yet run |
| Boxing AI | `sim/boxing_ai.gd` | Written, not yet run |
| Fighter database | `sim/fighter_profile.gd`, `data/fighters/` | Two hand-written fighters; generator later |
| Corner rules | `corner/corner_effects.gd`, `fighter_dialogue.gd` | Written, not yet run |
| Corner minigames (UI) | `corner/` | Not started |
| Animation controller | `presentation/` | Not started |
| Broadcast presentation | `presentation/` | Not started |
| Audio events | `presentation/` | Not started |
| User interface | `ui/` | Not started |
| Career, gym, training, league, save/load | — | Not started |

## Determinism

- One seeded `RandomNumberGenerator` drives the fight. Each judge has its own seeded stream so judging
  never disturbs the fight's random sequence.
- Fighters act in alternating order each tick, so neither corner has a standing advantage.
- Every event is folded into a rolling checksum. Same seed and same corner inputs must give the same checksum.
- Presentation may interpolate, slow down or replay, but never feeds anything back except through the
  corner API (`tactics`, `CornerEffects`, `start_next_round`, `throw_towel`).

## Fight flow

`PRE_FIGHT → ROUND ⇄ COUNT → BREAK → ROUND … → FINISHED`

- `step()` advances one tick in `ROUND` or `COUNT`.
- At the bell the sim scores the round, applies stool recovery and waits in `BREAK`.
- The corner changes `fighters[n].tactics` and calls `CornerEffects`. `start_next_round()` runs the doctor
  check and rings the bell.
- `run_to_end()` plays a whole fight with CPU corners. This is the path background fights will use.

## Events

`round_start`, `punch_start`, `punch_result` (landed / blocked / slipped / parried / ducked / weaved / missed,
with damage, target, side, counter, hurt, cut), `clinch`, `break`, `knockdown`, `count`, `getup`, `resume`,
`round_end` (all cards), `break_start`, `fight_end`. Each carries `tick`, `round`, `time`.

The animation controller will map events to clips; commentary and audio will subscribe to the same stream.

## Data, not code

- `data/balance.json` — every tuning value, including punches, judges and motivation tables.
- `data/styles.json` — style tendencies and punch mixes.
- `data/fighters/*.json` — fighter identities and attributes.
- `data/dialogue.json` — corner lines and voice-event ids.

No fighter, organisation or career event is named in code.

## Planned, not built

- **Save/load:** versioned JSON with a `version` field and migration functions.
- **League simulation:** calls `FightSim.run_to_end()` with `keep_events = false`; no rendering.
- **Voice:** an audio event bus that receives `voice_event` ids; a provider (recorded or generated) plugs in behind it.
