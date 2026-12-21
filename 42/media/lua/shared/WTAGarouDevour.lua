--[[
    WTAGarou - Devour Corpse (0.6.0, feature/savage-werewolf)

    A Garou or a surfaced cursed werewolf in a form other than Homid (Glabro,
    Crinos, Hispo, Lupus) can right-click any corpse and devour it: savage
    werewolf, zombie, human. The channel is as long as butchering a savage
    corpse of that variant (a corpse that is not a savage uses OTHER_SECONDS).
    When it ends the corpse is gone, no items are given, the stomach is full
    (the Well Fed "FoodEaten" moodle, set the way the Frenzy Dream sets it)
    and a Rage buff starts:
      Garou   the pull toward the Baseline Rage is doubled
      cursed  the Crinos Rage cost is one 90-second step lower
    The buff lasts BUFF_BASE_SECONDS plus BUFF_PER_RESOLVE_LEVEL for each
    Resolve level. It does not stack: a second meal sets the timer again.
    Devouring a plain zombie corpse gives a real Knox infection.

    Sandbox switch: WTAGarou.DevourCorpse (default on).

    This file is shared. It holds the numbers and the pure rules; the server
    does the work (server/WTAGarouDevourServer.lua) and the client shows the
    menu entry, the channel and the sounds (client/WTAGarouDevour.lua).
    Not tested in game.
]]
WTAGarou = WTAGarou or {}
require "WTAGarouDefinitions"
WTAGarou.Devour = WTAGarou.Devour or {}
local V = WTAGarou.Devour

V.FORMS = { Glabro = true, Crinos = true, Hispo = true, Lupus = true }
V.OTHER_SECONDS = 14             -- channel for a corpse that is not a savage (the Hispo butcher time)
V.REACH = 3.5                    -- tiles from the corpse, same as butchering
V.COOLDOWN_SECONDS = 10          -- server: a repeat request inside this is a duplicate packet
V.FULL_STOMACH = 10000           -- HealthFromFoodTimer, the value the Frenzy Dream uses
V.BUFF_BASE_SECONDS = 300        -- 5 minutes at Resolve 0
V.BUFF_PER_RESOLVE_LEVEL = 30    -- seconds added per Resolve level (10 minutes at level 10)
V.PULL_MULTIPLIER = 2            -- Garou: baseline pull factor while the buff runs
V.NOISE_RADIUS = 12              -- tiles zombies hear a devour sound (same reach as the quiet FormShift cues)
V.NOISE_MIN_GAP_SECONDS = 0.8    -- server: shortest gap between two noise reports
V.GROWL_GAIN = 0.5               -- growls play quietly, like the wolf voice of a shift channel
V.GAP_MIN, V.GAP_MAX = 0.3, 1.2  -- seconds of quiet after a sound ends, before the next roll
V.FALLBACK_SOUND_SECONDS = 1.8   -- when the engine cannot say whether a sound still plays

