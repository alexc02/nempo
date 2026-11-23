import 'dart:async';
import 'dart:math';

import 'lobby.dart';
import 'questions.dart';

enum ClassicPhase { countdown, holding, elimination, winner }

typedef ChallengeProgress = ({int questionId, bool answered});

class ClassicState {
  ClassicState({
    required this.revision,
    required this.round,
    required this.phase,
    required Iterable<String> eliminated,
    Iterable<String> forfeited = const [],
    Iterable<String> unavailable = const [],
    this.members,
    this.holder,
    this.previousSender,
    this.winner,
    this.challenge,
  })  : eliminated = List.unmodifiable(eliminated),
        forfeited = List.unmodifiable(forfeited),
        unavailable = List.unmodifiable(unavailable);

  final int revision;
  final int round;
  final ClassicPhase phase;
  final List<String> eliminated;
  final List<String> forfeited;
  final List<String> unavailable;
  final List<String>? members;
  final String? holder;
  final String? previousSender;
  final String? winner;
  // Retain the last question between rounds so the next receipt can advance.
  final ChallengeProgress? challenge;

  bool get passUnlocked => challenge?.answered ?? true;

  bool get paused => unavailable.isNotEmpty;

  String? delayedRecipient(int activeCount) =>
      activeCount >= 4 ? previousSender : null;

  Map<String, Object> toJson(String type) => {
        'type': type,
        'revision': revision,
        'round': round,
        'phase': phase.name,
        'eliminated': eliminated,
        if (members != null) 'members': members!,
        if (forfeited.isNotEmpty) 'forfeited': forfeited,
        if (paused) 'unavailable': unavailable,
        if (holder != null) 'holder': holder!,
        if (previousSender != null) 'previousSender': previousSender!,
        if (winner != null) 'winner': winner!,
        if (challenge case final progress?) ...{
          'questionId': progress.questionId,
          'answerConfirmed': progress.answered,
        },
      };

  static ClassicState? fromJson(
    Map<String, dynamic> message,
    List<String> roster,
  ) {
    final revision = message['revision'];
    final round = message['round'];
    final phase = ClassicPhase.values.asNameMap()[message['phase']];
    final eliminated = message['eliminated'];
    final forfeited = message['forfeited'] ?? const [];
    final unavailable = message['unavailable'] ?? const [];
    final holder = message['holder'];
    final members = message['members'];
    final previousSender = message['previousSender'];
    final winner = message['winner'];
    final questionId = message['questionId'];
    final answered = message['answerConfirmed'];
    ChallengeProgress? challenge;
    if (questionId != null || answered != null) {
      if (questionId is! int ||
          !questions.containsKey(questionId) ||
          answered is! bool ||
          (answered && phase != ClassicPhase.holding)) {
        return null;
      }
      challenge = (questionId: questionId, answered: answered);
    }
    if (revision is! int ||
        revision < 1 ||
        round is! int ||
        round < 1 ||
        phase == null ||
        eliminated is! List ||
        eliminated.any((name) => !roster.contains(name)) ||
        eliminated.toSet().length != eliminated.length ||
        forfeited is! List ||
        forfeited.any((name) => !eliminated.contains(name)) ||
        forfeited.toSet().length != forfeited.length ||
        unavailable is! List ||
        unavailable.any(
            (name) => !roster.contains(name) || eliminated.contains(name)) ||
        unavailable.toSet().length != unavailable.length ||
        (members != null &&
            (members is! List ||
                members.isEmpty ||
                members.any((name) => !roster.contains(name)) ||
                members.toSet().length != members.length)) ||
        (previousSender != null &&
            (!roster.contains(previousSender) ||
                eliminated.contains(previousSender)))) {
      return null;
    }
    final active = roster.where((name) => !eliminated.contains(name));
    final valid = switch (phase) {
      ClassicPhase.countdown => active.length >= 2,
      ClassicPhase.holding =>
        active.contains(holder) && holder != previousSender,
      ClassicPhase.elimination => eliminated.isNotEmpty && active.length >= 2,
      ClassicPhase.winner =>
        unavailable.isEmpty && active.length == 1 && active.single == winner,
    };
    if (!valid) return null;
    return ClassicState(
      revision: revision,
      round: round,
      phase: phase,
      eliminated: eliminated.cast<String>(),
      members: (members as List?)?.cast<String>(),
      forfeited: forfeited.cast<String>(),
      unavailable: unavailable.cast<String>(),
      holder: phase == ClassicPhase.holding ? holder as String : null,
      previousSender: previousSender as String?,
      winner: phase == ClassicPhase.winner ? winner as String : null,
      challenge: challenge,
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
    String? host,
    GameMode mode = GameMode.classic,
  })  : _roster = List.unmodifiable(roster),
        _random = random,
        _now = now,
        _publish = publish,
        _record = record,
        _mode = mode,
        _host = host ?? roster.first;

