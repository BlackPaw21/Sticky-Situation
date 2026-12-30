![Sticky Situation: three nukes on the horizon](docs/banner.png)

# Sticky Situation

**Sticky bombs for GTA VI story mode, from harmless to a hydrogen bomb.**

One small script adds a menu that decides how hard your sticky bombs hit. The lowest level is made for doors and safes and hurts nobody.
The highest one is a nuke with a white flash, a boiling fireball, a mushroom cloud 5 kilometres high and a shock wave. You set it off
by remote, from anywhere on the map, and bombs on one heap add up.

> **Warning: bright flashes.** The nuke turns the whole screen white. Several bombs go off one second after the other, so the screen can
> flash up to six times in a row. Do not use the level "Nuke" if flashing light can harm you or somebody who is watching.

> **Warning: it stays in your save.** A nuke makes your character **Irredeemable**, the lowest level of the Criminal Profile, however good the
> profile was. The game saves that and does not undo it by itself. There is no switch for it. Copy your save before you use the level "Nuke".

| Three at noon | Three at night |
|---|---|
| ![Three nukes at noon](docs/three-noon.jpg) | ![Three nukes at night](docs/three-night.jpg) |
| **The fireball** | **The cloud a minute later** |
| ![A boiling fireball over the sea](docs/fireball.jpg) | ![A white mushroom cloud](docs/cloud.jpg) |
| **From a street, 8 kilometres away** | **One bomb, and three on one heap** |
| ![A glowing cloud behind the houses of a street](docs/street.jpg) | ![The cloud of one bomb next to the larger one of three](docs/stacked.jpg) |

## The levels

| Level | What it does |
|---|---|
| **Harmless** | Made for doors and safes. It keeps its full force against them, takes 1 of 200 health at most, and people farther than 30 metres do not notice it. Put it right on the door, because it reaches only half as far |
| **Small** | Less than half of the usual damage |
| **Normal** | The game's own sticky bomb. The script changes nothing |
| **Big** | A real ball of fire. Stronger than the game's own, and it reaches 9 metres instead of 3 |
| **Huge** | A ball of fire as high as a house, with black smoke. Reaches 24 metres and kills almost everybody within. A wall protects you |
| **Nuke** | See below |

### The bomb shows its level

![A planted bomb on each of the six levels, close by day and from 12 metres away at night](docs/colors.jpg)

A bomb that sticks to something flashes in the color of its level: Harmless blue, Small green, Big yellow, Huge orange, Nuke red. On Normal it looks as
the game made it. Its lamp blinks in the same color, and the higher the level, the brighter it is and the farther it shines: 2 metres on Harmless, 16 on Nuke.
If you choose another level, the bombs you have planted change with it. In your hand and in the air the bomb looks as always.

## The nuke

