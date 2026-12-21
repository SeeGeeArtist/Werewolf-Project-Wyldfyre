--[[
    WTAGarou - Startup choice ledger (Next update).

    Respawn and death-recovery mods (Respawn, Respawn Redux, Keep Inventory &
    Respawn and similar) give the player a NEW character object. Wyldfyre keeps
    the Werewolf Startup choices (coat, true form, baseline Rage and their
    locks) in that character's modData, so a respawned character would see the
    Startup panel again and could pick different values.

    This file keeps a small copy of those locked choices OUTSIDE the character,
    in global modData saved with the world, and puts them back when a new
    character is clearly the same person:

      - same account (server) or same local slot (single player), and
      - the same forename and surname as the character the copy was taken
        from, or a creation profession whose name contains "respawn", and
      - the new character carries the same kind of werewolf trait
        (Garou or Cursed), and
      - its own Startup choices are not locked yet.

    A genuinely new character with a different name is NOT touched and gets the
    Startup panel as before. A character that is already locked is never
    changed. Only the Startup choices are copied: Rage, form, infamy, silver
    burns, lycanthropy and every other gameplay value are left to the
    character.

    Search console.txt for: [WTAGarou][Ledger]
]]

require "WTAGarouState"

WTAGarou = WTAGarou or {}
WTAGarou.IdentityLedger = WTAGarou.IdentityLedger or {}
local L = WTAGarou.IdentityLedger

L.MODDATA_KEY = "WTAGarouIdentity"

-- The Startup choices, plain values only. Coat texture is rebuilt from the coat.
L.IDENTITY_FIELDS = {
    "isGarou", "trueForm", "wolfCoat", "identityLocked", "auspice", "auspiceLocked",
    "wolfGearVariant", "crinosTail", "crinosLegs", "glabroHead",
}

local createdAsRespawn = setmetatable({}, {__mode = "k"})

-- A multiplayer client never owns this data: the server answers for it.
local function isMultiplayerClient()
    return isClient and isClient() == true
end

local function store()
    if isMultiplayerClient() then return nil end
    if not (ModData and ModData.getOrCreate) then return nil end
    local ok, t = pcall(ModData.getOrCreate, L.MODDATA_KEY)
    if ok and type(t) == "table" then return t end
    return nil
end

local function keyFor(player)
    if not player then return nil end
    if isServer and isServer() then
        local name
        pcall(function() name = player:getUsername() end)
        if type(name) ~= "string" or name == "" then return nil end
        return "user:" .. name
    end
    local num = 0
    pcall(function() num = player:getPlayerNum() or 0 end)
    return "slot:" .. tostring(num)
end

local function clean(s)
    if type(s) ~= "string" then return nil end
    s = s:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if s == "" then return nil end
    return s
end

local function nameOf(player)
    local first, last
    pcall(function()
        local d = player:getDescriptor()
        first, last = d:getForename(), d:getSurname()
    end)
    first, last = clean(first), clean(last)
    if not first and not last then return nil end
    return (first or "") .. "|" .. (last or "")
end

local function professionLooksLikeRespawn(player)
    local found = false
    pcall(function()
        local prof = player:getDescriptor():getCharacterProfession()
        if not prof then return end
        local name = (prof.getName and prof:getName()) or tostring(prof)
        if type(name) == "string" and name:lower():find("respawn", 1, true) then found = true end
    end)
    return found
end

-- Called when a character object appears. Respawn mods that restore the old
-- occupation afterwards would hide the marker, so it is remembered here.
function L.noteCreated(player)
    if not player then return end
    if professionLooksLikeRespawn(player) then createdAsRespawn[player] = true end
end

local function kindOf(player)
    if WTAGarou.IsGarouProper and WTAGarou.IsGarouProper(player) then return "garou" end
    if WTAGarou.IsCursed and WTAGarou.IsCursed(player) then return "cursed" end
    return nil
end

local function sameCharacter(player, entry)
    local mine = nameOf(player)
    if mine and entry.name and mine == entry.name then return true end
    return createdAsRespawn[player] == true or professionLooksLikeRespawn(player)
