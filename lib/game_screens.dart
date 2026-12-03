import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_strings.dart';
import 'bomb_feedback.dart';
import 'classic_game.dart';
import 'game_theme.dart';
import 'game_widgets.dart';
import 'lobby_session.dart';
import 'questions.dart';

/// The holder's phone: a red band on top, then one huge slab per player.
class HolderScreen extends StatelessWidget {
  const HolderScreen({
    super.key,
    required this.session,
    required this.game,
    required this.onSettings,
    required this.onLeave,
  });

  final LobbySession session;
  final ClassicState game;
  final VoidCallback onSettings;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(session.language);
    final roster = session.snapshot?.players ?? const <String>[];
    final question = session.question;
    final locked = question != null && !game.passUnlocked;
    final sender = game.previousSender;
    final lock = session.passBackLock;
    return SlabSurface(
      background: SlabColors.hot,
      overlay: SystemUiOverlayStyle.dark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TopRow(
            label:
                strings.roundStatus(game.round, session.activePlayers.length),
            color: SlabColors.ink,
            strings: strings,
            onSettings: onSettings,
            onLeave: onLeave,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(
              children: [
                _PulsingBomb(session: session),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Display(
                          strings(locked ? 'Answer first' : 'Pass it'),
                          size: 52,
                          color: SlabColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Label(
                        strings(locked
                            ? 'Answer correctly to unlock passing'
                            : 'Tap a player to pass'),
                        color: SlabColors.ink,
                      ),
                      const SizedBox(height: 2),
                      Label(
                        [
                          sender == null
                              ? strings('Get rid of it!')
                              : strings.passedBy(sender),
                          if (question != null && !locked) strings('Correct!'),
                        ].join(' · '),
                        color: SlabColors.ink,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (locked)
            Expanded(
              child: _QuestionPanel(
                session: session,
                question: question,
                strings: strings,
              ),
            )
          else ...[
            for (final name in roster)
              if (name != session.localPlayer)
                if (game.eliminated.contains(name))
                  _OutStrip(name: name, strings: strings)
                else
                  Expanded(
                    child: _PassSlab(
                      name: name,
                      color: SlabColors.player(roster, name),
                      sending: session.passingTo == name,
                      lock: lock?.recipient == name ? lock!.remaining : null,
                      lockKey: game.revision,
                      strings: strings,
                      onPressed: session.canPassTo(name)
                          ? () => session.pass(name)
                          : null,
                    ),
                  ),
            SizedBox(height: MediaQuery.paddingOf(context).bottom),
          ],
        ],
      ),
    );
  }
}

/// A bomb that thumps in step with the holder's ticking.
///
/// The thump is a stepped scale rather than a running animation, so it only
/// draws on each beat.
class _PulsingBomb extends StatefulWidget {
  const _PulsingBomb({required this.session});

  final LobbySession session;

  @override
  State<_PulsingBomb> createState() => _PulsingBombState();
}

class _PulsingBombState extends State<_PulsingBomb> {
  Timer? _timer;
  bool _thump = false;

  @override
  void initState() {
    super.initState();
    _beat();
  }

  void _beat() {
    final remaining = widget.session.localBombTime;
    final interval = remaining == null
        ? const Duration(seconds: 1)
        : tickInterval(remaining);
    _timer = Timer(_thump ? interval * 0.6 : interval * 0.4, () {
      if (!mounted) return;
      setState(() => _thump = !_thump);
      _beat();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final thump = _thump && !MediaQuery.of(context).disableAnimations;
    return Semantics(
      label: 'Bomb',
      image: true,
      child: Transform.scale(
        scale: thump ? 1.1 : 1,
        child: CustomPaint(
          size: const Size.square(76),
          painter: BombPainter(body: SlabColors.ink, ring: thump),
        ),
      ),
    );
  }
}

class _PassSlab extends StatelessWidget {
  const _PassSlab({
    required this.name,
    required this.color,
    required this.sending,
    required this.lock,
    required this.lockKey,
    required this.strings,
    required this.onPressed,
  });

  final String name;
  final Color color;
  final bool sending;
  final Duration? lock;
  final int lockKey;
  final AppStrings strings;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final locked = lock != null;
    final background = sending ? SlabColors.ink : color;
    final foreground = sending ? color : SlabColors.ink;
    final button = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: locked ? Colors.transparent : background,
        foregroundColor: foreground,
        disabledBackgroundColor: locked || sending
            ? (locked ? Colors.transparent : background)
            : Color.lerp(color, SlabColors.ink, 0.55),
        disabledForegroundColor: locked || sending
            ? foreground
            : SlabColors.ink.withValues(alpha: 0.7),
        shape: const RoundedRectangleBorder(),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
      ),
      onPressed: onPressed,
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                name.toUpperCase(),
                style: SlabText.display.copyWith(fontSize: 68),
              ),
            ),
          ),
          if (sending)
            Text(
              strings('Passing…'),
              style: SlabText.label.copyWith(color: color),
            )
          else if (lock case final remaining?)
            _LockRing(key: ValueKey(lockKey), remaining: remaining)
          else
            const Icon(Icons.arrow_forward_rounded, size: 40),
        ],
      ),
    );
    if (!locked) return button;
    return CustomPaint(
      painter: Stripes(color, Color.lerp(color, SlabColors.ink, 0.45)!),
      child: button,
    );
  }
}

