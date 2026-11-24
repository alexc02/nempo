import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hot_potato/lobby_session.dart';
import 'package:hot_potato/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('bomb haptics follow the confirmed holder and local settings',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final nearby = NearbyTest(tester, preferences: preferences);
    final session = nearby.session;
    final haptics = <String>[];
    nearby.messenger.setMockMethodCallHandler(SystemChannels.platform,
        (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add(call.arguments as String);
      }
      return null;
    });
    try {
      await session.browse();
      await nearby.event('onEndpointFound', 'Ari');
      await session.join('Ari', 'Bea', '123456');
      await nearby.event('successfulConnection', 'Ari');
      await nearby.event('payloadReceived', 'Ari', {
        'type': 'roster',
        'revision': 3,
        'players': ['Ari', 'Bea', 'Cy'],
        'started': true,
      });
      await tester.pumpWidget(MaterialApp(home: LobbyPage(session: session)));

      const holding = <String, Object>{
        'type': 'gameState',
        'revision': 2,
        'round': 1,
        'phase': 'holding',
        'eliminated': <String>[],
        'holder': 'Ari',
        'remainingMicros': 11500000,
      };
      await nearby.event('payloadReceived', 'Ari', holding);
      expect(find.text('Ari has the bomb!'), findsOneWidget);
      expect(haptics, isEmpty);

      final received = {
        ...holding,
        'revision': 3,
        'holder': 'Bea',
        'previousSender': 'Ari',
      };
      await nearby.event('payloadReceived', 'Ari', {
        ...received,
        'type': 'gameRecord',
      });
      expect(haptics, isEmpty);
      await nearby.event('payloadReceived', 'Ari', received);
      expect(haptics, ['HapticFeedbackType.lightImpact']);
      await tester.pump(const Duration(seconds: 8));
      haptics.clear();
      await tester.pump(const Duration(milliseconds: 750));
      expect(haptics.length, greaterThan(1));
      expect(haptics, everyElement('HapticFeedbackType.mediumImpact'));

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vibration'));
      await tester.pumpAndSettle();
      expect(session.soundEnabled, isTrue);
      haptics.clear();
      await tester.pump(const Duration(milliseconds: 500));
      expect(haptics, isEmpty);
      await tester.tap(find.text('Sound'));
      await tester.pumpAndSettle();
      expect(session.soundEnabled, isFalse);
      expect(session.vibrationEnabled, isFalse);
      await tester.tap(find.text('Vibration'));
      await tester.pumpAndSettle();
      expect(session.soundEnabled, isFalse);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('You have the bomb!'), findsOneWidget);

      const elimination = {
        'type': 'gameState',
        'revision': 4,
        'round': 1,
        'phase': 'elimination',
        'eliminated': ['Bea'],
        'remainingMicros': 2000000,
      };
      haptics.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await nearby.event('payloadReceived', 'Ari', elimination);
      expect(find.text('Bea was eliminated.'), findsOneWidget);
      expect(haptics, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await nearby.event('payloadReceived', 'Ari', elimination);
      await tester.pump(const Duration(seconds: 1));
      expect(haptics, ['HapticFeedbackType.heavyImpact']);
    } finally {
      await nearby.close();
      nearby.messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    }
    final newSession = LobbySession(preferences: preferences);
    expect(newSession.soundEnabled, isFalse);
    expect(newSession.vibrationEnabled, isTrue);
    newSession.dispose();
  });

  testWidgets('a phone ends the game after ten seconds without a majority',
      (tester) async {
    final nearby = NearbyTest(tester);
    final session = nearby.session;
    try {
      await session.browse();
      await nearby.event('onEndpointFound', 'Ari', null,
          'HP:12345678901234567890123456789012|Ari');
      await session.join('Ari', 'Bea', '123456');
      await nearby.event('successfulConnection', 'Ari');
      await nearby.event('payloadReceived', 'Ari', {
        'type': 'roster',
        'revision': 3,
        'players': ['Ari', 'Bea', 'Cy'],
        'started': true,
        'group': {
          'id': '12345678901234567890123456789012',
          'tokens': {
            'Ari': 'token-Ari',
            'Bea': nearby.latest('join')['reconnectToken'],
            'Cy': 'token-Cy',
          },
        },
      });
      await nearby.event('payloadReceived', 'Ari', {
        'type': 'gameState',
        'revision': 2,
        'round': 1,
        'phase': 'holding',
        'eliminated': <String>[],
        'holder': 'Bea',
      });
      await nearby.event('endpointDisconnected', 'Ari');
      await tester.pump(const Duration(milliseconds: 9999));
      expect(session.canPassTo('Cy'), isFalse);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpWidget(MaterialApp(home: LobbyPage(session: session)));
      expect(find.text('Game ended without a winner.'), findsOneWidget);
      await tester.tap(find.text('Start a new lobby'));
      await tester.pumpAndSettle();
      expect(find.text('Create lobby'), findsOneWidget);
    } finally {
      await nearby.close();
    }
  });

  testWidgets('a returning guest resumes the same holder and bomb timer',
      (tester) async {
    final nearby = NearbyTest(tester);
    final session = nearby.session;
    try {
      await nearby.hostFour();
      await tester.pumpWidget(MaterialApp(home: LobbyPage(session: session)));
      session.start();
      await nearby.finishCountdown();
      await tester.pump(const Duration(seconds: 13));
      await nearby.event('endpointDisconnected', 'Bea');
      expect(find.text('Waiting for Bea to return…'), findsOneWidget);
      expect(session.canPassTo('Cy'), isFalse);
      await tester.pump(const Duration(seconds: 7));
      await nearby.reconnect('Bea', 'new-bea', available: false);
      expect(session.game!.paused, isTrue);
      await tester.pump(const Duration(seconds: 1));
      await nearby.reconnect('Bea', 'new-bea', sequence: 1);
      expect(session.game!.holder, 'Ari');
      expect(session.canPassTo('Cy'), isTrue);
      expect(nearby.latest('gameState', to: 'new-bea')['holder'], 'Ari');
      nearby.sent.clear();
      await tester.pump(const Duration(milliseconds: 4999));
      expect(nearby.sent.where((entry) => entry.$2['type'] == 'gameRecord'),
          isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(nearby.latest('gameRecord')['eliminated'], ['Ari']);
    } finally {
      await nearby.close();
    }
  });

  testWidgets('a non-holder forfeits at ten seconds and the round resumes',
      (tester) async {
    final nearby = NearbyTest(tester);
    final session = nearby.session;
    try {
      await nearby.hostFour();
      session.start();
      await nearby.finishCountdown();
      await tester.pump(const Duration(seconds: 13));
      await nearby.event('endpointDisconnected', 'Bea');
      await tester.pump(const Duration(milliseconds: 9999));
      expect(session.game!.paused, isTrue);
      expect(session.game!.forfeited, isEmpty);

      await tester.pump(const Duration(milliseconds: 1));
      expect(session.game!.paused, isFalse);
      expect(session.game!.round, 1);
      expect(session.game!.holder, 'Ari');
      expect(session.game!.forfeited, ['Bea']);
      expect(session.canPassTo('Bea'), isFalse);
      await nearby.reconnect('Bea', 'late-bea');
      expect(
          nearby.latest('gameReconnectRejected', to: 'late-bea'), isNotEmpty);

      await tester.pump(const Duration(milliseconds: 250));
      await nearby.ack('Cy', nearby.latest('gameRecord'));
      await nearby.ack('Dee', nearby.latest('gameRecord'));
      await tester.pump(const Duration(milliseconds: 4750));
      await nearby.ack('Cy', nearby.latest('gameRecord'));
      expect(session.game!.eliminated, ['Bea', 'Ari']);
    } finally {
      await nearby.close();
    }
  });

  testWidgets('a holder forfeit starts a fresh round', (tester) async {
    final nearby = NearbyTest(tester);
    final session = nearby.session;
    try {
      await nearby.hostFour();
      session.start();
      await nearby.finishCountdown();
      await tester.pump(const Duration(seconds: 3));
      session.pass('Bea');
      await nearby.confirmLatest();

      await nearby.event('endpointDisconnected', 'Bea');
      await tester.pump(const Duration(seconds: 10));
      expect(session.game!.round, 2);
      expect(session.game!.holder, isNull);
      expect(session.game!.forfeited, ['Bea']);
      expect(session.countdown, 3);
      await tester.pump(const Duration(milliseconds: 250));
      final removal = nearby.latest('gameRecord');
      await nearby.ack('Cy', removal);
      await nearby.ack('Dee', removal);
      for (final guest in ['Cy', 'Dee']) {
        await nearby.event('payloadReceived', guest, {
          'type': 'gameStateAck',
          'revision': session.game!.revision,
        });
      }
      await tester.pump(const Duration(seconds: 3));
      expect(session.game!.holder, 'Ari');
    } finally {
      await nearby.close();
    }
  });

  testWidgets('a departed spectator counts until a majority removes them',
      (tester) async {
    final nearby = NearbyTest(tester);
    final session = nearby.session;
    try {
      await nearby.hostFour();
      session.start();
      await nearby.finishCountdown();
      await tester.pump(const Duration(seconds: 3));
      session.pass('Bea');
      await nearby.confirmLatest();
      await tester.pump(const Duration(seconds: 15));
      await nearby.confirmLatest();
      expect(session.game!.eliminated, ['Bea']);

      await nearby.event('endpointDisconnected', 'Bea');
      expect(session.game!.paused, isFalse);
      await tester.pump(const Duration(seconds: 2));
      await nearby.finishCountdown();
      await tester.pump(const Duration(seconds: 3));
      expect(session.game!.holder, 'Ari');

      session.pass('Cy');
      await nearby.ack('Cy', nearby.latest('gameRecord'));
      expect(session.game!.holder, 'Ari');
      await nearby.ack('Dee', nearby.latest('gameRecord'));
      expect(session.game!.holder, 'Cy');

      await tester.pump(const Duration(seconds: 5));
      final removal = nearby.latest('gameRecord');
      expect(removal['members'], ['Ari', 'Cy', 'Dee']);
      await nearby.ack('Cy', removal);
      expect(session.game!.members, isNull);
      await nearby.ack('Dee', removal);
      expect(session.game!.members, ['Ari', 'Cy', 'Dee']);

      await nearby.guestPass('Cy', 'Dee');
      await nearby.ack('Cy', nearby.latest('gameRecord'));
      expect(session.game!.holder, 'Dee');
    } finally {
      await nearby.close();
    }
  });

  testWidgets('a guest reports app backgrounding and return to the Host',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final nearby = NearbyTest(tester, preferences: preferences);
    final session = nearby.session;
    try {
      await session.browse();
      await nearby.event('onEndpointFound', 'Ari');
      await session.join('Ari', 'Bea', '123456');
      await nearby.event('successfulConnection', 'Ari');
      await nearby.event('payloadReceived', 'Ari', {
        'type': 'roster',
        'revision': 3,
        'players': ['Ari', 'Bea', 'Cy'],
        'started': true,
      });
      expect(preferences.getStringList('classicGuest'),
          ['Ari', 'Bea', nearby.latest('join')['reconnectToken']]);
      await tester.pumpWidget(MaterialApp(home: LobbyPage(session: session)));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(nearby.latest('gamePresence')['available'], isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(nearby.latest('gamePresence'), {
        'type': 'gamePresence',
        'sequence': 2,
        'available': true,
      });
    } finally {
      await nearby.close();
    }
  });

  testWidgets('a relaunched guest rediscovers the game and restores its state',
      (tester) async {
    const lobbyId = '12345678901234567890123456789012';
    SharedPreferences.setMockInitialValues({
      'classicGuest': [lobbyId, 'Bea', 'return-token'],
    });
    final preferences = await SharedPreferences.getInstance();
    final nearby = NearbyTest(tester, preferences: preferences);
    final session = nearby.session;
    try {
      await session.restoreGame();
      expect(session.reconnecting, isTrue);
      await nearby.event('onEndpointFound', 'different-host-id', null,
          'HP:00000000000000000000000000000000|Ari');
      await nearby.event(
          'onEndpointFound', 'new-endpoint', null, 'HP:$lobbyId|Ari');
      await nearby.event('successfulConnection', 'new-endpoint');
      expect(
          nearby.latest('gameReconnect', to: 'new-endpoint')['reconnectToken'],
          'return-token');
      await nearby.event('payloadReceived', 'new-endpoint', {
        'type': 'gameRejoined',
        'roster': {
          'revision': 3,
          'players': ['Ari', 'Bea', 'Cy'],
          'started': true,
        },
        'countdownMicros': 1400000,
        'state': {
          'type': 'gameState',
          'revision': 4,
          'round': 1,
          'phase': 'countdown',
          'eliminated': <String>[],
        },
      });
      expect(session.reconnecting, isFalse);
      expect(session.localPlayer, 'Bea');
      expect(session.countdown, 2);
      await tester.pump(const Duration(milliseconds: 1399));
      expect(session.countdown, 1);
      await tester.pump(const Duration(milliseconds: 1));
      expect(nearby.latest('gameStateAck', to: 'new-endpoint')['revision'], 4);
      await nearby.event('payloadReceived', 'new-endpoint', {
        'type': 'gameState',
        'revision': 5,
        'round': 1,
        'phase': 'holding',
        'eliminated': <String>[],
        'holder': 'Bea',
      });
      expect(session.canPassTo('Cy'), isTrue);
    } finally {
      await nearby.close();
    }
    expect(preferences.getStringList('classicGuest'), isNull);
  });

  testWidgets('a pass validated before expiry eliminates its recipient',
      (tester) async {
    final nearby = NearbyTest(tester);
    final session = nearby.session;
    try {
      await nearby.hostFour();
      await tester.pumpWidget(MaterialApp(home: LobbyPage(session: session)));
      session.start();
      await tester.pump();
      expect(find.text('3'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('2'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Waiting for players…'), findsOneWidget);
      await nearby.finishCountdown();
      expect(find.text('You have the bomb!'), findsOneWidget);
      expect(nearby.latest('gameState')['holder'], 'Ari');
      expect(
          nearby.latest('gameState').keys,
          unorderedEquals([
            'type',
            'revision',
            'round',
            'phase',
            'eliminated',
            'holder',
            'remainingMicros',
            'checkpoint',
          ]));

      await tester.pump(const Duration(milliseconds: 14999));
      await tester.tap(find.widgetWithText(FilledButton, 'Bea'));
      await tester.pump();
      expect(find.text('Passing…'), findsOneWidget);
      expect(nearby.latest('gameState')['holder'], 'Ari');
      final pass = nearby.latest('gameRecord');
      expect(pass['holder'], 'Bea');

      await nearby.ack('Bea', pass);
      await nearby.ack('Bea', pass);
      await tester.pump(const Duration(milliseconds: 2));
      expect(find.text('Passing…'), findsOneWidget);
      expect(nearby.latest('gameRecord')['revision'], pass['revision']);

      await nearby.ack('Cy', pass);
      expect(nearby.latest('gameState')['holder'], 'Bea');
      final explosion = nearby.latest('gameRecord');
      expect(explosion['eliminated'], ['Bea']);
      expect(find.text('Bea was eliminated.'), findsNothing);
      await nearby.ack('Cy', explosion);
      await nearby.ack('Dee', explosion);
      expect(find.text('Bea was eliminated.'), findsOneWidget);
    } finally {
      await nearby.close();
    }
  });
  testWidgets('pass-back waits one second with four active players', (
    tester,
  ) async {
    final nearby = NearbyTest(tester);
    final session = nearby.session;
    try {
      await nearby.hostFour();
      session.start();
      await nearby.finishCountdown();
      await tester.pump(const Duration(seconds: 3));
      session.pass('Bea');
      await nearby.confirmLatest();
      expect(session.game!.holder, 'Bea');

      // Other recipients are immediately available to the guest holder.
      await nearby.guestPass('Bea', 'Ari');
      expect(nearby.latest('gamePassRejected', to: 'Bea')['requestId'], 1);
      final beaRevision = session.game!.revision;
      await nearby.guestPass('Bea', 'Cy', requestId: 2);
      expect(nearby.latest('gameRecord')['holder'], 'Cy');
      await nearby.confirmLatest();
      expect(session.game!.holder, 'Cy');
      nearby.sent.clear();
      await nearby.guestPass('Bea', 'Cy', requestId: 2, revision: beaRevision);
      expect(nearby.latest('gameState', to: 'Bea')['holder'], 'Cy');
      expect(
        nearby.sent.where((entry) => entry.$2['type'] == 'gamePassRejected'),
        isEmpty,
      );

      await tester.pump(const Duration(milliseconds: 999));
      await nearby.guestPass('Cy', 'Bea');
      expect(nearby.latest('gamePassRejected', to: 'Cy')['requestId'], 1);
      await tester.pump(const Duration(milliseconds: 1));
      await nearby.guestPass('Cy', 'Bea', requestId: 2);
      await nearby.confirmLatest();
      expect(session.game!.holder, 'Bea');
    } finally {
      await nearby.close();
    }
  });

  testWidgets(
      'four players play three rounds and every phone receives the winner', (
    tester,
  ) async {
    final nearby = NearbyTest(tester);
    final session = nearby.session;
    try {
      await nearby.hostFour();
      session.start();
      await nearby.event('successfulConnection', 'Eli');
      await nearby.event('payloadReceived', 'Eli', {
        'type': 'join',
        'nickname': 'Eli',
        'code': session.code!,
      });
      expect(nearby.latest('rejected', to: 'Eli')['reason'],
          'The game has started.');
      expect(session.snapshot!.players, ['Ari', 'Bea', 'Cy', 'Dee']);

      await nearby.finishCountdown();
      await tester.pump(const Duration(seconds: 18));
      await nearby.confirmLatest();
      expect(session.game!.eliminated, ['Ari']);
      expect(session.game!.round, 1);

      await tester.pump(const Duration(seconds: 2));
      await nearby.finishCountdown();
      await tester.pump(const Duration(seconds: 3));
      expect(session.game!.round, 2);
      await nearby.guestPass('Bea', 'Cy');
      await nearby.confirmLatest();
      await nearby.guestPass('Cy', 'Bea');
      await nearby.confirmLatest();
      expect(session.game!.holder, 'Bea');
      await tester.pump(const Duration(seconds: 15));
      await nearby.confirmLatest();
      expect(session.game!.eliminated, ['Ari', 'Bea']);

      await tester.pump(const Duration(seconds: 2));
      await nearby.finishCountdown();
      await tester.pump(const Duration(seconds: 18));
      expect(session.game!.round, 3);
      expect(session.game!.winner, isNull);
      await nearby.confirmLatest();
      expect(session.game!.winner, 'Dee');
      for (final guest in ['Bea', 'Cy', 'Dee']) {
        final finalState = nearby.latest('gameState', to: guest);
        expect(finalState['winner'], 'Dee');
        expect(finalState['eliminated'], ['Ari', 'Bea', 'Cy']);
        expect(finalState['round'], 3);
      }
      await tester.pump(const Duration(seconds: 3));
      expect(session.game, isNull);
      expect(session.snapshot!.started, isFalse);
    } finally {
      await nearby.close();
    }
  });

  testWidgets('a player’s phone records a pass before showing the new holder', (
    tester,
  ) async {
    final nearby = NearbyTest(tester);
    final session = nearby.session;
    try {
      await session.browse();
      await nearby.event('onEndpointFound', 'Ari');
      await session.join('Ari', ' Bea ', '123456');
      await nearby.event('successfulConnection', 'Ari');
      await nearby.event('payloadReceived', 'Ari', {
        'type': 'roster',
        'revision': 3,
        'players': ['Ari', 'Bea', 'Cy'],
        'started': true,
      });
      await tester.pumpWidget(MaterialApp(home: LobbyPage(session: session)));

      const countdown = <String, Object>{
        'type': 'gameState',
        'revision': 1,
        'round': 1,
        'phase': 'countdown',
        'eliminated': <String>[],
      };
      await nearby.event('payloadReceived', 'Ari', countdown);
      expect(find.text('3'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await nearby.event('payloadReceived', 'Ari', countdown);
      expect(find.text('2'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('1'), findsOneWidget);
      expect(
        nearby.sent.where((entry) => entry.$2['type'] == 'gameStateAck'),
        isEmpty,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(nearby.latest('gameStateAck', to: 'Ari')['revision'], 1);

      const holding = <String, Object>{
        'type': 'gameState',
        'revision': 2,
        'round': 1,
        'phase': 'holding',
        'eliminated': <String>[],
        'holder': 'Bea',
      };
      await nearby.event('payloadReceived', 'Ari', holding);
      await tester.tap(find.widgetWithText(FilledButton, 'Cy'));
      await tester.pump();
      expect(find.text('Passing…'), findsOneWidget);
      expect(nearby.latest('gamePass', to: 'Ari')['recipient'], 'Cy');
      final transfer = {
        ...holding,
        'type': 'gameRecord',
        'revision': 3,
        'holder': 'Cy',
        'previousSender': 'Bea',
      };
      await nearby.event('payloadReceived', 'Ari', transfer);
      expect(nearby.latest('gameRecordAck', to: 'Ari')['revision'], 3);
      expect(find.text('You have the bomb!'), findsOneWidget);
      expect(find.text('Passing…'), findsOneWidget);

      await nearby.event('payloadReceived', 'Ari', {
        ...transfer,
        'type': 'gameState',
      });
      expect(find.text('Cy has the bomb!'), findsOneWidget);
      expect(find.text('Passing…'), findsNothing);
      await nearby.event('payloadReceived', 'Ari', holding);
      expect(find.text('Cy has the bomb!'), findsOneWidget);
    } finally {
      await nearby.close();
    }
  });
}

class NearbyTest {
  NearbyTest(this.tester, {SharedPreferences? preferences}) {
    final clock = tester.binding.clock;
    final started = clock.now();
    session = LobbySession(
      gameRandom: ZeroRandom(),
      gameTime: () => clock.now().difference(started),
      preferences: preferences,
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'sendData') {
        final args = call.arguments;
        final body = jsonDecode(utf8.decode(args['data'] as Uint8List))
            as Map<String, dynamic>;
        final endpoint = args['endpointId'] as String;
        sent.add((endpoint, body));
        if (body['type'] == 'gameClock') {
          await _deliver('payloadReceived', endpoint, {
            'type': 'gameClockAck',
            'checkpoint': body['checkpoint'] as int,
          });
        }
      }
      return null;
    });
  }

  static const channel = MethodChannel('nearby_cross');
  static const codec = StandardMethodCodec();
  final WidgetTester tester;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final sent = <(String, Map<String, dynamic>)>[];
  late final LobbySession session;

  Map<String, dynamic> latest(String type, {String? to}) => sent
      .lastWhere(
        (entry) => entry.$2['type'] == type && (to == null || entry.$1 == to),
      )
      .$2;

  Future<void> event(String name, String id,
      [Map<String, Object>? payload, String? advertisement]) async {
    await _deliver(name, id, payload, advertisement);
    await tester.pump();
  }

  Future<void> _deliver(String name, String id,
      [Map<String, Object>? payload, String? advertisement]) async {
    await messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(MethodCall(name, {
        'endpointId': Uint8List.fromList(utf8.encode(id)),
        if (name == 'onEndpointFound')
          'endpointName': Uint8List.fromList(utf8.encode(advertisement ?? id)),
        if (payload != null)
          'message': Uint8List.fromList(utf8.encode(jsonEncode(payload))),
      })),
      null,
    );
  }

  Future<void> hostFour(
      {List<String> guests = const ['Bea', 'Cy', 'Dee']}) async {
    await session.host('Ari');
    for (final name in guests) {
      await event('successfulConnection', name);
      await event('payloadReceived', name, {
        'type': 'join',
        'nickname': name,
        'code': session.code!,
        'reconnectToken': 'token-$name',
      });
    }
  }

  Future<void> reconnect(String player, String endpoint,
      {bool available = true, int sequence = 0}) async {
    await event('successfulConnection', endpoint);
    await event('payloadReceived', endpoint, {
      'type': 'gameReconnect',
      'reconnectToken': 'token-$player',
      'available': available,
      'sequence': sequence,
    });
  }

  Future<void> ack(String from, Map<String, dynamic> record) =>
      event('payloadReceived', from, {
        'type': 'gameRecordAck',
        'revision': record['revision'] as int,
      });

  Future<void> confirmLatest() async {
    final record = latest('gameRecord');
    await ack('Bea', record);
    await ack('Cy', record);
  }

  Future<void> finishCountdown() async {
    final revision = session.game!.revision;
    for (final player in ['Bea', 'Cy', 'Dee']) {
      await event('payloadReceived', player, {
        'type': 'gameStateAck',
        'revision': revision,
      });
    }
  }

  Future<void> guestPass(
    String from,
    String to, {
    int requestId = 1,
    int? revision,
  }) =>
      event('payloadReceived', from, {
        'type': 'gamePass',
        'revision': revision ?? session.game!.revision,
        'recipient': to,
        'requestId': requestId,
      });

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await session.leave();
    session.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  }
}

class ZeroRandom implements Random {
  @override
  int nextInt(int max) => 0;

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}
