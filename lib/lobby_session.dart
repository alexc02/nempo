import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'classic_game.dart';
import 'classic_handoff.dart';
import 'lobby.dart';
import 'nearby_lobby.dart';
import 'questions.dart';

part 'lobby_handoff.dart';

enum LobbyScreen { home, hosting, browsing }

enum _Advertisement { none, peer, host }

class LobbySession extends ChangeNotifier {
  LobbySession({
    Random? gameRandom,
    Duration Function()? gameTime,
    SharedPreferences? preferences,
    MethodChannel nearbyChannel = const MethodChannel('nearby_cross'),
  })  : _gameRandom = gameRandom ?? Random(),
        _preferences = preferences {
    final clock = Stopwatch()..start();
    _gameTime = gameTime ?? (() => clock.elapsed);
    _nearby = NearbyLobby(
      channel: nearbyChannel,
      found: (id, name, lobbyId, peer) {
        if (peer) {
          _foundGamePeer(id, name, lobbyId);
          return;
        }
        if (screen != LobbyScreen.browsing) return;
        _discovered[id] = (name: name, lobbyId: lobbyId);
        if (reconnecting && lobbyId == _guestIdentity?.lobbyId) {
          _findReconnectHost();
        }
        notifyListeners();
      },
      lost: (id) {
        _peerAdvertisements.remove(id);
        if (_discovered.remove(id) != null) notifyListeners();
      },
      connected: _connected,
      disconnected: _disconnected,
      rejected: (id) {
        if (_hostEndpoint == id && _reconnecting != null) {
          _retryReconnect();
        } else if (_hostEndpoint == id && _remoteSnapshot == null) {
          _finishJoin('Could not connect to the Host.');
        }
      },
      received: _received,
    );
  }

  static const _winnerAnnouncement = Duration(seconds: 3);
  static const _joinTimeout = Duration(seconds: 15);
  static const _savedGuestKey = 'classicGuest';
  static const _soundKey = 'bombSound';
  static const _vibrationKey = 'bombVibration';
  static const _languageKey = 'playerLanguage';
  static const _nicknameKey = 'nickname';
  static const _howToKey = 'howToSeen';
  late final NearbyLobby _nearby;
  final SharedPreferences? _preferences;
  final _discovered = <String, ({String name, String lobbyId})>{};
  final _connections = <String>{};
  final _admissionTimers = <String, Timer>{};
  final _unconfirmedRoster = <String>{};
  Timer? _rosterRetry;
  Lobby? _lobby;
  bool _modeChanged = false;
  LobbySnapshot? _remoteSnapshot;
  String? _hostEndpoint;
  Map<String, Object>? _joinRequest;
  Timer? _joining;
  bool _listening = false;

  final Random _gameRandom;
  late final Duration Function() _gameTime;
  late bool _soundEnabled = _preferences?.getBool(_soundKey) ?? true;
  late bool _vibrationEnabled = _preferences?.getBool(_vibrationKey) ?? true;
  late PlayerLanguage _language = PlayerLanguage.values
          .asNameMap()[_preferences?.getString(_languageKey)] ??
      PlayerLanguage.english;
  late bool _howToSeen = _preferences?.getBool(_howToKey) ?? false;
  ClassicGame? _game;
  ClassicState? get _confirmedGame => _confirmedFrame?.state;
  Duration? _guestBombDeadline;
  final _unconfirmedGame = <String>{};
  Timer? _gameRetry;
  Timer? _lobbyReturn;
  Timer? _deferredRoster;
  Duration? _winnerVisibleUntil;
  Map<String, Object>? _previousWinner;
  // The lobby revision when it last reopened. Game state revisions restart
  // at each rematch, so game messages also carry this value.
  int _gameEpoch = 0;
  Timer? _passBackTimer;
  Duration? _passBackDeadline;
  Duration _passBackRemaining = Duration.zero;
  Timer? _countdownTimer;
  Duration _countdownRemaining = Duration.zero;
  Duration? _countdownDeadline;
  int _countdown = 0;
  _HolderRequest? _holderRequest;
  int _requestId = 0;
  String? _localPlayer;
  _GuestIdentity? _guestIdentity;
  String? _lobbyId;
  String? _lobbyCode;
  Future<void>? _lobbyAdvertisement;
  _Advertisement _advertisement = _Advertisement.none;
  String? _leader;
  int _hostTerm = 0;
  int _electionTerm = 0;
  int _promisedTerm = 0;
  Duration? _electionRetryAt;
  final _peerTokens = <String, String>{};
  final _peerEndpoints = <String, String>{};
  final _peerAdvertisements = <String, String>{};
  final _peerAttempts = <String, Duration>{};
  final _absentSince = <String, Duration>{};
  final _suspendedPeers = <String>{};
  bool _meshDiscovering = false;
  Timer? _groupTicker;
  Timer? _handoffTimeout;
  Duration? _handoffStarted;
  Duration _lastHostHeard = Duration.zero;
  Duration _lastQuorumHeard = Duration.zero;
  Duration _lastCheckpointAt = Duration.zero;
  ClassicHandoff? _handoff;
  String? _grantedCandidate;
  List<String> _hostGrants = const [];
  List<String> _electionMembers = const [];
  Duration? _restoringClock;
  GameFrame? _confirmedFrame;
  GameFrame? _recordedFrame;
  GameFrame? _clockFrame;
  int _checkpoint = 0;
  final _clockVotes = <String>{};
  final _recordWitnesses = <int, Set<String>>{};
  bool _gameAbandoned = false;