/// Empties as the pass-back delay to the sender runs out.
class _LockRing extends StatelessWidget {
  const _LockRing({super.key, required this.remaining});

  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    final start =
        remaining.inMicroseconds / ClassicGame.passBackDelay.inMicroseconds;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: SlabColors.ink,
        borderRadius: BorderRadius.circular(4),
      ),
      child: SizedBox.square(
        dimension: 36,
        child: Stack(
          alignment: Alignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: start.clamp(0, 1), end: 0),
              duration: remaining,
              builder: (context, value, _) => SizedBox.square(
                dimension: 34,
                child: CircularProgressIndicator(
                  value: value,
                  strokeWidth: 3,
                  color: SlabColors.text,
                  backgroundColor: SlabColors.line,
                ),
              ),
            ),
            const Icon(Icons.lock_rounded, size: 16, color: SlabColors.text),
          ],
        ),
      ),
    );
  }
}

class _OutStrip extends StatelessWidget {
  const _OutStrip({required this.name, required this.strings});

  final String name;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => Container(
        height: 44,
        color: SlabColors.ink,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            Text(
              name.toUpperCase(),
              style: SlabText.label.copyWith(
                color: SlabColors.faint,
                decoration: TextDecoration.lineThrough,
              ),
            ),
            Label(' · ${strings('Out')}', color: SlabColors.faint),
          ],
        ),
      );
}

class _QuestionPanel extends StatelessWidget {
  const _QuestionPanel({
    required this.session,
    required this.question,
    required this.strings,
  });

  final LobbySession session;
  final QuestionText question;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => Container(
        color: SlabColors.ink,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 24, 20, bottomInset(context)),
          children: [
            Text(
              question.prompt,
              style: const TextStyle(
                fontSize: 26,
                height: 1.2,
                fontWeight: FontWeight.w800,
                color: SlabColors.text,
              ),
            ),
            const SizedBox(height: 20),
            for (final (index, option) in question.options.indexed) ...[
              SizedBox(
                height: 64,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: SlabColors.light,
                    foregroundColor: SlabColors.ink,
                    disabledBackgroundColor: SlabColors.raised,
                    disabledForegroundColor: SlabColors.muted,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onPressed:
                      session.canAnswer ? () => session.answer(index) : null,
                  child: Text(option, maxLines: 2),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (session.answering)
              Text(
                strings('Checking answer…'),
                style: const TextStyle(fontSize: 13, color: SlabColors.muted),
              ),
          ],
        ),
      );
}

/// Every phone that is not holding floods with the holder's colour.
class WatchingScreen extends StatelessWidget {
  const WatchingScreen({
    super.key,
    required this.session,
    required this.game,
    required this.onSettings,
    required this.onLeave,
  });

  final LobbySession session;
  final ClassicState game;
  final VoidCallback onSettings;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(session.language);
    final roster = session.snapshot?.players ?? const <String>[];
    final holder = game.holder!;
    final local = session.localPlayer;
    final spectating = local == null || game.eliminated.contains(local);
    return SlabSurface(
      background: SlabColors.player(roster, holder),
      overlay: SystemUiOverlayStyle.dark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TopRow(
            label:
                strings.roundStatus(game.round, session.activePlayers.length),
            color: SlabColors.ink,
            strings: strings,
            onSettings: onSettings,
            onLeave: onLeave,
            chip: Tag(strings(spectating ? 'Spectating' : "You're safe")),
          ),
          Expanded(
            child: _BigStatement(
              headline: holder,
              subline: strings('Has the bomb'),
              note: spectating
                  ? null
                  : strings('Stay sharp — you could be next.'),
              color: SlabColors.ink,
            ),
          ),
          PlayerStrip(
            roster: roster,
            out: game.eliminated,
            holder: holder,
            local: local,
            strings: strings,
          ),
        ],
      ),
    );
  }
}

