# The ending: the bell, the festival, Rowan's walk

Status: approved 2026-12-27. **All 7 phases are built** (branch `old-town`); all seen in pictures from the game, none of it played or released.

The user's goals: about **20 hours** to the ending; an ending that pays off the work; a world people
want to stay in and come back to. Order agreed: this plan first, then daily requests from villagers, then
seasons. Each of those gets its own plan.

## In short

The great bell of the clock tower has been silent since the town emptied. You find its three
lost pieces, Greta casts it anew at the Crystal Forge, and the town hangs it. Three days later the
Lantern Festival fills the square, and you ring the bell for the first time. The next morning Old Rowan walks
you round the places he showed you on your first day. Then you carry on, in a town that rings at noon and dusk.

## Rules

1. **Nothing ends.** No "the end" screen that throws you out. You wake up the next day and play on.
2. **Nothing can be missed.** The festival waits for you. Each piece stays where it is until found.
3. **It shows your town.** What people say and what stands on the square come from what you built.
4. **It follows progress, not the calendar.** When seasons come, the festival takes on the season it falls in.
5. **Old saves can do it.** Someone with the whole town restored can start the bell at once.
6. **Valley only.** Hearthvale has no clock tower and stays as it is.

## The story, hour by hour

| About | What happens | What it needs |
|---|---|---|
| 2-3 h | The mayor points at the empty belfry: "She had a voice you could hear at the pass." The noticeboard gets a page of its own, **The bell**. | Town hall mended (tier 2) |
| 4-6 h | **The clapper**, in the haven at the Pinewood's heart. | Finding the haven; any tools |
| 7-10 h | **The crown** (the loop it hangs by), in the cave under the canyon's middle mesa. | A copper pickaxe |
| 11-14 h | **The rim**, with the maker's words on it, in the Frost Vault behind Frostveil's falls. | An iron pickaxe |
| 15-17 h | **The casting** at Greta's forge. | All three pieces, the Crystal Forge, the metal |
| 17-18 h | **The hanging**: a frame and a rope for the belfry. | A noticeboard project |
| 18-20 h | Three days of preparations, then **the Lantern Festival**. | All eight buildings mended |
| The next morning | **Rowan's walk.** | |

The hours are targets, not measurements. Phase 7 measured them: they come much sooner (see phase 7).

## 1. The bell

- **The pieces** are big, old bronze things you see and pick up. They aren't satchel items to stack. A found
  piece goes to Greta's yard, where it stands on show until the casting.
- **Clues, not markers.** Each piece has a clue on the board's page and a villager who knows more: Bram about the
  forest, Edda about the canyon, Ollie about the falls. After a while without finding
  it, the clue gets plainer, and at last the map shows the area.
- **Each find tells a bit of what happened** to the town, in two or three lines. Why it emptied is written once,
  gently: the road over the pass closed, trade stopped, people left one by one. No villain.
- **The casting** is a bigger cousin of the forge moment (`forge_cutscene.gd`): evening, the villagers
  gathered, the pour, the mould broken open. Proposed cost: 40 copper, 10 gold, 4 crystal, 20 coal.
- **The maker's words** get one new line. You pick it from three; it shows on the bell from then on.
- **Afterwards** it hangs in the tower, moves when it rings, and carries over the whole valley, softer with
  distance.

## 2. The Lantern Festival

- **Getting ready, three days.** The first morning the mayor announces it. Each day the square changes: lantern
  strings, then tables and flags, then the stage. Three small jobs for you, each about ten minutes and
  each optional: bring fish for the fisher's grill, wheat for Rosa's bread, logs for the bonfire.
