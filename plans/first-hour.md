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

Still open: the last ten minutes are thinner than before (4 rewards, was 7); the town hall is
the next wall (22-25 min). The bot's "stuck" is mostly it walking straight at the backs of the town's houses,
and it can't find its way round inside the cave (it gave up on coal there after a swing or none).