  static const passBackDelay = Duration(seconds: 1);
  static const reconnectWindow = Duration(seconds: 10);

  final List<String> _roster;
  final String _host;
  final GameMode _mode;
  final Random _random;
  final Duration Function() _now;
  final void Function(ClassicState) _publish;
  final void Function(ClassicState) _record;
  ClassicState? _state;
  ClassicState? _pending;
  ClassicState? get pending => _pending;
  final _recordedBy = <String>{};
  final _reconnectWindows = <String, ({Timer timer, Duration deadline})>{};
  String? _interruptedPassTo;
  Timer? _phaseTimer;
  Duration? _deadline;
  Duration? _pausedAt;
  late Duration _receivedAt;

  List<String> get _active =>
      _roster.where((name) => !_state!.eliminated.contains(name)).toList();

  List<String> get members => _state?.members ?? _roster;

  Duration get remaining {
    final deadline = _deadline;
    if (deadline == null) return Duration.zero;
    final time = deadline - (_pausedAt ?? _now());
    return time.isNegative ? Duration.zero : time;
  }

  void start() => _countDown(1);

  void restore(
      ClassicState state, Duration remaining, Map<String, Duration> absent) {
    _state = state;
    _receivedAt = _now();
    switch (state.phase) {
      case ClassicPhase.holding:
        _schedulePhase(remaining, _explode);
      case ClassicPhase.elimination:
        _schedulePhase(remaining, () => _countDown(state.round + 1));
      case ClassicPhase.countdown:
      case ClassicPhase.winner:
        break;
    }
    _confirm(state);
    if (state.phase == ClassicPhase.winner) return;
    for (final entry in absent.entries) {
      setAvailable(entry.key, false, reconnectFor: entry.value);
    }
    if (state.paused && _reconnectWindows.isEmpty) {
      _pausedAt = _now();
      _publishAvailability();
    }
  }

  void removeExpired(String player) {
    final state = _state!;
    if (_pending != null ||
        !state.eliminated.contains(player) ||
        !members.contains(player) ||
        player == _host) {
      return;
    }
    _propose(ClassicState(
      revision: state.revision + 1,
      round: state.round,
      phase: state.phase,
      eliminated: state.eliminated,
      forfeited: state.forfeited,
      unavailable: state.unavailable,
      members: members.where((name) => name != player).toList(),
      holder: state.holder,
      previousSender: state.previousSender,
      winner: state.winner,
      challenge: state.challenge,
    ));
  }

  void _countDown(int round) {
    if (_pending != null) return;
    _confirm(ClassicState(
      revision: (_state?.revision ?? 0) + 1,
      round: round,
      phase: ClassicPhase.countdown,
      eliminated: _state?.eliminated ?? [],
      members: _state?.members,
      forfeited: _state?.forfeited ?? [],
      challenge: _state?.challenge,
    ));
  }

  void finishCountdown() {
    if (_state!.phase != ClassicPhase.countdown ||
        _state!.paused ||
        _pending != null) return;
    final active = _active;
    final holder = active[_random.nextInt(active.length)];
    final duration = Duration(seconds: 15 + _random.nextInt(46));
    _receivedAt = _now();
    _schedulePhase(duration, _explode);
    _confirm(ClassicState(
      revision: _state!.revision + 1,
      round: _state!.round,
      phase: ClassicPhase.holding,
      eliminated: _state!.eliminated,
      members: _state!.members,
      forfeited: _state!.forfeited,
      holder: holder,
      challenge: _nextQuestion(),
    ));
  }

