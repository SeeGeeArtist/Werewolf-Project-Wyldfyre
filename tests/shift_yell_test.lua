-- Next update: Resolve-0 shift yell (server world sound + client audio), the
-- beast channel voice rolled at random, and the locked cursed first shift.
-- Lua 5.1 mocks shaped like the engine; tests our flow, not the game.
local root = assert(arg[1], "supply WTAGarou directory")
package.path = root .. "/42/media/lua/shared/?.lua;" .. package.path
local checks = 0
local function check(ok, message) checks = checks + 1; if not ok then error("FAIL: " .. message, 2) end end

local clock = 1000
getTimestampMs = function() return clock * 1000 end
getTimestamp = function() return math.floor(clock) end
isClient = function() return false end
isServer = function() return true end
Events = setmetatable({}, { __index = function(t, k)
    t[k] = { Add = function() end }; return t[k] end })
require "WTAGarouDefinitions"
dofile(root .. "/42/media/lua/shared/WTAGarouShiftYell.lua")
local Y = WTAGarou.ShiftYell

local sounds, sent = {}, {}
addSound = function(src, x, y, z, r, v) table.insert(sounds, { src = src, x = x, y = y, z = z, r = r, v = v }) end
WTAGarou.Net = { ToClient = function(p, cmd, args) table.insert(sent, { p = p, cmd = cmd, args = args }) end }

local function newPlayer()
    local p = { dead = false }
    function p:getX() return 10.5 end
    function p:getY() return 20.5 end
    function p:getZ() return 0 end
    function p:isDead() return self.dead end
    return p
end

-- Config and profiles ---------------------------------------------------------
check(Y.MAX_RESOLVE_LEVEL == 0 and Y.CHANCE > 0 and Y.CHANCE < 1, "config: level 0 only, a real chance")
check(Y.eligible(0) and not Y.eligible(1) and not Y.eligible(10), "eligible at Resolve 0, not at 1 and above")
local human = Y.profile("Homid", "Glabro")
check(human.kind == "human" and human.radius == 30 and human.sound == nil, "human yell: 30 tiles (the manual shout 'Hey')")
check(Y.profile("Glabro", "Hispo").kind == "human", "Glabro/Homid shifting to Hispo is still a human voice")
local crinos = Y.profile("Homid", "Crinos")
check(crinos.kind == "crinos" and crinos.radius == 45 and crinos.sound == "WTAGarou_CrinosRoar", "into Crinos: roar, 45 tiles")
check(Y.profile("Crinos", "Homid").radius == 45, "out of Crinos: roar, 45 tiles")
local hispo = Y.profile("Hispo", "Homid")
check(hispo.kind == "wolf" and hispo.form == "Hispo" and hispo.radius == 30 and hispo.sound == "WTAGarou_HispoBark", "from Hispo: bark, 30 tiles")
local lupus = Y.profile("Lupus", "Homid")
check(lupus.radius == 20 and lupus.sound == "WTAGarou_WolfBark", "from Lupus: bark, 20 tiles")
for _, f in ipairs({ "Lupus", "Hispo", "Crinos" }) do
    check(Y.profile(f, "Homid").radius == WTAGarou.Voice[f].radiusStanding, f .. " yell radius = the Q shout radius")
end

-- Roll: gated by Resolve, by chance; scheduled inside the channel ------------------
local p = newPlayer()
Y.random = function() return 0.0 end
check(Y.begin(p, 1, 3, "Homid", "Crinos") == false and Y.pending[p] == nil, "Resolve 1: no roll at all")
Y.random = function() return 0.99 end
check(Y.begin(p, 0, 3, "Homid", "Crinos") == false and Y.pending[p] == nil, "Resolve 0, a bad roll: no yell")
local seq = { 0.0, 0.5 }   -- hit, then the middle of the window
local i = 0
Y.random = function() i = i + 1; return seq[i] or 0.5 end
check(Y.begin(p, 0, 4, "Homid", "Crinos") == true and Y.pending[p], "Resolve 0, a good roll: scheduled")
local expect = 1000 + 4 * (Y.EARLIEST + 0.5 * (Y.LATEST - Y.EARLIEST))
check(math.abs(Y.pending[p].at - expect) < 1e-6, "the yell is set inside the channel (" .. tostring(Y.pending[p].at) .. ")")
check(Y.pending[p].at > 1000 and Y.pending[p].at < 1004, "never at the very start or after the channel ends")

