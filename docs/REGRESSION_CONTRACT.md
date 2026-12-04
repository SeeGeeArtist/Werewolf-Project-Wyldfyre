# Shifting and HUD regression contract

## Savage turning, attacks and beast-form voices (next update)

Form groups used by the code: natural forms are Homid and Lupus; supernatural forms are Glabro, Crinos and Hispo; beast forms are Crinos, Hispo and Lupus; humanoid forms are Glabro and Homid; quadruped forms are Hispo and Lupus.

- Beast-form players (a form with a voice profile: Lupus, Hispo, Crinos) get growls and barks in place of human pain, cough, sneeze, effort and death voices (Java `BeastVoicePatch`, `HurtVoicePatch`). Glabro and Homid have no voice profile and are untouched.
- Beast voice loudness (`BeastVoiceRuntime.kind`): subtle names (breathing, Exercise, Sigh*, SneezeLight, MuffledCough, FreezeShiver, Smoke, LureTsk, ApplyBandage, ClimbWindow, JumpLow) play `WTAGarou_WolfSniff` for Lupus/Hispo; PainMoodle, CorpseLowEffort, CorpseDragging and unknown names play the form growl; PainFrom*, Death*, SneezeHeavy, LureCmon, JumpHigh bark (pain gate); Cough, Melee*, CorpseHighEffort growl. Crinos always growls. Each name is logged once as `[WTAGarou Java][BeastVoice]`. Checked by SavageVoiceTest.
- Pain from the Lua pain bark and from the engine hurt voice share one 1.2 s gate (`claimPain`), so a hit makes one sound.
- Savages (zombies marked by `B.setPace`) skip `setTurnAlertedValues` and `updateVocalProperties`, and use form sounds for bite and hurt. Ordinary zombies are untouched.
- A savage within reach of a player with no strike for 3.5 s strikes directly, never at a player in a vehicle. The server still checks range, god mode and armour.
- Locked: the Q shout, the Lua pain trigger rules (`PAIN_TYPES`, wound count), shift sounds, silver cues and everything about the player forms is unchanged.
- Regression checklist: Q shout in each beast form; pain bark when hit in Lupus, Hispo and Crinos (one sound, no human voice); cough and sneeze in a beast form and in Glabro and Homid; a zombie moans normally; a savage never plays a zombie moan; Wolf and Near-Wolf turn without the slow pivot; a savage pack wounds a player within a few seconds.
- Unverified in game: all of it. The Java jar must be signed again after the rebuild.

## ALICE webbing & non-magazine reload guard: 0.5.3

- Observed in Build 42.22.2 (`console.txt` after `/garou firearmkit`): reloading a
  shotgun with ordinary shells while wearing `Base.Bag_ALICE_BeltSus` (without an
  `AMMO_STRAP` bandolier) threw `attempted index: getClothingItemName of non-table:
  null` at `ISReloadWeaponAction.lua:100` (`setReloadSpeed`), aborting `initVars()`
  before `self.ammoCount` was set and repeating `__sub not defined for operands in
  update` at `ISReloadWeaponAction.lua:13` every frame.
