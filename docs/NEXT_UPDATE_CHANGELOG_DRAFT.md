# Werewolf: Project Wyldfyre, The Savagery Update: change notes (DRAFT)

Status: ready to upload once the version number is added. Code still says 0.5.9 and nothing here has bumped it. Wolf trot and gallop stay reserved for 0.6.0.

Builds on public 0.5.9 (The Lycanthropy Update). The update needs ZombieBuddy and the WTAGarou Java module, because the Java file changed (see Before you upload at the bottom).

Summary:

- New enemy: Savage Werewolves, wild Wolf, Near-Wolf and Berserker packs that howl a warning and hunt at night, with admin tools to spawn them.
- Silver can now coat doors, window bars, barricades and wooden weapons.
- Frenzy Dream: a werewolf who sleeps at high Rage or under the moon wakes up somewhere else without clothes, with the zombies around gone.
- Both werewolf traits now include Keen Hearing. The Cursed Werewolf trait gives 2 points, not 4.
- Shifts are faster and use one base time. Cursed werewolves pick a form during the 100-Rage countdown to change at once.
- Near-Human (Glabro) gets claws. Beast forms get their own voices. Many co-op fixes.

## Savage Werewolf: wild packs that hunt you

A new enemy for Build 42. A Savage Werewolf is a werewolf that gave in to the beast completely. It has no Rage, no shifting and no moon rules of its own. It works in solo and multiplayer, and runs as a zombie underneath that moves and fights like an NPC.

Three kinds:

- Wolf (Lupus): the common one, the lowest health.
- Near-Wolf (Hispo): bigger, tougher, hits harder.
- Berserker (Crinos): rare, stands on two legs with a tail. Only a little tankier than a Near-Wolf (health 18 plain zombies against 15), with the hardest hit.

How a hunt goes:

- Once an in-game hour the game rolls for each group of players standing within 40 tiles of each other. The chance depends on six things: day or night, moonlight, mist, nearby trees, time since the last spawn, and how many things you killed recently. All six add together, and the Max spawn chance setting (2 percent by default) is the ceiling. Night is the biggest part. A busy night in a forest under a full moon is far more dangerous than a plain dark day.
- A hit starts the countdown (60 seconds by default). Everyone within 60 tiles of the target spot hears a distant howl and reads "A distant howl from the northwest shivers your spine." The direction is worked out for each player, and the howl sound comes from the same direction. In our simulations the compass point matched the real spawn direction about 97 percent of the time with players standing still, and about 90 percent with everyone walking 20 tiles.
- The pack appears at least 46 tiles from every player (setting), preferring tiles out of sight and with cover. If everyone who heard the howl walks more than 60 tiles away before the countdown ends, the spawn is cancelled and nothing is recorded. That is the escape.
- The pack travels to the target spot and ignores zombies on the way. Once it reaches the target area, gets near a target player, or comes within 15 tiles of any player, it turns aggressive.
- An aggressive savage attacks the nearest living thing within 30 tiles: players, zombies and animals. Players count 8 tiles closer than they are, so a player draws it over a zombie that is only slightly nearer, but a zombie at its feet is not ignored. It does not swap targets on every swing, and it never attacks other savages. NPCs from other mods such as Project A-Life and Bandits count 5 tiles closer.
- When one packmate starts a fight it calls the rest. They bark in a fight and howl out of one; both are real noises that pull zombies in.
- With nothing to fight for 20 seconds the pack wanders off. If it gets too far from every player the whole pack is removed.

The pack that lost the trail:

- A pack is matched with the first player a savage gets within 15 tiles of, no matter who rolled the spawn. After that the match moves to the player who has done the most direct weapon damage to it (silver counts triple; a tie keeps the current match).
- When a matched pack despawns, its survivors, with their forms and coat colours, are saved for that player. The next time a summon comes for a group they are in, that pack is the one that comes back. Chance is 1.5 times higher until it returns.
- A pack that never met anyone is not remembered. Only the player who rolled a spawn gets a spawn cooldown; a returning pack that someone else rolled starts none for the matched player.
- Pack memory lasts 48 in-game hours by default (0 means never remembered, -1 means for ever).

Fighting them:

