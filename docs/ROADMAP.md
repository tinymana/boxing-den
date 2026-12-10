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

### 1b. 3D fight — running, seen on screen
- [x] Ring and arena from primitives (placeholder; Meshy ring model supplied, not yet used)
- [x] Boxer: the supplied Meshy model, re-skinned onto the Mixamo skeleton in Blender (`blender/build_rig.py`)
- [x] Motion-capture clips for stance, footwork, nine punch types, hit reactions, blocks, knockdown, get-up, victory, defeat (`blender/build_anims.py`, `data/animation_map.json`)
- [x] Punches timed to the simulation's impact tick, with arm IK so the glove meets the head or body
- [x] Two fighters told apart by skin tone, trunks and glove colour (one shared model for now)
- [x] Broadcast cameras and HUD
- [ ] Feet slide a little: clips are in place while the simulation moves the boxer
- [ ] Slips, ducks and weaves use a code-driven lean, not clips
- [ ] Ragdoll: written earlier, currently switched off in favour of the knockdown clips

### 1c. Corner mode — running, seen on screen; minigames not yet played by a person
- [x] First-person corner view with the boxer on the stool, 60-second clock
- [ ] Cut, swelling, hydration and breathing minigames (written; need hands-on play-testing)
- [ ] Motivation choices, tactics panel, towel (written; need play-testing)

### 1d. Flow — runs end to end on the creative director's Mac
- [x] Main menu, exhibition, results screen

### Balance (150 fights, three rounds, after tuning)
Vale 47 %, Brask 43 %, draws 9 %. Vale throws 44 a round and lands 46 %; Brask throws 76 and lands 23 %.
Knockdowns 0.34 a fight, KOs 6 %. Cuts are now rare; the cut minigame needs them a little more often.

### Boxer generator (requested)
The skeleton, clips and fight code do not depend on this one model. A generator needs a base body built for
variation: proportions by blend shape or bone scale, skin tone, hair, face and kit as swappable parts.
Today only skin tone, trunks and glove colour vary.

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

## Boxer bodies (added 9 Dec 2026)

- Four boxer bodies (`assets/models/boxer_asian|black|latino|white.glb`, about 0.9 MB each) built from the
  supplied Meshy rigged models by `blender/build_boxers.py`. Each is re-skinned onto the game's Mixamo
  skeleton and baked to its T-pose, so all bodies play the one clip library carried by `boxer_a.glb`.
- A fighter picks a body with `"appearance": {"model": "<id>"}`; body data is in `data/boxer_models.json`.
  Vale uses `black`, Brask uses `white`. These bodies wear their own painted kit; per-fighter recolouring
  only works on the first body (`boxer_a`).
- Referee rebuilt the same way with his own clips: idle, walk, count, wave-off.
- Not a generator yet: four fixed bodies. Still needed: kit and skin recolouring per body, hair/face
  variation, body-size morphs.

## Broadcast pass (10 Dec 2026)

- `presentation/broadcast_camera.gd` rewritten as a set of broadcast cameras with a director: MAIN (long lens
  from a platform in the stands, tightens when they trade), HIGH WIDE (round start), RINGSIDE (apron operator,
  through the ropes), OVERHEAD, CORNER POST, CLOSE-UP (long-lens single after a big shot), and a low shot on a
  knockdown. Keys 1-6 take a camera by hand, 0 or C gives it back to the director.
- Arena: raked stands, about 4,000 Blender-built spectators in four poses (`blender/build_crowd.py`,
  `assets/models/crowd.glb`) with a red house wash, lighting truss, LED ribbon, haze.
- Canvas: Boxing Den logo in the centre, Tiny Mana Studios logo in the four corners, apron skirt lettering.
- Blood: `fight_scene._blood()` uses the paid Blood & Gore VFX add-on when `addons/blood_vfx` is present. The
  add-on's licence forbids redistribution, so it is git-ignored and must be copied into the project by hand.
- Reference used for staging only (camera positions, framing, lighting): broadcast footage supplied by the
  creative director. No footage, graphics or logos from it are in the game.
- Not done: slow-motion replays, reverse-angle camera, walk-ons, corner-team figures, judges/press row.

## Motion, replays, walk-ons, sound (10 Dec 2026, second pass)

- Feet: planted feet are held in place with leg IK and take a short shuffle step when left behind
  (`FighterRig._lock_feet`). Measured in a headless run: about 0.01-0.05 m/s of slide while planted,
  against 0.65-0.72 m/s before.