- Cause: vanilla Build 42.22 regression (TIS forum bug #102797), not silver-round
  bookkeeping. Build 42.22 added `RELOAD_FAST_MAGAZINES` to the outer `reloadFast`
  gate in `ISReloadWeaponAction.setReloadSpeed`, entering the branch when `strap`
  (`character:getWornItem(ItemBodyLocation.AMMO_STRAP)`) is `nil` and indexing
  `strap:getClothingItemName()` on lines 100/102 for shotguns and non-magazine
  bullet firearms. Also affects `WTAGarouLoadSilverAction:initVars()` and other
  timed actions that call `ISReloadWeaponAction.setReloadSpeed`.
- Rule: `WTAGarou.SilverAmmo.installReloadSpeedGuard` wraps
  `ISReloadWeaponAction.setReloadSpeed` at shared load time (via
  `WTAGarouSilverLoadActions.lua` for SP, client, and dedicated server) and on
  `OnGameStart`. It delegates to vanilla whenever `AMMO_STRAP` is occupied, no gun
  is in primary hand, the gun is magazine-fed (preserving ALICE webbing's +15%
  magazine bonus), or the matching `RELOAD_FAST_SHELLS` / `RELOAD_FAST_BULLETS` tag
  short-circuits before `strap:getClothingItemName()`; otherwise it computes the
  no-strap `ReloadSpeed` cleanly without Kahlua `pcall` stack traces. Covered by
  `silver_load_actions_test`. Confirmed in game (November 19).

## Smoke veil & furniture UI: 0.5.3

- Reported on Workshop and reproduced in singleplayer on mouse and keyboard:
  `ISMoveableInfoWindow` (the furniture pick-up info window) never rendered and
  furniture rotation (`ISMoveableCursor` in `"rotate"` mode) failed silently.
- Cause: `WTAGarouSmokeVeil` registered a permanent full-screen `ISUIElement`
  with `visible = true` even when `alpha == 0`. `UIElement.isMouseOver()`
  checks `isVisible()` and screen bounds while ignoring `consumeMouseEvents`,
  forcing vanilla `isMouseOverUI()` to return `true` across the entire screen.
- Rule: `WTAGarouSmokeVeil`'s UI element must start hidden (`setVisible(false)`),
  become visible only on `V.touch()` when a player inhales silver smoke, and
  call `setVisible(false)` once `V.shouldShow()` clears after fade-out.
  Covered by `smoke_veil_test`. Confirmed in game (November 19).

## Human players: 0.5.2

- Reported November 9 (hosted game): a human player's clothes fell off while
  walking. Cause: the server Rage sweep had no trait check, so a human's
  hidden Rage forced Crinos and the server strip ran on her.
- Rule: no Rage, countdown, forced shift, strip, melee surplus, damage
  refund, regeneration or werewolf command for a player without the
  Werewolf trait. Debug* admin commands stay allowed. WTAGarou.AddRage is a
  no-op for humans. Leftover state is reset once (WTAGarou.ClearHumanState).
- Covered by rage_engine_test (human block) and witness_server_test. Not yet
  playtested.
- User request (same day): FormData.meleeDamage and unarmedDamageBonus are
  replaced by a flat FormData.meleeBonus per landed melee hit, armed or
  unarmed: Homid 0, Glabro 0.5, Crinos 1.0, Hispo 0.75, Lupus 0.15 (the old
  armed surplus, mult - 1). Firearms get nothing. modData key
  WTAGarou_MeleeBonus; the old MeleeMult/UnarmedBonus keys are cleared.
  Covered by door_charge_test. Not yet playtested.
- User request November 10: Resolve.UNLOCK = CROWD_CHARGE 0, ROAR_STAGGER 1,
  DOOR_CHARGE 2 (was 1/2/3). CROWD_CHARGE_LIMIT {0=3, 5=4, 8=5} and
  ROAR_FORCE {1=1.0, 6=1.5, 10=2.0}. Level 3 has passives only. IG_UI.json
  regenerated from Resolve.text. Covered by resolve_test, door_charge_test,
  crinos_burst_test, visual_test, wyrm_tutorial_test. Not yet playtested.

## 0.5.1 follow-up: November 8 hosted report

- User-confirmed: the multiplayer shift-scale sync works for observers
  (slightly jittery, accepted as fine).
- User request: daytime moon pull at noon is a quarter of the night pull
  (MoonLight.DAY_SHARE 0.5 -> 0.25). Night values are unchanged.
- User-confirmed November 8: raw meat now produces the Full moodle, which
  disappears after about one or two minutes in the reported test. Accepted
  by the user; preserve this behavior and do not retune the timer.
  WTAGarouRawFood now clears the food's raw-danger flag
  only while the server eats an eligible meal, then restores it.
- Original cause: raw meat never showed the Full moodle. This is the
  vanilla 42.21 rule: BodyDamage.JustAteFood sets HealthFromFoodTimer to 0
  for dangerous uncooked food, and the Full moodle reads that timer. Hunger
  itself still drops. Before this fix, the raw-food immunity only restored poison.

## Multiplayer shift-size hotfix: 0.5.1

- Target: other players see gradual shift scaling and cancellation recovery.
- Confirmed baseline: the user likes the local 75% effect and kept it. Fresh
  raw meat sickness is fixed in their multiplayer playtest. Do not change
  those systems or infer that the new observer effect has been playtested.
- Must remain untouched: shift approval, timings, costs, XP, abilities,
  cancellation rules, local interpolation, model/gear selection, Java JAR,
  signature, and the user's Steam stage and page text.
- The server issues a fresh cosmetic token for each accepted reservation.
  Clients send normalized timed-action progress, at most five times per
  second, plus one cancellation hint. The server validates the sending
  player, token, current reservation, form, trait, lifespan and progress.
  Client-supplied form, model, scale and owner fields are not used.
- Visual snapshots carry server-computed scale samples. Active updates are
  batched at five snapshots per second; observers interpolate every frame.
  Current samples cover late joins; sequence and token checks prevent old
  packets from replaying another shift. Local players are excluded.
- Cancels return over one second. Confirmed/forced forms restore exact normal
  scale. Death, trait loss, disconnect, ID reuse and stale updates clear the
  cosmetic effect. No observer path edits gameplay modData or actions.
- Static checks: sender, server, snapshot and renderer tests cover these
  paths, alongside the existing local effect and mechanics tests.
- Still needed: two updated clients on one updated hosted server, with one
  player watching the other complete a shift, cancel a shift, and shift
  back. Dedicated-server appearance remains untested.

## Shift-size effect: November 8

- User-confirmed November 8: the shift-size effect looks right at the 0.75
  setting (kept as the default), and fresh raw food no longer makes a Garou
  sick in multiplayer.

- Target: ease the current model 75% toward the destination form's scale
  during the actual timed-action progress. On cancel, ease from the reached
  size back to the current form's size over one real second.
- Confirmed working: the user now sees the shortened Resolve description
  after updating the installed mod copy, rather than only the local repo.
  The user also reports that the original 50% shift-size effect "looks great".
  That does not separately confirm every cancellation or multiplayer edge case.
- Tuning: `WTAGarou.ShiftScaleFraction = 0.75` in Definitions. Change it to
  `1.00` for full target size or `0.50` for the original effect, then use
  Reload defs. New channels read the new value; active ones keep their
  original endpoint. Cancellation still takes one second.
- Must remain untouched: shift durations, costs, Resolve XP and perks,
  cancellation rules, nil-animation handling, sound cues, model selection,
  server authority, the signed Java JAR and the user's Steam stage/text files.
- The effect is local to the shifting player's view, including each local
  split-screen player. Remote observer form snapshots remain unchanged.
- Hold the configured endpoint while waiting for completion. Confirmation or a
  forced form change restores the form's exact normal scale. Denial returns
  smoothly; a missing completion reply starts recovery after five seconds.
  Death/visual cleanup clears the effect. A replacement channel starts at
  the currently interpolated size, and stale action callbacks cannot own it.
- Verification: Lua state-machine and integration tests cover growth,
  shrinking, cancellation, repeat cancellation, replacement, completion,
  denial, missing replies, forced forms, death, and independent players.
  The 75%/100% settings and wolf equipment alignment still need live testing.

## Current follow-up: 0.5.0 (the Resolve update; not yet playtested)

Write-up: `docs/RESOLVE_0500.md` (the full channel formula lives there).

- Resolve passive perks (user request): each level reduces the linear
  resist penalty by 0.1 s, from 2 s to 1 s at level 10. The existing
  logarithmic tail and half-second floor remain; higher levels must never
  shorten a countdown at the same resist count. Each level boosts passive
  baseline pull by 1%, capped at +10%; total boosted pull is also capped
  at 95% of the character's initial Crinos drain, including Berserkers.
  The cap cannot rise with escalation. No changes to howling, baseline
  targets, nourishment/bracket/pause rules, XP, initial countdown or reset
  rules. These new perks are implemented but not live-confirmed.
- November 7 ship-prep report (user-confirmed): Resolve XP awards and the
  countdown/baseline perks work; the wrapped Wyrm Infection line looks good.
  Follow-up: the purge note drops its trailing "left" (it wrapped onto a line
  of its own), and the Resolve tooltip still showed a raw underscore key, so
  IG_UI.json now carries a main description plus one text per level (built
  from the live tables; the test compares them), and a client hook on
  ISSkillProgressBar:updateTooltip swaps any raw Resolve key for the same
  text. Other skills' tooltips are untouched. November 8: the level texts
  showed, but the main line still read "IGUI_perks_Resolve_Description"
  (B42.21 builds that key from the translated name, not the id); the hook
  now replaces any raw description key inside the Resolve tooltip. Changelog draft:
  `docs/CHANGELOG_0500.md`.
- November 7 hosted report (user-confirmed): the opt-in grant, moon
  exposure (fog, roofs, windows, doorways), the Resolve 0 roar gate and the
  Resolve 3 door charge all worked. Follow-up changes: Resolve XP goes through
  `addXpNoMultiplier` first (no trait-boost 25% cut, no sandbox multiplier),
  and Garou health-panel lines wrap inside the vanilla width instead of
  widening the panel. Award amounts, perk thresholds and every other tuning
  value are unchanged.
- Resist XP (user request, same day): every third resist in one streak gives
  8 Resolve XP (lowered from 25). The other resists give 3 (the shift amount), and only when
  the shift-XP cooldown is over; they restart that cooldown. The streak is
  the existing resist count, which resets when Rage drops below 95 or the
  character reaches Crinos.
- November 7 solo report: the user confirmed shifting and moonlight worked,
  and Resolve appeared in the skills panel, but with an untranslated name.
  This is not confirmation of every threshold, opening, XP effect or MP path.
  The uploaded solo console records the 50-Rage Crinos entry with a six-second
  channel, moon-adjusted shift timings and Resolve XP award messages. It also
  records repeated nil calls at `openingExposed`, line 171.
  Repair candidate: move only the three perk translation keys from UI.json
  to IG_UI.json, and replace the nonexistent B42.21 `getDoorFrameTo` with
  oriented DoorWallN/W property checks plus the existing collision guards.
  The previous test mock incorrectly supplied that nonexistent method.
  Shifting, exposure tuning, HUD, Java and opt-in are untouched. All 46 test
  suites pass locally; the repaired label and empty-doorway behavior need
  a full-restart playtest. Hosted opt-in is the user's next test.

- November 7 existing-character follow-up, not live-tested: a server-owned,
  saved Yes/No offer grants Werewolf plus Cat's Eyes, Fast Healer and Hearty
  Appetite without trait-point checks. `/garou trait` uses the same bundle;
  ordinary MP players use a self-only host-controlled opt-in, while all
  other debug permissions remain unchanged. Learned levels/XP and all
  existing Resolve/moon/HUD behavior stay untouched. See
  `docs/EXISTING_CHARACTER_OPT_IN_0500.md`.

- November 7 follow-up, still not live-tested: `BaselineRage` remains the
  permanent Startup choice. `EffectiveBaselineRage = chosen + 15 * exposure`
  (clamped to the Rage range) is used by contentment and Howl. Server samples
  exposure on Rage updates / Howl / accepted shift timing, and sends explicit
  `moonExposure` including zero. HUD bracket and identical white baseline
  symbol follow this value; yellow stays at Startup and is drawn last so it
  exactly covers white at zero exposure. Width, rates and Crinos thresholds
  are unchanged. `MoonSkyAccess` admits outdoors and the indoor tile directly
  beside an unbarricaded open exterior door or uncovered exterior window.
  Empty-doorway follow-up: with no door object present, `getDoorFrameTo`
  admits a bare exterior frame or a remaining frame after door removal,
  provided `isBlockedTo` is false in both directions. A closed/replacement
  door always takes precedence. No diagonals or room-wide spread; no
  inferred opening when the frame is also gone. Any door/window barricade
  blocks; empty frames must pass the engine collision checks.
  Covered-porch guard: direct outdoor exposure and the outdoor neighbour
  across every opening require `haveRoofFull() == false`, not merely
  `isOutside()`. A roofed exterior tile returns no exposure. Missing tile or
  roof state fails closed; player:isOutside alone is no longer a fallback.
  Indoor roofed tiles can still qualify through an opening to UNROOFED
  outside. Roof geometry itself needs live validation on the installed build.
  `MoonLight.OPENINGS=false` restores outside-only behaviour. Documented
  engine API signatures checked; actual edge/curtain/MP behaviour still
  needs a playtest. Tests cover pure exposure, server drift/Howl, packet
  routing/zero clearing and the exact marker geometry/draw order.
- Crinos Rage buffer (`WTAGarou.ShiftBuffer`): a shift INTO Crinos may start
  up to WIDTH (6) Rage short of the 55 floor, a shift OUT of Crinos up to 6
  above the lock (75; 55 Berzerker Origin). One second per Rage of distance,
  capped at MAX_SECONDS (6), added AFTER the moonlight cut. Outside the
  window the old `not_enough_rage` / `crinos_locked` refusals stand. The
  10 Rage cost is never buffered. Berzerker Origin has no entry floor, so
  no entry buffer. **Glabro and Hispo have no buffer** (floor = cost = 20,
  the user's decision: waiting is the buffer). `WTAGarou.ShiftAdmission`
  is the one admission path; the server no longer calls `CrinosLocked` /
  `RageRequired` directly for a request.
- Channel time (`WTAGarou.ShiftSeconds`), changed after 0.5.9: `max(0.25,
  (pair + base) * (1 - 0.25 * exposure)) + buffer`. `base` is
  `WTAGarou.ShiftBaseSeconds(resolveLevel)`: 3 s at Resolve 0, 2 s at 6,
  1.5 s at 10 (`Resolve.SHIFT_SECONDS`). The 0.4.61 Rage gradient and the 1 s
  Crinos snap are off (`TransformTime.GRADIENT` / `CRINOS_SNAP` = false) and
  can be switched back on. Forced changes (full-Rage Crinos, cursed change,
  0-Rage return) take `WTAGarou.ForcedShiftSeconds(level)`, the same base,
  with no buffer and no moon. `TransformTime.PAIR` / `PAIR_BERZERKER` are
  additive per-pair seconds, empty by default. Moonlight exposure =
  access x moon (getMoonFloat / 0.7) x sky x (1 - cloud) x (1 - fog), sky =
  DAY_SHARE (0.25 since 0.5.1; was 0.5) + 0.75 x night strength, so the moon pulls by day too; a
  missing climate API reads 0. Everything is snapshotted at TransformRequest.
- Resolve skill (`media/perks.txt`, `WTAGarou_Resolve` under a new
  `WTAGarou_Garou` category; names in UI.json). XP (server-validated,
  `WTAGarou.AwardResolve`): 25 per resisted running countdown, 3 per
  completed voluntary shift (5 into Crinos) at most once per 60 s, nothing
  for forced or cancelled shifts. Granted with `addXp` then `XP:AddXP`;
  `Resolve.CLIENT_APPLIES_XP` flips the grant to the owning client if MP
  sync fails. Levels: buffer window 6 + level (cap on the seconds stays 6).
  Unlocks: crowd charge at 1 (limit 3 / 4 at 5 / 5 at 8), roar stagger at 2
  (force 1.0 / 1.5 at 6 / 2.0 at 10), door charge at 3. Below the unlock
  the Java crowd charge is pushed with limit 0, the roar is noise only
  (`CrinosRoarResult no_resolve`), the door charge answers `no_resolve` and
  spends nothing. The completed-shift burst is NOT gated. Existing
  characters start at 0. `/garou resolve <n>` (DebugSetResolve) for tests.
  `WTAGarou.ResolveLevelOf(player)` is the one level read (tests override it).
- Wording: "True form" is "Origin" in every player-facing string; the saved
  key is still `trueForm`. Guide: pages "Shifting time" and "Resolve" sit
  after "Rage" (the Wyrm and silver pages moved two down; tests follow).
- Untouched on purpose: `Rage.DEPLETED_HOLD_S` (2 s before the 0-Rage forced
  return), the 3 s post-shift cooldown, the Resist countdown lengths, the
  Crinos drain, every Java file and the signature.
- Tests: `tests/resolve_test.lua` (in run.sh); rage_engine (buffer edges on
  the server path), crinos_burst (roar gate and force), door_charge (gate),
  visual (crowd charge by level, re-push on level change), wyrm_tutorial
  (new pages, shifted indexes).

## Previous follow-up: 0.4.83 (Oct 23 hosted playtest)

Write-up: `docs/PLAYTEST_FIXES_0483.md`.

- Crinos legs and tail (0.4.90/0.4.91): see the 0.4.67 section; everything
  about the parts is generated (`tools/build_crinos_parts.py`), nothing
  third-party. 0.4.91: the legs are UV-mapped on the VANILLA body atlas
  (leg islands + foot strips, claws on the author's claw dot at texel
  161.5/72.5 and its mirror), so `crinosLegs` is the coat's CrinosBody
  sheet again and there are no CrinosLegs_<Coat>.png files. The generated
  mesh is a BASE for the author's Blender sculpt: keep its UV islands and
  bone weights when re-exporting.
- Forced 0-Rage revert sound (0.4.92): `onForcedHomid` plays the bed and
  immediately runs the completed-channel end (bed fades 1 s under the
  `CHANNEL_END` whoosh). `FORCED_HOMID_SECONDS` > 0 delays the end instead,
  driven from `SS.update`; default 0.
- Crinos legs mesh (0.4.92): low-poly on purpose, 8 sides, rings only at
  anatomical landmarks (`LEG_RING_TS`), flat-shaded (unwelded, face
  normals), 924 triangles for both legs; knee front about +0.05, hock back
  about -0.10 (the envelope measured off the author's reference export).
  Do not smooth or subdivide it back into a tube. 0.4.93: the paw body is
  part of the leg loft (spline points 10-11, `PAW_T0`); four knuckled,
  asymmetric toes (III/IV long and forward, II/V short and back) rise to a
  knuckle above the paw top and slope to the ground; claws are ~7 mm
  wedges off the toe tips, UV'd on the claw dot, toes UV'd on the fur just
  above it (never on the dot). Hamstring stops above the knee, popliteal
  fossa hollowed, shin front straight under the cap. The author remodels
  the legs from this base in Blender; keep UVs and vertex groups.
- 0.4.94 Crinos parts are UNISEX and the author's own Blender models:
  `WTAGarou_CrinosLegs.glb` / `WTAGarou_CrinosTail.glb` (no `_M`/`_F`).
  Java `LEGS_MESH`/`TAIL_MESH` carry no sex suffix; `preloadParts` keeps
  its female flag for the Lua call signature and ignores it. The tail is
  UV-mapped on the WOLF atlas, so `crinosTail` is the coat's `Wolf_<Coat>`
  PNG (Java `valid(name,"Tail")` accepts `WTAGarou_Wolf_*`); no
  CrinosTail_<Coat> PNGs. `tools/build_crinos_parts.py` refuses to
  overwrite a GLB it did not generate (writes `.base.glb`, git-ignored)
  unless `--force`.
- Silver smoke (0.4.94): the dust burns the Head AND Neck parts
  (`SM.BREATH_PARTS`), announced once as "face and throat".
- Smoke veil (0.4.94): the vignette is `media/ui/WTAGarou/smoke_vignette.png`
  (512 px radial alpha, clear centre, solid by the edges) stretched over
  the screen with `drawTextureScaled`, tinted `V.EDGE`, at `alpha*0.98`;
  `MAX_ALPHA` 0.90. The ring fallback (14 bands over 48% of the short
  side, quadratic falloff) draws only when the texture is missing.
- `/garou sex` / test-panel "Swap sex (SP)" (0.4.94): flips the descriptor,
  `setFemale`, `resetModelNextFrame`, `Visual.refresh(player,true)`.
  Single player only; refused when `isClient()` (server owns the body).
- Server modData guard (0.4.95, `WTAGarouState.GetData`): on the server
  (`isServer()`), the WTAGarou table handed out for a player object is kept
  in a server-side map and re-pointed into `player:getModData()` whenever
  the table there is a different one. Vanilla `ISHotbar:savePosition()`
  calls `player:transmitModData()` on every hotbar refresh (each clothing
  change) and the server-side packet load replaces nested tables, so the
  server's state (crinosCountdownAt, resist timers, pendingForm, witnesses,
  crinosHeldSeconds...) was swapped for the client's RageSync mirror about
  once a second while stripping ("the timer kept resetting", Oct 26).
  Counted in `WTAGarou.ModDataClobbers`, logged for the first three and
  every 100th. Rule: the server never adopts a replaced table for a player
  object it has already served; `WTAGarou.ForgetServerData(player)` drops
  the entry. Clients and single player are unchanged.
- Seat compensation (0.4.95, `ClimbRuntime`): `PlayerOnBedState` and
  `PlayerSitOnFurnitureState` are both SITTING poses (resting on a bed
  sits on the mattress edge, feet on the floor - author's correction).
  The hook uses the PELVIS as the reference: want = -pelvisY (1 - 1/scale)
  would seat the pelvis at vanilla height, floor = -lowestFootY would keep
  the feet on the ground; a scaled body cannot have both, so the offset is
  the midpoint, with the drawn foot sink capped at `MAX_SINK` 0.08 m
  (Glabro: ~5 cm float / ~5 cm sink; Crinos: cap binds, 8 cm sink).
  `PlayerSitOnGroundState` is untouched. The pelvis-height sanity check is
  skipped for seats.
- Patch preload (0.4.98, `Main.main`): every `@Patch` target class is
  loaded before ZombieBuddy installs the advice, so load order (first mod
  pass at startup vs. after the main menu) no longer decides which patches
  apply. `PatchTargetsTest` fails when a new `@Patch` target is not in
  `Main.PATCH_TARGETS`. Expect `patch targets preloaded=N/N` in the console.
  See docs/PATCH_PRELOAD_0498.md.
- ZBS signing (0.4.97, `tools/sign_jar_zbs.py`): keygen/sign/verify for the
  ZombieBuddy sidecar `WTAGarouVisuals.jar.zbs` (Ed25519 over
  `ZBS:<SteamID64>:<sha256>`, three-line file, mirrors `ZBSVerifier`).
  Private key lives outside the repo (`~/.zbs/`); `workshop/ZBS_PUBLIC_KEY.txt`
  and `workshop/ZBS_STEAMID64.txt` are committed once the author signs. The
  staging checker verifies the sidecar against the jar (stale = failure,
  missing = warning). Every jar rebuild needs a re-sign by the author.
- Release copy (0.4.97): `42/mod.info` `description=` and
  `workshop/workshop.txt` carry the same one-paragraph summary;
  `workshop/STEAM_PAGE.bbcode.txt` is the full page (checker fails above
  8,000 characters); the trait text (`UI_trait_GarouDesc`) and the Werewolf
  Guide (10 pages: Startup "Who you are" second, "Paws, jaws and vehicles"
  fourth) describe shipped behaviour only. Dormant systems (witnesses,
  Infamy, Hunters, NPC-Garou tagging) are never advertised. Form
  descriptions stay one or two short sentences. `stage_workshop.bat`
  refreshes the staged `workshop.txt` only while its `id=` is empty.
  `publish_source_snapshot.sh --reset-history` makes the public repo a
  single-commit history (pre-0.4.90 snapshots held replaced donor files).
- Low-fence hop (0.4.96, `ClimbRuntime.hopOffset`): `ClimbOverFenceState`
  is only ever the hoppable fence (tall fences/walls are
  `ClimbOverWallState`, windows `ClimbThroughWindowState`). In the hop the
  hands swing above the rail while the feet pass over it, so the 0.4.83
  hands rule pulled the feet scale x further below the hands and through
  the rail. The hop reference is the LOWEST FOOT, measured from the ground:
  dy = -foot (1 - 1/scale), never positive, no rest frame. Walls and
  windows keep the hands rule (confirmed correct in play). `ClimbTest`.
- Wolf climb arc (0.4.96, `WolfPlayerClips.liftRoot`): a climb/fence/window
  action plays a wolf pose with no vertical arc (Wolf_climb or the idle),
  so Lupus/Hispo glided through the rail. The derived clip adds the human
  clip's rise (summed Y of `Bip01` + `Bip01_Pelvis` above their first key,
  never negative, x `climbArcGain` / renderScale) to the wolf root and
  inserts root keys at the human key times. Rises under 0.02 m are
  ignored; gaits/transitions/attacks never get it; root X/Z stay held.
  Logged `[WTAGarou Java][Gait] wolf climb arc: ...` for the first three.
  `WolfPlayerClipsTest`.
- Saddlebags (0.4.89): `WTAGarou_Saddlebags.glb` + `.png` + `_Camo.png` are
  generated by `tools/build_saddlebags.py` (own work; the Horse Mod FBX and
  textures are gone from the tree and must not come back - their licence
  forbids redistribution and a "modified" copy is still their derivative).
  The generator keeps the donor's measured footprint (x +-0.24, y -0.24..0,
  z +-0.08 before the script's 0.6) so the tuned placement (scale 0.6,
  rotate 90 0 180, WTAGarou.Saddlebag offsets, Bip01_Spine2) is unchanged.
  Edit the generator and re-run it; do not hand-edit the GLB.
- Sound levels (0.4.88): the author masters the WTAGarou_*.ogg files, so
  game logic no longer turns them down: `Audio.MAX_VOLUME` (Lua) and
  `StealthRuntime.MAX_VOLUME` (Java) are 1.0 (were 0.75 since 0.4.40),
  `CHANNEL_END_GAIN` is 1.0, every own clip in `wtagarou_sounds.txt` is
  `volume = 1.00`. Exceptions: Crinos footsteps 0.45 (author's call) and the
  wolf channel voice at `WOLF_VOICE_GAIN` 0.4 (0.4.86 request). The Sound
  Effects slider still scales every handle. Wolf_Mod cues are unchanged.
- Shift sounds (0.4.86, third pass): voice size comes from a formant shift
  larger than the pitch shift (`build_set.voice_fx`: Crinos formants -5 st /
  pitch -3 st, Hispo -3/-2) plus a low shelf and a quiet sub-octave layer; NO
  room on any voice (the game adds its own). Wolf channel voice = the current
  form's growl (`SilverCue.BY_FORM`) at `WOLF_VOICE_GAIN` 0.4;
  `WTAGarou_WolfShiftStart` is gone. On completion the bed and the voice ring
  1 s under the whoosh (`CHANNEL_FADE_SECONDS`), cancel = 0.2 s
  (`CANCEL_FADE_SECONDS`). `WTAGarou_HispoBark` has three clips. Lupus bark
  is Freylith's trimmed by the author; the footsteps are the author's edits -
  `build_set.py` does not rebuild either.
- Reset identity (0.4.85): `RageSyncArgs` sends `identityLocked` and
  `auspiceLocked` as explicit booleans. A nil key is absent on the wire, so
  the 0.4.39 `DebugResetIdentity` cleared the server copy but the client's
  startup panel stayed locked until a relog (Oct 24 playtest).
- Shift sounds (0.4.85, second pass after the Oct 24 playtest): no pitch or
  time processing, no saturation or synthetic voice layers; right channel as
  recorded when the left is hot (never scaled past unity - the 0.4.84 set
  scaled it by the L/R ratio and clipped); peaks <= -2 dBTP. Human channel
  voice uses the vanilla discomfort/strain events (`PainMoodle`,
  `CorpseHighEffort`, `Exercise`, `CorpseLowEffort`, `PainFromHitBlunt`), not
  the wound screams. Countdown = breathing only, deep-well reverb, fades to
  silence before the 10 s mark. Footsteps high-passed at 75 Hz.
- Shift sounds (0.4.84, pending playtest): all 20 `WTAGarou_*.ogg` are now
  the author's own recordings (`tools/audio/build_set.py` is the cut list).
  The channel voice follows the form (`WTAGarou.ShiftSounds`,
  `ShiftSoundsRuntime.voiceKind`): target Crinos or currently Crinos ->
  `WTAGarou_CrinosShiftStart`; currently Lupus/Hispo -> (0.4.86) that form's growl;
  currently Homid/Glabro -> the character's vanilla pain voice via
  `IsoPlayer:transmitPlayerVoiceSound(suffix)` (engine-networked, male/female
  by voice prefix; `stopPlayerVoiceSound` on cancel). The voice repeats every
  2.4 s of channel; the rustle bed plays under every channel (Crinos included)
  and fades 200 ms on channel end; the whoosh plays on completion. `WTAGarou_WolfBark`
  played `WTAGarou_Lupus_Bark_01.ogg` (own) until 0.4.86 (back to Freylith's bark, trimmed).
- Shift channel bed (0.4.84, pending playtest): `WTAGarou_FormShift` is an
  8 s sustained rustle (longer than the 6 s BASE channel); the repeat is a
  safety net at 7.5 s. `ShiftSoundsRuntime.onChannelEnd` fades the bed
  (both slots) over `CHANNEL_FADE_SECONDS` = 0.2 via `emitter:setVolume`
  on OnTick, then `stopSound`. Presentation only: setVolume is local,
  stopSound is the engine's networked stop. Every `WTAGarou_*.ogg` is being
  replaced (ledger groups `earthblood`, `epidemic-sound`); file names and
  the sound bank do not change.

- Rule (0.4.83): iso tile art lives on the FLOOR DIAMOND of the canvas.
  The engine draws a tile canvas with its top-left at the square's screen
  point minus `(32, 96) x tileScale`; on 128x256 that is rows 192..255,
  centre (64, 224). Art centred on the canvas floats a body height.
  `tests/asset_contract_test.py` checks the scatter tiles' bounding boxes.
- Rule (0.4.83): change a placed object's sprite with
  `obj:setSpriteFromName(path)` (sprite-manager lookup, keeps the
  registered id), never `obj:setSprite(path)` (the String overload builds
  a new id-less sprite; the server repaired one tile forever).
- Rule (0.4.19, broken again in 0.4.81, now enforced): `InventoryItem.hasTag`
  takes `ItemTag` objects. A String throws "No implementation found".
  Compare `getTags()` names via `WTAGarou.Silver.tagKey`. The asset test
  fails on any `hasTag(` whose argument is not an `ItemTag.` constant.
- Silver smoke (0.4.83): the server sends `SilverSmoke { seconds, cough }`
  every body sweep while a Garou stands in a cloud; the client keeps the
  vision veil (`client/WTAGarouSmokeVeil.lua`, back-most, mouse-transparent)
  up on every message and coughs only when `cough` is true. The burn is on
  the Head ("face"). Masks that protect: `gasmask`, `improvisedgasmask`;
  `gasmasknofilter` does not. The veil is presentation only (0.4.75 still
  holds: the server owns the body).
- Rule (0.4.83): cheat/debug surfaces (server `Debug*` commands, GrantItems,
  the Werewolf Cheats panel) are gated by `WTAGarou.Access.privileged`
  (shared/WTAGarouAccess.lua): single player, a -debug server, or a role
  with the `AddItem` capability. NEVER `getAccessLevel() ~= "None"`: in
  Build 42 that returns the role name and every player is `user`.
  `tests/access_test.lua`; the asset test greps for the old gate.
- Workshop (0.4.83): `tools/stage_workshop.bat` builds the item folder,
  `tools/check_workshop_staging.py` applies the engine's packaging rules and
  the asset-permission ledger `workshop/THIRD_PARTY_ASSETS.md`. No upload
  (even private) until the three donor permissions are recorded there;
  see `docs/WORKSHOP_RELEASE.md`.
- Climb (0.4.83): the vertical root-motion reference is the MEAN HAND
  height measured from the ground, `dy = -hand(1 - 1/scale)`, clamped by
  the lowest foot (`dy >= -lowestFoot`) and `dy <= 0`. No rest frame.
  Kicking legs with planted hands must not change the offset
  (`ClimbTest`). Rigs without hand bones fall back to the 0.4.82 foot lift.

## Previous follow-up: 0.4.82 (Oct 22 hosted playtest)

Write-up: `docs/PLAYTEST_FIXES_0482.md`.

- Rule (0.4.82): mod Lua never calls Lua's global `next()`. Kahlua does not
  expose it; a bare `next(t)` compiles, passes the lua5.1 tests and throws
  "Object tried to call nil" on every run in the game (the 0.4.81 server
  lost lodged-silver burn growth and removal detection to one). Probe with
  `for _ in pairs(t) do ... break end`. `tests/asset_contract_test.py`
  greps every mod Lua file for it.
- Rule (0.4.82): a world object the mod places must use a sprite with a
  FIXED id registered on client and server (`IsoSpriteManager:AddSprite(path,
  id)` + `setName`, from `OnLoadedTileDefinitions` and lazily;
  `shared/WTAGarouScatterSprites.lua`). `IsoObject` is saved and sent in
  AddItemToMap by `sprite.id`; an id-less texture sprite (id 20000000) is
  the empty sprite on every other process. `IsoWorld.init` disposes the
  sprite manager before loading tile definitions, so registration is
  verified by id, never by a Lua flag. Server-side `SC.find` repairs old
  id-less tiles (`setSprite` + `transmitUpdatedSpriteToClients`).
- Rule (0.4.82): tough feet are enforced on the server. Vanilla
  `IsoPlayer.updateFootInjuries` runs only where `!GameClient.client`
  (server, SP), so the client Java `FootInjuryPatch` is SP-only; the server
  body sweep (`WTAGarouPaws.lua`) clears a fresh (<= 3.5 timer) barefoot
  foot scratch/cut for a toughFeet form. Feet with lodged silver, burns and
  glass flags are never touched.
- Rule (0.4.82): in multiplayer Dress grabs floor items ONE at a time.
  Back-to-back `ISGrabItemAction`s merge into a single action with a
  queueList that finishes after its first item in MP; the next grab is
  queued when the previous item arrived or expired. An awaited id is never
  queued twice; a wardrobe id unfound on three Dress presses is forgotten.
- Rule (0.4.82): the climb-compression reference is the LOWEST FOOT
  (`Bip01_L_Foot`/`Bip01_R_Foot`), pelvis only as the matrix-layout sanity
  check and fallback. The lowest point of the body is what rests on the
  fence top.
- Numbers: `Rage.ON_HIT_DEALT = -0.25` (was -0.5); `ShiftStrip.FORMS.Glabro.fraction = 0`
  (no clothing or vehicle-door damage on a Glabro shift).
- Health panel: the silver burn line under a bandaged part is the plain
  "- Silver Burn" at vanilla's wound-line x (15), no "(bandaged)" suffix.
  The body-part menu's vanilla "Remove Glass" reads "Remove Silver
  Fragments" when the part's lodged kind is a shard (post-processed after
  `ISHealthPanel:doBodyPartContextMenu`; the vanilla action is untouched).
- Not bugs: instant glass removal for the host is vanilla
  (`ISRemoveGlass:getDuration` -> 1 for a role with `CanMedicalCheat`,
  i.e. admin); the vanilla "Pick up" furniture tool never lists the scatter
  tile (no tile definition), the mod's right-click does.
- Lua 40 PASS (new scatter_sprites_test 28, paws_server_test 17), asset
  contract 863, Java PASS (ClimbTest 24).

## Previous follow-up: 0.4.81 (silver smoke bomb, scatter art)

Write-up: `docs/SILVER_SMOKE_0481.md`.

- Rule (0.4.81): silver dust is the engine's own smoke footprint: a cloud
  registered from `OnThrowableExplode` for `WTAGarou.SilverSmokeBomb`
  (server / SP), radius = SmokeRange, life = ExplosionDuration game
  minutes, squares gated by `LosUtil.lineClear` not Blocked /
  ClearThroughClosedDoor (IsoTrap's own test). Breathing it is server body
  work (0.4.75): Neck silver burn, Rage, cough cue, scent. `GasMask` tag
  blocks it. Humans unaffected.
- Rule (0.4.81): the silver smoke bomb item is a complete copy of the
  vanilla Smoke Bomb definition (0.4.79 weapon rule); only name, weight,
  tag differ.
- Scatter tiles use the user's four PNG variants by square hash; detection
  stays mod-data based.
- Lua 38 PASS (new silver_smoke_test 46; scatter_test 94), Java 27 PASS.

## Previous follow-up: 0.4.80 (climb-arc compression, Java build)

Write-up: `docs/CLIMB_COMPRESSION_0480.md`.

- Rule (0.4.80): a scaled biped's climb (fence / wall / window states) has
  its vertical root motion compressed by 1/scale in model space
  (`ClimbPatch` on `AnimationPlayer.UpdateSkinTransforms`); horizontal root
  motion in climb states stays vanilla (StrideRuntime skips climbs). The
  reference is the pelvis height on the first frame of the state; the
  offset is never positive (no pushing the model below standing height).
- Client console evidence: the silver weapon equip crash and the invisible
  model were the per-frame `ScriptManager.getItemName` NPE in
  `ModelManager.ResetCharacterEquippedHands` on the B41 weapon definition.
- Java 27 PASS (new ClimbTest 17). Lua 37 PASS.

## Previous follow-up: 0.4.79 (Oct 21 playtest)

Write-up: `docs/PLAYTEST_FIXES_0479.md`.

- Rule (0.4.79): `HaloTextHelper.getColorRGB` and the 3-argument
  `addText(player, text, color)` do not exist in Build 42. Halo text goes
  through `WTAGarou.Halo(player, text, r, g, b)` (real signature
  `addText(player, text, separator, r, g, b)` with 0-255 ints).
- Rule (0.4.79): every mod weapon item must be a complete Build 42
  definition (`WeaponSprite`, sounds, anims), copied from its vanilla
  counterpart. B41-style `StaticModel`-only weapons crash the client on
  equip (Silver Knife / Machete, Oct 21).
- Rule (0.4.79): the toughness refund never refunds a part that dropped in
  the previous sweep too (damage over time is not a hit).
- Rule (0.4.79): "open to air" is `LosUtil.lineClear`, not room equality.
  Clear / ClearThroughOpenDoor pass; a window only when open or smashed.
- Witnesses / Infamy are dormant (`WTAGarou.Delirium.ENABLED = false`),
  players are never witnesses, Infamy is hidden from the panel.
- Panel: resizable, 4 log lines by default, no status line (its texts are
  log entries), scroll-to-bottom icon, layout version 3 carries the size.
- Scatter accepts Silver Fragments (`Base.SilverScrap`, taken by the server
  by id) and filings; options on the world AND inventory menus.

## Previous follow-up: 0.4.78 (Rage panel log)

- The panel's notice area is a LOG (`WTAGarouHUD:pushNotice` appends,
  nothing expires, `LOG_MAX` 200 entries, 10 lines in view, wheel scrolls
  back, a new entry while scrolled up holds the view and shows "new
  below"). Panel height 384. Fresh entries are bright for 6 s, then dim.
- Crinos drain steps ("The beast burns hotter") and the countdown start /
  stop go to the log, not to a halo over the head. "You smell silver" and
  silver-burn halos stay over the head on purpose.
- Pet doors (user, Oct 19): only an occasional residential exterior door,
  never every door. Not built yet; see the roadmap in
  `docs/SILVER_TRAPS_0477.md`.

## Previous follow-up: 0.4.77 ("Home Alone" part 1)

Write-up and roadmap: `docs/SILVER_TRAPS_0477.md`.

- Scattered silver is a plain `IsoObject` (mod sprite
  `media/textures/WTAGarou/WTAGarou_SilverScatter_0.png`, mod data
  `WTAGarou_SilverScatter`), never an `IsoBrokenGlass`: the engine's
  barefoot-glass code must keep ignoring it so humans and zombies walk it
  freely. The hazard runs inside the silver contact scan (server in MP,
  client in SP) through `WTAGarou.Scatter.step`.
- Lodged silver is `d.silverLodged[part] = "bullet" | "shard"` (engine
  `haveBullet` / `haveGlass`); the `SilverLodged` command and
  `RageSync.lodged` carry it. The health panel swaps the matching vanilla
  line only.
- Glabro may wear Shoes and Gloves again (allowedClothing); Crinos, Hispo
  and Lupus never may.
- Worked silver (`Scatter.workedSilver`) = the mod's `WTAGarou.*` items,
  `WTAGarou_Silver`, a live coat, loaded silver rounds, nitrate in a
  vessel. Vanilla silver jewellery is not worked silver and must never
  trigger the sniffer.
- Scatter/pickup: the client drains its own filings (vanilla drainable
  pattern) and the server places/removes the object and hands filings back
  through `WTAGarou.Grant` (never client-made in MP).

## Previous follow-up: 0.4.76

Oct 19 hosted SERVER console (coop-console.txt). Write-up:
`docs/PLAYTEST_FIXES_0476.md`.

- Rule (0.4.76): server Lua may not call client-only globals.
  `getPlayerFromUsername` is client-side and `getPlayerFromRealName` does
  not exist; resolve players through `getOnlinePlayers()` on the server
  (`WTAGarou.WitnessPlayerByName`). The Witness dispatcher threw 1137
  times in one session because of this.
- Lodged silver-tip bullets (`d.silverBullets[part]`, set on the server
  in MP from a ranged silver hit whose part reports `haveBullet()`):
  smoulder at `LODGED_GROWTH_PER_SECOND` up to `LODGED_MAX_BURN` (25,
  never out) until the engine clears `haveBullet` (Pliers, Tweezers,
  Forceps, Suture Needle Holder). The part keeps its silver-burn mark so
  regeneration never pushes the bullet out. Health panel: that part's
  "Lodged Bullet" line reads "Lodged silver-tip bullet" in the silver
  colour (`ISHealthBodyPartListBox.doDrawItem` wrapped, drawText shadowed
  per item). Synced through `RageSync.bullets` and the `SilverBullet`
  command.
- The hosted-server console is `coop-console.txt`; the client console
  never shows server-side Lua errors.

## Previous follow-up: 0.4.75

Oct 19 hosted test, second round. Write-up: `docs/PLAYTEST_FIXES_0475.md`.

Rule (0.4.75): **in Build 42 multiplayer the server owns every player's
BodyDamage.** `BodyDamage.Update()` returns at once on a client for a living
player; the server simulates it, applies PvP and zombie wounds to its copy
(`hitConsequences` -> `DamageFromWeapon`) and pushes the whole BodyDamage
to the owner every 2 s (`NetworkPlayerManager`) and after each wound
(`syncDamage`). Anything a client writes into a body part (burn, heal,
damage scaling) is gone within two seconds. Therefore: silver hit burns,
contact burns, regeneration, acute-damage Rage, the armour refund and the
health-pool refund run in SERVER Lua (`WTAGarou.BodySweep`,
`WTAGarouSilver` server queue) on the server's player object, and the
client only does this work in single player. `sendDamage(player)` pushes
the body immediately. This supersedes the 0.4.72 wording "players own
their own BodyDamage"; the Java `ToughnessPatch` only matters in single
player (no Java on the hosted child server).

Other 0.4.75 rules:
- Never queue `ISWearClothing` directly behind `ISGrabItemAction` on a
  client: the grab only asks the server; wear when `getItemById` finds it
  (`Dress.awaitArrival`).
- `Rage.DEPLETED_HOLD_S` 2 s: the dry revert needs Rage under 1 for two
  continuous seconds and never within two seconds of a shift.
- Paws cannot pull a trigger: `ISReloadWeaponAction.canShoot` wrapped (the
  vanilla attack hook plays the shot sound before Java swallows the press).
- Private cue: the Crinos countdown plays through `playSoundImpl` (owner
  only); every shift sound stays public (`ShiftSoundsRuntime.PRIVATE_CUES`).
- `WTAGarou.VoicePitch` per form on the vanilla voice; default learned in
  a base form only (`d.voicePitch0`).
- Guide pages are capped at 1000 plain characters (tests); silver split
  into "Silver" and "Silver nitrate".

## Previous follow-up: 0.4.74

Oct 19 hosted test: the client logged `watching a stove with raw silver
nitrate` and `vessel warming (temp 1.62)`, but the bottle stayed raw for 35
game minutes. Write-up: `docs/PLAYTEST_FIXES_0474.md`.

Rule (0.4.74): never put an InventoryItem object in a client command.
`TableNetworkUtils` serializes it as a full copy (`saveWithSize` /
`InventoryItem.loadItem`), so the server receives a detached twin and any
change made to it goes nowhere. Send `id = item:getID()` plus the square
locator (`x,y,z,index,containerIndex`, the vanilla `ClientCommands.lua`
shape) and resolve on the server with `getItemWithID`
(`WTAGarou.SilverAmmo.locateVessel` / `findVessel`,
`WTAGarou.NitrateServer.resolve`). Single player may still pass the object
because `Net.ToServer` calls the handler directly.

Kit: the silver kit includes a jar pre-filled with 1 L of finished nitrate
(`Grant.add(..., fluid = {name, litres})`, WTAGarou_* fluids only, 5 L cap).

## Previous follow-up: 0.4.73

Follow-up questions on 0.4.72 (same evening). Write-up: `docs/PLAYTEST_FIXES_0473.md`.

Numbers / rules:
- `WTAGarou.DamageIntake` = Homid 1.0, Glabro 0.65, Hispo 0.65, Lupus 1.0,
  Crinos 0.40 (pools 100 / ~154 / 250). Applied by Java `ToughnessRuntime`
  on `BodyPart.AddDamage` (acute hits only); bleeding / deep wound /
  infection / hunger damage is never scaled. Lua registers it on the local
  client per form change (`WTAGarouVisual`).
- Nitrate scanner: discovery `RADIUS` 15 metre squares every
  `DISCOVER_TICKS`; remembered containers (`NS.watch`) are simulated at any
  distance while loaded and forgotten `FORGET_S` after they empty.

## Previous follow-up: 0.4.72

Target: the October 18 hosted multiplayer test of 0.4.71. Write-up:
`docs/PLAYTEST_FIXES_0472.md`.

Rules that hold from here on:
- Nothing that must work in multiplayer may hang off `InventoryItem.update`
  on a client: the engine never calls it for world-container items there
  (IsoCell.update runs ProcessItems in single player or on the server only).
  Multiplayer nitrate warming is the Lua scanner (`WTAGarouNitrateSync`)
  reporting absolute litres; the server applies AND paces them
  (`nitrateAllowance`). Single player keeps the Java frame simulation.
- Anything that changes another player's body in multiplayer goes through
  the server to THAT player's client (`SilverHit` -> `SilverHitRelay`);
  `OnWeaponHitCharacter` on the attacker's client must not touch a remote
  player's BodyDamage.
- Unarmed contact audio: Crinos `ZombieScratch`, Hispo/Lupus `ZombieBite`,
  stomp untouched; unknown events fail closed. Blood on those hits honours
  BloodLevel.
- Claw swing `m_SpeedScale` 1.25 on both nodes.

## Previous follow-up: 0.4.71

Target: the October 18 playtest of 0.4.70. Write-up: `docs/PLAYTEST_FIXES_0471.md`.
Everything confirmed in 0.4.70 stays locked (arrow placement/no flicker,
cheats-panel pin, footstep/shift volumes, wolf howl anim) unless listed here.

Numbers / switches (Definitions or Java statics):
- `DoorwayRuntime.DUCK_ENABLED = false`: doorway duck / upright refusal
  retired; doorways are vanilla for the Crinos. Door charge unchanged.
- `Anims.HOWL_AUTHORED = "WTAGarouHowl"`, `HOWL_AUTHORED_CLIP =
  "Bob_WTAGarouHowl"`: used for Glabro/Crinos only when the clip is loaded.
- Legwear body locations hidden with the digitigrade legs: Pants,
  Pants_Skinny, PantsExtra, ShortPants, Skirt, LongSkirt, Legs1, Legs5.

Rules that hold from here on:
- `Attack.refresh` (per-frame) never writes `WTAGarouCrinosSwing` for the
  local player while the override is enabled; Java owns it per press. A
  per-frame Lua write to a node-condition variable is a regression.
- Any new player action node is selected by the `PerformingAction` string
  (`setActionAnim(name)`), never by a vanilla node name.
- Human (Bob) clips are checked with `WTAGarouJava.hasHumanClip` before an
  action name that depends on them is set; the fallback path must stay the
  previous behaviour.
- The baseline symbol is top triangle + stem + bottom triangle (7 rects) on
  the baseline column; the cream bracket line stays 4 px inside the bottom edge.

## Previous follow-up: 0.4.70

Target: the October 18 playtest of 0.4.69. Write-up: `docs/PLAYTEST_FIXES_0470.md`.
Everything confirmed in 0.4.69 stays locked unless listed here.

Numbers (Definitions, `/garou reload`):
- `Rage.ON_DAMAGE_DEALT` (-0.15 x damage) -> **`Rage.ON_HIT_DEALT = -0.5`** per landed hit.
- `Rage.CONTENTMENT.PAUSE_ABOVE` removed; `WTAGarou.ContentPullPaused(d)` =
  countdown running, or Rage on MAX outside a Resist rest.
- `HUD.TREND_DEADBAND = 0.05`; `Shift.CHANNEL_END_GAIN` 0.6 -> 0.75.
- Bank: `WTAGarou_CrinosStep` 0.80 -> 0.55, `WTAGarou_CrinosShiftStart` 0.50 -> 0.30,
  `WTAGarou_FormShiftEnd` 0.60 -> 0.70.

Rules that hold from here on:
- The attack-button shove is the `shoveAim` state; any claw/swing node must
  exist under both `player/shove` and `player/shoveAim` (identical).
- `AnimationPlayer.play(params, layer)` honours `subLayerBoneWeights` only on
  sub-layers; a root-layer mask has to be set on the returned track
  (`HowlMaskRuntime.afterPlay`). Masked-out bones hold the previous frame.
- Wolf clips are loaded from `WolfClipLoader.CLIPS` only; a new GLB must be
  added there or it is never available.
- `d.crinosHeldSeconds` (summed dt) is the escalation clock; no wall-clock
  spans in the Rage engine.
- Cheats panel text visibility keys off `isCollapsed`, never `pin`.
- Doorway hook: `hasFlag` uses the `IsoFlagType` overload only; failures are
  logged once, never silently swallowed.

## Previous follow-up: 0.4.69

Target: the 0.4.68 playtest report (legs/tail invisible, feet sliding,
shove/attack buttons, window charge, crowd sprinting, Rage bracket, howl).
Full write-up with engine facts: `docs/CRINOS_0469.md`. Everything
confirmed in 0.4.63-0.4.68 stays locked unless listed here.

Numbers (Definitions, `/garou reload`):
- `modelScale` 1.73 -> **1.65**; `Traits.Crinos` cadence 0.79/0.79/0.73/0.79,
  stride 1.65 (net 1.30 walk/run, 1.20 sprint).
- `DoorCharge.RAGE` 8 -> **12**, `RAGE_LOCKED` 12 -> **18**; stamina unchanged.
  `DoorwayRuntime.WINDOW_CHARGE = false` (window branch returns to vanilla).
- `WTAGarou.CrowdCharge = { Crinos = { limit 3, windowSeconds 3 } }` (new).
- `Rage.BASELINE_BRACKET = { PER_STACK 2, MAX_STACKS 10, SLOW 0.5 }`,
  `Rage.CRINOS_ESCALATION = { EVERY_SECONDS 90, STEP -1 }`, `RESIST.LINEAR_STEP 2`.
- `WTAGarou_CrinosShiftStart` volume 0.80 -> **0.50**, distanceMax 35 -> 25.
- Rage meter markers (bracket line, baseline triangle, fading direction
  arrows, title up/down triangle in the title colour); `RageSync` carries
  `bracket`. No ▲▼ glyphs in UI text (bitmap fonts).

Rules that hold from here on:
- Legs/tail mount through `zombie.core.skinnedmodel.animation.AnimationPlayer`
  (the `advancedanimation` path does not exist in 42.20); the legs sub-model
  takes the coat's `WTAGarou_CrinosBody_<Coat>` texture, there is no
  separate legs texture set.
- `StrideRuntime.LOCOMOTION` must include `PlayerMovementState` (B42.20.2
  walk/run/sprint). `PlayerActionsState` is only the "actions" state.
- Spacebar/LT is the vanilla shove; the attack button unarmed is the swing
  (`WTAGarouCrinosSwing` anim variable gates the claw node and the club cue).
- Crowd charge, climb-lunge poise and the howl arm mask are Java client
  patches registered per form from the visual refresh; forms without an
  entry are vanilla.
- Howl on wolves: `Wolf_howl.glb` is optional; absent, the eat clip plays.
  The human Drink mask is not reused on the wolf rig (absolute neck poses).

## Previous follow-up: 0.4.68

Target: the Crinos balance pass (nerf/buff) and the "too tall for a
doorway" design. Everything confirmed in 0.4.63-0.4.67 stays locked; the
Crinos net movement speed is preserved on purpose.

Numbers (Definitions, `/garou reload`):
- `modelScale` 1.44 -> **1.73** (+20%). `Traits.Crinos.stride` follows
  (1.73) and the cadence dropped to 0.75/0.75/0.70/0.75 so net speed stays
  1.30 walk/run, 1.21 sprint (was 1.30/1.22).
- `meleeDamage` 4.00 -> **2.00**. The surplus is MELEE only: `applyMeleeSurplus`
  returns for `weapon:isRanged()` (firearms were never meant to be boosted;
  Homid can fire them).
- `Rage.ON_DAMAGE_DEALT` +0.15 -> **-0.15**: dealing damage spends Rage
  (OnHitZombie and OnWeaponHitCharacter both use it). Taking damage still
  raises it (+0.75).
- `Endurance` (exhaustion) and `Tired` (drowsiness) left `MOODLE_WEIGHTS` and
  joined `SAD_MOODLES` (1.0 / 0.75 at the 0.03/level/s sad rate): a spent
  body drains Rage like sadness.
- Regeneration: Crinos `HEALTH_PER_SECOND` 1.6 -> **1.2**, `CLEAR_WOUNDS_AFTER`
  75 -> **100 s**. Bite (300 s) and Wyrm purge clocks untouched; Hispo/Glabro
  untouched.
- New `WTAGarou.Poise = { Crinos = 0.85 }`, `WTAGarou.Doorway`,
  `WTAGarou.DoorCharge = { RAGE 8, RAGE_LOCKED 12, STAMINA 0.15, STAMINA_LOCKED 0.225 }`.

Poise (Java, client): every flinch a player plays is a string stored with
`IsoGameCharacter.setHitReaction`. Zombie attacks (standing and crawling)
store it from `BodyDamage.AddRandomDamageFromZombie`, weapon/animal hits
from `IsoPlayer.hitConsequences`; damage is rolled AFTER the string is
stored. `PoiseZombieHitPatch` / `PoiseWeaponHitPatch` bracket those two
calls and `PoisePatch` filters the setter only inside a bracket: with
chance 0.85 the Crinos stores "" instead (no stagger, no shove), damage,
scratches and bites still land, "EndDeath" / "Floor" / "...Defended" are
never filtered and a ranged weapon never opens the bracket. Knockdowns stay
on `WTAGarou.Stability` (0.97). Not uninterruptible: about one melee hit in
seven still staggers.

Doorways (Java, client, local player only): `IsoGridSquare.testCollideAdjacent`
is the movement collision funnel. For a Crinos crossing a doorway edge (a
door object on the edge, open or closed, or the `DoorWallN/W` flag of an
empty frame): sneaking passes as vanilla; running or sprinting passes and
**ducks**: sneak is forced on and the prior state restored once the player
is a tile past the frame (2.5 s safety timeout). Sneak is a toggle in this
engine (`updateSneakKey`: setSneaking(!isSneaking())) and never releases
itself, so the restore is ours; a player who was already crouched stays
crouched, a player who toggles sneak during the duck owns the toggle again.
Walking upright is refused and the HUD red line reads "Too tall for the
doorway. Crouch to pass, or jog through." (once a second). Diagonal and
vertical steps, vanilla blocks and remote players are never touched.

Door charge: `IsoMovingObject.checkHitWall` is where a sprinting player's
collision becomes the collideWithWall stumble. For a sprinting Crinos it is
skipped when the collided object is a closed, unbarricaded IsoDoor whose
`getSoundPrefix()` contains "Wood" and the client-known Rage covers the cost
(8, or 12 when `isLocked()`/`isLockedByKey()`); the door is handed to Lua,
which sends `CrinosDoorCharge {x,y,z,north}` to the SERVER. The server
re-checks everything (Crinos, IsoDoor on that edge, closed, wooden, not
barricaded, within 2.5 tiles, Rage >= cost; it reads the lock itself), then
`door:setHealth(0); door:Thump(player, 1)` (the zombie break path: Break
sound, double doors, planks/hinges drop, removal transmitted), `AddRage(-cost)`
and `WTAGarou.SpendEndurance` (0.15 / 0.225, written through and recorded as
the refund baseline so the 0.90 Crinos refund does not hand it back).
Metal, glass, gates, garage doors, barricades and player-built IsoThumpable
doors keep the vanilla stumble. A sprint into a closed, unbarricaded,
climbable IsoWindow starts `climbThroughWindow` instead of the stumble
(0.4.39 WindowClimbPatch smashes it first; vanilla ClimbThroughWindowState
rolls the 50% glass cut). No Rage cost for windows; cars unchanged.

Not changed: Crinos knockdown filter, Hispo everything, bite/Wyrm clocks,
Glabro 1.5x melee, Crinos armour/carry, roar, cosmetics.

Tests: DoorwayTest 46, PoiseTest 15, door_charge_test 42 (new);
rage_engine_test regen section parametrised on W=100/HP=1.2; visual,
channel_hud, definitions_reload, wyrm_tutorial updated. Lua 33 PASS, Java
all PASS. See CRINOS_BALANCE_0468.md.

Locked in 0.4.68: every 0.4.67, 0.4.66, 0.4.65, 0.4.64 and 0.4.63 item below.

## Previous follow-up: 0.4.67

Target: the Crinos body and the sound pass requested after the Oct 16
hosted playtest. Everything confirmed in 0.4.63-0.4.66 stays locked.

Crinos legs and tail are **intrinsic**: Java mounts the skinned digitigrade
legs (every Crinos) and the tail (only when the character's `crinosTail`
flag is on) as body sub-models on the body's own AnimationPlayer, the same
`newAdditionalModelInstance` + post-process wiring PopTemplateManager uses
for every worn FBX, with no ItemVisual and no inventory item. The human
LeftLeg/LeftFoot/RightLeg/RightFoot mask parts are hidden (0.4.90: with the
vanilla mask set; our leg mesh starts just under the hip joint and overlaps
the stump the vanilla Crotch mask leaves). Worn Shoes/Socks keep their stats but lose
their mesh while the legs are on (`CrinosFootwearPatch`). The tail toggle
lives in the startup panel under Wolf Gear ("No tail" default / "Tail"),
saves on the server (`SelectCrinosTail`, strict boolean, never locks) and
travels in the VisualSnapshot rows so remote clients build the same body.
Meshes (0.4.90): `common/media/models_X/Skinned/Clothes/WTAGarou_Crinos{Legs,Tail}_{M,F}.glb`,
our own, generated by `tools/build_crinos_parts.py` (lofted splines skinned
to the vanilla Bip01 rig whose bind pose is in `tools/data/bip01_bind_pose.json`).
Textures: legs = the coat's `Body/WTAGarou_CrinosBody_<Coat>.png` (vanilla
UV islands, 0.4.91); tail = `Body/WTAGarou_CrinosTail_<Coat>.png`, procedural
fur from the same tool, palette sampled from the author's CrinosBody sheet. The
RabenRabo FBX files, his dye-derived tail PNGs and his mask set are gone
from the tree and must not come back (0.4.67-0.4.89 shipped them; a
re-sculpted copy of his mesh is still his derivative). Edit the generator
and re-run it; do not hand-edit the GLBs. The thigh top follows the stump
the author matched by eye in his 0.4.90 reference edit (centre x 0.059,
z -0.025, half-width 0.043, half-depth 0.053 at y 0.42).

Sound (all cues keep the Sound Effects slider scaling through
`WTAGarou.Audio` / `StealthRuntime.scaleHandle`):
- `WTAGarou_CrinosStep` (two bass clips) is played **locally** under every
  Crinos surface footstep by the Java footstep patch. DoFootstepSound runs
  from the Footstep anim event on every client that animates the character,
  remote copies included, so this is what makes it heard in MP; a networked
  playSound would double it. Gain follows the step volume (quieter sneaking).
- `WTAGarou_CrinosRoar` has three clips since 0.4.87 (Roar_Bark, _02, _03; the
  author dropped _04.._07). Until then seven (Roar_Bark, _02.._07; _07 was the
  previous Crinos shift roar); the engine picks one per play, also on the
  remote copies the PlaySound packet triggers.
- Channel cues: the quiet `WTAGarou_FormShift` repeats at 1.8 s (was 2.9)
  under its own cue slot so the first pass is not cut; `WTAGarou_FormShiftEnd`
  (formshift_02) plays once on perform at 0.6 gain; a channel INTO Crinos
  opens with `WTAGarou_CrinosShiftStart` (bank volume 0.80, under the 0.95
  completion roar) and does not repeat; `WTAGarou_CrinosShift` (the new,
  longer file) still lands it. Cancelled channels play no end cue.
- Reach: FormShift / FormShiftEnd distanceMax 12 (quiet), Crinos start and
  completion 35, roar 60. Shift cues go through `emitter:playSound`, the
  engine's networked path; the `WTAGarou_Crinos_Roar_Bark (n).ogg` files
  were renamed to `_0n` (no parentheses/spaces in clip paths).

Not changed: the Crinos Q shout still plays no gesture animation (0.4.63,
`ShoutEmotePatch`); the user has not yet checked this live.

Tests: CrinosCosmeticsTest 93 (was 60), StealthTest 84 (was 78),
shift_sounds_test 65 (was 32), wolf_coat_test 181 (was 130),
visual_sync_test 56 (was 50), crinos_cosmetics_test 54 (was 44),
crinos_assets_test extended. Lua 32 PASS, Java all PASS. See
CRINOS_LEGS_TAIL_0467.md.

Locked in 0.4.67: every 0.4.66, 0.4.65, 0.4.64 and 0.4.63 item below.

## Previous follow-up: 0.4.66

Target: the first hosted-game playtest (Oct 16, host PC + a Steam Deck
client, game 42.21.0). Everything confirmed in 0.4.63-0.4.65 stays locked.

Root cause behind "can't equip anything" and "the nitrate mix channel
completes and nothing happens": Build 42 multiplayer inventories are
**server-owned**. Every timed action (equip, wear, drop, craft) is rebuilt on
the server from item ids and rejected when the server does not know the
item. The debug kits created hundreds of items client-side with
inventory:AddItem; none existed on the server. The server console shows the
rejections (`ISDropWorldItemAction.new` with a nil item). Vanilla's own item
spawner uses a server command in MP for the same reason.

Rule added to the 0.4.65 one: **no client code may create, remove, drop or
re-stat inventory items in multiplayer.** Items are made on the server
(`WTAGarou.Grant`), stripped on the server (`serverStrip` →
`Clothing.dropForbidden` with the networked drop path), and a remote
client's Java only *reports* nitrate warming (`NitrateCooked`) for the
server to apply with `sendItemStats`. Single player keeps the direct paths.

0.4.66 also silences two console floods seen on the host: `CharacterTrait.get`
needs a ResourceLocation (bare string raised on every witness scan, Kahlua
prints even inside pcall) and `getCraftRecipe(bareName)` returned nil for our
recipes (now module-qualified name first, then a walk of the recipe list).

The "debug menu appearing in Crinos and cycling professions" was the
vanilla Lua Debugger with Break On Error ticked, stopping on the
`CharacterTrait.get` string error above for each BRAVE_TRAITS name; same
fix. The Deck's "connection failed" was `NotInvited` (Steam invite /
whitelist), not the mod.

Tests: multiplayer_items_test 56 (new), NitrateHeatTest 44 (was 29),
test_panel_test adjusted (firearm kit probes ammo via instanceItem). Lua 32
PASS, Java all PASS. See MULTIPLAYER_ITEM_OWNERSHIP_0466.md.

Locked in 0.4.66: every 0.4.65, 0.4.64 and 0.4.63 item below.

## Previous follow-up: 0.4.65

Target: the hosted co-op server. Everything confirmed in 0.4.63/0.4.64 stays
locked.

Hosting terminated twice on Oct 16. First because `mods\WTAGarou` was a
junction (vanilla MP anim-set checksum cannot relativize a junction; see
HOSTING_JUNCTION_CHECKSUM.md; fixed by a real copy, `tools/sync_mod_folder.bat`).
Second because the co-op server is a child JVM without ZombieBuddy: no
WTAGarou Java runs there, so `tags[wtagarou:coatable]` /
`tags[wtagarou:forgeable]` were empty and `InputScript.OnPostWorldDictionaryInit`
aborted world load ("Tag has no items"). Recipes are performed on the server
in MP (`ISHandcraftAction`), so the server must know the weapon set itself.

Rule for the whole mod from now on: **no script may depend on anything the
Java side adds at load time.** Java is client-side only (visuals, patches,
tagging for reports); scripts and shared/server Lua must be complete on
their own.

0.4.65: both weapon slots are explicit generated lists
(`tools/gen_coatable_lists.py`, same rule as `CoatableTagRuntime.decide`).
Coat slot additionally unions the vanilla metal tags (`OnTestCoatInput`
trims the junk on both sides); forge slot is list-only so hammers stay out
of the weapon slot (0.4.63 lock). `WTAGarouSilverAmmo.reportRecipeDrift`
logs at OnGameStart which rule-coatable items the lists miss; the
reference scripts used for the baseline predate 42.20.2, so expect a
non-empty first report and regenerate with `--extra`.
silver_ammo_test 205. See HOSTING_SERVER_WITHOUT_JAVA_0465.md.

Locked in 0.4.65: every 0.4.64 and 0.4.63 item below.

## Previous follow-up: 0.4.64

Target: the two requests that followed the 0.4.63 report. Everything the
Oct 16 console confirmed stays locked; 0.4.63 fixes are untouched.

Backward strafe in Hispo/Lupus played the forward walk cycle while the
body slid backwards (`Bob_WalkBwdAim` etc. resolved to `Wolf_walk`).
`WolfRuntime.preferredClipFor` now resolves "walk"+"bwd"/"back" human
nodes to `Wolf_walk_back`; until that clip is authored the optional
fallback is `Wolf_walk` and `reverseForBackwardWalk` flips the pose keys
(the same `reversePose` path corpse dragging already used), so the paws
move with the direction of travel. An authored `Wolf_walk_back` plays
forward. Dragging precedence is unchanged. WolfPlayerClipsTest 410 PASS.

Movement stopped after every shift into or out of a wolf form until the
key was released and pressed again. Cause (static, from the 42.20.2
decompile): `WolfRuntime.rebuild` and `refreshWolfAnimations` call
`AdvancedAnimator.OnAnimDataChanged(false)`, which nulls the root
`AnimLayer` state; the next `AdvancedAnimator.update` then forces the
`Idle` anim state while the player's `ActionContext` is still in
walk/run/sneak, so no state-change callback fires and the root-motion
locomotion never restarts. Vanilla only calls `OnAnimDataChanged(false)`
next to `ActionContext.setGroup` (`IsoPlayer.checkActionGroup`) or re-syncs
through the private `restoreAnimatorStateToActionContext`. The mod now
does the same: `WolfRuntime.resetAnimData` resets and then calls
`animator.setState(actionContext.getCurrentStateName(), childStateNames)`
(all three call sites: rebuild, deferred death reset, timing refresh).
`WolfRuntime.status()` reports `animator state restored after reset=true`
once it has run. AnimatorRestoreTest (9) covers order, child states, a
context without a root state and a character without an ActionContext.
Awaiting live verification; if a Homid<->Glabro shift (no wolf rebuild)
also stops movement, the cause there is different and still open.

Locked in 0.4.64: every 0.4.63 item below.

## Previous follow-up: 0.4.63

Target: the 42.21 playtest of 0.4.62 (console of October 16, Java banner
0.4.62, no Lua errors). Live evidence from that console: the fluid pipeline
works end to end (`coatable tag: ItemTags.Init seen, 232 of 5110 item
scripts tagged`, two `silver nitrate coat on 1 weapon(s)` lines, pouring
between containers, the tooltip meter counting down and the coat wearing
off, re-coating, every firearm in the kit fired on silver and a half-empty
magazine topped up), and `rage = 100` four times in Hispo followed by
`[Resist] nothing to resist` with no `Crinos countdown ... started` line.
Everything confirmed there stays locked; the items below are the fixes.

Rage sat on 99 (even in Crinos, even after cheating to 100): `rageTick`
applied the passive rate, the negative-moodle pressure and the sad drain as
three separate `AddRage` calls, so the positive part clamped at 100 and the
sad drain (one Unhappy level, 0.03/s) then pulled it to 99.985 every tick;
the HUD showed 99 and `d.rage >= R.MAX` was never true, so the 100-Rage
Crinos countdown never armed. The three are now summed into one signed
`net` and applied once (the contentment pull still runs after, and only
below 95). rage_engine_test adds the exact Oct 16 moodle set at 100
(holds), at 99.9 (climbs onto 100) and in Crinos (holds); below the cap the
sum equals the old separate adds. 660 PASS.

Nitrate cooked instantly in a microwave: `NitrateHeatRuntime` converted
from the first hot tick at 0.01 L per client update (a litre in ~2 s at 60
fps). It now mirrors vanilla `InventoryItem.update` heat: a per-vessel
warmth (weak map, 1.0 cold) climbs `temp/1000 * timeMultiplier` per client
update (`/16` on the server) up to `min(3, temp)`, cools 0.001 per update
out of the heat, and only converts above 1.6 (vanilla boil), at a quarter
of the tainted-water rate (0.0025 / 0.15). A lit fire: ~330 updates of
warm-up, then ~400 to finish a litre. NitrateHeatTest 35 (ramp, cap, cool,
residual heat, server ramp).

Carving fork / smithing hammer / claw hammer not coatable:
`CoatableTagRuntime.decide` counted only `metalValue > 0` or HasMetal and
excluded Tongs/File/Hammer/ClubHammer. Metal now also means any
`Smeltable*` tag (fireplace poker, hand fork, trowel, pipe wrench, ratchet,
tire iron carry those and no MetalValue in the 42 scripts), Sharpenable
(hatchet, machete, ice pick) or the script name CarvingFork2 / IceAxe (no
tags at all). Forge tools are coatable like everything else; a SECOND tag
`wtagarou:forgeable` (coatable minus the four tool tags) is registered in
`registries.lua`, applied in the same `ItemTags.Init` pass, and is the
FORGE recipe's weapon slot, so the forge's hammer/tongs slots still never
compete with its weapon. `S.isMetalItem` (Lua) mirrors the Java rule;
SharpKnife/ChopTree alone no longer count (stone knives and axes). The
status line reads `n of m item scripts tagged coatable, k forgeable`.
CoatableTagTest 44.

Coating needed a surface: `WTAGarou_CoatSilverNitrate` is `Tags =
InHandCraft` (HandcraftLogic only gates `isAnySurfaceCraft`); mixing the
raw nitrate keeps AnySurfaceCraft.

Shells six at a time: every round recipe is ONE round per craft, queued in
bulk, Time 180/6 = 30 (shells) and 240/10 = 24 (bullets). A recipe cannot
take a sixth of a fragment, so `WTAGarou_FileSilverFragments` (fragment +
file, 60) makes `WTAGarou.SilverFilings`, a 20-use drainable
(`ItemType = base:drainable`, `UseDelta = 0.05`); shells take `item 3`
(six a fragment, as before), bullets `item 2` (ten a fragment, as before).
Recipe names are singular. Debug kit: 20 Silver Fragments.

Racking un-silvered the chambered shell: vanilla `ISRackFirearm:removeBullet`
instances the gun's ORDINARY ammo type. `S.ejectedRoundType(gun)` (chamber
guns: chamber flag; others: silver count > 0) and an eighth wrapper on
`removeBullet` add the silver type instead (SP and server; MP clients do not
run rackBullet). Unloading already handed silver back and is unchanged.

