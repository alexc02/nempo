import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hot_potato/lobby_session.dart';

void main() {
  testWidgets('the Host sends the same ordered roster to eight players',
      (tester) async {
    const channel = MethodChannel('nearby_cross');
    const codec = StandardMethodCodec();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final messages = <String, Map<String, dynamic>>{};
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'sendData') {
        final id = call.arguments['endpointId'] as String;
        final bytes = call.arguments['data'] as Uint8List;
        final message = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        if (message['type'] == 'roster' || message['type'] == 'rejected') {
          messages[id] = message;
        }
      }
      return null;
    });

    Future<void> event(String name, String id,
        [Map<String, Object>? payload]) async {
      await messenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(MethodCall(name, {
          'endpointId': Uint8List.fromList(utf8.encode(id)),
          if (payload != null)
            'message': Uint8List.fromList(utf8.encode(jsonEncode(payload))),
        })),
        null,
      );
      await tester.pump();
    }

    final session = LobbySession();
    try {
      await session.host('Ari');
      expect(session.canStart, isFalse);
      const guests = ['Bea', 'Cy', 'Dee', 'Eli', 'Fran', 'Gia', 'Hale'];
      for (final name in guests) {
        await event('successfulConnection', name);
        await event('payloadReceived', name, {
          'type': 'join',
          'nickname': name,
          'code': session.code!,
        });
      }
      final ordered = ['Ari', ...guests];
      expect(session.canStart, isTrue);
      expect(session.snapshot!.players, ordered);
      for (final name in guests) {
        expect(messages[name]!['players'], ordered);
      }

      await event('successfulConnection', 'Ira');
      await event('payloadReceived', 'Ira', {
        'type': 'join',
        'nickname': 'Ira',
        'code': session.code!,
      });
      expect(messages['Ira'], {
        'type': 'rejected',
        'reason': 'This lobby is full.',
      });
      expect(session.snapshot!.players, ordered);

      session.start();
      await tester.pump();
      final revision = session.snapshot!.revision;
      for (final name in guests.skip(1)) {
        await event('payloadReceived', name, {
          'type': 'rosterAck',
          'revision': revision,
        });
      }
      messages.clear();
      await tester.pump(const Duration(seconds: 2));
      expect(messages.keys, ['Bea']);
      expect(messages['Bea']!['started'], isTrue);
    } finally {
      await session.leave();
      session.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    }
  });
}
