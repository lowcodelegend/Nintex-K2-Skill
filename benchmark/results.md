# Live-build results

Each build is one unattended agent, one [short request](live/Prompt.md) and the packaged skills. Afterwards, 14 checks test the finished app. All models ran locally in OpenCode on low reasoning, one at a time, and K2 was restarted and warmed up before each build. [How the test works](README.md#live-build-test)

**First check** is the score before any correction to the test. **Failed commands** counts tool calls that returned an error, including mistakes our own tools refused. Tokens are output tokens.

## Latest round, 1.19.4, 2 January 2027

| Model | Build | First check | Final | Time | Normalised | Tokens | Steps | Tool calls | Failed commands |
|---|---|---|---|---|---|---|---|---|---|
| Qwen4 35B Q8 | 1 | 14 | 14 | 16 min | 20 min | 81,803 | 67 | 90 | 6 |
| | 2 | 14 | 14 | 16 min | 19 min | 85,947 | 60 | 80 | 1 |
| | 3 | 14 | 14 | 28 min | 32 min | 143,955 | 78 | 97 | 7 |
| Muse Glimmer 30B Q8 | 1 | 14 | 14 | 9 min | 11 min | 27,622 | 45 | 58 | 5 |
| | 2 | 14 | 14 | 11 min | 12 min | 25,833 | 56 | 72 | 8 |
| | 3 | 14 | 14 | 7 min | 8 min | 20,646 | 28 | 37 | 3 |
| Mistral 5 Nano preview | 1 | 14 | 14 | 16 min | 18 min | 50,108 | 88 | 144 | 7 |
| | 2 | 14 | 14 | 22 min | 23 min | 68,009 | 93 | 175 | 17 |
| | 3 | 11 | 14 | 20 min | 21 min | 63,241 | 93 | 125 | 7 |

Mistral's third build stopped at 11 because the test browser's sign-in expired halfway. The same app passed all 14 after signing in again.

This was Qwen's second round on 1.19.4. In its first, two apps passed at once. The third scored 12, because our test couldn't find a row in a list that hides the record number. We corrected the test, that app then passed all 14, and we ran the whole Qwen round again.

## Worst complete round, 1.18.10, 30 December 2026

| Model | Build | Final | Time | Normalised | Tokens | Steps | Tool calls | Failed commands |
|---|---|---|---|---|---|---|---|---|
| Qwen4 35B Q8 | 1 | 14 | 33 min | 39 min | 178,845 | 180 | 224 | 18 |
| | 2 | 13 | 35 min | 41 min | 193,888 | 243 | 281 | 21 |
| | 3 | 13 | 32 min | 38 min | 177,058 | 178 | 221 | 24 |
| Muse Glimmer 30B Q8 | 1 | 2 | 13 min | 14 min | 37,397 | 109 | 127 | 18 |
| | 2 | 9 | 11 min | 12 min | 33,217 | 95 | 102 | 14 |
| | 3 | 8 | 13 min | 14 min | 38,029 | 82 | 113 | 18 |
| Mistral 5 Nano preview | 1 | 9 | 40 min | 39 min | 117,200 | 242 | 382 | 28 |
| | 2 | 14 | 42 min | 38 min | 123,052 | 266 | 426 | 25 |
| | 3 | 14 | 37 min | 38 min | 118,166 | 176 | 395 | 40 |

## Rounds in between

Other complete rounds of three builds per model gave 6 of 9 (1.18.8, with 12 checks), 5 of 9 (1.18.9) and 4 of 9 (1.18.11). The rounds on 1.19.1 to 1.19.3 found faults in our tools and our test, which we fixed before the next round. In those, 10 of 12 Glimmer and Mistral builds passed, and 8 of 9 Qwen builds, after corrections to the test.

The slowest single build was Mistral on 1.18.2: 171 minutes, 339,309 tokens and 1,115 tool calls, under a different setup.

## Limits

- It's one small app. Three builds can't show how often a model succeeds in general.
- The test changed between rounds. It now waits for pages properly, finds rows in more kinds of lists and reads clearer status wording. Part of the improvement may come from that.
- The skills weren't written for this request. Their text doesn't mention courses, bookings or seats.
- The checks don't judge design, accessibility, speed under load or security in depth.
