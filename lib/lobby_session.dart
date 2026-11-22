import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'classic_game.dart';
import 'lobby.dart';
import 'nearby_lobby.dart';

enum LobbyScreen { home, hosting, browsing }

class LobbySession extends ChangeNotifier {
  LobbySession({Random? gameRandom, Duration Function()? gameTime})
      : _gameRandom = gameRandom ?? Random() {
    final clock = Stopwatch()..start();
    _gameTime = gameTime ?? (() => clock.elapsed);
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

  final Random _gameRandom;
  late final Duration Function() _gameTime;
  ClassicGame? _game;
  ClassicState? _confirmedGame;
  ClassicState? _recordedGame;
  final _unconfirmedGame = <String>{};
  Timer? _gameRetry;
  Timer? _passBackTimer;
  Timer? _countdownTimer;
  int _countdown = 0;
  _PassRequest? _passRequest;
  int _requestId = 0;
  String? _localPlayer;

  LobbyScreen screen = LobbyScreen.home;
  String? error;
  bool busy = false;

  LobbySnapshot? get snapshot => _lobby?.snapshot ?? _remoteSnapshot;
  String? get code => _lobby?.code;
  bool get canStart => _lobby?.canStart ?? false;
  bool get joining => _joining != null;
  ClassicState? get game => _confirmedGame;
  String? get localPlayer => _localPlayer;
  int get countdown => _countdown;
  bool get passing => _passRequest != null;
  List<String> get activePlayers => [
        for (final name in snapshot?.players ?? <String>[])
          if (!(_confirmedGame?.eliminated.contains(name) ?? false)) name,
      ];

  bool canPassTo(String recipient) {
    final state = _confirmedGame;
    final active = activePlayers;
    return state != null &&
        state.phase == ClassicPhase.holding &&
        state.holder == _localPlayer &&
        !passing &&
        recipient != _localPlayer &&
        active.contains(recipient) &&
        !(state.delayedRecipient(active.length) == recipient &&
            _passBackTimer != null);
  }

  Map<String, String> get discovered => Map.unmodifiable(_discovered);

  Future<void> host(String nickname) async {
    if (busy || screen != LobbyScreen.home) return;
    if (!Lobby.validNickname(nickname)) {
      error = 'Enter a nickname of 1–24 characters.';
      notifyListeners();
      return;
    }
    _lobby = Lobby.create(nickname);
    _localPlayer = _lobby!.host;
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
      _localPlayer = null;
      _discovered.clear();
      screen = LobbyScreen.home;
      error =
          'Nearby could not start. Check Bluetooth, Wi-Fi, and permissions.';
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
    _localPlayer = nickname.trim();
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
    _localPlayer = null;
    _clearGame();
    error = message;
    if (disconnect && endpoint != null) unawaited(_disconnect(endpoint));
    notifyListeners();
  }

  void _connected(String endpoint) {
    if (_lobby != null) {
      _connections.add(endpoint);
      _admissionTimers.putIfAbsent(
          endpoint,
          () => Timer(_joinTimeout, () {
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
    _unconfirmedGame.remove(endpoint);
    _startBombWhenReady();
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
      if (_receiveGameFromGuest(endpoint, message)) return;
      final code = message['code'];
      final nickname = message['nickname'];
      if (message['type'] != 'join' || code is! String || nickname is! String) {
        return;
      }
      final reason = lobby.join(endpoint, code, nickname);
      if (reason != null) {
        unawaited(
            _sendRoster(endpoint, {'type': 'rejected', 'reason': reason}));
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
    } else if (_remoteSnapshot?.started ?? false) {
      _receiveGameFromHost(endpoint, message);
    }
  }

  void start() {
    final lobby = _lobby;
    if (lobby == null || !lobby.start()) return;
    _game = ClassicGame(
      roster: lobby.snapshot.players,
      random: _gameRandom,
      now: _gameTime,
      publish: _publishGame,
      record: (state) {
        _sendGameRecord(state);
        _retryGame();
      },
    );
    _publishRoster();
    _game!.start();
  }

  void pass(String recipient) {
    if (!canPassTo(recipient)) return;
    final revision = _confirmedGame!.revision;
    final request = _PassRequest(++_requestId, revision, recipient);
    _passRequest = request;
    final host = _hostEndpoint;
    if (host != null) {
      unawaited(_sendGame(host, request.toJson()));
      _retryGame();
    } else if (!_game!.pass(_localPlayer!, recipient, revision)) {
      _passRequest = null;
    }
    notifyListeners();
  }

  bool _receiveGameFromGuest(String endpoint, Map<String, dynamic> message) {
    final game = _game;
    final player = _lobby!.guestName(endpoint);
    final revision = message['revision'];
    switch (message['type']) {
      case 'gameRecordAck':
        if (game != null && player != null && revision is int) {
          game.acknowledge(player, revision);
        }
      case 'gameStateAck':
        if (revision == _confirmedGame?.revision) {
          _unconfirmedGame.remove(endpoint);
          _startBombWhenReady();
        }
      case 'gamePass':
        final request = _PassRequest.fromJson(message);
        final state = _confirmedGame;
        if (game == null ||
            player == null ||
            request == null ||
            state == null) {
          return true;
        }
        if (request.revision < state.revision) {
          // A retry may cross the confirmation. Bring the sender up to date.
          unawaited(_sendGame(endpoint, state.toJson('gameState')));
        } else if (!game.pass(player, request.recipient, request.revision)) {
          unawaited(_sendGame(endpoint, {
            'type': 'gamePassRejected',
            'requestId': request.id,
          }));
        }
      default:
        return false;
    }
    return true;
  }

  void _receiveGameFromHost(String endpoint, Map<String, dynamic> message) {
    final type = message['type'];
    if (type == 'gamePassRejected') {
      if (_passRequest != null && _passRequest!.id == message['requestId']) {
        _passRequest = null;
        notifyListeners();
      }
      return;
    }
    if (type != 'gameRecord' && type != 'gameState') return;
    final state = ClassicState.fromJson(message, _remoteSnapshot!.players);
    if (state == null) return;
    final confirmedRevision = _confirmedGame?.revision ?? 0;
    if (type == 'gameRecord') {
      if (state.revision <= confirmedRevision ||
          state.revision < (_recordedGame?.revision ?? 0)) {
        return;
      }
      _recordedGame = state;
      unawaited(_sendGame(endpoint, {
        'type': 'gameRecordAck',
        'revision': state.revision,
      }));
    } else {
      if (state.revision > confirmedRevision) {
        if (state.revision >= (_recordedGame?.revision ?? 0)) {
          _recordedGame = null;
        }
        _showConfirmedGame(state);
      }
      if (state.phase != ClassicPhase.countdown ||
          state.revision < confirmedRevision ||
          _countdown == 0) {
        _ackGameState(endpoint, state);
      }
    }
  }

  void _ackGameState(String host, ClassicState state) {
    unawaited(_sendGame(host, {
      'type': 'gameStateAck',
      'revision': state.revision,
    }));
  }

  void _startCountdown(ClassicState state) {
    _countdown = 3;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _countdown--;
      if (_countdown == 0) {
        timer.cancel();
        _countdownTimer = null;
        final host = _hostEndpoint;
        if (host != null) {
          _ackGameState(host, state);
        } else {
          _startBombWhenReady();
        }
      }
      notifyListeners();
    });
  }

  void _startBombWhenReady() {
    if (_confirmedGame?.phase == ClassicPhase.countdown &&
        _countdown == 0 &&
        _unconfirmedGame.isEmpty) {
      _game?.finishCountdown();
    }
  }

  void _showConfirmedGame(ClassicState state) {
    _confirmedGame = state;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _countdown = 0;
    if (state.phase == ClassicPhase.countdown) _startCountdown(state);
    _passRequest = null;
    _passBackTimer?.cancel();
    _passBackTimer = null;
    if (state.holder == _localPlayer &&
        state.delayedRecipient(activePlayers.length) != null) {
      _passBackTimer = Timer(ClassicGame.passBackDelay, () {
        _passBackTimer = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  void _publishGame(ClassicState state) {
    _unconfirmedGame
      ..clear()
      ..addAll(_lobby!.guests.where(_connections.contains));
    _showConfirmedGame(state);
    _sendGameState(state);
    _retryGame();
  }

  void _sendGameState(ClassicState state) {
    final message = state.toJson('gameState');
    for (final endpoint in _unconfirmedGame.toList()) {
      unawaited(_sendGame(endpoint, message));
    }
  }

  void _sendGameRecord(ClassicState state) {
    final message = state.toJson('gameRecord');
    for (final endpoint in _lobby!.guests.where(_connections.contains)) {
      unawaited(_sendGame(endpoint, message));
    }
  }

  void _retryGame() {
    _gameRetry ??= Timer.periodic(const Duration(milliseconds: 250), (timer) {
      final record = _game?.pending;
      final request = _passRequest;
      final host = _hostEndpoint;
      if (_unconfirmedGame.isEmpty && record == null && request == null) {
        timer.cancel();
        _gameRetry = null;
        return;
      }
      if (_unconfirmedGame.isNotEmpty) _sendGameState(_confirmedGame!);
      if (record != null) _sendGameRecord(record);
      if (request != null && host != null)
        unawaited(_sendGame(host, request.toJson()));
    });
  }

  Future<void> _sendGame(String endpoint, Map<String, Object> message) async {
    try {
      await _nearby.send(endpoint, message);
    } catch (_) {
      // Outstanding game messages are retried until confirmed.
    }
  }

  void _clearGame() {
    _game?.dispose();
    _game = null;
    _confirmedGame = null;
    _recordedGame = null;
    _unconfirmedGame.clear();
    _gameRetry?.cancel();
    _gameRetry = null;
    _passBackTimer?.cancel();
    _passBackTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _countdown = 0;
    _passRequest = null;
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

  @override
  void dispose() {
    _clearGame();
    super.dispose();
  }

  Future<void> leave() async {
    if (busy) return;
    busy = true;
    final previous = screen;
    final endpoints = {
      ..._connections,
      if (_hostEndpoint != null) _hostEndpoint!
    };
    _clearGame();
    _localPlayer = null;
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

class _PassRequest {
  const _PassRequest(this.id, this.revision, this.recipient);

  final int id;
  final int revision;
  final String recipient;

  Map<String, Object> toJson() => {
        'type': 'gamePass',
        'requestId': id,
        'revision': revision,
        'recipient': recipient,
      };

  static _PassRequest? fromJson(Map<String, dynamic> message) {
    final id = message['requestId'];
    final revision = message['revision'];
    final recipient = message['recipient'];
    if (id is! int || revision is! int || recipient is! String) return null;
    return _PassRequest(id, revision, recipient);
  }
}
