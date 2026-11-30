import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:nearby_cross/constants/nearby_strategies.dart';
import 'package:nearby_cross/nearby_cross_methods.dart';
import 'package:permission_handler/permission_handler.dart';

import 'app_strings.dart';

class NearbyLobby {
  static const serviceId = 'com.hotpotato.game';
  static const _strategy = NearbyStrategies.cluster;
  final MethodChannel _channel;

  NearbyLobby({
    MethodChannel channel = const MethodChannel('nearby_cross'),
    required void Function(String id, String name, String lobbyId, bool peer)
        found,
    required void Function(String id) lost,
    required void Function(String id) connected,
    required void Function(String id) disconnected,
    required void Function(String id) rejected,
    required void Function(String id, Map<String, dynamic> data) received,
  }) : _channel = channel {
    _listen(NearbyCrossMethods.onEndpointFound, (id, args) {
      final bytes = args['endpointName'];
      if (bytes is! Uint8List) return;
      final advertisement = utf8.decode(bytes, allowMalformed: true);
      final lobbyPrefix = RegExp(r'^H[PG]:([A-Za-z0-9_-]{32})\|');
      final match = lobbyPrefix.firstMatch(advertisement);
      if (match != null) {
        final name = advertisement.substring(match.end);
        found(id, name, match[1]!, advertisement.startsWith('HG:'));
      } else {
        found(id, advertisement, advertisement, false);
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
    _channel.setMethodCallHandler(
        (call) async => _handlers[call.method]?.call(call));
  }

  void _listen(
    NearbyCrossMethods method,
    void Function(String, Map<dynamic, dynamic>) callback,
  ) {
    _handlers[method.getString()] = (MethodCall call) async {
      final args = call.arguments;
      if (args is! Map) return;
      final raw = args['endpointId'];
      final id =
          raw is Uint8List ? utf8.decode(raw, allowMalformed: true) : raw;
      if (id is String) callback(id, args);
    };
  }

  final _handlers = <String, Future<void> Function(MethodCall)>{};

  void dispose() => _channel.setMethodCallHandler(null);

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

  Future<void> advertise(String host, String lobbyId,
      {bool peer = false, bool replace = false}) async {
    if (!peer && !replace) await _requestPermissions();
    if (replace && !Platform.isIOS) await stopAdvertising();
    final prefix = peer ? 'HG' : 'HP';
    await _channel.invokeMethod<void>('startAdvertising', {
      'serviceId': serviceId,
      'username': Uint8List.fromList(utf8.encode('$prefix:$lobbyId|$host')),
      'manualAcceptConnections': '0',
      if (replace && Platform.isIOS) 'replaceAdvertisement': true,
      'strategy': _strategy.toStrategyString(),
    });
  }

  Future<void> discover({bool requestPermissions = true}) async {
    if (requestPermissions) await _requestPermissions();
    await _channel.invokeMethod<void>('startDiscovery', {
      'serviceId': serviceId,
      'username': Uint8List.fromList(utf8.encode(appName)),
      'strategy': _strategy.toStrategyString(),
    });
  }

  Future<void> connect(String id) =>
      _channel.invokeMethod<void>('connect', {'endpointId': id});

  Future<void> disconnect(String id) =>
      _channel.invokeMethod<void>('disconnectFrom', {'endpointId': id});

  Future<void> stopAdvertising() =>
      _channel.invokeMethod<void>('stopAdvertising');
  Future<void> stopDiscovery() =>
      _channel.invokeMethod<void>('stopDiscovering');

  Future<void> send(String id, Map<String, Object> data) =>
      _channel.invokeMethod<void>('sendData', {
        'data': Uint8List.fromList(utf8.encode(jsonEncode(data))),
        'endpointId': id,
      });
}
