# 08: Return to the same lobby and play again

**What to build:** Keep the group together after a winner is announced so friends can come and go between games.

**Blocked by:** [04 — Continue Classic after a Host disconnect](04-host-handoff.md)

**Status:** completed

- [x] Connected players return to the same lobby after the winner is announced. Eliminated players can participate in the next game and friends can join before the Host starts it.
- [x] The current Host keeps hosting after succession and can start another game with the updated roster.
- [x] Once ticket 07 lands, verify that the current Host can switch modes before starting the rematch.

## Comments

All 33 Flutter tests passed. The simulated Nearby tests verify that players
return to the same lobby after the three-second winner announcement,
eliminated players can play again, and the successor can update the roster
and switch from Classic to Question Challenge before restarting. A delayed
winner message from the first game cannot affect the rematch.

The Android and iOS Nearby setup patches were checked against the pinned
plugin. Physical phone verification remains in [issue 05](05-three-phone-playtest.md).
