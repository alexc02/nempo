import 'package:flutter/material.dart';

import 'app_strings.dart';
import 'game_theme.dart';
import 'game_widgets.dart';
import 'lobby.dart';
import 'lobby_session.dart';
import 'questions.dart';

/// Name on top, then two slabs: create a lobby or join one.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.session,
    required this.nickname,
    required this.onSettings,
    required this.onHowTo,
  });

  final LobbySession session;
  final TextEditingController nickname;
  final VoidCallback onSettings;
  final VoidCallback onHowTo;

  void _host() {
    session.rememberNickname(nickname.text);
    session.host(nickname.text);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(session.language);
    final error = session.error;
    return SlabSurface(
      background: SlabColors.ink,
      child: CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 4, 0),
                  child: Row(
                    children: [
                      Display(appName, size: 56),
                      const Spacer(),
                      _LanguageToggle(session: session),
                      IconButton(
                        icon: const Icon(Icons.settings_outlined),
                        color: SlabColors.text,
                        tooltip: strings('Settings'),
                        onPressed: onSettings,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Text(
                    strings('Same room. 3–8 phones. No Wi‑Fi. '
                        'Pass the bomb before it blows.'),
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.4,
                      color: SlabColors.muted,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _NicknameField(
                    controller: nickname,
                    label: strings('Nickname'),
                    onSubmitted: _host,
                  ),
                ),
                const SizedBox(height: 16),
                if (error != null) ErrorBanner(message: strings(error)),
                _HowToLink(
                  strings: strings,
                  prominent: !session.howToSeen,
                  onTap: onHowTo,
                ),
                Expanded(
                  child: SlabButton(
                    caption: strings('Start a room for the group'),
                    label: strings('Create'),
                    onPressed: _host,
                    size: 84,
                  ),
                ),
                Expanded(
                  child: SlabButton(
                    caption: strings('Find nearby lobbies'),
                    label: strings('Join'),
                    color: SlabColors.light,
                    onPressed: () {
                      session.rememberNickname(nickname.text);
                      session.browse();
                    },
                    size: 84,
                    padBottom: true,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageToggle extends StatelessWidget {
  const _LanguageToggle({required this.session});

  final LobbySession session;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (language, code, name) in [
            (PlayerLanguage.english, 'EN', 'English'),
            (PlayerLanguage.romanian, 'RO', 'Română'),
          ])
            Semantics(
              selected: session.language == language,
              label: name,
              excludeSemantics: true,
              child: TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  foregroundColor: session.language == language
                      ? SlabColors.text
                      : SlabColors.faint,
                ),
                onPressed: () => session.setLanguage(language),
                child: Text(code, style: SlabText.label),
              ),
            ),
        ],
      );
}

class _HowToLink extends StatelessWidget {
  const _HowToLink({
    required this.strings,
    required this.prominent,
    required this.onTap,
  });

  final AppStrings strings;
  final bool prominent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: prominent ? SlabColors.surface : SlabColors.ink,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Label(
                    strings(prominent
                        ? 'New here? Learn the rules in 20 seconds.'
                        : 'How to play'),
                    color: prominent ? SlabColors.text : SlabColors.muted,
                  ),
                ),
                Icon(
                  Icons.arrow_forward_rounded,
                  color: prominent ? SlabColors.text : SlabColors.muted,
                ),
              ],
            ),
          ),
        ),
      );
}