Loading silver rounds: the 0.4.58 instant action (no animation, no sound,
gun not required in hand) is replaced by two derivatives of the VANILLA
actions in `shared/WTAGarouSilverLoadActions.lua` (shared so a server can
instance them by Type): `WTAGarouLoadSilverAction` (ISReloadWeaponAction:
same AnimSet events, reload speed, rack-after, `getPrimaryHandItem() ==
gun` rule; `initVars` stages the silver type, `loadAmmo` adds one to the
silver count per round) and `WTAGarouLoadSilverMagazineAction`
(ISLoadBulletsInMagazine: InsertBullets anim with the magazine in hand,
per-round InsertBullet sound/removal/count). The context menu equips the
gun first like vanilla "Load bullets" and stages rounds out of bags
(`transferBullets`). The firearm radial menu (hold R / controller) gets a
`Load silver rounds (+n)` slice (vanilla icons and ammo-count text) that
targets the gun or the fullest silver-compatible magazine; it is hidden
when ordinary rounds are inside, when there is nothing to load, or for
paws. Both actions are in the paw-guard list. silver_load_actions_test 46
(new), silver_ammo_test 174, paw_guard_test 54.

Crinos Q shout / whisper: `ShoutEmotePatch` (Java, `IsoGameCharacter.
playEmote` entry, skipOn) drops the "shout" emote for characters whose
voice profile asks (`WTAGarouJava.setShoutAnim(player, false)`, set from
`WTAGarou.Voice.Crinos.shoutAnim = false` in applyStealth; every other form
passes true). The roar/growl sound and text still come from CalloutPatch;
no other emote is touched. StealthTest 79, stealth_voice_test 284.