Read [what it does to your name](#six-stars-and-irredeemable) first. It stays in your save.

- **Flash.** Within 7 kilometres the whole screen is white, wherever you look. Farther away it blinds you only if you look towards the bomb.
- **Fireball.** It boils up from the ground, cools from white over orange to dark red while it rises, and turns into a white mushroom cloud. The sky goes dark
  meanwhile, and the day comes back after half a minute.
- **Fire.** Wherever you are within 7 kilometres, the land around you burns for five seconds, and none of the people there survives it.
- **Shock wave.** It takes its time and brings the sound along: one kilometre in 0.7 seconds, five in 8. It kills within 3 kilometres
  and throws people and cars off the road within 7. Lamp posts, signs, bins and most fences fall.
- **Afterwards.** Dust, storm, high waves, a dark red-brown sky and a power cut. The cloud stays for five minutes, the smoke for ten.
- **You.** Near the bomb you die too. From about 3 kilometres on you can survive one bomb if you stay out of the flames, and beyond 7 you are safe.

### Remote control, timer and more than one bomb

![The countdown at the top of the screen](docs/countdown.jpg)

- **From anywhere.** The bomb stays where you planted it, even if you fly to the other end of the map. Tap the button that sets off sticky bombs.
- **Timer.** 4 seconds at first, that is three beeps and boom. You can choose from 1 second to 10 minutes. The time that is left stands
  at the top of the screen.
- **Up to six at once.** One tap sets off every bomb you have planted, one second after the other, the farthest first. Each has its own flash,
  fireball, cloud, wave and sound. Up to three have their full size, four to six get thinner clouds. If you plant more than six, the nearest six become nukes.
- **Keep them 400 metres apart,** or they make one nuke together.
- **One heap, one larger nuke.** Bombs less than 400 metres from the next one add up. The damage of all of them counts in full, and the cloud, the flash, the fire and
  the wave get larger like those of real bombs with that much more energy. The menu shows how far it kills.

| Bombs on one heap | Size | Kills by fire up to | Kills by the wave up to |
|---|---|---|---|
| 1 | 1 | 7 km | 3 km |
| 2 | 1.3 times | 9 km | 4 km |
| 3 | 1.6 times | 11 km | 4.7 km |
| 5 | 1.9 times | 13 km | 5.7 km |
| 10 or more | 2.5 times | 18 km | 7.5 km |

  With ten bombs hardly a place on the map is safe.

### Six stars, and Irredeemable

A nuke kills a whole part of the map, and the game now knows who did it.

- **Six stars with the flash.** Every nuke brings them, from any distance. You get none while a trainer keeps the police away by holding the highest wanted level at 0
  ("Never Wanted"), or while a mission has switched the wanted level off. If you die, the stars are gone.
- **Then your Criminal Profile falls, one step at a time.** It starts 6 seconds after the last flash. Every 6.5 seconds the game shows your new level with its own notice at the
  bottom right: Hardened, Violent, Psycho, a first crack in the mask, a second one, Irredeemable. From Professional that takes about 46 seconds.
- **It starts where you are.** From Violent the next step is Psycho. If you are Irredeemable already, you only get the stars.
- **It waits for you.** While you are dead or watch a scene of the story, no step is lost.
- **Only the one who did it.** The profile of the other character stays as it is. If you switch characters before the end, the fall stops where it is.
- **It stays in your save.** The sure way back is the copy you made before. The menu that comes with VISE has a page "Criminal Profile" which can set another level.
  We have not tried whether that lasts.

## Story mode only, and offline

- **It switches itself off online.** Once a second the script asks the game whether multiplayer is available and whether your character
  is shared with other players. If the game says yes, or gives no clear answer, it puts everything back and stays off until you start the game again.
- **It never connects to anything.** No internet, no account, no telemetry.
- **It changes no game file.** It changes numbers in the memory of the running game, and puts them back when it stops. The stars and the Criminal Profile
  are the exception: after a nuke they stay, and the game writes the profile into your save.
- **Do not use it with multiplayer mods.** Nobody tested that lock against them.

## What you need

- GTA VI story mode on PC, game build 1.0.2.1, already running on your PC.
- [VISE](https://github.com/letilav0/VISE) 1.2.1 or newer. It loads the script and draws the menu.

## Install

**With [Mangrove](https://github.com/BlackPaw21/ManGrove-Release), our mod manager (easiest):** open Browse, search for "Sticky Situation" and press Install.
If Browse does not list it yet, close Mangrove and run `Mangrove.exe install BlackPaw21/Sticky-Situation` in its folder.

**By hand:**

1. Download `Sticky-Situation-0.8.1.zip` from [Releases](../../releases/latest).
2. Open it and copy the folder `scripts` into the folder where VISE has its own `scripts` folder. If Windows asks whether to replace files, say yes.

To remove it, delete `sticky_situation.luau`, `sticky_situation.png` and the folder `StickySituationAudio` from `scripts`.

## How to use it

![The menu](docs/menu.jpg)

1. Load your story and press **T**, or **LB + D-pad up** on a controller.
2. Choose a level under "Sticky Bombs". The script remembers it.
3. Throw your bombs. For the nuke: get far away first. The menu shows how far the last bomb is, and how far a heap of them kills.
4. Tap the game's own button for setting them off. With the nuke the countdown starts.

- **To stop a countdown** choose another level. The bombs stay where they are.
- **The level counts when a bomb goes off,** also for bombs you planted earlier. With the level "Nuke" every one of them becomes a nuke.
- **A bomb that pops when you tap** is no mistake. If you tap right after the throw, or while you aim, the game sets the bomb off at once. That is only
  a small pop which hurts nobody. The countdown runs all the same, and the nuke comes at its end.
- **Loading a save clears everything:** the nuke, the countdown, the bombs you planted, and the steps of the Criminal Profile that are still to come. If you die, they stay.
- **To change the keys,** open `sticky_situation.luau` in a text editor. They are in the line that starts with `local KEY_MENU`.

## Good to know

- **Keep a copy of your save.** The nuke makes your character Irredeemable for good, and it kills people you may need for a mission.
- A bomb that is shot at goes off at once. Only while a countdown runs it waits for the end like the others. Sticky bombs that other people throw get the same level as yours, but not its color.
- The game's pause menu stops the countdown. It goes on when you close it.
- The nuke costs frame rate near the bomb. On the test PC a city street fell from 25 to 15 frames per second for about six seconds. Far away it costs nothing.
- Buildings and trees stay. The game cannot break them.
- The game has room for 128 smoke and fire effects at a time. So a fourth nuke set off later ends the oldest of three clouds.
- With several bombs near you only the first wave brings a wall of dust. The others hit just as hard.
- For ten minutes, cars that turn up within 3 kilometres of the bomb are wrecks. Your own car is spared.

## If something is wrong

| You see | Try |
|---|---|
| T does nothing | Check that VISE is installed and that `sticky_situation.luau` is in `scripts`. VISE's own menu opens with Insert or F4 |
| "Off: made for another game version." | Your game is not build 1.0.2.1. The script changes nothing until there is a version for yours |
| "Off: for story mode only." | The game said that it is online, or did not answer. Start the game again and load your story |
| "Waiting for the game to load." | Load your story and open the menu again |
| No sound, or no sign next to the countdown | Copy the whole `scripts` folder of the download, not only the script |

Something else? [Open an issue](../../issues) and say what you chose and what happened.

## State of version 0.8.1

New in this version: the beeps of the countdown are 80% quieter. Nothing else changed, so the tests below are those of the versions before it. What changed in each version is in the [changelog](CHANGELOG.md).

Six stars and the fall to Irredeemable, tried in the running game, on build 1.0.2.1 with VISE 1.2.1:

- The six stars and every step from Professional down to Irredeemable, with one nuke and with three.
- With the highest wanted level held at 0, the way "Never Wanted" does it, starting from Violent: no star, and the profile falls.
- Irredeemable from the start, 9 kilometres away: only the stars.
- Dying 600 metres from the bomb: the steps came when the character was back on the street.

Tried earlier, and not repeated, because nothing in the explosions and colors has changed:

- The colors and the lamp on every level, by day and by night, with several bombs on one door, after a change of the level, and after a trip 3 kilometres away and back.
- The nuke from 2.5 to 11 kilometres away, by day and by night, on foot.
- Three bombs far apart, set off with one tap: three nukes, each with its own wave.
- Three bombs on one heap: the larger cloud, the earlier wave and three times the damage.
- "Big" and "Huge" with their new balls of fire, also eight at once.

Tried with test versions, and not repeated since the nuke got its new look:

- Every level, with people at measured distances, and the nuke from 80 metres away, in a car and in a helicopter.
- Ten bombs on one heap, ten far apart, and seven in the city with three more shortly after them, without a crash.
- Bombs that were thrown on other levels before the nuke was chosen, and a bomb on a car that drove away.
- A tap right after the throw and while aiming, with a real mouse and keyboard.
- Loading a save and dying while a nuke burns.

**Not proven:**

- The stars and the profile with Jason, during a mission, and when you load a save between the steps. The last one was tested only outside the game.
- The colors on a car that drives, and whether they cost any frame rate.
- A controller.
- "Harmless" on a real safe or a door in a story mission. The number that breaks them is never lowered, but nobody has tried it yet.
- How loud the sounds are to the ear. They were only measured.
- Throwing a bomb out of a car.
- That it switches itself off online. This build of the game has no multiplayer, so that was tested only outside the game.
- An earlier version once hung the game with a second nuke. It has not happened again, but the cause is not known for sure.

## For developers

    lua test_sticky_situation.lua

runs the tests in about two minutes, without the game. The script keeps to syntax that plain Lua 5.4 also accepts.
`make_sounds.py` makes the sounds and `make_sign.py` the sign.

## Thanks

[VISE](https://github.com/letilav0/VISE) runs the script and draws its menu.

MIT License. Sticky Situation is a free, unofficial fan project. It is not made, endorsed or supported by Rockstar Games or Take-Two Interactive.
You use it at your own risk.