/// The nickname, typed big in Anton on the first player colour.
class _NicknameField extends StatelessWidget {
  const _NicknameField({
    required this.controller,
    required this.label,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Label(label),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            maxLength: Lobby.maxNicknameLength,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => onSubmitted?.call(),
            cursorColor: SlabColors.ink,
            style: SlabText.display.copyWith(
              fontSize: 32,
              color: SlabColors.ink,
            ),
            decoration: InputDecoration(
              fillColor: SlabColors.players.first,
              counterStyle: const TextStyle(color: SlabColors.faint),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
        ],
      );
}

/// The rules as three slabs.
class HowToScreen extends StatelessWidget {
  const HowToScreen({super.key, required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) => SlabSurface(
        background: SlabColors.ink,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 20, right: 4),
              child: Row(
                children: [
                  Expanded(child: Label(strings('How to play'))),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    color: SlabColors.text,
                    tooltip: strings('Back'),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: Display(
                      strings('Three rules. One loser per round.'),
                      size: 44,
                    ),
                  ),
                  _RuleSlab(
                    color: SlabColors.hot,
                    title: strings('1 · Someone gets the bomb'),
                    body: strings(
                        'Their screen turns orange and starts ticking.'),
                  ),
                  _RuleSlab(
                    color: SlabColors.players[1],
                    title: strings('2 · Tap a name to pass it'),
                    body: strings(
                        "Pass to anyone still in. With four or more players, you can't pass straight back for 1 second."),
                  ),
                  _RuleSlab(
                    color: SlabColors.light,
                    title: strings('3 · The fuse is secret'),
                    body: strings(
                        'It blows between 15 and 60 seconds. Whoever holds it is out.'),
                  ),
                  _RuleSlab(
                    color: SlabColors.surface,
                    foreground: SlabColors.text,
                    title: strings('Question Challenge'),
                    body: strings(
                        'Answer a quick question correctly before you can pass.'),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Display(
                      strings('Last one standing wins.'),
                      size: 32,
                      color: SlabColors.players.first,
                    ),
                  ),
                ],
              ),
            ),
            SlabButton(
              label: strings('Got it'),
              onPressed: () => Navigator.pop(context),
              size: 44,
              padBottom: true,
            ),
          ],
        ),
      );
}

class _RuleSlab extends StatelessWidget {
  const _RuleSlab({
    required this.color,
    required this.title,
    required this.body,
    this.foreground = SlabColors.ink,
  });

  final Color color;
  final String title;
  final String body;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
        color: color,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Display(title, size: 30, color: foreground),
            const SizedBox(height: 6),
            Text(
              body,
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ],
        ),
      );
}

/// Nearby lobbies as slabs in a row of colours.
class FindScreen extends StatelessWidget {
  const FindScreen({
    super.key,
    required this.session,
    required this.onSettings,
    required this.onPick,
  });

  final LobbySession session;
  final VoidCallback onSettings;
  final void Function(String endpoint, String host) onPick;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(session.language);
    final error = session.error;
    final lobbies = session.discovered.entries.toList();
    return SlabSurface(
      background: SlabColors.ink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 4),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  color: SlabColors.text,
                  tooltip: strings('Back'),
                  onPressed: session.leave,
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  color: SlabColors.text,
                  tooltip: strings('Settings'),
                  onPressed: onSettings,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Display(strings('Nearby lobbies'), size: 48),
          ),
          const SizedBox(height: 12),
          const LinearProgressIndicator(
            minHeight: 4,
            color: SlabColors.hot,
            backgroundColor: SlabColors.ink,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Label(strings(session.joining
                ? 'Joining the lobby…'
                : 'Scanning with Bluetooth — keep phones close')),
          ),
          if (error != null) ErrorBanner(message: strings(error)),
          Expanded(
            child: lobbies.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      strings('Ask the Host to tap Create lobby nearby.'),
                      style: const TextStyle(
                        fontSize: 16,
                        color: SlabColors.muted,
                      ),
                    ),
                  )
                : ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      for (final (index, MapEntry(key: endpoint, value: host))
                          in lobbies.indexed)
                        SlabButton(
                          height: 120,
                          caption: strings('Join'),
                          label:
                              strings.hostsGame(host.isEmpty ? appName : host),
                          color: SlabColors
                              .players[index % SlabColors.players.length],
                          size: 48,
                          onPressed: session.joining
                              ? null
                              : () => onPick(
                                  endpoint, host.isEmpty ? appName : host),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Asks for a nickname and the Host's six-digit code on a number pad.
/// Completes as soon as the sixth digit is entered.
Future<({String nickname, String code})?> showJoinSheet(
  BuildContext context, {
  required AppStrings strings,
  required String host,
  required String nickname,
}) =>
    showModalBottomSheet<({String nickname, String code})>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _JoinSheet(
        strings: strings,
        host: host,
        nickname: nickname,
      ),
    );