Known / deferred: 7.62 rounds are vanilla's `.308` calibre (the display
name is vanilla's); mixed silver/ordinary magazines are still refused by
design (a full per-round ammo model would be a rewrite); the coated-weapon
burn on a werewolf needs a second player to verify live; MP clients see
the silver count through mod data, which lags vanilla's field sync.

Lua suite: 31 PASS. Java suite: 23 PASS (CoatableTagTest 44, NitrateHeatTest
35, StealthTest 79).

## Current follow-up: 0.4.62

Target: the 42.21 playtest of 0.4.61 (console of October 14, Java banner
0.4.60, Lua 0.4.61). Live evidence from that console: the coat recipe ran
(`silver nitrate coat on 1 weapon(s)`), the coated saucepan burned a bare
hand (`Hand_R burned by silver`) and stopped once the coat wore off, and
1092 lines of `Translator.reportMissingArgumentsFromPastAbuse ... Missing
arguments for "Tooltip_WTAGarou_SilverNitrate"` (the `%` in the tooltip text
is a format specifier to the translator). Shifting near 0/100 Rage confirmed.
The silver nitrate feature is redesigned as a fluid; the rest is locked.

Silver nitrate is a FLUID now (`scripts/silver_fluids.txt`:
`WTAGarou_SilverNitrateRaw`, `WTAGarou_SilverNitrate`; Hazardous, poison
like Bleach: Deadly past 0.2 L, 10% dilution; the two blend only with each
other). The two jar items and `Translate/EN/Tooltip.json` are gone
(`Fluids.json` names the fluids). `WTAGarou_PrepareSilverNitrate` keeps the
empty glass vessel (`tags[Glass;GlassBottle] mode:keep
flags[ItemIsFluid;IsEmpty]`, OnTestNitrateInput unchanged) and pours
`+fluid 1.0 WTAGarou_SilverNitrateRaw` into it: the jar is no longer left
empty, it comes back full. Fertilizer stays `item 2 [Base.Fertilizer]`:
CraftRecipeManager takes USES from a drainable input (eight per bag), so
this is a quarter of ONE bag; the debug kit gave two bags because of a wrong
comment, now one bag plus leather gloves. The battery is still destroyed.

Cooking stage: `NitrateHeatPatch` (Java, `InventoryItem.update` exit) turns
raw into finished at vanilla's tainted-water rate ((server ? 0.6 : 0.01) *
timeMultiplier per update) whenever the vessel's OUTERMOST container reports
a temperature above 1.5 (lit campfire/barbecue/fireplace 1.8, running stove
(T+100)/100). Vanilla only boils Cookable items (itemHeat never rises for a
jar), hence the patch reads the container, not the item. Hot items stay in
the process list (`finishupdate`), so no extra ticking is needed. NitrateHeatTest
20 (fixture advice: client 100 ticks per litre, server 2, cold/floor/water
untouched, inert without the fluids).

Coat recipe: `item 1 tags[wtagarou:coatable] mode:keep` plus `item 1 [*]
mode:keep flags[ItemIsFluid]` / `-fluid 0.2 [WTAGarou_SilverNitrate]`: five
coats per litre, the vessel stays. OnTestCoatInput: a NON-EMPTY fluid
container passes as the vessel, a HandWeapon must pass canCoatWeapon,
anything else (foil, cans, bulbs) is refused; OnCoatWeapon never coats the
kept vessel. The weapon tag is added at item-load time by `CoatableTagPatch`
(`ItemTags.Init` exit): every item script of type Weapon, not ranged, with
`metalValue > 0` or HasMetal, minus Tongs/File/Hammer/ClubHammer, Materials
and anything named silver, gets `wtagarou:coatable` and is indexed in
`ItemTags.tagItemMap`, which is what `tags[]` inputs resolve through at
`OnPostWorldDictionaryInit`. So the crafting window's "possible items" lists
real weapons instead of foil and light bulbs, and the forge recipe uses the
same slot. `flags[IsNotWorn]` is gone from both weapon slots: InputScript
rejects EQUIPPED items under that flag too (`!isWorn() && !isEquipped()`),
which is why the cleaver in hand "acted like it was not in the inventory".
CoatableTagTest 27.

Tags: `ItemTag.get(ResourceLocation.of(x))` is a plain registry lookup, so a
script tag that was never registered (`WTAGarouSilverAmmo`,
`WTAGarouSealedSilver`) resolved to null in-game, and `ItemTag:toString()`
is the namespaced lower-case id (`base:hasmetal`), so every `tostring(tag)
== "HasMetal"` comparison in our Lua never matched outside the test stubs.
`registries.lua` now registers `wtagarou:silverammo` and `wtagarou:coatable`
(get-before-register; duplicate registration throws), silver rounds carry
`Tags = Ammo;wtagarou:silverammo`, and both Lua tag comparisons
(`SilverAmmo.hasAnyTag`, `Silver.itemIsSilver`) go through `tagKey`
(namespace stripped, lower case). Contact scan: the sealed-type/tag list is
replaced by "any fluid container that is not itself coated/forged is
exempt", so a jar or bottle of nitrate never burns while a Silvered
Saucepan still does.

UI: the rename `Silvered <name> (n)` is invisible on fluid-container weapons
(InventoryItem.getName returns the FluidContainer UI name) and was never
saved (customName flag). `S.rename` sets `setCustomName(true)` on coat and
forge renames and clears it when a coat wears off. New
`client/WTAGarouSilverTooltip.lua` wraps `ISToolTipInv:render` and draws one
strip under the vanilla tooltip: `Silver coat: n of 12 hits left`
or `Forged silver: ...` (`S.tooltipLine`); any error disables
the strip, never the tooltip. Guide page 6, STEAM_DESCRIPTION, test panel
label and `/garou silver` (prints `coatableStatus`/`nitrateStatus`) updated.
Known open: a Garou drinking the fluid only gets vanilla poison, not a
silver burn. silver_ammo_test 153, rage_engine_test 655; Lua 30 PASS, Java
23 PASS; banner 0.4.62.

## Current follow-up: 0.4.61

Non-Crinos channel time now depends on how far Rage sits from the middle
of the bar, falling off toward BOTH ends (requested after 0.4.60).
`WTAGarou.ComputeTransformSeconds`: within `TransformTime.PLATEAU` (5) of 50
the channel is `BASE` (6.0 s, what the old 10 -> 2 ramp gave at 50, so the
middle feels unchanged); from there it shrinks linearly and reaches `FAST`
(1.0 s) once Rage is within `FULL_AT` (20) of 0 or 100, i.e. at <= 20 or
>= 80, staying there. Halfway points: 32.5 and 67.5 Rage give 3.5 s. Crinos
keeps its fixed 1.0 s snap. The old `MIN`/`MAX` constants are gone; nothing
else read them (the server only reads `COOLDOWN`). Guide page 3 (Rage)
states the rule. rage_engine_test 650, wyrm_tutorial_test 90; Lua 30 PASS.
No Java change (jar banner still says 0.4.60).

## Current follow-up: 0.4.60

Target: the 42.21 playtest of 0.4.59 (console of October 14). Live evidence
from that console: the 0.4.59 preload works (`[WTAGarou][Preload] wolf +
Crinos assets ready (5.1 s)` at spawn, `0.1 s` after a coat change) and the
Java 0.4.59 banner printed. Three defects were found, two of them mine.

Item scripts (the "silver shells give an error" report):
`Lua(Vanilla).performRecipe> NullPointerException ... setAlcoholPower ... at
Item.InstanceItem`. B42.2x item scripts set the kind of item with
`ItemType = base:<kind>`; the legacy `Type = Normal` keyword is silently
ignored (B42.20.2 `Item.DoParam` only knows `ItemType`), so every silver item
and the three spirit-gift books had no item type and could not be
instantiated. Our 0.4.11 saddlebag items already used `ItemType =
base:container`. Fixed in `silver_items.txt` (12 blocks) and
`spirit_gifts.txt` (3). silver_ammo_test asserts no `Type =` keyword remains.

Ammunition catalogue (the recipe-hover errors): `InputScript ... Invalid
input. line: item 10 [Base.223Bullets]`. B42.14 removed .223 ammunition
(MSR700 uses 5.56) and added .357 Magnum; the 42.20.2 Lua tree lists the
vanilla set as ShotgunShells, Bullets357, Bullets38, Bullets9mm, Bullets45,
Bullets44, 3030Bullets, 308Bullets, 556Bullets. `.223` removed everywhere;
`.357 Magnum` (`Base.Bullets357`) and `.30-30` (`Base.3030Bullets`) added,
10 rounds in, 10 silver rounds out like every other bullet calibre. The
4,500 `ISWidgetInput.lua:336/337` hover errors came from the empty .223 input
list. Note for later work: `PZ-reference/pzmcp-b42/media/scripts` predates
42.14 and is stale for ammunition; `PZ-reference/vanilla-lua` is 42.20.2.

Nitrate vessel ("any glass container, nothing plastic"): the vessel slot is
`item 1 tags[Glass;GlassBottle] flags[IsEmpty]` plus
`OnTest = WTAGarou.SilverAmmo.OnTestNitrateInput`, which refuses Glass-tagged
items that are not fluid containers (windshields, shards) and any vessel with
fluid in it. Plastic never carries the Glass tag. The vessel is used up with
the mix: `ReplaceOnDeplete = Base.EmptyJar` was removed, because a beer
bottle must not come back as a jar. Guide page 6, tooltips, Steam notes
updated.

Crinos "slidey feet": root motion. Player locomotion is animation root
motion handed over by `IsoPlayer.getDeferredMovement(Vector2, boolean)`
(vanilla scales the same vector for its invisible-sprint cheat). The Crinos
model is drawn at 1.44x, Glabro at 1.24x, so the visible stride was that much
longer than the ground covered. `StridePatch`/`StrideRuntime` scale the vector
by `WTAGarou.Traits.<form>.stride` (= modelScale) in locomotion states only
(PlayerActions/Strafe/Aim/PathFind/WalkToward/DraggingCorpse); climbs,
falls, get-ups, hit reactions, attacks and seated poses keep vanilla root
motion. Net speed is cadence x stride, so the cadence multipliers dropped:
Glabro 0.95/0.95/0.92/0.95 x 1.24 (net 1.18 walk, was 1.10); Crinos
0.90/0.90/0.85/0.90 x 1.44 (net 1.30 walk, 1.22 sprint; was 1.20/1.15).
Wolves have no stride entry: their gait tuning is locked. Numbers are
tunable in Definitions (`/garou reload`).

Right-stick look while seated: NOT the mod. B42.20.2
`IsoPlayer.update` computes the seated head-look (`isHeadLookAround`) from the
`AimingReticle` screen position, not from the stick vector; with a gamepad
the reticle sits where precision aim parks it (ahead of / above the player on
screen), which is north-ish in iso space: facing west the head turns right,
facing east it turns left, exactly the report. Nothing in WTAGarou touches
AimingReticle, head look or forward direction for a Homid (`WolfSeatedLook`
is wolf-forms-only and sitting-on-furniture-only). Reproduce with the mod
disabled to confirm; mouse look works because the reticle follows the mouse.

Testing kit: `/garou silver` (Test Panel "Silver kit") now also adds 2
Fertilizer, a CarBattery1, Pliers, File, Screwdriver, an Empty Jar, 2 Silver
Fragments and a box of shotgun shells (`WTAGarou.Debug.SILVER_CRAFT_KIT`), so
the chain can be tested outside debug mode.

Static suites pass (Lua 30 PASS, silver_ammo_test 130, stealth_voice 281,
rage_engine 633; Java 21 PASS incl. the new StrideTest 21). Live
confirmation pending; see [SILVER_FIXES_STRIDE_0460.md](SILVER_FIXES_STRIDE_0460.md).

## Current follow-up: 0.4.59

Target: the second, cheaper silver route (silver nitrate coatings), the
forge-skill rule, logical exceptions to the "silver in the name burns" rule,
the Werewolf Guide / Steam description notes, and the first-shift model pop
("big guy in underwear" between the end of the first Crinos/Hispo/Lupus channel
and the model appearing). 0.4.58 is still awaiting its live test; nothing from
.56/.57/.58 was changed except the retry cadence noted below.

Silver nitrate: `WTAGarou_PrepareSilverNitrate` (2 fertilizer uses + car
battery destroyed + Silver Fragments + empty jar, opened with knife /
screwdriver / pliers, kept, no skill) -> "Jar of Raw Silver Nitrate", a
CantEat cookable that the vanilla cooking system turns into "Silver Nitrate"
(4 applications) on any heat source. `WTAGarou_CoatSilverNitrate` (metal
melee weapon kept + 1 application, no skill) -> "Silvered <name> (12)": 10% of
max condition eaten (floor 1), 12 landed hits (zombie or Garou) each spend a
charge, then the name reverts and the wielder gets `silver_worn_off`. Forged
"Silver" weapons cannot be coated; coated weapons can be re-coated (reset to
12, condition paid again). Numbers are the user's choices.

Forge skill: `WTAGarou_SilverWeapon` keeps `Blacksmith:1` as a floor; OnTest
also requires the Blacksmith level vanilla asks for to forge that weapon's
blade/head (`WTAGarou.SilverAmmo.FORGE_LEVELS`, derived from B42.20.2 scripts;
loot-only twins inherit; unforgeable weapons use the floor).

Contact exception: `WTAGarou.Silver.contactSilver` = itemIsSilver AND NOT
sealed (tag `WTAGarouSealedSilver` or type in `SEALED_TYPES`). Both jars are
sealed; held/worn bare silver still burns; weapon hits still use itemIsSilver.

First-shift pop: Java `WTAGarouJava.preloadForms(body, head, wolfTexturePath)`
warms the wolf model + clips, the Crinos head model and the coat's body/head
textures; Lua `Visual.preload` calls it from every refresh (so from
OnCreatePlayer) and polls until "ready". "pending" answers from
setCrinosCosmetics/setWolf are now re-asked every 0.1 s (was 1 s), giving up
after 60 s (was 60 attempts). Expected live effect: the first shift shows the
model on the same frame the channel ends, or within a tenth of a second.

Translations: new `Translate/EN/Recipes.json` (both `<name>` and
`Recipe_<name>` keys, since Translator.getRecipeName looks the raw name up in
the Recipes map) and `Tooltip.json`. Observation, unchanged: the IGUI_ keys in
`UI.json` are read from the IG_UI map by Translator, so they do not resolve;
the HUD uses its own DENIAL_TEXT table and is unaffected.

Static suites pass (Lua 30 PASS, silver_ammo_test 119, rage_engine 633,
crinos_cosmetics 45; Java 20 PASS). Live confirmation pending; see
[SILVER_NITRATE_PRELOAD_0459.md](SILVER_NITRATE_PRELOAD_0459.md).

## Current follow-up: 0.4.58

Target: the Hispo "machine-gun bite" that appeared only while holding an
electric guitar, quadruped lockouts for firearm handling / crafting /
mechanics, the Metis Crinos exit line at 55 Rage, and the first Wits slice:
craftable silver ammunition, silvered melee weapons and a located Silver Burn.
User-confirmed after .57: makeup hide/restore, headwear fit and the hidden
head depth patches are all fixed ("everything seems to work just fine").
Those join the locked .56/.57 behaviours. Do not change the .56 accessory,
makeup, ownership, clothing-policy, texture-refresh or .57 head-cull code.

Guitar: the item script's BaseSpeed 1.1 x two-handed heavy 1.2 inflates the
engine's CombatSpeed; the Skully "Heavy" table and the Java heavy recovery cap
(4) then stacked on the fixed-length derived Wolf_attack clip. .58 makes jaw
attacks weapon-neutral on both sides (Lua `biteSpeed` divides the weapon class
factor back out and caps at 1.11; Java `CombatRuntime` uses one JAWS_CAP=12
whenever the wolf body is active). Human forms keep the Skully caps 12/12/1/8/4.
Hypothesis, not yet shown live: any "Heavy" two-hander (sledgehammer)
reproduced the same bug.

Paws: `WTAGarouPawGuard.lua` refuses the whole reload family, firearm radial,
crafting/build/dismantle/fix, vehicle mechanics and fuel transfer for Hispo and
Lupus with HUD denials (paws_firearm / paws_craft / paws_mechanic). Firing is
already swallowed by the existing JawsAttackPatch. `RECIPE_WHITELIST` ships
empty by design; Crinos keeps thumbs (only vehicle seats remain blocked).
Metis: CRINOS_LOCK_ABOVE_BERSERKER 35 -> 55, tooltip updated.