- Wounds land on a random body part and can be stopped by protective clothing. A wound has a chance (25 percent by default, its own setting) to become a lycanthropy bite, under the usual lycanthropy rules. Born Garou and already cursed players are skipped.
- Silver weapons and silver rounds do triple damage. A savage carries no silver.
- A savage has no inventory and wears nothing, and drops nothing. Its corpse can be butchered with a sharp knife (right-click the corpse, Butcher) for Werewolf Meat, a hide (vanilla crude leather) and a Werewolf Ear. Bigger kinds give more. Butchering can be turned off.
- 16 new Sandbox options, all on the WTAGarou page, cover the on/off switch, chance, pack size, countdown, spawn distance, recovery, daytime weight, health, damage, lycanthropy chance, pack memory, butchering and kill influence.

## Savage movement, doors and windows

- Looking for a way in: a savage whose target is on the other side of a wall goes straight to the nearest window within 7 tiles (a window counts one tile closer than a door), then a door, instead of waiting to get stuck.
- Stuck savages: a savage that has not moved for 6 seconds (was 15) while hunting someone it cannot reach opens an unlocked door, breaks a locked or barricaded door, window or barricade, climbs through a smashed or open window, or walks a short sideways detour. It retries every 4 seconds.
- Hands matter. The Berserker tries a handle first: it opens an unlocked door or window and bashes a locked or barricaded one. It takes planks off a barricade by hand, one every 3 seconds. The Wolf and Near-Wolf have no hands and always bash.
- The Berserker and Near-Wolf smash the glass of an unbroken window when they climb through it.
- Savages keep their wolf or Berserker look while they fall and die, instead of turning into a plain zombie.
- Savage footsteps: the Wolf and Near-Wolf use a wolf step and the Berserker uses the same step sound as a player Berserker. They replace the zombie shoe step.
- Wolf and Near-Wolf swings are slower (Wolf 0.80 on a hit and 0.75 on a miss of the old speed, Near-Wolf 0.75 and 0.70). The Berserker is unchanged.
- Scattered silver: a savage that steps on a tile takes about 14 percent of its health, then about 5 percent a second while it stands there, and limps at half pace for four minutes. The tile alone never kills it. Opening a coated door burns it once but does not make it limp.
- A dead Wolf or Near-Wolf lies as a wolf in its own coat. The Berserker corpse is still a human body.
- Co-op: right-click Stow corpse on a ground corpse is not offered on a client, because the server refuses it. Grab the corpse first, then use Stow carried corpse.

## Silver on doors, window bars, barricades and wood

A pour of finished silver nitrate can coat more than blades.

- Doors (stands in for the doorknob), barricades (planks, metal sheet or metal bars, which is what window bars are) and wooden or bone melee weapons can be coated. Metal weapons keep the old recipe (12 hits, 10 percent condition). Wooden and bone weapons use a new craft recipe (8 hits, 15 percent condition). The inventory menu offers the recipe wherever its requirements are met; the old inventory command is gone. Steel Rod is added to the coat recipe list.
- A coat on an object has 8 uses. Each burn spends one. Outdoors it also wears off with time: a full coat lasts 72 in-game hours by default (Sandbox: Silver coat outdoors hours, 0 means it never wears off), a half coat half that. Indoor objects wear only by use. Changes are sent to every player.
- A bare werewolf hand burns when it opens a coated door, opens a window with coated bars, or takes a coated barricade down. Gloves stop it and spend nothing. A bare-hand hit on a coated door, barricade, sheet or bars also burns (empty primary hand, at most once a second).
- Opening a door with the E key now counts. The first version only caught the right-click menu.
- Nailing a coated plank, sheet or bars onto a window carries the coat to the barricade. Taking it down gives back planks or bars that keep their share of the remaining coat.
- Coated doors and barricades add to the silver smell halo.
- Short menu text: "Silvered Barricade: N hours left" outdoors, "Silvered Barricade" indoors (Door and Window Bars have their own names).
- Savages: opening a coated door with hands burns once. A coated barricade burns a savage once and it then avoids that barricade while it is still coated.

## Frenzy Dream

A werewolf who falls asleep dreams when: a born Garou has 90 Rage or more, a cursed werewolf sleeps under 60 percent moonlight or more, or any werewolf sleeps in Berserker form (always, any Rage). Sandbox switch: Frenzy Dream (on by default). A dream cannot start within 120 seconds of the last one.

- The dream waits for the sleep fast-forward (everyone asleep or time sped up). It does not start while someone is just resting.
- Order: 5 seconds in, a Berserker shift sound, clothes drop undamaged (listed in Dress), the sleeper is moved while still asleep to a random outdoor square 25 to 70 tiles away, every zombie within 15 tiles of that spot is killed (the sweep repeats once a second for 8 seconds), and on waking Rage is 0, the stomach is full, and the character is Tired and Uncomfortable.
- Sleeping in a car works: the sleeper leaves the car on the move and the car is not damaged.

