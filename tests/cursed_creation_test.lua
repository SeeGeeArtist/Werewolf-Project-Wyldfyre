-- 0.5.5: Slow Healer / Light Eater do not block Cursed Werewolf at creation;
-- picking the curse replaces them. Mocks the vanilla creation screen's
-- selected list, addTrait and removeTrait (CharacterCreationProfession.lua).
local root = arg[1] or "."
local checks = 0
local function check(v, why) checks = checks + 1; if not v then error("FAIL: " .. why, 2) end end
function require(_) end
-- WEAK has a constant; OBESE etc. are left out to exercise the script-id fallback.
CharacterTrait = { SLOW_HEALER = "base:slowhealer", LIGHT_EATER = "base:lighteater", FAST_HEALER = "base:fasthealer", WEAK = "base:weak" }
WTAGarouTraits = { Garou = "wtagarou:garou", Cursed = "wtagarou:cursed" }
WTAGarou = { Settings = { AllowGarou = function() return true end, AllowCursed = function() return true end } }
local function def(id, cost, granted)
    return { id = id, cost = cost, granted = granted or {}, getType = function(s) return s.id end,
        getCost = function(s) return s.cost end, getLabel = function(s) return s.id end }
end
local defs = { slow = def("base:slowhealer", -6), light = def("base:lighteater", -4),
    cursed = def("wtagarou:cursed", -2, { "base:fasthealer" }), fast = def("base:fasthealer", 6) }
CharacterCreationProfession = {}
function CharacterCreationProfession:isTraitEnabled() return true end
function CharacterCreationProfession:addTrait(trait)
    self.pointToSpend = self.pointToSpend - trait:getCost()
    table.insert(self.listboxTraitSelected.items, { item = trait })
    for _, g in ipairs(trait.granted) do table.insert(self.listboxTraitSelected.items, { item = defs.fast, free = true }) end
end
function CharacterCreationProfession:removeTrait(i)
    local t = self.listboxTraitSelected.items[i].item
    table.remove(self.listboxTraitSelected.items, i)
    self.pointToSpend = self.pointToSpend + t:getCost()
end
function CharacterCreationProfession:repopulateTraitLists() self.repop = (self.repop or 0) + 1 end
dofile(root .. "/42/media/lua/client/WTAGarouTraitSettings.lua")

local function screen() return setmetatable({ pointToSpend = 0, listboxTraitSelected = { items = {} } },
    { __index = CharacterCreationProfession }) end
local f
local function has(s, id) for _, e in ipairs(s.listboxTraitSelected.items) do if e.item.id == id then return true end end return false end

local s = screen()
s:addTrait(defs.slow); s:addTrait(defs.light)
check(s.pointToSpend == 10, "slow healer and light eater gave their points")
check(s:isTraitEnabled(defs.cursed), "the curse is still offered with Slow Healer and Light Eater picked")
s:addTrait(defs.cursed)
check(has(s, "wtagarou:cursed") and has(s, "base:fasthealer"), "curse and Fast Healer picked")
check(not has(s, "base:slowhealer") and not has(s, "base:lighteater"), "the curse replaced Slow Healer and Light Eater")
check(s.pointToSpend == 2, "their points went back; only the curse's 2 remain")
check(s.repop == 1, "lists refreshed after the replacement")

defs.garou = def("wtagarou:garou", 8, { "base:fasthealer" })
local w = screen()
w:addTrait(defs.slow); w:addTrait(defs.light)
check(w:isTraitEnabled(defs.garou), "Werewolf is still offered with Slow Healer and Light Eater picked")
w:addTrait(defs.garou)
check(has(w, "wtagarou:garou") and not has(w, "base:slowhealer") and not has(w, "base:lighteater"),
    "Werewolf replaced Slow Healer and Light Eater")
check(w.pointToSpend == -8, "their points went back; Werewolf costs 8")
f = io.open(root .. "/42/media/scripts/characters/wtagarou_traits.txt"); local gtxt = f:read("*a"); f:close()
check(not gtxt:find("MutuallyExclusiveTraits", 1, true), "Garou script blocks nothing; the screen replaces instead")
-- every trait that used to block Werewolf is replaced, matched by constant or by script id
local w2 = screen()
local old = { def("base:weak", -5), def("base:feeble", -2), def("base:obese", -10), def("base:unfit", -10),
    def("base:asthmatic", -5), def("base:illiterate", -8), def("base:very underweight", -10), def("base:slowhealer", -6) }
for _, d in ipairs(old) do
    check(w2:isTraitEnabled(defs.garou), "Werewolf still offered after " .. d.id)
    w2:addTrait(d)
end
w2:addTrait(defs.garou)
for _, d in ipairs(old) do
    check(not has(w2, d.id), "Werewolf replaced " .. d.id)
    check(not w2:isTraitEnabled(d), d.id .. " stays hidden while Werewolf is picked")
end
check(w2.pointToSpend == -8, "all their points went back")
check(w2:isTraitEnabled(defs.garou) == true, "Werewolf itself still enabled")
-- the curse only replaces Slow Healer / Light Eater
local c2 = screen()
c2:addTrait(old[1]); c2:addTrait(defs.cursed)
check(has(c2, "base:weak"), "the curse leaves Weak alone")

local g = screen()
g:addTrait(defs.slow); g:addTrait(defs.fast)
check(has(g, "base:slowhealer"), "other traits are untouched")

f = io.open(root .. "/42/media/scripts/characters/wtagarou_cursed_trait.txt"); local txt = f:read("*a"); f:close()
check(txt:find("MutuallyExclusiveTraits = wtagarou:garou,", 1, true) and not txt:find("base:slowhealer;", 1, true),
    "script no longer excludes Slow Healer / Light Eater")

-- Next update: Keen Hearing bundle, so Deaf and Hard of Hearing are replaced too.
for _, kind in ipairs({ "garou", "cursed" }) do
    local scr = screen()
    local deaf, hoh = def("base:deaf", -4), def("base:hardofhearing", -2)
    scr:addTrait(deaf); scr:addTrait(hoh)
    check(scr:isTraitEnabled(defs[kind]), kind .. " is still offered with Deaf and Hard of Hearing picked")
    scr:addTrait(defs[kind])
    check(not has(scr, "base:deaf") and not has(scr, "base:hardofhearing"), kind .. " replaced Deaf and Hard of Hearing")
    check(not scr:isTraitEnabled(deaf) and not scr:isTraitEnabled(hoh), "Deaf and Hard of Hearing stay hidden with " .. kind)
end
-- Script files: Keen Hearing granted by both, costs as agreed.
local function slurp(name) local fh = io.open(root .. "/42/media/scripts/characters/" .. name); local t = fh:read("*a"); fh:close(); return t end
local gs, cs = slurp("wtagarou_traits.txt"), slurp("wtagarou_cursed_trait.txt")
check(gs:find("GrantedTraits = base:fasthealer;base:heartyappetite;base:nightvision;base:keenhearing", 1, true), "Werewolf script grants Keen Hearing")
check(cs:find("GrantedTraits = base:fasthealer;base:heartyappetite;base:nightvision;base:keenhearing", 1, true), "Cursed script grants Keen Hearing")
check(gs:find("Cost = 8,", 1, true), "Werewolf cost is still 8")
check(cs:find("Cost = -2,", 1, true) and not cs:find("Cost = -4", 1, true), "Cursed refund is 2")
print(string.format("PASS: %d cursed creation assertions.", checks))