end

local function plain(v)
    local t = type(v)
    return t == "string" or t == "boolean" or t == "number"
end

-- Save the current character's locked Startup choices. Safe to call after any
-- change; it does nothing until the identity is locked.
function L.record(player)
    local s = store()
    if not s or not player then return false end
    local key = keyFor(player)
    if not key then return false end
    local d = WTAGarou.GetData(player)
    if not d then return false end
    local kind = kindOf(player)
    local locked = d.identityLocked == true and kind ~= nil
    local declined = d.werewolfOfferDecision == "declined" and kind == nil
    -- Nothing worth keeping yet (for example the Startup panel is still open):
    -- leave an earlier copy alone, it may belong to the character this one replaces.
    if not locked and not declined then return false end
    local entry = s[key]
    local mine = nameOf(player)
    if type(entry) ~= "table" or (entry.name and mine and entry.name ~= mine and not sameCharacter(player, entry)) then
        entry = {}
    end
    if mine then entry.name = mine end
    if locked then
        entry.kind = kind
        entry.locked = true
        for _, f in ipairs(L.IDENTITY_FIELDS) do
            local v = d[f]
            if plain(v) then entry[f] = v else entry[f] = nil end
        end
        entry.declined = nil
    elseif declined then
        entry.declined = true
    end
    s[key] = entry
    return true
end

-- Forget the saved copy (the debug identity reset must really reset).
function L.forget(player)
    local s = store()
    local key = keyFor(player)
    if s and key then s[key] = nil end
end

-- Put locked Startup choices back on a new character that is the same person.
-- Returns true when something was restored.
function L.reconcile(player)
    local s = store()
    if not s or not player then return false end
    if player.isDead and player:isDead() then return false end
    local key = keyFor(player)
    local entry = key and s[key]
    if type(entry) ~= "table" then return false end
    if not sameCharacter(player, entry) then return false end
    local d = WTAGarou.GetData(player)
    if not d then return false end
    local changed = false

    -- A human who said No stays a human: no werewolf offer on the new body.
    if entry.declined and not kindOf(player) and d.werewolfOfferDecision == nil then
        d.werewolfOfferDecision = "declined"
        changed = true
    end

    if entry.locked and d.identityLocked ~= true and kindOf(player) == entry.kind then
        local coatOk = WTAGarou.ValidWolfCoat and WTAGarou.ValidWolfCoat(entry.wolfCoat)
        local formOk = WTAGarou.ValidTrueForm and WTAGarou.ValidTrueForm(entry.trueForm)
        if coatOk and formOk then
            for _, f in ipairs(L.IDENTITY_FIELDS) do
                if entry[f] ~= nil then d[f] = entry[f] end
            end
            d.wolfCoatTexture = WTAGarou.WolfCoats[entry.wolfCoat].path
            if not (WTAGarou.ValidAuspice and WTAGarou.ValidAuspice(entry.auspice)) then
                d.auspice = nil
            end
            d.identityLocked = true
            if d.form == nil or d.form == "Homid" then
                d.form = WTAGarou.BaseForm(d)
                if WTAGarou.ApplyFormBuffs then pcall(WTAGarou.ApplyFormBuffs, player) end
            end
            if WTAGarou.Visual and WTAGarou.Visual.refresh then pcall(WTAGarou.Visual.refresh, player, true) end
            L.restored = (L.restored or 0) + 1
            print("[WTAGarou][Ledger] restored the locked Startup choices (coat " .. tostring(entry.wolfCoat)
                .. ", true form " .. tostring(entry.trueForm) .. ", baseline "
                .. tostring(d.auspiceLocked == true and d.auspice or "unset") .. ") on a respawned character")
            changed = true
        else
            print("[WTAGarou][Ledger] saved Startup choices are not usable (coat " .. tostring(entry.wolfCoat)
                .. ", true form " .. tostring(entry.trueForm) .. "); the Startup panel will open as normal")
        end
    end
    return changed
end

