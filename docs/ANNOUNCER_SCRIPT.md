# BOXING DEN announcer script

Three voices: **CALLER** (main play-by-play), **COLOUR** (analyst), **RING** (ring announcer).
`{a}` = the boxer who landed, `{d}` = the boxer on the receiving end, `{w}` = winner, `{n}` = round number, `{full}` = full name, `{nick}` = nickname. Edit the lines in `data/commentary.json`, then run `python3 tools/generate_commentary.py` to record them.

## Opening
- **CALLER:** Good evening and welcome to Boxing Den. We are moments away.
- **CALLER:** Welcome to ringside. This one has been a long time coming.

Colour answers:
- **COLOUR:** Two very different styles tonight. I can't wait.
- **COLOUR:** Somebody's plan is going to fall apart in there.

## Round start
- **CALLER:** Round {n}. Here we go.
- **CALLER:** Round {n} is under way.
- **CALLER:** Seconds out, round {n}.

## Big shot lands
- **CALLER:** Big shot from {a}!
- **CALLER:** {a} lands clean!
- **CALLER:** That one snapped {d}'s head back.
- **CALLER:** Flush from {a}.
- **CALLER:** Oh, what a shot by {a}!
- **CALLER:** {a} gets through!

Colour answers:
- **COLOUR:** He felt that one.
- **COLOUR:** That's the punch they worked on in camp.
- **COLOUR:** You can't take many of those.
- **COLOUR:** Right on the button.

## Counter punch
- **CALLER:** Beautiful counter by {a}.
- **CALLER:** {d} missed and paid for it.
- **CALLER:** {a} was waiting for that.

Colour answers:
- **COLOUR:** That's timing. You can't teach that.
- **COLOUR:** He set that trap two rounds ago.

## Body shot
- **CALLER:** {a} digs to the body.
- **CALLER:** That body shot took something out of {d}.
- **CALLER:** {a} is investing downstairs.

Colour answers:
- **COLOUR:** Those pay off late.
- **COLOUR:** Watch his hands start to drop now.

## Boxer hurt
- **CALLER:** {d} is hurt!
- **CALLER:** {d}'s legs have gone!
- **CALLER:** {a} has him in trouble!
- **CALLER:** {d} is in real trouble here!

Colour answers:
- **COLOUR:** He needs to hold on!
- **COLOUR:** Tie him up! Tie him up!
- **COLOUR:** This could be over right now.

## Knockdown
- **CALLER:** Down goes {d}!
- **CALLER:** {d} is on the canvas!
- **CALLER:** {a} puts him down!
- **CALLER:** He's down! {d} is down!

Colour answers:
- **COLOUR:** He never saw it coming.
- **COLOUR:** What a shot. Can he get up?
- **COLOUR:** That was all leverage.

## Beats the count
- **CALLER:** {d} beats the count.
- **CALLER:** {d} is up. Can he hold on?
- **CALLER:** He's up, and the referee takes a long look.

## Replay
- **CALLER:** Let's see that again.
- **CALLER:** Here's another look.
- **CALLER:** Watch this one more time.

Colour answers:
- **COLOUR:** Look at the feet. He was set, and he let it go.
- **COLOUR:** See how he drops his hand? That's the opening.
- **COLOUR:** Perfect placement. Nothing he could do.

## Cut opens
- **CALLER:** There's a cut on {d}.
- **CALLER:** {d} is bleeding. The corner has work to do.
- **CALLER:** That's opened up a cut on {d}.

Colour answers:
- **COLOUR:** That's a job for the cutman between rounds.
- **COLOUR:** If that gets worse the doctor will want a look.

## Clinch
- **CALLER:** {a} ties him up.
- **CALLER:** They're tangled up. The referee steps in.
- **CALLER:** {a} holds on.

## Makes him miss
- **CALLER:** {d} makes him miss.
- **CALLER:** Nothing but air for {a}.
- **CALLER:** Lovely head movement from {d}.

## Quiet spell
- **CALLER:** Both men taking a breath here.
- **CALLER:** A feeling-out spell now.
- **COLOUR:** The jab is deciding this so far.
- **COLOUR:** Whoever controls the centre controls this fight.
- **COLOUR:** This pace suits the boxer, not the puncher.
- **COLOUR:** The corners will have plenty to say after this one.
- **CALLER:** They circle. Nobody wants to make the mistake.
- **COLOUR:** Watch the feet. That tells you who is comfortable.

## End of round
- **CALLER:** That's the bell.
- **CALLER:** End of the round.
- **CALLER:** The bell ends round {n}.

Colour answers:
- **COLOUR:** Close round. Hard one to score.
- **COLOUR:** I think that one was clear.
- **COLOUR:** Big minute coming up in the corners.

## Ring announcer: first boxer
- **RING:** Introducing first, fighting out of the blue corner: {nick}, {full}!

## Ring announcer: second boxer
- **RING:** And his opponent, across the ring in the red corner: {nick}, {full}!

## Knockout finish
- **CALLER:** It's all over! {w} wins by knockout!
- **CALLER:** The referee has seen enough! {w} wins it!

## Goes to the cards
- **CALLER:** That's the final bell. We go to the scorecards.
- **CALLER:** It goes the distance. Over to the judges.

## Goes to the cards (draw)
- **CALLER:** That's the final bell. We go to the scorecards.

## Ring announcer: knockout
- **RING:** Ladies and gentlemen, the referee stops the contest. Your winner, by knockout: {full}!

## Ring announcer: unanimous
- **RING:** Ladies and gentlemen, we go to the scorecards. Your winner, by unanimous decision: {full}!

## Ring announcer: split
- **RING:** Ladies and gentlemen, we have a split decision. Your winner: {full}!

## Ring announcer: majority
- **RING:** Ladies and gentlemen, by majority decision, your winner: {full}!

## Ring announcer: draw
- **RING:** Ladies and gentlemen, the judges score this contest a draw!

## After the result
- **COLOUR:** What a performance.
- **COLOUR:** Nobody can argue with that.
- **COLOUR:** We'll be talking about this one for a while.