- Slips, ducks and weaves now use stretches of the motion-capture dodge clips (`animation_map.json` "evade").
- Clinch: boxers close up chest to chest and wrap their arms with IK; the referee signals the break.
- Slow-motion replay of every knockdown from the ringside camera (`FightScene._start_replay`), using the
  last 7 seconds of recorded poses.
- Introductions: tale of the tape, each boxer walks out of the tunnel and down the aisle while the ring
  announcer introduces him, then both come out of their corners for the bell. Enter skips.
- Arena floor: clear square of floor round the ring behind a crowd barrier, straight floor rows, commentary
  table (three seats) and three judges' tables, entrance tunnel, carpet and ring steps.
- Crowd reacts: `excite` rises on clean shots, knockdowns and the result.
- Announcers: `data/commentary.json` is a three-voice script (main caller, colour, ring announcer) and
  `core/commentary_voice.gd` plays a recorded file for any line that has one. `tools/generate_commentary.py`
  records them with ElevenLabs (voices in `data/voices.json`); about 4,500 characters for the current script.
- Sound effects: `core/sfx_player.gd` plays `audio/sfx/<id>.mp3`; `tools/generate_sfx.py` makes them with
  ElevenLabs from the prompts in `data/sfx.json`.
- Cuts: `damage.cut_chance` 0.012 -> 0.022, so a boxer is cut in roughly half of three-round fights.

### Planned, not built
- Venues by career level, from small halls up to a Las Vegas casino arena, each with its own walk-on
  (lights, music, entourage). The Vegas venue name is still to be chosen: it should be an invented name, not a
  near-copy of a real casino's trademark.
- Referee raising the winner's hand (needs a clip), corner teams, per-boxer entrance music.
- Boxer generator (waiting on plain-kit bodies).

## Third pass (10 Dec 2026): generator, kit recolour, sweat, scorecards, ringside people

- Boxer generator v1: `sim/fighter_generator.gd` makes a boxer from a seed (name, record, 20 attributes, style,
  body, skin tone, trunks/gloves/boots colours, build). Fighter id `gen:<seed>`. Main menu: Exhibition ->
  "GENERATE TWO NEW BOXERS". Four bodies only, so faces repeat; more bodies (or separate heads/hair) are the
  next step for variety.
- Kit recolour on the four bodies: `blender/kit_regions_export.py` + `tools/build_kit_masks.py` make a mask per
  body (trunks, gloves, boots, bare skin); `FighterRig.KIT_SHADER` recolours through it and keeps painted trim.
- Sweat and tiredness: skin goes glossy with a clearcoat as stamina is spent, drips off the chin when soaked,
  sprays when a head shot lands; a tired boxer breathes hard and drops his hands.
- Face damage checked on the new bodies in close-up: swelling shuts the eye, cuts and blood show.
- Scorecards after every round (all judges, every round, totals) before the corner.
- Clinch more likely when tired (`ai.clinch_tired` 0.06 -> 0.12); the referee steps in between to part them.
- Ringside: commentary position with supplied tables, chairs and microphones, a man on the phone, an official,
  a steward; ring announcer model in the ring for introductions and the result. These supplied people are
  static (not rigged), so they do not move. The T-pose tuxedo man is not used for that reason.
- Tests: 27 checks (4 new for the generator).

## Presentation package, metal lettering, rarity, medical (10 Dec 2026, fourth pass)

- Opening package before every fight: studio mark and logo titles ("FIGHT NIGHT"), matchup card, tale of the
  tape, walk-ons with lower-third name straps, gold wipe in and out of replays.
- `tools/build_metal_font.py` turns the supplied glyph artwork into a bitmap font (`boxing_den_metal.fnt`):
  A-Z, 0-9 and common punctuation, headings only; digits 5-9 shifted from red to gold for consistency.
- Title screen uses the supplied clean background and the official studio mark.
- Generator rarity: about 4% of generated boxers are "diamonds in the rough" (raw, short record, one elite gift,
  potential 90+), 14% prospects. `potential`, `rarity`, `gift` are in the generated data for the career mode.
- `sim/medical.gd`: doctor's report after each fight (concussion lay-offs, stitches, orbital, ribs, broken hand)
  with a medical suspension in days, shown on the results screen. Game model, not medical guidance.
- Tests: 28 checks.

## People (10 Dec 2026, fifth pass)