/// A huge name, a big line under it, and an optional sentence.
class _BigStatement extends StatelessWidget {
  const _BigStatement({
    required this.headline,
    required this.subline,
    required this.color,
    this.note,
    this.strike = false,
  });

  final String headline;
  final String subline;
  final String? note;
  final Color color;
  final bool strike;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Display(
                  headline,
                  size: 150,
                  color: color,
                  strike: strike,
                ),
              ),
            ),
            Display(subline, size: 56, color: color),
            if (note != null) ...[
              const SizedBox(height: 16),
              Text(
                note!,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ],
        ),
      );
}

/// The three-second countdown before the bomb lands.
class CountdownScreen extends StatelessWidget {
  const CountdownScreen({
    super.key,
    required this.session,
    required this.game,
    required this.onSettings,
    required this.onLeave,
  });

  final LobbySession session;
  final ClassicState game;
  final VoidCallback onSettings;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(session.language);
    final roster = session.snapshot?.players ?? const <String>[];
    final count = session.countdown;
    final mode = session.snapshot?.mode;
    return SlabSurface(
      background: SlabColors.ink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TopRow(
            label: [
              "${strings('Round')} ${game.round}",
              if (mode != null) strings.mode(mode),
            ].join(' · '),
            strings: strings,
            onSettings: onSettings,
            onLeave: onLeave,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Display(strings('Get ready…'), size: 44),
          ),
          Expanded(
            child: Center(
              child: count == 0
                  ? Text(
                      strings('Waiting for players…'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: SlabColors.muted,
                      ),
                    )
                  : FittedBox(
                      child: Text(
                        '$count',
                        style: SlabText.display.copyWith(
                          fontSize: 320,
                          color: SlabColors.hot,
                        ),
                      ),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Text(
              strings('The bomb lands on someone at random.'),
              style: const TextStyle(fontSize: 16, color: SlabColors.muted),
            ),
          ),
          PlayerStrip(
            roster: roster,
            out: game.eliminated,
            local: session.localPlayer,
            strings: strings,
          ),
        ],
      ),
    );
  }
}

/// The frozen screen while players reconnect or a new Host takes over.
class PausedScreen extends StatelessWidget {
  const PausedScreen({
    super.key,
    required this.session,
    required this.onSettings,
    required this.onLeave,
  });

