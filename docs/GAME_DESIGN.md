# BOXING DEN — Game Design

Source of truth for intent is the master specification from the creative director.
This document records how the first playable interprets it. Major design changes need the creative director's approval.

## Vision

Own a boxing gym. Scout, sign, train and manage boxers through whole careers.
Management depth in the spirit of Football Manager, fight presentation in the spirit of Fight Night,
personal attachment to your athletes in the spirit of Derby Owners Club.

The player never controls punches or movement. Fights are CPU vs CPU. The player's influence is
preparation, tactics, and what they do in the corner during the 60 seconds between rounds.
Watching your boxer fight is the emotional centre of the game.

## Pillars

1. Fully rendered 3D fights.
2. Attribute-driven, intelligent boxing AI.
3. First-person interactive corner between rounds.
4. Deep fighter development over a career.
5. A fictional boxing world that keeps simulating in the background.
6. Photorealistic broadcast presentation.
7. Injuries, fatigue and management decisions have lasting consequences.
8. No real-world licences. Every boxer, organisation and venue is fictional.

## The fight

A fight is a deterministic simulation (`sim/`). The 3D scene only shows what the simulation decided.

- **Distance and footwork.** Each boxer has a preferred distance from style and instructions, closes or
  opens the gap, circles, cuts off the ring or slides off the ropes. Being on the ropes costs defence.
- **Punches.** Jab, cross, lead/rear hook, lead/rear uppercut, body jab, body cross, body hook.
  Each has reach, speed, damage, stamina cost and accuracy. Combinations alternate hands.
- **Defence.** Block, slip, parry, duck, weave. Punching leaves you open, most of all while the hand
  comes back. Making an opponent miss can open a counter, which is more accurate and hits harder.
- **Clinch.** Hurt or exhausted boxers tie up; the referee breaks them.
- **Condition.** Stamina and a shrinking stamina ceiling, head damage, body damage, cuts and bleeding,
  swelling per eye, confidence, composure.
- **Reading the opponent.** Ring intelligence decides how often a boxer notices and attacks a damaged
  body, a swollen eye or a high guard.
- **Endings.** Knockdown and count, KO, referee TKO, doctor stoppage, corner stoppage, decision
  (unanimous, split, majority) or draw.
- **Scoring.** Three official judges score each round on the 10-point must system. Each judge has its
  own weighting of clean punching, damage, aggression, ring generalship and defence, and misses some
  punches, so cards can disagree. A fourth, unofficial broadcast card feeds the on-screen score.
- **Lengths.** 3 (exhibition), 4, 6, 8, 10, 12 rounds.

## Styles in the first playable

- **Out-boxer** (Marcus "The Surgeon" Vale): long, accurate, mobile, counters, light-hitting, average chin.
- **Swarmer** (Teodor "Furnace" Brask): short, heavy-handed, relentless to head and body, iron chin, wild.

Sluggers, counterpunchers, boxer-punchers, defensive specialists and body specialists are data additions
in `data/styles.json` once these two play well.

## The corner — signature feature

At the bell the camera moves to a first-person view of your boxer on the stool. You have 60 seconds
and more to do than time allows.

| Action | Interaction | Effect |
| --- | --- | --- |
| Cut treatment | Hold a cursor steady on highlighted zones | Slows bleeding. The cut stays. |
| Swelling | Timing and pressure meter | Eases the effect of swelling for a while. The swelling stays. |
| Hydration | Short timing press | Small stamina gain |
| Breathing | Rhythm | Composure and a little stamina |
| Motivation | Dialogue choice | Confidence, composure, trust — depends on personality |
| Tactics | Nine sliders | Changes what the boxer tries to do next round |
| Towel | One button | Ends the fight to protect the boxer |

These are abstract game mechanics, not medical procedures. Nothing in the corner removes accumulated damage.

**Tactics:** aggression, punch volume, preferred target, fighting distance, defensive priority,
counterpunching, stamina conservation, knockout urgency, ring positioning.

**Compliance:** discipline, ring intelligence, coachability and trust raise how much of the plan a boxer
carries out; fatigue and being hurt lower it. A wild, exhausted boxer who does not trust you fights his
own fight.

**The doctor** looks at both boxers at the end of the break. A badly bleeding cut that was not treated
gets the fight stopped; the same cut treated well does not. Corner work decides fights.

**The boxer talks.** Lines only fire when they are true in the simulation ("I can't see out of my left eye"
needs a swollen left eye). Each line carries a voice-event id for future voiced delivery.

**Accessibility:** every dexterity action has an auto-assist that gives a solid, not perfect, result.

## Beyond the first playable

Fighter generation, gym management, training, manager skill trees (Cutman, Tactician, Motivator), the living
boxing universe and full broadcast presentation are specified in the master spec and scheduled in
`docs/ROADMAP.md`. None of them exist yet.
