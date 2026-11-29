# The Savagery Update: supporting text (DRAFT)

Status: ready for upload once the version number is added. Nothing here has been put into the live files (mod.info, workshop.txt, STEAM_PAGE.bbcode.txt, STEAM_DESCRIPTION.md). Version number not chosen.

## Files in this set

- docs/NEXT_UPDATE_CHANGELOG_DRAFT.md: change notes.
- workshop/NEXT_UPDATE_STEAM_PAGE.bbcode.txt: full Steam Workshop description (about 5,900 characters; the limit is 8,000).
- workshop/NEXT_UPDATE_CHANGE_NOTE.bbcode.txt: short Steam change note.
- This file: short description, server admin guide, test checklist, known limits, credits.

## Short description (for mod.info and workshop.txt)

Play a born Garou or a Cursed Werewolf in Build 42: shapeshifting forms with their own bodies, channelled shifts, situational or moon-driven Rage, Resolve progression, fast healing, jaw carry and saddlebags, controller and Steam Deck wheels, solo and multiplayer. Catch or spread lycanthropy through werewolf bites, moonlit tainted water or Selene's pact. Survive Savage Werewolf packs that howl a warning, hunt in the dark and come back for you. Humans get a craftable silver counter-kit, including silver-coated doors, bars and barricades. Sleep at high Rage and wake far away in a Frenzy Dream. Configure every option in Sandbox. Requires ZombieBuddy.

When you use it: replace the description= line in 42/mod.info and the first description= line in workshop/workshop.txt together, and keep docs/STEAM_DESCRIPTION.md in step. Check the length after.

## Server admin guide

### Turning it on and tuning it

Savage Werewolves are on by default. All options are on Sandbox > WTAGarou, named "Savage Werewolf: ...".

| Option | Default | What it does |
|---|---|---|
| Enabled | on | Off means none spawn naturally. Admin tools still work. |
| Spawn chance per hour, best case (percent) | 2.0 | The highest chance one hourly roll can have. Real rolls are lower: a plain night is about half of it, plain daytime about a tenth. |
| Biggest pack size | 2 | Largest natural pack (1 to 10). |
| Chance to add each extra pack member (percent) | 35 | Chance each open slot adds one more werewolf. Kept under 50 so one wolf is the usual result. |
| Seconds between howl and spawn | 60 | Warning time. |
| Closest spawn distance (tiles) | 46 | Nearest a pack can appear to any player. |
| Hours until the chance is back to normal / chance right after a spawn (percent of normal) | 24 / 10 | How fast the time-since-last-spawn part climbs back. |
| How much daytime counts compared to night (percent) | 5 | Night counts 100, daylight counts this. |
| How much recent kills raise the chance (percent) / recent kills forgotten per hour | 100 / 2 | How much recent kills add. |
| Health (percent) / Damage (percent) | 100 / 100 | Scale every kind. |
| Lycanthropy chance (percent) | 25 | Chance a wound becomes a bite. Own setting, separate from the cursed bite chance. |
| Pack memory (in-game hours) | 48 | 0 means never remembered, -1 means for ever. |
| Corpses can be butchered | on | |
| Silver coat outdoors hours (not a savage option) | 72 | Hours until a full coat on a door, barricade or bars wears off outdoors. 0 means never. |
| Frenzy Dream (not a savage option) | on | Off means no natural dream. The cheat button still works. |

A server that wants it rarer: lower the best-case spawn chance (0.5 is a quarter of the default), or raise recovery hours. A server that wants none: turn it off.

### Admin tools

Who can use them: single player, and in multiplayer any role with the AddItem capability (admin, moderator, GM, overseer in the default roles), or a server running with -debug. Ordinary players are refused by the server and told so.

Chat commands (multiplayer, type in chat):

    /savage panel
    /savage countdown [in SECONDS] [at X Y] [pack]
    /savage spawn [at X Y] [pack]
    /savage cancel
    /savage clear
    /savage list
    /savage help

