# 0.5.4: Cursed Werewolf

One mod, two kinds of werewolf. The host picks which ones a server allows.

## Host settings (Sandbox > WTAGarou)

| Setting | Default | What it does |
|---|---|---|
| Allow Werewolf trait | on | Garou can be picked at creation or by opt-in. Off: existing Garou characters stop working as werewolves. |
| Allow Cursed Werewolf trait | on | Same, for the cursed kind. |
| Allow lycanthropy transmission | on | Cursed bites can spread the curse. Only works when the cursed trait is allowed. |
| Lycanthropy bite chance | 25 | Percent chance that a wounding cursed attack becomes a bite. |
| Allow Selene's pact (Knox cure) | on | Humans with the real Knox virus at 60% or higher moonlight get a one-time offer to trade Knox for lycanthropy. Requires the cursed trait setting. |
| Allow moonlit tainted water curse | on | Drinking directly from tainted natural water (puddle, river, lake) at 60% or higher moonlight inflicts hidden lycanthropy. Requires the cursed trait setting. |

- WoD-style server: cursed off. Hollywood-style server: Garou off.
- With both traits allowed, picking one hides the other on the trait list.
- Garou never give or catch lycanthropy, whatever the settings say.

## The cursed werewolf

- Trait cost -4. Excludes the Werewolf trait. Icon: trait_cursed.png.
- Rage comes only from moonlight: open sky, or next to an exterior opening. Daylight gives nothing. Fear, damage, hits and howls give nothing.
- Clear full moon, deepest night, full infection: 0 to 100 in about 30 seconds (`WTAGarou.Cursed.MOON_GAIN_PER_SECOND`).
- At 100 Rage the normal countdown runs (10 s, shortened by each Resist). It ends in the selected form, at no Rage cost.
- The form buttons and radial slices only pick the form: Crinos (default), Hispo or Lupus. There is no Human or Near-Human button or slice, because a cursed werewolf never shifts at will.
- If you pick a form while the countdown is running, the change starts at once instead of waiting for the timer. Picking when no countdown is running only sets the form. Resist before you pick if you want to stay human.
- A forced change cannot be cancelled. Escape and B do nothing to it, and only death ends it. This covers every cursed change, a born Garou's forced Crinos, and the return to human at 0 Rage. If the game still drops the channel, the client puts it back, and if that fails the server finishes the change by itself after about 6 seconds. The countdown and the Rage panel then work as usual.
- Drain in the wolf forms: Crinos uses the Garou Crinos drain (1/s, plus one more every 90 s held). Hispo and Lupus drain 1/s. At 0 the character returns to human.
- Human form does not drain (`HOMID_DRAIN_PER_SECOND = 0`). Rage gathered in human form stays until the beast spends it.
- Startup asks for the coat only. No Origin (always human-born), no auspice, no baseline or bracket. Tail and Wolf Gear stay changeable.
- Howl plays its sound only. It does not change Rage.
- Silver, regeneration and the Knox purge work the same as for Garou.

## Resolve for the cursed

- Kept: Resist, the Resist countdown curve, Resist XP (the only way to train it), and the Crinos sprint knockdown, roar stagger and door charge.
- Adapted: each level makes the wolf forms drain Rage 1% faster (the Garou contentment bonus has no cursed counterpart).
- Removed: the shift buffer and voluntary-shift XP (there are no voluntary shifts).

## The bite

1. A cursed werewolf in Crinos, Hispo or Lupus wounds another player with an attack.
2. The hit is checked where zombie bites are decided: the server in multiplayer, the local game in single player.
3. If the hit caused a wound and the roll passes, the first wounded part becomes a bite. It carries no Knox virus. A part that already had Knox keeps it.
4. The curse grows in the background. Moon Rage gain starts at 0 and reaches full strength over the game's Knox mortality time for that player (48 game hours if the engine gives none).
5. Nothing shows until the infection is complete or the first forced change. Then the Cursed Werewolf trait is added and the Rage panel and guide open.

## Opt-in for existing characters

- One kind allowed: the usual Yes/No offer for that kind.
- Both kinds allowed: three buttons, Werewolf / Cursed Werewolf / Stay Human. (Not yet tried on a controller.)
- A character that already has either trait, or a bite, is never offered.
- The chosen kind is saved. Reconnect repair only puts back a kind the host still allows.

## Stealth change

- Glabro footsteps are now 1.25x Homid (they were the same). Hispo is about a barefoot human, so Glabro is now a little louder than Hispo.

## Berzerker shift sound