  ChallengeProgress? _nextQuestion() {
    if (_mode == GameMode.classic) return null;
    final current = _state!.challenge;
    final index = current == null
        ? _random.nextInt(questionOrder.length)
        : (questionOrder.indexOf(current.questionId) + 1) %
            questionOrder.length;
    return (questionId: questionOrder[index], answered: false);
  }

  bool answer(String player, int option, int revision) {
    final state = _state!;
    final challenge = state.challenge;
    if (challenge == null ||
        challenge.answered ||
        state.phase != ClassicPhase.holding ||
        state.paused ||
        state.revision != revision ||
        state.holder != player) {
      return false;
    }
    final question = questions[challenge.questionId]!;
    if (option < 0 || option >= question.english.options.length) return false;
    final pending = _pending;
    if (pending != null) {
      // A retry of an answer waits on its original proposal.
      return pending.phase == ClassicPhase.holding &&
          pending.holder == player &&
          pending.challenge != challenge;
    }
    if (_now() >= _deadline!) return false;
    final correct = option == question.correctOption;
    final next = ClassicState(
      revision: revision + 1,
      round: state.round,
      phase: state.phase,
      eliminated: state.eliminated,
      members: state.members,
      forfeited: state.forfeited,
      holder: state.holder,
      previousSender: state.previousSender,
      challenge: correct
          ? (questionId: challenge.questionId, answered: true)
          : _nextQuestion(),
    );
    if (correct) {
      _propose(next);
    } else {
      // A replacement question leaves ownership and passing eligibility intact.
      _confirm(next);
    }
    return true;
  }

