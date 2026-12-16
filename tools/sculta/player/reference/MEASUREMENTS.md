# Default male player: reference measurements

Target: adult male, stature 1.80 m, lean "outdoorsman" build (fit, not the military
average waist). The body starts from the CC0 MakeHuman base mesh (see `../base/SOURCES.md`),
morphed by `gen_player.py` (`MORPHS`) and checked against the numbers below with
`python3 tools/sculta/player/measure.py` (tape-measure style convex-hull circumferences).

## Proportion canon (Loomis / academic, 1.80 m)

- 7.5 heads tall: head (vertex to chin) about 0.235-0.24 m.
- Eye line at half the head height; facial thirds (hairline-brow, brow-nose base,
  nose base-chin) about 6-7 cm each; mouth about one third from nose base to chin.
- Shoulders (biacromial) about 2 head widths; elbow at the waist (navel) line, wrist
  at the crotch line, fingertips at mid-thigh with arms hanging.
- Crotch at about half the stature; knee joint at about a quarter-plus (0.50 m).

## ANSUR II (2012 U.S. Army survey, male, n = 4082), means

Public data (`ANSUR_II_MALE_Public.csv`, Penn State OpenLab). Mean stature 1756 mm; values
below are scaled by 1.025 to our 1.80 m where compared.

| Measure | Mean (mm) | SD |
|---|---|---|
| stature | 1756 | 69 |
| head length / breadth / circumference | 200 / 154 / 574 | 7 / 6 / 16 |
| bizygomatic breadth | 143 | 6 |
| menton-sellion (face) length | 123 | 7 |
| ear length / breadth | 64 / 36 | 5 / 3 |
| neck circumference / at base | 398 / 435 | 26 / 26 |
| biacromial / bideltoid breadth | 416 / 510 | 19 / 33 |
| chest circumference / breadth / depth | 1059 / 289 / 254 | 87 / 18 / 26 |
| waist circumference (omphalion) | 941 | 112 |
| buttock circumference / hip breadth | 1020 / 346 | 77 / 24 |
| thigh / lower thigh / calf / ankle circumference | 625 / 409 / 392 / 229 | 59 / 32 / 30 / 15 |
| biceps (flexed) / forearm (flexed) / wrist circumference | 358 / 310 / 176 | 35 / 22 / 9 |
| hand length / breadth / palm length | 193 / 88 / 117 | 10 / 4 / 6 |
| foot length / breadth | 271 / 102 | 13 / 5 |
| acromial / cervicale / suprasternale height | 1441 / 1517 / 1439 | 63 |
| chest (nipple) / waist (omphalion) / crotch height | 1291 / 1057 / 846 | 57 / 52 / 47 |
| trochanterion / tibiale / mid-patella / lateral malleolus height | 901 / 468 / 488 / 73 | |
| acromion-radiale / radiale-stylion length | 335 / 268 | 18 / 15 |

## Model vs reference (output of measure.py)

| Measure | ANSUR II mean x 1.025 (mm) | Model (mm) | Diff |
|---|---|---|---|
| neck circumference | 408 | 419 | +3% |
| chest circumference | 1085 | 1049 | -3% |
| waist circumference (omphalion) | 964 | 811 | -16% |
| buttock circumference | 1045 | 1002 | -4% |
| thigh circumference | 641 | 571 | -11% |
| calf circumference | 402 | 402 | -0% |
| ankle circumference | 235 | 222 | -6% |
| upper arm circumference (relaxed, ANSUR flexed 358) | 338 | 357 | +6% |
| forearm circumference (relaxed, ANSUR flexed 310) | 292 | 296 | +1% |
| wrist circumference | 180 | 157 | -13% |
| head breadth | 158 | 151 | -4% |
| head length | 204 | 208 | +2% |
| hand length | 198 | 201 | +2% |
| foot length | 278 | 270 | -3% |

| Landmark height | ANSUR II scaled (mm) | Model joint (mm) |
|---|---|---|
| acromion / shoulder joint | 1477 | 1451 |
| hip joint / trochanter | 923 | 988 |
| knee (mid patella) | 501 | 535 |
| ankle (lateral malleolus) | 75 | 75 |
| eye | 1688 | 1688 |

| Segment length | ANSUR II scaled (mm) | Model joints (mm) |
|---|---|---|
| upper arm (acromion-radiale ~ shoulder-elbow) | 344 | 269 |
| forearm (radiale-stylion ~ elbow-wrist) | 275 | 267 |

Notes:
- The waist is deliberately ~15% under the ANSUR mean (which includes many overweight
  soldiers); a lean adventurer reads better. Thigh is measured 2 cm below the crotch,
  where MakeHuman's higher crotch makes it read low.
- MakeHuman places its hip joints at pelvis height (988 mm); the rig uses 955 mm, about
  5 cm above the crotch where the femoral heads are (`PlayerRig.HIP_JOINT_HEIGHT`).
- Upper arm joint-to-joint (269 mm) is shorter than acromion-radiale (344 mm) mostly by
  definition (that is measured from the top of the acromion to the elbow's outer edge);
  fingertips still land at mid-thigh, which is what reads as correct.