- **The evening.** It starts when you come to the square after dusk on the third day. If you sleep or stay away, it
  is held the next evening instead. The clock holds at blue hour until you've rung the bell.
  1. The lanterns are lit, street by street, towards the square.
  2. Music, dancing, open stalls, dice. Walk about as long as you like.
  3. Each of the villagers thanks you for something you really did (the first repair, the canyon hut, the dog).
  4. The mayor's speech, short and slightly pompous. Then the rope is yours: **you ring the bell.**
  5. As it rings, everyone sets a paper lantern on the river, and they drift down under the bridge.
- **People:** about 40 on the square (25 on a market day now). The far ones move less often, as they do already.

## 3. Rowan's walk

- The next morning Rowan is at your door. He left after the tour on day one; the bell brought him back.
- He walks the tour's stops again: the grove, the rocks, the river, the smithy, the board, the market.
  About five minutes, at your pace, and you can say "later".
- **Then and now.** At the smithy, the board and the market he holds up a drawing of how it looked when you came.
  They are made once from the faded town, so old saves have them too.
- It ends on the bench at the lookout, over the whole valley. He says the valley is in good hands, and leaves you
  **his crook**, which hangs on your trophy wall. The credits can play here, quietly, over the view, and only
  if you stay seated.

## 4. The day after

- The bell rings at noon and at dusk, every day.
- Rowan stays, in a hut of his own on the hill, and has something to say each day.
- Two new families move in, and the crowd grows a little.
- The noticeboard's bell page becomes the festival's: another, smaller one, about every 16 days.
- This is where the next plan (daily requests) starts.

## Phases

Each phase is tested and committed on its own. Nothing is merged or released without the user's word.

1. **The spine.** The bell's state and its save, the board's page, the empty belfry, the mayor's line; stand-in
   pieces at the three places. Playable from start to hanging in plain shapes.
   *Done when* a test runs the whole quest, and a save made at every step loads back to it.
   *Built 2026-12-27.* `scripts/autoload/bell.gd` keeps the state (pieces found, the mayor's word), `bell_quest.gd`
   puts the pieces out, `bell_piece.gd` is one (bronze stand-in shapes; the dog finds them too). The board has a page,
   **The great bell**, from the hall's second tier: a clue per piece, and what it tells once found. Casting (40 copper,
   10 gold, 4 crystal, 20 coal) and hanging (20 oak, 15 iron) are projects on that page for now; phase 3 moves the
   casting to Greta's forge. The clock tower's bell shows only once it's hung (the gold knob on its roof is a piece of
   its own now). The mayor's lines no longer brag of a golden bell in the hall; the small bell heard at a
   forging is still the hall's. Pieces can be found before the hall is mended: that opens the page too.
   `tools/test_bell.gd` plays it through, with a save and a load at every step and the world loaded again half way.
   *For phase 2:* the crown can be walked to with any tools (the cave is open); the table says a copper pickaxe.
   *Found on the way:* coming back to a world without restarting the game emptied the map's list of rivers, so the
   foam and leaves stopped (and errors followed). Fixed in `flecks.gd`.
