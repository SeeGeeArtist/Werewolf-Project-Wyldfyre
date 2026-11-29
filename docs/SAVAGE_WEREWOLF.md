# Savage Werewolf

Status: written, not tested in game. Only mock Lua tests have run (tests/savage_test.lua, about 2,300 checks, plus the existing suite).

## What it is

A wild werewolf that hunts players. It has given in to the beast completely: no shapeshifting, no Rage, no moon rules of its own. It is a zombie underneath, so it works in single player and multiplayer, but it moves and fights like an NPC, not like a shambling zombie.

It comes in three kinds:

| Name in game | Form | Chance as pack leader | Scale | Health | Wound per hit |
|---|---|---|---|---|---|
| Wolf | Lupus | 60% | 1.15 | lowest | 12 |
| Near-Wolf | Hispo | 30% | 1.55 | middle | 18 |
| Berserker | Crinos | 10% | 1.65 | a little above Near-Wolf | 26 |

The Berserker stands on two digitigrade legs with a tail. Wolf and Near-Wolf use the quadruped wolf model. None of them throw rocks. The numbers are placeholders for tuning. Health is counted in plain zombies: Wolf 8, Near-Wolf 15, Berserker 18. That makes a Berserker about 20 percent tankier than a Near-Wolf. The engine caps real health at 30 points, so the last few points of a Berserker are a small damage cut (about one fifth) instead.

## How a hunt goes

