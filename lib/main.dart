import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_strings.dart';
import 'bomb_feedback.dart';
import 'classic_game.dart';
import 'game_screens.dart';
import 'game_theme.dart';
import 'lobby_screens.dart';
import 'lobby_session.dart';
import 'questions.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      ['Anton'],
      await rootBundle.loadString('assets/fonts/OFL.txt'),
    );
  });
  final session =
      LobbySession(preferences: await SharedPreferences.getInstance());
  final theme = slabTheme();
  runApp(ListenableBuilder(
    listenable: session,
    child: LobbyPage(session: session),
    builder: (context, home) => MaterialApp(
      title: appName,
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
  late final _nickname =
      TextEditingController(text: widget.session.savedNickname);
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

  Future<void> _confirmLeave() async {
    final strings = AppStrings(widget.session.language);
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings('Leave game?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(strings('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings('Leave game')),
          ),
        ],
      ),
    );
    if (mounted && leave == true) await widget.session.leave();
  }

  Future<void> _join(String endpoint, String host) async {
    final session = widget.session;
    final entry = await showJoinSheet(
      context,
      strings: AppStrings(session.language),
      host: host,
      nickname: _nickname.text,
    );
    if (!mounted || entry == null) return;
    _nickname.text = entry.nickname;
    session.rememberNickname(entry.nickname);
    await session.join(endpoint, entry.nickname, entry.code);
  }

  Future<void> _showHowTo() async {
    final session = widget.session;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) =>
            HowToScreen(strings: AppStrings(session.language)),
      ),
    );
    session.markHowToSeen();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.session,
        builder: (context, _) => _screen(),
      );

  Widget _screen() {
    final session = widget.session;
    final game = session.game;
    final snapshot = session.snapshot;
    if (session.busy) return const BusyScreen();
    if (session.gameAbandoned) return AbandonedScreen(session: session);
    if (session.screen == LobbyScreen.home) {
      return HomeScreen(
        session: session,
        nickname: _nickname,
        onSettings: _showSettings,
        onHowTo: _showHowTo,
      );
    }
    final recovering = session.reconnecting ||
        (session.handingOff && game?.phase != ClassicPhase.winner);
    if (recovering || (game?.paused ?? false)) {
      return PausedScreen(
        session: session,
        onSettings: _showSettings,
        onLeave: _confirmLeave,
      );
    }
    if (game != null) {
      return switch (game.phase) {
        ClassicPhase.countdown => CountdownScreen(
            session: session,
            game: game,
            onSettings: _showSettings,
            onLeave: _confirmLeave,
          ),
        ClassicPhase.holding when game.holder == session.localPlayer =>
          HolderScreen(
            session: session,
            game: game,
            onSettings: _showSettings,
            onLeave: _confirmLeave,
          ),
        ClassicPhase.holding => WatchingScreen(
            session: session,
            game: game,
            onSettings: _showSettings,
            onLeave: _confirmLeave,
          ),
        ClassicPhase.elimination => EliminationScreen(
            session: session,
            game: game,
            onSettings: _showSettings,
            onLeave: _confirmLeave,
          ),
        ClassicPhase.winner => WinnerScreen(
            session: session,
            game: game,
            onSettings: _showSettings,
            onLeave: _confirmLeave,
          ),
      };
    }
    if (snapshot != null) {
      return LobbyRoomScreen(
        session: session,
        snapshot: snapshot,
        onSettings: _showSettings,
      );
    }
    return FindScreen(
      session: session,
      onSettings: _showSettings,
      onPick: _join,
    );
  }
}
