-- Cursed werewolf + lycanthropy regression test (0.5.4).
-- Loads the real shared definitions, state and server file against small
-- Build 42.20-shaped mocks (UPPER_SNAKE MoodleType, Stats:get/set with
-- CharacterStat, BodyPart setters). Deterministic: the clock is a variable.
local root = arg[1] or "."
local checks = 0
local function check(v, why) checks = checks + 1; if not v then error("FAIL: " .. why, 2) end end
local function close(a, b, why, eps) check(math.abs(a - b) < (eps or 0.01), why .. ": " .. tostring(a) .. " != " .. tostring(b)) end

-- ---------------------------------------------------------------- mocks ----
local clock = 1000.0
getTimestamp = function() return math.floor(clock) end
getTimestampMs = function() return clock * 1000 end
isClient = function() return false end
isServer = function() return false end
Events = setmetatable({}, { __index = function(t, k)
    t[k] = { handlers = {}, Add = function(f) table.insert(t[k].handlers, f) end }; return t[k] end })
ZombRand = function(n) return 0 end
instanceof = function() return false end
getGameTime = function() return { getWorldAgeHours = function() return 1 end } end
function require(_) end
print = print

MoodleType = { PANIC = "PANIC", STRESS = "STRESS", ENDURANCE = "ENDURANCE", HUNGRY = "HUNGRY",
    UNHAPPY = "UNHAPPY", BORED = "BORED", FOOD_EATEN = "FOOD_EATEN", HAS_A_COLD = "HAS_A_COLD",
    PAIN = "PAIN", INJURED = "INJURED", BLEEDING = "BLEEDING", TIRED = "TIRED", THIRST = "THIRST",
    SICK = "SICK", WET = "WET", HYPERTHERMIA = "HYPERTHERMIA", HYPOTHERMIA = "HYPOTHERMIA",
    WINDCHILL = "WINDCHILL", HEAVY_LOAD = "HEAVY_LOAD", DRUNK = "DRUNK", UNCOMFORTABLE = "UNCOMFORTABLE",
    NOXIOUS_SMELL = "NOXIOUS_SMELL", ANGRY = "ANGRY" }
CharacterStat = { ENDURANCE = "Endurance", ZOMBIE_INFECTION = "ZombieInfection", ZOMBIE_FEVER = "ZombieFever" }

local sent = {}
WTAGarou = WTAGarou or {}
WTAGarou.Net = {
    ToClient = function(p, cmd, args)
        table.insert(sent, { cmd = cmd, args = args })
        if PROBE then PROBE(cmd) end
    end,
    ToServer = function() end,
    RegisterClientHandler = function() end,
    RegisterServerHandler = function() end,
    Broadcast = function(cmd, args) table.insert(sent, { cmd = cmd, args = args }) end,
    IsSinglePlayer = function() return true end,
}
local function sentCmds() local t = {}; for _, m in ipairs(sent) do table.insert(t, m.cmd) end; return table.concat(t, ",") end
local function lastOf(cmd) for i = #sent, 1, -1 do if sent[i].cmd == cmd then return sent[i].args end end end

