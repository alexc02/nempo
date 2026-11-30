# Hot Potato

A local party game in which players pass a bomb with a hidden countdown.

## Language

**Lobby**

The group of players assembled before a game starts. The host starts the game once at least three players have joined.

**Host**

The player whose phone decides which passes count, when the bomb explodes, and who wins. The lobby creator is the first Host.

**Host succession order**

The order in which players joined the lobby. If the Host disconnects, the earliest available successor with the latest confirmed game state takes over. Eliminated players remain eligible while their phones are connected.

**Game**

The full contest, made up of rounds that continue until one player remains and wins.

**Round**

A single bomb countdown that ends when the bomb explodes or its holder forfeits. An explosion eliminates the holder for the rest of the game.

**Forfeit**

Removal from the game when an active player fails to reconnect within the 10-second reconnect window. If the forfeiting player holds the bomb, the remaining players start a fresh round unless only the winner remains.

**Classic**

A game mode in which the bomb holder can pass without answering a question.

**Question Challenge**

A game mode in which a player must answer a fresh question correctly each time they receive the bomb before they can pass it. A wrong answer immediately brings up a different question, and the hidden countdown continues at its normal pace.
