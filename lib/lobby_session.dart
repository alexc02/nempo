import 'dart:async';

import 'package:flutter/foundation.dart';

import 'lobby.dart';
import 'nearby_lobby.dart';

enum LobbyScreen { home, hosting, browsing }

class LobbySession extends ChangeNotifier {
  LobbySession() {
    _nearby = NearbyLobby(
      found: (id, name) {
        if (screen != LobbyScreen.browsing) return;
        _discovered[id] = name;
        notifyListeners();
      },
      lost: (id) {
        if (_discovered.remove(id) != null) notifyListeners();
      },
      connected: _connected,
      disconnected: _disconnected,
      rejected: (id) {
        if (_hostEndpoint == id && _remoteSnapshot == null) {
          _finishJoin('Could not connect to the Host.');
        }
      },
      received: _received,
    );
  }

  static const _joinTimeout = Duration(seconds: 15);
  late final NearbyLobby _nearby;
  final _discovered = <String, String>{};
  final _connections = <String>{};
  final _admissionTimers = <String, Timer>{};
  final _unconfirmedRoster = <String>{};
  Timer? _rosterRetry;
  Lobby? _lobby;
  LobbySnapshot? _remoteSnapshot;
  String? _hostEndpoint;
  Map<String, Object>? _joinRequest;
  Timer? _joining;
  bool _listening = false;

  LobbyScreen screen = LobbyScreen.home;
  String? error;
  bool busy = false;

  LobbySnapshot? get snapshot => _lobby?.snapshot ?? _remoteSnapshot;
  String? get code => _lobby?.code;
  bool get canStart => _lobby?.canStart ?? false;
  bool get joining => _joining != null;
  Map<String, String> get discovered => Map.unmodifiable(_discovered);

  Future<void> host(String nickname) async {
    if (busy || screen != LobbyScreen.home) return;
    if (!Lobby.validNickname(nickname)) {
      error = 'Enter a nickname of 1–24 characters.';
      notifyListeners();
      return;
    }
    _lobby = Lobby.create(nickname);
    await _open(LobbyScreen.hosting, () => _nearby.advertise(_lobby!.host));
  }

  Future<void> browse() => _open(LobbyScreen.browsing, _nearby.discover);

