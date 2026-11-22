import 'dart:convert';

import 'classic_game.dart';

/// A snapshot of the stopped phase clock, in the Host's time units.
class GameFrame {
  const GameFrame(this.state, this.remaining, [this.checkpoint = 0]);

  final ClassicState state;
  final Duration remaining;
  final int checkpoint;

  Map<String, Object> toJson(String type) => {
        ...state.toJson(type),
        'remainingMicros': remaining.inMicroseconds,
        'checkpoint': checkpoint,
      };

  static GameFrame? fromJson(Object? value, List<String> roster) {
    if (value is! Map<String, dynamic>) return null;
    final state = ClassicState.fromJson(value, roster);
    final micros = value['remainingMicros'];
    final checkpoint = value['checkpoint'] ?? 0;
    if (state == null ||
        micros is! int ||
        micros < 0 ||
        micros > const Duration(seconds: 60).inMicroseconds ||
        checkpoint is! int ||
        checkpoint < 0) return null;
    return GameFrame(state, Duration(microseconds: micros), checkpoint);
  }

  String get key => jsonEncode(toJson('frame'));

  int compareTo(GameFrame other) {
    final revision = state.revision.compareTo(other.state.revision);
    return revision == 0 ? checkpoint.compareTo(other.checkpoint) : revision;
  }
}

class RecoveryReport {
  const RecoveryReport(
      this.confirmed, this.recorded, this.clock, this.recordWitnesses);

  final GameFrame confirmed;
  final GameFrame? recorded;
  final GameFrame? clock;
  final Map<int, Set<String>> recordWitnesses;

  Map<String, Object> toJson() => {
        'confirmed': confirmed.toJson('frame'),
        if (recorded != null) 'recorded': recorded!.toJson('frame'),
        if (clock != null) 'clock': clock!.toJson('frame'),
        'recordWitnesses': {
          for (final entry in recordWitnesses.entries)
            entry.key.toString(): entry.value.toList(),
        },
      };

  static RecoveryReport? fromJson(
      Map<String, dynamic> message, List<String> roster) {
    final confirmed = GameFrame.fromJson(message['confirmed'], roster);
    if (confirmed == null) return null;
    final witnesses = <int, Set<String>>{};
    final rawWitnesses = message['recordWitnesses'];
    if (rawWitnesses is Map<String, dynamic>) {
      for (final entry in rawWitnesses.entries) {
        final revision = int.tryParse(entry.key);
        final voters = entry.value;
        if (revision != null &&
            voters is List &&
            voters.every(roster.contains)) {
          witnesses[revision] = voters.cast<String>().toSet();
        }
      }
    }
    return RecoveryReport(
      confirmed,
      GameFrame.fromJson(message['recorded'], roster),
      GameFrame.fromJson(message['clock'], roster),
      witnesses,
    );
  }
}

/// Collects the frozen replicas for one Host term. Every voter grants at most
/// one candidate in a term. The candidate publishes its majority of grants.
class ClassicHandoff {
  ClassicHandoff(this.roster, this.previousHost, this.local, this.report) {
    reports[local] = report;
  }

  final List<String> roster;
  final String previousHost;
  final String local;
  final RecoveryReport report;
  final reports = <String, RecoveryReport>{};
  final votes = <String, String>{};

  List<String> get members => latest.state.members ?? roster;
  int get majority => members.length ~/ 2 + 1;
  int get participating => reports.keys.where(members.contains).length;

  GameFrame get latest => reports.values
      .map((report) => report.confirmed)
      .reduce((a, b) => a.compareTo(b) >= 0 ? a : b);

  String? get candidate {
    if (participating < majority) return null;
    String? first;
    for (final player in members) {
      if (player == previousHost || !reports.containsKey(player)) continue;
      if (first == null ||
          reports[player]!.confirmed.state.revision >
              reports[first]!.confirmed.state.revision) {
        first = player;
      }
    }
    return first;
  }

  GameFrame? recovered() {
    var frame = latest;
    // The previous Host recorded each proposal before broadcasting it. Its
    // report may already be present, so count that vote at most once.
    final records = <String, ({GameFrame frame, Set<String> voters})>{};
    for (final entry in reports.entries) {
      if (!members.contains(entry.key)) continue;
      for (final record in [entry.value.recorded, entry.value.clock]) {
        if (record == null || record.compareTo(latest) <= 0) continue;
        final evidence = records.putIfAbsent(
            record.key, () => (frame: record, voters: {previousHost}));
        evidence.voters.add(entry.key);
      }
    }
    final uncertain = members
        .where(
            (player) => player != previousHost && !reports.containsKey(player))
        .toSet();
    for (final evidence in records.values) {
      final isGameRecord =
          evidence.frame.state.revision > latest.state.revision;
      if (isGameRecord) {
        for (final report in reports.values) {
          evidence.voters.addAll(
            (report.recordWitnesses[evidence.frame.state.revision] ?? {})
                .where(members.contains),
          );
        }
      }
      final confirmed = evidence.voters.length >= majority;
      // Wait for another report when some unavailable voters could have
      // supplied the decisive votes. Guessing can lose a committed pass or
      // award a pass that fell short.
      if (!confirmed &&
          isGameRecord &&
          evidence.voters.union(uncertain).length >= majority) {
        return null;
      }
      if (confirmed && evidence.frame.compareTo(frame) > 0) {
        frame = evidence.frame;
      }
    }
    if (frame.state.phase == ClassicPhase.holding &&
        frame.state.round == latest.state.round) {
      // The bomb keeps ticking while a valid pass awaits acknowledgements.
      // A newer clock from the same round can leave less time on the bomb.
      for (final evidence in records.values) {
        final clock = evidence.frame;
        if (clock.state.revision == latest.state.revision &&
            evidence.voters.length >= majority &&
            clock.remaining < frame.remaining) {
          frame = GameFrame(frame.state, clock.remaining, frame.checkpoint);
        }
      }
      if (latest.state.phase == ClassicPhase.holding &&
          latest.remaining < frame.remaining) {
        frame = GameFrame(frame.state, latest.remaining, frame.checkpoint);
      }
    }
    return frame;
  }

  List<String> grants(String candidate) => [
        for (final player in members)
          if (votes[player] == candidate) player,
      ];
}
