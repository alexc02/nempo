import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bomb_feedback.dart';
import 'classic_game.dart';
import 'lobby.dart';
import 'lobby_session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session =
      LobbySession(preferences: await SharedPreferences.getInstance());
  runApp(MaterialApp(
    title: 'Hot Potato',
    theme: ThemeData(colorSchemeSeed: Colors.deepOrange),
    home: LobbyPage(session: session),
  ));
  unawaited(session.restoreGame());
}

class LobbyPage extends StatefulWidget {
  const LobbyPage({super.key, required this.session});

  final LobbySession session;

  @override
  State<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends State<LobbyPage> with WidgetsBindingObserver {
  final _nickname = TextEditingController();
  late BombFeedback _feedback;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _connectFeedback();
  }

  void _connectFeedback() {
    widget.session.setForeground(_foreground);
    _feedback = BombFeedback(widget.session)..setForeground(_foreground);
  }

  @override
  void didUpdateWidget(LobbyPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      _feedback.dispose();
      _connectFeedback();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) _feedback.setForeground(false);
    widget.session.setForeground(_foreground);
    if (_foreground) _feedback.setForeground(true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _feedback.dispose();
    _nickname.dispose();
    super.dispose();
  }

  void _showFeedbackSettings() {
    final session = widget.session;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bomb feedback'),
        content: ListenableBuilder(
          listenable: session,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                title: const Text('Sound'),
                value: session.soundEnabled,
                onChanged: session.setSoundEnabled,
              ),
              SwitchListTile(
                title: const Text('Vibration'),
                value: session.vibrationEnabled,
                onChanged: session.setVibrationEnabled,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _join(String endpoint, String host) async {
    final form = GlobalKey<FormState>();
    var nickname = _nickname.text;
    var code = '';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Join $host'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: nickname,
                  decoration: const InputDecoration(labelText: 'Nickname'),
                  maxLength: Lobby.maxNicknameLength,
                  onChanged: (value) => nickname = value,
                  validator: (value) => Lobby.validNickname(value ?? '')
                      ? null
                      : 'Enter a nickname.',
                ),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Lobby code'),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 6,
                  onChanged: (value) => code = value,
                  validator: (value) =>
                      value?.length == 6 ? null : 'Enter the six-digit code.',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Join'),
          ),
        ],
      ),
    );
    if (mounted && accepted == true) {
      _nickname.text = nickname;
      await widget.session.join(endpoint, nickname, code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final snapshot = session.snapshot;
        final game = session.game;
        final error = session.error;
        final code = session.code;
        final recovering = session.reconnecting ||
            (session.handingOff && game?.phase != ClassicPhase.winner);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Hot Potato'),
            actions: [
              IconButton(
                icon: const Icon(Icons.settings_outlined),
                tooltip: 'Bomb feedback settings',
                onPressed: _showFeedbackSettings,
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (error != null)
                  Text(error,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                if (session.busy)
                  const LinearProgressIndicator()
                else if (session.screen == LobbyScreen.home) ...[
                  TextField(
                    controller: _nickname,
                    decoration: const InputDecoration(labelText: 'Nickname'),
                    maxLength: Lobby.maxNicknameLength,
                  ),
                  FilledButton(
                    onPressed: () => session.host(_nickname.text),
                    child: const Text('Create lobby'),
                  ),
                  OutlinedButton(
                    onPressed: session.browse,
                    child: const Text('Find nearby lobbies'),
                  ),
                ] else if (session.gameAbandoned) ...[
                  const Text('Game ended without a winner.'),
                  FilledButton(
                    onPressed: session.leave,
                    child: const Text('Start a new lobby'),
                  ),
                ] else if (recovering || game != null) ...[
                  if (recovering)
                    Text(session.handingOff
                        ? 'Waiting for the group to reconnect…'
                        : 'Reconnecting to the Host…'),
                  if (game != null)
                    _ClassicGameView(
                        session: session, game: game, recovering: recovering),
                ] else if (snapshot != null) ...[
                  if (code != null)
                    SelectableText(
                      'Lobby code  $code',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  const SizedBox(height: 16),
                  Text(
                      'Players · ${snapshot.players.length}/${Lobby.capacity}'),
                  for (final (index, name) in snapshot.players.indexed)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(name),
                      trailing: index == 0 ? const Text('Host') : null,
                    ),
                  if (snapshot.started)
                    const Text('Waiting for the Host to start the round…')
                  else if (code != null) ...[
                    if (!session.canStart)
                      const Text('Three players are needed to start.'),
                    FilledButton(
                      onPressed: session.canStart ? session.start : null,
                      child: const Text('Start game'),
                    ),
                  ],
                ] else ...[
                  Text(session.joining
                      ? 'Joining the lobby…'
                      : session.discovered.isEmpty
                          ? 'Looking for nearby lobbies…'
                          : 'Nearby lobbies'),
                  for (final lobby in session.discovered.entries)
                    ListTile(
                      title: Text(
                          lobby.value.isEmpty ? 'Hot Potato' : lobby.value),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: session.joining
                          ? null
                          : () => _join(lobby.key, lobby.value),
                    ),
                ],
                if (!session.busy &&
                    !session.gameAbandoned &&
                    session.screen != LobbyScreen.home)
                  TextButton(
                    onPressed: session.leave,
                    child: Text(game != null
                        ? 'Leave game'
                        : snapshot == null
                            ? 'Back'
                            : 'Leave lobby'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ClassicGameView extends StatelessWidget {
  const _ClassicGameView({
    required this.session,
    required this.game,
    required this.recovering,
  });

  final LobbySession session;
  final ClassicState game;
  final bool recovering;

  @override
  Widget build(BuildContext context) {
    final localHolds = game.holder == session.localPlayer;
    final holder =
        localHolds ? 'You have the bomb!' : '${game.holder} has the bomb!';
    final paused = game.paused && !recovering;
    final headline = paused
        ? 'Waiting for ${game.unavailable.join(', ')} to return…'
        : switch (game.phase) {
            ClassicPhase.countdown => recovering
                ? null
                : session.countdown == 0
                    ? 'Waiting for players…'
                    : '${session.countdown}',
            ClassicPhase.holding => holder,
            ClassicPhase.elimination => 'Round ${game.round} over',
            ClassicPhase.winner => '${game.winner} wins!',
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (game.phase != ClassicPhase.elimination &&
            game.phase != ClassicPhase.winner)
          Text('Round ${game.round}'),
        if (session.gameHost != null) Text('Host · ${session.gameHost}'),
        if (headline != null)
          Text(headline, style: Theme.of(context).textTheme.headlineMedium),
        if (paused && game.phase == ClassicPhase.holding) Text(holder),
        for (final name in game.eliminated.reversed)
          Text(game.forfeited.contains(name)
              ? '$name forfeited.'
              : '$name was eliminated.'),
        if (localHolds &&
            !recovering &&
            !game.paused &&
            game.phase == ClassicPhase.holding) ...[
          const SizedBox(height: 16),
          Text(session.passing ? 'Passing…' : 'Pass to'),
          for (final name in session.activePlayers)
            if (name != session.localPlayer)
              FilledButton(
                onPressed:
                    session.canPassTo(name) ? () => session.pass(name) : null,
                child: Text(name),
              ),
        ],
      ],
    );
  }
}