-- ---------------------------------------------------------------------------
-- Selene's pact: an accepted pact comes back with the respawned character.
--
-- A character who accepted Selene's pact carries hidden lycanthropy that has
-- not surfaced yet (source "pact", not revealed). A respawn mod gives the new
-- character empty Wyldfyre data, which would silently drop the pact and the
-- running gestation. When such a character dies, a small copy of the pact is
-- kept here, and put back on the new character if it is the same person (same
-- rule as the Startup choices: same account or slot, same forename and
-- surname or a "respawn" creation profession). The gestation keeps counting
-- from the hour it began, so time spent dead counts.
--
-- A new character with another name never gets it, and then starts clean: the
-- pact can be offered again when it meets the offer conditions. A character
-- that already carries pact data (a respawn mod that restores modData) is left
-- as the mod made it. The dying character's own data is not touched.
-- ---------------------------------------------------------------------------

L.PACT_NOTE_MAX_HOURS = 24 * 7

-- True for a pact gestation that has not surfaced.
function L.hasPactGestation(d)
    return type(d) == "table" and d.lycanActive == true and d.lycanSource == "pact"
        and d.lycanRevealed ~= true
end

local function ownEntry(player, create)
    local s = store()
    local key = keyFor(player)
    if not (s and key) then return nil end
    local entry = s[key]
    local mine = nameOf(player)
    if type(entry) ~= "table" or (entry.name and mine and entry.name ~= mine and not sameCharacter(player, entry)) then
        if not create then return nil end
        entry = {}
    end
    if create then
        if mine then entry.name = mine end
        s[key] = entry
    end
    return entry
end

-- Called when a character dies. Copies a running pact gestation for the next
-- character of the same person; an older copy is dropped when this death has
-- none. Returns true when a copy was kept.
function L.notePactDeath(player, hours)
    if not player then return false end
    local d = WTAGarou.GetData(player)
    if not L.hasPactGestation(d) then
        local old = ownEntry(player, false)
        if old then old.pact, old.pactDiedAt = nil, nil end
        return false
    end
    local entry = ownEntry(player, true)
    if not entry then return false end
    entry.pact = { at = tonumber(d.lycanAt), hours = tonumber(d.lycanHours), progress = tonumber(d.lycanProgress) }
    entry.pactDiedAt = tonumber(hours) or 0
    print("[WTAGarou][Ledger] a Selene's pact gestation was copied at death for the next character")
    return true
end

-- Called on a living human. Puts a copied pact gestation back. Returns true
-- when the pact was restored (the caller then purges Knox and syncs).
function L.reconcilePact(player, d, hours)
    local entry = player and ownEntry(player, false)
    if type(entry) ~= "table" or type(entry.pact) ~= "table" then return false end
    if not sameCharacter(player, entry) then return false end
    d = d or WTAGarou.GetData(player)
    if not d then return false end
    local saved, diedAt = entry.pact, tonumber(entry.pactDiedAt) or 0
    if (tonumber(hours) or 0) - diedAt > L.PACT_NOTE_MAX_HOURS then
        entry.pact, entry.pactDiedAt = nil, nil
        return false
    end
    -- Whatever the new character already carries wins: a respawn mod that
    -- restored modData, a decision it made, a bite, or the Garou trait.
    entry.pact, entry.pactDiedAt = nil, nil
    if d.lycanActive or d.knoxPactDecision ~= nil then return false end
    if WTAGarou.HasGarouTraitRaw and WTAGarou.HasGarouTraitRaw(player) then return false end
    if WTAGarou.HasCursedTraitRaw and WTAGarou.HasCursedTraitRaw(player) then return false end
    d.lycanActive, d.lycanRevealed, d.lycanSource = true, nil, "pact"
    d.lycanAt, d.lycanHours, d.lycanProgress = saved.at, saved.hours, saved.progress
    d.cursedInit = nil
    d.knoxPactDecision = "accepted"
    L.pactRestored = (L.pactRestored or 0) + 1
    print("[WTAGarou][Ledger] restored the accepted Selene's pact and its gestation on a respawned character")
    return true
end

if Events and Events.OnCreatePlayer then
    Events.OnCreatePlayer.Add(function(_, player) L.noteCreated(player) end)
end

return L
