# 03: Pause and recover when an active player leaves

**What to build:** When an active player becomes unavailable during Classic, give them a chance to return and let the game continue after a timeout.

**Blocked by:** [02 — Play a full Classic game](02-classic-game.md)

**Status:** completed

- [x] An active player's disconnect, lock, or app exit pauses play and freezes the timer. A return within 10 seconds resumes with the same holder and remaining time.
- [x] If a non-holder forfeits and at least two players remain, resume the current round. If the holder forfeits and at least two remain, start a fresh round.
- [x] Announce the winner whenever only one player remains. Cover reconnect and both forfeit branches in tests.

## Comments

All 15 Flutter tests passed. The reconnect tests exercise Nearby messages and
Flutter lifecycle events, including relaunch during the countdown, return on
a new endpoint, both forfeit outcomes, and the winner announcement. Physical
phone verification is tracked in [issue 05](05-three-phone-playtest.md).

While the original Host is in charge, available phones vote on passes and
explosions, including connected spectators. Confirmation of membership changes
for Host succession is tracked in [issue 04](04-host-handoff.md).
