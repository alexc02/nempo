import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hot_potato/lobby_session.dart';
import 'package:hot_potato/main.dart';

void main() {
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
      await tester.pump(const Duration(seconds: 30));
      expect(session.game!.round, 3);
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
  NearbyTest(this.tester) {
    final clock = tester.binding.clock;
    final started = clock.now();
    session = LobbySession(
      gameRandom: ZeroRandom(),
      gameTime: () => clock.now().difference(started),
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'sendData') {
        final args = call.arguments;
        final body = jsonDecode(utf8.decode(args['data'] as Uint8List))
            as Map<String, dynamic>;
        sent.add((args['endpointId'] as String, body));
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
      [Map<String, Object>? payload]) async {
    await messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(MethodCall(name, {
        'endpointId': Uint8List.fromList(utf8.encode(id)),
        if (name == 'onEndpointFound')
          'endpointName': Uint8List.fromList(utf8.encode(id)),
        if (payload != null)
          'message': Uint8List.fromList(utf8.encode(jsonEncode(payload))),
      })),
      null,
    );
    await tester.pump();
  }

  Future<void> hostFour() async {
    await session.host('Ari');
    for (final name in ['Bea', 'Cy', 'Dee']) {
      await event('successfulConnection', name);
      await event('payloadReceived', name, {
        'type': 'join',
        'nickname': name,
        'code': session.code!,
      });
    }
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