  final _reconnectPlayers = <String, String>{};
  Timer? _reconnecting;
  Timer? _reconnectRetry;
  Duration? _reconnectAttemptAt;
  final _triedReconnectEndpoints = <String>{};
  bool _foreground = true;
  int _presenceSequence = 0;
  bool _presencePending = false;
  final _guestPresenceSequences = <String, int>{};

  LobbyScreen screen = LobbyScreen.home;
  String? error;
  bool busy = false;

  LobbySnapshot? get snapshot => _lobby?.snapshot ?? _remoteSnapshot;
  String? get code => _lobby?.code;
  bool get canStart => (_lobby?.canStart ?? false) && !waitingForMode;
  bool get waitingForMode => _modeChanged && _unconfirmedRoster.isNotEmpty;
  bool get joining => _joining != null;
  ClassicState? get game => _confirmedGame;
  String? get localPlayer => _localPlayer;
  String? get gameHost => _leader;
  bool get handingOff => _handoffStarted != null && !_gameAbandoned;
  bool get gameAbandoned => _gameAbandoned;
  void _changed() => notifyListeners();
  int get countdown => _countdown;
  bool get passing => _holderRequest is _PassRequest;
  String? get passingTo => switch (_holderRequest) {
        _PassRequest(:final recipient) => recipient,
        _ => null,
      };
  bool get answering => _holderRequest is _AnswerRequest;
  PlayerLanguage get language => _language;

  QuestionText? get question {
    final state = game;
    if (state == null || state.holder == null || state.holder != localPlayer) {
      return null;
    }
    final challenge = state.challenge;
    if (challenge == null) return null;
    return questions[challenge.questionId]!.inLanguage(language);
  }

  bool get canAnswer =>
      _localHoldingState?.challenge?.answered == false &&
      _holderRequest == null;
  bool get reconnecting => _reconnecting != null;
  bool get soundEnabled => _soundEnabled;
  bool get vibrationEnabled => _vibrationEnabled;
  bool get gameOpen =>
      screen != LobbyScreen.home &&
      !_gameAbandoned &&
      (game != null || (snapshot?.started ?? false) || reconnecting);

  ClassicState? get _localHoldingState {
    final state = game;
    if (state == null ||
        state.phase != ClassicPhase.holding ||
        state.holder != localPlayer ||
        state.paused ||
        handingOff ||
        reconnecting ||
        gameAbandoned ||
        !_foreground) {
      return null;
    }
    return state;
  }

  Duration? get localBombTime {
    if (_localHoldingState == null) return null;
    final remaining = _game?.remaining ?? _guestBombDeadline! - _gameTime();
    return remaining < Duration.zero ? Duration.zero : remaining;
  }

  void setLanguage(PlayerLanguage language) {
    if (_language == language) return;
    _language = language;
    unawaited(_preferences?.setString(_languageKey, language.name));
    notifyListeners();
  }

  /// The nickname this phone last played under.
  String get savedNickname => _preferences?.getString(_nicknameKey) ?? '';

  void rememberNickname(String nickname) {
    final trimmed = nickname.trim();
    if (trimmed.isNotEmpty) {
      unawaited(_preferences?.setString(_nicknameKey, trimmed));
    }
  }

  bool get howToSeen => _howToSeen;

  void markHowToSeen() {
    if (_howToSeen) return;
    _howToSeen = true;
    unawaited(_preferences?.setBool(_howToKey, true));
    notifyListeners();
  }

  void setSoundEnabled(bool enabled) {
    _soundEnabled = enabled;
    unawaited(_preferences?.setBool(_soundKey, enabled));
    notifyListeners();
  }

  void setVibrationEnabled(bool enabled) {
    _vibrationEnabled = enabled;
    unawaited(_preferences?.setBool(_vibrationKey, enabled));
    notifyListeners();
  }

  Iterable<String> get _connectedGuests => _lobby!.guests.where((endpoint) =>
      _connections.contains(endpoint) &&
      !_admissionTimers.containsKey(endpoint));
  List<String> get activePlayers => [
        for (final name in snapshot?.players ?? <String>[])
          if (!(_confirmedGame?.eliminated.contains(name) ?? false)) name,
      ];

  bool canPassTo(String recipient) {
    final state = _localHoldingState;
    final active = activePlayers;
    return state != null &&
        state.passUnlocked &&
        _holderRequest == null &&
        recipient != _localPlayer &&
        active.contains(recipient) &&
        !(state.delayedRecipient(active.length) == recipient &&
            _passBackTimer != null);
  }

  /// The sender the local holder must wait for before passing back, and how
  /// much of the pass-back delay is left.
  ({String recipient, Duration remaining})? get passBackLock {
    final state = _localHoldingState;
    final deadline = _passBackDeadline;
    if (state == null || deadline == null || _passBackTimer == null) {
      return null;
    }
    final recipient = state.delayedRecipient(activePlayers.length);
    if (recipient == null) return null;
    final remaining = deadline - _gameTime();
    return (
      recipient: recipient,
      remaining: remaining < Duration.zero ? Duration.zero : remaining,
    );
  }

  Map<String, String> get discovered => Map.unmodifiable({
        for (final entry in _discovered.entries) entry.key: entry.value.name,
      });