  final LobbySession session;
  final VoidCallback onSettings;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(session.language);
    final roster = session.snapshot?.players ?? const <String>[];
    final game = session.game;
    final recovering = session.reconnecting || session.handingOff;
    final missing = game?.unavailable ?? const <String>[];
    final headline = recovering
        ? strings(session.handingOff
            ? 'Waiting for the group to reconnect…'
            : 'Reconnecting to the Host…')
        : strings.waitingFor(missing.join(', '));
    final holder = game?.phase == ClassicPhase.holding ? game?.holder : null;
    return SlabSurface(
      background: SlabColors.paused,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TopRow(
            label: [
              if (game != null) "${strings('Round')} ${game.round}",
              strings('Paused'),
            ].join(' · '),
            color: SlabColors.pausedMuted,
            strings: strings,
            onSettings: onSettings,
            onLeave: onLeave,
          ),
          const LinearProgressIndicator(
            minHeight: 6,
            color: SlabColors.pausedAccent,
            backgroundColor: SlabColors.paused,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Display(
                    strings('Paused'),
                    size: 96,
                    color: SlabColors.pausedAccent,
                  ),
                  const SizedBox(height: 12),
                  Display(headline, size: 36),
                  const SizedBox(height: 12),
                  Text(
                    strings('The fuse is frozen, so nobody loses time.'),
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.45,
                      color: SlabColors.pausedMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (holder != null)
            Container(
              color: SlabColors.player(roster, holder),
              padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset(context)),
              child: Text(
                '${holder == session.localPlayer ? strings('You have the bomb!') : strings.hasBomb(holder)} '
                '${strings('Play resumes right where it stopped.')}',
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                  color: SlabColors.ink,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Between rounds: a white BOOM for the player who blew up, and the loser's
/// colour on everyone else's phone.
class EliminationScreen extends StatelessWidget {
  const EliminationScreen({
    super.key,
    required this.session,
    required this.game,
    required this.onSettings,
    required this.onLeave,
  });

  final LobbySession session;
  final ClassicState game;
  final VoidCallback onSettings;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(session.language);
    final roster = session.snapshot?.players ?? const <String>[];
    final name = game.eliminated.last;
    final forfeited = game.forfeited.contains(name);
    final stillIn = strings.stillIn(session.activePlayers.length);
    final mine = name == session.localPlayer && !forfeited;
    final background =
        mine ? SlabColors.light : SlabColors.player(roster, name);
    return SlabSurface(
      background: background,
      overlay: SystemUiOverlayStyle.dark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TopRow(
            label: strings('Round {round} over')
                .replaceFirst('{round}', '${game.round}'),
            color: SlabColors.ink,
            strings: strings,
            onSettings: onSettings,
            onLeave: onLeave,
            chip: Tag(stillIn),
          ),
          Expanded(
            child: mine
                ? _BigStatement(
                    headline: 'Boom',
                    subline: strings("You're out."),
                    note: '${strings('It went off in your hands.')} '
                        '${strings('Your phone keeps following the game.')}',
                    color: SlabColors.ink,
                  )
                : _BigStatement(
                    headline: name,
                    subline: strings.eliminated(name, forfeited: forfeited),
                    note: strings('Next round starts in a moment.'),
                    color: SlabColors.ink,
                    strike: true,
                  ),
          ),
          PlayerStrip(
            roster: roster,
            out: game.eliminated,
            local: session.localPlayer,
            strings: strings,
          ),
        ],
      ),
    );
  }
}

/// The winner's colour fills the screen, with everyone's finish below.
class WinnerScreen extends StatelessWidget {
  const WinnerScreen({
    super.key,
    required this.session,
    required this.game,
    required this.onSettings,
    required this.onLeave,
  });

  final LobbySession session;
  final ClassicState game;
  final VoidCallback onSettings;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(session.language);
    final roster = session.snapshot?.players ?? const <String>[];
    final winner = game.winner!;
    final others = game.eliminated.reversed.toList();
    return SlabSurface(
      background: SlabColors.player(roster, winner),
      overlay: SystemUiOverlayStyle.dark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TopRow(
            label: strings.gameOver(game.round),
            color: SlabColors.ink,
            strings: strings,
            onSettings: onSettings,
            onLeave: onLeave,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.emoji_events_rounded,
                    size: 56,
                    color: SlabColors.ink,
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Display(
                        strings.wins(winner),
                        size: 96,
                        color: SlabColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Label(
                    strings('Back to the lobby in a moment…'),
                    color: SlabColors.ink,
                  ),
                ],
              ),
            ),
          ),
          for (final (index, name) in others.indexed)
            _FinishSlab(
              place: index + 2,
              name: name,
              color: SlabColors.player(roster, name),
              note: [
                if (name == session.localPlayer) strings('you'),
                if (game.forfeited.contains(name)) strings('forfeited'),
              ].join(' · '),
              last: index == others.length - 1,
            ),
        ],
      ),
    );
  }
}

class _FinishSlab extends StatelessWidget {
  const _FinishSlab({
    required this.place,
    required this.name,
    required this.color,
    required this.note,
    required this.last,
  });

  final int place;
  final String name;
  final Color color;
  final String note;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
        color: SlabColors.ink,
        padding:
            EdgeInsets.fromLTRB(20, 10, 20, last ? bottomInset(context) : 10),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              child: Display('$place', size: 28, color: SlabColors.faint),
            ),
            Container(width: 16, height: 16, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Display(name, size: 28, color: color, maxLines: 1),
            ),
            if (note.isNotEmpty) Label(note),
          ],
        ),
      );
}

/// Shown when the group could not agree on a new Host in time.
class AbandonedScreen extends StatelessWidget {
  const AbandonedScreen({super.key, required this.session});

  final LobbySession session;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(session.language);
    return SlabSurface(
      background: SlabColors.paused,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.link_off_rounded,
                    size: 64,
                    color: SlabColors.pausedAccent,
                  ),
                  const SizedBox(height: 16),
                  Display(
                    strings('Game ended without a winner.'),
                    size: 52,
                  ),
                ],
              ),
            ),
          ),
          SlabButton(
            label: strings('Start a new lobby'),
            onPressed: session.leave,
            size: 44,
            padBottom: true,
          ),
        ],
      ),
    );
  }
}

/// A plain loading screen while Nearby starts or stops.
class BusyScreen extends StatelessWidget {
  const BusyScreen({super.key});

  @override
  Widget build(BuildContext context) => const SlabSurface(
        background: SlabColors.ink,
        child: Center(
          child: CircularProgressIndicator(color: SlabColors.hot),
        ),
      );
}
