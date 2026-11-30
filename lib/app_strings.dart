import 'lobby.dart';
import 'questions.dart';

const appName = 'Nempo';

class AppStrings {
  const AppStrings(this.language);

  final PlayerLanguage language;

  String call(String english) => language == PlayerLanguage.romanian
      ? _romanian[english] ?? english
      : english;

  String mode(GameMode mode) => switch (mode) {
        GameMode.classic => call('Classic'),
        GameMode.questionChallenge => call('Question Challenge'),
      };

  String joinHost(String host) =>
      call('Join {host}').replaceFirst('{host}', host);
  String waitingFor(String players) => call('Waiting for {players} to return…')
      .replaceFirst('{players}', players);
  String hasBomb(String player) =>
      call('{player} has the bomb!').replaceFirst('{player}', player);
  String wins(String player) =>
      call('{player} wins!').replaceFirst('{player}', player);
  String eliminated(String player, {required bool forfeited}) =>
      call(forfeited ? '{player} forfeited.' : '{player} was eliminated.')
          .replaceFirst('{player}', player);
}

const _romanian = {
  'Settings': 'Setări',
  'Language': 'Limbă',
  'Sound': 'Sunet',
  'Vibration': 'Vibrații',
  'Done': 'Gata',
  'Join {host}': 'Intră în lobby-ul lui {host}',
  'Nickname': 'Poreclă',
  'Enter a nickname.': 'Introdu o poreclă.',
  'Lobby code': 'Codul lobby-ului',
  'Enter the six-digit code.': 'Introdu codul din șase cifre.',
  'Cancel': 'Anulează',
  'Join': 'Intră',
  'Create lobby': 'Creează un lobby',
  'Find nearby lobbies': 'Caută lobby-uri în apropiere',
  'Game ended without a winner.': 'Jocul s-a încheiat fără câștigător.',
  'Start a new lobby': 'Creează un lobby nou',
  'Waiting for the group to reconnect…': 'Așteptăm reconectarea grupului…',
  'Reconnecting to the Host…': 'Se restabilește conexiunea cu gazda…',
  'Players': 'Jucători',
  'Host': 'Gazdă',
  'Game mode': 'Mod de joc',
  'Classic': 'Clasic',
  'Question Challenge': 'Provocare cu întrebări',
  'Waiting for the Host to start the round…':
      'Așteptăm ca gazda să înceapă runda…',
  'Three players are needed to start.':
      'Sunt necesari trei jucători pentru a începe.',
  'Waiting for players to receive the mode…':
      'Așteptăm ca jucătorii să primească modul de joc…',
  'Start game': 'Începe jocul',
  'Joining the lobby…': 'Se intră în lobby…',
  'Looking for nearby lobbies…': 'Se caută lobby-uri în apropiere…',
  'Nearby lobbies': 'Lobby-uri în apropiere',
  'Leave game': 'Ieși din joc',
  'Back': 'Înapoi',
  'Leave lobby': 'Ieși din lobby',
  'You have the bomb!': 'Ai bomba!',
  '{player} has the bomb!': '{player} are bomba!',
  'Waiting for {players} to return…': 'Așteptăm să revină {players}…',
  'Waiting for players…': 'Așteptăm jucătorii…',
  'Round': 'Runda',
  'Round {round} over': 'Runda {round} s-a încheiat',
  '{player} wins!': '{player} câștigă!',
  '{player} forfeited.': '{player} a abandonat.',
  '{player} was eliminated.': '{player} a fost eliminat din joc.',
  'Passing…': 'Se pasează…',
  'Pass to': 'Pasează către',
  'Checking answer…': 'Se verifică răspunsul…',
  'Correct!': 'Corect!',
  'Could not connect to the Host.': 'Conexiunea cu gazda nu a reușit.',
  'Enter a nickname of 1–24 characters.':
      'Introdu o poreclă de 1–24 de caractere.',
  'Nearby could not start. Check Bluetooth, Wi-Fi, and permissions.':
      'Conexiunile de proximitate nu au pornit. Verifică Bluetooth, Wi-Fi și permisiunile.',
  'That lobby is no longer available.': 'Acest lobby nu mai este disponibil.',
  'The Host did not respond.': 'Gazda nu a răspuns.',
  'Could not send the join request.':
      'Cererea de intrare nu a putut fi trimisă.',
  'Disconnected from the Host.': 'Conexiunea cu gazda s-a întrerupt.',
  'The game has started.': 'Jocul a început.',
  'The Host declined the request.': 'Gazda a refuzat cererea.',
  'Could not find the Host.': 'Gazda nu a fost găsită.',
  'The reconnect window expired.': 'Timpul pentru reconectare a expirat.',
  'Nearby could not stop cleanly. Restart the app if needed.':
      'Conexiunile de proximitate nu s-au oprit corect. Repornește aplicația dacă este necesar.',
  'Incorrect lobby code.': 'Codul lobby-ului este incorect.',
  'This lobby is full.': 'Acest lobby este plin.',
  'That nickname is taken.': 'Această poreclă este deja folosită.',
};
