part of 'lobby_session.dart';

extension on LobbySession {
  Map<String, Object> _rosterMessage() => {
        ..._lobby!.snapshot.toJson(),
        if (_gameEpoch != 0) 'gameEpoch': _gameEpoch,
        if (_previousWinner != null) 'previousWinner': _previousWinner!,
        if (_lobby!.snapshot.started)
          'group': {
            'id': _lobbyId!,
            'code': _lobby!.code,
            'tokens': _peerTokens,
          },
      };

  void _acceptGroup(Object? value, LobbySnapshot roster) {
    if (!roster.started ||
        value is! Map<String, dynamic> ||
        value['id'] != _guestIdentity?.lobbyId) return;
    final tokens = value['tokens'];
    if (tokens is! Map<String, dynamic> ||
        tokens[_localPlayer] != _guestIdentity!.token ||
        tokens.entries.any((entry) =>
            !roster.players.contains(entry.key) || entry.value is! String)) {
      return;
    }
    _lobbyId = value['id'] as String;
    final code = value['code'];
    if (code is String && RegExp(r'^\d{6}$').hasMatch(code)) {
      _lobbyCode = code;
    }
    _leader ??= roster.host;
    _peerTokens.addAll(tokens.cast<String, String>());
    _peerEndpoints[_leader!] = _hostEndpoint!;
    _startGroup();
    for (final endpoint in _connections) {
      if (endpoint != _hostEndpoint) _sendPeerHello(endpoint);
    }
  }

  void _startGroup() {
    _lastHostHeard = _gameTime();
    _lastQuorumHeard = _lastHostHeard;
    _groupTicker ??=
        Timer.periodic(const Duration(milliseconds: 250), (_) => _tickGroup());
    if (screen == LobbyScreen.browsing &&
        _advertisement == _Advertisement.none &&
        _lobbyAdvertisement == null) {
      _updateAdvertisement(_Advertisement.peer);
    }
    if (screen == LobbyScreen.hosting && !_meshDiscovering) {
      _meshDiscovering = true;
      unawaited(
          _nearby.discover(requestPermissions: false).catchError((Object _) {
        _meshDiscovering = false;
      }));
    }
  }

  void _foundGamePeer(String endpoint, String player, String lobbyId) {
    if (_peerTokens.isEmpty &&
        reconnecting &&
        _guestIdentity?.lobbyId == lobbyId) {
      // A relaunched phone first tries the original Host advertisement, then
      // rotates through the remaining lobby phones until it finds the Host.
      _discovered[endpoint] = (name: player, lobbyId: lobbyId);
      _findReconnectHost();
      return;
    }
    if (lobbyId != _lobbyId || player == _localPlayer) return;
    _peerAdvertisements[endpoint] = player;
    _peerAttempts.remove(endpoint);
    if (_peerTokens.isNotEmpty) _connectGamePeers();
  }

  void _connectGamePeers() {
    if (!_foreground) return;
    final players = snapshot!.players;
    final now = _gameTime();
    for (final entry in _peerAdvertisements.entries) {
      if (!_peerTokens.containsKey(entry.value) ||
          _peerEndpoints.containsKey(entry.value) ||
          _connections.contains(entry.key)) continue;
      // The earlier player dials to avoid two simultaneous mesh connections.
      // The original Host already has links to the guests and uses its
      // original advertisement when restoring a lost connection.
      if (players.indexOf(_localPlayer!) > players.indexOf(entry.value)) {
        continue;
      }
      final attempted = _peerAttempts[entry.key];
      if (attempted != null && now - attempted < const Duration(seconds: 1)) {
        continue;
      }
      _peerAttempts[entry.key] = now;
      unawaited(_nearby.connect(entry.key).catchError((Object _) {}));
    }
  }

  void _sendPeerHello(String endpoint) {
    unawaited(_sendGame(endpoint, {
      'type': 'groupHello',
      'lobbyId': _lobbyId!,
      'player': _localPlayer!,
      'token': _peerTokens[_localPlayer]!,
      'available': _foreground,
      'sequence': _presenceSequence,
    }));
  }

