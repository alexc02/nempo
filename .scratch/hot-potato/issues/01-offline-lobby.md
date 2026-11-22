# 01: Discover and join an offline lobby

**What to build:** Create a lobby on one phone and let nearby players discover and join it inside the Flutter and Dart app.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Use Nearby Connections in Cluster mode. Try nearby_cross first and add a small native bridge if needed.
- [ ] An iPhone and an Android phone can discover and join a lobby without accounts, internet, a shared Wi-Fi network, or a manually configured hotspot.
- [ ] The creator becomes Host and sees the short code. Joining requires the correct code and a nickname unique within the lobby.
- [ ] All connected players see the same roster in join order. The Host can start once three players have joined. Test an eight-player lobby and reject a ninth player.

## Comments

The Flutter lobby implementation and automated lobby-rule tests are in the
repository. Completion is pending a Flutter analysis and test run, Android
and iOS builds, and offline device verification. The local environment lacks
Flutter and attached phones. See the README for the device acceptance steps.