Silver: eight silver round variants (one per vanilla calibre), B42 craftRecipe
scripts (shells: 6 + fragments + pliers; tips: 10 + fragments + file + pliers;
forge: metal melee weapon + 2 fragments + charcoal + hammer + tongs at a forge),
homogeneous loads only (mixed refused), per-shot silver flag, located burn via
the Java BodyDamage hit recorder (no record = clothing absorbed = no burn).
Multiplayer sync of silver counts is NOT in this slice.

Full static suites pass (Lua 30 suites incl. new silver_ammo_test 78 and
paw_guard_test 52; Java incl. new SilverHitTest). Live confirmation pending;
see [Wits first slice and paws](WITS_SILVER_0458.md).

## Current follow-up: 0.4.57

Target: Crinos head-area patches that expose the floor through the replacement
head and, per the user's report, vehicles behind it.
User-confirmed after .56: makeup now hides AND restores; scaled hats/accessories
fit well enough. These join the locked .6 head size/orientation and confirmed
split-screen behavior. Do not change the .56 accessory, makeup, ownership,
clothing-policy, or texture-refresh implementations.

Source evidence: masking the human head only changes its composed texture;
the original skinned head geometry still participates in body rendering.
Depth involvement is a hypothesis consistent with the screenshots/report,
not a captured GPU diagnosis. .57 contracts only Bip01_Head's matrix in the
registered Crinos body's copied render palette, around its current animated
pivot. The shared pose, model/mesh/PNG assets, head attachment, accessory
matrices, and other body bones are untouched. Contraction is 0.001 for the
hidden human head only, NOT a change to the visible head's 0.6 scale.
Apply after native palette generation, before shader-property publication.
Use the mesh's bone index for the palette and the animator's index for the
pose; never assume those indices match.

Full static suites pass, including 1,487 new palette/advice checks and the
existing 2,128 headwear matrix checks. Live elimination of the patches and
neck appearance still need confirmation; see
[Crinos hidden-head depth follow-up](CRINOS_HEAD_DEPTH_0457.md).

## Current follow-up: 0.4.56

Target: Crinos makeup restoration and smaller head-worn accessories.
User-confirmed: .55 head orientation and **scale 0.6** are correct; makeup
hides in Crinos but fails to return in human forms. .51 split-screen repair
remains confirmed. Do not change head/body assets, form scale, healing,
Q timing, harness/carry, multiplayer ownership, or deferred shove animation.

Invalidate every body registration for the exiting character immediately,
without waiting for native pooled-instance reset. Gate compositor/face scope
on the live owner profile, and request model plus texture refresh on changes.
Keep saved makeup untouched; emit read-only saved-makeup counts on transitions.
Glasses are visible again. Contract static head-mounted clothing by 0.6
around the animated Bip01_Head pivot, including placement offsets, and
publish the corrected matrix to the instanced shader. Do not scale the
replacement head twice or alter shared animation bones/model scripts.
Skinned hoods and clothing involving other bones remain native.
Retain head-only hat/mask locations when entering Crinos; other clothing
damage, Lupus/Hispo drops, and manual Strip/Dress remain unchanged.

Lua/mod/Java .56 with rebuilt JAR. Static tests are not in-game acceptance.
Makeup return and actual accessory fit still need the focused live retest in
[Crinos headwear and makeup](CRINOS_HEADWEAR_0456.md).

## Current follow-up: 0.4.55

User explicitly requests Crinos head scale **0.6**, not the previous .675.
Keep the user-confirmed rotations/offsets. Hide makeup and glasses/eye-slot
accessories only in ready Crinos rendering, without unequipping, deleting
saved makeup, changing protection or mutating remote appearance snapshots.
Filter native temporary worn visuals and COPY saved body-visual lists.
Scope both population and texture composition; restore scope even on errors
and across nested non-Crinos renders. Human appearance returns through normal
model reset. Head-not-ready fallback stays vanilla.
Lua/mod/Java .55; rebuilt client JAR required. Keep .54 healing, .51 ownership
and voice fixes, GLB/PNGs, wolf rendering and deferred shove code untouched.
See [implementation and retest](CRINOS_FACE_VISUALS_0455.md).

## Current follow-up: 0.4.54

User report: glass/deep wounds close in Crinos, but a fully healed-looking
character continues limping through sleep, vehicle use and form changes.
Ordinary regeneration must finish the injury state, not merely visible flags.
Detect retained glass/bullets/stitches and nonzero wound timers; expel ordinary
foreign bodies and remove mature stitches BEFORE clearing removal-generated
wounds/timers. Existing hidden states age through the normal regeneration
window, so no fresh save or blanket body restore is required. Never force
WalkInjury/WalkSpeed or suppress unrelated injuries/equipment penalties.
Failed cleanup retains mature progress and logs once for safe retry.

Requested modest survival rebalance: ordinary HP/bleeding taper throughput
reduced 20%; wound completion 75s Crinos / 225s Hispo-Glabro. Preserve bite and
Wyrm 300/900s clocks, including hidden bite timers, and all silver blocking.
Healing clocks are keyed by character rather than shared offline online IDs.
Lua/mod .54; Java remains .52 unchanged. Head orientation is user-confirmed;
current requested head scale is .675, awaiting size confirmation. Do not touch
head assets, .51 split-screen/voice fixes or explicitly deferred shove work.
See [healing repair and playtest](HEALING_REPAIR_0454.md).

## Current follow-up: 0.4.53

The user's .52 retest confirms the head is upright but still backward.
Preserve that confirmed up axis, scale 0.5 and zero offset; apply a 180-degree
facing correction about fitted head-local X. Direct mount becomes 180 0 -90;
inverted self mount becomes 0 0 90. Assert both preserve up and negate forward.
Definitions/mod .53; Java remains byte-identical .52. GLB, PNGs, body scale,
split-screen, voice and attack code untouched.
Shove still shoves per user retest. Await fresh .52/.53 CrinosAttackDiag log;
do not call the attack fixed or blame held equipment. See
[facing-only retest](CRINOS_HEAD_FACING_0453.md).

## Current follow-up: 0.4.52

The user confirmed .51 fixed the reported split-screen problems. Lock those
HUD/network/controller changes and the 200/400ms Q voice gates.
Current playtest exposes the authored Crinos head facing backward/rolled onto
its right side and about 2–3x too large. Body-space fitting did NOT justify
the previous zero-rotation mount. Restore the earlier placeholder orientation
using the user's recorded Blender quaternion, converted to glTF space, while
querying the engine's actual self-attachment inversion flag. Apply model-script
scale 0.5 to the HEAD ONLY; zero offset, body/form scales, GLB and PNGs unchanged.
Log chosen mount and actual instance scale. Fit remains pending live retest.

The user explicitly confirmed testing the shove with empty hands. The toolbox
in one screenshot does NOT explain away that test. Keep the animation issue
unresolved/lower priority; add two read-only local swing diagnostic samples
for loaded nodes, eligibility and current clips, without changing attack rules.
Definitions/mod/Java .52; rebuilt JAR required. See [fit and retest](CRINOS_HEAD_FIT_0452.md).

## Current follow-up: 0.4.51

Online multiplayer takes precedence over split-screen. Keep native
sendClientCommand(player,...) and server authority. Replies now carry the
server-selected recipient online ID; in pure local play the bridge passes the
exact recipient object. Never apply a tagged reply to a different local actor,
or guess a recipient for untagged replies with multiple local players.
Howl/visual broadcasts retain their existing owner-based paths.

Rage HUDs, HUD controls, shift/howl channel displays and Crinos countdowns are
per-character; global getPlayer must not select their owner. Preserve the
working .48 native title-drawing fix and the native controller radial lifecycle.
D-pad-down gets a Rage panel toggle immediately after Howl, using wta_shift.png.
Keep the primary HUD.instance compatibility alias strictly tied to slot zero.

Java Q voices use a per-character monotonic real-time gate: 200ms standing,
400ms crouched. Suppressed presses do not emit audio, world noise, text or
pending Crinos roar effects. Do not reset the gate during voice-profile refresh.
Crinos knockback stays server-gated at five seconds; full Howl stays unchanged.
Definitions/mod/Java .51. No model/PNG, balance, corpse, server gameplay,
unarmed swing or native weapon changes. See [evidence and tests](LOCAL_PLAYERS_VOICE_0451.md).

## Current follow-up: 0.4.50

Empty-handed, standing Crinos uses Bob_Attack1Hand01_Hit in place of the shove
pose, via one additive, condition-gated player/shove node. Keep native ShoveAnim
flags and exactly one collision event: this is NOT a damage/knockback rewrite
or a hidden equipped weapon. Only empty primary AND secondary hands qualify.
Ground stomps, armed shoves/attacks, other forms and corpse/grapple states stay
on their existing nodes. Play verified LongSpikedClubHit on local zombie-contact
callbacks, never a miss; refuse missing sound events instead of guessing.
Observer animation eligibility uses existing validated visual snapshots, not
remote modData. Definitions/mod .50, Java remains byte-identical .49.
No GLB, PNG, Java, balance, corpse, controller/HUD or wolf runtime edits.
See [implementation and focused test](CRINOS_ATTACK_0450.md). Native animation,
contact feel and two-client audio remain unverified until playtested.

## Current follow-up: 0.4.49

Replacement static Crinos head uses the wolf UV atlas for every shipped coat.
White/Black join Timber/Brown/Blonde/Brindle through the existing shared registry
and startup grid. Keep saved Timber key `default`, identity locks, per-instance
textures, pending/retry behavior and human head/hair/dress masking.
The user dropped the proposed female F_ texture set: both sexes use the authored
CrinosBody atlas; female UV/neck fit still needs a live check. Preserve every PNG,
including the transparent human-head area. No head scaling or vertex/UV edits.
Keep zero mount rotation/offset and scale 1 as the new export's fitting baseline.
The old exported head used BLEND despite an opaque wolf texture; the user
confirmed disconnecting shader Alpha in Blender fixes the viewer rendering and
pushed the corrected export as 1c834fd. Preserve that exact GLB without edits.
Definitions/mod/Java .49; ship the rebuilt JAR, not only Lua. All prior gameplay,
HUD/controller, harness/gear and corpse behavior stay frozen.
See [implementation and retest](CRINOS_COATS_0449.md). Viewer appearance is
user-confirmed; head-bone alignment and body fit in game are NOT yet confirmed.

## Current follow-up: 0.4.48

Oct 8 Deck console confirms .47's drawTextCentreStatic crashes on undefined
getScrollX/getScrollY and aborts the entire HUD prerender before body content.
This supersedes the .47 Static-helper recommendation below. Draw the title
through native UIElement.DrawTextCentre with actual getXScroll/getYScroll
offsets; do not alter collapse state or patch vanilla globally. Tests must
not invent scroll aliases, must reproduce the old failure, and must verify
the expanded meter after the title draw as well as collapsed updates.
Only HUD drawing and version metadata change; all .47 controller work stays.
Definitions/mod .48, unchanged Java .46. Live Deck rendering remains pending.

## Current follow-up: 0.4.47

Deck: real copied mod folder fixes missing trait; official ZombieBuddy
2.3.4 loads the existing Java 0.4.46 module. No additional loader jar.
The title fix must use drawTextCentreStatic because the normal helper
suppresses all text when collapsed. Keep strict red thresholds and live
updates. Native social wheel gets Howl/Strip/Dress, native map wheel gets
five forms/Resist, no nested Garou menu or standalone forms key handler.
Preserve native entries, pause gates, focus and release/cancel behavior.
Rage toggle stays optional but is unbound under a new binding id to retire
saved G/alternate shortcuts. AtomUI diagnostic-label fallback prevents the
observed getSimpleName exception from aborting printed-media focus transfer.
No balance, Java, art, or transformation-rule changes. See
[Deck follow-up](PLAYTEST_FIXES_0447.md); live Deck verification pending.

## Current follow-up: 0.4.46

Oct 7 evening: user confirms formatted spacing, auspices, howl audio and
corpse pickup/deposit rotation. Occasional trunk alignment is explicitly
deferred. Changes: collapsed live bold-style Rage title (red <25 or >75);
contentment pull 0.30 -> 0.21, damage-dealt Rage 0.10 -> 0.15; native
medium fur-insulation floor on Crinos/Hispo/Lupus; public console rewrite
helper with a cross-package woven execution regression. The >=95 pause,
howl rate and all confirmed mechanics remain unchanged. See
[playtest notes](PLAYTEST_FIXES_0446.md) and
[copy and coat guide](COPY_AND_COATS_0446.md). Awaiting live verification.

## Current follow-up: 0.4.45

