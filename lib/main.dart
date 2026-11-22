import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'lobby.dart';
import 'lobby_session.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final session = LobbySession();
  runApp(MaterialApp(
    title: 'Hot Potato',
    theme: ThemeData(colorSchemeSeed: Colors.deepOrange),
    home: LobbyPage(session: session),
  ));
}

class LobbyPage extends StatefulWidget {
  const LobbyPage({super.key, required this.session});

  final LobbySession session;

  @override
  State<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends State<LobbyPage> {
  final _nickname = TextEditingController();

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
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
                  validator: (value) => value?.length == 6
                      ? null
                      : 'Enter the six-digit code.',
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
        final error = session.error;
        final code = session.code;
        return Scaffold(
          appBar: AppBar(title: const Text('Hot Potato')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (error != null)
                  Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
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
                ] else if (snapshot != null) ...[
                  if (code != null)
                    SelectableText(
                      'Lobby code  $code',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  const SizedBox(height: 16),
                  Text('Players · ${snapshot.players.length}/${Lobby.capacity}'),
                  for (final (index, name) in snapshot.players.indexed)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(name),
                      trailing: index == 0 ? const Text('Host') : null,
                    ),
                  if (snapshot.started)
                    const Text('Game started.')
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
                      title: Text(lobby.value.isEmpty ? 'Hot Potato' : lobby.value),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: session.joining ? null : () => _join(lobby.key, lobby.value),
                    ),
                ],
                if (!session.busy && session.screen != LobbyScreen.home)
                  TextButton(
                    onPressed: session.leave,
                    child: Text(snapshot == null ? 'Back' : 'Leave lobby'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