  void _registerGamePeer(String player, String endpoint) {
    final previous = _peerEndpoints[player];
    _peerEndpoints[player] = endpoint;
    _admissionTimers.remove(endpoint)?.cancel();
    if (previous != null && previous != endpoint) {
      _connections.remove(previous);
      _unconfirmedGame.remove(previous);
      _guestPresenceSequences.remove(previous);
      unawaited(_disconnect(previous));
    }
  }

  void _noteAvailability(String player, bool available) {
    if (available) {
      _suspendedPeers.remove(player);
      _absentSince.remove(player);
    } else {
      _suspendedPeers.add(player);
      _absentSince.putIfAbsent(player, _gameTime);
    }
  }

  void _lostGamePeer(String endpoint) {
    final player = _playerAt(endpoint);
    if (player == null) return;
    _peerEndpoints.remove(player);
    _peerAttempts.remove(endpoint);
    _absentSince.putIfAbsent(player, _gameTime);
    _handoff?.reports.remove(player);
    _handoff?.votes.remove(player);
    if (player == _leader) _beginHandoff();
    _checkHostMajority();
  }

  String? _playerAt(String endpoint) {
    for (final entry in _peerEndpoints.entries) {
      if (entry.value == endpoint) return entry.key;
    }
    return null;
  }

  List<String> get _members =>
      _confirmedFrame?.state.members ?? snapshot!.players;

  int get _majority => _members.length ~/ 2 + 1;

  void _checkHostMajority() {
    if (_game == null ||
        _confirmedFrame == null ||
        _confirmedGame?.phase == ClassicPhase.winner) return;
    final present = _members.where((player) =>
        player == _localPlayer || _peerEndpoints.containsKey(player));
    if (present.length < _majority) _beginHandoff();
  }

  Duration _phaseRemaining(ClassicState state) {
    if (state.phase == ClassicPhase.countdown) {
      if (_confirmedGame?.phase != ClassicPhase.countdown ||
          _confirmedGame?.round != state.round) {
        return const Duration(seconds: 3);
      }
      final deadline = _countdownDeadline;
      if (deadline == null) return _countdownRemaining;
      final remaining = deadline - _gameTime();
      return remaining.isNegative ? Duration.zero : remaining;
    }
    if (state.phase == ClassicPhase.elimination &&
        _confirmedGame?.phase == ClassicPhase.holding) {
      return const Duration(seconds: 2);
    }
    return _game?.remaining ?? Duration.zero;
  }

  void _tickGroup() {
    if (snapshot == null) return;
    _connectGamePeers();
    for (final endpoint in _connections) {
      if (_admissionTimers.containsKey(endpoint)) _sendPeerHello(endpoint);
    }
    final frame = _confirmedFrame;
    if (frame == null || _gameAbandoned) return;
    if (handingOff) {
      _tickElection();
    } else if (_game != null) {
      if (frame.state.phase != ClassicPhase.winner &&
          _gameTime() - _lastQuorumHeard >= const Duration(seconds: 3)) {
        _beginHandoff();
        return;
      }
      _startBombWhenReady();
      if (_gameTime() - _lastCheckpointAt >= const Duration(seconds: 1)) {
        _lastCheckpointAt = _gameTime();
        _sendClock();
      }
      if (frame.state.phase != ClassicPhase.winner) {
        for (final entry in _absentSince.entries.toList()) {
          if (_gameTime() - entry.value >= ClassicGame.reconnectWindow &&
              frame.state.eliminated.contains(entry.key)) {
            _game!.removeExpired(entry.key);
          }
        }
      }
    } else if (_gameTime() - _lastHostHeard >= const Duration(seconds: 3)) {
      _beginHandoff();
    }
  }

  void _broadcast(Map<String, Object> message) {
    for (final endpoint in _peerEndpoints.values.toList()) {
      unawaited(_sendGame(endpoint, message));
    }
  }

  void _sendClock() {
    final state = _confirmedGame!;
    _clockFrame = GameFrame(state, _phaseRemaining(state), ++_checkpoint);
    _clockVotes
      ..clear()
      ..add(_localPlayer!);
    _broadcast({
      ..._clockFrame!.toJson('gameClock'),
      'leader': _leader!,
      'grants': _hostGrants,
      'electionMembers': _electionMembers,
      'confirmed': _confirmedFrame!.toJson('frame'),
    });
    _confirmClock();
  }

