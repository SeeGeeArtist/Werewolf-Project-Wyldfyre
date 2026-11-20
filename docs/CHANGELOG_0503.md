# Werewolf: Project Wyldfyre 0.5.3

Lua and audio hotfix. The Java JAR and signature are unchanged.

## Furniture pick-up UI and rotation restored

Reported on Steam Workshop and confirmed in singleplayer: the furniture pick-up info window did not appear and furniture could not be rotated while the mod was active.

Cause: `WTAGarouSmokeVeil` kept a full-screen `ISUIElement` registered with `visible = true` even when its alpha was `0`. Project Zomboid's `UIElement.isMouseOver()` checks visibility and bounds while ignoring `consumeMouseEvents`, so `isMouseOverUI()` returned `true` everywhere on screen and suppressed `ISMoveableInfoWindow` and `ISMoveableCursor` rotation.

Now the smoke veil stays hidden (`setVisible(false)`) until a player enters silver smoke, and hides itself again once the fade-out finishes. Confirmed in game.

## Build 42.22 ALICE webbing reload guard

Observed in Build 42.22.2: reloading shotguns, revolvers, or other non-magazine firearms while wearing an ALICE belt and suspenders or chest rig (without a bandolier in the ammo-strap slot) threw a `nil` indexing error in `ISReloadWeaponAction.setReloadSpeed` and spammed `update` errors.

Cause: Build 42.22 added `RELOAD_FAST_MAGAZINES` to the outer fast-reload check in `ISReloadWeaponAction.setReloadSpeed` without checking whether an ammo strap is worn before reading `strap:getClothingItemName()` on non-magazine firearms.

`WTAGarou.SilverAmmo.installReloadSpeedGuard` now guards `ISReloadWeaponAction.setReloadSpeed` for both ordinary and silver-round reloads while keeping the Build 42.22 magazine reload speed bonus intact. Confirmed in game.

## Audio

- Swapped the Crinos bark roar (`WTAGarou_Crinos_Roar_Bark_03.ogg`) and Crinos shift (`WTAGarou_Crinos_Shift.ogg`) sound files so each plays on its intended cue.
