# Savage Werewolf: Animation, Speed and Attack Methods

This note explains how we make savage werewolves move, attack and sound right, and what is still unproven. Nothing here has been run in game yet.

## The short version

- A savage werewolf is a zombie object, because enemies must be zombies to attack, chase and take damage.
- Zombies play animations from their own set, called "zombie". We add our own nodes to that set. Each node only switches on when the savage code turns on a variable, so normal zombies never use them.
- Crinos plays the human Bob_* clips. Hispo and Lupus play the Wolf_* clips we already use for player wolf forms.
- All three forms follow the same savage behavior. Only the clips, speed number and sounds differ.

## How a zombie differs from a player

| Topic | Player | Zombie |
|---|---|---|
| Animation set | "player" | "zombie" (or "zombie-crawler") |
| What picks a clip | Input and player states | The zombie state machine: idle, walk toward, lunge, attack, pathfind, thump, hit reaction, bumped, climb |
| Speed | Input and clip root motion | Code sets a per-tick walk speed from `speedMod`, `walkType` and `speedType` on the zombie, then the clip moves the body |
| Rig setup hook | `IsoPlayer.onAnimPlayerCreated` | `IsoZombie.onAnimPlayerCreated`, which also installs a shared pose cache |
| Pose cache | None | One cached pose set per clip, shared by all zombies |

Engine facts behind this, from the decompiled game code:

- `IsoGameCharacter.onAnimPlayerCreated` sets the twist bones (pelvis, spine, spine1, neck, head) and the counter-rotation bone on every character. `IsoZombie` overrides it, calls the base version, then sets the shared animation repository.
- The shared pose cache is only used when there is exactly one track, no blending, no twist and no ragdoll. Otherwise the zombie animates the normal way. The cache is keyed by clip object, so Wolf_* clips get their own entries.

## How Project A-Life does human NPCs

A-Life NPCs are also zombie actors. They do not replace the animation system. They add nodes that only match when their variables are set. Files to read, under `ProjectALifeNPCs/`:

- `common/media/AnimSets/zombie/lunge/alife_human_walk.xml` and `alife_human_run.xml`: a node plays `Bob_Walk` or `Bob_Run` when the boolean `ALifeActor` is true and the string `ALifePace` matches. Each node loops, sets a priority, and takes forward motion from the clip's Y axis.
- Walk speed is not a number in the file. The node names a variable (`ALifeWalkSpeed`) as its speed scale, and Lua writes the number into that variable (`server/ProjectALife/Shells/ALifeAIFence.lua`, `writeGaitTempo`). This lets one node run at many speeds.
- One-shot attacks use the bump state. Lua calls `setBumpType` with a custom name, a custom bumped node plays the clip, and events inside the clip set variables partway through and at the end (`client/ProjectALife/Combat/ALifeHordeRelations.lua`, `playBite`).
- On cleanup, the code blanks every variable it set (`server/ProjectALife/Shells/ALifeShellAdapter.lua`). We do the same on despawn.

We use the same general idea. Our names, clips and numbers are our own.

## How our player wolf forms animate

The player wolf code is Java, in `WTAGarou/java/src/wtagarou/visuals/`.

- `WolfRuntime.setWolf(character, true)` marks a character as a wolf in a weak map. The check `active(character)` is only a map lookup, so it does not need a player. It then asks the animator to rebuild.
- When a track starts, `beginTrack` swaps the human clip for a Wolf_* clip: attack gives Wolf_attack, hit, react and bump give Wolf_hitreaction, climb, vault, window and fence give Wolf_climb, death gives Wolf_death, and movement gives the walk or run clip.
- `enforceRig` runs at every track start. It removes the twist bones, the reparent bindings and the counter-rotation bone, which the wolf skeleton cannot use.
- `WolfRigPatch` only hooks the player version of `onAnimPlayerCreated`. A zombie gets the base-class setup (twist bones, counter rotation) with no wolf cleanup at creation. We rely on `enforceRig` to clean it up when the first track starts. This is the weakest point in the plan.
- `Main.java` already lists `IsoZombie` among the retransformed classes, so adding a zombie hook is possible.
- `CrinosCosmetics` puts the Crinos head, digitigrade legs and tail on a character. `setCrinosCosmeticsScaled` is the entry point.

## Recommended pipeline

| Form | Clips | Visual | Pace |
|---|---|---|---|
| Crinos (Berserker) | Human Bob_* | Crinos head and legs through `setCrinosCosmeticsScaled` | 0.95 |
| Hispo | Wolf_* through `setWolf` | Wolf model | 1.00 |
| Lupus | Wolf_* through `setWolf` | Wolf model | 1.05 |