  void _confirmClock() {
    final frame = _clockFrame;
    if (frame == null || _clockVotes.length < _majority) return;
    _setConfirmedFrame(frame);
    _lastQuorumHeard = _gameTime();
    _clockFrame = null;
    _broadcast(frame.toJson('gameClockConfirmed'));
  }

  void _beginHandoff() {
    if (handingOff ||
        _gameAbandoned ||
        _peerTokens.isEmpty ||
        _confirmedFrame == null) return;
    final now = _gameTime();
    _handoffStarted = now;
    _advanceElection(_hostTerm + 1);
    _handoff = ClassicHandoff(
      snapshot!.players,
      _leader!,
      _localPlayer!,
      RecoveryReport(
          _confirmedFrame!, _recordedFrame, _clockFrame, _recordWitnesses),
    );
    for (final player in _members) {
      if (player != _localPlayer && !_peerEndpoints.containsKey(player)) {
        _absentSince.putIfAbsent(player, () => now);
      }
    }
    _lobbyReturn?.cancel();
    _lobbyReturn = null;
    _game?.dispose();
    _game = null;
    _gameRetry?.cancel();
    _gameRetry = null;
    _unconfirmedGame.clear();
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _passBackTimer?.cancel();
    _passBackTimer = null;
    _handoffTimeout = Timer(ClassicGame.reconnectWindow, () {
      _gameAbandoned = _confirmedGame?.phase != ClassicPhase.winner;
      _changed();
    });
    _tickElection();
    _changed();
  }

  void _advanceElection(int term) {
    _electionTerm = term;
    _electionRetryAt = _gameTime() + const Duration(seconds: 2);
    _grantedCandidate = null;
    _handoff?.votes.clear();
  }

  void _tickElection() {
    final election = _handoff!;
    if (_gameTime() >= _electionRetryAt!) {
      _advanceElection(_electionTerm + 1);
    }
    final term = _electionTerm;
    if (_foreground &&
        _grantedCandidate == null &&
        _gameTime() - _handoffStarted! >= const Duration(milliseconds: 500)) {
      _grantedCandidate = election.candidate;
      if (_grantedCandidate != null) {
        _promisedTerm = term;
        election.votes[_localPlayer!] = _grantedCandidate!;
      }
    }
    if (_foreground) {
      _broadcast({
        'type': 'handoffReport',
        'term': term,
        'previousHost': election.previousHost,
        ...election.report.toJson(),
        if (_grantedCandidate != null) 'vote': _grantedCandidate!,
      });
    }
    final grants = election.grants(_localPlayer!);
    if (election.candidate != _localPlayer ||
        grants.length < election.majority) {
      return;
    }
    final recovered = election.recovered();
    if (recovered == null) return;
    final members = election.members;
    _installLeader(_localPlayer!, term, grants, members, recovered,
        participating: election.reports.keys.toSet());
    _broadcast({
      ...recovered.toJson('handoffStart'),
      'leader': _localPlayer!,
      'grants': grants,
      'electionMembers': members,
    });
  }