- A completed Berzerker shift (chosen or forced) now reaches 20 tiles for both players and zombies.
- Players: the WTAGarou_CrinosShift sound is audible to 20 tiles (was 35).
- Zombies: the server (or the local game in single player) adds a 20-tile world noise when the shift lands. Before this, the shift made no zombie noise at all. Tune it with `WTAGarou.CrinosShiftBurst.NOISE_RADIUS`.
- The Q roar is unchanged: 45 tiles standing, 9 crouched.

## Guide

- Cursed characters get the Cursed Werewolf Guide. It has its own pages, plus the Garou clothes and silver pages (the traps page drops its Glabro line).
- Each guide has its own "Don't show again" flag.

## Debug chat commands (admin or single player)

- `/garou cursed`, `/garou uncursed`: add or remove the Cursed Werewolf trait.
- `/garou bite [hours]`: infect yourself. Hours sets the ramp; leave it out for Knox timing.
- `/garou spoofbite [hours]`: a fake cursed werewolf attacks you once a second. Each attack scratches a fresh body part (no Knox) and goes through the real bite check: wound found, bite roll at the host's chance, bite, hidden infection, sync to your client. It stops on the bite, after 60 attacks, or on `/garou spoofbite stop`. Hours sets the ramp. In multiplayer it runs on the server, so one client on a dedicated server tests the server side.
- `/garou cure`: clear the infection, the Cursed Werewolf trait, and any Selene's pact decision, so you can test bites, the pact, or tainted water again.
- `/garou knox [off]`: apply (or clear) a real Knox zombie infection on a non-werewolf character to test Selene's pact.
- `/garou info`: prints trait state, moon exposure (`nightMoon` and `moon`), Knox status, pact decision, and lycanthropy source/progress.
- Not covered by the spoof: whether a real player-vs-player hit reaches the server (that needs two clients and PvP on).

## Status

- Static tests pass (`bash tests/run.sh`).
- Nothing in this update has been tested in game yet.

## 0.5.5 changes

### The cursed trait's companion traits
The cursed werewolf trait now comes with Fast Healer, Hearty Appetite and Cat's Eyes, the same as the Garou trait. This holds whether you pick it at character creation, opt in on an existing character, or catch it from a bite. Slow Healer and Light Eater never block it. Picking the curse at character creation removes them, and you lose the points they gave. A bite or opt-in removes them too. The Werewolf (Garou) trait now works the same way, and also replaces Weak, Feeble, Obese, Unfit, Asthmatic, Illiterate and Very Underweight. Before 0.5.5 any of those nine traits hid the Werewolf trait from the list. While a werewolf trait is picked, the traits it replaces stay off the list. This is done in client/WTAGarouTraitSettings.lua; the trait scripts no longer block them. Removing the cursed trait removes only the cursed trait.

### Rage falling in human form
There are two ways Rage can fall in human form. Switch between them with `/garou cursedrage threshold` or `/garou cursedrage constant`. With no word after it, the command flips to the other way.

- threshold (the default): Rage holds while you stand in moonlight above 20 percent. After 6 seconds out of the moon it starts to fall, speeding up over 4 seconds to 0.25 per second. 2 seconds back in the moon stops the fall.
- constant: Rage always falls by 0.05 per second, and the moon fills it faster than that.

The numbers are in `WTAGarou.Cursed.DESCENT` (WTAGarouDefinitions.lua). The cursed guide and the human-form tooltip describe whichever way is active.

### Rage follows game speed
Rage rises and falls with game speed for both kinds of werewolf, and stops while the game is paused. Countdowns and timers wait during a pause. This uses `getGameTime():getTrueMultiplier()`. One step is capped at 60 scaled seconds.

### Cursed shifts take 2 seconds
Every cursed change takes 2 seconds, into the beast and back, including the forced change at 100 Rage. At 0 Rage a cursed werewolf in wolf form goes back to human through a 2-second change. If that change is not confirmed in time, it falls back to an instant change.

### Hunter's Guide
Humans get their own guide, the Hunter's Guide. It opens once on a new character, and `/garou guide` opens it at any time. Each part only shows if the host allows it: born werewolves (Garou trait), cursed werewolves and the bite (cursed trait, plus the transmission setting), and silver crafting. If the host allows no werewolves, humans get no guide.

### Fixes
- The Resolve tooltip warnings in the console came from a "%" sign in the translation text. The game reads "%" as a format code. The text now says "percent".
- Holding Ctrl in a solo `-debug` game crashes inside vanilla debug code (`NetworkPlayerAI.checkDebugInput`), not in this mod. Lua cannot catch it. Play without `-debug` or don't hold Ctrl there.
- The cursed strip tooltip and cursed guide no longer name Near-Human or Glabro. The Rage arrows are back on the cursed Rage bar.

## 0.5.6 changes