-- Step: waits, then fires once with world sound + client command -----------------
check(Y.step(p, 1000.1) == false and #sounds == 0 and #sent == 0, "not yet")
clock = Y.pending[p].at + 0.01
check(Y.step(p) == true, "fires when due")
check(#sounds == 1 and sounds[1].r == 45 and sounds[1].v == 45 and sounds[1].src == p
    and sounds[1].x == 10.5 and sounds[1].y == 20.5, "server world sound: radius 45 (Crinos Q roar), volume = radius")
check(#sent == 1 and sent[1].cmd == "ShiftYell" and sent[1].p == p and sent[1].args.kind == "crinos"
    and sent[1].args.sound == "WTAGarou_CrinosRoar" and sent[1].args.radius == 45, "client told what to play")
check(Y.step(p) == false and #sounds == 1, "once only")

-- Human yell: 30 tiles, no beast sound ------------------------------------------------
Y.random = function() return 0 end
check(Y.begin(p, 0, 3, "Homid", "Glabro"), "human channel rolled")
clock = clock + 10
Y.step(p)
check(sounds[2].r == 30 and sent[2].args.kind == "human" and sent[2].args.sound == nil, "human yell: 30 tiles")

-- Cancel drops it; a dead player makes no sound ----------------------------------------
Y.begin(p, 0, 3, "Hispo", "Homid"); Y.cancel(p)
clock = clock + 10
check(Y.step(p) == false and #sounds == 2, "a cancelled channel drops its yell")
Y.begin(p, 0, 3, "Hispo", "Homid"); p.dead = true; clock = clock + 10
check(Y.step(p) == false and #sounds == 2, "a dead player does not yell")
p.dead = false
-- A broken addSound cannot break the tick
addSound = function() error("no world") end
Y.begin(p, 0, 3, "Hispo", "Homid"); clock = clock + 10
check(Y.step(p) == true, "addSound failure is swallowed")
addSound = nil
Y.begin(p, 0, 3, "Lupus", "Homid"); clock = clock + 10
check(Y.step(p) == true, "no addSound at all is survivable")

-- Client: the beast voice is rolled, not immediate -------------------------------------------
dofile(root .. "/42/media/lua/client/WTAGarouShiftSounds.lua")
local SS = WTAGarou.ShiftSoundsRuntime
local function newVoicePlayer(id)
    local q = { id = id, played = {}, said = {}, called = 0 }
    function q:getOnlineID() return self.id end
    function q:Say(t) table.insert(self.said, t) end
    function q:Callout(b) self.called = self.called + 1 end
    function q:getEmitter()
        local me = self
        return { playSound = function(_, name) table.insert(me.played, name); return #me.played end,
                 stopSound = function() end, stopSoundByName = function() end }
    end
    return q
end
local function count(q, name) local n = 0; for _, v in ipairs(q.played) do if v == name then n = n + 1 end end; return n end
WTAGarou.GetData = function() return { form = "Homid" } end
local q = newVoicePlayer(7)
SS.random = function() return 0.0 end     -- every roll hits
SS.onChannelStart(q, "Crinos")
check(count(q, "WTAGarou_CrinosShiftStart") == 0, "Crinos voice is NOT played at channel start")
SS.onChannelTick(q)
check(count(q, "WTAGarou_CrinosShiftStart") == 0, "...nor before the first delay")
clock = clock + 0.35
SS.onChannelTick(q)
check(count(q, "WTAGarou_CrinosShiftStart") == 1, "a roll after the first delay plays it")
for _ = 1, 8 do clock = clock + 0.5; SS.onChannelTick(q) end
check(count(q, "WTAGarou_CrinosShiftStart") == 1, "the 5.9 s Crinos clip is never restarted inside its gap")
SS.onChannelEnd(q, false)

-- A losing roll plays nothing, however long the channel
local q2 = newVoicePlayer(8)
SS.random = function() return 0.99 end
SS.onChannelStart(q2, "Crinos")
for _ = 1, 20 do clock = clock + 0.5; SS.onChannelTick(q2) end
check(count(q2, "WTAGarou_CrinosShiftStart") == 0, "no hit, no grunt: random, not guaranteed")
SS.onChannelEnd(q2, false)

-- Wolf voice: its own growl, quiet, spaced by its gap
WTAGarou.GetData = function() return { form = "Hispo" } end
local q3 = newVoicePlayer(9)
SS.random = function() return 0.0 end
SS.onChannelStart(q3, "Homid")
check(#q3.played == 1 and q3.played[1] == "WTAGarou_FormShift", "wolf channel opens with only the rustle bed")
clock = clock + 0.4; SS.onChannelTick(q3)
local growls = #q3.played - 1
check(growls >= 1 and q3.played[#q3.played] == WTAGarou.SilverCue.BY_FORM.Hispo, "a wolf growl lands after a roll")
local before = #q3.played
clock = clock + 0.5; SS.onChannelTick(q3)
check(#q3.played == before, "wolf growls keep a minimum gap")
clock = clock + 1.5; SS.onChannelTick(q3)
check(#q3.played == before + 1, "...then the next roll can grunt again")
SS.onChannelEnd(q3, false)

-- Human voice is unchanged: plays at the start
WTAGarou.GetData = function() return { form = "Homid" } end
local voiced = 0
local q4 = newVoicePlayer(10)
function q4:transmitPlayerVoiceSound(s) voiced = voiced + 1; return 1 end
SS.onChannelStart(q4, "Glabro")
check(voiced == 1, "the human pain voice still opens the channel")
SS.onChannelEnd(q4, false)

-- Audible yell on the client ------------------------------------------------------------------
local q5 = newVoicePlayer(11)
SS.onYell(q5, { kind = "crinos", sound = "WTAGarou_CrinosRoar", text = "*RAAARGH!*" })
check(count(q5, "WTAGarou_CrinosRoar") == 1 and q5.said[1] == "*RAAARGH!*", "beast yell plays the roar and shows the text")
SS.onYell(q5, { kind = "human", text = "Hey!" })
check(q5.called == 1 and count(q5, "WTAGarou_CrinosRoar") == 1, "human yell is the character's own shout")
check(SS.onYell(nil, {}) == nil and SS.onYell(q5, nil) == nil, "bad input is ignored")

print(string.format("PASS: %d shift yell / beast voice checks.", checks))