class _JoinSheet extends StatefulWidget {
  const _JoinSheet({
    required this.strings,
    required this.host,
    required this.nickname,
  });

  final AppStrings strings;
  final String host;
  final String nickname;

  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends State<_JoinSheet> {
  static const _length = 6;
  late final _nickname = TextEditingController(text: widget.nickname);
  String _code = '';
  bool _nameMissing = false;

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  void _type(String digit) {
    if (_code.length >= _length) return;
    setState(() => _code += digit);
    if (_code.length == _length) _submit();
  }

  void _delete() {
    if (_code.isEmpty) return;
    setState(() => _code = _code.substring(0, _code.length - 1));
  }

  void _submit() {
    if (!Lobby.validNickname(_nickname.text)) {
      setState(() => _nameMissing = true);
      return;
    }
    Navigator.pop(context, (nickname: _nickname.text, code: _code));
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Display(strings.joinHost(widget.host), size: 34),
            const SizedBox(height: 16),
            _NicknameField(
              controller: _nickname,
              label: strings('Nickname'),
            ),
            if (_nameMissing)
              Text(
                strings('Enter a nickname.'),
                style: const TextStyle(color: SlabColors.error),
              ),
            const SizedBox(height: 8),
            Label(strings.codeOnScreen(widget.host)),
            const SizedBox(height: 10),
            Semantics(
              label: strings('Lobby code'),
              value: _code,
              child: Row(
                children: [
                  for (var i = 0; i < _length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(child: _CodeBox(_code, i)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              strings('You join as soon as the sixth digit is in.'),
              style: const TextStyle(fontSize: 13, color: SlabColors.muted),
            ),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 2.2,
              children: [
                for (final digit in '123456789'.split(''))
                  _KeyButton(label: digit, onPressed: () => _type(digit)),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: SlabColors.muted,
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: Text(strings('Cancel').toUpperCase(),
                      style: SlabText.label),
                ),
                _KeyButton(label: '0', onPressed: () => _type('0')),
                IconButton(
                  tooltip: strings('Delete digit'),
                  color: SlabColors.text,
                  onPressed: _delete,
                  icon: const Icon(Icons.backspace_outlined),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CodeBox extends StatelessWidget {
  const _CodeBox(this.code, this.index);

  final String code;
  final int index;

  @override
  Widget build(BuildContext context) => Container(
        height: 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: index < code.length ? SlabColors.light : SlabColors.ink,
          borderRadius: BorderRadius.circular(4),
          border: index == code.length
              ? Border.all(color: SlabColors.hot, width: 3)
              : null,
        ),
        child: ExcludeSemantics(
          child: Display(
            index < code.length ? code[index] : '',
            size: 34,
            color: SlabColors.ink,
          ),
        ),
      );
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: SlabColors.raised,
          foregroundColor: SlabColors.text,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
        onPressed: onPressed,
        child: Text(label, style: SlabText.display.copyWith(fontSize: 28)),
      );
}

/// The lobby: the code, the roster as coloured strips, the mode, and Start.
class LobbyRoomScreen extends StatelessWidget {
  const LobbyRoomScreen({
    super.key,
    required this.session,
    required this.snapshot,
    required this.onSettings,
  });

  final LobbySession session;
  final LobbySnapshot snapshot;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(session.language);
    final code = session.code;
    final isHost = code != null;
    final players = snapshot.players;
    final error = session.error;
    final open = Lobby.capacity - players.length;
    final canPickMode = isHost && !snapshot.started;
    return SlabSurface(
      background: SlabColors.ink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8, right: 4),
            child: Row(
              children: [
                TextButton(
                  onPressed: session.leave,
                  style:
                      TextButton.styleFrom(foregroundColor: SlabColors.muted),
                  child: Text(strings('Leave lobby').toUpperCase(),
                      style: SlabText.label),
                ),
                Expanded(
                  child: Center(
                    child: Label(
                      strings.hostsGame(snapshot.host),
                      color: SlabColors.text,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  color: SlabColors.text,
                  tooltip: strings('Settings'),
                  onPressed: onSettings,
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null) ErrorBanner(message: strings(error)),
                  if (isHost)
                    _CodeSlab(code: code, host: snapshot.host, strings: strings)
                  else
                    Container(
                      color: SlabColors.surface,
                      padding: const EdgeInsets.all(20),
                      child: Display(
                        strings(snapshot.started
                            ? 'Waiting for the Host to start the round…'
                            : strings.waitingForHost(snapshot.host)),
                        size: 32,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                    child: Label(
                        "${strings('Players')} · ${players.length}/${Lobby.capacity}"),
                  ),
                  for (final name in players)
                    _RosterSlab(
                      name: name,
                      color: SlabColors.player(players, name),
                      tags: [
                        if (name == snapshot.host) strings('Host'),
                        if (name == session.localPlayer) strings('you'),
                      ],
                    ),
                  if (open > 0)
                    Container(
                      height: 44,
                      color: SlabColors.surface,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      alignment: Alignment.centerLeft,
                      child: Label(strings.openSeats(open)),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                    child: Label(strings('Game mode')),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: canPickMode
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final mode in GameMode.values) ...[
                                if (mode != GameMode.values.first)
                                  const SizedBox(width: 8),
                                Expanded(
                                  child: _ModeBox(
                                    mode: mode,
                                    strings: strings,
                                    selected: mode == snapshot.mode,
                                    onTap: () => session.selectMode(mode),
                                  ),
                                ),
                              ],
                            ],
                          )
                        : _ModeBox(
                            mode: snapshot.mode,
                            strings: strings,
                            selected: true,
                          ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
          if (canPickMode) ...[
            if (players.length < Lobby.minimumPlayers || session.waitingForMode)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text(
                  strings(players.length < Lobby.minimumPlayers
                      ? 'Three players are needed to start.'
                      : 'Waiting for players to receive the mode…'),
                  style: const TextStyle(fontSize: 13, color: SlabColors.muted),
                ),
              ),
            SlabButton(
              label: strings('Start game'),
              onPressed: session.canStart ? session.start : null,
              size: 48,
              alignment: Alignment.centerLeft,
              padBottom: true,
            ),
          ] else
            SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ],
      ),
    );
  }
}

class _CodeSlab extends StatelessWidget {
  const _CodeSlab({
    required this.code,
    required this.host,
    required this.strings,
  });

  final String code;
  final String host;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => Container(
        color: SlabColors.hot,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Label(strings('Show friends this code'), color: SlabColors.ink),
            Semantics(
              label: strings('Lobby code'),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SelectableText(
                  code.length == 6
                      ? '${code.substring(0, 3)} ${code.substring(3)}'
                      : code,
                  style: SlabText.display.copyWith(
                    fontSize: 80,
                    letterSpacing: 4,
                    color: SlabColors.ink,
                  ),
                ),
              ),
            ),
            Text(
              strings.findHint(host),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: SlabColors.ink,
              ),
            ),
          ],
        ),
      );
}

class _RosterSlab extends StatelessWidget {
  const _RosterSlab({
    required this.name,
    required this.color,
    required this.tags,
  });

  final String name;
  final Color color;
  final List<String> tags;

  @override
  Widget build(BuildContext context) => Container(
        height: 56,
        color: color,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            Expanded(
              child: Display(
                name,
                size: 30,
                color: SlabColors.ink,
                maxLines: 1,
              ),
            ),
            for (final tag in tags) ...[
              const SizedBox(width: 6),
              Tag(tag),
            ],
          ],
        ),
      );
}

class _ModeBox extends StatelessWidget {
  const _ModeBox({
    required this.mode,
    required this.strings,
    required this.selected,
    this.onTap,
  });

  final GameMode mode;
  final AppStrings strings;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? SlabColors.ink : SlabColors.text;
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: Material(
        color: selected ? SlabColors.light : SlabColors.surface,
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Display(strings.mode(mode), size: 24, color: foreground),
                const SizedBox(height: 6),
                Text(
                  strings(switch (mode) {
                    GameMode.classic => 'Pure speed. Pass the moment you can.',
                    GameMode.questionChallenge =>
                      'Answer right before you can pass.',
                  }),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: selected ? SlabColors.ink : SlabColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