Oct 7: Werewolf Startup gains a Baseline Rage row (30-70, one per auspice,
lore in the tooltips) locked with true form and coat; Rage drifts toward
that baseline when the character is fed and watered (no Hungry / Thirst
moodle, Well Fed on top), paused in the 95+ frenzy band; howls settle on
the baseline too. Lore names moved to tooltips: Werewolf trait, Rage panel,
Werewolf Startup (opened from the panel's Startup button, no world entry),
Werewolf Guide, Werewolf Cheats (admin-only world entry; "/garou cheats").
"/garou" commands now work in the Lua console (Java rewrite) and in
multiplayer chat (ISChat wrap). Rich text gaps fixed everywhere via
WTAGarou.Rich. See [note](STARTUP_AUSPICE_0445.md). Unverified in game.

## Current follow-up: 0.4.44

Oct 6 late playtest: Definitions reload no longer wipes the Howl / Silver /
VehicleShift module functions (silent howls); rage from damage dealt
halved; shoulders ground grab held at the carry distance; a body dropped
into a trunk / seat / trailer plays as a pose-only idle without the deferred
rotation. Lupus drunk driving (0.4.43) confirmed in game. Unverified: the
four 0.4.44 changes.

## Current follow-up: 0.4.43

Lupus drives like a drunk: B42 intoxication held at 65 (DRUNK moodle 3)
while Lupus is the driver, real value restored afterwards; the vanilla car
controller supplies the input delay and swerve. The old module had been a
silent no-op on Build 42. Unverified in game.

## Current follow-up: 0.4.42

User confirmed the .41 silver cue, wolf true form clothing, reversed drag
walk, trunk drag-out offset, stowing, vehicle impact sound and scaled audio.
Fixes: grip-aware corpse offset (extra follows the node offset's sign), still
tail during corpse pickup/put-down, 5 s knockback cooldown on standing Q roar
(noise every press), Hispo/Lupus melee reach x1.3, picker named Garou Startup
everywhere. See [note](PLAYTEST_FIXES_0442.md).

## Current follow-up: 0.4.41

Silver burn reaction only; .40 stays frozen and unverified. Each burn
application (fresh contact burn per part, every silver weapon hit) reaches
the owner through one path (`Silver.announce` -> `SilverReact`): notice,
red `SILVER BURN: part` warning for 3 s, halo, and a per-form cue at most
once a second — vanilla "PainFromScratch" voice for Homid/Glabro, the
Crinos/Hispo/wolf growls for the other forms. Burn mechanics untouched.
See [note](SILVER_REACTION_0441.md).

## Current follow-up: 0.4.40

Playtest fix batch; the user confirmed the .39 Berserker balance, vehicle
damage/restrictions, window smash and picker lock, so those are frozen with
every earlier lock. Picker: selected true form/coat/gear shows a heavier
border and tinted background, no extra text; locked footer names Wolf gear.
Console: `WTAGarouResetIdentity()` / `garou("identity reset")` and a Testing
panel button; slash commands cannot work in the Lua console. Wolf corpse
handling (Java): pickup/lay-down clips play Wolf_eat retimed to the human
action (wolf marker, deferred rotation off), container throws stay idle,
gait clips while dragging play the wolf pose backwards, stationary clips
while dragging/throwing switch deferred rotation off (vehicle-drop spin).
Bite filter adds isGrappling and the Java corpse-clip flag. Wolf grapple
offset: Hispo +1.0 m, Lupus +0.7 m, only while dragging. Crinos/Hispo stow
and put down corpses through vanilla becomeCorpseItem / pickUpCorpseItem.
Mod audio: every cue scaled by the Sound Effects slider and capped at 75%.
Seated shift damage plays VehicleCrash1. Nothing in .40 is confirmed in game.
See [engine findings, change contract and playtest](CORPSE_AUDIO_0440.md).

## Current follow-up: 0.4.39

Feature push on top of an unverified .38; every .38 and earlier lock stands.
Berserker breed: trueForm "Glabro", label "Berserker", BaseForm Glabro, Crinos
RageRequired equals its cost (10), drain CRINOS_DRAIN_BERSERKER (-0.5/s), exit
lock CRINOS_LOCK_ABOVE_BERSERKER (35). Everyone else: Crinos entry 55, drain
-1/s, exit lock CRINOS_LOCK_ABOVE (75). TransformRequest denies with
`crinos_locked` (carries lockAbove); forceDepletedShift ignores the lock.
Bulk forms Crinos/Hispo: vehicle entry blocked in Java and Lua; completed
seated shifts damage the seat door and window by VehicleShift.damageFor
(Crinos 38 / forced 75, Hispo 25), 2% full smash, VehicleEjected to the owner
who exits and, when smashed, takes setScratchedWindow + PainFromGlassCut.
Window climb: open unbroken IsoWindow is smashed bare-handed first; the climb
itself is never skipped. Identity picker: three true forms, staged coat,
Confirm with an Are-you-sure dialog, server lock on data.identityLocked;
wolf gear stays changeable. Nothing in .39 is confirmed in game.
See [design, change contract and playtest](BERSERKER_BREED_0439.md).

## Current follow-up: 0.4.38

User confirms .37 standing Q knockback, seated wolf head look and corpse
pickup orientation. Preserve those paths and all confirmed harness/gear/coats.
The remaining release clip is Bob_LayDown_Person_OnBack, missed by the original
pickup/putdown predicate. Include LayDown only with person/corpse/deadbody.
Do not alter the player's own death or ordinary lay-down/sleep behavior.

The pickup bark persists in .37. The strengthened filter checks native
PlayerDraggingCorpse and performing-grab state, both at the swing event and
before a deferred bite sound on the next local update. Attack/damage timing
is untouched, genuine damage still yelps and deliberate Q is unchanged.
Bounded reason/state diagnostics support the next playtest; do not declare
the bark fixed from fixture tests. Radial idle title is Resist The Change,
preserving its line break and the existing active countdown.
See [follow-up and test](CORPSE_FOLLOWUP_0438.md).

## Current follow-up: 0.4.37

User confirms .36 harness fit, attachments and coats. Freeze those systems
and authored assets. No female Crinos or Crinos head changes were requested.
Standing Q roar now explicitly shares completed-entry knockback, server target
selection and owner/replay rules. Keep the existing 45-tile roar noise, including
server-side noise for accepted MP requests; crouched growl has no burst.
No extra Rage cost or long ability cooldown; a 250ms request flood guard applies.

Corpse pickup/putdown uses the authored wolf idle pose and Translation_Data,
never donated human root rotation. Keep native corpse interaction and the
player's own death path intact. Suppress bite audio on grapple grabs only.
Eating/drinking takes a full-body mask at creation and after layer transfer.
HeavyBreathing must map to idle, not eat.

Furniture Ctrl-look uses the engine's smoothed normalized head input and native
head-angle limit, applies model-space yaw at the head pivot after pose sampling
and before model/skin transforms, and never restores humanoid spine twists.
Standing/get-up/dead/human/Crinos paths remain untouched.
See [implementation and focused playtest](PLAYTEST_FIXES_0437.md).

## Current follow-up: 0.4.36

User confirms .35 harness is visible, follows walking/sitting and changes
to Camo immediately. Keep all of that. Its oversize/constant-size fault is a
shader-path mismatch: B42 Shader.startCharacter uses xfrm for static meshes
but the palette for skinned meshes. Harness must share the body's FinalScale
factor, BODY_SCALE times the CURRENT form scale, with exact slot restoration.
Do not also bake that multiplier into its xfrm. This supersedes the earlier
harness matrix-scale rule, not the unchanged static bag/cargo rules.
Do not retune authored art or the existing form scales to compensate.
Crinos Q roar is logged; the existing AoE runs on completed Crinos entry,
not Q. No combat behavior change or Crinos head work in this patch.
See [scale correction and playtest](HARNESS_SCALE_0436.md).

## Current follow-up: 0.4.35

The .34 playtest confirms the corrected hook runs and both carrier variants
attach, but the harness model has no skin data. Native attached-item loading
imports static first; the mesh asset cache uses mesh name without static mode.
Prime ONLY the two allowlisted harness skinned scripts on entry to
`ModelManager.addStaticForcedTex`. Native carrier construction then continues
unchanged, using the already-requested skinned mesh. Keep .34's initModel hook.
Never repair this by copying wolf skin data, mutating/reloading shared meshes,
or changing bag/cargo transforms. A full restart is required to clear the
old mesh cache. See [cache diagnosis and test](HARNESS_CACHE_0435.md).

## Current follow-up: 0.4.34

B42.21 builds the harness skin palette in base render-data
`initModel(ModelInstance, parentData)`, not `init()` (which takes no arguments).
Prepare before that base method; the world subclass caches model and texture
after its super call. Fixture tests must preserve this split and inheritance.
Optional PZ_JAR checks inspect the user's real class bytes and weave the actual
ZombieBuddy advice without loading the game. Do not distribute engine binaries.
The .33 playtest confirms bags visible but no harness in either variant.
Preserve the bags and assets; .34 rendering still awaits a full-restart test.
See [harness follow-up](HARNESS_FIX_0434.md).

## Current follow-up: 0.4.33

The authored harness is skinned to the wolf, not rigid cargo. It retains its own
skin data and shares the wolf animator before palette initialization, with no
Spine2 mount, self transform or inverse-scale compensation. Keep all saddlebag,
mouth and hotbar transforms unchanged. Preserve the authored assets and all
gameplay contracts below. Black/Camo is owner-validated saved cosmetic state,
replicated to observers without changing peer mod data. Full implementation
and the required in-game checks are in [Wolf Gear notes](WOLF_GEAR_0433.md).

## Current follow-up: 0.4.32

Latest user playtest confirms the Timber load, Crinos head yaw, hidden Dress
region, coat changes, and initial wolf corpse. Lock those behaviors and preserve
the user's efb4a07 attachment tuning. Reanimation is a separate human zombie
and is deliberately not changed in this maintenance patch.

Ground get-up must recognize Bob_SitGround_Out and Bob_SitGround_OutQuick even
when forceGetUp is false. Reuse Wolf_getup forward once, restoring pooled flags;
do not regenerate the user's animation assets. Bob_SitGround_EndDeath is death.

Firearm kit uses AmmoType.getItemKey() for B42 ammo objects. The registry
representation base:bullets_308 is not an AddItem key. Legacy full-type strings
remain supported; report unknown types rather than guessing. Include the native
double holster for two pistol slots, without changing clothing-slot exclusivity.

This build is Resolve (transformation/Rage). Hunter trait, craftable silver
ammo variants and future skill buffs belong to 2.0 Wits and are deferred.

## Current follow-up: 0.4.31

The latest true-form request overrides the earlier universal-Homid rule.
Human-born defaults to Homid; Wolf-born defaults to Lupus. Every other form
reverts at displayed zero Rage, before moodle gains rescue it; the chosen base
form does not repeatedly transform at zero. Startup selection applies the base
once when initially Homid. Save/load retains the current form and identity.
Changing identity later is not a free-shift command. Only allowlisted identities
and coats are accepted from the owner, and not during a pending shift.

Wolf-born corpse visuals use a temporary HumanVisual copy and a separate native
atlas AnimSet with Wolf_dead. Do not change the corpse object type, inventory,
loot, saved human appearance, resurrection rules, or reset dying animation tracks.
Missing assets and decomposed skeletons keep native fallback. Actual corpse
appearance, persistence and multiplayer remain pending visual testing.

Silver contact keeps one-second mild onset and wash/bandage/regeneration rules.
Severity follows a 60-second S-curve, 2 to 75; damage factor .04 to .85. Guard only
the matching native silver burn tick: stop at 20 overall or 5 part health. No
health refund, global invulnerability or reduction to external damage.
Fresh safe raw food is protected; rotten, tainted and explicitly poisoned food
retains vanilla effects. Frozen-food unhappiness remains completely unchanged.

Burst radius is now 3 tiles, otherwise preserve .29 completion/LOS/authority rules.
Preserve user-tuned attachment transforms. Republish actual item aliases on
equipment events. Hide held containers only, without unequipping them or altering
worn saddlebags. Traversal phases keep native durations. Ground forceGetUp and
sit-exit names select the authored forward-once reversed asset.

Crinos hides Dress in addition to the replaced Head, not chest/legs/clothing.
Head mount has a quarter-turn correction pending playtest. Timber is the author's
new default; Brown is the renamed original. Do not restore obsolete filename
references or regenerate authored meshes. Brindle/Timber swatches only were built.

## Current follow-up: 0.4.30

Crinos cosmetics keep the native human skeleton, scale, graph and clothing.
The prototype head and rigid neck cuff are render-only additions, not worn items.
Head masking and hair suppression require a successfully attached replacement.
Coat-selected base fur enters the normal compositor, not a DrawChar texture
override; body masks, clothing, blood/dirt and saved human identity must survive.
No tail or digitigrade changes. Pool reuse must clear body-role bookkeeping.
Missing assets wait with bounded retries and missing bones leave native visuals.
The GLB is author-replaceable; NEVER rerun its generator over an authored edit.
See CRINOS_COSMETICS_0430.md for static vs skinned limits and test status.

## Current follow-up: 0.4.29

Crinos burst lives in the authoritative completed-shift path, never visual
refresh or a new client-requestable power. One reservation produces one
burst. The shared filter checks zombie type, NPC adapters, life, same floor,
radius and collision LOS (doors included). Native stagger only: no weapon
Hit call, damage/XP/Rage awards, forced floor flags or coordinate movement.
Server-owned zombies are mutated on server; selected client-owned IDs are
broadcast and only their current owning client mutates them, once per serial.
Range is rechecked at receipt. Network transfer/drop/latency remains an
in-game test concern; do not advertise this as verified multiplayer.

Coat picker stays at least 40px from the viewport's left edge, not x=0.
It still follows the HUD's x when farther right and starts 12px below it.

## Current follow-up: 0.4.28

The user confirmed Blonde survives save/continue and the saddlebag appears
and disappears with the worn bag. Preserve those behaviors and the latest
author positions from 9039285. Slot offsets and pivots intentionally use
different coordinate spaces; document this rather than swapping axes.

Silver: one-second onset, INITIAL_BURN 2, growth 0.05/s capped at 30 (never
lower an existing larger burn). Tick damage scales from 4% to 20% of vanilla
with severity. Only the native burn damage expression inside DamageUpdate
is reduced; ordinary wounds, weapon-hit multipliers, washing, bandaging and
healing remain unchanged. Never refund health as a substitute. A healed
or unmarked part has no damage override, including after trait removal.

Coats: shared allowlist entries drive buttons and texture paths. Java paths
are restricted to media/textures/Body/WTAGarou_Wolf_SUFFIX.png. No directory
scan, client-supplied arbitrary path, or shared model mutation.
The picker starts 12px below the existing main HUD, screen-clamped.

Sit/get-up: match sit-on-ground before generic on-ground death handling;
authored reversed get-up plays forward once. Native reverse/loop parameters
must be restored after success or exception. No transition tiling for the
one-shot sit/get-up poses. Visual results remain pending the next playtest.

## Current follow-up: 0.4.27

Preserve the confirmed 0.4.26 harness/cargo matrix-scale path. Bag import
unit compensation affects tuning offsets/pivots only. Do not resize meshes
or shared models to fix displacement. Each wolf coat is stored per character
and selected from a server allowlist; only render-data texture changes.
Do not infer the client's split-screen index from server playerNum.
Keep original versus unset distinct, so saved Original suppresses the prompt.
Stomp matches both Stomp and Stamp names; movement slowdown stays separate.
Window action duration remains human-native, with wolf pose substituted.
Full-body stationary attacks and inert gait sublayers survive native mask
transfers; moving attack behavior stays unchanged.
The new sit idle holds the authored final pose; get-up reverses the authored
sit. These are generated assets, not newly animated breathing.
The initial forced-Crinos warning is 10 seconds. Resist still shortens later
warnings and retains the established hidden-rest formula.
See [patch and test notes](PLAYTEST_FIXES_0427.md). In-game results pending.

## Current follow-up: 0.4.26

Wolf gear must use matrix-based body-space scaling on both instanced and
non-instanced rendering paths. Do not also apply wolf FinalScale to it.
Top-level harness/bags retain the form multiplier; ordinary cargo cancels it.
Descendant weapon parts inherit their parent matrix without a second scale.
Publish the completed xfrm to ShaderPropertyBlock after placement; its matrix
is a copy, not a live reference to xfrm.
ModelInstance.reset forgets all role/scale/bone/attachment bookkeeping, without
writing old values into a recycled instance. Human preview gear remains vanilla.
Stationary attacks use the full wolf body on sublayers, including after native
layer transfer; moving attacks, root layers, movement locks and strafe behavior
remain unchanged. Stomp playback uses WolfGait.STOMP_SPEED, separate from bites
and gait. The authored sit clip is still pending the user's replacement.

## Current follow-up: 0.4.25

Attachment bone/scale preparation occurs before the transform matrix is
built, not only at DrawChar. Action override props are hidden on wolves;
ordinary held items keep mouth/secondary semantics. Chair root protection
is scoped to furniture nodes, not death. Gait slowdown never changes the
derived bite clock (`WolfGait.ATTACK_SPEED`). Glabro costs 20 Rage; Glabro
and Hispo carry bases are 14 and 17 (26/32 at Strength 7 before penalties).
Confirmed transforms clear HUD countdown/channel display. Preserve literal
nil/nil shift arguments and the existing death handoff. Visual outcomes
remain unverified; see [0.4.25 notes](PLAYTEST_FIXES_0425.md).

## Permanent user requirements

These requirements take precedence over cosmetic experiments and convenience
refactors. They were repeated after failed playtests and are not optional
tuning defaults. Changing them requires the user's explicit new instruction.

### Shifting: no action animation

- Every transformation uses **literal `nil, nil`**.
- Never substitute `"None"`, `CharacterActionAnims.None`, `""`, `WashFace`,
  `BuildLow`, or any fallback animation.
- `WTAGarouTransformAction:setActionAnim` deliberately ignores arguments
  and forwards only `ISBaseTimedAction.setActionAnim(self, nil, nil)`.
- Suppress `PerformingAction` and set `IsPerformingAnAction=false` after
  the setter and during the active shift. Do not repeatedly call the
  setter in `update`, since the setter can reactivate the action layer.
- Preserve forced crouch and free movement during shifting. Restore the
  prior crouch state on completion/cancellation.
- Preserve the timed-action duration, progress bar and server confirmation.
- Do not globally monkeypatch ISBaseTimedAction. Howl keeps Drink.
- Do not clear another action's variables when cancelling an unstarted shift.

The September 20 playtest log explicitly records
`shift action anim: nil, nil ok=true err=nil`, yet the user saw the
raised-arms pose. Therefore testing the arguments alone is not enough.
The [available BaseAction implementation](https://github.com/piromasta/PZDecompiled/blob/main/zombie/characters/CharacterTimedActions/BaseAction.java)
sets `IsPerformingAnAction=true` in `setActionAnim(String)`, regardless
of the argument. This is older reference source, not a verified dump of
the user's B42.20.4 engine. The corrective patch clears that known
animation-state flag as well as keeping the arguments nil. Its visual
outcome still needs the user's in-game test.

### HUD

- First position: `x=floor(screenWidth/12)-16, y=0`, constrained to the screen.
  The 16px left nudge was requested after the successful 0.4.2 playtest.
- Preserve user-chosen placement and pin/auto-hide state in player mod data.
- Migrate only unversioned saved coordinates exactly matching the previous
  default at the current resolution. Versioned and custom positions stay put.
- Clamp restored coordinates after a resolution change.
- `WTAGarouResetHUDPosition()` restores the requested top-of-screen default.
- Draw Rage numbers in **every** form, even with missing form color data.
- Rage bar color depends on Rage: gray at 0, saturated red at 100.

The supplied log showed repeated `WTAGarouHUD.lua:132` errors indexing
`form.color.r` when Hispo lacked a color. The new HUD does not read a form
color to draw the meter. A Hispo color is also supplied for other consumers.

### Visual scale and mesh safety

- Homid: 1.00; Glabro: 1.08; Crinos: 1.25; Hispo: **1.35**; Lupus: 1.00.
  Hispo changed from 1.25 in 0.4.9 under the September 23 request for
  another 5–10% size increase: 1.35 is exactly 8% larger. Lupus is unchanged.
- As of the successful 0.4.7 wolf playtest, these remain **form multipliers**.
  The user reported horse-sized wolves. Version 0.4.8 adds a separate 0.60
  wolf-body render normalization, pending in-game calibration. It applies
  only when the draw instance is the registered wolf mesh. Hispo is now
  1.35 times Lupus; human fallback, speed, reach and collision are untouched.
- Change visual multipliers only, not damage, speed, collision or carry stats.
- Retain WTAGarou-owned ZombieBuddy scaling without DynamicModelScale.
- The user confirmed this independent Java scaling works in game.
- With mesh swapping off, never call unexposed HumanVisual getters to clear
  an override the mod did not set. The playtest exposed
  `getForceModelScript` as unavailable on that Lua object.
- Keep wolf model/animation development separate from these regression fixes.

### Bag-slot observation

No bag exclusivity change is part of this patch. The
[official B42.13 notes](https://theindiestone.com/forums/topic/88501-build-42130-unstable-multiplayer-released/)
document moving satchels from `back` to a separate `satchel` body location.
Wearing a satchel alongside a back-slot bag is consistent with that change;
it is not evidence that Java scaling modified clothing slots.

## Required verification before committing

```bash
bash WTAGarou/tests/run.sh
```

This checks syntax, the existing visual tests, and channel/HUD regression
tests. The shift mock intentionally models the engine setter turning the
action layer on for a nil argument, then verifies our code turns it off.
It also injects hostile future config values and direct animation calls.
The HUD test removes **all** form colors before rendering all five forms.

For Java changes, additionally run:

```bash
bash WTAGarou/java/build.sh
bash WTAGarou/java/test.sh
```

GitHub Actions runs the Lua regression suite on matching pushes and pull
requests. A failing check flags the regression; this workflow does not
change branch-protection settings or guarantee every possible engine
behavior has been tested.

Local verification for 0.4.2:

- 28 visual/registry/starting-item mock assertions.
- 539 channel/HUD regression assertions.
- Negative controls: the previous channel fails because the action layer
  stays enabled; the previous HUD fails the startup-position test.
- Lua 5.1 syntax and Git whitespace checks pass.

Local verification for 0.4.3:

- 28 visual assertions, 544 channel/HUD assertions, 28 panic-trace assertions.
- Layout migration preserves custom coordinates and pin state, and cannot
  repeatedly shift a versioned layout left.
- Panic tracing is disabled by default and read-only. Missing APIs return
  unavailable values, never a fabricated zero; logging has time/line limits.
- The latest user playtest confirmed Hispo Rage text and believable scale.
  The reported frightened-moodle flicker is **not yet diagnosed or fixed**.
  See [the panic trace guide](PANIC_TRACE.md) for the next test.

In 0.4.3, the Java JAR remained at 0.4.1. The current **0.4.4-direct-wolf**
release includes a new **0.4.4 Java JAR** and may require fresh ZombieBuddy
approval. The user explicitly requested Skully-style timing and work on a
real player-to-wolf cosmetic transformation. See
[the current implementation and playtest limits](WOLF_COMBAT_044.md).

Current additional contracts:

- Do not change global player AnimSet XML to speed up everyone.
- Shorten recovery only at the actual SetMeleeDelay event; never repeatedly
  divide the per-tick countdown.
- Do not double the standalone Skully swing handler.
- Direct wolf rendering keeps the same IsoPlayer, inventory and gameplay
  state machine. No animal/mount spoofing is part of this implementation.
- The direct-wolf escape command and return-to-human path are required.
- Validate embedded animation names, not just filenames. Preserve motion
  binary data when normalizing names.
- Treat the direct-wolf path as a prototype until its appearance, movement
  and combat have actually been tested in game.

Tests are not an in-game visual verification. Report that distinction
explicitly; do not promise that mock checks make regressions impossible.

## Confirmed wolf milestone and next control pass

The user confirmed that 0.4.7 renders both Lupus and Hispo and allows attacks.
Preserve the scoped native clip loader and direct IsoPlayer body substitution.
That playtest also reported oversized wolves, poor movement/turning, doors
not opening and "Walk to" not working. Solo rendering success is not
multiplayer verification or proof of complete player-action compatibility.

Version 0.4.8 disables animation-driven wolf root rotation while preserving
native player turn rates. It does not yet provide human-equivalent movement
displacement or a distinct heavier Hispo turn radius. Keep those limitations
explicit. See [the focused patch and next test](WOLF_CONTROL_048.md).

Version 0.4.9 addresses the next playtest with a namespaced derived-clip
adapter that retains player timing/identity and directional root movement.
It does not copy human skeleton poses into wolf bones. Action bone masks
are retained where the named bones exist, rather than giving every upper
layer full-body/root influence. See [motion and death follow-up](WOLF_MOTION_049.md).

The new log also showed the engine selecting the null enum overload of
`BaseAction.setActionAnim`. A short Java scope around the unchanged literal
`nil,nil` setter skips null dereferencing for that transformation owner only.
The Lua base class is not monkeypatched, and other actions retain normal
behavior. Both successful and exceptional paths must release that scope.

Version 0.4.10 moves all wolf travel to the `Translation_Data` marker
(Bip01 held flat in the GLBs), selects gait by clip name only, and adds the
berserk-Crinos Rage engine, per-form stamina refund, Java knockdown
stability and per-form regeneration. Moodle-to-Rage had been silently dead
on 42.20 because of the UPPER_SNAKE `MoodleType` rename. See
[berserk, motion and regeneration notes](BERSERK_MOTION_0410.md). The
0.4.9 death path (Wolf_death, then human corpse pose) was confirmed by the
user and is unchanged.

Version 0.4.11 fixes the shift strip (Build 42 `ItemBodyLocation` objects
were never matched, so nothing dropped), adds per-form voice, footsteps and
sight (Java `StealthRuntime`: Callout, DoFootstepSound(float), IsoZombie.spotted),
WolfMod body sounds for Lupus/Hispo, and an EXPERIMENTAL worn-container
saddlebag attachment on the wolf spine. Silver-burned parts heal at the
vanilla pace (never "not at all"). See
[audio, stealth and strip notes](WOLF_AUDIO_STEALTH_0411.md).

Version 0.4.12 answers the 0.4.11 playtest: the saddlebag attach no longer
re-enters itself from `OnClothingUpdated` (Kahlua stack overflow on wearing
a bag or hat) and is drawn on the wolf (sub-models attached at `WTAGarou_`
attachments are exempt from the human-gear hide); wounds age individually
and close only after their own per-form window (never "instantly" once the
form has been held); the Rage engine runs from `OnPlayerUpdate` in single
player and from the `OnTick` sweep on a dedicated server, throttled per
player; the wolf rig (human twist bones, limb reparenting, `Bip01`
counter-rotation) is re-stripped on every wolf track start; masked
sub-layers are inert for gait/idle clips and whole-body (`Bip01`,
descendants) for actions; `[Perf]` counters print every ~5 s while a wolf
is active. A `Strip` action queues vanilla `ISUnequipAction`s for the
items a shift would tear, damaging nothing. See
[playtest fixes](PLAYTEST_FIXES_0412.md). The 0.4.7 loader/body path, the
0.4.9 death handoff, literal `nil,nil` shift arguments and the Homid
"Rage rises" design are unchanged.

Version 0.4.13 answers the 0.4.12 playtest: the `WTAGarou_Saddlebags`
attached location is registered at load (the `no such location` stack on
load and on every clothing change is gone) and the saddlebag is pinned to
the wolf spine bone by `parentBoneName` with its offset on the bag's own
attachment (it drew at the character origin before: the black slab under
the wolf); Crinos requires 55 Rage; the Garou panel hides on death; wolf
pain barks are rate-limited (0.8 s) so a grab no longer floods and mutes
the emitter; a Java `TraitsRuntime` gives every Garou form raw-meat immunity
(no POISON from dangerous uncooked food), gives Glabro/Crinos/Hispo/Lupus
paws (the barefoot scratch loop is skipped) and scales the player's
`WalkSpeed`/`RunSpeed` variables per gait and `getTurnDelta` per form
(wolves faster in every gait, crouched Lupus at about a jog, Lupus turning
faster than Hispo); the primary-hand item is drawn from the wolf jaw
(experimental mouth carry, `WTAGarou.EnableMouthCarry`). See
[playtest fixes](PLAYTEST_FIXES_0413.md). Everything else listed above is
unchanged, including the 0.4.7 loader/body path, the 0.4.9 death handoff,
literal `nil,nil` shift arguments and the Homid "Rage rises" design.

Version 0.4.14 makes Rage situational: `REGEN_PER_SECOND` is 0 for Homid,
Glabro, Hispo and Lupus and -1/s for Crinos only. A healthy Garou holds its
Rage indefinitely; it climbs with negative moodles (Panic weighted x2),
damage taken and dealt, drops with Unhappy/Bored, is pulled toward 60 by
Well Fed and by howling. The 100-Rage Crinos countdown, the 55-Rage Crinos
gate and the 0.4.13 changes are unchanged. (The 0.4.12/0.4.13 paragraphs
above describing "Homid Rage rises by design" are superseded here.)

Version 0.4.15 reworks what a shift does to clothing: per-form profiles in
`ShiftStrip.FORMS`, damage as whole points off a T-shirt yardstick (engine
default ConditionMax 10; Glabro 1 and keeps everything on, Lupus 1 + 1 hole,
Hispo 3 + 2 holes, Crinos 4 + 3 holes, the last three dropping), headwear
and masks dropped but never damaged, the safe list unchanged. The panel and
both radials show Human / Near-Human / Berzerker / Near-Wolf / Wolf; tooltips
open with the lore name in colour and use the default tooltip size only
(the oversized Rage line overflowed). Moon-phase radial icons plus a
crossed-out T-shirt strip icon replace the fox heads. See
[clothing, icons and names](CLOTHING_UI_0415.md).

Version 0.4.16 adds Dress, the counter-command to Strip: both Strip and
shift drops record exact item ids in the player's Wardrobe; Dress finds
them in the inventory or any bag and queues vanilla wear actions innermost
first, reporting every miss on its own Garou-panel line and keeping the
entry for next time. Glabro now wears only 0.1 condition per shift
(accumulated per item), a Rage-forced Crinos deals double points with the
same three holes, and the vanilla `ClothesRipping` clip plays once per
tearing shift. The Berzerker button has a red border. See
[Dress and wardrobe](DRESS_0416.md).

Version 0.4.17 answers the September 26 playtest: the Garou panel is two
columns (forms left, Strip / Dress / Howl right); the forced-Crinos countdown
is 15 s; the Knox infection is really cleared (flag, parts, timers and stats
together) so "At Breaking Point" stress and 100 Rage no longer stick to an
infected Garou; wolves bark only on acute damage types or a new wound, never
on bleeding/infection ticks; `ClothesRipping` is stopped by handle after
`RIP_SECONDS`; Strip entries stay pending until seen off the body and Dress
finds items by a Lua inventory walk and on the floor within two tiles
(grabbing them first); silver worn or held bare-handed inflicts a growing
vanilla burn that blocks regeneration on that part until it heals; wolf
forms keep off-hand and two-handed items; wolf sub-models (saddlebags, jaw
item) are scaled with the body and the jaw item is turned 90 degrees via
`WTAGarou.MouthCarry`. See [playtest fixes](PLAYTEST_FIXES_0417.md).

Version 0.4.18 makes the Knox virus a Wyrm bioweapon: an infected Garou sees
"- Wyrm Infection" with the purge progress in the health panel, Berzerker
purges it in five minutes (Near-Human/Near-Wolf in fifteen) and zombie bites
close on that same clock while other wounds keep the 60 s / 180 s windows.
The Berzerker tooltip says "Reduces wyrm infection." A paged Garou Guide
window with a persisted "Don't show again" tick box opens for new Garou and
from the panel's Guide button (draft copy). The wolf body mesh is rebuilt
from the animation GLBs' properly weighted mesh (the WolfMod body's weak
head weights were the head/neck squish) and the locomotion clips carry the
tail down-and-back instead of tucked. See [Wyrm, guide and wolf
mesh](WYRM_0418.md).

Version 0.4.19 answers the second September 26 playtest: `hasTag("Silver")`
(a Java exception per worn item, the start-of-game error screen) is replaced
by a `getTags()` name compare; every body-location table is read
case-insensitively because Build 42 hands back lower-case ids ("ears",
"rightwrist"), so jewelry and watches are exempt again and silver finds its
body parts; watches are never stripped or dressed; the Wyrm line is plain
"- Wyrm Infection" or "(purging NN%, M:SS left)"; the guide copy has no
mid-sentence colour tags; sadness drains 0.03/level/s; Crinos is depleted
when the panel reads 0; the form-shift cue repeats for the whole channel and
plays once on the forced Homid; Hispo bites and yelps with its own bark; the
trait adds skill boosts; the saddlebag sits higher and the jaw item is turned
across the jaws; a Lua stuck guard logs and releases movement locks in
human-bodied forms; Dress retries once when a wear action fails to queue.
See [playtest fixes](PLAYTEST_FIXES_0419.md).

Version 0.4.20 answers the third September 26 playtest: the Wolf Panniers
land in a worn bag instead of the key ring; a Hispo/Lupus locked in the
bite reaction is released after 2 s; bite/react/stagger clip names map to
`Wolf_hitreaction`; gait time-scaling measures stride as maximum
displacement so walk/jog/run no longer swap speeds; wolves may hold a
firearm in the jaws but never fire it; Dress skips what the form cannot
wear and reports what stayed off; attachment-point providers (belts,
holsters, vests) are never stripped; Howl sits on the main communication
radial; Stress weighs 0.4 and the server names the moodles behind a Rage
climb; silver rounds burn on hit and the Test Panel hands out a silver kit;
the giant belt knife and the saddlebag yaw are instrumented, not fixed.
See [playtest fixes](PLAYTEST_FIXES_0420.md).

Version 0.4.21 adds Resist: the forced-Crinos countdown can be cancelled
from the panel, the communication radial or a bound key; every Resist
shortens the next countdown (one second at a time, then logarithmically
toward half a second) and a hidden 3x-12x rest brings the urge back while
Rage stays at 95 or more; Rage under 95 or Crinos resets the cycle. Strip,
Dress and Resist have unbound key bindings. See [Resist](RESIST_0421.md).

Version 0.4.22 answers the September 27 playtest: the wear blacklist is off
(every form dresses; shift damage is the deterrent), the beast forms are 15%
bigger, panel notices last at least four seconds and wrap, the health panel
names Silver Burn parts in blue-grey, the Guide keeps its coloured keywords
with real spaces, the trait grants Cat's Eyes, wolf gait clips run at half
speed with the movement speed untouched, saddlebags are re-compensated when
the engine resets a pooled instance and take a Definitions-side transform,
the panniers container is obsolete, and "Reload defs" re-reads Definitions
in game. See [0.4.22 fixes](PLAYTEST_FIXES_0422.md).

Version 0.4.23 draws hotbar and secondary-hand items on the wolf through
`WTAGarou.WolfSlots` rules and shows a harness stand-in while any such item
is attached or a container is worn (bare wolf otherwise). Locked: items WITHOUT a rule stay hidden
(never drawn floating at the human attachment); a rule never touches the
primary-hand jaw item or the saddlebag; weapon parts follow their visible
parent; `restoreScale`/`restoreAll` undo every slot retarget and rename;
the harness never appears for our own stand-ins or for a two-handed
primary item. Attachment names, axis signs and the harness mesh are
unverified in game. See [0.4.23 wolf attachments](WOLF_ATTACHMENTS_0423.md).

Version 0.4.24 answers the September 27 evening playtest: "Reload defs"
uses the engine's `reloadLuaFile` (Kahlua has no `loadstring`); transition
nodes (`RunToStop`, `IdleToRun`, the 180 turns) keep the human clip's
timing and travel 1:1 instead of being stride-stretched to 4 s; sub-model
scale compensation targets `modelScript.scale / BODY_SCALE` and never
compounds; slot rules match attachment names by suffix (`shovel_back` ->
Back) and take a `pivot`; the slot section hides on any exception; idle
nodes are idles (crouch idle no longer walks in place); optional wolf
clips resolve through `WolfRuntime.OPTIONAL_FALLBACK`. Locked: the
death hand-off, the jaw item, the saddlebag, the `nil, nil` shift
arguments and the 0.4.23 hide-without-rule behaviour are untouched.
Unverified in game: all of it. See [0.4.24 fixes](PLAYTEST_FIXES_0424.md)
and [wolf animation list](WOLF_ANIMATION_LIST.md).

## Savage wolf root kept (Nov 26, after the pack test)

Target: savage Hispo and Lupus rolled 90 degrees about their length axis and clipped the floor on zombie nodes that defer on `Bip01` (turn-alerted, stagger-back, bump).
Change: `WolfPlayerClips.adapt/derive` gained `keepWolfRoot`; `WolfRuntime.beginTrack` sets it only for marked savages on a `Bip01` deferred node (not lying, sitting or corpse clips).
Untouched: every player wolf clip, chair and corpse guards, death handoff, gait derive, Translation_Data clips, ordinary zombies.
Regression checks: player Hispo/Lupus gait, turn, chair sit, corpse pickup and put-down look as before; a savage hit by a weapon or car staggers without rolling; a savage turning toward the player does not roll; the console prints `savage root kept` for the clip names involved.
Not verified in game.

## Savage contact sound, scratch restart, savage damage log (0.5.9 follow-up)

- A savage swing that lands (or hits a god-mode player) broadcasts `S.VOICE[variant].contact` as a `Bark` command: Crinos `ZombieScratch`, Hispo and Lupus `ZombieBite`. Server: `WTAGarouSavageServer.lua`, command `Hit`. The `Hit` args now carry `z`. Checked in savage_test.
- Player unarmed Crinos scratch (`WTAGarouCrinosAttack.lua`, `onHitZombie`): if the same sound is still playing on the player's emitter it is stopped, then the new hit plays it. Which condition skipped a hit is logged for the first 8 skips, and the first 12 plays log whether the last one was still playing. Hit conditions are unchanged. Checked in crinos_attack_test.
- Savage damage log: `[WTAGarou][Savage] <variant> <id> took X from <weapon> (...); health A of B`, one line per hit, at most 80 per savage (`Brain.logDamage`, `Brain.healthGuard`). Log only; no health or damage value changed.
- Garou combat trace (log only, `WTAGarou.CombatLog` in `WTAGarouServer.lua`): `[WTAGarou][Combat] <server|client|solo> ...`. One line per Garou melee hit on a zombie (name, form, weapon, shove, bonus, zombie health before and after, hit count on that zombie), one line from `OnWeaponHitCharacter` (engine damage, and whether it is a shove the engine ignores), a check about 400 ms later (`stayed down`, `dead` or `HEALTH CAME BACK`), and a line when a hit zombie dies. First 120 lines per session. No bonus, health or damage value changed. Checked in door_charge_test.

## Co-op Crinos bonus, Crinos pain and attack sounds, log dust (0.5.9 follow-up, Nov 27)

Target 1 (co-op hits that never kill): in the Nov 27 co-op log the server applied the +1.0 Crinos bonus, then the zombie's health came back to the client's value (`HEALTH CAME BACK`). The client lines read `bonus +0.00` because `WTAGarou_MeleeBonus` is only set on the server. B42 lets the client that owns the zombie overwrite its health.
Change: `WTAGarouServer.lua`, `applyMeleeSurplus`. If the player's `WTAGarou_MeleeBonus` is 0 or nil, the bonus is read from `WTAGarou.FormData[form].meleeBonus`, so the owning client applies it too. Bonus values are unchanged (Glabro 0.5, Crinos 1.0, Hispo 0.75, Lupus 0.15).
Effect to expect: Crinos hits now really do about 1 more health each in co-op, so savages die faster than in the last log.
Untouched: every bonus value, savage health and damage options, unarmed damage, the combat log format.

Target 2 (Crinos growl on every swing, growl on pain): `BeastVoiceRuntime.java`, `wtagarou_sounds.txt`, `WTAGarouDefinitions.lua` (`WolfSounds.BY_FORM.Crinos.pain`).
- New sound group `WTAGarou_CrinosPain`: Shift, Roar_Bark, Roar_Bark_02 (random). Used for Crinos pain, hurt and wound voices.
- New sound group `WTAGarou_CrinosAttack`: Growl and Shift (random). Used for Crinos melee attack voices.
- Crinos attack voice is gated to once per 4 seconds (`CRINOS_ATTACK_GAP_NANOS`).
- `WTAGarou_CrinosRoar` (the Q roar) is unchanged, so Roar_Bark_03 is still the manual roar. The silver burn cue is still the growl. Savage Crinos voices are unchanged.
Regression checklist: Q roar still plays one of the three barks; Crinos swinging repeatedly does not growl every swing; Crinos taking a hit plays Shift, Bark or Bark_02 and never the long growl; Hispo, Lupus, Glabro voices sound as before.
Checks: stealth_voice_test (Crinos hurt and wound), asset_contract_test (sound groups and clips), Java SavageVoiceTest (74 checks), door_charge_test (client bonus read from the form table when modData is nil).

Target 3 (log dust): `WTAGarouSavageBrain.lua`, `healthGuard` calls `logDamage` only when the health lost is more than 0.004. This removes the 14-line burst of `took 0.00`. Log only.

The Java jar changed. The build removed WTAGarouVisuals.jar.zbs. Sign again with `tools\sign_jar.bat` or `py tools/sign_jar_zbs.py sign` before testing.

Savage clip log (Nov 27, log only): `WolfRuntime.beginTrack` prints `[WTAGarou Java][SavageClip] node <zombie node> -> <wolf clip>` once per pair for a marked savage (60 lines at most). No clip choice changed. Purpose: read the real knockdown and death node names before changing the sit mapping. The jar changed again, so sign again.

## Next update: savage polish (Nov 27)

Target: scattered silver on savages, wolf-shaped Wolf and Near-Wolf corpses, slower Wolf and Near-Wolf attack animations, co-op ground stow.
Files: `WTAGarouSavage.lua`, `WTAGarouSavageBrain.lua`, `WTAGarouSavageServer.lua`, `WTAGarouSavageClient.lua`, `WTAGarouCorpseCarry.lua`, the three `WTASavageAttack*.xml` nodes, `TrueFormCorpse.java`, `SavageCorpses.java`, `WTAGarouJava.java`, `SavageStepPatch.java`, `StealthRuntime.java` (layer helper only).
Untouched: player Garou attack speed, player and cursed Lupus and Hispo corpses (same path as before), Berserker attack speed and corpse, savage health, damage, silver melee rule, player scatter hazards, single-player corpse stow.
Regression checklist: a player Crinos footstep layer sounds and sounds as loud as before; an ordinary zombie makes no Crinos step; a savage Berserker steps with the Crinos sound; a human zombie corpse still draws as a zombie; a player-born Lupus corpse still draws as the wolf; a Berserker corpse stays human; a savage Hispo swing is visibly slower than before and a player Hispo swing is unchanged; a downed savage still does not strike; a savage crossing no silver is unaffected; the right-click Stow corpse still works in single player.
Needs in-game: wolf corpse look and size in co-op, limp, attack speed feel, Stow carried corpse in co-op. The Java file changed, so it must be signed again.

### Next update: savage repath and outline diagnostic
Target: a hunting savage that stops moving 15 seconds from a target it cannot reach gets unstuck (door, window, barricade, frame, or a sideways detour); Wolf attack 0.80 hit / 0.75 miss, Near-Wolf 0.75 / 0.70; log-only outline diagnostic.
Files: `WTAGarouSavage.lua` (constants `STUCK_*`, `DETOUR_*`, attack values), `WTAGarouSavageBrain.lua` (`objectsAt`, `kindOf`, `obstacleAction`, `stuckFor`, `unstick`, one call in `hunt`), `OutlineDiag.java`, `OutlineDiagPatch.java`, one line at the start of `DrawCharPatch.enter`, `CrinosCosmetics.subPartCount`, `Main.PATCH_TARGETS`.
Untouched: Berserker attack speed, savage health and damage, the attack states (a savage mid-attack, climbing, down or getting up is never treated as stuck), player Garou, any rendering (the diagnostic only logs), the red outline itself.
Regression checklist: a savage walking normally never triggers the stuck logic; a savage standing still with no target does nothing; a savage that is attacking or climbing is left alone; an unlocked door gets opened, a locked one gets thumped; no savage ever teleports; the log has at most 6 `[OutlineDiag]` pass lines plus one hook line per session; player Garou models and shaders look the same with the diagnostic jar; the Wolf and Near-Wolf swing is slower than before and the Berserker is unchanged.
Needs in-game: whether the engine door and window calls work for a savage (inferred from engine source, tested only against mocks), the real 15 second stall, and the outline log lines. Wolves that climb a window still show a frozen idle pose until climb clips exist.
FloorAttackHighlightFix: its Lua only recolours the outline (head light red, body dark red, legs very dark red, miss black) and gives no mesh values. WTAGarou does not touch the outline colours. Whether its per-bone checks work on a scaled Crinos is not examined.

### Next update: sound audit (log only)
Target: a log that records every sound requested through the character sound emitter for a player or a savage, with the form, the state and action the character was in, whether the engine started the sound, and the Java and Lua callers. It changes no sound. Its purpose is to name which human or zombie sounds leak into the werewolf forms.
Files: `SoundAudit.java`, `SoundAuditPatch.java`, `SoundAuditImplPatch.java`, `SoundAuditVocalsPatch.java`, `SoundAuditStepPatch.java` (all on `zombie.characters.CharacterSoundEmitter`, exit advice only), `Main.PATCH_TARGETS`, `WTAGarouJava.setAuditForm / soundAuditReport / soundAuditStatus`, one guarded call in `WTAGarouVisual.lua` `applyStealth`, one in `WTAGarouSavageBrain.lua` `B.markJava`, the `/garou audio` command in `WTAGarouDebug.lua`, and `tools/sound_audit_report.py`.
Untouched: every sound definition and file, `BeastVoiceRuntime`, `StealthRuntime`, `SavageRuntime`, `WTAGarouAudio.lua`, `WTAGarouShiftSounds.lua`, the sound the engine plays (the advice only reads arguments and the return value, and any error in the logger is swallowed). Ordinary zombies are skipped and only counted.
Regression checklist: all sounds play exactly as before with the new jar; the console shows one `[SoundAudit] NEW` line per distinct sound and at most 600; a counted `SUMMARY` block appears every 3 minutes only when something new happened; `/garou audio` prints the full table; with the Java mod missing, `/garou audio` only says so; no error appears in the log when a character has no form recorded.
How to read it: `LEAK-VOICE` is a vanilla voice sound on a beast form or savage; `LEAK-ZOMBIE` is a zombie sound on one; `MOD-NOHANDLE` is a WTAGarou sound the engine did not start; `VANILLA` is any other non-mod sound in a beast form; `UNKNOWN-FORM` means the form was not reported yet; `MOD` is a WTAGarou sound that played; `HUMAN-BASELINE` is Homid or Glabro, shown for comparison. Run `python3 tools/sound_audit_report.py console.txt` for a grouped report.
Needs in game: everything. The Lua call-stack capture and the patches on `CharacterSoundEmitter` are only tested against mocks. A sound played through a world or sound manager call, not the character emitter, is not seen at all, so a missing sound in the report does not prove it was never requested.

### Next update: savage death look, entry seeking and savage steps
Target: (1) a savage keeps its wolf or Crinos look while it falls and dies, instead of turning into a plain zombie when it dies; (2) a savage whose target is on the other side of a wall goes straight to the nearest window (or door) and breaks or climbs it, instead of waiting to be stuck; (3) a savage plays its own step sound, not the zombie shoe step; (4) the sound audit sees savage barks and growls, separates human voices in human forms, and no longer calls a bandage a voice.
Files: `WTAGarouSavageServer.lua` (`D.onDead`: the `Gone` message now carries `died = true`), `WTAGarouSavageClient.lua` (`C.scan`, `C.keepDying`, `Gone` handler, wolf `setNoise` in `C.applyLook`, one audit call in `C.playAt`), `WTAGarouSavageBrain.lua` (`B.findObstacle`, `B.actOn`, `B.seekEntry`, called from `hunt` before `B.unstick`; `B.unstick` now uses the same two helpers), `WTAGarouSavage.lua` (`STUCK_SECONDS` 15 to 6, new `STUCK_WINDOW_BONUS`, `ENTRY_*` constants), `SavageCorpses.java` (duplicate entries for one death are dropped), `StealthRuntime.zombieStep` and `SavageStepPatch.java` (now skips the zombie's own step when a savage has a step sound), `SoundAudit.java`, `WTAGarouJava.auditWorldSound`, `tools/sound_audit_report.py`.
Untouched: savage health, damage, speed and attack numbers; the repath breaker's rules (still tried after entry seeking); every sound file and definition; player form sounds; the Crinos savage corpse (still a human body); the server `CorpseLook` message (still sent, now a fallback for the local registration); ordinary zombies, whose steps, doors and windows are unchanged.
Regression checklist: a normal zombie still makes its own footsteps; a savage with a target in the open walks straight at it as before (the entry search returns at once when both are on the same side of a wall); a savage that despawns (no death) still turns back at once; a savage that dies keeps its look until the body appears; two savages dying close together each get a corpse look; a savage with its target indoors attacks a window within a few seconds, a door only if no window is in range; an already open door or window is left to the normal path; set `ENTRY_RADIUS = 0` to turn entry seeking off.
Needs in game: all of it, nothing here was run in the game. Open questions: whether the savage Lupus corpse looked like a Hispo because of the entry or the scale (the corpse lines in the log now say which entry each body matched); whether Lupus and Hispo steps are audible at the volume of the player form; whether the window thump sound is wanted louder or quieter.

### Next update: savage hands, handles and windows
Target: a Berserker (Crinos savage) tries a closed door or window before it bashes it, and a Berserker or Near-Wolf going through a window that is not yet smashed breaks the glass. Wolf and Near-Wolf have no hands: they bash a closed door or window and never open it.
Files: `WTAGarouSavageBrain.lua` only (`B.obstacleAction` takes an optional third argument `hands`, `B.findObstacle`, `B.actOn`, and the two callers in `B.unstick` and `B.seekEntry`).
Untouched: all Java, all sounds, entry seeking order (window before door), the stuck wait, savage health and damage, ordinary zombies.
Regression checklist: `obstacleAction(o, kind)` with no third argument still returns `open` for an unlocked closed door; a Berserker opens an unlocked door and an unlocked window and climbs through; a locked or barricaded door or window is attacked by every variant; a Lupus climbing an open window leaves the glass alone; a smashed window is never smashed twice; a wolf at an unlocked door attacks it instead of opening it.
Needs in game: all of it. `IsoWindow:ToggleWindow` and `IsoWindow:smashWindow()` come from the 41.78 Javadoc and were not checked against the 42 build; a failed call is swallowed and the savage falls back to the old stuck-breaker. Whether the smash and the open are seen by other co-op clients is not known.

### Next update: silver on doors, bars, barricades and wood
Target: a silver nitrate coat can be put on a door (stands in for the doorknob), on a barricade (planks, metal sheet or metal bars, which is what window bars are), and on wooden and bone melee weapons. A bare werewolf hand burns when it opens a coated door, opens a window with coated metal bars, or takes a coated barricade down. Planks and bars given back by a coated barricade keep their share of the remaining coat.
Weapons, both kinds, use the craft recipe and nothing else, and the inventory menu already offers a craft recipe wherever its requirements are met. There is no separate inventory command and no weapon mode in the coat action any more.
- Metal: `WTAGarou_CoatSilverNitrate`, untouched. 12 hits, 10 percent of max condition, `OnCoatWeapon`, `canCoatWeapon`.
- Wood and bone: new `WTAGarou_CoatSilverNitrateWood` in `silver_recipes.txt`, same time, hand craft and 0.2 L pour. 8 hits, 15 percent of max condition (rounded, at least 1, never below condition 1). `OnTest` is `OnTestCoatWoodInput`, `OnCreate` is `OnCoatWoodWeapon`. The weapon slot is an explicit list of vanilla names (from the game's own Lua) with no overlap with the metal list; the test refuses metal, silvered and ranged items. Each coated item stores its own full coat (`WTAGarou_SilverCoatMax`) so the tooltip and name read 5 of 8 or 5 of 12.
Wear on objects: a coat is 8 uses. Each burn spends one whole use. Outdoors (any object with an outdoor side) the coat also wears with time, steadily: a full coat is gone after the sandbox setting `SilverCoatExteriorHours` game hours (default 72, 0 = never), a coat that is half used is gone in half that, and so on. The stored value is the uses at a stored world-age time; the uses left now are worked out whenever someone looks, and every write moves the stored time to the present. Indoor objects wear only by use. A coat that has worn away is wiped on the server and in single player; a multiplayer client only reads. The clock is world age in game hours, which is saved with the world and does not run while the server is down, so reloading needs no prorating: the next read gives the right amount.
Returned items: a barricade with a fraction f of a coat left gives back planks or bars with f of that item's own full coat (8 for wood, 12 for metal, at least 1).
Sync: every change to an object's coat is saved to the object, sent with `transmitModData`, and broadcast from the server as `SilverObjectSync` {x, y, z, idx, kind, uses, at}. The client finds the object by square and index, checking the kind (door or barricade), and writes the same values. `SilverObjectSpend` now carries idx and kind so it covers barricades and bars as well as doors. Item mod data for returned planks keeps the existing guarded item sync only, which has not been checked in a real server.
Savage rules (every savage, all in `WTAGarouSavageBrain.lua`):
- Opening a coated door with hands burns for the scattered silver hit (14 percent of planned health, same floor) and spends a use. It does not make the savage limp. Only scattered silver limps (`sLimpUntil` is set in the scatter code only).
- Bashing a barricade that is coated (planks, sheet or bars, including window bars): the savage takes the one burn, does not start the bash, spends a use, and stops choosing that door or window (`md.sAvoid`) for as long as the barricade is still coated. `findObstacle` and `seekEntry` skip it.
- A savage with hands (the Berserker) takes plank barricades down by hand (`unbarricade`): one plank every `S.PLANK_SECONDS` (3 s). Single player removes the plank directly; multiplayer sends `SavageRemovePlank` {x, y, z, idx} and the server checks distance (20 tiles), planks only, and at most one plank per sender per 1.5 s before calling `removePlank` and `sendObjectChange`. If the barricade is coated, the first plank burns the savage and it then leaves that barricade alone. An uncoated one is cleared plank by plank. Metal sheet and bars are still bashed.
- A locked door that is bashed does not burn: the coat is on the handle only. A wolf never opens a door.
- Not possible from this mod: the engine's own zombie bashing on its own path (not our seeker) is not intercepted.
Files: `WTAGarouSilverObjects.lua` (shared), `WTAGarouSilverObjectsServer.lua`, `WTAGarouSilverObjectsClient.lua` (world menu only), `WTAGarouSilverAmmo.lua` (wood constants, `canCoatWoodWeapon`, `OnTestCoatWoodInput`, `OnCoatWoodWeapon`, `maxUsesFor`, optional hits and fraction on `applyCoat`), `WTAGarouSavageBrain.lua` (`coatBurn`, `removePlank`, `avoid`, `findObstacle` ctx), `WTAGarouSavage.lua` (`PLANK_SECONDS`), `WTAGarouSavageServer.lua` (`SavageRemovePlank`), `WTAGarouClient.lua` (`SilverObjectSync` handler), `silver_recipes.txt`, `Translate/EN/Recipes.json`, tests.
Untouched: the metal recipe and its numbers, held-silver burns, scattered silver and its limp, the forge recipe list, savage health and damage, all Java and the jar (no re-sign), the version string.
Regression checklist: an uncoated door, window and barricade behave as before for everyone; a human opens and takes down coated things unharmed; gloves stop every burn and spend nothing; closing a coated door or window does not burn; a metal weapon still coats through its recipe with 12 hits; a wooden plank, bat or broom shows the wood recipe when the vessel is in the inventory and a metal weapon does not; the coated door left outdoors is half gone after 36 hours; a half-used coat is gone in 36; with the setting at 0 nothing washes off; an indoor door keeps its coat for days; a savage no longer limps after a door; a savage leaves a coated barricade after one burn; the savage sims and `savage_test` are unchanged.
Verification: mock tests only (`silver_objects_test`, 170 checks). Nothing here has run in the game or on a server. Unchecked in the game: that `removePlank(nil)` leaves no stray item or sound, that `getThumpableFor` returns the barricade for a barricaded window, and the client sync on a real dedicated server.

### Next update: shift yell, random beast grunts, first cursed shift
Target: shifting at Resolve level 0 has a chance of a server-side yell (a roar in beast forms) with the manual shout's noise range; beast forms grunt at random during the shift channel instead of immediately; the first forced cursed shift is a locked six-second channel.
- Yell: `WTAGarouShiftYell.lua`. One roll per shift (chance 0.35) when Resolve is 0, scheduled between 20 and 80 percent of the channel. Server `addSound` radius: human 30, Crinos 45 (the Crinos roar), Hispo 30, Lupus 20. The client plays the matching sound (`ShiftYell`). Applies to garou and cursed, voluntary and forced shifts.
- Grunts: beast channels no longer play the voice at the start. Roll every 0.5 s with chance 0.30 after a 0.3 s delay, with a minimum gap (Crinos 6 s, wolf 1.4 s). Human channel voice is unchanged.
- First cursed shift: `WTAGarou.CursedFirstShift` / `ForcedShiftSecondsFor`. Forced, cursed, first change is 6 s and cannot be shortened by Resolve; the flag `cursedFirstShiftDone` is set when that change lands. Later shifts keep their 3 s. Existing cursed characters have no history, so their next forced change is their six-second one.
Untouched: garou voluntary channel lengths, the human shift voice, forced-shift timing after the first, Resolve rules.
Regression checklist: a garou at Resolve 1 or more never yells on shift; the beast shift bed still plays at once; Crinos grunts are at least 6 s apart; a cancelled shift never yells; the second cursed shift is 3 s.
Verification: `shift_yell_test` (40 checks), `shift_sounds_test`, `cursed_test`. Mock tests only.

### Next update: Startup panel on a new single-player character

Bug report: after dying in single player and choosing "Continue with a new character", the Werewolf Startup panel (Origin, coat, baseline Rage) did not reset.

Cause (not confirmed in game): the panel was only hidden on death, never removed, and it was tracked by the old character. A new character reuses player slot 0, so nothing told the old panel it was done. Reading the code, I could not find one single spot that carries the old picks over, so the fix covers each path.

Changed, in `client/WTAGarouWolfCoat.lua` only:
- On death the panel is removed from the UI (and its "Are you sure?" box is closed), not just hidden, and the prompt flags for that character are dropped.
- On OnCreatePlayer, any panel left from a dead or replaced character in the same slot is removed and the Startup prompt is worked out again from the new character's own data.
- A panel whose character is dead or replaced hides itself and does not draw, and each player update removes such a panel.
- New helpers: `Coat.destroy`, `Coat.sweepStale`, `Coat.forgetPlayer`, `Coat.windowFor`.

Untouched: the server coat handler, the locking rules, the Rage panel and its Startup button, the "Become a werewolf?" offer, and the X button on the panel.

Regression checklist:
- Open Startup, die, choose Continue with a new character: no old panel, and a Garou new character gets a fresh panel with nothing picked and nothing locked.
- A new human character gets no panel.
- A living character's panel stays open and keeps working (pick, Confirm, gear, tail, legs, head).
- Open Startup with the Rage panel button, close with X, reopen: still works.
- Split screen: player 2's panel is not removed when player 1 dies.
- Multiplayer: the first prompt still waits for the server reply.

### Next update: Moon exposure reading in the Rage panel header

Target: the Rage panel title bar shows "Moon NN%" at its right edge, in white, the same white as the moon-adjusted baseline marker on the Rage meter.

Changed, in `client/WTAGarouHUD.lua` only: `WTAGarou.HUD.MOON_RGB`, `MOON_RIGHT_PAD`, `WTAGarou.HUD.moonText(data)`, and `drawRageTitle` draws the text in both the collapsed and expanded panel. The number is `moonExposure` (0 to 1) rounded to a whole percent. Garou and cursed both show it. Nothing is drawn when the moon-light system is switched off.

Untouched: the "Rage: N" title, the meter, the baseline marker, every Rage rule.

Regression checklist:
- Panel title still reads "Rage: N", centred, in the collapsed and expanded states.
- Under a full moon outside, the title shows Moon 100%. In daylight or indoors it shows Moon 0%.
- A cursed character shows the night-only value.
- Narrow panel: the moon text does not overlap the title.

Verification: `channel_hud_test`. Mock tests only.

### Next update: Frenzy Dream

Target: a character who falls asleep dreams when any of these is true: a Garou at Rage 90 or more; a cursed werewolf under 60 percent moonlight or more; ANY werewolf asleep in Crinos (guaranteed, any Rage, any moon). The only skips are: dead, a dream that ended less than 120 s ago, the sandbox switch, or waking before the sound (unlikely, sleep normally lasts 10 s or more). Form, vehicle and a shift in flight do not skip it.

The order is strict and each step waits for the one before:
1. 5 s of sleep.
2. The crinos shift timer sound plays.
3. Clothes drop (every worn item a shift would tear off, undamaged, recorded in the Wardrobe). The server checks that none are left and retries up to 3 times, 0.5 s apart, then moves on and logs it.
4. The sleeper is teleported, still asleep, to a random outdoor square 25 to 70 tiles away (12 to 35 if nothing fits). A vehicle is exited first.
5. The server waits until the sleeper is within 3 tiles of the target (or 6 s), then kills the zombies within 15 tiles of where the sleeper actually is.
6. When the engine ends the sleep: Rage 0, full stomach, hunger 0, Tired (fatigue 0.72) and Uncomfortable (discomfort 0.5), then the get-up. Three seconds later the same values are applied again and the three moodle levels are logged.
If the sleeper wakes after the sound, the remaining steps still run in the same order with the pauses removed.

Changed:
- New `shared/WTAGarouFrenzyDream.lua`: trigger rules, the state machine, site picking, zombie kill, aftermath, the client presentation (`FD.clientReceive`) and the forced sleep (`FD.forceSleep`). All numbers are constants at the top of the file.
- `server/WTAGarouServer.lua`: requires it, calls `FrenzyDream.step` from the Rage update (before the throttle), and `updateCrinosCountdown` stands down while a dream is running so no forced Crinos shift lands on a sleeper.
- `client/WTAGarouClient.lua`: routes the `FrenzyDream` command.
- `shared/WTAGarouClothing.lua`: `Clothing.dropUndamaged` (record in the Wardrobe, then the same drop path a shift uses; no damage, no holes; server path is networked).
- `shared/WTAGarouDefinitions.lua`: `Settings.AllowFrenzyDream`. Sandbox option `WTAGarou.FrenzyDream` (default on) in `sandbox-options.txt` and `Translate/EN/Sandbox.json`.
- Cheat: `client/WTAGarouTestPanel.lua` button "Frenzy dream", `client/WTAGarouDebug.lua` `/garou frenzydream`, `server/WTAGarouServer.lua` `DebugFrenzyDream`. It puts the player to sleep with the vanilla Sleep menu calls and forces the dream. It ignores Rage, form, cooldown and the sandbox switch.

Untouched: the Crinos strip and its damage, Dress, the Rage rules, the countdown rules for anyone who is awake, the sound files, Java.

Not confirmed in game (the log lines to look for all start with `[WTAGarou][FrenzyDream]`):
- Whether the engine keeps a character asleep after the teleport with no bed. The log prints the position and `asleep` on the client at the move.
- Whether `HealthFromFoodTimer` 10000 reaches moodle level 4, and whether the Tired and Uncomfortable stats stick. The log prints `full= tired= uncomfortable=` at waking and again 3 s later.
- Whether the engine plays the get-up by itself. The client logs `asleep` and `onGround` on waking and only asks for the get-up when the character is awake and still on the ground.
- Whether `Kill` on a zombie is silent and works on a server for zombies a client owns.
- How far from the sleeper the server has loaded squares. A site is only chosen from squares that are loaded right now.
- Whether `vehicle:exit` works on a sleeper.
- Whether the forced sleep (cheat) behaves like the Sleep menu with no bed.

Regression checklist:
- A Garou at Rage 89 or below falls asleep out of Crinos: nothing happens. At 90 or more: the dream.
- Asleep in Crinos at Rage 0: the dream.
- A cursed werewolf asleep in daylight, not in Crinos: nothing happens. Under 60 percent moon: the dream.
- Waking before the sound: nothing happens at all.
- Sandbox option off: no natural dream; the cheat still works.
- Dropped clothes are at the bed, condition unchanged, and listed in Dress. Log order: sound, clothes, move, arrived, zombies killed, wake.
- A second dream does not start within 120 s of waking.
- Awake, Rage 100: the Crinos countdown, Resist and forced shift behave exactly as before.
- Multiplayer: the sleeper's own client plays the sound and moves; other players see the clothes on the floor.

Verification: `frenzy_dream_test` (69 checks), `multiplayer_items_test` (dream drop). Mock tests only.

### Next update: Frenzy state

Target: a short frenzy in which the player KEEPS CONTROL. Every 4 to 8 s the beast queues one random action: walk to a free square 6 to 14 tiles away, eat the best food within 6 tiles or in the pack (meat first, never rotten), or (Garou or cursed) shift to Crinos and charge the nearest zombie within 20 tiles. Weights: hunger raises eat, the larger of Panic and Stress plus Rage raise walk, Rage raises attack. No food means no eat; no zombie means no attack. Moving or pressing cancel interrupts every action. Nothing new is queued while the player is already doing an action.

Natural start (server, only with the sandbox option on): Crinos at Rage 90 or more, or any werewolf who is Very Hungry (45 percent), rolls 10 percent every 5 s, at most once per 5 minutes. It never starts or continues while asleep or in a Frenzy Dream, and ends on death. Length: sandbox `WTAGarou.FrenzyDuration` (default 20 s, 5 to 120).

Changed:
- New `shared/WTAGarouFrenzy.lua`: pure trigger and weights, the server start and stop, the client action queue.
- `server/WTAGarouServer.lua`: requires it, calls `Frenzy.step` after `FrenzyDream.step` in the Rage update (before the throttle), handlers `DebugFrenzyDream` and `DebugFrenzy`.
- `client/WTAGarouClient.lua`: routes the `Frenzy` command.
- `shared/WTAGarouDefinitions.lua`: `Settings.AllowFrenzy`, `Settings.FrenzySeconds`. Sandbox options `WTAGarou.FrenzyState` (default OFF) and `WTAGarou.FrenzyDuration`, with translations.
- Cheats: `client/WTAGarouTestPanel.lua` buttons "Frenzy" and "Length N s" (cycles 10, 20, 30, 60, 120), `client/WTAGarouDebug.lua` `/garou frenzy [seconds]` and `/garou frenzytime`. The cheat ignores the sandbox option, Rage, hunger and form.

Untouched: Rage rules, shifting and its channel, Resist, combat damage, the sleep and dream code (other than the stand-down), Java.

Not confirmed in game (log lines start with `[WTAGarou][Frenzy]`):
- Whether `ISInventoryPaneContextMenu.eatItem` picks up and eats floor food by itself.
- Whether `pressedAttack(true)` from Lua makes the character swing. The log prints `first swing sent (pressedAttack call ok=...)`; whether a zombie was hit has to be watched.
- Whether the Panic and Stress stats read as 0 to 1 (the code also accepts 0 to 100).
- Whether the path actions are interrupted by movement exactly like a click-to-walk.

Regression checklist:
- Sandbox option off (default): no frenzy ever starts by itself.
- Cheat button: the line is said, then an action is queued within about 2 s and every 4 to 8 s after, until the length ends.
- Moving the character cancels the action in progress.
- Falling asleep ends the frenzy; the cheat does nothing while asleep.
- Rage 100 in Crinos, awake, option off: the Crinos countdown, Resist and forced shift behave exactly as before.

Verification: `frenzy_test` (50 checks). Mock tests only.

### Next update: Keen Hearing bundle, cursed refund 2, sound log

What changed, in plain words:
- Both werewolf traits now also grant Keen Hearing (vanilla `base:keenhearing`) next to Fast Healer, Hearty Appetite and Cat's Eyes. Granted traits are not charged.
- Garou cost stays 8. Cursed Werewolf cost changed from -4 to -2, so picking the curse at creation now gives 2 points, not 4. Older docs (`CHANGELOG_059.md`, `CURSED_WEREWOLF_054.md`) still say 4; they are history.
- Keen Hearing cannot coexist with Deaf or Hard of Hearing, so both are replaced on pick, like Slow Healer and Light Eater. At creation that is the `REPLACED` list in `client/WTAGarouTraitSettings.lua` (both kinds). On a played character (opt-in, bite, pact, `/garou trait`) it is `shared/WTAGarouTraitBundle.lua`.
- Keen Hearing, Deaf and Hard of Hearing are "soft" entries in the bundle. If this build has no matching `CharacterTrait` constant, that entry is skipped and one line is logged (`[WTAGarou][TraitBundle]`). The rest of the grant still works. All the other entries are still all-or-nothing.
- New log-only sound logger: `client/WTAGarouSoundLog.lua`. Off by default. It only listens to `Events.OnWorldSound` while on. Nothing in the game changes.

Files changed: `scripts/characters/wtagarou_traits.txt`, `wtagarou_cursed_trait.txt`, `shared/WTAGarouTraitBundle.lua`, `client/WTAGarouTraitSettings.lua`, `client/WTAGarouSoundLog.lua` (new), `client/WTAGarouDebug.lua` (`/garou soundlog`), `client/WTAGarouTestPanel.lua` (two buttons on the Reset identity row), text in `shared/Translate/EN/UI.json` and `Sandbox.json`, `client/WTAGarouEnrollment.lua`, `client/WTAGarouClient.lua`, `client/WTAGarouPact.lua`. No Java.

Untouched: Garou cost and skill boosts, Cat's Eyes, Fast Healer and Hearty Appetite grants, the cursed "no points given or taken" opt-in text, hearing range itself (no overstimulation is built), every form and Rage rule.

Not confirmed in game:
- `CharacterTrait.KEEN_HEARING`, `DEAF` and `HARD_OF_HEARING` exist by those names (Keen Hearing is documented; the other two are assumed by pattern).
- The creation screen accepts `base:keenhearing` as a granted trait and shows it free.
- `Events.OnWorldSound` fires on the client in SP and in MP, and what the radius and volume values look like.
- `getDetectionRange()` returns the number the header prints.

Regression checklist:
- New Werewolf character: 8 points spent, Keen Hearing, Fast Healer, Hearty Appetite and Cat's Eyes present. Pick Deaf first, then Werewolf: Deaf is removed and hidden.
- New Cursed Werewolf character: 2 points given (was 4), same four companions. Slow Healer, Light Eater, Deaf and Hard of Hearing are replaced.
- Deaf or Hard of Hearing character takes the opt-in, a bite reveal or the pact: they lose it and gain Keen Hearing, no error in the console.
- Remove the werewolf trait with `/garou trait` remove: companions stay, as before.
- `/garou soundlog on`: header line with detection range and trait state, then `[WTAGarou][SoundLog] new:` lines. Fire a gun, run a generator, honk a car horn, walk past zombies. Summary every 60 s and on `off`. After `off`, no more SoundLog lines.

### Next update: Near-Human claws

Target: Near-Human (Glabro) with empty hands plays the same one-handed claw swing as the Berserker war form (Crinos) on the attack button, and its unarmed hits play the same zombie scratch sound.

How the Berserker does it (and why this needed no Java): `client/WTAGarouCrinosAttack.lua` `Attack.refresh` sets the animation flag `WTAGarouCrinosUnarmed` when the form is allowed and the hands are empty. Java (`CrinosSwingRuntime`) only reads that flag by name and decides per press whether it was the attack button or the spacebar. The animation nodes (`AnimSets/player/shove` and `shoveAim` `WTAGarouCrinosClaw.xml`) only look at flags. The sound is looked up per form in `Attack.HIT_SOUNDS`.

Changed, in `client/WTAGarouCrinosAttack.lua` only: new `Attack.CLAW_FORMS` (Crinos, Glabro), used by `Attack.refresh`; `Attack.HIT_SOUNDS.Glabro = "ZombieScratch"`. No Java, no animation file, no jar.

Untouched: Crinos, Hispo and Lupus behavior, the spacebar shove (vanilla node and vanilla audio), the stomp, the savage Berserker, Glabro damage and knockback, Glabro blood (none added), the claw diagnostic (still Crinos only).

Not confirmed in game: that the one-handed swing looks right on the Glabro model and that the attack lands at the same moment; scratch sound volume on Glabro; the swing on a remote Glabro in co-op.

Regression checklist:
- Glabro, empty hands, attack button: one-handed swing and a scratch on a zombie hit. Spacebar: vanilla shove and audio.
- Glabro holding anything in either hand: vanilla swing, no scratch.
- Glabro in a vehicle or on a stomp: nothing changes.
- Homid: still vanilla. Crinos: still claws with blood. Hispo and Lupus: still bite.
- Shift Glabro to Homid mid-fight: the claw swing stops at once.
- A second co-op player sees the Glabro swing and hears no doubled scratch.

### Next update: claws need only the primary hand empty

Target: the one-handed claw swing and the scratch sound (Berserker and Near-Human) turn on when the primary hand is empty. An item in the off hand no longer turns them off, since the primary hand is the one that swings.

Changed, in `client/WTAGarouCrinosAttack.lua` only: `emptyHands` became `primaryFree` and checks the primary hand only. Used by `Attack.refresh`, the claw diagnostic and the hit sound's skip check (its log reason now reads "primary hand not empty"). No Java, no animation file.

Untouched: the form list, the sound and blood tables, a primary-hand item (still vanilla), a two-handed weapon (fills the primary hand too, still vanilla), the spacebar shove, the stomp, the vehicle rule.

Not confirmed in game: that the engine still uses bare-hands damage when only the off hand is full, and how the claw swing looks with an off-hand item (the swing mask is the upper body and arm bones).

Regression checklist:
- Crinos or Glabro, off hand holding something, primary empty: attack button gives the one-handed claw swing and a scratch on a zombie hit.
- Primary hand holding anything, or a two-handed weapon: vanilla swing and audio, no scratch.
- Equipping and unequipping each hand updates the swing at once, with no relog.

### Next update: co-op test fixes (silver objects, moon fade, Resolve name, frenzy off, voices, Frenzy Dream, halo lift)

Target: the fixes from the bandits + Week One + NPC crew co-op test.

Changed:
- `shared/WTAGarouSilverObjects.lua`, `client/WTAGarouSilverObjectsClient.lua`, `server/WTAGarouSilverObjectsServer.lua`: door burn moved from the ISOpenCloseDoor patch to a client door watcher (the E key opens doors from Java). Bare-hand hits on a coated door or barricade burn (OnWeaponSwing, empty primary hand, no gloves, rate-limited on the server). Nailing a coated plank, sheet or bars carries the coat to the barricade (ISBarricadeAction complete). Menu line is "Silvered Barricade: N hours left" outdoors, "Silvered Barricade" indoors (same for Door and Window Bars).
- `server/WTAGarouScatter.lua`: coated doors and barricades count for the silver smell.
- `client/WTAGarouHUD.lua`: moon reading fades to 70% gray and 70% opacity as the moon falls to 0%.
- `shared/WTAGarouPerkNames.lua` (new): re-reads skill names after mod translations load, so the level-up halo says "Resolve".
- `shared/WTAGarouFrenzy.lua`, `sandbox-options.txt`, `client/WTAGarouTestPanel.lua`, `client/WTAGarouDebug.lua`: Frenzy state disabled and hidden (no Crinos shift from it, no options, no panel row, debug commands print "disabled"). The 100-Rage forced shift is untouched.
- Java `BeastVoiceRuntime` + `wtagarou_sounds.txt`: Crinos grunt replacement (vault, effort) is a new random group `WTAGarou_CrinosGrunt` of Crinos growl, Crinos shift and Hispo growl.
- `client/WTAGarouVisual.lua`: Glabro with the wolf head on uses the Hispo voice profile; the cache key includes the head so toggling it re-sends.
- `shared/WTAGarouFrenzyDream.lua`: forced sleep in a car sends vanilla "onVehicleSleep" so the server sees it; the move leaves the car with the vanilla outside position (no damage). Natural dreams wait for the sleep fast-forward (all asleep or clock sped up); the 5 s countdown starts then, cancels if fast-forward stops. The judgment uses Rage/moon/form from when sleep began, once per sleep. The cheat skips the fast-forward check. Zombie clear repeats once a second for 8 s after arriving; the client logs living zombies near it on waking.
- Java `HaloLiftRuntime` + `HaloLiftRenderPatch` + `HaloLiftCoordsPatch`, `shared/WTAGarouDefinitions.lua` `WTAGarou.HALO_LIFT` (Glabro 32 px, Crinos 84 px, estimates): halo text, username and action bar sit higher over Glabro and Crinos.

Untouched: weapon coats, window bar burn on opening, unbarricade burn, savage health/damage, Frenzy Dream steps and their order, the 100-Rage forced shift, Hispo/Lupus voices, Homid text position.

Java changed: rebuild done; run `tools/sign_jar.bat` for a new `WTAGarouVisuals.jar.zbs`.

Not confirmed in game: door watcher on a door someone else opens nearby, OnWeaponSwing reaching a barricade hit, barricade coat carry in MP, PerkFactory.initTranslations fixing the halo, vehicle sleep through onVehicleSleep, fast-forward detection on the host (allPlayersAsleep / getTrueMultiplier), the repeat sweep catching late zombies, halo lift values.

Regression checklist:
- Open a coated door with E, bare hands: one hand burns. With gloves: no burn.
- Punch a coated door, barricade, sheet and bars with empty primary hand: burn, at most once per second.
- Nail a coated plank, unbarricade: silvered plank back and a burn. Nail it again: barricade still coated.
- Context menu: "Silvered Barricade: N hours left" outside, "Silvered Barricade" inside.
- Stand by a coated door: "You smell silver" halo.
- Moon reading at full moon: white, full opacity; at new moon: gray, 70%.
- Resolve level up halo reads "+1 Resolve".
- Frenzy: no panel row, no sandbox option, never starts; 100 Rage still forces Crinos.
- Crinos vaulting a fence: mix of growl, shift and Hispo growl.
- Glabro with wolf head: Hispo Q and grunts; head off: Glabro voice again.
- Sleep normally in co-op with Rage 90+: no dream until everyone sleeps and time speeds up, then 5 s, cue, strip, move, kill, wake.
- Cheat dream in a car: sleep starts, character leaves the car on teleport, car undamaged.
- After a dream: log line "livingZombiesNear=" should be 0.
- Glabro and Crinos: halo text clears the head; Homid unchanged.

### Dec 3: confirmed-only branch (feature/savage-confirmed)
- Made from 29375d7f (the last commit before the new wolf animations) plus only the items listed here. The user chose these on Dec 3. Nothing here has been run in game by me.
- Debug-log switches: `WTAGarou.Diagnostics` (SOUND_AUDIT, PERF, both off) in `WTAGarouDefinitions.lua`, pushed to Java by `Visual.refresh`; `/garou audio on` and `off`. Java: `SoundAudit.enabled` starts false, `WolfRuntime.perfLog`, `WTAGarouJava.setDiagnostics` and `setSoundAudit`.
- Level-up halo name: `WTAGarou.PerkNames.ensure` repairs the stored Resolve name right before each XP award (`WTAGarouResolve.lua`) and logs the name on each Resolve level-up.
- Resolve XP multiplier: sandbox option `WTAGarou.ResolveXpMultiplier` (0 to 10, default 1) scales every Resolve XP award in `WTAGarou.Resolve.grant`. The `+N XP` line prints the multiplier. The value is read from the save's sandbox settings, so an existing save keeps the value it was made with.
- Cursed shift XP: a completed cursed shift pays the Garou amounts (SHIFT 3, CRINOS_SHIFT 5, 60 s cooldown), x1.5 when the form is chosen during the forced-shift timer. Resist amounts and Garou rules are unchanged. The Resolve notice shows fractions.
- Halo and channel bar: `HALO_LIFT` Crinos 84 to 76 (Glabro 32). The channel progress bar gets the same form lift through a Java patch (`HaloLiftBarPatch`, `HaloLiftRuntime.adjustBar`, `ActionProgressBar.updateScreenPos`). This part is Java, not Lua.
- Needs `tools/sign_jar.bat` (Java rebuilt).
- Left out on purpose: all gait, speed, trait and animation changes, Frenzy Dream blackout, tooltip wrap, silver coat and barricade changes, savage changes.
- Regression checklist: no `[SoundAudit]` or `[Perf]` lines by default; `/garou audio on` brings the audit back; level-up halo reads "+1 Resolve"; multiplier 1 gives resist 3 or 8, shift 3, Crinos shift 5; a new world with the multiplier at 2 doubles them; cursed forced shift pays 3 (5 into Crinos); early shift pays 4.5 (7.5); Garou voluntary shifts unchanged; Crinos halo text and channel bar sit higher over Crinos and Glabro and are unchanged on other forms; wolves, voices, Frenzy Dream and silver doors behave as at 29375d7f.
