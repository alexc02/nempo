import 'dart:async';
import 'dart:math';

enum ClassicPhase { countdown, holding, elimination, winner }

class ClassicState {
  ClassicState({
    required this.revision,
    required this.round,
    required this.phase,
    required Iterable<String> eliminated,
    this.countdown,
    this.holder,
    this.previousSender,
    this.winner,
  }) : eliminated = List.unmodifiable(eliminated);

  final int revision;
  final int round;
  final ClassicPhase phase;
  final List<String> eliminated;
  final int? countdown;
  final String? holder;
  final String? previousSender;
  final String? winner;

  Map<String, Object> toJson(String type) => {
        'type': type,
        'revision': revision,
        'round': round,
        'phase': phase.name,
        'eliminated': eliminated,
        if (countdown != null) 'countdown': countdown!,
        if (holder != null) 'holder': holder!,
        if (previousSender != null) 'previousSender': previousSender!,
        if (winner != null) 'winner': winner!,
      };

  static ClassicState? fromJson(
    Map<String, dynamic> message,
    List<String> roster,
  ) {
    final revision = message['revision'];
    final round = message['round'];
    final phase = ClassicPhase.values.asNameMap()[message['phase']];
    final eliminated = message['eliminated'];
    final countdown = message['countdown'];
    final holder = message['holder'];
    final previousSender = message['previousSender'];
    final winner = message['winner'];
    if (revision is! int ||
        revision < 1 ||
        round is! int ||
        round < 1 ||
        phase == null ||
        eliminated is! List ||
        eliminated.any((name) => !roster.contains(name)) ||
        eliminated.toSet().length != eliminated.length ||
        (previousSender != null &&
            (!roster.contains(previousSender) ||
                eliminated.contains(previousSender)))) {
      return null;
    }
    final active = roster.where((name) => !eliminated.contains(name));
    final valid = switch (phase) {
      ClassicPhase.countdown => countdown is int &&
          countdown >= 1 &&
          countdown <= 3 &&
          active.length >= 2,
      ClassicPhase.holding =>
        active.contains(holder) && holder != previousSender,
      ClassicPhase.elimination => eliminated.isNotEmpty && active.length >= 2,
      ClassicPhase.winner => active.length == 1 && active.single == winner,
    };
    if (!valid) return null;
    return ClassicState(
      revision: revision,
      round: round,
      phase: phase,
      eliminated: eliminated.cast<String>(),
      countdown: phase == ClassicPhase.countdown ? countdown as int : null,
      holder: phase == ClassicPhase.holding ? holder as String : null,
      previousSender: previousSender as String?,
      winner: phase == ClassicPhase.winner ? winner as String : null,
    );
  }
}

class ClassicGame {
  ClassicGame({
    required List<String> roster,
    required Random random,
    required Duration Function() now,
    required void Function(ClassicState) publish,
    required void Function(ClassicState) record,
  })  : _roster = List.unmodifiable(roster),
        _random = random,
        _now = now,
        _publish = publish,
        _record = record;

  static const passBackDelay = Duration(seconds: 1);

  final List<String> _roster;
  final Random _random;
  final Duration Function() _now;
  final void Function(ClassicState) _publish;
  final void Function(ClassicState) _record;
  ClassicState? _state;
  ClassicState? _pending;
  ClassicState? get pending => _pending;
  final _recordedBy = <String>{};
  Timer? _phaseTimer;
  late Duration _deadline;
  late Duration _receivedAt;

  List<String> get _active =>
      _roster.where((name) => !_state!.eliminated.contains(name)).toList();

  void start() => _countDown(1, 3);

  void _countDown(int round, int seconds) {
    _confirm(ClassicState(
      revision: (_state?.revision ?? 0) + 1,
      round: round,
      phase: ClassicPhase.countdown,
      eliminated: _state?.eliminated ?? [],
      countdown: seconds,
    ));
    _phaseTimer = Timer(const Duration(seconds: 1), () {
      if (seconds > 1) {
        _countDown(round, seconds - 1);
      } else {
        _startBomb();
      }
    });
  }

  void _startBomb() {
    final active = _active;
    final holder = active[_random.nextInt(active.length)];
    final duration = Duration(seconds: 15 + _random.nextInt(46));
    _receivedAt = _now();
    _deadline = _receivedAt + duration;
    _phaseTimer = Timer(duration, _explode);
    _confirm(ClassicState(
      revision: _state!.revision + 1,
      round: _state!.round,
      phase: ClassicPhase.holding,
      eliminated: _state!.eliminated,
      holder: holder,
    ));
  }

  bool pass(String sender, String recipient, int revision) {
    final state = _state!;
    if (state.phase != ClassicPhase.holding ||
        state.revision != revision ||
        state.holder != sender ||
        sender == recipient ||
        !_active.contains(recipient)) {
      return false;
    }
    // Retries of the accepted intent must keep waiting on the same vote.
    final pending = _pending;
    if (pending != null) {
      return pending.phase == ClassicPhase.holding &&
          pending.holder == recipient;
    }
    final now = _now();
    if (now >= _deadline ||
        (_active.length >= 4 &&
            state.previousSender == recipient &&
            now < _receivedAt + passBackDelay)) {
      return false;
    }
    _propose(ClassicState(
      revision: revision + 1,
      round: state.round,
      phase: ClassicPhase.holding,
      eliminated: state.eliminated,
      holder: recipient,
      previousSender: sender,
    ));
    return true;
  }

  void _explode() {
    final state = _state!;
    if (_pending != null || state.phase != ClassicPhase.holding) return;
    final holder = state.holder!;
    final survivors = _active.where((name) => name != holder).toList();
    _propose(ClassicState(
      revision: state.revision + 1,
      round: state.round,
      phase: survivors.length == 1
          ? ClassicPhase.winner
          : ClassicPhase.elimination,
      eliminated: [...state.eliminated, holder],
      winner: survivors.length == 1 ? survivors.single : null,
    ));
  }

  void _propose(ClassicState state) {
    _pending = state;
    _recordedBy
      ..clear()
      ..add(_roster.first);
    _record(state);
  }

  void acknowledge(String player, int revision) {
    final recorded = _pending;
    if (recorded == null ||
        recorded.revision != revision ||
        !_roster.contains(player)) {
      return;
    }
    _recordedBy.add(player);
    if (_recordedBy.length <= _roster.length ~/ 2) return;
    _pending = null;
    _receivedAt = _now();
    _confirm(recorded);
    if (recorded.phase == ClassicPhase.holding) {
      if (_receivedAt >= _deadline) _explode();
    } else {
      _phaseTimer?.cancel();
      if (recorded.phase == ClassicPhase.elimination) {
        _phaseTimer = Timer(
          const Duration(seconds: 2),
          () => _countDown(recorded.round + 1, 3),
        );
      }
    }
  }

  void _confirm(ClassicState state) {
    _state = state;
    _publish(state);
  }

  void dispose() => _phaseTimer?.cancel();
}
