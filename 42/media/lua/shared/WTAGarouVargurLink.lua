--[[
    WTAGarou - Vargur's Vampires compatibility (next update).
    Everything here is inert when Vargur's Vampires is not loaded, and nothing in
    that mod's files is changed: its modules are read with require and one
    function is wrapped at run time.

      1. Werewolf sun protection. A Garou or cursed werewolf who is also a
         vampire takes less sun damage (Underworld-style hybrid). The wrapper
         lowers the "trait multiplier" Vargur's sun system already uses for its
         own Sun Resistant trait, so every sun effect follows.
      2. Moonlight and gear. Anything that protects a vampire from the sun
         (clothing, umbrella, vehicle) also blocks part of the moonlight a
         werewolf takes in. WTAGarou.MoonLightExposure multiplies by
         WTAGarou.MoonGearFactor.

    Not tested in game.
]]

require "WTAGarouDefinitions"

WTAGarou.Vargur = WTAGarou.Vargur or {}
local V = WTAGarou.Vargur
V.cache = V.cache or setmetatable({}, { __mode = "k" })

local function nowMs()
    if getTimestampMs then
        local ok, t = pcall(getTimestampMs)
        if ok and t then return t end
    end
    return 0
end

-- require only when the mod is present, so a server without it never logs a
-- failed require. Each module is cached after its first successful load.
V.modules = V.modules or {}
function V.module(path)
    if V.modules[path] then return V.modules[path] end
    if not (WTAGarou.VampireTraitObject and WTAGarou.VampireTraitObject()) then return nil end
    local ok, mod = pcall(require, path)
    if ok and type(mod) == "table" then V.modules[path] = mod; return mod end
    return nil
end

-- Sun damage is scaled by traitMultiplier twice (once inside the UV figure,
-- once as a damage multiplier), so a 40% damage cut is a trait factor of
-- 0.6 ^ (1 / 2.5) = 0.815, a little weaker than Vargur's Sun Resistant (0.8).
function V.sunFactor()
    local cut = WTAGarou.Settings.WerewolfSunReduction()
    if cut <= 0 then return 1 end
    return (1 - cut / 100) ^ (1 / 2.5)
end

function V.isWerewolf(player)
    return player ~= nil and WTAGarou.HasGarouTrait ~= nil and WTAGarou.HasGarouTrait(player) == true
end

-- Wrap SunEnvironment.capture once. Safe to call repeatedly.
function V.installSun()
    if V.sunWrapped then return true end
    local env = V.module("VargursVampires/Mechanics/Sun/SunEnvironment")
    if not (env and type(env.capture) == "function") then return false end
    local original = env.capture
    env.capture = function(player, includeDebug)
        local environment, debug = original(player, includeDebug)
        if environment and V.isWerewolf(player) then
            local f = V.sunFactor()
            if f ~= 1 then
                environment.traitMultiplier = (environment.traitMultiplier or 1) * f
                if debug then
                    debug.traitMultiplier = (debug.traitMultiplier or 1) * f
                    if debug.protectionMultiplier then debug.protectionMultiplier = debug.protectionMultiplier * f end
                end
            end
        end
        return environment, debug
    end
    V.sunWrapped = true
    print("[WTAGarou][Vargur] werewolf sun protection installed")
    return true
end

-- 1 = no gear help; 0.5 with the default share and full sun cover.
function V.gearTransmission(player)
    local clothing = V.module("VargursVampires/Mechanics/Sun/Protection/Clothing/ProtectionPolicy")
    local umbrella = V.module("VargursVampires/Mechanics/Sun/Protection/Position/UmbrellaPolicy")
    local vehicle = V.module("VargursVampires/Mechanics/Sun/Protection/VehiclePolicy")
    local t = 1
    if clothing and clothing.multiplier then t = t * (tonumber(clothing.multiplier(player)) or 1) end
    if umbrella and umbrella.multiplier then t = t * (tonumber(umbrella.multiplier(player)) or 1) end
    if vehicle and vehicle.multiplier then t = t * (tonumber(vehicle.multiplier(player)) or 1) end
    return math.max(0, math.min(1, t))
end

-- Factor applied to a moonlight reading: 1 - share * (1 - transmission).
-- Cached for two seconds per player; any failure means no change.
function V.MoonGearFactor(player)
    if not player then return 1 end
    local share = WTAGarou.Settings.MoonGearShare() / 100
    if share <= 0 then return 1 end
    if not (WTAGarou.VampireTraitObject and WTAGarou.VampireTraitObject()) then return 1 end
    local t = nowMs()
    local hit = V.cache[player]
    if hit and t - hit.t < 2000 and hit.share == share then return hit.f end
    local ok, trans = pcall(V.gearTransmission, player)
    local f = (ok and trans) and (1 - share * (1 - trans)) or 1
    V.cache[player] = { t = t, f = f, share = share }
    return f
end
WTAGarou.MoonGearFactor = V.MoonGearFactor

-- The mod's registries are ready by game start; later ticks retry a few times.
local attempts = 0
local function tryInstall()
    if V.sunWrapped then return true end
    attempts = attempts + 1
    return V.installSun()
end
if Events then
    if Events.OnGameStart then Events.OnGameStart.Add(tryInstall) end
    if Events.OnServerStarted then Events.OnServerStarted.Add(tryInstall) end
    if Events.EveryOneMinute then
        Events.EveryOneMinute.Add(function()
            if not V.sunWrapped and attempts < 20 then tryInstall() end
        end)
    end
end
