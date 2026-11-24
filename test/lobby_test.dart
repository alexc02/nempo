import 'package:flutter_test/flutter_test.dart';
import 'package:hot_potato/lobby.dart';

void main() {
  test('a successor keeps lobby join order when reopening the lobby', () {
    final lobby = Lobby.takeOver(
      'Bea',
      LobbySnapshot(3, ['Ari', 'Bea', 'Cy', 'Dee'], true),
      {'Ari': 'a', 'Cy': 'c', 'Dee': 'd'},
      code: '123456',
    );

    lobby.reopen({'a', 'c'});
    expect(lobby.join('e', '123456', 'Eli'), isNull);
    expect(lobby.start(), isTrue);
    final snapshot = LobbySnapshot.fromJson(lobby.snapshot.toJson())!;
    expect(snapshot.host, 'Bea');
    expect(snapshot.players, ['Ari', 'Bea', 'Cy', 'Eli']);
  });

  late Lobby lobby;

  setUp(() => lobby = Lobby.create('Ari', code: '012345'));

  test('a join requires the code and a unique nickname', () {
    expect(lobby.join('ada', '123456', 'Ada'), 'Incorrect lobby code.');
    expect(lobby.join('ada', '012345', ' ari '), 'That nickname is taken.');
    expect(lobby.join('ada', '012345', '   '), isNotNull);
    expect(lobby.join('ada', '012345', ' Ada '), isNull);
    expect(lobby.snapshot.players, ['Ari', 'Ada']);
  });

  test('the Host can start with three players including the Host', () {
    lobby.join('bea', lobby.code, 'Bea');
    expect(lobby.start(), isFalse);
    lobby.join('cy', lobby.code, 'Cy');
    expect(lobby.start(), isTrue);
    expect(lobby.snapshot.started, isTrue);
    expect(lobby.join('dee', lobby.code, 'Dee'), 'The game has started.');
    lobby.leave('cy');
    expect(lobby.snapshot.players, ['Ari', 'Bea', 'Cy']);
  });

  test('eight players fit in join order and the ninth is rejected', () {
    const guests = ['Bea', 'Cy', 'Dee', 'Eli', 'Fran', 'Gia', 'Hale'];
    for (final guest in guests) {
      expect(lobby.join(guest, lobby.code, guest), isNull);
    }
    expect(lobby.join('ninth', lobby.code, 'Ira'), 'This lobby is full.');
    expect(lobby.snapshot.players, ['Ari', ...guests]);
  });

  test('a departing guest frees their nickname and place in the lobby', () {
    lobby.join('bea', lobby.code, 'Bea');
    lobby.join('cy', lobby.code, 'Cy');
    lobby.leave('bea');
    expect(lobby.join('bea-again', lobby.code, 'Bea'), isNull);
    expect(lobby.snapshot.players, ['Ari', 'Cy', 'Bea']);
  });
}