### Universal moon exposure
Nighttime moon exposure (`nightMoonExposure`, `0.0` to `1.0`) is now calculated on the server every 0.5 seconds for every player, including ordinary humans. Plain humans mirror it in `moonExposure`; born Garou keep their existing `0.25` daytime floor in `moonExposure` while `nightMoonExposure` tracks true night moonlight.

### Selene's pact (Knox virus bargain)
When `AllowLycanthropyPact` (and `AllowCursedTrait`) is on, an ordinary human carrying the real Knox virus (`BodyDamage:isInfected()` or `BodyPart:IsInfected()`, never fake/hypochondriac sickness) who reaches `>= 0.60` moon exposure receives a one-time modal offer (`WTAGarouPact.lua`):
- Step 1 uses archaic English with **Accept** and **Refuse**.
- Step 2 explains the consequences in plain English ending with `Are you sure?`, with **Yes** (confirms) and **No** (returns to Step 1).
- Confirming **Accept** clears the Knox virus flags, mortality timers, and `ZOMBIE_INFECTION` / `ZOMBIE_FEVER` stats while leaving physical wounds untouched, starts the hidden immature lycanthropy ramp (`source = "pact"`), and privately plays the short shift-completion whoosh (`WTAGarou_FormShiftEnd`). The player still waits for hidden moon Rage to hit 100 (First Change) or the full incubation window to mature.
- Confirming **Refuse** records `knoxPactDecision = "refused"` for that character and leaves the Knox virus fatal with no further prompts.

### Moonlit tainted natural water curse
When `AllowLycanthropyWater` (and `AllowCursedTrait`) is on, wrapping `ISTakeWaterAction` checks direct drinking (`self.item == nil`) on completion:
- Triggers only for non-werewolf humans with no active lycanthropy when drinking directly from a tainted natural ground water source (rain puddles via `getPuddlesInGround() > 0` or exterior `blends_natural` river/lake/pond tiles — excluding bottles/containers, sinks, toilets, bathtubs, wells, rain barrels, and dropped pots) while moon exposure is `>= 0.60`.
- Starts hidden immature lycanthropy (`source = "water"`), privately plays `WTAGarou_FormShiftEnd`, and displays the overhead message `"The moon seems brighter now"` as the sole visible/audible cue until maturation or First Change.

### Guide & reveal polish
- `LycanthropyRevealed` now gives source-specific text when the curse matures (`bite`, `pact`, or `water`).
- The Hunter's Guide `"The bite"` page and Cursed Guide `"The bite"` page append folklore hints for Selene's pact and moonlit tainted water only when their respective Sandbox toggles are enabled.

## 0.5.7: Startup cosmetic toggles, tights hiding, vehicle moonlight, and Cursed Resolve tooltips

- **Berzerker lower-body clothing coverage** (`CrinosCosmetics.java`): `isLegwearLocation` now also hides `base:underwearextra1` / `base:underwearextra2` (worn tights such as `Tights - Transparent (Worn)`), `shortsshort`, and calf/knee/thigh/gaiter slots while digitigrade legs are active.
- **Non-locked Startup cosmetic rows** (`WTAGarouWolfCoats.lua`, `WTAGarouWolfCoat.lua`, `WTAGarouWolfCoatServer.lua`, `WTAGarouVisual.lua`, `WTAGarouVisualSync*.lua`):
  - **Berzerker Tail**: defaults ON (`Tail` / `No tail`).
  - **Berzerker Legs**: defaults ON (`Digitigrade` / `Human legs`). Switching to `Human legs` passes `legs = ""` to Java so vanilla human legs, footwear, and lower-body clothing stay visible in Berzerker.
  - **Near-Human Head** (born Garou only): defaults OFF (`Human head` / `Wolf head`). Switching to `Wolf head` enables the Berzerker wolf-head cosmetic profile in `Glabro` with human legs (`"", ""`).
- **Vehicle moonlight exposure** (`WTAGarouResolve.lua`): `MoonSkyAccess` checks `player:getVehicle()` first (`getSquare` -> `getCurrentSquare` -> `getCell():getGridSquare`) so seated players in cars on open outdoor tiles still receive full moonlight exposure.
- **Cursed Resolve skill tooltips** (`WTAGarouResolve.lua`, `WTAGarouSkillTooltip.lua`): hovering Resolve in the Skills panel as a Cursed Werewolf replaces voluntary Crinos window and baseline-pull lines with resist-only training and the `+1%` per-level beast-form Rage drain bonus.
- **ZBS JAR re-signing**: `WTAGarouVisuals.jar` was rebuilt at `0.5.7`; run `python WTAGarou/tools/sign_jar_zbs.py sign` locally with your existing `~/.zbs/wtagarou-ed25519.pem` key before launching or uploading so `WTAGarouVisuals.jar.zbs` matches the new JAR bytes.