2. **The three pieces.** Their models, places, clues, lines and the show at Greta's yard. The haven gives something
   to find; the canyon's cave and the Frost Vault each get a spot worth the walk.
   *Done when* each can be reached on foot with only the tools it asks for.
   *Built 2026-12-27.* The look was picked on a page (https://claude.ai/artifact/DyQcMvynKFVhFstgM9YvRM): the church
   bell's shape (A) with the harvest bell's wheat (B). `tools/blender/great_bell.py` makes the three pieces
   (`models/bell/`, 4,000 to 26,000 triangles, one 1k texture set each) and will make the new bell in phase 3.
   - **Places:** the clapper by the ruin in the glade; the crown at the end of the canyon's cave, held under a fallen rock
     that takes a copper pickaxe; the rim among ice spikes in the Frost Vault. The two in caves have a dim light.
   - **Clues:** vague at first. Bram, Edda and Ollie each tell more when asked, and their word goes up on the board. After
     3 days all the clues are plainer by themselves; after 6 the map has a dashed ring round each piece still out.
   - **Greta's yard:** found pieces stand along the smithy's wall. Look at one for its bit of the story. Greta has a word at
     one, two and three.
   - **The way in to the Frost Vault** was walked in the test, from the end of the path to the falls, dry all the way.
   *Seen in the game 2026-12-27* (`tools/bell_shots.gd`), which found pieces floating in the yard, the crown hidden by its rock
   and the bronze near black in the caves; all fixed. *Left:* a play.
3. **Casting and hanging.** The scene, the words you pick, the bell in the tower, its sound over the valley.
   *Built 2026-12-27.*
   - **The casting** is paid for at Greta's gantry, not on the board: it stands beside the smithy once the three pieces and the
     Crystal Forge are there (`bell_gantry.gd`). E opens the choice of words (`bell_panel.gd`): AND HOME THEY CAME, NO ROAD IS
     TOO LONG or THE LAMPS ARE LIT. The old words stay on the back.
   - **The scenes** (`bell_scene.gd`): the casting (21 s, that evening: the pour, the wait, three blows, there she is, one tap of
     Greta's) and the hanging (19 s: four on the rope, up the tower, in over the parapet seen from beside the belfry, one soft note). E skips ahead. Both are
     paid and saved before they start.
   - **The bell** (`great_bell.gd`): swings and tolls as often as asked; heard over the whole valley, softer, duller and a little
     late from afar. Nothing rings it yet: the first ringing is the festival's. The debug menu can.
   - `tools/test_bell.gd` plays both scenes and checks that nothing stands between you and them.
   - **The sound** was picked by ear: A, the deep one (https://claude.ai/artifact/TX15vi4CrRGfqMy1Md2M3b)
   - **Fixed after seeing it in the game:** the view draws in on the bell, tip cards wait till a scene is over
     (`Tutorial.hold_cards`), the new bell is lit and shines, and the last of the hoist is seen from up beside the belfry
     (from the square the battlements hide the bell).
   *Left:* a play.
4. **Preparations.** The three days, the square changing, the three small jobs.
   *Built 2026-12-27.*
   - **When** (`festival.gd`): the morning after the bell hangs and all eight buildings are mended (tier 2). Until then the bell's
     page says which are still to mend. Then a day at a time; the third waits for you, however long. Each morning has its news.
   - **The square** (`festival_square.gd`): day 1 twelve strings of lanterns (115, dark till the night), Ollie's grill, Rosa's bread
     table and the bonfire's ring; day 2 four long tables (24 seats the townsfolk use) and the market-day flags; day 3 the stage.
     It's all in one list, for the seasons. `tools/square_plan.gd` draws the square from above, to find room for things.
   - **The jobs** (`festival_place.gd`), each optional: 8 fish of any kind, 12 wheat, 30 logs of any kind. Bring some or all; the
     plainest you carry go first, and you see it fill up.
   - The board's bell page becomes the festival's. Seven villagers have a line for each day, and the townsfolk talk of nothing else.
   - **The lanterns** were picked on a page (https://claude.ai/artifact/91N9nM4KJgdSodX9pdWNQ1): A, round paper, with paper cups for
     the river (`tools/blender/fest_lanterns.py`, `lantern_string.gd`; `lit` is ready for phase 5).
   - `tools/test_festival.gd` plays the three days, and checks that nothing stands in a walkway or in anything else.
   - **Fixed after seeing it in the game** (`tools/bell_shots.gd --festival`): the unlit lanterns were white dots from afar, the fish looked
     like wooden spoons, the loaves' cuts were black.
   *Left:* a play.
5. **The festival night.** Lanterns, music, dancing, the thanks, the speech, the rope, the river.
   *Done when* it runs through at 55 fps or better at 1080p on the square, and a night slept through moves it on.
   **Built 2026-12-27**, seen in pictures from the game, not yet played by hand. `scripts/autoload/festival.gd` keeps how far the night has
   come (none, party, rope, rung; saved), `festival_night.gd` runs the square, `festival_scene.gd` plays its three moments:
   - *It begins* when you come to the square after dark on the third day. They send for you if you're elsewhere. The clock stands
     still at blue hour (`DayNight.hold`) until you've rung the bell. Slept through or stayed away: held the next evening.
   - *The party:* about 40 people, couples dancing, two fiddlers, the fire, the stalls, dice on one of the long tables. Each of the
     seven thanks you once for something you did (`Festival.THANKS`). What you didn't bring, the town did.
   - *The speech* (tell the mayor you're ready), then *the rope* by the tower door, then *the river*: yours is for you to set down
     (E). Each is saved as it ends, so quitting in the middle plays that one again.
   - The lanterns light one by one from the walls in, with one real light a string. Their painted colours had been lost on export.
   - The morning after, the square is itself again and the board remembers. It isn't announced twice.
   - **Frame rate** at 1080p on High, measured from four places: 68 to 93. It was 33 to 52 until the lamps' and the sun's shadows
     were rested while everyone's out; that's what 40 moving people cost, and it can't be seen among the lanterns.
   - `tools/test_festival_night.gd` plays it all, none of the jobs done, saving and loading at each step. Pictures:
     `tools/bell_shots.gd --night` (`--costs`: what each thing costs).
   - The fiddlers play Minstrel Dance, King's Feast and Market Day in turn (RandomMind, CC0), picked by ear on
     https://claude.ai/artifact/SAPKEPKkAtRNouCBJvjsTc.
   *Left:* a play.
6. **Rowan's walk.** The route, the drawings, the bench, the crook, the credits.

   **Built 2026-12-28**, seen in pictures from the game, not yet played by hand. `scripts/autoload/rowan_walk.gd` keeps
   how far it has got (saved, so you can stop part way), `rowan_place.gd` sets the scene, `rowan_walker.gd` walks him.
   He's at your door the morning after the festival, and every day after, till you say yes; "Later" costs nothing.
   - *The order* is one loop from west to east, not the tour's: grove, canyon rim, smithy, noticeboard, market, river,
     lookout. The rocks stop is the canyon rim, where the first ones were.
   - *The drawings* are ink and wash (picked on a page: https://claude.ai/artifact/CV3curtQyDuTYakbjwBThF), made by
     `tools/then_drawings.py` from pictures of the faded town (`tools/rowan_shots.gd -- --then`), in `art/then/`.
   - *The lookout* had a padded stool with its back to the pines and no view. It now has the town's wooden bench, on
     the rim, facing the town, and 15 trees in front of it are gone. The path up is as it was.
   - *The crook* leans on the bench when he's done talking. Taken, it hangs on pegs of its own over the trophy wall.
   - *The credits* come only if you stay seated, over whatever music is playing. They name the makers of the music,
     models and sounds; no name is given for the game's own maker until the user says which.
   - Checked by `tools/test_rowan_walk.gd`; pictures by `tools/rowan_shots.gd` (`--walk`, or `--short` for two minutes).
7. **The day after, and the length.** Bells by the hour, the new families, the smaller festivals. Then the length:
   the second level of the roads gets cheaper (1,550 stone of the 2,330 are in it), and the bot is taught to play on
   past the first hour, to see where the 20 hours really go.

   **Built 2026-12-28**, seen in pictures from the game (64 fps on the small festival's square at 1080p), not yet played by hand.
   - *The bell* (`scripts/bell_hours.gd`): five strokes at noon, three at sunset, 5 dB under her festival voice, once you've
     rung her yourself. Not for an hour slept through.
   - *Rowan's hut* (`town_fx_rowans_hut`, a stone one, picked on https://claude.ai/artifact/YFNBqFQRwo7oMRzsrSxM5a) stands empty by
     the lookout path from the first day; the morning after the walk he lives there (`rowan_neighbour.gd`): by the door, on the
     bench from five, by the fire on a festival's night. 14 lines, one a day, and a few for the dog and the lanterns.
   - *The families* (`newcomers.gd`, `Festival.FAMILIES`): the Marlows two days after, the Penhales five; boxes by the
     door for three days, four more people about.
   - *The smaller festivals*: every 16 days (`Festival.EVERY`), announced the day before; half the jobs' asking, a few words
     from the mayor and no speech.
   - *The roads*: cobbles are 0.5 stone a metre, not 0.8 (about 970 stone in all, not 1,550).
   - *A loop, found by the bot and shipped in v0.50:* the Grand Hall wants gold, gold wants the iron pickaxe, that wants the
     third smithy, and the third smithy waited for the Grand Hall. Only trading got you past. The third smithy now
     opens with the second hall; `tools/test_way_through.gd` climbs the whole chain by gathering alone.
   - Checked by `tools/test_after_festival.gd`; pictures by `tools/after_shots.gd`.

   **The length** (`tools/playtest_long.gd`, three plays, 2026-12-28):

   | | Festival announced | Everything bought |
   |---|---|---|
   | Straight for the festival, nothing else | 3.0 h and 3.4 h | |
   | Whatever's soonest paid for | 8.6 h | 10.5 h |

   A bot's hours: it never looks round, gets lost, chats, farms or digs, and knows where everything is. It gathers by hand till it
   has its own speed (half to three quarters is then taken as read), and gold, crystal, crops and the bell's pieces are at a
   guess. A person takes longer; how much, only playing will tell. Still, 20 hours to the festival isn't there.

## To pick on a page, before it's built

- The bell: its look, and its sound (by ear, CC0 recordings first).
- The lanterns, on their strings and on the river.
- The festival's music: two or three CC0 tunes.

## What the game already has

- The clock tower on the square, its own building, 21 m high. A bell already hangs in its belfry from the first day,
  as a part of its own (`KitBell`): it gets taken down until you've hung the new one.
- The forge moment, with a bell sound and cheering villagers.
- Villagers who dance and play music, in the tavern.
- A crowd that grows with the town, market-day flags, market stalls, evening light and lamps.
- Rowan's body, his walking and his stops (`elder.gd`, `tutorial.gd`).
- The trophy wall, the map's undiscovered places, saving by system (`SaveGame.register`).

## Risks

- **The crowd on the night** is the frame rate's hardest moment yet, with lanterns on top. Lantern light is mostly
  glow, with a few real lights. Measured in phase 5, in a game window, which needs the user's OK.
- **The Pinewood's heart** already costs the most frames. The clapper adds one object there and nothing that moves.
- **The Frost Vault** is behind two rock plugs. The cave's mouth was broken in the valley until v0.49, so the way in to the last
  chamber has never been walked there. Phase 2 starts by walking it.
- **Two bells too many.** The Grand Hall's upgrade brags of "a golden bell", and the clock tower has one now. The
  hall's lines get rewritten (phase 1), so the great bell is the one that matters.
- **Sentiment.** The speech and the walk must be short. If a line can go, it goes.
- **Length.** The quest is estimated to add 3-4 hours of play. That's a guess until phase 7.

## Seasons, kept in mind

Not in this plan. A season would last about 16 days: roughly 4 hours if you sleep every night, a bit over 5 if you don't (a day
is 20 minutes, about 15 with the night slept). To be ready for them, the festival's dressing is one list that a season can
swap, and nothing in the story names a time of year.

## Decisions for the user

1. **What the festival needs.** Proposed: all eight buildings *mended* (tier 2), not fully restored. The Crystal
   Forge already asks for the Grand Hall, so most of the town is well along by then.
2. **Lanterns on the river, or into the sky.** Proposed: the river. It runs right past the square, and it's calmer.
3. **The three jobs.** Proposed: optional, so the festival can't become a chore.
