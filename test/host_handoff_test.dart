import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hot_potato/lobby.dart';
import 'package:hot_potato/lobby_session.dart';
import 'package:hot_potato/main.dart';
import 'package:hot_potato/questions.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'classic_game_test.dart' show ZeroRandom;

void main() {
  testWidgets('the winner is announced before players return to the same lobby',
      (tester) async {
    final mesh = NearbyMesh(tester);
    final host = mesh['Ari'];
    try {
      await mesh.joinLobby(guestCount: 2);
      final code = host.code;
      await tester.pumpWidget(MaterialApp(home: LobbyPage(session: host)));
      await tester.tap(find.text('START GAME'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 3));
      mesh.drop = (from, to, message) =>
          from == 'Ari' && to == 'Bea' && message['phase'] == 'winner';
      await tester.pump(const Duration(seconds: 15));

      expect(find.text('CY WINS!'), findsOneWidget);
      expect(mesh['Bea'].game!.winner, isNull);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('START GAME'), findsOneWidget);
      expect(mesh['Bea'].game!.winner, 'Cy');
      await tester.pump(const Duration(seconds: 2));
      expect(mesh['Bea'].snapshot!.started, isTrue);
      await tester.pump(const Duration(seconds: 1));
      mesh.drop = null;

      expect(find.text('START GAME'), findsOneWidget);
      expect(host.code, code);
      expect(mesh['Bea'].snapshot!.players, ['Ari', 'Bea', 'Cy']);
      expect(mesh['Bea'].game, isNull);

      final friend = mesh['Dee'];
      await friend.browse();
      await tester.pump();
      await friend.join('Ari', 'Dee', code!);
      await tester.pump();
      expect(friend.snapshot!.players, ['Ari', 'Bea', 'Cy', 'Dee']);
      await tester.tap(find.text('START GAME'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(friend.activePlayers, ['Ari', 'Bea', 'Cy', 'Dee']);
      expect(mesh['Bea'].game!.eliminated, isEmpty);
      expect(host.game!.round, 1);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await mesh.close();
    }
  });

  testWidgets('the successor hosts a rematch in a different mode',
      (tester) async {
    final mesh =
        NearbyMesh(tester, players: ['Ari', 'Bea', 'Cy', 'Dee', 'Eli']);
    final successor = mesh['Bea'];
    Map<String, dynamic>? previousWinner;
    try {
      await mesh.joinLobby(guestCount: 3);
      final code = mesh['Ari'].code!;
      mesh['Ari'].start();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      mesh.offline('Ari');
      await tester.pump(const Duration(seconds: 1));
      expect(successor.gameHost, 'Bea');
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 3));
      mesh.drop = (from, to, message) {
        if (from == 'Bea' &&
            to == 'Cy' &&
            message['type'] == 'gameState' &&
            message['phase'] == 'winner') {
          previousWinner = message;
        }
        return false;
      };
      await tester.pump(const Duration(seconds: 15));
      expect(successor.game!.winner, 'Dee');
      expect(mesh['Cy'].game!.eliminated, ['Ari', 'Bea', 'Cy']);
      await tester.pump(const Duration(seconds: 3));

      expect(successor.code, code);
      expect(successor.snapshot!.players, ['Bea', 'Cy', 'Dee']);
      final friend = mesh['Eli'];
      await friend.browse();
      await tester.pump();
      expect(friend.discovered, containsPair('Bea', 'Bea'));
      await friend.join('Bea', 'Eli', code);
      await tester.pump();
      successor.selectMode(GameMode.questionChallenge);
      await tester.pump();
      expect(friend.snapshot!.mode, GameMode.questionChallenge);
      expect(mesh['Cy'].snapshot!.mode, GameMode.questionChallenge);
      successor.start();
      await tester.pump();

      mesh._event('Cy', 'payloadReceived', 'Bea',
          message:
              Uint8List.fromList(utf8.encode(jsonEncode(previousWinner!))));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(mesh['Cy'].gameHost, 'Bea');
      expect(mesh['Cy'].game!.winner, isNull);
      expect(friend.activePlayers, ['Bea', 'Cy', 'Dee', 'Eli']);
      expect(successor.game!.holder, 'Bea');
      expect(successor.question, isNotNull);
    } finally {
      await mesh.close();
    }
  });

  for (final unlocked in [false, true]) {
    testWidgets(
        unlocked
            ? 'handoff preserves the confirmed answer that unlocked passing'
            : 'handoff preserves the current unanswered question',
        (tester) async {
      final mesh = NearbyMesh(tester);
      try {
        await mesh.start(mode: GameMode.questionChallenge);
        final holder = mesh['Cy'];
        mesh['Ari'].answer(1); // Mars.
        await tester.pump();
        mesh['Ari'].pass('Cy');
        await tester.pump();

        expect(holder.canPassTo('Dee'), isFalse);
        if (unlocked) {
          holder.answer(2); // Seven.
          await tester.pump();
          expect(holder.canPassTo('Dee'), isTrue);
        } else {
          holder.answer(0); // Five, a wrong answer.
          await tester.pump();
          expect(holder.question!.prompt, 'What is the capital of Italy?');
        }
        final question = holder.question!.prompt;
        mesh.offline('Ari');
        await tester.pump(const Duration(seconds: 1));
        expect(holder.gameHost, 'Bea');
        expect(holder.question!.prompt, question);
        mesh.online('Ari');
        await tester.pump(const Duration(seconds: 1));
        expect(holder.canPassTo('Dee'), unlocked);

        if (!unlocked) {
          holder.answer(0); // Rome.
          await tester.pump();
        }
        holder.pass('Dee');
        await tester.pump();
        expect(holder.game!.holder, 'Dee');
      } finally {
        await mesh.close();
      }
    });
  }

  testWidgets('players choose their own language and answer with one tap',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final mesh = NearbyMesh(tester, guestPreferences: preferences);
    final host = mesh['Ari'];
    final guest = mesh['Bea'];
    Future<void> showLobby(LobbySession session) => tester.pumpWidget(
          MaterialApp(
              home: LobbyPage(key: ObjectKey(session), session: session)),
        );
    try {
      await mesh.joinLobby();
      await showLobby(host);
      mesh.drop =
          (from, to, message) => to == 'Bea' && message['type'] == 'roster';
      await tester.ensureVisible(find.text('QUESTION CHALLENGE'));
      await tester.tap(find.text('QUESTION CHALLENGE'));
      await tester.pumpAndSettle();
      expect(guest.snapshot!.mode, GameMode.classic);
      expect(host.canStart, isFalse);
      host.start();
      expect(host.snapshot!.started, isFalse);
      mesh.drop = null;
      await tester.pump(const Duration(seconds: 2));
      expect(host.canStart, isTrue);

      await showLobby(guest);
      expect(find.text('QUESTION CHALLENGE'), findsOneWidget);
      expect(find.text('CLASSIC'), findsNothing);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<PlayerLanguage>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Română').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gata'));
      await tester.pumpAndSettle();
      expect(find.text('PROVOCARE CU ÎNTREBĂRI'), findsOneWidget);
      final reopened = LobbySession(preferences: preferences);
      expect(reopened.language, PlayerLanguage.romanian);
      reopened.dispose();
      expect(host.language, PlayerLanguage.english);

      host.start();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(host.question!.prompt, 'Which planet is known as the Red Planet?');
      host.pass('Bea');
      await tester.pump();
      expect(host.game!.holder, 'Ari');
      host.answer(1);
      await tester.pump();
      host.pass('Bea');
      await tester.pump();

      expect(find.text('RĂSPUNDE ÎNTÂI'), findsOneWidget);
      expect(find.text('Câte zile are o săptămână?'), findsOneWidget);
      expect(find.byType(FilledButton), findsNWidgets(4));
      expect(find.text('ATINGE UN JUCĂTOR CA SĂ PASEZI'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Cinci'));
      await tester.pump();
      expect(find.text('Care este capitala Italiei?'), findsOneWidget);
      expect(find.text('ATINGE UN JUCĂTOR CA SĂ PASEZI'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Roma'));
      await tester.pump();
      expect(find.text('ATINGE UN JUCĂTOR CA SĂ PASEZI'), findsOneWidget);
      expect(guest.canPassTo('Ari'), isFalse);
      expect(guest.canPassTo('Cy'), isTrue);
      expect(guest.passBackLock?.recipient, 'Ari');
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(guest.canPassTo('Ari'), isTrue);
      expect(guest.passBackLock, isNull);
      expect(find.byIcon(Icons.lock_rounded), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'CY'));
      await tester.pump();
      expect(
          mesh['Cy'].question!.prompt, 'How many sides does a triangle have?');
      expect(mesh['Cy'].canPassTo('Dee'), isFalse);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await mesh.close();
    }
  });

  testWidgets('a wrong answer leaves the original bomb deadline in place',
      (tester) async {
    final mesh = NearbyMesh(tester);
    try {
      await mesh.start(mode: GameMode.questionChallenge);
      final host = mesh['Ari'];
      await tester.pump(const Duration(seconds: 4));
      mesh.drop = (from, to, message) => message['type'] == 'gameRecordAck';
      host.answer(0); // Venus, a wrong answer.
      await tester.pump();
      expect(host.question!.prompt, 'How many days are in a week?');
      expect(mesh['Bea'].game!.revision, host.game!.revision);
      mesh.drop = null;
      expect(host.canPassTo('Bea'), isFalse);
      await tester.pump(const Duration(milliseconds: 10999));
      expect(host.game!.eliminated, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(host.game!.eliminated, ['Ari']);
    } finally {
      await mesh.close();
    }
  });

  for (final majorityRecorded in [true, false]) {
    testWidgets(
        majorityRecorded
            ? 'handoff preserves a majority-recorded pass before the sender sees confirmation'
            : 'handoff drops a pass that fell short and the sender can retry',
        (tester) async {
      final mesh = NearbyMesh(tester);
      try {
        await mesh.start();
        mesh['Ari'].pass('Bea');
        await tester.pump();
        expect(mesh['Bea'].game!.holder, 'Bea');
        mesh.drop = (from, to, message) {
          if (message['type'] == 'gameRecordAck') return true;
          return message['type'] == 'gameRecord' &&
              (to == 'Dee' || (!majorityRecorded && to == 'Cy'));
        };
        mesh['Bea'].pass('Cy');
        await tester.pump();
        expect(mesh['Bea'].passing, isTrue);

        mesh.offline('Ari');
        await tester.pump(const Duration(milliseconds: 750));
        expect(mesh['Bea'].gameHost, 'Bea');
        expect(mesh['Cy'].gameHost, 'Bea');
        expect(mesh['Bea'].game!.holder, majorityRecorded ? 'Cy' : 'Bea');
        expect(mesh['Bea'].passing, isFalse);

        mesh.drop = null;
        mesh.online('Ari');
        await tester.pump(const Duration(seconds: 1));
        expect(mesh['Ari'].gameHost, 'Bea');
        expect(mesh['Ari'].game!.eliminated, isEmpty);
        expect(mesh['Bea'].game!.paused, isFalse);
        if (!majorityRecorded) {
          expect(mesh['Bea'].canPassTo('Cy'), isTrue);
          mesh['Bea'].pass('Cy');
          await tester.pump();
        }
        expect(mesh['Dee'].game!.holder, 'Cy');
      } finally {
        await mesh.close();
      }
    });
  }

  testWidgets(
      'survivors elect a Host when they detect the loss at different times',
      (tester) async {
    final mesh = NearbyMesh(tester, players: ['Ari', 'Bea', 'Cy']);
    try {
      await mesh.start();
      mesh.offline('Ari', silentFor: {'Cy'});
      await tester.pump(const Duration(seconds: 1));
      expect(mesh['Bea'].handingOff, isTrue);
      expect(mesh['Cy'].gameHost, 'Ari');
      await tester.pump(const Duration(seconds: 5));
      expect(mesh['Bea'].gameHost, 'Bea');
      expect(mesh['Cy'].gameHost, 'Bea');
    } finally {
      await mesh.close();
    }
  });

  testWidgets('a new quorum recovers a pass from the previous write quorum',
      (tester) async {
    final mesh =
        NearbyMesh(tester, players: ['Ari', 'Bea', 'Cy', 'Dee', 'Eli']);
    try {
      await mesh.start();
      mesh['Ari'].pass('Bea');
      await tester.pump();
      mesh.drop = (from, to, message) {
        return message['type'] == 'gameRecordAck' ||
            (message['type'] == 'gameRecord' && (to == 'Dee' || to == 'Eli'));
      };
      mesh['Bea'].pass('Dee');
      await tester.pump();
      expect(mesh['Bea'].passing, isTrue);
      mesh.offline('Ari');
      mesh.offline('Cy');
      mesh.drop = null;
      await tester.pump(const Duration(seconds: 2));
      expect(mesh['Bea'].gameHost, 'Bea');
      expect(mesh['Dee'].game!.holder, 'Dee');
      expect(mesh['Eli'].game!.holder, 'Dee');
    } finally {
      await mesh.close();
    }
  });

  testWidgets(
      'a relaunched former Host finds the successor through other peers',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final mesh = NearbyMesh(tester, hostPreferences: preferences);
    try {
      await mesh.start();
      mesh['Ari'].pass('Cy');
      await tester.pump();
      mesh.offline('Ari');
      await tester.pump(const Duration(seconds: 1));
      expect(mesh['Bea'].gameHost, 'Bea');
      mesh.restartFormerHost();
      await mesh['Ari'].restoreGame();
      await tester.pump(const Duration(seconds: 4));
      expect(mesh['Ari'].gameHost, 'Bea');
      expect(mesh['Ari'].localPlayer, 'Ari');
      expect(mesh['Ari'].game!.holder, 'Cy');
      expect(mesh['Bea'].game!.paused, isFalse);
    } finally {
      await mesh.close();
    }
  });

  testWidgets(
      'ambiguous votes keep the game frozen until another report arrives',
      (tester) async {
    final mesh =
        NearbyMesh(tester, players: ['Ari', 'Bea', 'Cy', 'Dee', 'Eli']);
    try {
      await mesh.start();
      mesh['Ari'].pass('Bea');
      await tester.pump();
      mesh.drop = (from, to, message) =>
          message['type'] == 'gameRecordAck' ||
          (message['type'] == 'gameRecord' && to != 'Bea');
      mesh['Bea'].pass('Dee');
      await tester.pump();
      mesh.offline('Ari');
      mesh.offline('Cy');
      await tester.pump(const Duration(seconds: 2));
      expect(mesh['Bea'].handingOff, isTrue);
      expect(mesh['Bea'].game!.holder, 'Bea');
      mesh.drop = null;
      mesh.online('Cy');
      await tester.pump(const Duration(seconds: 2));
      expect(mesh['Bea'].gameHost, 'Bea');
      expect(mesh['Dee'].game!.holder, 'Bea');
      expect(mesh['Bea'].passing, isFalse);
    } finally {
      await mesh.close();
    }
  });

  testWidgets('an eliminated successor keeps a confirmed explosion',
      (tester) async {
    final mesh = NearbyMesh(tester);
    try {
      await mesh.start();
      mesh['Ari'].pass('Bea');
      await tester.pump();
      mesh.drop = (from, to, message) =>
          message['type'] == 'gameState' && message['phase'] == 'elimination';
      await tester.pump(const Duration(seconds: 15));
      expect(mesh['Ari'].game!.eliminated, ['Bea']);
      expect(mesh['Bea'].game!.eliminated, isEmpty);
      mesh.offline('Ari');
      mesh.drop = null;
      await tester.pump(const Duration(milliseconds: 750));
      expect(mesh['Cy'].gameHost, 'Bea');
      expect(mesh['Bea'].game!.eliminated, ['Bea']);
      expect(mesh['Cy'].game!.eliminated, ['Bea']);
      expect(mesh['Dee'].game!.round, 1);
    } finally {
      await mesh.close();
    }
  });

  testWidgets('handoff freezes the last confirmed timer checkpoint',
      (tester) async {
    final mesh = NearbyMesh(tester);
    try {
      await mesh.start();
      mesh['Ari'].pass('Cy');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 5400));
      mesh.offline('Ari');
      await tester.pump(const Duration(seconds: 4));
      expect(mesh['Cy'].game!.holder, 'Cy');
      mesh.online('Ari');
      await tester.pump();
      expect(mesh['Cy'].game!.paused, isFalse);
      // The last checkpoint was at five seconds, leaving ten seconds on
      // the original 15-second bomb, including the fraction since that tick.
      await tester.pump(const Duration(milliseconds: 9999));
      expect(mesh['Cy'].game!.eliminated, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(mesh['Cy'].game!.eliminated, ['Cy']);
    } finally {
      await mesh.close();
    }
  });

  testWidgets(
      'an expired phone is removed by a majority before another handoff',
      (tester) async {
    final mesh = NearbyMesh(tester);
    try {
      await mesh.start();
      mesh['Ari'].pass('Cy');
      await tester.pump();
      mesh.offline('Ari');
      await tester.pump(const Duration(seconds: 12));
      expect(mesh['Cy'].gameHost, 'Bea');
      expect(mesh['Cy'].game!.forfeited, ['Ari']);
      expect(mesh['Cy'].game!.members, ['Bea', 'Cy', 'Dee']);
      mesh.offline('Bea');
      await tester.pump(const Duration(milliseconds: 750));
      expect(mesh['Cy'].gameHost, 'Cy');
      expect(mesh['Dee'].gameHost, 'Cy');
    } finally {
      await mesh.close();
    }
  });
}

