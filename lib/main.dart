import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_strings.dart';
import 'bomb_feedback.dart';
import 'classic_game.dart';
import 'lobby.dart';
import 'lobby_session.dart';
import 'questions.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session =
      LobbySession(preferences: await SharedPreferences.getInstance());
  final theme = ThemeData(colorSchemeSeed: Colors.deepOrange);
  runApp(ListenableBuilder(
    listenable: session,
    child: LobbyPage(session: session),
    builder: (context, home) => MaterialApp(
      title: 'Hot Potato',
      locale: Locale(session.language == PlayerLanguage.romanian ? 'ro' : 'en'),
      supportedLocales: const [Locale('en'), Locale('ro')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: theme,
      home: home,
    ),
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

  void _showSettings() {
    final session = widget.session;
    showDialog<void>(
      context: context,
      builder: (context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final strings = AppStrings(session.language);
          return AlertDialog(
            title: Text(strings('Settings')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(strings('Language')),
                DropdownButton<PlayerLanguage>(
                  isExpanded: true,
                  value: session.language,
                  items: const [
                    DropdownMenuItem(
                      value: PlayerLanguage.english,
                      child: Text('English'),
                    ),
                    DropdownMenuItem(
                      value: PlayerLanguage.romanian,
                      child: Text('Română'),
                    ),
                  ],
                  onChanged: (language) => session.setLanguage(language!),
                ),
                SwitchListTile(
                  title: Text(strings('Sound')),
                  value: session.soundEnabled,
                  onChanged: session.setSoundEnabled,
                ),
                SwitchListTile(
                  title: Text(strings('Vibration')),
                  value: session.vibrationEnabled,
                  onChanged: session.setVibrationEnabled,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(strings('Done')),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _join(String endpoint, String host) async {
    final form = GlobalKey<FormState>();
    final strings = AppStrings(widget.session.language);
    var nickname = _nickname.text;
    var code = '';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.joinHost(host)),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: nickname,
                  decoration: InputDecoration(labelText: strings('Nickname')),
                  maxLength: Lobby.maxNicknameLength,
                  onChanged: (value) => nickname = value,
                  validator: (value) => Lobby.validNickname(value ?? '')
                      ? null
                      : strings('Enter a nickname.'),
                ),
                TextFormField(
                  decoration: InputDecoration(labelText: strings('Lobby code')),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 6,
                  onChanged: (value) => code = value,
                  validator: (value) => value?.length == 6
                      ? null
                      : strings('Enter the six-digit code.'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(strings('Cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: Text(strings('Join')),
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
        final strings = AppStrings(session.language);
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
                tooltip: strings('Settings'),
                onPressed: _showSettings,
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (error != null)
                  Text(strings(error),
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                if (session.busy)
                  const LinearProgressIndicator()
                else if (session.screen == LobbyScreen.home) ...[
                  TextField(
                    controller: _nickname,
                    decoration: InputDecoration(labelText: strings('Nickname')),
                    maxLength: Lobby.maxNicknameLength,
                  ),
                  FilledButton(
                    onPressed: () => session.host(_nickname.text),
                    child: Text(strings('Create lobby')),
                  ),
                  OutlinedButton(
                    onPressed: session.browse,
                    child: Text(strings('Find nearby lobbies')),
                  ),
                ] else if (session.gameAbandoned) ...[
                  Text(strings('Game ended without a winner.')),
                  FilledButton(
                    onPressed: session.leave,
                    child: Text(strings('Start a new lobby')),
                  ),
                ] else if (recovering || game != null) ...[
                  if (recovering)
                    Text(strings(session.handingOff
                        ? 'Waiting for the group to reconnect…'
                        : 'Reconnecting to the Host…')),
                  if (game != null)
                    _GameView(
                        session: session, game: game, recovering: recovering),
                ] else if (snapshot != null) ...[
                  if (code != null)
                    SelectableText(
                      "${strings('Lobby code')}  $code",
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  const SizedBox(height: 16),
                  Text(
                      "${strings('Players')} · ${snapshot.players.length}/${Lobby.capacity}"),
                  for (final name in snapshot.players)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(name),
                      trailing:
                          name == snapshot.host ? Text(strings('Host')) : null,
                    ),
                  if (!snapshot.started && code != null) ...[
                    Text(strings('Game mode')),
                    DropdownButton<GameMode>(
                      isExpanded: true,
                      value: snapshot.mode,
                      items: [
                        for (final mode in GameMode.values)
                          DropdownMenuItem(
                            value: mode,
                            child: Text(strings.mode(mode)),
                          ),
                      ],
                      onChanged: (mode) => session.selectMode(mode!),
                    ),
                  ] else
                    Text(
                        "${strings('Game mode')} · ${strings.mode(snapshot.mode)}"),
                  if (snapshot.started)
                    Text(strings('Waiting for the Host to start the round…'))
                  else if (code != null) ...[
                    if (snapshot.players.length < Lobby.minimumPlayers)
                      Text(strings('Three players are needed to start.'))
                    else if (session.waitingForMode)
                      Text(strings('Waiting for players to receive the mode…')),
                    FilledButton(
                      onPressed: session.canStart ? session.start : null,
                      child: Text(strings('Start game')),
                    ),
                  ],
                ] else ...[
                  Text(strings(session.joining
                      ? 'Joining the lobby…'
                      : session.discovered.isEmpty
                          ? 'Looking for nearby lobbies…'
                          : 'Nearby lobbies')),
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
                    child: Text(strings(game != null
                        ? 'Leave game'
                        : snapshot == null
                            ? 'Back'
                            : 'Leave lobby')),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _GameView extends StatelessWidget {
  const _GameView({
    required this.session,
    required this.game,
    required this.recovering,
  });

  final LobbySession session;
  final ClassicState game;
  final bool recovering;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(session.language);
    final localHolds =
        game.holder != null && game.holder == session.localPlayer;
    final holder = localHolds
        ? strings('You have the bomb!')
        : strings.hasBomb(game.holder ?? '');
    final question = session.question;
    final paused = game.paused && !recovering;
    final headline = paused
        ? strings.waitingFor(game.unavailable.join(', '))
        : switch (game.phase) {
            ClassicPhase.countdown => recovering
                ? null
                : session.countdown == 0
                    ? strings('Waiting for players…')
                    : '${session.countdown}',
            ClassicPhase.holding => holder,
            ClassicPhase.elimination => strings('Round {round} over')
                .replaceFirst('{round}', '${game.round}'),
            ClassicPhase.winner => strings.wins(game.winner!),
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (game.phase != ClassicPhase.elimination &&
            game.phase != ClassicPhase.winner)
          Text("${strings('Round')} ${game.round}"),
        if (session.gameHost != null)
          Text("${strings('Host')} · ${session.gameHost}"),
        if (headline != null)
          Text(headline, style: Theme.of(context).textTheme.headlineMedium),
        if (paused && game.phase == ClassicPhase.holding) Text(holder),
        for (final name in game.eliminated.reversed)
          Text(strings.eliminated(name,
              forfeited: game.forfeited.contains(name))),
        if (question != null) ...[
          const SizedBox(height: 16),
          Text(question.prompt, style: Theme.of(context).textTheme.titleLarge),
          if (game.passUnlocked)
            Text(strings('Correct!'))
          else ...[
            for (final (index, option) in question.options.indexed)
              FilledButton(
                onPressed:
                    session.canAnswer ? () => session.answer(index) : null,
                child: Text(option),
              ),
            if (session.answering) Text(strings('Checking answer…')),
          ],
        ],
        if (localHolds &&
            game.passUnlocked &&
            !recovering &&
            !game.paused &&
            game.phase == ClassicPhase.holding) ...[
          const SizedBox(height: 16),
          Text(strings(session.passing ? 'Passing…' : 'Pass to')),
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
