import 'dart:math';

enum GameMode { classic, questionChallenge }

class LobbySnapshot {
  LobbySnapshot(this.revision, Iterable<String> players, this.started,
      {this.mode = GameMode.classic, String? host})
      : players = List.unmodifiable(players) {
    this.host = host ?? this.players.first;
  }

  final int revision;
  final List<String> players;
  late final String host;
  final bool started;
  final GameMode mode;

  Map<String, Object> toJson() => {
        'type': 'roster',
        'revision': revision,
        'players': players,
        if (host != players.first) 'host': host,
        'started': started,
        'mode': mode.name,
      };

  static LobbySnapshot? fromJson(Map<String, dynamic> value) {
    final revision = value['revision'];
    final players = value['players'];
    final started = value['started'];
    final mode = GameMode.values.asNameMap()[value['mode'] ?? 'classic'];
    if (revision is! int ||
        revision < 0 ||
        players is! List ||
        players.isEmpty ||
        players.length > Lobby.capacity ||
        players.any((player) => player is! String) ||
        started is! bool ||
        mode == null ||
        (started && players.length < Lobby.minimumPlayers)) {
      return null;
    }
    final host = value['host'] ?? players.first;
    if (host is! String || !players.contains(host)) return null;
    return LobbySnapshot(revision, players.cast<String>(), started,
        mode: mode, host: host);
  }
}

class Lobby {
  Lobby.create(String host, {String? code})
      : host = host.trim(),
        code = code ??
            Random.secure().nextInt(1000000).toString().padLeft(6, '0') {
    if (!validNickname(host)) throw ArgumentError.value(host, 'host');
  }

  Lobby.takeOver(
      this.host, LobbySnapshot snapshot, Map<String, String> endpoints,
      {required this.code}) {
    _revision = snapshot.revision;
    _started = true;
    _mode = snapshot.mode;
    _players
      ..clear()
      ..addAll(snapshot.players);
    for (final (index, player) in snapshot.players.indexed) {
      if (player != host)
        _guests[endpoints[player] ?? '!absent-$index'] = player;
    }
    _startedSnapshot = snapshot;
  }

  static const capacity = 8;
  static const minimumPlayers = 3;
  static const maxNicknameLength = 24;

  static bool validNickname(String nickname) =>
      nickname.trim().isNotEmpty && nickname.trim().length <= maxNicknameLength;

  final String host;
  final String code;
  final Map<String, String> _guests = {};
  late final List<String> _players = [host];
  int _revision = 0;
  bool _started = false;
  GameMode _mode = GameMode.classic;
  LobbySnapshot? _startedSnapshot;

  LobbySnapshot get snapshot =>
      _startedSnapshot ??
      LobbySnapshot(_revision, _players, _started, mode: _mode, host: host);

  Iterable<String> get guests => _guests.keys;
  String? guestName(String endpoint) => _guests[endpoint];

  String? reconnect(String player, String endpoint) {
    final current = _guests[endpoint];
    if (current != null) return current == player ? endpoint : null;
    String? previous;
    final guests = <String, String>{};
    for (final entry in _guests.entries) {
      if (entry.value == player) previous = entry.key;
      guests[entry.value == player ? endpoint : entry.key] = entry.value;
    }
    if (previous == null) return null;
    _guests
      ..clear()
      ..addAll(guests);
    return previous;
  }

  bool get canStart => !_started && _guests.length + 1 >= minimumPlayers;

  String? join(String endpoint, String code, String nickname) {
    if (code != this.code) return 'Incorrect lobby code.';
    if (_guests.containsKey(endpoint)) return null;
    if (_started) return 'The game has started.';
    if (_guests.length + 1 >= capacity) return 'This lobby is full.';
    if (!validNickname(nickname)) return 'Enter a nickname of 1–24 characters.';
    final name = nickname.trim();
    final normalized = name.toLowerCase();
    if (host.toLowerCase() == normalized ||
        _guests.values.any((guest) => guest.toLowerCase() == normalized)) {
      return 'That nickname is taken.';
    }
    _guests[endpoint] = name;
    _players.add(name);
    _revision++;
    return null;
  }

  bool leave(String endpoint) {
    if (_started) return false;
    final player = _guests.remove(endpoint);
    if (player == null) return false;
    _players.remove(player);
    _revision++;
    return true;
  }

  bool selectMode(GameMode mode) {
    if (_started || mode == _mode) return false;
    _mode = mode;
    _revision++;
    return true;
  }

  void reopen(Set<String> connected) {
    _guests.removeWhere((endpoint, player) {
      if (connected.contains(endpoint)) return false;
      _players.remove(player);
      return true;
    });
    _startedSnapshot = null;
    _started = false;
    _revision++;
  }

  bool start() {
    if (!canStart) return false;
    _started = true;
    _revision++;
    return true;
  }
}
