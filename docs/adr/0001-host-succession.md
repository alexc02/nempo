# Transfer hosting in lobby join order

Every phone keeps a copy of the latest confirmed game state so a round can survive a Host disconnect. The earliest available successor in lobby join order takes over, and connected phones remain eligible after their players are eliminated. Resuming after a Host disconnect requires more than half of the phones in the last confirmed group to communicate, including any phones belonging to eliminated players, so two isolated groups cannot both continue the same game.

If a majority cannot communicate within 10 seconds, the game ends without a winner and players can start a new lobby.

If the original Host reconnects within 10 seconds after a successor takes over, they return to their previous player status and the successor stays Host.

When a phone's reconnect window expires, a majority of the current confirmed group can confirm its removal. Future handoffs use the resulting group to calculate the majority.

A pass becomes final once a majority of the current confirmed group has recorded it. The sender sees **Passing…** until the Host confirms the pass, then the bomb moves to the recipient.

An explosion also becomes final once a majority has recorded its outcome. The app then announces the elimination and, if the game is over, the winner.

If the Host validates a pass before expiry, it is ordered ahead of the explosion even if the majority records it after expiry. The confirmed explosion applies to the recipient of that pass.

During handoff, the successor preserves passes that reached a majority, even if the sender was still seeing **Passing…**. If the successor determines that a pending pass never reached a majority, the bomb stays with the sender and they can try again when play resumes.

The Host sends a timer checkpoint once per second and with every confirmed pass. The countdown freezes during handoff. Unless an explosion has already been confirmed, the successor resumes from the latest confirmed timer checkpoint.

In Question Challenge, the successor restores the holder's current question and any confirmed correct answer that unlocked passing.
