# Hot Potato

## Run the offline lobby

Install Flutter with the Android toolchain, or Flutter, CocoaPods and Xcode for
iPhone. From the repository root, generate the platform runners and prepare the
pinned Nearby plugin.

```sh
python3 tool/setup_mobile.py
flutter analyze
flutter test
```

On Android, use an Android phone with Google Play services and run
`flutter run -d <device-id>`. Allow the Nearby permissions when prompted.

On macOS, install the pods with `cd ios && pod install` once the Flutter tooling
has generated the Podfile. If the Podfile is absent, run
`flutter build ios --config-only --no-codesign` from the repository root to
generate the CocoaPods setup. Open `ios/Runner.xcworkspace` and add Google's
`https://github.com/google/nearby` Swift package to the Pods project's
`nearby_cross` target. Link the `NearbyConnections` product there, set the
deployment target to at least iOS 13, and configure signing on the Runner target.
Accept the Bluetooth and local network prompts on the phone. See the
[plugin setup](https://pub.dev/packages/nearby_cross) and
[Google's iOS setup](https://developers.google.com/nearby/connections/swift/get-started)
for Xcode details.

The setup script applies the Android manifest and iOS usage descriptions and
patches the local plugin copy for Gradle namespacing and iOS role changes.
Run the script again after `flutter clean` to restore the local plugin copy.

## Verify the lobby on phones

1. Disconnect the phones from Wi-Fi networks and turn off mobile data and
   personal hotspots. Keep Bluetooth and the Wi-Fi radios enabled.
2. Create a lobby on iPhone, then find its advertised Host nickname on Android.
   Try a wrong code and the Host’s nickname before joining with the right code
   and a unique nickname. Repeat with Android as Host.
3. With two players in the lobby, verify Start is disabled. Join a third
   phone and verify only the Host can start. Verify all phones show the same
   roster and receive the started state.
4. In a fresh lobby, join seven guests in sequence. Compare the roster on all
   eight phones. Attempt to join from a ninth phone with a valid code and a new
   nickname. It should see the full-lobby error while the eight-player roster
   stays in join order.