- `blender/build_boxers.py` can now rig an unrigged T-pose person automatically ("person:<id>=file"): joints
  estimated from body proportions, weights by distance to bone. 22 supplied people rigged this way
  (`assets/models/people`, `data/people_models.json`). Rough at close range; fine across the ring.
- `presentation/person_rig.gd`: idle, walk, cheer, hold a round card overhead. Sitting is not usable yet.
- `presentation/ringside_people.gd`: three ring-card girls (one walks a lap with the next round's card during
  the corner break), a three-person entourage walking each boxer down the aisle and standing below his corner,
  officials, security, a standing front row that cheers, four photographers with flashes on knockdowns and at
  the finish, camera crews on platforms. Photographers and camera crews are posed models and do not move.
- Crowd audio: supplied stadium recordings used for the crowd bed (looped), roars and a chant; kept out of the
  public repo with the blood add-on.
- 28 of the 42 "audience - entourage" models are not processed yet.

## Round cards and sponsor boards (10 Dec 2026, sixth pass)

- The 12 supplied round cards (`assets/ui/round_cards`) are carried overhead by a ring-card girl during each
  corner break: a two-sided card at the artwork's own 256:456 proportions with its transparency, chosen from
  the fight's next round, never beyond the scheduled distance. Tests cover 4, 6, 8, 10 and 12-round fights.
- Sponsor boards (`assets/ads`, supplied artwork): on the apron skirt either side of the Boxing Den board, along
  the inside of the crowd barrier, on the commentary table, and as LED strips round the top of the stands.
  Never stretched: each board is as wide as its artwork needs.
- Tests: 30 checks.

## Pass 7: injuries (first version)
- Sim tracks where punches land (eyes, cheeks, nose, lip, ribs, chest; left and right apart). No extra random numbers, so fights replay the same.
- Each body has baked injury maps in its own UV layout (`tools/build_damage_maps.py`, art in `assets/damage/source`), three variants per place (turned, shrunk, shifted) so marks differ fight to fight. One shader draws bruises, cuts, blood, scrapes and scars on any skin tone; six swelling blend shapes.
- Corner: treating a cut dries the blood but the cut stays; ice eases swelling.
- Career: `user://boxer_history.json` keeps each boxer's marks; they heal between fights (taken as 56 days apart until career mode sets dates) and bad cuts scar for good. Generated veterans start with scars.
- `--reduced-injuries` shows no blood (no menu switch yet).
- Check with `tests/damage_view.tscn` (`--bodies=`, `--levels=`, `--dry`, `--scars`, `--vary`).
- Not done: marks are low resolution up close (1024 px body textures) and look painted rather than photographic; height sheets are not used as normal maps; body bruises not checked in a render; nothing seen in motion.

## Pass 8: play-test feedback (10 Dec)
- Movement: boxers no longer glide non-stop. They set their feet, step, set again (was moving 100% of the time, now about half); no settling on the ropes. Rebalanced: 200 fights Vale 49.5%, Brask 39%, draws 11.5%.
- Collision: bodies are stood further apart at close range and chests/heads push each other out; bodies clamped inside the ropes.
- Referee: stands and watches until his view is bad, keeps about 2.6 m, side-steps (new strafe clips), slightly smaller. Leg skin weights repaired (`tools/fix_leg_weights.py`) on referee and boxers.
- Walk to the ring uses a real walk clip at matched speed.
- Sweat: smaller droplets, far less gloss.
- Crowd: seats flip between two ends of motion-captured claps and cheers when the house is up (`blender/build_crowd.py`); ringside people use the new clips.
- End of fight: both men to the centre with the referee, cards read one at a time, verdict, then the hand is raised. Close decisions can set off words between the camps.
- Music (autoload `Music`, `audio/music`, not in the repo): menu, intro, walk-outs, decision, result. None during rounds.
- Not done: press conference, weigh-in; footwork still built from a handful of step clips; nothing here has been watched in motion by me.

## Pass 9: weigh-in (first version)
- `presentation/weigh_in.tscn`: stage, scale, announcer, both camps, press. Each boxer walks to the scale, the reading settles, the weight is called, he flexes; then the face-off, and in heated match-ups a shove with both camps piling in. Runs before the fight from the menu; Enter skips; `--skip-weighin` bypasses it.
- `sim/weigh_in.gd`: division from the heavier boxer, official weights from the fight seed, 6% chance of missing weight.
- Not done: missing weight has no effect on the fight; boxers weigh in wearing gloves and fight kit; the hall is placeholder boxes and boards; press conference not started; none of it seen in motion.