A separate Frenzy state (player queues random walk, eat and charge actions) was written but switched off and hidden for this update. No Sandbox options, no panel row. The forced Berserker shift at 100 Rage is unchanged.

## Traits, hearing and claws

- Both werewolf traits now grant Keen Hearing, next to Fast Healer, Hearty Appetite and Cat's Eyes. Keen Hearing cannot coexist with Deaf or Hard of Hearing, so those are replaced when you pick the trait, like Slow Healer and Light Eater.
- The Cursed Werewolf trait now gives 2 points, not 4. The Garou cost is still 8.
- Near-Human (Glabro) now uses the Berserker's one-handed claw swing and scratch sound. Claws (Glabro and Berserker) need only the primary hand to be empty.
- Glabro with the wolf head on uses the Near-Wolf voice. With the head off, it uses its own voice again.

## Voices and sounds

- The Berserker's grunts when vaulting or making an effort are now a random mix of the Berserker growl, the shift roar and the Near-Wolf growl.
- Shifting at Resolve 0 has a 35 percent chance of a yell that other players and zombies can hear (a roar in beast forms). Beast forms grunt at random during the shift instead of at the start.
- The first forced cursed shift is a fixed 6 seconds. Every later shift is the normal base time.
- Logging tools (log only, nothing changes in play): /garou audio prints a table of every sound a beast form or savage played, with leaks of human or zombie voices flagged, and /garou soundlog logs world sounds around the player. Turn the sound log on with /garou soundlog on or from the Werewolf Cheats panel.

## Interface

- The Rage panel title bar shows Moon NN%. It fades to grey and 70 percent opacity as the moon falls to 0.
- Resolve level-up text now says Resolve (it showed the wrong name).
- The name and halo text over Glabro and Berserker sit higher so they no longer cover the head. The heights are estimates and may need tuning.
- The Werewolf Startup panel is cleared when you continue with a new single-player character after dying.

## Savage pack manager for admins and game managers

For single player and for multiplayer admins, moderators, GMs and overseers. The server checks the role on every command.

- Right-click the ground, Spawn Savage Pack: start the howl and countdown with the clicked tile as the target, spawn a pack there now, or spawn one Wolf, Near-Wolf or Berserker there now. In multiplayer every elevated role sees it. In single player it only shows with -debug; use the panel or commands instead.
- Chat and console commands: /savage panel, countdown, spawn, cancel, clear, list, help. Any number or type: for example /savage spawn 2 wolf 1 berserker, or /savage countdown in 30 at 1200 2300 hispo. In the Lua console use savage("spawn 2 wolf").
- A Savage Pack Manager window (also a button on the Werewolf Cheats panel): per-kind counts, spawn now, countdown at me, cancel countdowns, remove all savages, status.
- A manager countdown starts no cooldown, uses no remembered pack and always spawns. Manager spawns start hunting at once.
- Full list in docs/SAVAGE_WEREWOLF.md, Game manager tools.

## Savage turning, attacks and voices

- Savage Wolves and Near-Wolves no longer spin slowly in place when you turn a corner on them. The cause was the zombie "turn toward a sound" state, which also stopped them from attacking. Savages never enter it now.
- A savage that has stood next to a player for 3.5 seconds without attacking now strikes. The console logs every outcome (wounded, armour, god mode).
- Savages no longer make zombie moans, bites or groans. They growl in a fight, and bark, growl or snarl as their form does when they attack or are hurt.
- Players in Wolf, Near-Wolf and Berserker form now growl and bark instead of human grunts, yells, coughs and sneezes. Glabro and Homid keep their own voices.
- Quiet human noises (heavy breathing, sighs, light sneezes, low effort, the pain moodle groan) become a sniff or a soft growl in Wolf and Near-Wolf form instead of a bark. Loud ones (a wound, a fall, death, a heavy sneeze) still bark. Berserker always growls.
- A savage's swing now makes the claw or jaw sound when it lands on you: a scratch for the Berserker, a bite for the Near-Wolf and Wolf. These are the same sounds your own unarmed forms make.
- Your unarmed Berserker scratch now plays on every hit. The old one did not restart while the last scratch was still sounding, so about every other hit was silent.
- God mode players take no wounds from savages. Invisible (ghost) players are still ignored by them.