1. Once an hour the director rolls for each group of players. Players within 40 tiles of each other (chained) are one group and share one roll.
2. A hit starts a 60 second countdown (setting). At that moment the game picks two spots: the target spot, which is the middle of the group and never moves, and the spawn spot, on a loaded tile at least 46 tiles from every player (setting, 36 to 70). It prefers tiles with no line of sight to any player, then tiles with cover.
3. Every player within 60 tiles of the target spot hears the howl, not only the player who rolled. Each of them gets "A distant howl from the northwest shivers your spine." The direction is worked out for each player, from where that player stands to the spawn spot, in eight compass points. The howl sound comes from the same direction. So a player with the sound off still knows where the pack will come from.
4. When the countdown ends, if everyone who heard the howl is more than 60 tiles from the target spot, the spawn is cancelled and nothing is recorded. That is the escape before the spawn.
5. Otherwise the pack spawns at the spawn spot. If that spot went bad (a player walked toward it, or the tile is blocked), it uses the best tile within 8 tiles of it, or in the same direction from the target spot (15 degrees either side, up to 30 tiles farther out). Over a long run of simulated spawns the compass point in the message matched the real spawn direction about 97 percent of the time with players standing still, and about 90 percent of the time with everyone walking 20 tiles during the countdown.
6. The pack travels to the target spot. On the way it ignores zombies and animals. A player within 15 tiles of it counts as a fight.
7. Once it gets within 22 tiles of the target spot, 24 tiles of a target player, or 15 tiles of any player, it turns aggressive. It attacks the nearest living thing within 30 tiles: a player, a zombie or an animal. A player counts 8 tiles closer than they really are, and the player the pack is rallying on 5 more, so a player wins over a zombie that is only a few tiles nearer. A zombie at its feet is not ignored just because a player is far off. The target it already has counts 3 tiles closer, so it does not swap on every swing. Other savages are never targets. A player it is chasing stays a target out to 45 tiles. Past that the player has escaped. NPCs from other mods are fought too. Project A-Life NPCs and Bandits are zombies underneath, so a savage already treats them as targets, and they count 5 tiles closer than they are (a little less than a player's 8). Anything that is not recognised as one of those counts as a plain zombie. An NPC built on a real player object (IsoPlayer) is not handled, and none of the mods checked here use one.
8. When one packmate starts a fight it tells the pack. The others head to that spot, lean toward the same player, and join in.
9. In a fight each savage barks every 7 to 16 seconds. Out of a fight it howls at random every 25 to 70 seconds. Both are real noises on the server, so zombies in earshot come. Wolf uses the wolf bark, Near-Wolf the Hispo bark, Berserker the Crinos roar. Between barks, a savage in a fight also growls every 3 to 7 seconds (the form's own growl). A growl is a sound only: it does not call zombies. A savage never makes zombie moans, bites or groans. The zombie sounds are replaced by the form's own: growl for the idle moan, the attack sound for a bite and the bark for a hurt cry (Wolf: wolf growl, wolf attack, wolf bark; Near-Wolf: Hispo growl and bark; Berserker: Crinos growl). This needs the Java part of the mod; the server itself needs no Java because every client plays the sounds.
10. Savages never turn toward a sound the way zombies do. A zombie that hears a noise to one side stops and plays a 2.7 second turn-in-place clip, and cannot attack while it does. Savages bark and run in a noisy fight, so they did this constantly: that was the slow, odd pivot on Wolf and Near-Wolf and a main reason a pack "ran into" a player without attacking. The Java part stops that state from starting for savages. The Lua brain also sends a savage back to idle if it ever ends up in that state (this covers a game without the Java part).
11. If it has nothing to fight for 20 seconds it wanders off in a random direction (the whole pack goes the same way) looking for one. Any fight ends the wander.
12. If a wandering pack gets farther from every player than the despawn distance (58 tiles, or minimum spawn distance plus 6, whichever is larger), the whole pack is removed.

## The pack that lost the trail

Each pack is matched with one player, and only a matched pack is remembered.

How the match works:

- The first player a savage gets within 15 tiles of becomes the match. It does not matter who rolled the spawn.
- After that, the match moves to whichever player has done the most direct weapon damage to the pack in total. Silver counts three times. The match only moves when someone has strictly more than the current match, so a tie keeps it where it is.
- Scattered silver, traps and other indirect damage do not count. A shot also makes the pack turn toward the shooter.
- A pack that never got within 15 tiles of anyone, and was never hurt, has no match.

When a pack despawns:

- If it has a match, the living members are saved for that player, with their forms and coat colors. Killed members are gone for good. A pack that dies completely leaves nothing behind.
- If it has no match, nothing is saved. The players never saw it, so it has nothing to come back for.
- Nobody's spawn cooldown is lifted. The cooldown only ever applies to the group that rolled the spawn, and it starts when the pack spawns.

When the matched player's next summon comes (any roll that hits for a group they are in):

- The pack that comes is exactly the survivors, with the same forms and the same coat colors.
- The spawn chance of that group is multiplied by 1.5 until the pack is back.
- A returning pack that was rolled by someone else starts no cooldown for the matched player. Only the player who rolled the summon gets one.
- The memory stays until that pack spawns, or until it is older than the Pack memory setting (default 48 in-game hours; 0 means a pack is never remembered; -1 means for ever). It is saved with the world.

Example. Alex rolls a pack of two Wolves. Brian and Charlie are in earshot. Wolf B comes within 15 tiles of Brian, so Brian is the match. Brian scatters silver and leaves. Charlie shoots Wolf B dead with silver, so he now has the most direct damage and the match moves to Charlie. The pack despawns after losing Charlie. Charlie, not Alex or Brian, now has a higher chance of a summon, and it will be Wolf A alone, with the same coat. Alex keeps his cooldown from the first spawn. Charlie has none until a summon he rolls spawns.

## Spawn chance

Six terms, each from 0 to 1, are added up with fixed weights and divided by the total weight. The result is multiplied by the Base chance setting (default 2%). So all six at their maximum give exactly the Base chance, and no more.

| Term | Weight | What it is |
|---|---|---|
| Day or night | 40 | 1 at full night, 0.05 in full daylight (the Daylight setting). The biggest weight. |
| Moonlight | 15 | The normal moon reading with sky access, without the mist factor. |
| Mist | 10 | Fog strength. |
| Trees | 10 | Trees within 12 tiles, full value at 40 trees. |
| Time since last spawn | 10 | 1 when no pack came lately. Right after a spawn it drops to the floor (10%) and climbs back over 24 hours. |
| Recent kills | 15 | Zombies, animals and NPCs the player killed recently, full value at 100 kills. Each kill adds one, and the count ticks down by 2 per in-game hour. The kill influence setting scales this weight. |

The weights are in S.WEIGHTS in shared/WTAGarouSavage.lua. They are placeholders.

- Moon and mist are separate terms, so a bright moon in thick mist adds up instead of cancelling.
- The chance is multiplied by 1.5 while a pack that lost the trail is waiting to come back.
- A group uses the average of its members.
- A typical night with some moon and trees lands around 1.3 to 1.5%. A dull day lands around 0.2 to 0.3%. Daytime is never zero while trees, kills or the spawn term have any value.
- The time-since-last-spawn term is one weight of six, so a spawn lowers the chance by a few tenths of a percent, not to near zero. If you want a hard cooldown, that is a different rule.
- If kill influence is set to 0, the other five terms fill the whole range.
- Kill credit goes to the last attacker if it was a player, otherwise the nearest player within 12 tiles. Animals are counted through the character death event. NPCs from other mods count when they are zombies underneath, as A-Life NPCs are.

## Pack size

The Max Pack Size setting (default 2, max 10) is the cap. Each extra member is less likely than the one before (35% by default, setting limit 49%), so a lone werewolf is the usual result.

The leader is rolled with 60/30/10. Followers are weighted by the leader. A Wolf leader mostly brings Wolves and a Near-Wolf, a Near-Wolf leader a Wolf and a Near-Wolf, and a Berserker leader mostly Berserkers. Every kind has a nonzero weight, so with Max Pack Size 10 a pack of ten Berserkers can happen. It is very rare.

## Wounds and lycanthropy

A savage in reach of a player that has not attacked for 3.5 seconds strikes anyway (not at a player inside a vehicle). The strike uses the same server check as a normal hit. God mode players take no wound. Admin Invisible mode (ghost mode) is different: zombies, and so savages, ignore an invisible player entirely.

A hit lands on a random body part. Protective clothing can stop the wound outright, as with a zombie. A wound that lands has a chance to become a lycanthropy bite, set by the Savage lycanthropy chance setting (default 25, the same default as the cursed werewolf bite chance, but separate). The usual lycanthropy rules still apply: the host settings must allow transmission, and Garou and already cursed players are skipped.

## Silver

Silver weapons and guns firing silver rounds deal triple damage to a savage. A savage carries no silver. Silver has to come from the player.

## No inventory, butchering

A savage has no inventory and wears nothing: the inventory, worn items, attached items and clothing visuals are cleared when it is registered. It drops nothing.

Its corpse can be butchered with a sharp knife (a knife with the ButcherAnimal, SharpKnife or ButcherKnife tag, in the inventory or in a bag). Right-click the corpse, choose Butcher. The player walks to it, a loot animation plays, and the server checks the corpse, the knife and the distance, hands out the items and removes the body. Butchering is a setting (on by default).

| Form | Time | Meat | Hide | Ear |
|---|---|---|---|---|
| Wolf | 8 s | 2 to 3 | 1 to 2 small crude leather | 1 |
| Near-Wolf | 14 s | 4 to 6 | 1 large crude leather | 1 |
| Berserker | 20 s | 6 to 9 | 1 to 2 large crude leather | 1 |

- Werewolf Meat and Werewolf Ear are new items (media/scripts/wtagarou_savage_items.txt). They borrow a vanilla meat icon and model until there is art. The ear does nothing yet.
- The hide is the vanilla crude leather, so it tans like any other hide.
- Vanilla butchering only works on animals, so this is our own action. The CompanionDogs wolves are real animals and use the vanilla one.
- No Butchering skill XP is given yet.
- In multiplayer a client cannot read the corpse's mod data, so the server sends the corpse position and the client matches the body by position. The server checks the body's own tag too.

## Settings

All on the existing WTAGarou page.

| Setting | Default | Range |
|---|---|---|
| Enabled | on | |
| Spawn chance per hour, best case (%) | 2.0 | 0 to 100 |
| Biggest pack size | 2 | 1 to 10 |
| Chance to add each extra pack member (%) | 35 | 5 to 49 |
| Seconds between howl and spawn | 60 | 10 to 300 |
| Closest spawn distance (tiles) | 46 | 36 to 70 |
| Hours until the chance is back to normal | 24 | 1 to 720 |
| Chance right after a spawn (% of normal) | 10 | 0 to 100 |
| How much daytime counts compared to night (%) | 5 | 0 to 100 |
| How much recent kills raise the chance (%) | 100 | 0 to 300 |
| Recent kills forgotten per hour | 2.0 | 0 to 100 |
| Health (%) | 100 | 10 to 500 |
| Damage (%) | 100 | 10 to 500 |
| Lycanthropy chance per wound (%) | 25 | 0 to 100 |
| Pack memory (in-game hours, 0 = none, -1 = for ever) | 48 | -1 to 100000 |
| Corpses can be butchered | on | |

## Game manager tools

For single player, and for multiplayer admins, moderators, GMs and overseers (the same rule as the Werewolf Cheats panel: the role needs the AddItem capability, or the server runs with -debug). The server checks the role on every command, so a client cannot talk its way in.

Commands. In multiplayer chat type them with a slash. In the Lua console use `savage("...")` (the console's /garou shortcut does not know /savage).

| Command | What it does |
|---|---|
| `/savage panel` | Opens the Savage Pack Manager window. |
| `/savage countdown [in S] [at X Y] [pack]` | Starts the howl and countdown now. The target is the tile X Y, or you. `in S` sets the seconds (3 to 600; the Countdown setting if left out). |
| `/savage spawn [at X Y] [pack]` | Creates the pack immediately at the tile, or 18 to 26 tiles from you. They start hunting at once. |
| `/savage cancel` | Cancels every running countdown. |
| `/savage clear` | Removes every savage. Nothing is remembered. |
| `/savage list` | Shows the savages, their packs, matches and running countdowns. |
| `/savage help` | Lists these. |

The pack is optional. `2 wolf 1 berserker` makes two Wolves and a Berserker. `wolf hispo` makes one of each. A lone number such as `5` makes a random pack of five, picked like a natural pack. Leave it out to roll one like a natural pack. Kind names: wolf (Lupus), hispo or nearwolf (Near-Wolf), crinos or berserker. One command makes at most 30.

Right-click the ground, choose Spawn Savage Pack. The menu offers: start the howl and countdown on that tile, spawn on that tile now, spawn one Wolf, Near-Wolf or Berserker there now, and open the manager. It uses the pack set in the panel, or a random one. In multiplayer it shows for every elevated role. In single player it only shows when the game runs with -debug, so a normal game keeps cheats out of the menu; use `/savage panel` or the Werewolf Cheats panel button instead.

The panel (also the Savage pack manager button on the Werewolf Cheats panel) has plus and minus buttons for each kind, a random size, Spawn now near me, Howl and countdown at me, Cancel countdowns, Remove all savages and Status, with a scrolling result box.

How manager spawns differ from natural ones:

- A manager countdown has no group behind it. It starts no cooldown for anyone, uses no remembered pack, and always spawns, even if everyone walks away.
- Everyone within 60 tiles of the target still hears the howl, with their own direction.
- Savages from a spawn now hunt from the first second. They still despawn like any other if they have nothing to fight and wander far from every player, so spawn them near someone.
- They count for pairing and pack memory like natural packs: a pack that meets a player is remembered for that player when it despawns.
- Spawns are logged: lines starting with [WTAGarou][Savage] admin:.

Old single player route, still working:

    WTAGarou.Savage.Director.debugSummon(getPlayer(), {"Lupus","Hispo"})

Valid names are Lupus, Hispo, Crinos. Log lines start with [WTAGarou][Savage] and say why a hunt began, why it was cancelled, when a pack wandered or despawned, and why a look did or did not apply.

## Files

- shared/WTAGarouSavage.lua: data, settings, chance weights, pack rolls, butcher yields, knife check.
- shared/WTAGarouSavageBrain.lua: travel, hunt, wander, pack calls, damage reduction, silver.
- server/WTAGarouSavageServer.lua: hourly roll, countdown, cancel, spawn spot, wounds, despawn, pairing and pack memory, kills, corpse list and butchering.
- client/WTAGarouSavageClient.lua: wolf and Crinos look, sounds, halo text.
- client/WTAGarouSavageButcher.lua: the Butcher menu entry and timed action.
- client/WTAGarouSavageAdmin.lua: the /savage commands, the console function and the ground menu entry.
- client/WTAGarouSavagePanel.lua: the Savage Pack Manager window.
- scripts/wtagarou_savage_items.txt: werewolf meat and ear.
- docs/SAVAGE_ANIMATION_METHODS.md: how the animation, speed and attacks are meant to work, and what is unverified.
- media/AnimSets/zombie/: 23 animation nodes, made by tools/gen_savage_animsets.py. Edit the script, not the XML. Movement nodes read their speed from the variable WTASavagePace (per form, S.VARIANTS pace).
- Network module name is WTAGarouSavage, separate from the existing WTAGarou channel.

## Credit

The idea of a rare, hard enemy that shakes up a player's night, built on a tagged zombie with its own animation nodes, comes from JayLu's Boss Zombie, [Workshop 3802964456](https://steamcommunity.com/sharedfiles/filedetails/?id=3802964456). Nothing is copied: no file, no text, no art. The spawn rules, pack rules, animation set, wolf and Berserker looks, no-inventory rule and butchering are our own. The similarity is meant to be conceptual only. A code audit after testing should confirm that.

## Not verified (needs a play test)

- Wolf model and Crinos cosmetics on a zombie, including legs and tail.
- The spawn-hiding check (line of sight) and the 46 tile default. A 4K display at 250% zoom can see farther than 1080p.
- Pathing to the target spot and while wandering.
- The animation nodes, including the hit frame (25% of the swing clip) and the climb nodes.
- The sound and turn changes: that the engine's turn-alerted state really is what stopped the attacks, that the zombie bite and hurt names accept our sound names, and that the moan really stops. The log line "next to a player for ... striking directly" shows the backup strike firing; the log lines "hit ... wounded / armour / god mode" show how each swing ended.
- Who owns the zombie in multiplayer, and whether sync and the pack call reach every client.
- Removing a living zombie on the server (the despawn) and finding it again by online id.
- Whether the zombie death event fires on the server with the right attacker, which feeds the kill count.
- Spawning a zombie with no outfit, and clearing its clothing and inventory at once.
- Butchering: the Butcher menu entry on a corpse, the loot animation, removing the body on the server, the knife tag names, and the new items.
- The animal kill event (kill count) and the NPC kill credit.
- The WTASavagePace variable as a speed scale in the animation nodes, and whether movement speed follows it.
- The zombie health and damage reduction scheme.
- Corpse look after death.
- Weak tables for cleanup: Kahlua may not honour them.

- The game manager tools: the clicked tile under the mouse (and the fallback to the clicked object's tile), the /savage chat wrap in the real chat box, the panel layout on small screens, and whether the server accepts a manager spawn at a tile far from every player.
- Attacks on zombies and animals: whether the savage keeps swinging at a non-player target in the engine, and whether damage reaches it on the server.

## Known gaps

- A savage is not restored after a server restart or after its chunk unloads and reloads: the engine gives it a new id and the registry is not saved. The despawn distance is meant to remove wandering packs before that happens.
- A savage that spends a long time in a fight far from every player can be unloaded by the engine without a despawn. Its pack memory is not written in that case.

## Open decisions

- The six chance weights and the day value (5%).
- Whether a recent spawn should be a hard cooldown instead of one weight of six.
- Health and damage numbers per kind, and pace per kind.
- Butcher yields, times, and whether the ear should become a head or have a use.
- Butchering skill XP, and whether eating werewolf meat should carry a risk.