  Future<void> _open(LobbyScreen next, Future<void> Function() open) async {
    if (busy || screen != LobbyScreen.home) return;
    busy = true;
    screen = next;
    error = null;
    notifyListeners();
    try {
      await open();
      _listening = true;
    } catch (_) {
      _lobby = null;
      _discovered.clear();
      screen = LobbyScreen.home;
      error = 'Nearby could not start. Check Bluetooth, Wi-Fi, and permissions.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> join(String endpoint, String nickname, String code) async {
    if (busy ||
        joining ||
        snapshot != null ||
        screen != LobbyScreen.browsing ||
        !_discovered.containsKey(endpoint)) {
      error = 'That lobby is no longer available.';
      notifyListeners();
      return;
    }
    _hostEndpoint = endpoint;
    _joinRequest = {'type': 'join', 'nickname': nickname.trim(), 'code': code};
    final attempt = Timer(
      _joinTimeout,
      () => _finishJoin('The Host did not respond.'),
    );
    _joining = attempt;
    error = null;
    notifyListeners();
    try {
      await _nearby.connect(endpoint);
    } catch (_) {
      if (_joining == attempt) {
        _finishJoin('Could not connect to the Host.');
      }
    }
  }

  void _clearJoinAttempt() {
    _joinRequest = null;
    _joining?.cancel();
    _joining = null;
  }

  void _finishJoin(String message, {bool disconnect = true}) {
    final endpoint = _hostEndpoint;
    _hostEndpoint = null;
    _clearJoinAttempt();
    _remoteSnapshot = null;
    error = message;
    if (disconnect && endpoint != null) unawaited(_disconnect(endpoint));
    notifyListeners();
  }

  void _connected(String endpoint) {
    if (_lobby != null) {
      _connections.add(endpoint);
      _admissionTimers.putIfAbsent(endpoint, () => Timer(_joinTimeout, () {
        _disconnected(endpoint);
        unawaited(_disconnect(endpoint));
      }));
      return;
    }
    final request = _joinRequest;
    if (_hostEndpoint == endpoint && request != null) {
      _joinRequest = null;
      unawaited(_sendJoin(endpoint, request, _joining!));
    } else if (_hostEndpoint != endpoint) {
      unawaited(_disconnect(endpoint));
    }
  }

  Future<void> _sendJoin(
    String endpoint,
    Map<String, Object> request,
    Timer attempt,
  ) async {
    try {
      await _nearby.send(endpoint, request);
    } catch (_) {
      if (_joining == attempt) {
        _finishJoin('Could not send the join request.');
      }
    }
  }

  void _disconnected(String endpoint) {
    _connections.remove(endpoint);
    _unconfirmedRoster.remove(endpoint);
    _stopRosterRetryIfConfirmed();
    _admissionTimers.remove(endpoint)?.cancel();
    if (_lobby?.leave(endpoint) ?? false) _publishRoster();
    if (_hostEndpoint == endpoint) {
      _finishJoin('Disconnected from the Host.', disconnect: false);
    }
  }

  void _received(String endpoint, Map<String, dynamic> message) {
    final lobby = _lobby;
    if (lobby != null && _connections.contains(endpoint)) {
      if (message['type'] == 'rosterAck') {
        if (message['revision'] == lobby.snapshot.revision) {
          _unconfirmedRoster.remove(endpoint);
          _stopRosterRetryIfConfirmed();
        }
        return;
      }
      final code = message['code'];
      final nickname = message['nickname'];
      if (message['type'] != 'join' || code is! String || nickname is! String) {
        return;
      }
      final reason = lobby.join(endpoint, code, nickname);
      if (reason != null) {
        unawaited(_sendRoster(endpoint, {'type': 'rejected', 'reason': reason}));
      } else {
        _admissionTimers.remove(endpoint)?.cancel();
        _publishRoster();
      }
      return;
    }

    if (_hostEndpoint != endpoint) return;
    if (joining && message['type'] == 'rejected') {
      final reason = message['reason'];
      _finishJoin(reason is String ? reason : 'The Host declined the request.');
    } else if (message['type'] == 'roster') {
      final incoming = LobbySnapshot.fromJson(message);
      if (incoming == null) return;
      if (incoming.revision > (_remoteSnapshot?.revision ?? -1)) {
        _remoteSnapshot = incoming;
        _clearJoinAttempt();
        notifyListeners();
      }
      unawaited(_sendRoster(endpoint, {
        'type': 'rosterAck',
        'revision': incoming.revision,
      }));
    }
  }

  void start() {
    if (_lobby?.start() ?? false) _publishRoster();
  }

  void _publishRoster() {
    _unconfirmedRoster
      ..clear()
      ..addAll(_lobby!.guests.where(_connections.contains));
    _sendPendingRoster();
    if (_unconfirmedRoster.isNotEmpty) {
      _rosterRetry ??= Timer.periodic(
        const Duration(seconds: 2),
        (_) => _sendPendingRoster(),
      );
    }
    _stopRosterRetryIfConfirmed();
    notifyListeners();
  }

  void _sendPendingRoster() {
    final message = _lobby!.snapshot.toJson();
    for (final endpoint in _unconfirmedRoster.toList()) {
      unawaited(_sendRoster(endpoint, message));
    }
  }

  void _stopRosterRetryIfConfirmed() {
    if (_unconfirmedRoster.isEmpty) {
      _rosterRetry?.cancel();
      _rosterRetry = null;
    }
  }

  Future<void> _sendRoster(String endpoint, Map<String, Object> message) async {
    try {
      await _nearby.send(endpoint, message);
    } catch (_) {
      await _disconnect(endpoint);
      _disconnected(endpoint);
    }
  }

  Future<void> _disconnect(String endpoint) async {
    try {
      await _nearby.disconnect(endpoint);
    } catch (_) {
      // The endpoint may already be gone.
    }
  }

  Future<void> leave() async {
    if (busy) return;
    busy = true;
    final previous = screen;
    final endpoints = {..._connections, if (_hostEndpoint != null) _hostEndpoint!};
    _lobby = null;
    _remoteSnapshot = null;
    _hostEndpoint = null;
    _clearJoinAttempt();
    _connections.clear();
    _unconfirmedRoster.clear();
    _stopRosterRetryIfConfirmed();
    for (final timer in _admissionTimers.values) {
      timer.cancel();
    }
    _admissionTimers.clear();
    _discovered.clear();
    error = null;
    notifyListeners();
    try {
      await Future.wait(endpoints.map(_disconnect));
      if (_listening) {
        if (previous == LobbyScreen.hosting) {
          await _nearby.stopAdvertising();
        } else if (previous == LobbyScreen.browsing) {
          await _nearby.stopDiscovery();
        }
      }
    } catch (_) {
      error = 'Nearby could not stop cleanly. Restart the app if needed.';
    } finally {
      _discovered.clear();
      _listening = false;
      screen = LobbyScreen.home;
      busy = false;
      notifyListeners();
    }
  }
}
