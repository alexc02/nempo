# 05: Run the offline three-phone playtest

**What to build:** Verify the Classic prototype on three physical phones before adding Question Challenge.

**Blocked by:** [04 — Continue Classic after a Host disconnect](04-host-handoff.md)

**Status:** ready-for-human

- [ ] Use at least one iPhone and one Android phone with no internet or shared Wi-Fi network. Run once with an iPhone as first Host and once with an Android phone as first Host.
- [ ] In both runs, discover and join the lobby, observe tap-to-pass responsiveness and confirmation, and disconnect the first Host to verify that the other two phones can continue.
- [ ] Record device models, which phone hosted first, the results for discovery, passing and handoff, and any failures with steps to reproduce.

## Playtest procedure

1. Install the same revision on three phones, including at least one iPhone and one Android phone. Use the [mobile setup instructions](../../../README.md#run-the-offline-lobby) and grant the app its requested permissions.
2. On all three phones, disconnect from Wi-Fi networks and turn off mobile data and personal hotspots. Keep Bluetooth and the Wi-Fi radio on.
3. Have the iPhone create a lobby. On both guests, find the Host by nickname, enter the lobby code and a unique nickname, and confirm that all three phones show the same roster in join order. Start Classic from the Host.
4. Pass the bomb among the phones. Record any noticeable delay from the tap to the holder change, whether **Passing…** appears and clears, and whether all three screens agree on the new holder.
5. While a guest holds the bomb, disconnect the first Host by turning off its Bluetooth and Wi-Fi. Keep it offline through the reconnect window. Record which guest the two remaining phones show as Host, how long recovery takes, and whether both phones agree on the state and confirm another pass in the same game.
6. Restore the first Host’s radios. Start a fresh lobby with an Android phone as Host and repeat the discovery, pass, and handoff checks.

## Results

| Run | First Host model and OS | Guest models and OS in join order | Discovery and join | Pass and confirmation | Handoff and confirmed pass after recovery |
| --- | --- | --- | --- | --- | --- |
| iPhone first | Pending | Pending | Pending | Pending | Pending |
| Android first | Pending | Pending | Pending | Pending | Pending |

For each failure, record the build revision, run, steps to reproduce, expected and observed behavior, and whether a retry reproduced it.

## Comments

Flutter detected only the Linux desktop. Both physical runs are pending.
The full Flutter suite passed all 25 tests, including 9 simulated Host handoff tests.
Flutter analysis reported two informational deprecations for `package:flutter/material.dart` imports.
