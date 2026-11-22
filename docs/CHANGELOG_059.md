# Werewolf: Project Wyldfyre 0.5.9 — The Lycanthropy Update

Adds Cursed Werewolves, three toggleable lycanthropy transmission methods, animated metamorphosis gore erosion and scale-weighted shift blood splatters, tailored Hunter's Guides, non-locked beast cosmetic toggles, per-form wolf-head pivot scaling, and born-Garou / Cursed shift and Rage refinements. Rebuilds `WTAGarouVisuals.jar`.

## Cursed Werewolves

- Added the **Cursed Werewolf** negative trait (`-4` points; includes Fast Healer, Hearty Appetite, and Cat's Eyes).
- **Moon-only Rage**: only moonlight raises Cursed Rage (about 30 seconds from 0 to 100 under a clear full moon at full curse strength, including while seated in a vehicle on an open tile). Out of bright moonlight in human form, Rage holds briefly and then settles.
- **Forced changes only**: no voluntary shifting and no Near-Human (`Glabro`) form. Players select which beast emerges at 100 Rage (**Berzerker**, **Near-Wolf**, or **Wolf**). Shifts in and out channel for 2 seconds, returning to human at 0 Rage.
- **Resist and Resolve**: resisting the 100-Rage countdown trains Resolve, unlocking the Crinos zombie charge, roar stagger, and wooden-door smash while increasing beast-form Rage drain by 1 percent per level. Skills-panel Resolve tooltips adapt automatically for cursed werewolves.
- Added a dedicated **Cursed Werewolf Guide**, coat-only Startup lock, and three-way existing-character opt-in (**Werewolf**, **Cursed Werewolf**, or **Stay Human**) governed by Sandbox rules.

## Lycanthropy Transmission

Each transmission path has its own Sandbox toggle in `Sandbox > WTAGarou`:

- **Cursed werewolf bites**: wounding beast-form attacks from a cursed werewolf have a configurable chance (25 percent default) to inflict a Knox-free bite that starts hidden incubation.
- **Selene's pact**: a human infected with the real Knox virus who enters 60 percent or brighter moonlight receives a one-time two-step offer to purge the undead virus (keeping physical wounds) in exchange for hidden lycanthropy.
- **Moonlit tainted water**: drinking directly from a tainted natural water source (puddle, river, or lake; not a filled container or plumbed fixture) under 60 percent or brighter moonlight applies hidden lycanthropy with the shift whoosh and overhead message `"The moon seems brighter now"`.

Immature lycanthropy stays hidden while moon sensitivity scales over the Knox mortality window (48 hours default) until maturity or a 100-Rage First Change reveals the trait and UI. Born Garou never give or catch lycanthropy.

## Startup Beast Cosmetics and Head Scaling

- **Berzerker Tail**: now defaults **On** (`Tail` / `No tail`).
- **Berzerker Legs**: toggle between **Digitigrade** (default; hides lower-body clothing and footwear, including worn tights and lower-leg armor) and **Human legs** (keeps human legs, footwear, and lower-body clothing visible).
- **Near-Human Head** (born Garou): toggle between **Human head** (default; composites coat-matched `WTAGarou_CrinosBody_*` fur over vanilla human skin while keeping the human face, hair, eyewear, makeup, and `1.0x` hats intact) and **Wolf head** (Berzerker form remains unchanged).
- Added per-form `wolfHeadScale` in `WTAGarouDefinitions.lua` (`Glabro = 0.62`, `Crinos = 0.60`, live-reloadable via `/garou reload`), scaling both `WTAGarou_CrinosHead` and rigid `Bip01_Head` headwear around `Bip01_Head` together.
- Changing `Berzerker Tail`, `Berzerker Legs`, or `Near-Human Head` plays `WTAGarou_FormShiftEnd` with a 1-second cooldown (`Wolf Gear` stays silent).

## Metamorphosis Gore and Shift Blood

- **Animated noise-erosion coating (`WTAGarou.ShiftGore`)**: 12-step domain-warped dark-red blotchy textures (`WTAGarou_ShiftGore_01..12` for human/biped UV and `WTAGarou_ShiftGoreWolf_01..12` for wolf UV) erode in over the second half of the shift channel (`IN_FRACTION = 0.5`, scaled to channel duration) across all forms and beast sub-parts (human skin, Near-Human fur-over-skin, Berzerker body + static wolf head + digitigrade legs + tail, and quadruped wolf coats while leaving worn clothing untouched), hold Step 12 across the form swap, and erode out over `1.0` second flat after completion or cancellation for both born Garou and Cursed Werewolves (pause- and game-speed-aware, synced via `VisualSnapshot` to remote observers).
- **Scale-weighted physics blood splatters (`WTAGarou.ShiftBlood`)**: completed shifts fling radial invisible-sprite `IsoZombieGiblets` physics droplets plus floor and wall splatters (`ShiftBlood.HEAVY` when `target.modelScale > previous.modelScale`, `ShiftBlood.LIGHT` when scaling down), scaled by Sandbox `BloodLevel` and suppressed when `BloodLevel == None` or seated in a vehicle.

## Other Changes and Fixes

- Added a human **Hunter's Guide** tailored to the server's active werewolf and curse settings (`/garou guide`).
- Selecting **Werewolf** or **Cursed Werewolf** at character creation automatically clears conflicting traits instead of hiding the werewolf traits.
- Born Garou 0-Rage depleted reverts now channel over 2 seconds by default (`Rage.DEPLETED_SHIFT_SECONDS = 2`) with fallback if unconfirmed.
- Rage ticks and timers now scale with game speed and pause cleanly while paused.
- Nighttime moon exposure is now tracked for all players, including seated vehicle occupants on unroofed tiles.
- Completed Crinos shifts now carry 20 tiles for both players and zombies (down from 35 tiles for players).
- Near-Human (`Glabro`) footsteps are now `1.25x` louder than Human.
- Fixed `%` format warnings in Resolve and Sandbox tooltips.
