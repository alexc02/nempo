# 02: Play a full Classic game

**What to build:** Play Classic from the lobby through the announcement of a winner.

**Blocked by:** [01 — Discover and join an offline lobby](01-offline-lobby.md)

**Status:** completed

- [x] The Host starts with a fixed roster. All phones show a three-second countdown each round before the bomb goes to a random active player and a hidden random timer of 15–60 seconds starts.
- [x] The holder taps another active player's name, sees **Passing…** immediately, and keeps the bomb until the Host confirms the pass. A pass preserves the round timer.
- [x] With at least four active players, passing back to the previous sender requires waiting one second from receipt. Other recipients are available immediately, as is the previous sender with three or fewer active players.
- [x] A majority records each pass or explosion before it is announced as final. A pass validated before expiry stays ahead of the explosion even when confirmation arrives after expiry. Test that boundary and verify the explosion eliminates the resulting holder.
- [x] Every phone shows the elimination. Rounds continue until one player wins. Verify that four players without forfeits play three rounds.

## Comments

The Flutter test suite passed all nine tests. Classic coverage includes the
countdown on the Host and a player's phone, pass-back eligibility, majority
confirmation after expiry, and the winner after three rounds with four players.
The tests exercise Nearby messages through Flutter's platform channel. Physical
phone verification is tracked in [the offline playtest](05-three-phone-playtest.md).
