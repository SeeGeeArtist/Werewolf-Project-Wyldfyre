--[[
    WTAGarou - Moonlit tainted natural water curse (0.5.6)

    A living non-werewolf player who uses the direct "Drink" command
    (ISTakeWaterAction with item == nil) on a puddle or natural tainted water
    source while nighttime moon exposure is >= 0.60 contracts a hidden
    lycanthropy infection.

    Filling a bottle or container (item ~= nil) and drinking from an inventory
    vessel (ISDrinkFluidAction) never trigger this curse. Plumbed fixtures,
    rain collector barrels, troughs, dispensers and dropped world items are
    excluded even when tainted.

    Vanilla thirst relief and tainted-water sickness run untouched. The only
    clue is the short shift-completion whoosh (private to the drinker) and the
    overhead line "The moon seems brighter now".
]]

WTAGarou = WTAGarou or {}
require "WTAGarouDefinitions"
require "WTAGarouState"
require "WTAGarouResolve"
require "WTAGarouNet"

WTAGarou.WaterCurse = WTAGarou.WaterCurse or {}
local W = WTAGarou.WaterCurse

W.HALO_TEXT = "The moon seems brighter now"

W.NON_NATURAL_KEYWORDS = {
    "sink", "toilet", "bath", "shower", "faucet", "tap",
    "dispenser", "barrel", "collector", "cistern", "tank",
    "trough", "well", "fountain", "washer", "laundry",
    "bucket", "pot",
}

