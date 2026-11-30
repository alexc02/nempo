# Prototype offline play with Nearby Connections Cluster mode

Use Google Nearby Connections in Cluster mode for the three-phone prototype so the remaining phones can communicate directly when the Host disconnects. With no internet or shared Wi-Fi network, verify lobby discovery, bomb passing, and Host handoff on a mixed iPhone and Android group, once with an iPhone as the initial Host and once with an Android phone as the initial Host.

Build the prototype in Flutter, with the UI and game rules in Dart. Try `nearby_cross` first and use a small native bridge to the Nearby Connections SDKs if the plugin cannot support the offline playtest or Host handoff.

[Cross-platform support](https://developers.google.com/nearby/) · [Cluster strategy](https://developers.google.com/nearby/connections/strategies#cluster) · [nearby_cross package](https://pub.dev/packages/nearby_cross)