  Future<void> host(String nickname) async {
    if (busy || screen != LobbyScreen.home) return;
    if (!Lobby.validNickname(nickname)) {
      error = 'Enter a nickname of 1–24 characters.';
      notifyListeners();
      return;
    }
    _lobby = Lobby.create(nickname);
    _localPlayer = _lobby!.host;
    _lobbyId = _newToken();
    _lobbyCode = _lobby!.code;
    await _open(LobbyScreen.hosting, () async {
      await _nearby.advertise(_lobby!.host, _lobbyId!);
      _advertisement = _Advertisement.host;
    });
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
    final token = _newToken();
    _guestIdentity =
        _GuestIdentity(_discovered[endpoint]!.lobbyId, nickname.trim(), token);
    _joinRequest = {
      'type': 'join',
      'nickname': nickname.trim(),
      'code': code,
      'reconnectToken': token,
    };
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
    _connections.remove(endpoint);
    _clearJoinAttempt();
    _remoteSnapshot = null;
    _localPlayer = null;
    _clearGame();
    _forgetGuest();
    error = message;
    if (disconnect && endpoint != null) unawaited(_disconnect(endpoint));
    notifyListeners();
  }

  void _connected(String endpoint) {
    if (_peerTokens.isNotEmpty &&
        (_lobby == null || endpoint != _hostEndpoint)) {
      _connections.add(endpoint);
      if (!_peerEndpoints.containsValue(endpoint)) {
        _admissionTimers.putIfAbsent(
            endpoint,
            () => Timer(_joinTimeout, () {
                  _disconnected(endpoint);
                  unawaited(_disconnect(endpoint));
                }));
      }
      _sendPeerHello(endpoint);
      return;
    }
    if (_lobby != null) {
      if (!_connections.add(endpoint)) return;
      _admissionTimers.putIfAbsent(
          endpoint,
          () => Timer(_joinTimeout, () {
                _disconnected(endpoint);
                unawaited(_disconnect(endpoint));
              }));
      return;
    }
    final request = _joinRequest;
    if (_hostEndpoint == endpoint && reconnecting) {
      _connections.add(endpoint);
      _sendReconnect();
    } else if (_hostEndpoint == endpoint && request != null) {
      _connections.add(endpoint);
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
    _lostGamePeer(endpoint);
    _guestPresenceSequences.remove(endpoint);
    _unconfirmedRoster.remove(endpoint);
    _unconfirmedGame.remove(endpoint);
    final player = _lobby?.guestName(endpoint);
    if (player != null && !handingOff) _game?.setAvailable(player, false);
    _startBombWhenReady();
    _stopRosterRetryIfConfirmed();
    _admissionTimers.remove(endpoint)?.cancel();
    if (_lobby?.leave(endpoint) ?? false) {
      _reconnectPlayers.removeWhere((_, name) => name == player);
      _publishRoster();
    }
    if (_hostEndpoint == endpoint) {
      if (_peerTokens.isNotEmpty && _confirmedFrame != null) {
        _beginHandoff();
      } else if (reconnecting) {
        _retryReconnect();
      } else if (_remoteSnapshot != null && _guestIdentity != null) {
        _beginReconnect();
      } else {
        _finishJoin('Disconnected from the Host.', disconnect: false);
      }
    }
  }

  void _received(String endpoint, Map<String, dynamic> message) {
    if (_receiveHandoff(endpoint, message)) return;
    final lobby = _lobby;
    if (lobby != null && _connections.contains(endpoint)) {
      if (message['type'] == 'gameReconnect') {
        _rejoinGuest(endpoint, message);
        return;
      }
      if (message['type'] == 'rosterAck') {
        if (message['revision'] == lobby.snapshot.revision) {
          final wasWaiting = waitingForMode;
          _unconfirmedRoster.remove(endpoint);
          _stopRosterRetryIfConfirmed();
          if (wasWaiting && !waitingForMode) notifyListeners();
        }
        return;
      }
      if (lobby.snapshot.started &&
          !_admissionTimers.containsKey(endpoint) &&
          _receiveGameFromGuest(endpoint, message)) return;
      final code = message['code'];
      final nickname = message['nickname'];
      if (message['type'] != 'join' || code is! String || nickname is! String) {
        return;
      }
      final reason = lobby.snapshot.started
          ? 'The game has started.'
          : lobby.join(endpoint, code, nickname);
      if (reason != null) {
        unawaited(
            _sendRoster(endpoint, {'type': 'rejected', 'reason': reason}));
      } else {
        final token = message['reconnectToken'];
        if (token is String && token.length <= 64) {
          final player = lobby.guestName(endpoint)!;
          if (!_reconnectPlayers.containsValue(player)) {
            _reconnectPlayers.putIfAbsent(token, () => player);
          }
        }
        _admissionTimers.remove(endpoint)?.cancel();
        _publishRoster();
      }
      return;
    }

    if (_hostEndpoint != endpoint) return;
    if (reconnecting) {
      if (message['type'] == 'gameRejoined')
        _acceptReconnect(endpoint, message);
      if (message['type'] == 'gameReconnectRejected') {
        _tryNextReconnectEndpoint();
      }
    } else if (joining && message['type'] == 'rejected') {
      final reason = message['reason'];
      _finishJoin(reason is String ? reason : 'The Host declined the request.');
    } else if (message['type'] == 'roster') {
      final incoming = LobbySnapshot.fromJson(message);
      final epoch = message['gameEpoch'] ?? 0;
      if (incoming == null || epoch is! int || epoch < _gameEpoch) return;
      if (incoming.revision > (_remoteSnapshot?.revision ?? -1)) {
        if (epoch > _gameEpoch &&
            (_remoteSnapshot?.started ?? false) &&
            _deferRosterForWinner(endpoint, message)) return;
        if (epoch != _gameEpoch ||
            (!incoming.started && _remoteSnapshot?.started == true)) {
          _clearGame(keepLobby: true);
        }
        _gameEpoch = epoch;
        _remoteSnapshot = incoming;
        _acceptGroup(message['group'], incoming);
        _clearJoinAttempt();
        _saveGuest();
        if (incoming.started && !_foreground) _reportPresence();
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

  bool _deferRosterForWinner(String endpoint, Map<String, dynamic> message) {
    final previousWinner = message['previousWinner'];
    if (_winnerVisibleUntil == null &&
        previousWinner is Map<String, dynamic> &&
        previousWinner['gameEpoch'] == _gameEpoch) {
      final frame =
          GameFrame.fromJson(previousWinner, _remoteSnapshot!.players);
      if (frame != null && frame.state.phase == ClassicPhase.winner) {
        _showConfirmedGame(frame);
      }
    }
    final deadline = _winnerVisibleUntil;
    if (deadline == null) return false;
    final remaining = deadline - _gameTime();
    if (remaining <= Duration.zero) return false;
    _deferredRoster?.cancel();
    _deferredRoster = Timer(remaining, () {
      _deferredRoster = null;
      _received(endpoint, message);
    });
    return true;
  }

  void setForeground(bool foreground) {
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (_peerTokens.isNotEmpty) {
      for (final endpoint in _peerEndpoints.values) {
        _sendPeerHello(endpoint);
      }
    }
    final player = _localPlayer;
    if (_game != null && player != null) {
      _game!.setAvailable(player, foreground);
    } else if (reconnecting) {
      _presenceSequence++;
      if (_connections.contains(_hostEndpoint)) {
        _sendReconnect();
      } else if (foreground) {
        _connectForReturn();
      }
    } else if (_remoteSnapshot?.started ?? false) {
      _reportPresence();
    }
  }

  void _reportPresence() {
    _presenceSequence++;
    _presencePending = true;
    _sendPresence();
    _retryGame();
  }

  void _sendPresence() {
    final host = _hostEndpoint;
    if (host == null || reconnecting) return;
    unawaited(_sendGame(host, {
      'type': 'gamePresence',
      'available': _foreground,
      'sequence': _presenceSequence,
    }));
  }

  Future<void> restoreGame() async {
    final saved = _preferences?.getStringList(_savedGuestKey);
    if (saved == null || saved.length != 3 || screen != LobbyScreen.home)
      return;
    _guestIdentity = _GuestIdentity(saved[0], saved[1], saved[2]);
    _localPlayer = saved[1];
    _beginReconnect();
    await browse();
    if (screen == LobbyScreen.home) _finishJoin('Could not find the Host.');
  }

  void _saveGuest() {
    final identity = _guestIdentity;
    final preferences = _preferences;
    if (identity == null || preferences == null) return;
    unawaited(preferences.setStringList(
        _savedGuestKey, [identity.lobbyId, identity.player, identity.token]));
  }

  void _forgetGuest() {
    _guestIdentity = null;
    final preferences = _preferences;
    if (preferences != null) unawaited(preferences.remove(_savedGuestKey));
  }

  void _beginReconnect() {
    _holderRequest = null;
    _presencePending = false;
    _reconnecting = Timer(
      ClassicGame.reconnectWindow,
      () => _finishJoin('The reconnect window expired.'),
    );
    _reconnectRetry = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _connectForReturn(),
    );
    _connectForReturn();
    notifyListeners();
  }

  void _findReconnectHost() {
    if (!reconnecting || _hostEndpoint != null || !_foreground) return;
    final candidates = _discovered.entries
        .where((entry) => entry.value.lobbyId == _guestIdentity?.lobbyId);
    if (candidates.isEmpty) return;
    if (candidates
        .every((entry) => _triedReconnectEndpoints.contains(entry.key))) {
      _triedReconnectEndpoints.clear();
    }
    _hostEndpoint = candidates
        .firstWhere((entry) => !_triedReconnectEndpoints.contains(entry.key))
        .key;
    _connectForReturn();
  }

  void _connectForReturn() {
    final endpoint = _hostEndpoint;
    if (!reconnecting || !_foreground) return;
    if (endpoint == null) {
      _findReconnectHost();
      return;
    }
    final attempted = _reconnectAttemptAt;
    if (attempted != null &&
        _gameTime() - attempted >= const Duration(milliseconds: 1500)) {
      _tryNextReconnectEndpoint();
    } else if (_connections.contains(endpoint)) {
      _sendReconnect();
    } else if (attempted == null) {
      _reconnectAttemptAt = _gameTime();
      unawaited(_nearby.connect(endpoint).catchError((Object _) {
        if (_hostEndpoint == endpoint) _retryReconnect();
      }));
    }
  }

  void _retryReconnect() {
    if (!reconnecting) return;
    _tryNextReconnectEndpoint();
  }

  void _tryNextReconnectEndpoint() {
    final endpoint = _hostEndpoint;
    if (endpoint != null) {
      _triedReconnectEndpoints.add(endpoint);
      if (_connections.remove(endpoint)) unawaited(_disconnect(endpoint));
    }
    _hostEndpoint = null;
    _reconnectAttemptAt = null;
    // Defer the next connect to the retry timer, even on an immediate error.
  }

  void _sendReconnect() {
    _reconnectAttemptAt ??= _gameTime();
    unawaited(_sendGame(_hostEndpoint!, {
      'type': 'gameReconnect',
      'reconnectToken': _guestIdentity!.token,
      'available': _foreground,
      'sequence': _presenceSequence,
    }));
  }

  void _rejoinGuest(String endpoint, Map<String, dynamic> message) {
    final game = _game;
    final player = _reconnectPlayers[message['reconnectToken']];
    final lobby = _lobby!;
    if (game == null ||
        player == null ||
        !game.members.contains(player) ||
        _confirmedGame!.forfeited.contains(player)) {
      unawaited(_sendGame(endpoint, {'type': 'gameReconnectRejected'}));
      return;
    }
    final previous = lobby.reconnect(player, endpoint);
    if (previous == null) {
      unawaited(_sendGame(endpoint, {'type': 'gameReconnectRejected'}));
      return;
    }
    if (previous != endpoint) {
      _connections.remove(previous);
      _unconfirmedGame.remove(previous);
      _unconfirmedRoster.remove(previous);
      _guestPresenceSequences.remove(previous);
      unawaited(_disconnect(previous));
    }
    _admissionTimers.remove(endpoint)?.cancel();
    if (_peerTokens.containsKey(player)) _registerGamePeer(player, endpoint);
    final sequence = message['sequence'];
    final available = message['available'];
    if (sequence is int && available is bool) {
      _applyPresence(endpoint, player, available, sequence);
    } else if (!_guestPresenceSequences.containsKey(endpoint)) {
      _applyPresence(endpoint, player, true, 0);
    }
    if (_confirmedGame!.forfeited.contains(player)) {
      unawaited(_sendGame(endpoint, {'type': 'gameReconnectRejected'}));
      return;
    }
    final deadline = _countdownDeadline;
    final remaining =
        deadline == null ? _countdownRemaining : deadline - _gameTime();
    unawaited(_sendGame(endpoint, {
      'type': 'gameRejoined',
      'roster': _rosterMessage(),
      'state': _confirmedFrame?.toJson('gameState') ??
          _confirmedGame!.toJson('gameState'),
      'hostTerm': _hostTerm,
      'leader': _leader ?? lobby.host,
      'grants': _hostGrants,
      'electionMembers': _electionMembers,
      if (_confirmedGame!.phase == ClassicPhase.countdown)
        'countdownMicros': max(0, remaining.inMicroseconds),
    }));
  }

  void _acceptReconnect(String endpoint, Map<String, dynamic> message) {
    final roster = message['roster'];
    final state = message['state'];
    if (roster is! Map<String, dynamic> || state is! Map<String, dynamic>)
      return;
    final snapshot = LobbySnapshot.fromJson(roster);
    final epoch = roster['gameEpoch'] ?? 0;
    if (snapshot == null ||
        !snapshot.started ||
        epoch is! int ||
        epoch < _gameEpoch ||
        snapshot.revision < (_remoteSnapshot?.revision ?? -1) ||
        !snapshot.players.contains(_localPlayer) ||
        ClassicState.fromJson(state, snapshot.players) == null) return;
    if (epoch != _gameEpoch) _clearGame(keepLobby: true);
    _gameEpoch = epoch;
    _remoteSnapshot = snapshot;
    final term = message['hostTerm'];
    final leader = message['leader'];
    if (term is int &&
        term >= 0 &&
        leader is String &&
        snapshot.players.contains(leader)) {
      _hostTerm = term;
      _leader = leader;
      _hostGrants = _playersIn(message['grants'], snapshot.players) ?? [];
      _electionMembers =
          _playersIn(message['electionMembers'], snapshot.players) ?? [];
    }
    _acceptGroup(roster['group'], snapshot);
    _clearReconnect();
    final micros = message['countdownMicros'];
    _receiveGameFromHost(
        endpoint,
        {
          ...state,
          'hostTerm': _hostTerm,
          'gameEpoch': _gameEpoch,
        },
        countdownRemaining: micros is int && micros >= 0 && micros <= 3000000
            ? Duration(microseconds: micros)
            : null);
    if (!_foreground) _reportPresence();
    notifyListeners();
  }

  void _clearReconnect() {
    _reconnecting?.cancel();
    _reconnecting = null;
    _reconnectRetry?.cancel();
    _reconnectRetry = null;
    _reconnectAttemptAt = null;
    _triedReconnectEndpoints.clear();
  }

  void _applyPresence(
      String endpoint, String player, bool available, int sequence) {
    if (sequence <= (_guestPresenceSequences[endpoint] ?? -1)) return;
    _guestPresenceSequences[endpoint] = sequence;
    _noteAvailability(player, available);
    _game!.setAvailable(player, available);
  }

  void selectMode(GameMode mode) {
    if (!(_lobby?.selectMode(mode) ?? false)) return;
    _modeChanged = true;
    _publishRoster();
  }

  void start() {
    final lobby = _lobby;
    if (lobby == null || waitingForMode || !lobby.start()) return;
    _modeChanged = false;
    final identity =
        _guestIdentity ?? _GuestIdentity(_lobbyId!, lobby.host, _newToken());
    _guestIdentity = identity;
    _reconnectPlayers[identity.token] = identity.player;
    _leader = lobby.host;
    for (final entry in _reconnectPlayers.entries) {
      _peerTokens[entry.value] = entry.key;
    }
    for (final endpoint in _connectedGuests) {
      _peerEndpoints[lobby.guestName(endpoint)!] = endpoint;
    }
    _saveGuest();
    _startGroup();
    _game = _newClassicGame();
    _publishRoster();
    _game!.start();
  }

  ClassicGame _newClassicGame() => ClassicGame(
        roster: snapshot!.players,
        host: _localPlayer,
        mode: snapshot!.mode,
        random: _gameRandom,
        now: _gameTime,
        publish: _publishGame,
        record: (state) {
          _recordedFrame = GameFrame(state, _phaseRemaining(state));
          _sendGameRecord(state);
          _retryGame();
        },
      );

  void pass(String recipient) {
    if (!canPassTo(recipient)) return;
    _submit(_PassRequest(++_requestId, _confirmedGame!.revision, recipient));
  }

  void answer(int option) {
    if (!canAnswer || option < 0 || option >= question!.options.length) return;
    _submit(_AnswerRequest(++_requestId, _confirmedGame!.revision, option));
  }

  void _submit(_HolderRequest request) {
    _holderRequest = request;
    final host = _hostEndpoint;
    if (host != null) {
      unawaited(_sendGame(host, request.toJson()));
      _retryGame();
    } else if (!request.apply(_game!, _localPlayer!)) {
      _holderRequest = null;
    }
    notifyListeners();
  }

  bool _receiveGameFromGuest(String endpoint, Map<String, dynamic> message) {
    if ((message['gameEpoch'] ?? 0) != _gameEpoch) return true;
    if (handingOff || _gameAbandoned) return true;
    if (_hostTerm != 0 && message['hostTerm'] != _hostTerm) return true;
    final game = _game;
    final player = _lobby!.guestName(endpoint);
    final revision = message['revision'];
    switch (message['type']) {
      case 'gamePresence':
        final available = message['available'];
        final sequence = message['sequence'];
        if (game != null &&
            player != null &&
            available is bool &&
            sequence is int) {
          _applyPresence(endpoint, player, available, sequence);
          unawaited(_sendGame(endpoint, {
            'type': 'gamePresenceAck',
            'sequence': sequence,
          }));
        }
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
      case 'gameAnswer':
        final request = _HolderRequest.fromJson(message);
        final state = _confirmedGame;
        if (game == null ||
            player == null ||
            request == null ||
            state == null) {
          return true;
        }
        if (request.revision < state.revision) {
          // A retry may cross the confirmation. Bring the sender up to date.
          unawaited(_sendGame(endpoint, _confirmedFrame!.toJson('gameState')));
        } else if (!request.apply(game, player)) {
          unawaited(_sendGame(endpoint, {
            'type': request.rejectionType,
            'requestId': request.id,
          }));
        }
      default:
        return false;
    }
    return true;
  }

  void _receiveGameFromHost(String endpoint, Map<String, dynamic> message,
      {Duration? countdownRemaining}) {
    final type = message['type'];
    if ((message['gameEpoch'] ?? 0) != _gameEpoch ||
        _gameAbandoned ||
        handingOff ||
        (_hostTerm != 0 && message['hostTerm'] != _hostTerm)) return;
    if (type == 'gamePresenceAck') {
      if (message['sequence'] == _presenceSequence) _presencePending = false;
      return;
    }
    final request = _holderRequest;
    if (request != null && type == request.rejectionType) {
      if (request.id == message['requestId']) {
        _holderRequest = null;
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
          state.revision < (_recordedFrame?.state.revision ?? 0)) {
        return;
      }
      _recordedFrame = GameFrame.fromJson(message, snapshot!.players);
      if (_recordedFrame != null) {
        _broadcast({
          'type': 'recordWitness',
          'revision': state.revision,
        });
      }
      unawaited(_sendGame(endpoint, {
        'type': 'gameRecordAck',
        'revision': state.revision,
      }));
    } else {
      if (state.revision > confirmedRevision) {
        if (state.revision >= (_recordedFrame?.state.revision ?? 0)) {
          _recordedFrame = null;
        }
        _clockFrame = null;
        final frame = GameFrame.fromJson(message, snapshot!.players) ??
            GameFrame(state, const Duration(seconds: 3));
        _showConfirmedGame(frame, countdownRemaining: countdownRemaining);
      }
      if (state.paused ||
          state.phase != ClassicPhase.countdown ||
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

  void _tickCountdown(ClassicState state) {
    final remaining = _countdownDeadline! - _gameTime();
    _countdownTimer = null;
    if (remaining <= Duration.zero) {
      _countdownRemaining = Duration.zero;
      _countdownDeadline = null;
      _countdown = 0;
      final host = _hostEndpoint;
      if (host != null) {
        _ackGameState(host, state);
      } else {
        _startBombWhenReady();
      }
      return;
    }
    _countdown =
        (remaining.inMicroseconds / Duration.microsecondsPerSecond).ceil();
    final nextTick = remaining - Duration(seconds: _countdown - 1);
    _countdownTimer = Timer(nextTick, () {
      _tickCountdown(state);
      notifyListeners();
    });
  }

  void _startBombWhenReady() {
    if (_confirmedGame?.phase == ClassicPhase.countdown &&
        !_confirmedGame!.paused &&
        _countdown == 0 &&
        _unconfirmedGame.isEmpty) {
      _game?.finishCountdown();
    }
  }

  void _showConfirmedGame(GameFrame frame, {Duration? countdownRemaining}) {
    final previous = _confirmedGame;
    final state = frame.state;
    if (state.phase == ClassicPhase.winner &&
        previous?.phase != ClassicPhase.winner) {
      _winnerVisibleUntil = _gameTime() + _winnerAnnouncement;
    }
    _setConfirmedFrame(frame);
    _recordWitnesses.removeWhere((revision, _) => revision <= state.revision);
    _countdownTimer?.cancel();
    _countdownTimer = null;
    final deadline = _countdownDeadline;
    _countdownDeadline = null;
    if (state.phase == ClassicPhase.countdown) {
      if (countdownRemaining != null) {
        _countdownRemaining = countdownRemaining;
      } else if (previous?.phase != ClassicPhase.countdown ||
          previous?.round != state.round) {
        _countdownRemaining = const Duration(seconds: 3);
        _countdown = 3;
      } else if (deadline != null) {
        _countdownRemaining = deadline - _gameTime();
      }
      if (!state.paused && _countdownRemaining > Duration.zero) {
        _countdownDeadline = _gameTime() + _countdownRemaining;
        _tickCountdown(state);
      } else if (_countdownRemaining <= Duration.zero) {
        _countdown = 0;
      } else {
        _countdown = (_countdownRemaining.inMicroseconds /
                Duration.microsecondsPerSecond)
            .ceil();
      }
    } else {
      _countdown = 0;
      _countdownRemaining = Duration.zero;
    }
    _holderRequest = null;
    _updatePassBack(previous, state);
    notifyListeners();
  }

  void _setConfirmedFrame(GameFrame frame) {
    final previous = _confirmedGame;
    _confirmedFrame = frame;
    final state = frame.state;
    if (_game != null || state.phase != ClassicPhase.holding || state.paused) {
      _guestBombDeadline = null;
      return;
    }
    final deadline = _gameTime() + frame.remaining;
    final earlier = _guestBombDeadline;
    // A delayed checkpoint from the same running round cannot extend its fuse.
    if (previous?.round != state.round ||
        earlier == null ||
        deadline < earlier) {
      _guestBombDeadline = deadline;
    }
  }

  void _updatePassBack(ClassicState? previous, ClassicState state) {
    _passBackTimer?.cancel();
    _passBackTimer = null;
    final deadline = _passBackDeadline;
    _passBackDeadline = null;
    final recipient = state.delayedRecipient(activePlayers.length);
    if (state.holder != _localPlayer || recipient == null) {
      _passBackRemaining = Duration.zero;
      return;
    }
    if (previous?.holder != state.holder ||
        previous?.previousSender != recipient ||
        previous?.round != state.round) {
      _passBackRemaining = ClassicGame.passBackDelay;
    } else if (deadline != null) {
      _passBackRemaining = deadline - _gameTime();
    }
    if (!state.paused && _passBackRemaining > Duration.zero) {
      _passBackDeadline = _gameTime() + _passBackRemaining;
      _passBackTimer = Timer(_passBackRemaining, () {
        _passBackDeadline = null;
        _passBackRemaining = Duration.zero;
        _passBackTimer = null;
        notifyListeners();
      });
    }
  }

  void _publishGame(ClassicState state) {
    final remaining = _restoringClock ?? _phaseRemaining(state);
    final frame = GameFrame(state, remaining, _checkpoint);
    _clockFrame = null;
    _recordedFrame = null;
    _unconfirmedGame
      ..clear()
      ..addAll(_connectedGuests);
    _showConfirmedGame(frame, countdownRemaining: _restoringClock);
    _sendGameState(state);
    _retryGame();
    _scheduleLobbyReturn();
  }

  void _scheduleLobbyReturn() {
    if (_game == null ||
        _confirmedGame?.phase != ClassicPhase.winner ||
        _lobbyReturn != null) return;
    _lobbyReturn = Timer(_winnerAnnouncement, () {
      _lobbyReturn = null;
      final lobby = _lobby!;
      final previousWinner = {
        ..._confirmedFrame!.toJson('gameState'),
        'gameEpoch': _gameEpoch,
      };
      lobby.reopen(_connections);
      _reconnectPlayers
          .removeWhere((_, player) => !lobby.snapshot.players.contains(player));
      _clearGame(keepLobby: true);
      _gameEpoch = lobby.snapshot.revision;
      _previousWinner = previousWinner;
      _publishRoster();
      _updateAdvertisement(_Advertisement.host);
    });
  }

  void _updateAdvertisement(_Advertisement role) {
    if (_lobbyAdvertisement == null && _advertisement == role) return;
    final lobbyId = _lobbyId!;
    final player = _localPlayer!;
    final operation =
        _changeAdvertisement(_lobbyAdvertisement, lobbyId, player, role);
    _lobbyAdvertisement = operation;
    unawaited(operation.whenComplete(() {
      if (_lobbyAdvertisement == operation) _lobbyAdvertisement = null;
    }));
  }

  Future<void> _changeAdvertisement(Future<void>? previous, String lobbyId,
      String player, _Advertisement role) async {
    await previous;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (_lobbyId != lobbyId || _advertisement == role) return;
      try {
        await _nearby.advertise(player, lobbyId,
            peer: role == _Advertisement.peer,
            replace: _advertisement != _Advertisement.none);
        _advertisement = role;
        return;
      } catch (_) {
        if (attempt < 2) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
      }
    }
    if (_lobbyId == lobbyId) {
      error =
          'Nearby could not start. Check Bluetooth, Wi-Fi, and permissions.';
      notifyListeners();
    }
  }

  void _sendGameState(ClassicState state) {
    final message =
        _confirmedFrame?.toJson('gameState') ?? state.toJson('gameState');
    for (final endpoint in _unconfirmedGame.toList()) {
      unawaited(_sendGame(endpoint, message));
    }
  }

  void _sendGameRecord(ClassicState state) {
    final message =
        _recordedFrame?.toJson('gameRecord') ?? state.toJson('gameRecord');
    for (final endpoint in _connectedGuests) {
      unawaited(_sendGame(endpoint, message));
    }
  }

  void _retryGame() {
    _gameRetry ??= Timer.periodic(const Duration(milliseconds: 250), (timer) {
      final record = _game?.pending;
      final request = _holderRequest;
      final host = _hostEndpoint;
      if (_unconfirmedGame.isEmpty &&
          record == null &&
          request == null &&
          !_presencePending) {
        timer.cancel();
        _gameRetry = null;
        return;
      }
      if (_unconfirmedGame.isNotEmpty) _sendGameState(_confirmedGame!);
      if (record != null) _sendGameRecord(record);
      if (_presencePending) _sendPresence();
      if (request != null && host != null)
        unawaited(_sendGame(host, request.toJson()));
    });
  }

  Future<void> _sendGame(String endpoint, Map<String, Object> message) async {
    try {
      await _nearby.send(endpoint, {
        ...message,
        if (_hostTerm != 0) 'hostTerm': _hostTerm,
        if (_gameEpoch != 0) 'gameEpoch': _gameEpoch,
      });
    } catch (_) {
      // Outstanding game messages are retried until confirmed.
    }
  }

  void _clearGame({bool keepLobby = false}) {
    _clearGroup(keepLobby: keepLobby);
    _lobbyReturn?.cancel();
    _lobbyReturn = null;
    _deferredRoster?.cancel();
    _deferredRoster = null;
    _winnerVisibleUntil = null;
    _previousWinner = null;
    _game?.dispose();
    _game = null;
    _unconfirmedGame.clear();
    _gameRetry?.cancel();
    _gameRetry = null;
    _passBackTimer?.cancel();
    _passBackTimer = null;
    _passBackDeadline = null;
    _passBackRemaining = Duration.zero;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _countdownDeadline = null;
    _countdownRemaining = Duration.zero;
    _countdown = 0;
    _holderRequest = null;
    _clearReconnect();
    _presencePending = false;
    _guestPresenceSequences.clear();
    if (!keepLobby) {
      _lobbyId = null;
      _lobbyCode = null;
      _gameEpoch = 0;
      _reconnectPlayers.clear();
    }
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
    final message = _rosterMessage();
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
    _nearby.dispose();
    super.dispose();
  }

  Future<void> leave() async {
    if (busy) return;
    busy = true;
    final previous = screen;
    final advertisement = _lobbyAdvertisement;
    _lobbyAdvertisement = null;
    final meshDiscovering = _meshDiscovering;
    final endpoints = {
      ..._connections,
      if (_hostEndpoint != null) _hostEndpoint!
    };
    _clearGame();
    _forgetGuest();
    _localPlayer = null;
    _lobby = null;
    _modeChanged = false;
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
      await advertisement;
      if (_advertisement != _Advertisement.none) {
        await _nearby.stopAdvertising();
      }
      if (meshDiscovering || (_listening && previous == LobbyScreen.browsing)) {
        await _nearby.stopDiscovery();
      }
    } catch (_) {
      error = 'Nearby could not stop cleanly. Restart the app if needed.';
    } finally {
      _discovered.clear();
      _listening = false;
      _advertisement = _Advertisement.none;
      screen = LobbyScreen.home;
      busy = false;
      notifyListeners();
    }
  }
}

String _newToken() {
  final random = Random.secure();
  return base64UrlEncode(List.generate(24, (_) => random.nextInt(256)));
}

class _GuestIdentity {
  const _GuestIdentity(this.lobbyId, this.player, this.token);

  final String lobbyId;
  final String player;
  final String token;
}

sealed class _HolderRequest {
  const _HolderRequest(this.id, this.revision);

  final int id;
  final int revision;

  String get type;
  String get rejectionType => '${type}Rejected';

  Map<String, Object> toJson() => {
        'type': type,
        'requestId': id,
        'revision': revision,
      };

  bool apply(ClassicGame game, String player);

  static _HolderRequest? fromJson(Map<String, dynamic> message) {
    final id = message['requestId'];
    final revision = message['revision'];
    if (id is! int || revision is! int) return null;
    return switch (message) {
      {'type': 'gamePass', 'recipient': final String name} =>
        _PassRequest(id, revision, name),
      {'type': 'gameAnswer', 'option': final int option} =>
        _AnswerRequest(id, revision, option),
      _ => null,
    };
  }
}

class _PassRequest extends _HolderRequest {
  const _PassRequest(super.id, super.revision, this.recipient);

  final String recipient;

  @override
  String get type => 'gamePass';

  @override
  Map<String, Object> toJson() => {...super.toJson(), 'recipient': recipient};

  @override
  bool apply(ClassicGame game, String player) =>
      game.pass(player, recipient, revision);
}

class _AnswerRequest extends _HolderRequest {
  const _AnswerRequest(super.id, super.revision, this.option);

  final int option;

  @override
  String get type => 'gameAnswer';

  @override
  Map<String, Object> toJson() => {...super.toJson(), 'option': option};

  @override
  bool apply(ClassicGame game, String player) =>
      game.answer(player, option, revision);
}