## Shift speed and Resolve

Every shift now starts from one base time instead of the Rage gradient.

- The base voluntary shift takes 3 seconds, whatever the form and whatever your Rage. The old gradient (6 seconds near 50 Rage, sliding to 1 second near 0 or 100) and the fixed 1 second Crinos snap are switched off. The 0 Rage forced-return buffer made them redundant.
- Each Resolve level makes every shift faster: 2.83, 2.67, 2.5, 2.33 and 2.17 seconds at levels 1 to 5, 2 seconds at level 6, then 1.88, 1.75, 1.63 and 1.5 seconds at levels 7 to 10.
- Forced changes use the same base time: the full-Rage forced Crinos (was 0.25 seconds), the 0 Rage return to your true form (was 2 seconds, so 1 second longer at level 0) and every cursed werewolf change. Cursed werewolves get the same Resolve perk. Forced changes get no Rage buffer and no moon bonus.
- Still lengthening a voluntary shift: the Crinos Rage buffer (up to 6 extra seconds, after everything else). Still shortening it: moonlight on the skin, up to a quarter off the base time. Resolve tooltips and the in-game guide show the new times.

## Cursed werewolf patch

- Choosing a beast form (Berzerker, Near-Wolf or Wolf) while the 100-Rage countdown is running now ends the wait and starts the usual 2-second change straight away. Choosing with no countdown running only sets the form, as before.
- A forced change can no longer be cancelled. Escape and B no longer cancel a forced channel (every cursed change, a forced Berzerker change and the return to human at 0 Rage). If a forced channel is dropped anyway, the client puts it back, and the server finishes a lost forced change itself, so the countdown and Rage panel keep working. This fixes characters getting stuck human at full Rage.
- The Human button is gone from the cursed werewolf panel. A cursed werewolf never shifts at will, so the panel shows Berzerker, Near-Wolf and Wolf only.

## Co-op fix and Crinos sounds

- Crinos hits now kill in co-op. The Crinos damage bonus was only reaching the server, and the game let the client's health value overwrite it a few hits later. The bonus is now applied on the client too.
- The Crinos growl no longer plays on every swing. Attacks roll between the growl and the shift roar, and no more than once every 4 seconds.
- A hurt Crinos now grunts with the shift roar or one of two short barks instead of the long growl. The third bark stays as your manual roar.

## Credits for this update

- The idea of a rare, hard enemy built on a tagged zombie with its own animation nodes comes from JayLu's Boss Zombie, Workshop 3802964456. Nothing is copied: no file, no text, no art. The similarity is conceptual only.
- Wolf body, animations and sounds, and the Crinos head: Freylith, B42 Tame-able Wolves, with permission. Unchanged.

## For the maintainer

Before you upload:

- The Java file WTAGarouVisuals.jar was rebuilt (sound, turn, halo lift and voice patches) and its .zbs signature was removed by the build. Run tools\sign_jar.bat so a new WTAGarouVisuals.jar.zbs is created, then upload.
- The version number and name are not set anywhere. Do not bump WTAGarouDefinitions.lua, mod.info or the workshop files until you choose a number. The public files (mod.info, workshop.txt, STEAM_PAGE.bbcode.txt, STEAM_DESCRIPTION.md) are not edited. Paste the drafts in workshop/NEXT_UPDATE_*.bbcode.txt into the Steam page.

Testing state:

- Tests: whole Lua suite passes (tests/run.sh), and the Java tests pass.
- Played in game (co-op): moon reading, growl and shift while attacking, Keen Hearing, Glabro claws and scratch, Frenzy Dream by the cheat button, and taking down a coated plank barricade (burns a hand and gives back a silvered plank).
- Not yet confirmed in game, so possible hotfix items: a coated door opened with someone standing nearby, bare-hand hits on barricades, the barricade coat in multiplayer and the coat on returned planks, the Resolve level-up name fix, sleeping in a car for a dream, fast-forward detection on the host, the repeat zombie sweep, halo lift heights, window smashing and toggling by savages on this build, and removing a plank by hand. A Berserker corpse is still a human body, and a Wolf corpse can look like a Near-Wolf.
- Console lines for melee hits: [WTAGarou][Combat] shows the form bonus and the zombie's health before and after. First 120 lines per session. No damage values changed.
- Optional log noise from this update: silver_recipes.txt reports "item not found: Base.WoodenStick" for the wood coat recipe, and Mace_Stone and WoodenMallet show a drift warning.