class NearbyMesh {
  NearbyMesh(this.tester,
      {this.players = const ['Ari', 'Bea', 'Cy', 'Dee'],
      this.hostPreferences,
      this.guestPreferences}) {
    started = tester.binding.clock.now();
    for (final player in players) {
      final channel = MethodChannel('nearby_cross/$player');
      sessions[player] = _session(player);
      messenger.setMockMethodCallHandler(channel, (call) async {
        final args = call.arguments as Map?;
        switch (call.method) {
          case 'startAdvertising':
            ads[player] = utf8.decode(args!['username'] as Uint8List);
            for (final listener in listeners.toList()) {
              _discover(listener, player);
            }
          case 'stopAdvertising':
            ads.remove(player);
          case 'startDiscovery':
            listeners.add(player);
            for (final host in ads.keys.toList()) {
              _discover(player, host);
            }
          case 'stopDiscovery':
            listeners.remove(player);
          case 'connect':
            final peer = args!['endpointId'] as String;
            if (away.contains(player) || away.contains(peer)) return null;
            if (links.add(_link(player, peer))) {
              _event(peer, 'successfulConnection', player);
              _event(player, 'successfulConnection', peer);
            }
          case 'disconnectFrom':
            final peer = args!['endpointId'] as String;
            if (links.remove(_link(player, peer))) {
              _event(peer, 'endpointDisconnected', player);
              _event(player, 'endpointDisconnected', peer);
            }
          case 'sendData':
            final peer = args!['endpointId'] as String;
            final data = args['data'] as Uint8List;
            if (!links.contains(_link(player, peer))) return null;
            final message =
                jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
            if (drop?.call(player, peer, message) != true) {
              _event(peer, 'payloadReceived', player, message: data);
            }
        }
        return null;
      });
    }
  }