Lua console (single player or -debug; the console's /garou shortcut does not know /savage, so use the function):

    savage("spawn 2 wolf 1 berserker")
    savage("countdown in 30 at 1200 2300 hispo")

The pack, in plain words:

- `2 wolf 1 berserker`: two Wolves and one Berserker.
- `wolf hispo`: one of each.
- `5`: a random pack of five, picked the natural way.
- Nothing: one natural roll.
- Names: wolf (Lupus), hispo or nearwolf (Near-Wolf), crinos or berserker. At most 30 in one command.

What happens:

- countdown: the howl goes to everyone within 60 tiles of the target, each with their own direction, then the pack spawns when the seconds run out. It starts no cooldown for anyone, uses no remembered pack, and spawns even if everyone walks away.
- spawn: the pack appears at the tile (or 18 to 26 tiles from you) at once and starts hunting. Spawn them near a player; with nothing to fight they wander and are removed when far from everyone.
- clear: removes all savages and remembers nothing.
- list: the savages by pack, the match of each pack, and the countdowns running.

Right-click the ground, Spawn Savage Pack: start the howl and countdown here, spawn here now, one Wolf, Near-Wolf or Berserker here now, open the manager. It uses the pack set in the manager window, or a random one. In single player it only appears with -debug.

Savage Pack Manager window: open with /savage panel or the Savage pack manager button on the Werewolf Cheats panel. It has plus and minus buttons for each kind, a random-size control, Spawn now near me, Howl and countdown at me, Cancel countdowns, Remove all savages and Status, and a result box.

Logs: lines starting with [WTAGarou][Savage] in console.txt. Manager commands log as "admin:". Natural spawns log why a hunt began or was cancelled.

## Test checklist (first in-game pass)

Use a disposable save. Single player first, then a hosted game with two players.

Manager tools
1. /savage help prints the list. In a hosted game, a normal player running /savage spawn is refused.
2. /savage spawn 1 wolf: a Wolf appears 18 to 26 tiles away and heads for you at once.
3. /savage spawn 2 wolf 1 berserker: the right kinds and counts, with the right looks (quadruped wolves, two-legged Berserker with tail).
4. Right-click ground (single player: start the game with -debug): the menu shows, and a spawn lands on the tile under the cursor, not on the player. Try a tile on an upper floor.
5. /savage countdown in 20: howl text and sound arrive from the direction the pack then appears from; the pack appears after about 20 seconds. Walk away during it: it still spawns.
6. /savage cancel stops a running countdown. /savage clear removes the pack. /savage list shows packs.
7. The panel opens from chat and from the cheats panel; buttons change the pack text; window fits the screen at 1080p and on the Steam Deck.

Savage behaviour
8. Natural spawn: lower the countdown, raise the chance (for example 100 and 5 percent), wait for the howl, then check the direction against where the pack appears.
9. Aggro: a pack travelling to the target ignores a zombie beside it; once it turns aggressive it attacks an adjacent zombie and an animal as well as players, and does not attack another savage.
10. Hits on players: wounds, lycanthropy bite chance, knockdown, armour stopping a wound.
11. Silver weapon and silver rounds hurt it three times as much.
12. Pairing and return: let a pack meet you (within 15 tiles), leave until it despawns, then force another natural summon and check the same wolves and coats come back.
13. Butchering a corpse with a sharp knife: menu entry, animation, items, body removed. Corpse has no loot.
14. Hosted game: two players, both hear the howl with their own direction; the zombie is owned by one client and still behaves for the other.

Savage turning, attacks and sounds
- A Wolf or Near-Wolf turning sharply no longer pivots slowly in place.
- A pack next to you attacks within a few seconds. The console shows "hit ... wounded" lines; "[direct strike]" means the backup strike fired, so tell us how often. A savage knocked to the ground does not make a direct strike until it is back on its feet.
- Scattered silver: lay a tile and lead a savage over it. It takes about 14% of its health at once, then about 5% a second while it stands there, and it limps at half pace for four minutes. It is never killed by the tile alone (it stops at 5% health). The console prints "stepped on scattered silver".
- Attack speed: a Wolf attacks at 0.80 of the old speed on a hit and 0.75 on a miss; a Near-Wolf 0.75 and 0.70. The Berserker is unchanged. Player Garou and cursed forms are not touched.
- Berserker footsteps: a savage Berserker plays the same Crinos step sound as a player Crinos, with the same volume multiplier (x1.5) and the same sound group (`WTAGarou_CrinosStep`, clip volume 0.45), on top of the zombie's own step.
- Corpses: a dead Wolf or Near-Wolf lies as a wolf in its own coat, not as a zombie body. The Berserker corpse is still a human body.
- Co-op stowing: the right-click "Stow corpse" on a ground corpse is not offered on a client, because the server refuses it. Grab the corpse first, then use "Stow carried corpse".
- God mode: no wounds from savages. Invisible mode: savages ignore you.
- Savages make no zombie moans or groans. They growl every few seconds in a fight, and bark or growl when hit or when they bite.
- A player in Wolf, Near-Wolf or Berserker form makes growls and barks, not human grunts, coughs, sneezes or yells. Glabro and Homid keep their normal voices. Check a cough, a sneeze, a zombie hit and a fall.

Cursed werewolf patch
15. Cursed character at 100 Rage: choosing a form during the countdown changes at once.
16. Escape and B do nothing during a forced change. The Rage panel and countdown still work afterwards.
17. The cursed panel shows three form buttons, no Human.

Silver objects, Frenzy Dream and the claws
- Pour silver nitrate on a door, bars and a barricade: the coat shows in the menu. Open the door with E bare-handed: one hand burns. With gloves: nothing. Do it while someone else stands next to the door.
- Punch a coated barricade with an empty primary hand: one burn at most per second. Nail a coated plank, take it down: a silvered plank comes back and the barricade stays coated.
- Wooden bat or plank with the wood coat recipe: 8 hits. Metal blade: 12 hits.
- Sleep with Rage 90 or more, with other players asleep or time sped up: after 5 seconds the cue, the clothes drop, the move, the zombie clear and the wake. Check the log line livingZombiesNear= reads 0. Try it in a car.
- Glabro: claw swing needs only the primary hand empty. Name text clears the head on Glabro and Berserker.

## Known limits and not tested

- Tests are automated Lua and Java tests against fixtures. In co-op play the author has confirmed: the moon reading, growl and shift while attacking, Keen Hearing, Glabro claws, Frenzy Dream through the cheat button, and taking down a coated plank barricade. Everything else here has not been played yet.
- Not confirmed: a coated door opened with someone nearby, bare-hand hits on a barricade, coats on returned planks in multiplayer, the Resolve level-up name fix, a dream started by sleeping in a car, fast-forward detection on the host, the repeat zombie clear, halo text heights, savage window smashing and plank removal on this build.
- The Frenzy state was written and switched off. It has no options and no panel row.
- Savage look on a zombie: wolf model, Crinos cosmetics, scale, legs and tail, which reuse the player rigs.
- Animation nodes, hit timing and movement speed from the pace variable.
- Zombie ownership and sync in multiplayer; the server removing a living zombie; the death event on the server for kill credit.
- Encounter reporting: the client that owns the zombie reports a player within 15 tiles; this needs checking on a server.
- Damage tracking for pairing: ranged hits and multiplayer weapon-hit events.
- Attacks on zombies and animals: the swing and the damage on non-player targets.
- Manager tools: the tile under the mouse, the /savage chat wrap in the real chat box, the panel on small screens. The console's built-in /garou shortcut is done in Java and has not been extended to /savage, so the console uses savage("...").
- The arrive radius is 22 tiles (not 20) and the encounter radius is 15.
- A savage is not restored after a server restart or chunk reload. Wandering packs are removed beforehand. A pack unloaded in a fight far from everyone is not remembered.
- No Butchering XP yet. Werewolf Meat and Ear use borrowed vanilla icons and models. The ear does nothing yet.
- Real player-type NPCs are not targeted. Zombies from other mods are.
- The savage and beast-form sound changes and the turn fix rely on Java patches of engine methods (the zombie turn, moan, bite and hurt methods and the player voice method). They pass tests on fixtures only. The Java file must be signed again before release.
- The Berserker step sound is not tested in game, including how it carries between co-op clients.
- Wolf corpse, scattered-silver damage and limp, the slower attack and the co-op carried-corpse stow are not tested in game. Limp visuals on a client that does not control the savage are not checked. A corpse dragged and set down again may return to a zombie body. The Berserker corpse is not changed.
- The Java file must be signed again (tools/sign_jar.bat) before upload.
- Not in this update: wolf trot and gallop (0.6.0).

## Credits

- Wolf body, animations, wolf sounds and Crinos head: B42 Tame-able Wolves by Freylith, with permission (Workshop 3581134738). Not to be extracted or re-uploaded.
- Savage Werewolf concept: the idea of a rare enemy built on a tagged zombie with its own animation nodes comes from Boss Zombie by JayLu (Workshop 3802964456). No file, text or art is copied. A code check after testing should confirm that.
- Shift-completion whoosh: "5 Everyday Whooshes" by Tomlija, Freesound 175183 (CC BY 3.0), modified.
- All other code, models, UI, artwork and sounds: SeeGeeArtist, with assistance from Perplexity.
- Werewolf: The Apocalypse and the Garou belong to Paradox Interactive / White Wolf. Unaffiliated, non-commercial fan work.
- Stuck savages: a savage that has not moved for 6 seconds while hunting someone it cannot reach now opens an unlocked door, breaks a locked or barricaded door, window or barricade, climbs through a smashed or open window, or walks a short sideways detour if nothing is in the way. It retries every 4 seconds.