  void _installLeader(String player, int term, List<String> grants,
      List<String> electionMembers, GameFrame frame,
      {Set<String> participating = const {}}) {
    final roster = snapshot!;
    final previousHost = _leader;
    _hostTerm = term;
    _leader = player;
    _hostGrants = grants;
    _electionMembers = electionMembers;
    _hostEndpoint = _peerEndpoints[player];
    _lastHostHeard = _gameTime();
    _lastCheckpointAt = _lastHostHeard;
    _lastQuorumHeard = _lastHostHeard;
    _handoffTimeout?.cancel();
    _handoffTimeout = null;
    _handoffStarted = null;
    _gameAbandoned = false;
    _handoff = null;
    _grantedCandidate = null;
    _electionRetryAt = null;
    _recordedFrame = null;
    _recordWitnesses.clear();
    _clockFrame = null;
    _holderRequest = null;
    _guestBombDeadline = null;
    _checkpoint = frame.checkpoint;
    _game?.dispose();
    _game = null;
    _clearReconnect();
    if (player == _localPlayer) {
      _lobby = Lobby.takeOver(player, roster, _peerEndpoints,
          code: _lobbyCode ?? Lobby.create(player).code);
      _reconnectPlayers
        ..clear()
        ..addEntries(_peerTokens.entries.map((e) => MapEntry(e.value, e.key)));
      final absent = <String, Duration>{};
      final now = _gameTime();
      for (final phone in frame.state.members ?? roster.players) {
        if (phone == player ||
            (_peerEndpoints.containsKey(phone) &&
                !_suspendedPeers.contains(phone) &&
                (phone != previousHost || participating.contains(phone)))) {
          continue;
        }
        if (phone == previousHost) _absentSince[phone] = now;
        final departed = _absentSince.putIfAbsent(phone, () => now);
        final remaining = ClassicGame.reconnectWindow - (now - departed);
        absent[phone] = remaining.isNegative ? Duration.zero : remaining;
      }
      _game = _newClassicGame();
      _restoringClock = frame.remaining;
      _game!.restore(frame.state, frame.remaining, absent);
      _restoringClock = null;
      _startBombWhenReady();
    } else {
      _lobby = null;
      if (_advertisement == _Advertisement.host) {
        _updateAdvertisement(_Advertisement.peer);
      }
      _remoteSnapshot = roster;
      _showConfirmedGame(frame, countdownRemaining: frame.remaining);
      if (_hostEndpoint != null) _sendPeerHello(_hostEndpoint!);
      if (!_foreground) _reportPresence();
    }
    _changed();
  }