  static const codec = StandardMethodCodec();
  final WidgetTester tester;
  final List<String> players;
  final SharedPreferences? hostPreferences;
  final SharedPreferences? guestPreferences;
  late final DateTime started;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final sessions = <String, LobbySession>{};
  final ads = <String, String>{};
  final listeners = <String>{};
  final away = <String>{};
  final links = <String>{};
  bool Function(String, String, Map<String, dynamic>)? drop;

  LobbySession operator [](String player) => sessions[player]!;

  LobbySession _session(String player) => LobbySession(
        nearbyChannel: MethodChannel('nearby_cross/$player'),
        gameRandom: ZeroRandom(),
        gameTime: () => tester.binding.clock.now().difference(started),
        preferences: switch (player) {
          'Ari' => hostPreferences,
          'Bea' => guestPreferences,
          _ => null,
        },
      );

  void restartFormerHost() {
    this['Ari'].dispose();
    sessions['Ari'] = _session('Ari');
    ads.remove('Ari');
    listeners.remove('Ari');
    // Make a non-Host the first advertisement the relaunched phone sees.
    final successor = ads.remove('Bea')!;
    ads['Bea'] = successor;
    away.remove('Ari');
  }

  String _link(String a, String b) => a.compareTo(b) < 0 ? '$a/$b' : '$b/$a';

