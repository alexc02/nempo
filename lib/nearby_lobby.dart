import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:nearby_cross/constants/nearby_strategies.dart';
import 'package:nearby_cross/nearby_cross.dart';
import 'package:nearby_cross/nearby_cross_methods.dart';
import 'package:permission_handler/permission_handler.dart';

class NearbyLobby {
  static const serviceId = 'com.hotpotato.game';
  static const _strategy = NearbyStrategies.cluster;
  final _nearby = NearbyCross();

  NearbyLobby({
    required void Function(String id, String name, String lobbyId) found,
    required void Function(String id) lost,
    required void Function(String id) connected,
    required void Function(String id) disconnected,
    required void Function(String id) rejected,
    required void Function(String id, Map<String, dynamic> data) received,
  }) {
    _listen(NearbyCrossMethods.onEndpointFound, (id, args) {
      final bytes = args['endpointName'];
      if (bytes is! Uint8List) return;
      final advertisement = utf8.decode(bytes, allowMalformed: true);
      final lobbyPrefix = RegExp(r'^HP:([A-Za-z0-9_-]{32})\|');
      final match = lobbyPrefix.firstMatch(advertisement);
      if (match != null) {
        found(id, advertisement.substring(match.end), match[1]!);
      } else {
        found(id, advertisement, advertisement);
      }
    });
    _listen(NearbyCrossMethods.onEndpointLost, (id, _) => lost(id));
    _listen(NearbyCrossMethods.successfulConnection, (id, _) => connected(id));
    _listen(
        NearbyCrossMethods.endpointDisconnected, (id, _) => disconnected(id));
    _listen(NearbyCrossMethods.connectionRejected, (id, _) => rejected(id));
    _listen(NearbyCrossMethods.payloadReceived, (id, args) {
      final bytes = args['message'];
      if (bytes is! Uint8List || bytes.length > 8192) return;
      try {
        final message = jsonDecode(utf8.decode(bytes));
        if (message is Map<String, dynamic>) received(id, message);
      } on FormatException {
        // Ignore non-lobby payloads.
      }
    });
  }

  void _listen(
    NearbyCrossMethods method,
    void Function(String, Map<dynamic, dynamic>) callback,
  ) {
    _nearby.setMethodCallHandler(method, (MethodCall call) async {
      final args = call.arguments;
      if (args is! Map) return;
      final raw = args['endpointId'];
      final id =
          raw is Uint8List ? utf8.decode(raw, allowMalformed: true) : raw;
      if (id is String) callback(id, args);
    });
  }

  Future<void> _requestPermissions() async {
    if (!Platform.isAndroid) return;
    final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
    final statuses = await [
      if (sdk <= 32) Permission.locationWhenInUse,
      if (sdk >= 31) ...[
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.bluetoothAdvertise,
      ],
      if (sdk >= 33) Permission.nearbyWifiDevices,
    ].request();
    if (statuses.values.any((status) => !status.isGranted)) {
      throw StateError('Nearby permissions are required.');
    }
  }

  Future<void> advertise(String host, String lobbyId) async {
    await _requestPermissions();
    await _nearby.advertise(
      serviceId,
      Uint8List.fromList(utf8.encode('HP:$lobbyId|$host')),
      false,
      _strategy,
    );
  }

  Future<void> discover() async {
    await _requestPermissions();
    await _nearby.startDiscovery(
      serviceId,
      Uint8List.fromList(utf8.encode('Hot Potato')),
      _strategy,
    );
  }

  Future<void> connect(String id) async => _nearby.connect(id);
  Future<void> disconnect(String id) async => _nearby.disconnectFrom(id);
  Future<void> stopAdvertising() async => _nearby.stopAdvertising();
  Future<void> stopDiscovery() async => _nearby.stopDiscovering();

  Future<void> send(String id, Map<String, Object> data) async =>
      _nearby.sendData(Uint8List.fromList(utf8.encode(jsonEncode(data))), id);
}