local function newPlayer()
    local p = { md = {}, moodles = {}, stats = { Endurance = 1.0, ZombieInfection = 0, ZombieFever = 0 },
        parts = {}, vars = {}, dead = false, infected = false }
    function p:getModData() return self.md end
    function p:isDead() return self.dead end
    function p:getOnlineID() return 7 end
    function p:getMoodles()
        local m = self.moodles
        return { getMoodleLevel = function(_, mt) return m[mt] or 0 end }
    end
    function p:getStats()
        local st = self.stats
        return { get = function(_, k) return st[k] end, set = function(_, k, v) st[k] = v end }
    end
    function p:setSpeedMod() end
    function p:setVariable(k, v) self.vars[k] = v end
    function p:isFemale() return false end
    function p:getBodyDamage()
        local me = self
        return {
            getOverallBodyHealth = function() return 100 end,
            setOverallBodyHealth = function() end,
            getBodyParts = function() return { size = function() return #me.parts end, get = function(_, i) return me.parts[i + 1] end } end,
            setInfected = function(_, v) me.infected = v end,
            isInfected = function() return me.infected end,
            setIsFakeInfected = function() end,
            setInfectionTime = function(_, v) me.infectionTime = v end,
            setInfectionMortalityDuration = function(_, v) me.mortality = v end,
        }
    end
    return p
end
local function newPart(name)
    local bp = { health = 40, bleedingTime = 10, deepWoundTime = 5, bittenFlag = true, scratchedFlag = true,
        infectedWound = true, woundInf = 50, zInfected = true, fracture = 3, burn = 2, pain = 20 }
    function bp:getType() return name end
    function bp:getHealth() return self.health end
    function bp:AddHealth(v) self.health = math.min(100, self.health + v) end
    function bp:bleeding() return self.bleedingTime > 0 end
    function bp:setBleeding(v) if not v then self.bleedingTime = 0 end end
    function bp:getBleedingTime() return self.bleedingTime end
    function bp:setBleedingTime(v) self.bleedingTime = v end
    function bp:scratched() return self.scratchedFlag end
    function bp:setScratched(v) self.scratchedFlag = v end
    function bp:getScratchTime() return 0 end
    function bp:setScratchTime() end
    function bp:isCut() return false end
    function bp:setCut() end
    function bp:getCutTime() return 0 end
    function bp:setCutTime() end
    function bp:isDeepWounded() return self.deepWoundTime > 0 end
    function bp:setDeepWounded(v) if not v then self.deepWoundTime = 0 end end
    function bp:getDeepWoundTime() return self.deepWoundTime end
    function bp:setDeepWoundTime(v) self.deepWoundTime = v end
    function bp:bitten() return self.bittenFlag end
    function bp:SetBitten(v) self.bittenFlag = v end
    function bp:getBiteTime() return 0 end
    function bp:setBiteTime() end
    function bp:isInfectedWound() return self.infectedWound end
    function bp:setInfectedWound(v) self.infectedWound = v end
    function bp:setWoundInfectionLevel(v) self.woundInf = v end
    function bp:IsInfected() return self.zInfected end
    function bp:SetInfected(v) self.zInfected = v end
    function bp:getBurnTime() return self.burn end
    function bp:setBurnTime(v) self.burn = v end
    function bp:getFractureTime() return self.fracture end
    function bp:setFractureTime(v) self.fracture = v end
    function bp:setAdditionalPain(v) self.pain = v end
    return bp
end

-- Traits and moon fixtures.
WTAGarouTraits = { Garou = "garou", Cursed = "cursed" }
CharacterTrait = { FAST_HEALER = "fast", HEARTY_APPETITE = "hungry", NIGHT_VISION = "eyes",
    SLOW_HEALER = "slow", LIGHT_EATER = "light",
    KEEN_HEARING = "keen", DEAF = "deaf", HARD_OF_HEARING = "hoh" }
local function withTraits(p, traits)
    p.traits = traits or {}
    function p:hasTrait(t) return self.traits[t] == true end
    function p:getCharacterTraits()
        local me = self
        return { get = function(_, t) return me.traits[t] == true end,
                 set = function(_, t, v) me.traits[t] = v; return v end }
    end
    function p:modifyTraitXPBoost() end
    p.outside = true
    function p:isOutside() return self.outside end
    function p:getSquare()
        local me = self
        return { isOutside = function() return me.outside end, haveRoofFull = function() return false end,
                 getCell = function() return nil end }
    end
    return p
end
local moonFloat, night, cloud, worldHours = 0.7, 1, 0, 1
getClimateMoon = function() return { getMoonFloat = function() return moonFloat end } end
getClimateManager = function() return {
    getNightStrength = function() return night end,
    getCloudIntensity = function() return cloud end, getFogIntensity = function() return 0 end } end
getGameTime = function() return { getWorldAgeHours = function() return worldHours end } end
SandboxVars = { WTAGarou = {} }

dofile(root .. "/42/media/lua/shared/WTAGarouDefinitions.lua")
dofile(root .. "/42/media/lua/shared/WTAGarouState.lua")
dofile(root .. "/42/media/lua/shared/WTAGarouResolve.lua")
dofile(root .. "/42/media/lua/shared/WTAGarouShiftYell.lua")
WTAGarou.Slots = { enforce = function() end }
WTAGarou.CrinosBurst = { onCompleted = function() end, onRoar = function() end }
dofile(root .. "/42/media/lua/server/WTAGarouServer.lua")
WTAGarou.TraitBundle = dofile(root .. "/42/media/lua/shared/WTAGarouTraitBundle.lua") or WTAGarou.TraitBundle
dofile(root .. "/42/media/lua/shared/WTAGarouWaterCurse.lua")
dofile(root .. "/42/media/lua/server/WTAGarouLycanthropy.lua")
dofile(root .. "/42/media/lua/client/WTAGarouPact.lua")
local L = WTAGarou.Lycanthropy
local W = WTAGarou.WaterCurse
local P = WTAGarou.Pact
local S = WTAGarou.Settings
local C = WTAGarou.Cursed

-- ------------------------------------------------------------ settings ----
check(S.AllowGarou() and S.AllowCursed() and S.AllowTransmission() and S.AllowPact() and S.AllowWaterCurse() and S.BiteChance() == 25,
    "defaults: all on, 25% bite")
SandboxVars.WTAGarou = { AllowCursedTrait = false, AllowLycanthropyTransmission = true, AllowLycanthropyPact = true, AllowLycanthropyWater = true }
check(not S.AllowTransmission() and not S.AllowPact() and not S.AllowWaterCurse(),
    "all three curse methods depend on the cursed setting")
SandboxVars.WTAGarou = { AllowLycanthropyTransmission = false }
check(S.AllowCursed() and not S.AllowTransmission() and S.AllowPact() and S.AllowWaterCurse(), "transmission can be off alone")
SandboxVars.WTAGarou = { AllowLycanthropyPact = false }
check(S.AllowCursed() and S.AllowTransmission() and not S.AllowPact() and S.AllowWaterCurse(), "pact can be off alone")
SandboxVars.WTAGarou = { AllowLycanthropyWater = false }
check(S.AllowCursed() and S.AllowTransmission() and S.AllowPact() and not S.AllowWaterCurse(), "water curse can be off alone")
SandboxVars.WTAGarou = { LycanthropyBiteChance = 250 }
check(S.BiteChance() == 100, "bite chance clamps to 100")
SandboxVars.WTAGarou = {}

-- ---------------------------------------------------------- predicates ----
local garou  = withTraits(newPlayer(), { garou = true })
local cursed = withTraits(newPlayer(), { cursed = true })
local both   = withTraits(newPlayer(), { garou = true, cursed = true })
local human  = withTraits(newPlayer(), {})
check(WTAGarou.IsGarouProper(garou) and not WTAGarou.IsCursed(garou), "Garou trait is Garou")
check(WTAGarou.IsCursed(cursed) and not WTAGarou.IsGarouProper(cursed) and WTAGarou.HasGarouTrait(cursed), "cursed trait is cursed and a werewolf")
check(WTAGarou.IsGarouProper(both) and not WTAGarou.IsCursed(both), "both traits counts as Garou")
check(not WTAGarou.HasGarouTrait(human) and not WTAGarou.ShowWerewolfUI(human), "human is neither")
check(WTAGarou.ShowWerewolfUI(cursed) and not WTAGarou.LycanHidden(cursed), "creation cursed sees the UI at once")
SandboxVars.WTAGarou = { AllowCursedTrait = false }
check(not WTAGarou.HasGarouTrait(cursed) and WTAGarou.HasGarouTrait(garou), "banning cursed disables the cursed character only")
SandboxVars.WTAGarou = { AllowGarouTrait = false }
check(not WTAGarou.HasGarouTrait(garou) and WTAGarou.HasGarouTrait(cursed), "banning Garou disables the Garou character only")
SandboxVars.WTAGarou = {}

-- ------------------------------------------------------------ rage math ----
close(C.MOON_GAIN_PER_SECOND, 100 / 30, "full gain fills 100 in 30 s")
close(WTAGarou.CursedRagePerSecond("Homid", 1, 1, 0), 100 / 30, "human at exposure 1, full infection")
close(WTAGarou.CursedRagePerSecond("Homid", 0, 1, 0), 0, "no moon, no Rage; human keeps what it has")
close(WTAGarou.CursedRagePerSecond("Homid", 0.5, 0.5, 0), 100 / 30 * 0.25, "gain scales with exposure x infection")
close(WTAGarou.CursedRagePerSecond("Hispo", 0, 1, 0), -1, "Hispo drains 1/s")
close(WTAGarou.CursedRagePerSecond("Lupus", 0, 1, 0), -1, "Lupus drains 1/s")
close(WTAGarou.CursedRagePerSecond("Crinos", 0, 1, 0, -2), -2, "Crinos uses the escalating Crinos drain")
close(WTAGarou.CursedRagePerSecond("Lupus", 0, 1, 10), -1.1, "Resolve 10: drain 10% faster")
close(WTAGarou.CursedRagePerSecond("Homid", 0, 1, 10), 0, "Resolve does not drain the human form")
check(WTAGarou.CursedRagePerSecond("Crinos", 1, 1, 0, -1) > 0, "clear full moon outpaces the Crinos drain")
check(WTAGarou.CursedForm({}) == "Crinos" and WTAGarou.CursedForm({ cursedForm = "Glabro" }) == "Crinos"
    and WTAGarou.CursedForm({ cursedForm = "Lupus" }) == "Lupus", "selected form, Crinos default, Glabro never")
check(WTAGarou.LycanProgress({}, 5) == 1, "creation cursed: full infection")
close(WTAGarou.LycanProgress({ lycanActive = true, lycanAt = 10, lycanHours = 20 }, 10), 0, "bite: progress 0")
close(WTAGarou.LycanProgress({ lycanActive = true, lycanAt = 10, lycanHours = 20 }, 20), 0.5, "half way")
close(WTAGarou.LycanProgress({ lycanActive = true, lycanAt = 10, lycanHours = 20 }, 99), 1, "clamped at 1")
check(WTAGarou.LycanProgress({ lycanActive = true, lycanAt = 10, lycanHours = 20, lycanRevealed = true }, 10) == 1, "revealed = full")

-- -------------------------------------------------------- cursed engine ----
local p = withTraits(newPlayer(), { cursed = true })
local d = WTAGarou.GetData(p)
d.form = "Homid"; d.rage = 40; d.auspice = "Ahroun"; d.auspiceLocked = true
WTAGarou.RageUpdate = WTAGarou.RageUpdate
local function tickFor(seconds, player, data)
    for _ = 1, seconds do clock = clock + 1; WTAGarou.RageTick(player, data, clock) end
end
d.cursedActive = WTAGarou.IsCursed(p); WTAGarou.CursedInit(p, d)
check(d.rage == 0 and d.trueForm == "Homid" and d.cursedForm == "Crinos", "init: Rage 0, human origin, Crinos default")
d.lastRageTickAt = clock
night = 0
tickFor(10, p, d)
close(d.rage, 0, "daylight gives nothing")
night = 1; p.outside = false
tickFor(10, p, d)
close(d.rage, 0, "indoors gives nothing")
p.outside = true
tickFor(29, p, d)
check(d.rage > 90 and d.rage < 100, "about 30 s under a clear full moon: " .. tostring(d.rage))
tickFor(2, p, d)
check(d.rage == 100 and d.crinosCountdownAt, "100 Rage starts the countdown")
-- Selection: buttons pick, never shift.
sent = {}
WTAGarou.HandleClientCommand("WTAGarou", "TransformRequest", p, { form = "Glabro" })
check(lastOf("TransformDenied") and lastOf("TransformDenied").reason == "cursed_form_unavailable", "Glabro refused")
WTAGarou.HandleClientCommand("WTAGarou", "TransformRequest", p, { form = "Homid" })
check(lastOf("TransformDenied").reason == "cursed_form_unavailable", "Homid is not a selectable shift")
-- Resist first (it stops the countdown), then pick with no countdown running.
WTAGarou.HandleClientCommand("WTAGarou", "ResistRequest", p, {})
check(not d.crinosCountdownAt and (d.resists or 0) == 1, "Resist stops the cursed countdown")
WTAGarou.HandleClientCommand("WTAGarou", "TransformRequest", p, { form = "Hispo" })
check(d.cursedForm == "Hispo" and d.form == "Homid" and not d.pendingForm and lastOf("CursedFormSelected"), "select Hispo without shifting")
-- Wait out the rest, then the forced shift into the selected form, free.
for _ = 1, 400 do
    clock = clock + 1; WTAGarou.RageTick(p, d, clock)
    if d.pendingForm then break end
end
check(d.pendingForm == "Hispo" and d.pendingForced and d.pendingCost == 0, "forced into the selected form at no cost")
check(lastOf("TransformAccepted") and lastOf("TransformAccepted").seconds == 6, "next update: the FIRST cursed change is a locked 6 s channel")
check(d.pendingExpiresAt >= getTimestamp() + 6 + 5, "the 6 s reservation outlasts its channel (lag grace)")
check(d.cursedFirstShiftDone ~= true, "the first-shift flag waits for the change to land")
check(WTAGarou.ShiftYell.pending[p] ~= nil and WTAGarou.ShiftYell.pending[p].target == "Hispo",
    "next update: the accepted Resolve-0 cursed channel was rolled for a yell (the test clock rolls 0 = a hit)")
-- Locked: Resolve does not shorten the first one, and a Resolve-0 roll cannot change it.
do
    local realLevel = WTAGarou.ResolveLevelOf
    WTAGarou.ResolveLevelOf = function() return 10 end
    check(WTAGarou.ForcedShiftSecondsFor(10, d) == 6, "Resolve 10 still channels the first cursed change for 6 s")
    check(WTAGarou.ForcedShiftSecondsFor(10, { cursedActive = true, cursedFirstShiftDone = true }) == 1.5, "after the first, Resolve 10 is back to 1.5 s")
    check(WTAGarou.ForcedShiftSecondsFor(0, { cursedActive = false }) == 3, "a Garou's forced change is untouched (3 s)")
    WTAGarou.ResolveLevelOf = realLevel
end
-- 0.5.10: the cursed get the same Resolve shift-speed perk on their forced changes.
do
    local snap = {}; for k, v in pairs(d) do snap[k] = v end
    local realLevel = WTAGarou.ResolveLevelOf
    for _, case in ipairs({ { 0, 3.0 }, { 6, 2.0 }, { 10, 1.5 } }) do
        WTAGarou.ResolveLevelOf = function() return case[1] end
        d.cursedFirstShiftDone = true
        d.form = "Homid"; d.rage = 100; d.cursedForm = "Hispo"
        d.pendingForm, d.pendingFrom, d.pendingCost, d.pendingForced = nil, nil, nil, nil
        d.crinosCountdownAt = clock - 100; d.crinosCountdownSeconds = 10; d.resists = 0; d.resistRestUntil = nil
        sent = {}; clock = clock + 1; WTAGarou.RageTick(p, d, clock)
        local a2 = lastOf("TransformAccepted")
        check(a2 and a2.forced == true and a2.form == "Hispo", "cursed forced change starts at Resolve " .. case[1])
        close(a2.seconds, case[2], "cursed forced channel at Resolve " .. case[1])
    end
    WTAGarou.ResolveLevelOf = realLevel
    for k in pairs(d) do d[k] = nil end
    for k, v in pairs(snap) do d[k] = v end
end
WTAGarou.HandleClientCommand("WTAGarou", "TransformConfirm", p, { form = "Hispo" })
check(d.form == "Hispo" and d.rage == 100, "now Hispo, Rage untouched by the shift")
d.cursedFirstShiftDone = nil   -- the snapshot above was taken before the flag could be set; re-check it lands
d.pendingForm, d.pendingForced, d.pendingCost, d.pendingExpiresAt = "Lupus", true, 0, getTimestamp() + 10
WTAGarou.HandleClientCommand("WTAGarou", "TransformConfirm", p, { form = "Lupus" })
check(d.cursedFirstShiftDone == true, "the first-shift flag is set when a forced cursed change lands")
d.form = "Hispo"
-- In form under the moon: holds. In cover: drains to human.
tickFor(5, p, d)
check(d.rage >= 99, "clear full moon keeps the beast fed")
p.outside = false
for _ = 1, 110 do
    clock = clock + 1; WTAGarou.RageTick(p, d, clock)
    if d.pendingForm == "Homid" then break end
end
check(d.pendingForm == "Homid" and d.pendingForced and lastOf("TransformAccepted").seconds == 3
    and lastOf("TransformAccepted").reason == "rage_depleted", "0.5.10: drained Hispo channels back to human over the 3 s base")
tickFor(1, p, d)
check(d.form == "Hispo" and d.pendingForm == "Homid", "the return reservation is not doubled while it runs")
d.pendingExpiresAt = getTimestamp() + 10
WTAGarou.HandleClientCommand("WTAGarou", "TransformConfirm", p, { form = "Homid" })
check(d.form == "Homid" and not d.isFrenzied and not d.pendingForm, "out of the moon Hispo drains to 0 and returns human, no frenzy (form " .. tostring(d.form) .. ")")
-- An unconfirmed return falls back to the instant revert.
d.form = "Lupus"; d.rage = 0; d.depletedSince = nil; d.formChangedAt = 0
tickFor(3, p, d)
check(d.pendingForm == "Homid", "Lupus at 0 reserves the return")
d.pendingExpiresAt = clock - 1
tickFor(1, p, d)
check(d.form == "Homid" and not d.pendingForm, "an expired return reservation reverts at once")

-- 0.5.9: choosing a form while the countdown runs ends the wait.
d.form = "Homid"; d.rage = 100; d.pendingForm, d.pendingForced = nil, nil
d.crinosCountdownAt = nil; d.resists = 0; d.resistRestUntil = nil; d.cursedForm = "Crinos"
night = 1; p.outside = true
tickFor(1, p, d)
check(d.crinosCountdownAt, "countdown running before the pick")
sent = {}
-- Order: the picked form is stored and reserved before the timer is spent.
local atAccept
PROBE = function(cmd)
    if cmd == "TransformAccepted" then
        atAccept = { form = d.cursedForm, pending = d.pendingForm, countdown = d.crinosCountdownAt }
    end
end
WTAGarou.HandleClientCommand("WTAGarou", "TransformRequest", p, { form = "Lupus" })
PROBE = nil
check(atAccept and atAccept.form == "Lupus" and atAccept.pending == "Lupus" and atAccept.countdown == nil,
    "the form is selected and reserved, then the timer is spent, before the client is told")
check(d.cursedForm == "Lupus" and d.pendingForm == "Lupus" and d.pendingForced and d.pendingCost == 0
    and not d.crinosCountdownAt, "picking during the countdown forces the change now")
check(lastOf("TransformAccepted") and lastOf("TransformAccepted").form == "Lupus"
    and lastOf("TransformAccepted").seconds == 3, "the forced change uses the normal 3 s base channel")
WTAGarou.HandleClientCommand("WTAGarou", "TransformConfirm", p, { form = "Lupus" })
check(d.form == "Lupus", "confirmed into the picked form")
-- A second pick while the change is already reserved does not restart it.
d.form = "Homid"; d.pendingForm, d.pendingForced = nil, nil; d.crinosCountdownAt = clock
WTAGarou.HandleClientCommand("WTAGarou", "TransformRequest", p, { form = "Hispo" })
sent = {}
WTAGarou.HandleClientCommand("WTAGarou", "TransformRequest", p, { form = "Crinos" })
check(d.pendingForm == "Hispo" and not lastOf("TransformAccepted"), "a pick during a reserved change does not restart it")
d.pendingForm, d.pendingForced, d.form = nil, nil, "Homid"

-- 0.5.9: a forced change cannot be cancelled. If its channel is lost anyway,
-- the server finishes the change itself and the Rage engine recovers.
local function startForcedPick(form)
    d.form = "Homid"; d.rage = 100; d.pendingForm, d.pendingForced, d.pendingFrom = nil, nil, nil
    d.pendingCost, d.pendingExpiresAt = nil, nil
    d.crinosCountdownAt = clock; d.resists = 0; d.resistRestUntil = nil; d.cursedForm = "Crinos"
    d.formChangedAt = 0
    night = 1; p.outside = true
    WTAGarou.HandleClientCommand("WTAGarou", "TransformRequest", p, { form = form })
    check(d.pendingForm == form and d.pendingForced, "forced pick reserved " .. form)
end
startForcedPick("Lupus")
sent = {}
WTAGarou.HandleClientCommand("WTAGarou", "TransformCancel", p, { form = "Lupus" })
check(d.pendingForm == "Lupus" and d.pendingForced, "a cancel does not drop a forced reservation")
tickFor(3, p, d)
check(d.form == "Homid" and d.pendingForm == "Lupus", "still waiting inside the reservation window")
for _ = 1, 12 do
    clock = clock + 1; WTAGarou.RageTick(p, d, clock)
    if d.form == "Lupus" then break end
end
check(d.form == "Lupus" and not d.pendingForm and not d.pendingForced, "a lost forced channel is finished by the server")
check(lastOf("TransformCompleted") and lastOf("TransformCompleted").form == "Lupus"
    and lastOf("TransformCompleted").forced == true, "the client is told the forced change completed")
check(d.rage >= 99, "a cursed forced change costs no Rage")

-- Confirm refused after expiry: the forced reservation survives for the tick.
startForcedPick("Hispo")
d.pendingExpiresAt = getTimestamp() - 1
WTAGarou.HandleClientCommand("WTAGarou", "TransformConfirm", p, { form = "Hispo" })
check(lastOf("TransformDenied") and lastOf("TransformDenied").reason == "reservation_expired"
    and d.pendingForm == "Hispo" and d.pendingForced, "a late confirm is refused but keeps the forced reservation")
tickFor(1, p, d)
check(d.form == "Hispo" and not d.pendingForm, "the tick completes it")

-- A forced flag with no form cannot freeze the engine.
d.form = "Homid"; d.rage = 100; d.pendingForm, d.pendingFrom, d.pendingCost = nil, nil, nil
d.pendingForced = true; d.pendingExpiresAt = getTimestamp() + 5
d.crinosCountdownAt = nil; d.formChangedAt = 0; night = 1; p.outside = true
tickFor(2, p, d)
check(not d.pendingForced and d.crinosCountdownAt, "a stale forced flag is cleared and the countdown starts again")

-- Recovery works end to end: lost channel, then the next 100 Rage still counts down.
startForcedPick("Crinos")
tickFor(8, p, d)
check(d.form == "Crinos" and not d.pendingForced, "lost Crinos channel finished")
d.form = "Homid"; d.rage = 100; d.crinosCountdownAt = nil; d.formChangedAt = 0
tickFor(2, p, d)
check(d.crinosCountdownAt, "the countdown runs again after a recovered change")
d.pendingForm, d.pendingForced, d.form, d.crinosCountdownAt = nil, nil, "Homid", nil

-- 0.5.5: human-form descent, threshold mode.
local C = WTAGarou.Cursed
C.DESCENT_MODE = "threshold"
local dd = {}
close(WTAGarou.CursedDescentPerSecond(dd, 0, 5), 0, "threshold: nothing before the 6 s delay")
close(WTAGarou.CursedDescentPerSecond(dd, 0, 2), -C.DESCENT.PER_SECOND * 0.25, "threshold: eases in after the delay")
close(WTAGarou.CursedDescentPerSecond(dd, 0, 10), -C.DESCENT.PER_SECOND, "threshold: full rate after the ramp")
close(WTAGarou.CursedDescentPerSecond(dd, 0.5, 1), -C.DESCENT.PER_SECOND, "one second of moon does not halt it")
close(WTAGarou.CursedDescentPerSecond(dd, 0.5, 1), 0, "two seconds of moon halt it")
close(WTAGarou.CursedDescentPerSecond(dd, 0.1, 5), 0, "the delay starts over after a halt")
close(WTAGarou.CursedDescentPerSecond(dd, 0.1, 2), -C.DESCENT.PER_SECOND * 0.25, "dim light under 0.2 counts as out of the moon")
-- Constant mode.
C.DESCENT_MODE = "constant"
close(WTAGarou.CursedDescentPerSecond({}, 1, 1), -C.DESCENT.CONSTANT_PER_SECOND, "constant: always falls")
check(5 / C.DESCENT.CONSTANT_PER_SECOND >= 60 and 5 / C.DESCENT.CONSTANT_PER_SECOND <= 120,
    "constant: 100 to 95 takes one to two minutes indoors")
C.DESCENT_MODE = "threshold"
-- Engine: indoors at 100 human Rage falls under 95 within a couple of countdowns.
d.form = "Homid"; d.rage = 100; d.crinosCountdownAt = nil; d.resists = 0; d.resistRestUntil = nil
d.cursedLowFor, d.cursedHighFor = nil, nil
p.outside = false
tickFor(40, p, d)
check(d.rage < 95, "threshold: 40 s indoors takes human Rage from 100 under 95 (" .. tostring(d.rage) .. ")")
p.outside = true
local before = d.rage
tickFor(3, p, d)
check(d.rage > before, "back under the moon Rage climbs again")
-- No situational Rage.
d.rage = 10
WTAGarou.SituationalRage(p, 25)
check(d.rage == 10, "damage / hit Rage skips cursed")
WTAGarou.SituationalRage(garou, 5)
check(WTAGarou.GetData(garou).rage ~= nil, "Garou still takes situational Rage")

-- --------------------------------------------------------- transmission ----
instanceof = function(o, cls) return cls == "IsoPlayer" and type(o) == "table" and o.traits ~= nil end
local function part(name)
    local bp = newPart(name)
    bp.health = 100; bp.bleedingTime = 0; bp.deepWoundTime = 0; bp.bittenFlag = false
    bp.scratchedFlag = false; bp.zInfected = false
    function bp:isCut() return self.cut == true end
    function bp:SetBitten(v, inf) self.bittenFlag = v; if inf ~= nil then self.zInfected = inf end end
    return bp
end
local wolf = withTraits(newPlayer(), { cursed = true })
WTAGarou.GetData(wolf).form = "Crinos"
local victim = withTraits(newPlayer(), {})
victim.parts = { part("Hand_L"), part("Torso_Upper") }
local realBD = victim.getBodyDamage
function victim:getBodyDamage() local b = realBD(self); b.pickMortalityDuration = function() return 30 end; b.calculateOverallHealth = function() end; return b end
check(L.canTransmit(wolf, victim), "cursed wolf form to a human player")
WTAGarou.GetData(wolf).form = "Homid"
check(not L.canTransmit(wolf, victim), "human form never bites")
WTAGarou.GetData(wolf).form = "Lupus"
check(L.canTransmit(wolf, victim), "Lupus bites")
check(not L.canTransmit(garou, victim), "Garou never transmit")
WTAGarou.GetData(garou).form = "Crinos"
check(not L.canTransmit(garou, victim), "Garou in Crinos never transmit")
check(not L.canTransmit(wolf, garou), "Garou never receive")
SandboxVars.WTAGarou = { AllowLycanthropyTransmission = false }
check(not L.canTransmit(wolf, victim), "toggle off")
SandboxVars.WTAGarou = { AllowCursedTrait = false }
check(not L.canTransmit(wolf, victim), "cursed off turns transmission off")
SandboxVars.WTAGarou = {}
-- Hit that clothing absorbed: nothing.
check(L.queue(wolf, victim), "hit queued")
check(L.resolve(function() return 0 end) == 0 and not WTAGarou.GetData(victim).lycanActive, "no wound, no bite")
-- Wounded, roll misses.
L.queue(wolf, victim); victim.parts[2].health = 80; victim.parts[2].cut = true
check(L.resolve(function() return 25 end) == 0, "roll 25 misses a 25% chance")
-- Wounded, roll hits.
L.queue(wolf, victim); victim.parts[1].health = 70; victim.parts[1].scratchedFlag = true
local pushed = 0
worldHours = 100
check(L.resolve(function() return 24 end, function() pushed = pushed + 1 end) == 1, "roll 24 bites")
local vd = WTAGarou.GetData(victim)
check(victim.parts[1].bittenFlag and not victim.parts[1].zInfected and pushed == 1, "first wounded part bitten, no Knox, damage pushed")
check(vd.lycanActive and vd.lycanAt == 100 and vd.lycanHours == 30 and not vd.lycanRevealed, "hidden infection on the Knox clock")
check(WTAGarou.IsCursed(victim) and WTAGarou.LycanHidden(victim) and not WTAGarou.ShowWerewolfUI(victim), "bitten: cursed, UI hidden")
check(not L.canTransmit(wolf, victim), "already cursed: no second bite")
-- The curse ripens and surfaces.
vd.cursedActive = true; WTAGarou.CursedInit(victim, vd); vd.form = "Homid"; vd.lastRageTickAt = clock
victim.outside = true
worldHours = 115
tickFor(3, victim, vd)
check(vd.rage > 4 and vd.rage < 6, "half infected: half moon gain (" .. tostring(vd.rage) .. ")")
worldHours = 131
tickFor(1, victim, vd)
check(vd.lycanRevealed and victim:hasTrait("cursed") and lastOf("LycanthropyRevealed"), "full infection reveals and grants the trait")
check(victim:hasTrait("fast") and victim:hasTrait("hungry") and victim:hasTrait("eyes"),
    "0.5.5: the bite reveal also grants Fast Healer, Hearty Appetite and Cat's Eyes")
-- First change also reveals.
local v2 = withTraits(newPlayer(), {})
v2.parts = { part("Hand_R") }
L.infect(v2, 40)
local d2 = WTAGarou.GetData(v2)
d2.pendingForm = "Crinos"; d2.pendingForced = true; d2.pendingCost = 0; d2.pendingExpiresAt = getTimestamp() + 6; d2.rage = 100
WTAGarou.HandleClientCommand("WTAGarou", "TransformConfirm", v2, { form = "Crinos" })
check(d2.lycanRevealed and v2:hasTrait("cursed"), "first forced change reveals")
local v3 = withTraits(newPlayer(), {})
check(L.infect(v3) and WTAGarou.GetData(v3).lycanHours == C.FALLBACK_INCUBATION_HOURS, "no engine duration: 48 h fallback")

-- ------------------------------------------------- spoofed debug attack ----
local function bodyOf(pl)
    local real = pl.getBodyDamage
    function pl:getBodyDamage() local b = real(self); b.calculateOverallHealth = function() end; return b end
end
local function scratchable(name)
    local bp = part(name)
    function bp:setScratched(v) self.scratchedFlag = v end
    function bp:AddDamage(v) self.health = self.health - v end
    return bp
end
local tester = withTraits(newPlayer(), {})
tester.parts = { scratchable("Hand_L"), scratchable("ForeArm_L"), scratchable("Torso_Upper") }
bodyOf(tester)
local pushes = 0
local hitOk, why, bitPart = L.spoofHit(tester, function() return 99 end, function() pushes = pushes + 1 end)
check(hitOk and not bitPart and not WTAGarou.GetData(tester).lycanActive, "spoof miss: scratch only")
local scratchedCount = 0
for _, bp in ipairs(tester.parts) do if bp.scratchedFlag then scratchedCount = scratchedCount + 1 end end
check(scratchedCount == 1 and pushes >= 1, "one fresh part scratched and the damage pushed to the client")
check(not tester.parts[1].zInfected and not tester.parts[2].zInfected and not tester.parts[3].zInfected, "spoof scratch carries no Knox")
hitOk, why, bitPart = L.spoofHit(tester, function() return 0 end, function() end, 0.5)
local td = WTAGarou.GetData(tester)
check(hitOk and bitPart and td.lycanActive and td.lycanHours == 0.5, "spoof hit: bite through the real resolve, custom ramp")
local bittenCount = 0
for _, bp in ipairs(tester.parts) do if bp.bittenFlag then bittenCount = bittenCount + 1; check(not bp.zInfected, "bite has no Knox") end end
check(bittenCount == 1, "exactly one bitten part")
check(not L.spoofHit(tester), "already cursed: spoof refused")
L.cure(tester)
check(not td.lycanActive and not WTAGarou.IsCursed(tester) and L.spoofHit(tester, function() return 99 end, function() end), "cure allows another round")
check(not L.spoofHit(garou), "Garou never take the spoofed bite")
SandboxVars.WTAGarou = { AllowLycanthropyTransmission = false }
check(not L.spoofHit(tester), "spoof obeys the transmission setting")
SandboxVars.WTAGarou = {}
-- The once-a-second loop.
sent = {}
local looper = withTraits(newPlayer(), {})
looper.parts = { scratchable("Hand_R"), scratchable("Hand_L") }
bodyOf(looper)
local realRand = ZombRand
local rolls = { 90, 80, 10 }
local idx = 0
ZombRand = function(n) if n == 100 then idx = idx + 1; return rolls[idx] or 99 end return 0 end
check(L.spoofStart(looper), "spoof started")
L.spoofTick(0); L.spoofTick(500)
check(lastOf("DebugSpoofBite").status == "miss" and lastOf("DebugSpoofBite").tries == 1, "one attack per second, not per tick")
L.spoofTick(1000); L.spoofTick(2000)
check(lastOf("DebugSpoofBite").status == "bitten" and lastOf("DebugSpoofBite").tries == 3 and not L.spoofing(looper), "stops itself on the bite")
L.cure(looper)
check(L.spoofStart(looper) and L.spoofStop(looper) and lastOf("DebugSpoofBite").status == "stopped", "stop cancels")
SandboxVars.WTAGarou = { LycanthropyBiteChance = 0 }
check(not L.spoofStart(looper) and lastOf("DebugSpoofBite").reason == "bite_chance_zero", "0% chance refuses instead of looping")
SandboxVars.WTAGarou = {}
ZombRand = realRand

-- --------------------------- 0.5.6 universal moon + pact + water curse ----
moonFloat, night, cloud = 0.7, 1, 0
local plainHuman = withTraits(newPlayer(), {})
plainHuman.outside = true
clock = clock + 1
WTAGarou.RageUpdate(plainHuman)
close(WTAGarou.GetData(plainHuman).nightMoonExposure, 1.0, "0.5.6: human gets nighttime moon exposure on server tick")
close(WTAGarou.GetData(plainHuman).moonExposure, 1.0, "0.5.6: human moonExposure mirrors nighttime exposure")

-- Garou keeps daytime DAY_SHARE (0.25) in moonExposure while nightMoonExposure is 0 at noon.
garou.outside = true
night, cloud = 0, 0
clock = clock + 1
WTAGarou.RageUpdate(garou)
close(WTAGarou.GetData(garou).moonExposure, 0.25, "0.5.6: Garou keeps daytime moonExposure (0.25)")
close(WTAGarou.GetData(garou).nightMoonExposure, 0.0, "0.5.6: Garou nightMoonExposure is 0 at noon")

-- Selene's pact copy & 2-step UI navigation.
check(P.TEXT.offer:find("pale moon beholdeth thee, and offereth an escape.", 1, true), "pact copy: offereth an escape")
check(P.TEXT.offer:find("Speak thine oath to fair Selene. Pray that she burn the undead plague from thy blood and grant life anew", 1, true),
    "pact copy: Selene oath")
check(P.TEXT.offer:find("endless rage", 1, true) and P.TEXT.offer:find("make the pact", 1, true)
    and P.TEXT.offer:find("will ye go quiet", 1, true), "pact copy: phrasing")
check(P.TEXT.confirm_accept:sub(-13) == "Are you sure?" and P.TEXT.confirm_refuse:sub(-13) == "Are you sure?",
    "both confirmations end with Are you sure?")
local _, l1, r1 = P.stepSpec("offer")
local _, l2, r2 = P.stepSpec("confirm_accept")
local _, l3, r3 = P.stepSpec("confirm_refuse")
check(l1 == "Accept" and r1 == "Refuse" and l2 == "Yes" and r2 == "No" and l3 == "Yes" and r3 == "No",
    "pact button labels")

local clientAnswered = nil
WTAGarou.Net.ToServer = function(_, cmd, args) if cmd == "AnswerKnoxPact" then clientAnswered = args end end
local uiPlayer = withTraits(newPlayer(), {})
P.onOffer(uiPlayer)
local ps = P.sessionOf(uiPlayer)
check(ps and ps.step == "offer", "pact opens on offer step")
P.choose(uiPlayer, ps, "primary")
check(ps.step == "confirm_accept" and clientAnswered == nil, "Accept moves to confirm_accept without sending yet")
P.choose(uiPlayer, ps, "secondary")
check(ps.step == "offer" and clientAnswered == nil, "No on confirm_accept returns to offer")
P.choose(uiPlayer, ps, "secondary")
check(ps.step == "confirm_refuse" and clientAnswered == nil, "Refuse moves to confirm_refuse without sending yet")
P.choose(uiPlayer, ps, "secondary")
check(ps.step == "offer" and clientAnswered == nil, "No on confirm_refuse returns to offer")
P.choose(uiPlayer, ps, "secondary")
P.choose(uiPlayer, ps, "primary")
check(clientAnswered and clientAnswered.accept == false, "Yes on confirm_refuse sends accept=false")
clientAnswered = nil
P.reset(uiPlayer)
P.onOffer(uiPlayer)
ps = P.sessionOf(uiPlayer)
P.choose(uiPlayer, ps, "primary")
P.choose(uiPlayer, ps, "primary")
check(clientAnswered and clientAnswered.accept == true, "Yes on confirm_accept sends accept=true")
WTAGarou.Net.ToServer = function() end

-- Selene's pact server rules: fake infection vs real Knox, 0.59 vs 0.60, refuse & accept.
local pactTester = withTraits(newPlayer(), {})
pactTester.outside = true
local knoxWound = part("ForeArm_R")
knoxWound.health = 65; knoxWound.bittenFlag = true; knoxWound.bleedingTime = 8; knoxWound.zInfected = false
pactTester.parts = { knoxWound }
bodyOf(pactTester)
night, cloud = 1, 0
-- Fake infection: stats > 0, isInfected = false, bp:IsInfected = false -> no pact.
pactTester.stats.ZombieInfection = 25
check(not L.hasRealKnoxInfection(pactTester) and not L.canOfferPact(pactTester), "fake infection never triggers Selene's pact")
-- Real Knox infection at 0.59 moon exposure -> no pact.
pactTester.infected = true
knoxWound.zInfected = true
cloud = 0.41 -- exposure = 0.59
local okP, whyP = L.canOfferPact(pactTester)
check(not okP and whyP == "low_moon", "0.59 moon exposure does not trigger pact")
-- 0.60 moon exposure -> triggers pact offer!
cloud = 0.40 -- exposure = 0.60
sent = {}
clock = clock + 10
WTAGarou.RageUpdate(pactTester)
check(lastOf("KnoxPactOffer") ~= nil, "0.60 moon exposure sends KnoxPactOffer on human tick")
sent = {}
clock = clock + 1
WTAGarou.RageUpdate(pactTester)
check(lastOf("KnoxPactOffer") == nil, "KnoxPactOffer throttled within resend window")

-- Refusing marks refused and leaves Knox fatal.
L.handlePact("WTAGarou", "AnswerKnoxPact", pactTester, { accept = false })
check(lastOf("KnoxPactResult") and lastOf("KnoxPactResult").status == "refused"
    and WTAGarou.GetData(pactTester).knoxPactDecision == "refused"
    and L.hasRealKnoxInfection(pactTester), "refusing leaves Knox intact and locks out future offers")
check(not L.canOfferPact(pactTester), "refused character never gets offered again")

-- /garou cure clears knoxPactDecision so testing can repeat; then test Accept!
L.cure(pactTester)
check(WTAGarou.GetData(pactTester).knoxPactDecision == nil, "cure resets knoxPactDecision")
SandboxVars.WTAGarou = { AllowLycanthropyPact = false }
check(not L.canOfferPact(pactTester), "AllowLycanthropyPact=false blocks pact")
SandboxVars.WTAGarou = {}

-- Clouds roll in while reading the modal (cloud = 0.85 -> exposure 0.15), player clicks Yes on Accept:
cloud = 0.85
local playedSounds = {}
WTAGarou.Audio = {
    play = function(_, sound, _, gain, priv)
        table.insert(playedSounds, { sound = sound, gain = gain, priv = priv })
        return 1
    end,
}
WTAGarou.PlayCurseWhoosh = function(pl)
    return WTAGarou.Audio.play(pl, WTAGarou.ShiftSounds.CHANNEL_END, nil, WTAGarou.ShiftSounds.CHANNEL_END_GAIN, true)
end
L.handlePact("WTAGarou", "AnswerKnoxPact", pactTester, { accept = true })
local pd = WTAGarou.GetData(pactTester)
check(lastOf("KnoxPactResult") and lastOf("KnoxPactResult").status == "accepted", "Accept succeeds even if clouds moved while reading")
check(not L.hasRealKnoxInfection(pactTester) and pactTester.stats.ZombieInfection == 0 and not knoxWound.zInfected,
    "Accept purges Knox virus and infection stat")
check(knoxWound.health == 65 and knoxWound.bittenFlag and knoxWound.bleedingTime == 8,
    "Accept leaves physical wounds untouched to heal on their own")
check(pd.lycanActive and not pd.lycanRevealed and pd.lycanSource == "pact"
    and not pactTester:hasTrait("cursed") and WTAGarou.LycanHidden(pactTester),
    "Accept applies immature hidden lycanthropy rather than instant Cursed trait")
P.onResult(pactTester, lastOf("KnoxPactResult"))
check(#playedSounds == 1 and playedSounds[1].sound == "WTAGarou_FormShiftEnd" and playedSounds[1].priv == true,
    "Accept plays private WTAGarou_FormShiftEnd whoosh, not countdown timer")
L.reveal(pactTester, pd, "infection_complete")
check(lastOf("LycanthropyRevealed") and lastOf("LycanthropyRevealed").source == "pact" and pactTester:hasTrait("cursed"),
    "pact lycanthropy reveals with source=pact and grants Cursed bundle")

-- Moonlit tainted natural water curse: direct drink vs bottle fill / fixtures / 0.59 vs 0.60.
local function mockWaterObj(opts)
    opts = opts or {}
    local sq = {
        getPuddlesInGround = function() return opts.puddle or 0 end,
        isOutside = function() return opts.outside ~= false end,
    }
    return {
        kind = opts.kind,
        getObjectName = function() return opts.objectName or "IsoObject" end,
        getSprite = function()
            return {
                getName = function() return opts.sprite or "floors_exterior_street_01_0" end,
                getProperties = function()
                    return {
                        Val = function(_, k)
                            if k == "CustomName" then return opts.customName or "" end
                            return ""
                        end,
                    }
                end,
            }
        end,
        getFluidContainer = function() return opts.fluidContainer end,
        getUsesExternalWaterSource = function() return opts.piped == true end,
        isTaintedWater = function() return opts.tainted ~= false end,
        isFloor = function() return opts.floor == true end,
        getSquare = function() return sq end,
    }
end

local origInstanceof = instanceof
instanceof = function(o, cls)
    if type(o) == "table" and o.kind == cls then return true end
    return origInstanceof(o, cls)
end

local puddleObj = mockWaterObj({ puddle = 0.4, floor = true, tainted = true })
local riverObj  = mockWaterObj({ sprite = "blends_natural_02_0", floor = true, tainted = true })
local sinkObj   = mockWaterObj({ sprite = "fixtures_sinks_01_0", customName = "Sink", tainted = true })
local barrelObj = mockWaterObj({ kind = "IsoThumpable", objectName = "Rain Collector Barrel", fluidContainer = {}, tainted = true })
local dropPot   = mockWaterObj({ kind = "IsoWorldInventoryObject", tainted = true })
local cleanWell = mockWaterObj({ puddle = 0.4, floor = true, tainted = false })

check(W.isNaturalWaterObject(puddleObj) and W.isNaturalWaterObject(riverObj), "puddle and river tiles are natural")
check(not W.isNaturalWaterObject(sinkObj) and not W.isNaturalWaterObject(barrelObj) and not W.isNaturalWaterObject(dropPot),
    "sinks, rain barrels and dropped pots are rejected")

local drinker = withTraits(newPlayer(), {})
drinker.outside = true
bodyOf(drinker)
night, cloud = 1, 0.41 -- exposure = 0.59
check(not W.onTakeWaterComplete({ character = drinker, item = nil, waterObject = puddleObj, waterTaintedCL = true }),
    "0.59 moon exposure does not trigger puddle curse")

night, cloud = 1, 0.0 -- exposure = 1.00
check(not W.onTakeWaterComplete({ character = drinker, item = { name = "WaterBottle" }, waterObject = puddleObj, waterTaintedCL = true }),
    "filling a bottle from a puddle never triggers curse")
check(not W.onTakeWaterComplete({ character = drinker, item = nil, waterObject = sinkObj, waterTaintedCL = true }),
    "tainted sink never triggers curse")
check(not W.onTakeWaterComplete({ character = drinker, item = nil, waterObject = barrelObj, waterTaintedCL = true }),
    "rain barrel never triggers curse")
check(not W.onTakeWaterComplete({ character = drinker, item = nil, waterObject = dropPot, waterTaintedCL = true }),
    "dropped pot on ground never triggers curse")
check(not W.onTakeWaterComplete({ character = drinker, item = nil, waterObject = cleanWell, waterTaintedCL = false }),
    "clean water never triggers curse")
check(not W.onTakeWaterComplete({ character = garou, item = nil, waterObject = puddleObj, waterTaintedCL = true }),
    "Garou never catch water curse")

SandboxVars.WTAGarou = { AllowLycanthropyWater = false }
check(not W.onTakeWaterComplete({ character = drinker, item = nil, waterObject = puddleObj, waterTaintedCL = true }),
    "AllowLycanthropyWater=false blocks puddle curse")
SandboxVars.WTAGarou = {}

-- Exact 0.60 threshold with direct drink from puddle -> curses!
night, cloud = 1, 0.40 -- exposure = 0.60
sent = {}
check(W.onTakeWaterComplete({ character = drinker, item = nil, waterObject = puddleObj, waterTaintedCL = true }),
    "direct puddle drink at 0.60 moon exposure applies curse")
local wd = WTAGarou.GetData(drinker)
check(wd.lycanActive and not wd.lycanRevealed and wd.lycanSource == "water" and lastOf("WaterCurseTriggered") ~= nil,
    "puddle drink starts hidden water lycanthropy and notifies client")
check(not W.onTakeWaterComplete({ character = drinker, item = nil, waterObject = riverObj, waterTaintedCL = true }),
    "second drink while already incubating does not re-trigger")

-- Direct drink from natural river tile via wrapped ISTakeWaterAction:complete().
local riverDrinker = withTraits(newPlayer(), {})
riverDrinker.outside = true
bodyOf(riverDrinker)
local completeRan = 0
_G.ISTakeWaterAction = {
    complete = function(self) completeRan = completeRan + 1; return true end,
    perform = function(self) end,
}
check(W.install(), "ISTakeWaterAction wrapper installed")
sent = {}
local act = setmetatable({ character = riverDrinker, item = nil, waterObject = riverObj, waterTaintedCL = true },
    { __index = _G.ISTakeWaterAction })
check(act:complete() == true and completeRan == 1, "wrapped complete preserves return value and vanilla effect")
act:perform() -- SP safety net must not double-run after complete() already ran
check(WTAGarou.GetData(riverDrinker).lycanActive and WTAGarou.GetData(riverDrinker).lycanSource == "water"
    and lastOf("WaterCurseTriggered") ~= nil, "ISTakeWaterAction:complete curses river drinker once")
check(W.HALO_TEXT == "The moon seems brighter now", "exact overhead message text")

instanceof = origInstanceof

print(string.format("PASS: %d cursed werewolf / lycanthropy assertions.", checks))
