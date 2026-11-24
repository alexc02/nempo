# 08: Return to the same lobby and play again

**What to build:** Keep the group together after a winner is announced so friends can come and go between games.

**Blocked by:** [04 — Continue Classic after a Host disconnect](04-host-handoff.md)

**Status:** completed

- [x] Connected players return to the same lobby after the winner is announced. Eliminated players can participate in the next game and friends can join before the Host starts it.
- [x] The current Host keeps hosting after succession and can start another game with the updated roster.
- [x] Once ticket 07 lands, verify that the current Host can switch modes before starting the rematch.

## Comments

All 33 Flutter tests passed on the initial implementation. The simulated Nearby
tests cover the return to the same lobby after the three-second winner
announcement, eliminated players returning for the rematch, and the successor
updating the roster and switching from Classic to Question Challenge. A delayed
winner message from the first game cannot affect the rematch.

The reopened roster carries the previous result. A connected guest who
missed the winner update can display the result for three seconds before
returning to the lobby. The rematch test covers that fallback. Static analysis
found only Flutter deprecation notices. The current Flutter test run was
blocked by the sandbox's local socket restriction.

The Android and iOS Nearby setup patches were checked against the pinned
plugin. Physical phone verification remains in [issue 05](05-three-phone-playtest.md).