  bool _receiveHandoff(String endpoint, Map<String, dynamic> message) {
    final type = message['type'];
    if (type != 'groupHello' &&
        type != 'handoffReport' &&
        type != 'handoffStart' &&
        type != 'recordWitness' &&
        type != 'gameClock' &&
        type != 'gameClockAck' &&
        type != 'gameClockConfirmed') return false;
    if ((message['gameEpoch'] ?? 0) != _gameEpoch ||
        _peerTokens.isEmpty ||
        !_connections.contains(endpoint)) return true;
    if (type == 'groupHello') {
      final player = message['player'];
      final token = message['token'];
      if (player is! String ||
          player == _localPlayer ||
          message['lobbyId'] != _lobbyId ||
          token is! String ||
          _peerTokens[player] != token ||
          !_members.contains(player)) return true;
      final newPeer = _peerEndpoints[player] != endpoint;
      _registerGamePeer(player, endpoint);
      if (newPeer) {
        _sendPeerHello(endpoint);
        if (_game != null && _lobby!.reconnect(player, endpoint) != null) {
          _unconfirmedGame.add(endpoint);
          _sendGameState(_confirmedGame!);
          _retryGame();
        }
      }
      final available = message['available'];
      final sequence = message['sequence'];
      if (available is bool && sequence is int) {
        if (_game != null) {
          _applyPresence(endpoint, player, available, sequence);
        } else {
          _noteAvailability(player, available);
        }
      }
      return true;
    }
    final player = _playerAt(endpoint);
    if (player == null) return true;
    final roster = snapshot!.players;
    if (type == 'handoffReport') {
      if (_gameAbandoned) return true;
      final election = _handoff;
      final term = message['term'];
      if (election == null ||
          message['previousHost'] != election.previousHost ||
          term is! int ||
          term < _electionTerm) return true;
      final report = RecoveryReport.fromJson(message, roster);
      if (report == null) return true;
      if (term > _electionTerm) _advanceElection(term);
      election.reports[player] = report;
      final vote = message['vote'];
      if (vote is String) election.votes.putIfAbsent(player, () => vote);
      return true;
    }
    final term = message['hostTerm'] ?? 0;
    if (term is! int || term < _hostTerm) return true;
    if (type == 'recordWitness') {
      final revision = message['revision'];
      if (term == _hostTerm &&
          revision is int &&
          revision == (_confirmedGame?.revision ?? 0) + 1 &&
          _members.contains(player)) {
        _recordWitnesses.putIfAbsent(revision, () => {}).add(player);
      }
      return true;
    }
    final frame = GameFrame.fromJson(message, roster);
    if ((type == 'handoffStart' || type == 'gameClock') && term > _hostTerm) {
      if (term < _promisedTerm) return true;
      final grants = _playersIn(message['grants'], roster);
      final voters = _playersIn(message['electionMembers'], roster);
      final latest = type == 'handoffStart'
          ? frame
          : GameFrame.fromJson(message['confirmed'], roster);
      if (message['leader'] != player ||
          grants == null ||
          voters == null ||
          grants.any((voter) => !voters.contains(voter)) ||
          grants.length <= voters.length ~/ 2 ||
          !grants.contains(player) ||
          latest == null ||
          latest.state.forfeited.contains(_localPlayer) ||
          (latest.state.members != null &&
              !latest.state.members!.contains(_localPlayer)) ||
          latest.state.revision < (_confirmedGame?.revision ?? 0)) return true;
      _installLeader(player, term, grants, voters, latest);
    }
    if (handingOff || _gameAbandoned || term != _hostTerm) return true;
    if (type == 'gameClockAck') {
      if (_game != null &&
          _members.contains(player) &&
          message['checkpoint'] == _clockFrame?.checkpoint) {
        _clockVotes.add(player);
        _confirmClock();
      }
      return true;
    }
    if (player != _leader || frame == null) return true;
    if (type == 'gameClock') {
      final confirmed = message['confirmed'];
      if (confirmed is Map<String, dynamic>) {
        final pulse = GameFrame.fromJson(confirmed, roster);
        if (pulse != null &&
            pulse.checkpoint > (_confirmedFrame?.checkpoint ?? -1)) {
          _lastHostHeard = _gameTime();
          if (pulse.state.revision == _confirmedGame?.revision) {
            _setConfirmedFrame(pulse);
          }
        }
        _receiveGameFromHost(endpoint, {
          ...confirmed,
          'type': 'gameState',
          'hostTerm': term,
          'gameEpoch': _gameEpoch,
        });
      }
      if (frame.state.revision == _confirmedGame?.revision &&
          frame.compareTo(_confirmedFrame!) > 0 &&
          (_clockFrame == null || frame.compareTo(_clockFrame!) >= 0)) {
        _clockFrame = frame;
        unawaited(_sendGame(endpoint, {
          'type': 'gameClockAck',
          'checkpoint': frame.checkpoint,
        }));
      }
    } else if (type == 'gameClockConfirmed') {
      _lastHostHeard = _gameTime();
      if (frame.state.revision == _confirmedGame?.revision &&
          frame.compareTo(_confirmedFrame!) > 0) {
        _setConfirmedFrame(frame);
      }
    }
    return true;
  }

  List<String>? _playersIn(Object? value, List<String> roster) {
    if (value is! List ||
        value.any((player) => !roster.contains(player)) ||
        value.toSet().length != value.length) return null;
    return value.cast<String>();
  }

  void _clearGroup({required bool keepLobby}) {
    _groupTicker?.cancel();
    _groupTicker = null;
    _handoffTimeout?.cancel();
    _handoffTimeout = null;
    _leader = null;
    _hostTerm = 0;
    _peerTokens.clear();
    _peerEndpoints.clear();
    _peerAttempts.clear();
    _absentSince.clear();
    _suspendedPeers.clear();
    if (!keepLobby) {
      _peerAdvertisements.clear();
      _meshDiscovering = false;
    }
    _handoffStarted = null;
    _handoff = null;
    _grantedCandidate = null;
    _electionRetryAt = null;
    _hostGrants = const [];
    _electionMembers = const [];
    _confirmedFrame = null;
    _guestBombDeadline = null;
    _recordedFrame = null;
    _recordWitnesses.clear();
    _clockFrame = null;
    _checkpoint = 0;
    _lastCheckpointAt = Duration.zero;
    _electionTerm = 0;
    _promisedTerm = 0;
    _clockVotes.clear();
    _gameAbandoned = false;
  }
}