  void _event(String to, String event, String from,
      {Uint8List? message, String? advertisement}) {
    // Platform events are serialized after the outbound method returns.
    scheduleMicrotask(() {
      unawaited(messenger.handlePlatformMessage(
        'nearby_cross/$to',
        codec.encodeMethodCall(MethodCall(event, {
          'endpointId': Uint8List.fromList(utf8.encode(from)),
          if (advertisement != null)
            'endpointName': Uint8List.fromList(utf8.encode(advertisement)),
          if (message != null) 'message': message,
        })),
        null,
      ));
    });
  }

  void _discover(String listener, String host) {
    if (listener == host || away.contains(listener) || away.contains(host)) {
      return;
    }
    _event(listener, 'onEndpointFound', host, advertisement: ads[host]);
  }

  void offline(String player, {Set<String> silentFor = const {}}) {
    away.add(player);
    for (final peer in sessions.keys.where((name) => name != player)) {
      if (links.remove(_link(player, peer))) {
        if (!silentFor.contains(peer)) {
          _event(peer, 'endpointDisconnected', player);
        }
        _event(player, 'endpointDisconnected', peer);
      }
      _event(peer, 'onEndpointLost', player);
    }
  }

  void online(String player) {
    away.remove(player);
    for (final listener in listeners) {
      if (ads.containsKey(player)) _discover(listener, player);
    }
    for (final peer in ads.keys) {
      _discover(player, peer);
    }
  }

  Future<void> joinLobby({int guestCount = Lobby.capacity - 1}) async {
    await this['Ari'].host('Ari');
    for (final guest in players.skip(1).take(guestCount)) {
      await this[guest].browse();
      await tester.pump();
      await this[guest].join('Ari', guest, this['Ari'].code!);
      await tester.pump();
    }
  }

  Future<void> start({GameMode mode = GameMode.classic}) async {
    await joinLobby();
    this['Ari'].selectMode(mode);
    await tester.pump();
    for (final session in sessions.values) {
      expect(session.snapshot!.mode, mode);
    }
    this['Ari'].start();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    for (final session in sessions.values) {
      expect(session.game!.holder, 'Ari');
    }
  }

  Future<void> close() async {
    for (final entry in sessions.entries) {
      await entry.value.leave();
      await tester.pump();
      entry.value.dispose();
      messenger.setMockMethodCallHandler(
          MethodChannel('nearby_cross/${entry.key}'), null);
    }
  }
}