-- Kahlua has no math.random (the December 20 console: "attempt to call
-- nil" in nextGap). Every random number here comes from ZombRand.
local function rand01()
    if ZombRand then return ZombRand(1000) / 1000 end
    if math and math.random then return math.random() end
    return 0.5
end

-- Growl per form: the form's own SilverCue growl. Glabro has no growl of its
-- own and uses the Hispo one (December 20: no Crinos and no human sounds).
function V.growlFor(form)
    if form == "Glabro" then form = "Hispo" end
    local by = (WTAGarou.SilverCue and WTAGarou.SilverCue.BY_FORM) or {}
    local g = by[form]
    if g == nil or (WTAGarou.SilverCue and WTAGarou.SilverCue.isVoice(g)) then g = by.Crinos end
    return g
end

-- The contact sound of the form's attack: scratch for Glabro and Crinos, bite for Hispo and Lupus.
function V.contactFor(form)
    local hs = WTAGarou.CrinosAttack and WTAGarou.CrinosAttack.HIT_SOUNDS
    if hs and hs[form] then return hs[form] end
    local fallback = { Crinos = "ZombieScratch", Glabro = "ZombieScratch", Hispo = "ZombieBite", Lupus = "ZombieBite" }
    return fallback[form]
end

-- Every sound a devouring werewolf of `form` may roll: { name, kind }.
function V.soundsFor(form)
    if not V.FORMS[form] then return {} end
    local out = {}
    local g, c = V.growlFor(form), V.contactFor(form)
    if g then out[#out + 1] = { name = g, kind = "growl" } end
    if c then out[#out + 1] = { name = c, kind = "contact" } end
    -- Glabro also bites: Hispo growl, zombie bite and zombie scratch.
    if form == "Glabro" then out[#out + 1] = { name = "ZombieBite", kind = "contact" } end
    return out
end

function V.rollSound(form, rng)
    local list = V.soundsFor(form)
    if #list == 0 then return nil end
    rng = rng or function(n) return ZombRand and ZombRand(n) or math.floor(rand01() * n) end
    return list[rng(#list) + 1]
end

function V.soundAllowed(form, name)
    for _, s in ipairs(V.soundsFor(form)) do if s.name == name then return s end end
    return nil
end

-- Seconds of quiet before the next roll.
function V.nextGap(r01)
    local r = tonumber(r01) or rand01()
    return V.GAP_MIN + (V.GAP_MAX - V.GAP_MIN) * r
end

function V.channelSeconds(butcherSeconds)
    return tonumber(butcherSeconds) or V.OTHER_SECONDS
end

function V.buffSeconds(resolveLevel)
    local lvl = math.max(0, tonumber(resolveLevel) or 0)
    return V.BUFF_BASE_SECONDS + V.BUFF_PER_RESOLVE_LEVEL * lvl
end

function WTAGarou.Settings.AllowDevour()
    local sv = SandboxVars and SandboxVars.WTAGarou
    return not (sv and sv.DevourCorpse == false)
end

-- Knox infection. A plain zombie corpse infects, and so does a human body that died infected and has not risen yet. A savage werewolf, a
-- slayer and a Bandits NPC are zombies underneath, so the engine calls their
-- corpses zombie corpses, but they are not infected: any of these marks on
-- the zombie when it died (or on the body) rules infection out.
V.NPC_MARKS = { "wtaSavage", "wtaSlayer", "brainId", "isDeadBandit", "isBandit", "wtaNpc" }

function V.hasNpcMark(md)
    if type(md) ~= "table" and type(md) ~= "userdata" then return false end
    for _, key in ipairs(V.NPC_MARKS) do
        local v
        pcall(function() v = md[key] end)
        if v ~= nil and v ~= false then return true end
    end
    return false
end

-- info = { zombie = the body is a zombie corpse, pending = the body is still
-- waiting to rise (it has a reanimate time: the character died infected),
-- savage = known savage, npcMark = a mark above (body or recorded death),
-- transmissionOff = sandbox Transmission is None }.
-- Infects: a plain zombie corpse, and a human body that died infected and has
-- not risen yet. Never: savage, slayer, Bandits NPC, a human body that did not
-- die infected.
function V.infects(info)
    if info.savage or info.transmissionOff then return false end
    if info.pending and not info.zombie then return true end
    if info.zombie and not info.npcMark then return true end
    return false
end

-- Rule check. `s` = { enabled, werewolf, hidden, form, full, dead }.
-- Returns true, or false and a reason.
function V.check(s)
    if not s.enabled then return false, "devouring is off in the sandbox options" end
    if s.dead then return false, "the player is dead" end
    if not s.werewolf then return false, "not a Garou or cursed werewolf" end
    if s.hidden then return false, "the curse has not surfaced" end
    if not V.FORMS[s.form or "Homid"] then return false, "Homid form cannot devour" end
    if s.full then return false, "the stomach is full" end
    return true
end

local function moodleLevel(player, name)
    local level = 0
    pcall(function()
        local mt = WTAGarou.MoodleTypeFor and WTAGarou.MoodleTypeFor(name)
        if mt then level = player:getMoodles():getMoodleLevel(mt) or 0 end
    end)
    return tonumber(level) or 0
end

function V.stomachLevel(player) return moodleLevel(player, "FoodEaten") end
-- December 20 (console): the check said "full" at moodle level 1 (health-from-food
-- timer 1189) while no Well Fed moodle was on screen, so level 1 does not count.
-- Level 2 and up is full. Raise or lower V.FULL_MIN_LEVEL if the screen disagrees.
V.FULL_MIN_LEVEL = 2
function V.stomachFull(player) return moodleLevel(player, "FoodEaten") >= V.FULL_MIN_LEVEL end

-- Reads the engine state into the table V.check takes.
function V.stateOf(player)
    local d = WTAGarou.GetData and WTAGarou.GetData(player) or {}
    local dead = false
    pcall(function() dead = player:isDead() == true end)
    return {
        enabled = WTAGarou.Settings.AllowDevour(),
        werewolf = WTAGarou.HasGarouTrait and WTAGarou.HasGarouTrait(player) == true,
        hidden = WTAGarou.LycanHidden and WTAGarou.LycanHidden(player) == true,
        form = d.form or "Homid",
        full = V.stomachFull(player),
        dead = dead,
    }
end

-- ---------------------------------------------------------------------------
-- The Rage buff (server, in the Rage tick). d.devourLeft is seconds of game
-- time (the Rage tick's own dt: paused while the game is paused, faster when
-- the game is sped up).
-- ---------------------------------------------------------------------------
function V.grant(d, resolveLevel)
    local seconds = V.buffSeconds(resolveLevel)
    d.devourLeft = seconds        -- no stacking: a new meal sets the timer, it never adds to it
    return seconds
end

function V.tick(d, dt)
    local left = tonumber(d.devourLeft)
    if not left then return 0 end
    left = left - (tonumber(dt) or 0)
    if left <= 0 then d.devourLeft = nil; return 0 end
    d.devourLeft = left
    return left
end

function V.active(d) return (tonumber(d and d.devourLeft) or 0) > 0 end

-- Garou only: factor on the baseline pull.
function V.pullFactor(d)
    if V.active(d) and not d.cursedActive then return V.PULL_MULTIPLIER end
    return 1
end

-- Cursed only: the Crinos held time the escalation reads. One 90-second
-- step less while the buff runs; never below zero, so a Crinos that has not
-- reached its first step feels nothing.
function V.effectiveHeld(d, held)
    held = tonumber(held) or 0
    if V.active(d) and d.cursedActive then
        local every = tonumber(((WTAGarou.Rage or {}).CRINOS_ESCALATION or {}).EVERY_SECONDS) or 90
        return math.max(0, held - every)
    end
    return held
end

return V
