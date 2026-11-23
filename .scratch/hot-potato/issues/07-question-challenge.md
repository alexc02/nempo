# 07: Play Question Challenge in English or Romanian

**What to build:** Let the Host select Question Challenge and each player use their preferred language in the same game.

**Blocked by:** [05 — Run the offline three-phone playtest](05-three-phone-playtest.md)

**Status:** completed

- [x] The Host chooses Classic or Question Challenge and every player can see the selected mode before starting.
- [x] Each player independently selects English or Romanian for their interface and questions. Both banks ship with the app, contain short general-knowledge questions at one difficulty level, and are updated through app releases.
- [x] Every bomb receipt in Question Challenge presents a fresh four-option question. A single tap answers it. A correct answer unlocks passing subject to the usual passing rules.
- [x] A wrong answer immediately presents a different question. The hidden timer continues at its normal pace with no extra deduction.
- [x] After Host handoff, the holder sees the current question and retains any confirmed correct answer that unlocked passing. Verify recovery before and after the unlock.

## Comments

All 30 Flutter tests passed. The simulated lobby tests cover delivery of the
selected mode, mixed English and Romanian play, one-tap answers, the original
bomb deadline after a wrong answer, and Host handoff before and after passing
unlocks. The separate Classic playtest on three physical phones in issue 05
remains pending.
