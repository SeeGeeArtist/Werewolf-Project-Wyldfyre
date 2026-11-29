-- 0.5.4: host settings at character creation. A banned werewolf trait is not
-- listed, and Werewolf and Cursed Werewolf hide each other once one is picked
-- (the script exclusion is only written on the Cursed side).
require "OptionScreens/CharacterCreationProfession"
require "WTAGarouDefinitions"

local function idOf(trait)
    local ok, t = pcall(function() return trait:getType() end)
    if not ok or not t then return nil end
    return t
end

local function selected(screen, wanted)
    local list = screen.listboxTraitSelected
    if not (list and list.items and wanted) then return false end
    for i = 1, #list.items do
        local item = list.items[i] and list.items[i].item
        if item and idOf(item) == wanted then return true end
    end
    return false
end

local original = CharacterCreationProfession.isTraitEnabled
function CharacterCreationProfession:isTraitEnabled(trait)
    local garou = WTAGarouTraits and WTAGarouTraits.Garou
    local cursed = WTAGarouTraits and WTAGarouTraits.Cursed
    local t = idOf(trait)
    if t ~= nil then
        if garou and t == garou then
            if not WTAGarou.Settings.AllowGarou() then return false end
            if cursed and selected(self, cursed) then return false end
        elseif cursed and t == cursed then
            if not WTAGarou.Settings.AllowCursed() then return false end
            if garou and selected(self, garou) then return false end
        end
    end
    return original(self, trait)
end

-- 0.5.5: the werewolf traits replace the traits they used to be blocked by.
-- Picking one takes these off the selected list (with the points they gave),
-- and they stay hidden while that werewolf trait is picked. A bite does the
-- same for the curse (WTAGarouTraitBundle.lua).
--   Werewolf (Garou): Slow Healer, Light Eater, Weak, Feeble, Obese, Unfit,
--                     Asthmatic, Illiterate, Very Underweight, and (next
--                     update, they conflict with the free Keen Hearing)
--                     Deaf and Hard of Hearing
--   Cursed Werewolf:  Slow Healer, Light Eater, Deaf, Hard of Hearing
-- Matched by the CharacterTrait constant when the game has one, otherwise by
-- the script id ("base:obese"), so a missing constant cannot break the screen.
local REPLACED = {
    garou = {
        {"SLOW_HEALER", "base:slowhealer"}, {"LIGHT_EATER", "base:lighteater"},
        {"WEAK", "base:weak"}, {"FEEBLE", "base:feeble"}, {"OBESE", "base:obese"},
        {"UNFIT", "base:unfit"}, {"ASTHMATIC", "base:asthmatic"},
        {"ILLITERATE", "base:illiterate"}, {"VERY_UNDERWEIGHT", "base:very underweight"},
        {"DEAF", "base:deaf"}, {"HARD_OF_HEARING", "base:hardofhearing"},
    },
    cursed = { {"SLOW_HEALER", "base:slowhealer"}, {"LIGHT_EATER", "base:lighteater"},
        {"DEAF", "base:deaf"}, {"HARD_OF_HEARING", "base:hardofhearing"} },
}

local function same(t, entry)
    if t == nil then return false end
    local T = CharacterTrait
    local const = T and entry[1] and T[entry[1]]
    if const ~= nil and t == const then return true end
    local ok, text = pcall(tostring, t)
    if not ok or type(text) ~= "string" then return false end
    text = string.lower(text)
    return text == entry[2] or text == string.gsub(entry[2], " ", "_")
end

local function kindOf(t)
    local cursed = WTAGarouTraits and WTAGarouTraits.Cursed
    local garou = WTAGarouTraits and WTAGarouTraits.Garou
    if t == nil then return nil end
    if garou and t == garou then return "garou" end
    if cursed and t == cursed then return "cursed" end
    return nil
end

local function replacedBy(screen, t)
    for _, kind in ipairs({"garou", "cursed"}) do
        local trait = WTAGarouTraits and (kind == "garou" and WTAGarouTraits.Garou or WTAGarouTraits.Cursed)
        if trait and selected(screen, trait) then
            for _, entry in ipairs(REPLACED[kind]) do
                if same(t, entry) then return true end
            end
        end
    end
    return false
end

local enabledBefore = CharacterCreationProfession.isTraitEnabled
function CharacterCreationProfession:isTraitEnabled(trait)
    if replacedBy(self, idOf(trait)) then return false end
    return enabledBefore(self, trait)
end

local originalAdd = CharacterCreationProfession.addTrait
function CharacterCreationProfession:addTrait(trait)
    originalAdd(self, trait)
    local kind = kindOf(idOf(trait))
    if not kind then return end
    local list = self.listboxTraitSelected
    if not (list and list.items) then return end
    local removed = false
    for i = #list.items, 1, -1 do
        local item = list.items[i] and list.items[i].item
        local t = item and idOf(item)
        for _, entry in ipairs(REPLACED[kind]) do
            if same(t, entry) then
                local ok, err = pcall(self.removeTrait, self, i)
                if ok then removed = true
                else print("[WTAGarou] could not replace a trait under the werewolf trait: " .. tostring(err)) end
                break
            end
        end
    end
    if removed and self.repopulateTraitLists then self:repopulateTraitLists() end
end
