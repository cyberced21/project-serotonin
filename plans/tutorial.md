# A gentle introduction for a new game

Grilled on 2026-12-20. Branch `tutorial` (worktree `../project-serotonin-tutorial`), off main at
v0.34, one commit per phase. Built alongside the satchel (plans/satchel.md, branch `satchel`).

**Why:** a fresh game drops you on the village green with no word about anything.

## Decisions

| Question | Answer |
|---|---|
| Shape | **A village elder guides you, plus first-time hints.** The elder greets you on the green, walks ahead to each step's spot and waits there. Short hints fill the gaps the first time you meet something the elder didn't show |
| Who | **A new villager, the elder** (name to be picked with the user). Same toy-villager build as the others, with a walking stick and grey hair, and no building of their own |
| Words | **Short and warm.** One or two lines a step, said over their head (`Villager.say`), with the key shown, e.g. "Hold left mouse on the trunk to chop it." |
| Freedom | **Nothing is locked.** A step you've already done ticks itself, and the elder moves on to the next one. If you wander off, they wait at the next step's spot |
| Offering it | **At new game.** Starting a world with no save asks "Show me around?" (on by default). A Settings toggle, "First-time hints", turns the hints off any time. After the last step the elder retires to the tavern bench |
| Saving | The steps done are saved per world (`SaveGame.register(&"tutorial", ...)`). An old save counts as done: only a brand-new world starts it |

## The steps (the core loop, in valley order)

1. **Hello and moving.** On the green: "Welcome to the valley! WASD to walk, mouse to look, Space to hop." Ticks after walking a few metres.
2. **Chopping.** The elder walks to the nearest birch: "Hold left mouse on a trunk to chop. Your axe will do for birch." Ticks on the first log.
3. **Mining.** To the copper outcrop: "That green-streaked rock is copper. Same again with the pickaxe." Ticks on the first ore.
4. **Fishing.** To the lake shore: "Fish come close in the shallows. E to strike with the spear; Q swaps to the rod." Ticks on the first fish.
5. **Tools.** At the smithy: "Better tools reach better wood and stone. Greta forges them from what you bring." Ticks on opening the forge, or straight away if you've already forged.
6. **The noticeboard.** On the green: "Folk pin what the village wants here. Pay for one and watch it appear." Ticks on opening the board.
7. **The market.** At the stall (or, before the stall is built, the elder explains what will be there): "No coins here. Trade what you have plenty of." Ticks on opening the market.
8. **The day and sleep.** At dusk, or after step 7 the elder walks you home: "When the lamps come on, your bed's at home. Sleeping saves the day." Ticks on the first sleep. The elder says goodnight and the tutorial ends.

**Hints** (once each, a small card at the bottom of the screen, gone after a few seconds or when done):
first evening, first night (the lantern on L), first tool too weak ("needs a better axe"), first
full noticeboard project, first time in the canyon (digging), first level up (K for skills),
the map (M), and once the satchel is merged, first pickup (I for the satchel).

## Terms

- **Elder**: the guide villager.
- **Step**: one item of the core loop above. Done once, then saved.
- **Hint**: a one-time card about something the steps don't cover.
- **Show me around**: the new-game choice that starts the elder's steps.

## Phases

1. **Steps and saving.** A `Tutorial` autoload: the step list, what ticks each step (signals from
   Inventory, the noticeboard, the market, the forge, sleep and movement), out-of-order ticking,
   and save and load. Test: steps tick in or out of order; save and load keep them; an old save counts as done.
2. **New-game choice and setting.** "Show me around" when a world has no save, and the Settings
   toggle. Test: a fresh world with it on starts at step 1; with it off, nothing starts.
3. **The elder.** The villager model and kit (walking stick, grey hair), walking to each step's
   spot, waiting and facing you, and their lines. Test: the elder walks to the current step's spot
   and moves on when it ticks.
4. **Hints.** The hint card and its one-time triggers. Test: a hint shows once and never again,
   and the setting silences them.
5. **Polish.** Line wording read through with the user, screenshots of each step, full suite.

## Picks

- The elder: **A, the shepherd look, named Old Rowan** (2026-12-20; picked on the "The elder: look and name" page). Bare grey head, long white beard, red smock, walking stick.