  bool pass(String sender, String recipient, int revision) {
    final state = _state!;
    if (state.phase != ClassicPhase.holding ||
        state.paused ||
        state.revision != revision ||
        state.holder != sender ||
        !state.passUnlocked ||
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
    if (now >= _deadline! ||
        (state.delayedRecipient(_active.length) == recipient &&
            now < _receivedAt + passBackDelay)) {
      return false;
    }
    _proposePass(state, recipient);
    return true;
  }

  void _proposePass(ClassicState state, String recipient) {
    _propose(ClassicState(
      revision: state.revision + 1,
      round: state.round,
      phase: ClassicPhase.holding,
      eliminated: state.eliminated,
      members: state.members,
      forfeited: state.forfeited,
      holder: recipient,
      previousSender: state.holder,
      challenge: _nextQuestion(),
    ));
  }

  void _explode() {
    final state = _state!;
    if (_pending != null ||
        state.phase != ClassicPhase.holding ||
        state.paused) {
      return;
    }
    final holder = state.holder!;
    final survivors = _active.where((name) => name != holder).toList();
    _propose(ClassicState(
      revision: state.revision + 1,
      round: state.round,
      phase: survivors.length == 1
          ? ClassicPhase.winner
          : ClassicPhase.elimination,
      eliminated: [...state.eliminated, holder],
      members: state.members,
      forfeited: state.forfeited,
      winner: survivors.length == 1 ? survivors.single : null,
      challenge: _lastQuestion(state),
    ));
  }

  ChallengeProgress? _lastQuestion(ClassicState state) {
    final challenge = state.challenge;
    return challenge == null
        ? null
        : (questionId: challenge.questionId, answered: false);
  }

  void _propose(ClassicState state) {
    _pending = state;
    _recordedBy.clear();
    _recordedBy.add(_host);
    _record(state);
    _confirmIfRecorded();
  }

  void acknowledge(String player, int revision) {
    final recorded = _pending;
    if (recorded == null ||
        recorded.revision != revision ||
        !members.contains(player)) {
      return;
    }
    _recordedBy.add(player);
    _confirmIfRecorded();
  }

  void _confirmIfRecorded() {
    final recorded = _pending;
    if (recorded == null || _recordedBy.length <= members.length ~/ 2) {
      return;
    }
    _pending = null;
    if (recorded.members != _state!.members) {
      _confirm(recorded);
      if (!recorded.paused && remaining == Duration.zero) {
        if (recorded.phase == ClassicPhase.holding) _explode();
        if (recorded.phase == ClassicPhase.elimination) {
          _countDown(recorded.round + 1);
        }
      }
      return;
    }
    if (recorded.holder != _state!.holder) _receivedAt = _now();
    _confirm(recorded);
    if (recorded.phase == ClassicPhase.holding) {
      if (_now() >= _deadline!) _explode();
    } else {
      _phaseTimer?.cancel();
      if (recorded.phase == ClassicPhase.elimination) {
        _schedulePhase(
          const Duration(seconds: 2),
          () => _countDown(recorded.round + 1),
        );
      }
    }
  }

  void setAvailable(String player, bool available,
      {Duration reconnectFor = reconnectWindow}) {
    final state = _state!;
    if (state.phase == ClassicPhase.winner ||
        !_roster.contains(player) ||
        state.forfeited.contains(player)) {
      return;
    }
    if (state.eliminated.contains(player)) return;
    final deadline = _reconnectWindows[player]?.deadline;
    if (deadline != null && _now() >= deadline) {
      _forfeit(player);
      return;
    }
    if (available) {
      if (deadline == null) return;
      _removeReconnectTimer(player);
    } else {
      if (deadline != null) return;
      _reconnectWindows[player] = (
        deadline: _now() + reconnectFor,
        timer: Timer(reconnectFor, () => _forfeit(player)),
      );
      if (_pausedAt == null) {
        _phaseTimer?.cancel();
        _pausedAt = _now();
        // Keep the confirmed holder during the pause. A validated pass can
        // still precede the explosion once the game has resumed.
        final pending = _pending;
        _interruptedPassTo = pending?.phase == ClassicPhase.holding &&
                pending?.holder != state.holder
            ? pending?.holder
            : null;
        _pending = null;
        _recordedBy.clear();
      }
    }
    _publishAvailability();
  }

  void _forfeit(String player) {
    _removeReconnectTimer(player);
    _publishAvailability(forfeit: player);
  }

  void _removeReconnectTimer(String player) {
    _reconnectWindows.remove(player)?.timer.cancel();
  }

  void _publishAvailability({String? forfeit}) {
    final state = _state!;
    if (_pending != null) {
      _pending = null;
      _recordedBy.clear();
    }
    final survivors = _active.where((player) => player != forfeit).toList();
    final winner = survivors.length == 1 ? survivors.single : null;
    final newRound =
        forfeit != null && forfeit == state.holder && winner == null;
    final phase = winner != null
        ? ClassicPhase.winner
        : newRound
            ? ClassicPhase.countdown
            : state.phase;
    if (winner != null) {
      for (final player in _reconnectWindows.keys.toList()) {
        _removeReconnectTimer(player);
      }
    }
    if (newRound || winner != null) _deadline = null;
    if (_reconnectWindows.isEmpty) {
      final deadline = _deadline;
      final pausedAt = _pausedAt!;
      _pausedAt = null;
      if (deadline != null && phase == ClassicPhase.holding) {
        _receivedAt += _now() - pausedAt;
        _schedulePhase(deadline - pausedAt, _explode);
      } else if (deadline != null && phase == ClassicPhase.elimination) {
        _schedulePhase(deadline - pausedAt, () => _countDown(state.round + 1));
      }
    }
    final next = ClassicState(
      revision: state.revision + 1,
      round: state.round + (newRound ? 1 : 0),
      phase: phase,
      eliminated: [...state.eliminated, if (forfeit != null) forfeit],
      members: state.members,
      forfeited: [...state.forfeited, if (forfeit != null) forfeit],
      unavailable: _reconnectWindows.keys,
      holder: phase == ClassicPhase.holding ? state.holder : null,
      previousSender:
          phase == ClassicPhase.holding && state.previousSender != forfeit
              ? state.previousSender
              : null,
      winner: winner,
      challenge: phase == ClassicPhase.holding
          ? state.challenge
          : _lastQuestion(state),
    );
    _confirm(next);
    if (next.paused) return;
    final recipient = _interruptedPassTo;
    _interruptedPassTo = null;
    if (next.phase == ClassicPhase.holding &&
        recipient != null &&
        survivors.contains(recipient)) {
      _proposePass(next, recipient);
    }
  }

  void _schedulePhase(Duration remaining, void Function() callback) {
    _phaseTimer?.cancel();
    _deadline = _now() + remaining;
    _phaseTimer = Timer(remaining, callback);
  }

  void _confirm(ClassicState state) {
    _state = state;
    _publish(state);
  }

  void dispose() {
    _phaseTimer?.cancel();
    for (final window in _reconnectWindows.values) {
      window.timer.cancel();
    }
  }
}
