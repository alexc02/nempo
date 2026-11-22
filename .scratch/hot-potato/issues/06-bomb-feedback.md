# 06: Add bomb feedback and screen wake

**What to build:** Make it easy to see and feel what is happening during a round and let each player control sound and vibration.

**Blocked by:** [02 — Play a full Classic game](02-classic-game.md)

**Status:** completed

- [x] Every phone visually identifies the holder and shows who was eliminated.
- [x] Only the holder's phone ticks and vibrates while holding the bomb, with both intensifying as expiry approaches. The holder's phone plays the explosion sound and a strong haptic on elimination.
- [x] Sound and vibration can each be disabled independently while visual feedback stays available.
- [x] The app keeps the screen awake while a game is open, including between rounds.

## Comments

All 26 Flutter tests passed. The new regression test covers confirmed holder
feedback, faster haptics near expiry, independent saved settings, and a single
elimination haptic when the app returns to the foreground. Physical audio,
vibration, and screen wake checks require Android and iOS phones.
