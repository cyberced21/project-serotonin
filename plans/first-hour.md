# The first hour

The user's goal (2026-12-27): the first hour should be straightforward, satisfying and addicting.

`tools/playtest_first_hour.gd` plays a new valley world like a newcomer (Rowan's tour, then saving up
for whatever's nearest to affordable); `tools/playtest_report.py` makes the tables. Four hours at a time
take about 20 minutes. It doesn't farm, trade, dig the canyon's walls, use the rod or look around.

## Found (v0.48, four runs, 2026-12-27)

1. **The Veiled Hollow's mouth has no floor** in the valley (about x 35.5-37, z -145 to -143): walk in
   and you fall out of the world. There since before the old town (test_frostveil only walks Hearthvale's).
2. **Rowan's fishing lesson can't be done:** he stands at the stream, where every fish is a grayling
   (copper spear). The tour stops there. Perch are only in the lake (134 m; mid-lake, 4.5 m deep, out of
   the spear's reach) and the Mere (162 m).
3. **Plain logs come from three trees**, 116-137 m from the start, and every first upgrade needs them.
4. **The first better tool waits on a chain:** town hall (5 perch) before smithy before pick or axe.
5. **No talent in the hour** (level 10; the runs end at 8-9), though the first level-up's hint, in the
   first minute, says there are talents to pick.
6. **Bedtime:** Rowan says the bed's ready when the lamps come on; the bedroll says not before midnight.

## Numbers

```
                               new1     new2     new3    neat1
-- share of the time, %
walk                             48       52       51       52
gather                           30       24       27       26
wait                              6        6        5        7
menu                              5        6        6        5
loot                              4        4        4        4
stuck                             3        3        3        3
look                              2        2        2        2
fish                              1        1        1        1
read                              1        1        1        1
sleep                             0        0        0        0
-- minute of the first ...
tree felled / log               0.9      0.9      0.9      0.9
ore                             2.0      2.0      2.0      1.9
fish                           32.0     13.6     17.7     33.7
project paid                    8.0      8.1      6.3      7.4
building upgraded              15.4     15.1     19.1     24.9
smithy upgraded                38.3     21.1     28.0     43.8
town hall upgraded             33.2     15.1     19.1     39.0
tool forged                    41.3     24.4     31.1     47.8
sleep                          14.8     15.2     14.1     15.2
level 5 in anything            14.0     11.6     14.9     19.2
level 10 (a talent)               -        -        -        -
fall through the world          5.4      5.5     20.5      5.2
-- counts in the hour
tool                              2        2        2        2
build                             5        6        3        6
project                          12       13       17        9
level                            15       16       15       14
new                               6        6        6        6
snag                              8        8        7       12
stuck                             7        6        6        7
fell                              1        1        1        1
level: woodcutting                8        8        8        8
level: mining                     9        9        9        8
level: fishing                    1        2        1        1
km walked                       8.1      8.9      8.8      8.8
swings                         1188      974     1049     1018
-- minutes between rewards (level, tool, building, project, new find, tour step)
longest                         5.8      5.1      7.2      5.7
...from minute                    8       30       37       19
gaps over 3 min                   3        2        2        5
longest without buying          8.0      8.1      8.0     10.4
-- rewards in each ten minutes
0-10                             14       16       17       15
10-20                             6        9        9        7
20-30                             6        7        6        3
30-40                             8        7        6        6
40-50                             7        5        5        5
50-60                             6        7        8        8
-- a tree or rock: median swings / seconds, and how many
birch                         15/14s x9   14/13s x12    18/16s x6   11/10s x12
coal                          20/20s x7    20/20s x7    20/20s x6    25/26s x3
ore                            6/6s x44     3/2s x49      6/6s x9     6/6s x47
stone                          6/6s x10      6/6s x5     5/5s x55      6/6s x7
wood                         15/14s x48     8/7s x45   12/11s x40   12/11s x46
-- seconds for one, walking and all
birch                          11.9      8.7     19.1      6.7
coal                           23.4     22.9     17.9     23.3
ore                             5.0      7.5     17.5      7.2
perch                          76.3     76.9     81.2     96.8
stone                          12.3     13.9      5.1     19.5
wood                            6.2      5.2      6.2      6.3
```

## Fixed (2026-12-27, v0.49)

1. **The cave:** its ledge starts under the ledge's own height, wherever the cave stands, and the hole in the
   land is cut at its full size (the valley's points are half a metre apart, not a metre: half of it was
   still walled up).
2. **Fishing:** perch in the river's stretches by the town (`perch` on a river in the layout), and Rowan only
   goes to water with something your spear or rod can take.
3. **Logs:** `grove_town`, nine plain-log trees west of the square; Rowan's chopping lesson is there.
4. **The smithy's first mending** no longer waits for the town hall (`hall_tier = 1`).
5. **The first talent is at level 5** (was 10; an old save's pick carries over). The rest stay at 20/30/40.
6. **Bedtime:** the bedroll takes you from nine, and Rowan and the bed say so.

`tools/test_first_hour.gd` checks 1-4 on the valley. The bot now reads and picks its talents.

The same four hours after:

```
                               new1     new2     new3    neat1
-- share of the time, %
walk                             46       46       45       50
gather                           33       31       29       30
fish                              6        8       12        4
menu                              6        6        6        6
loot                              5        4        5        5
look                              2        2        2        3
read                              2        2        2        2
sleep                             0        0        0        0
wait                              1        0        0        0
-- minute of the first ...
tree felled / log               1.1      1.1      0.9      0.9
ore                             2.0      2.0      2.0      1.9
fish                            2.2      2.3      2.2      2.3
project paid                    5.0      5.0      4.9      4.7
building upgraded               9.2      9.9      8.5     10.2
smithy upgraded                 9.2      9.9      8.5     10.2
town hall upgraded             22.2     24.7     22.2     24.7
tool forged                    13.1     13.8     11.6     11.9
sleep                          11.9     12.1     12.3     12.3
level 5 in anything            13.4     11.8     10.9     15.3
talent picked                  13.7     12.0     11.3     15.6
fall through the world            -        -        -        -
-- counts in the hour
tool                              3        3        3        3
talent                            2        2        2        2
build                             7        5        6        5
project                          10       14       11       16
level                            17       17       17       17
new                               8        8        7        8
snag                              6        4        4        3
stuck                            30       18       21       20
fell                              0        0        0        0
level: woodcutting                9        8        9        7
level: mining                     7        9        7       10
level: fishing                    4        3        4        3
km walked                       7.0      7.3      7.0      7.9
swings                         1070     1072     1073     1022
-- minutes between rewards (level, tool, building, project, new find, tour step)
longest                         7.8      6.3      5.7      6.1
...from minute                   34       46       52       39
gaps over 3 min                   2        2        3        3
longest without buying          9.8      6.9      8.6      6.1
-- rewards in each ten minutes
0-10                             19       20       21       19
10-20                            12       11       12       12
20-30                             9        8        6       10
30-40                             4        8        5        8
40-50                             7        5        7        6
50-60                             4        5        3        4
-- a tree or rock: median swings / seconds, and how many
birch                          7/6s x17    18/16s x6     8/7s x13    26/24s x2
coal                          23/24s x1    18/18s x6            -   22/23s x10
oak                           27/25s x4            -    35/33s x2            -
ore                            3/2s x59     3/2s x51     3/2s x50     3/2s x43
stone                           3/2s x8      3/2s x9     3/2s x18     3/2s x24
wood                           8/7s x50     8/7s x56     8/7s x54     7/6s x58
-- seconds for one, walking and all
birch                           4.1     52.8      7.2        -
coal                          281.2     43.8        -     41.9
iron                              -        -        -        -
oak                            21.6        -        -        -
ore                             5.2      6.3      4.9      6.9
perch                          15.2     22.0     45.0      9.1
stone                          12.0     13.9      7.1      6.4
wood                            3.4      3.3      3.7      3.6
```

## The town hall and the last ten minutes (2026-12-27, v0.50)

What was behind them: the outcrops' coal and iron were drawn by chance, and the chance had left one coal rock
and no iron above ground in the whole valley; perch (44 s each at worst) were wanted by the spear, the hall
and the fisher's hut at once. Part of the thin ending was the bot itself, walking at the cave's rocks, which it
can't find its way to.

- **Coal and iron for sure:** `VEINS` in tools/valley/make_layout.py: 4 coal (the ridge, east of town), 5 iron
  (the river's bend, the pass). Greta's lines and the satchel say where.
- **Perch** in every other stretch of the river by the town (was every third).
- **Prices:** town hall 12 logs, 6 copper, 2 perch (was 20/10/5); the forge's first mending 8 logs, 10 copper
  (10/20); fisher's hut 6 perch (10); iron pickaxe 10 iron, 6 coal, 6 oak (15/10/10); iron axe 8 iron, 6 coal (12/8).
- **The bot** keeps out of the cave and tires of buying the same sort of project (25% a time). v0.49 was replayed
  with the same bot to compare, so its numbers here differ from those above.

Two tries before this one failed: the hall cheap but the forge not (first tool slipped to 19 min), then
both cheaper but still 4 perch (hall at 22-31 min, once never). Watch both when touching these prices.

v0.49, this bot:

```
                               new1     new2     new3    neat1
-- share of the time, %
walk                             47       47       43       46
gather                           27       28       26       28
fish                              6        7       13       10
menu                              6        6        6        6
loot                              5        5        5        5
wait                              4        2        3        1
look                              2        3        2        2
read                              2        2        2        2
sleep                             0        0        0        0
-- minute of the first ...
tree felled / log               0.9      0.9      0.9      0.9
ore                             1.9      1.9      2.0      1.9
fish                            2.1      2.1      2.2      2.1
project paid                    5.0      4.9      4.9      4.7
building upgraded               9.8     10.0     10.4      9.6
smithy upgraded                 9.8     10.0     10.4      9.6
town hall upgraded             38.3     33.9     25.1     54.8
tool forged                    14.5     15.7     13.8     12.0
sleep                          12.4     12.4     12.1     12.4
level 5 in anything            11.9     10.7     11.4     13.1
talent picked                  12.1     11.0     11.9     13.3
fall through the world            -        -        -        -
-- counts in the hour
tool                              3        3        3        3
talent                            2        2        2        2
build                             6        7        7        5
project                          12       14       12       13
level                            15       17       17       16
new                               7        8        8        8
snag                              0        0        0        0
stuck                            23       21       21       22
fell                              0        0        0        0
level: woodcutting                9        9        8        9
level: mining                     7        8        8        8
level: fishing                    2        3        4        2
km walked                       7.5      7.5      6.9      7.4
swings                         1108     1173     1161     1148
-- minutes between rewards (level, tool, building, project, new find, tour step)
longest                         7.0      3.8      4.5      4.4
...from minute                   23       54       40       34
gaps over 3 min                   2        3        2        2
longest without buying          7.0      4.9      8.4      6.3
-- rewards in each ten minutes
0-10                             20       20       19       21
10-20                            11       11       13       11
20-30                             3        6       10        6
30-40                             9        9        6        4
40-50                             7        5        3        7
50-60                             3        7        6        6
-- a tree or rock: median swings / seconds, and how many
birch                          7/6s x17     8/7s x12     7/6s x13     7/6s x11
coal                          23/24s x3    20/20s x5    20/20s x5    22/22s x6
oak                           28/26s x4    32/30s x2    26/24s x1    33/31s x5
ore                            3/2s x59     3/2s x45     3/2s x65     3/2s x54
stone                           3/2s x8     3/2s x35      3/2s x4      6/6s x6
wood                           8/7s x53     8/7s x58     8/7s x53     6/5s x61
-- seconds for one, walking and all
birch                           5.7      7.2      7.0     18.2
coal                           28.8     24.9     44.1     39.6
iron                              -        -        -        -
oak                            21.4        -        -        -
ore                             5.7      5.8      5.6      5.1
perch                          28.8     16.6     25.2     47.9
stone                           9.7      3.9     16.1      8.5
wood                            4.2      3.8      3.4      3.7
```

v0.50, this bot:

```
                               new1     new2     new3    neat1
-- share of the time, %
walk                             51       53       48       50
gather                           30       30       29       30
menu                              7        7        7        7
loot                              5        5        5        6
look                              3        3        3        3
fish                              1        1        6        2
read                              2        2        2        2
sleep                             0        0        0        0
wait                              0        0        1        0
-- minute of the first ...
tree felled / log               0.9      0.8      0.9      0.9
ore                             1.9      1.9      2.0      1.9
fish                            2.1      2.1      2.2      2.1
project paid                    6.7      7.5      5.5      6.6
building upgraded               6.0      5.9      8.1      6.2
smithy upgraded                 6.0      5.9     11.8      6.2
town hall upgraded             15.8      9.2      8.1     14.1
tool forged                     9.5     15.1     14.9      9.6
sleep                          12.0     12.1     12.2     12.6
level 5 in anything            12.8     10.7     13.7     11.0
talent picked                  13.0     10.8     14.3     11.4
fall through the world            -        -        -        -
-- counts in the hour
tool                              3        3        3        3
talent                            2        2        2        2
build                             7        7        7        7
project                          18       15       15       18
level                            18       17       17       18
new                               8        8        6        8
snag                              1        0        1        0
stuck                            24       26       21       19
fell                              0        0        0        0
level: woodcutting                9        9        9        9
level: mining                    10        9        9       10
level: fishing                    2        2        2        2
km walked                       8.1      8.3      7.8      8.2
swings                         1202     1187     1151     1228
-- minutes between rewards (level, tool, building, project, new find, tour step)
longest                         4.3      2.8      4.3      3.0
...from minute                   40       27       25        7
gaps over 3 min                   2        0        2        1
longest without buying          6.0      5.9      5.5      6.2
-- rewards in each ten minutes
0-10                             21       20       20       20
10-20                            10        9       12       10
20-30                            10        9        6       10
30-40                             7        7        8        9
40-50                             6        7        6        8
50-60                             9        7        6        6
-- a tree or rock: median swings / seconds, and how many
birch                          8/7s x11     8/7s x16     9/8s x11     7/6s x15
coal                          24/25s x4    16/16s x4    21/21s x6    22/22s x4
iron                          16/16s x3    16/16s x2            -    17/17s x2
oak                           35/33s x1    30/28s x2    25/23s x1    29/27s x5
ore                            3/2s x61     3/2s x49     3/2s x71     3/2s x65
stone                          3/2s x16     5/5s x10      6/6s x8     5/5s x13
wood                           8/7s x62     8/7s x61     8/7s x60     6/5s x61
-- seconds for one, walking and all
birch                           6.3      6.7      7.9      4.7
coal                           22.1     18.3     14.0     20.0
iron                           13.9      8.7        -      8.8
oak                               -     68.3        -     26.6
ore                             6.0      6.1      6.9      5.5
perch                           9.7     11.0     24.4      8.1
stone                           8.5     13.7     10.0     10.8
wood                            3.2      4.1      3.3      2.6
```

Still open: iron tools aren't reached within the hour; perch in the lake are out of a first spear's reach; the
bot is "stuck" about 22 times an hour, mostly at the backs of the town's houses.
