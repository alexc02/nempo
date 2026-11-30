# Nempo

Nempo is a same-room hot potato party game for mixed groups of iPhone and Android players. Players discover and join a local game entirely inside the app, with no accounts, internet connection, existing Wi-Fi network, or manually configured hotspot.

## Lobby

- A lobby supports 3–8 players. Each player enters a nickname that is unique within the lobby.
- One player creates the lobby and becomes its first Host. Friends find it in the nearby lobby list and enter the short code shown on the Host's phone.
- The Host chooses Classic or Question Challenge. Everyone can see the selected mode before the Host starts the game. The roster is fixed once the game starts.
- After a winner is announced, connected players return to the same lobby. Friends can join, eliminated players can play again, and the current Host can change modes or start another game.

## Rounds and passing

- Each round starts with a visible three-second countdown on all phones. The bomb then appears on a randomly selected player who is still in the game.
- Each round has a random hidden timer between 15 and 60 seconds. Passing the bomb does not reset the timer.
- The holder passes by tapping another active player's name. The sender sees **Passing…** immediately, and the bomb moves when the Host confirms the pass.
- With four or more players still in, the holder must wait one second from receiving the bomb before passing it back to the person who sent it. Other recipients have no extra delay. With three or fewer players still in, the pass-back delay is lifted.
- A pass the Host validates before expiry is ordered before the explosion, even if it is confirmed after expiry. The explosion eliminates whoever holds the bomb after all preceding confirmed passes. The remaining players start a new round until one player remains and wins. A four-player game without forfeits has three rounds.
- The first release uses tap-to-pass. Directional swipes and left-only passing are outside its scope.

## Game modes and languages

- **Classic** lets the holder pass as soon as the passing rules allow.
- **Question Challenge** presents a fresh question each time a player receives the bomb. The holder must answer correctly before passing. Each question has four options and is answered with one tap. A wrong answer immediately presents a different question. The hidden timer keeps running at its normal pace with no additional time deduction.
- Questions are short general-knowledge questions at one difficulty level. English and Romanian question banks ship with the app and are updated through app releases.
- Each player chooses English or Romanian for the interface and questions independently of the other players in the lobby.

## Sound, haptics, and screen feedback

- Every phone shows who holds the bomb. Only the holder's phone plays the ticking and haptics, which intensify as the timer approaches expiry.
- Every phone shows who was eliminated. The holder's phone plays the explosion sound and strong haptic feedback.
- Players can disable sound and vibration independently. Visual feedback remains available.
- The app keeps the screen awake while a game is open, including between rounds.

## Disconnects and Host handoff

- If an active player's phone disconnects, locks, or leaves the app, the game pauses and the timer freezes for up to 10 seconds. If the player returns in time, play resumes with the same holder.
- If the player fails to return, they forfeit. If they held the bomb and at least two players remain, start a fresh round. If another player held it, resume the current round. Whenever only one player remains, that player wins.
- Every phone keeps a copy of the confirmed game state. If the Host disconnects, the earliest available successor in lobby join order who has the latest confirmed state takes over. Connected phones belonging to eliminated players remain eligible. The previous Host returns to their prior player status if they reconnect in time, and the successor stays Host.
- Resuming after a Host disconnect requires more than half of the last confirmed group. If a majority cannot communicate within 10 seconds, the game ends without a winner and players can start a new lobby. A majority can confirm an expired phone's removal from the group used for future handoffs.
- A majority must record a pass or an explosion before it is announced as final. The new Host preserves passes that reached a majority. If a pending pass is determined to have fallen short, the sender keeps the bomb and can try again.
- The Host sends a timer checkpoint once per second and with each confirmed pass. After a handoff, the new Host restores the latest confirmed timer checkpoint unless the explosion is already confirmed. In Question Challenge, the new Host also restores the current question and any confirmed correct answer that unlocked passing.

See [Host succession](docs/adr/0001-host-succession.md) for the architecture decision and [the glossary](GLOSSARY.md) for game terminology.

## Prototype and verification

Build the first prototype in Flutter and Dart. Cover lobby discovery and joining, Classic bomb passing, and Host handoff. Use Google Nearby Connections in Cluster mode, trying `nearby_cross` first and using a small native bridge if needed. Add Question Challenge after the three-phone playtest. See [the offline prototype decision](docs/adr/0002-prototype-offline-connectivity.md).

- **Unit and integration tests** cover the game rules and message handling, including an eight-player lobby, passes near expiry, and state recovery during Host handoff.
- **Real-life playtests** check offline discovery, pass responsiveness, and Host handoff with three physical phones, including at least one iPhone and one Android phone. Test without internet or a shared Wi-Fi network, with each platform hosting first in separate runs.