-- Pure object check: puddles and natural river/lake/pond tiles pass; fixtures,
-- barrels, containers and dropped items fail.
function W.isNaturalWaterObject(obj)
    if not obj then return false, "no_object" end
    if instanceof then
        local okInv, isInv = pcall(instanceof, obj, "IsoWorldInventoryObject")
        if okInv and isInv then return false, "world_item" end
        local okThump, isThump = pcall(instanceof, obj, "IsoThumpable")
        if okThump and isThump then return false, "player_built" end
    end
    local hasFluid = false
    pcall(function() hasFluid = obj.getFluidContainer and obj:getFluidContainer() ~= nil end)
    if hasFluid then return false, "fluid_container" end

    local piped = false
    pcall(function() piped = obj.getUsesExternalWaterSource and obj:getUsesExternalWaterSource() == true end)
    if piped then return false, "plumbed" end

    local tags = {}
    local spriteName = ""
    pcall(function() if obj.getObjectName then tags[#tags + 1] = tostring(obj:getObjectName() or "") end end)
    pcall(function()
        local sp = obj.getSprite and obj:getSprite()
        if sp and sp.getName then
            spriteName = tostring(sp:getName() or "")
            tags[#tags + 1] = spriteName
        end
        local props = (sp and sp.getProperties and sp:getProperties()) or (obj.getProperties and obj:getProperties())
        if props and props.Val then
            tags[#tags + 1] = tostring(props:Val("CustomName") or "")
            tags[#tags + 1] = tostring(props:Val("GroupName") or "")
        end
    end)
    local joined = string.lower(table.concat(tags, " "))
    for _, bad in ipairs(W.NON_NATURAL_KEYWORDS) do
        if joined:find(bad, 1, true) then return false, "fixture" end
    end

    local lowerSprite = string.lower(spriteName)
    if lowerSprite:sub(1, 14) == "blends_natural" then return true, "natural_tile" end

    local sq = nil
    pcall(function() sq = obj.getSquare and obj:getSquare() or nil end)
    if IsoFlagType and IsoFlagType.water then
        local waterFlag = false
        pcall(function()
            local props = obj.getProperties and obj:getProperties()
            if props and props.Is and props:Is(IsoFlagType.water) then waterFlag = true end
            if not waterFlag and sq and sq.Is and sq:Is(IsoFlagType.water) then waterFlag = true end
        end)
        if waterFlag then return true, "water_flag" end
    end

    local puddle = false
    pcall(function()
        if sq and sq.getPuddlesInGround and (tonumber(sq:getPuddlesInGround()) or 0) > 0 then puddle = true end
    end)
    if puddle then return true, "puddle" end

    local floor = false
    pcall(function() if obj.isFloor and obj:isFloor() == true then floor = true end end)
    if floor then
        local outside = true
        pcall(function() if sq and sq.isOutside then outside = sq:isOutside() == true end end)
        if outside then return true, "puddle_floor" end
    end

    return false, "not_natural"
end

function W.isTaintedAction(action)
    if not action then return false end
    if action.waterTaintedCL == true then return true end
    local obj = action.waterObject
    local tainted = false
    pcall(function() if obj and obj.isTaintedWater and obj:isTaintedWater() == true then tainted = true end end)
    return tainted
end

-- Pure eligibility check for a completed ISTakeWaterAction.
function W.canCurseFromAction(action)
    if not action then return false, "no_action" end
    if not WTAGarou.Settings.AllowWaterCurse() then return false, "disabled" end
    if action.item ~= nil then return false, "container_fill" end
    local player = action.character
    if not player then return false, "no_player" end
    if player.isDead and player:isDead() then return false, "dead" end
    if WTAGarou.HasGarouTraitRaw(player) then return false, "garou" end
    local d = WTAGarou.GetData(player)
    if WTAGarou.HasCursedTraitRaw(player) or d.lycanActive then return false, "already_cursed" end
    if not W.isTaintedAction(action) then return false, "not_tainted" end
    local okNat, natReason = W.isNaturalWaterObject(action.waterObject)
    if not okNat then return false, natReason end
    local exposure = WTAGarou.UpdateNightMoonExposure
        and WTAGarou.UpdateNightMoonExposure(player, d)
        or WTAGarou.MoonLightExposure(player, 0)
    local need = (WTAGarou.Cursed and tonumber(WTAGarou.Cursed.CURSE_EXPOSURE_MIN)) or 0.60
    if (tonumber(exposure) or 0) < need then return false, "low_moon" end
    return true, natReason
end

function W.onTakeWaterComplete(action)
    local ok, reason = W.canCurseFromAction(action)
    if not ok then return false, reason end
    local player = action.character
    local L = WTAGarou.Lycanthropy
    if not (L and L.infect) then return false, "no_lycanthropy" end
    if not L.infect(player, nil, "water") then return false, "already_cursed" end
    print("[WTAGarou][Lycanthropy] moonlit tainted water cursed "
        .. tostring((player.getUsername and player:getUsername()) or "player")
        .. " (" .. tostring(reason) .. ")")
    if WTAGarou.Net and WTAGarou.Net.ToClient then
        WTAGarou.Net.ToClient(player, "WaterCurseTriggered", {})
    end
    return true, reason
end

function W.install()
    pcall(require, "TimedActions/ISTakeWaterAction")
    local cls = _G.ISTakeWaterAction
    if not cls or cls._wtagarouWaterWrapped then return false end
    cls._wtagarouWaterWrapped = true
    local origComplete = cls.complete
    if type(origComplete) == "function" then
        function cls:complete(...)
            local res = origComplete(self, ...)
            if not (isClient and isClient()) and not self._wtagarouWaterChecked then
                self._wtagarouWaterChecked = true
                local ok, err = pcall(W.onTakeWaterComplete, self)
                if not ok then print("[WTAGarou][WaterCurse] complete hook failed: " .. tostring(err)) end
            end
            return res
        end
    end
    local origPerform = cls.perform
    if type(origPerform) == "function" then
        function cls:perform(...)
            local res = origPerform(self, ...)
            if not (isClient and isClient()) and not self._wtagarouWaterChecked then
                self._wtagarouWaterChecked = true
                local ok, err = pcall(W.onTakeWaterComplete, self)
                if not ok then print("[WTAGarou][WaterCurse] perform hook failed: " .. tostring(err)) end
            end
            return res
        end
    end
    return true
end

W.install()
if Events then
    if Events.OnGameBoot then Events.OnGameBoot.Add(W.install) end
    if Events.OnGameStart then Events.OnGameStart.Add(W.install) end
    if Events.OnServerStarted then Events.OnServerStarted.Add(W.install) end
end

return W
