# 04: Continue Classic after a Host disconnect

**What to build:** Let the remaining phones recover a Classic game when the Host leaves.

**Blocked by:** [03 — Pause and recover when an active player leaves](03-active-player-reconnect.md)

**Status:** completed

- [x] Every phone keeps the confirmed game state. The earliest available successor in lobby join order with the latest confirmed state takes over. Connected eliminated players are eligible.
- [x] Play resumes only when more than half of the last confirmed group can communicate. End the game without a winner after 10 seconds without a majority and allow players to start a new lobby.
- [x] The former Host returns to their prior player status if they reconnect in time and the successor stays Host. A majority can confirm removal of an expired phone from the group used for future handoffs.
- [x] The Host sends checkpoints once per second and with each confirmed pass. Freeze the timer during handoff and resume from the latest confirmed checkpoint unless the explosion is already confirmed.
- [x] Preserve passes recorded by a majority even if the sender still saw **Passing…**. If a pass fell short, leave the bomb with the sender and let them retry. Integration-test recovery of both pass outcomes, confirmed explosions, and timer checkpoints.

## Comments

All 25 Flutter tests passed. The Nearby integration tests cover staggered
disconnects, an eliminated successor, a returning and relaunched former Host,
successive handoffs, both pass outcomes, confirmed explosions, and the frozen
timer checkpoint.

When missing votes could change a pending outcome, the game stays frozen
while it waits for more evidence. If the recovery window expires before
the outcome is known, the game ends without a winner.

Physical iPhone and Android verification is tracked in
[issue 05](05-three-phone-playtest.md).