The pace values are in `S.VARIANTS` in `WTAGarouSavage.lua`. They are starting guesses.

## Movement speed

1. The brain sets the variable `WTASavagePace` to the form's pace (`B.setPace` in `WTAGarouSavageBrain.lua`).
2. Our movement nodes in `42/media/AnimSets/zombie/{walktoward,pathfind,lunge}` (and the network versions) use `WTASavagePace` as their speed scale and take forward motion from the clip root (Y axis). Looping is on. `tools/gen_savage_animsets.py` writes these files.
3. The zombie's own `speedMod` and `walkType` can also be set from Lua if the clip speed alone is not enough. The engine code sets a fixed 0.08 per tick when `speedType` is 1, and otherwise multiplies the zombie speed by `speedMod`.

## Attacks

- The attack nodes are gated by our variable and play the form's clip. Hispo and Lupus map to Wolf_attack through the Java swap. Crinos plays a human clip.
- A `WTASavageHit` event sits at about a quarter of the way through the clip. Lua listens for it and applies the hit and the savage bite chance.
- The alternative is A-Life's bump-state one-shot, which fires the hit from events inside a bumped node. Use it if the attack nodes do not fire reliably.

## Sounds

- Each form has voice sets in `S.VOICE`. Wolf forms use wolf growls and howls, Crinos uses the Berserker voice.
- The server plays sounds with `addSound` so nearby players and zombies hear them. Footstep events in the movement nodes use the standard footstep event names.
- Each voice set has `growl`, `attack` and `hurt` sounds as well. The Lua brain sends a growl cue (`Bark` command with `growl = true`) every 3 to 7 seconds in a fight; the server relays it to clients as a sound with no `addSound`.
- Zombie vocals are replaced in Java (`SavageRuntime`, `SavageVoicePatch`, `SavageBitePatch`, `HurtVoicePatch`). `B.setPace` marks each savage with `WTAGarouJava.markSavage(zombie, growl, attack, hurt)`. For a marked zombie, `IsoZombie.updateVocalProperties` is skipped (and any running moan stopped), `getBiteSoundName` returns the attack sound and `playHurtSound` plays the hurt sound.
- `IsoZombie.setTurnAlertedValues` is skipped for marked zombies, so the alerted turn (2.7 s vanilla `Zombie_Turn*_Alerted` clips) never starts. Without Java, `B.leaveTurn` returns a zombie in the `turnalerted` state to idle, as Bandits does.

## Not verified

1. The wolf model and Crinos cosmetics on a zombie. The code logs once per zombie when it calls them.
2. Whether `enforceRig` is enough on a zombie, or a zombie rig hook is needed.
3. Whether Wolf_* clips play correctly on a zombie, and whether the shared pose cache causes any odd look (identical poses, frozen poses).
4. The exact attack clip names and the hit frame.
5. Whether the `WTASavagePace` variable really changes travel speed, or only clip speed.
6. Whether a zombie spawned with no outfit works.
7. Sound names and ranges.

## Test plan

1. Summon one of each form with `WTAGarou.Savage.Director.debugSummon(getPlayer(), {"Lupus","Hispo"})` and add Crinos in the list.
2. Check the log for the once-per-zombie lines from the wolf and Crinos calls.
3. Watch idle, walk, chase, attack, hit reaction, climb a fence and death for each form.
4. Compare travel speed over a fixed distance for each form against the pace values.
5. If a wolf looks wrong, turn off the shared-skeleton animation debug option and compare.
6. Repeat in multiplayer with a second player watching.

## Rolled wolf on a turn (root kept)

Vanilla zombie nodes (`turnalerted`, `staggerback`, `bumped` and others) set their deferred bone to the skinned `Bip01` root. The player gait clips use the separate `Translation_Data` marker, so they never hit this. When the wolf clip is built for a `Bip01` node, the normal build hands the wolf the human root, rotation included. The human root and the wolf root do not share an orientation, so the wolf rolled about its length axis and sank into the floor. This is the same cause as the chair-sit tilt (0.4.25) and the corpse put-down roll (0.4.38); those were fixed by keeping the wolf root for those clips only.

For savage wolves, `WolfRuntime.beginTrack` now passes `keepWolfRoot` to `WolfPlayerClips.adapt` when the node defers on `Bip01`, the host is a marked savage, and the clip is not a lying, sitting or corpse clip. The derived clip keeps the wolf's own root rotation and adds the human root's travel to the wolf root's position (root keys are added at the human key times so the travel runs to the end of the clip). Deferred rotation is turned off for that track, so the zombie turns by its normal angle step. Player wolves and ordinary zombies go through the old path unchanged. Console line: `[WTAGarou Java] savage root kept: <clip> -> <wolf clip>`.
