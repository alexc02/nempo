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
  String hasIt(String player) =>
      call('{player} has it').replaceFirst('{player}', player);
  String passedBy(String player) =>
      call('From {player}').replaceFirst('{player}', player);
  String roundStatus(int round, int left) =>
      call('Round {round} · {count} left')
          .replaceFirst('{round}', '$round')
          .replaceFirst('{count}', '$left');
  String hostsGame(String host) =>
      call("{host}'s game").replaceFirst('{host}', host);
  String codeOnScreen(String host) =>
      call("Code on {host}'s screen").replaceFirst('{host}', host);
  String waitingForHost(String host) =>
      call('Waiting for {host} to start').replaceFirst('{host}', host);
  String findHint(String host) =>
      call('Friends tap Find nearby lobbies, pick {host}, and enter it.')
          .replaceFirst('{host}', host);
  String openSeats(int count) =>
      call('Open seats: {count}').replaceFirst('{count}', '$count');
  String stillIn(int count) =>
      call('{count} still in').replaceFirst('{count}', '$count');
  String gameOver(int rounds) =>
      call('Game over · {count} rounds').replaceFirst('{count}', '$rounds');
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
  'YOU HAVE IT': 'AI BOMBA',
  'Get rid of it!': 'Scapă de ea!',
  'From {player}': 'De la {player}',
  'Tap a player to pass': 'Atinge un jucător ca să pasezi',
  'Answer correctly to unlock passing': 'Răspunde corect ca să poți pasa',
  '{player} has it': '{player} are bomba',
  'Stay sharp — you could be next.': 'Fii pe fază — poate urmezi tu.',
  "You're safe": 'Ești în siguranță',
  'Spectating': 'Spectator',
  'Round {round} · {count} left': 'Runda {round} · {count} în joc',
  'you': 'tu',
  'Leave game?': 'Ieși din joc?',
  "Pass the bomb. Don't be holding it.":
      'Pasează bomba. Nu o ține tu când explodează.',
  'No Wi‑Fi needed': 'Fără Wi‑Fi',
  'No accounts': 'Fără conturi',
  '3–8 phones': '3–8 telefoane',
  'How to play': 'Cum se joacă',
  'New here? Learn the rules in 20 seconds.':
      'Ești nou? Află regulile în 20 de secunde.',
  'Three rules. One loser per round.':
      'Trei reguli. Un singur pierzător pe rundă.',
  '1 · Someone gets the bomb': '1 · Cineva primește bomba',
  'Their screen turns orange and starts ticking.':
      'Ecranul devine portocaliu și începe să ticăie.',
  '2 · Tap a name to pass it': '2 · Atinge un nume ca să o pasezi',
  "Pass to anyone still in. With four or more players, you can't pass straight back for 1 second.":
      'Pasează oricui e încă în joc. Cu patru sau mai mulți jucători, nu o poți da înapoi timp de o secundă.',
  '3 · The fuse is secret': '3 · Fitilul e secret',
  'It blows between 15 and 60 seconds. Whoever holds it is out.':
      'Explodează între 15 și 60 de secunde. Cine o ține iese din joc.',
  'Answer a quick question correctly before you can pass.':
      'Răspunde corect la o întrebare scurtă înainte să poți pasa.',
  'Last one standing wins.': 'Ultimul rămas în joc câștigă.',
  'Got it': 'Am înțeles',
  'Scanning with Bluetooth — keep phones close':
      'Căutăm prin Bluetooth — ține telefoanele aproape',
  'Ask the Host to tap Create lobby nearby.':
      'Roagă gazda să creeze un lobby în apropiere.',
  "{host}'s game": 'Jocul lui {host}',
  "Code on {host}'s screen": 'Codul de pe ecranul lui {host}',
  'You join as soon as the sixth digit is in.':
      'Intri imediat ce introduci a șasea cifră.',
  'Delete digit': 'Șterge cifra',
  'Show friends this code': 'Arată codul prietenilor',
  'Friends tap Find nearby lobbies, pick {host}, and enter it.':
      'Prietenii aleg Caută lobby-uri în apropiere, apoi {host}, și introduc codul.',
  'Waiting for {host} to start': 'Așteptăm ca {host} să înceapă',
  'Open seats: {count}': 'Locuri libere: {count}',
  'Pure speed. Pass the moment you can.':
      'Viteză pură. Pasezi imediat ce poți.',
  'Answer right before you can pass.': 'Răspunzi corect, apoi pasezi.',
  'Get ready…': 'Pregătiți-vă…',
  'The bomb lands on someone at random.':
      'Bomba ajunge la cineva la întâmplare.',
  '{count} still in': 'Încă {count} în joc',
  'Paused': 'Pauză',
  'The fuse is frozen, so nobody loses time.':
      'Fitilul e înghețat, nimeni nu pierde timp.',
  'Play resumes right where it stopped.':
      'Jocul continuă exact de unde a rămas.',
  "You're out.": 'Ai ieșit din joc.',
  'It went off in your hands.': 'A explodat în mâinile tale.',
  'Your phone keeps following the game.':
      'Telefonul tău urmărește în continuare jocul.',
  'Next round starts in a moment.': 'Runda următoare începe imediat.',
  'Game over · {count} rounds': 'Joc încheiat · {count} runde',
  'Back to the lobby in a moment…': 'Revenim în lobby imediat…',
  'forfeited': 'a abandonat',
  'Pass it': 'Pasează!',
  'Answer first': 'Răspunde întâi',
  'Has the bomb': 'Are bomba',
  'Out': 'Eliminat',
  'Same room. 3–8 phones. No Wi‑Fi. Pass the bomb before it blows.':
      'Aceeași cameră. 3–8 telefoane. Fără Wi‑Fi. Pasează bomba înainte să explodeze.',
  'Start a room for the group': 'Pornește un joc pentru grup',
  'Create': 'Creează',
};
