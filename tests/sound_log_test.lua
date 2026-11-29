-- Next update: world-sound logger (log only). Mocked; never run in game.
local root = arg[1] or "."
local checks = 0
local function check(v, why) checks = checks + 1; if not v then error("FAIL: " .. why, 2) end end
local printed = {}
print = function(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring((select(i, ...))) end printed[#printed+1] = table.concat(t, " ") end
local function lines(pattern) local n = 0 for _, l in ipairs(printed) do if l:find(pattern) then n = n + 1 end end return n end

local clock = 1000
getTimestampMs = function() return clock * 1000 end
local handlers = {}
Events = { OnWorldSound = { Add = function(fn) handlers[fn] = true end, Remove = function(fn) handlers[fn] = nil end } }
local function handlerCount() local n = 0 for _ in pairs(handlers) do n = n + 1 end return n end

local me = { x = 100, y = 100, dead = false }
function me:getX() return self.x end
function me:getY() return self.y end
function me:isDead() return self.dead end
function me:getPlayerNum() return 0 end
function me:getDetectionRange() return 6.5 end
local traits = { keen = true }
function me:hasTrait(t) return traits[t] == true end
CharacterTrait = { KEEN_HEARING = "keen", DEAF = "deaf" } -- HARD_OF_HEARING deliberately missing
getNumActivePlayers = function() return 1 end
getSpecificPlayer = function(i) return i == 0 and me or nil end
local zed, other = { kind = "IsoZombie" }, { kind = "IsoPlayer" }
instanceof = function(o, name) return type(o) == "table" and o.kind == name end

dofile(root .. "/42/media/lua/client/WTAGarouSoundLog.lua")
local SL = WTAGarou.SoundLog

check(SL.enabled == false and handlerCount() == 0, "off by default, no handler registered")
SL.onSound(100, 100, 0, 30, 30, nil)
check(SL.total == 0, "a sound while off is ignored")

-- classify
check(SL.classify(nil, me) == "none", "nil source is none")
check(SL.classify(me, me) == "self", "own sound is self")
check(SL.classify(zed, me) == "zombie", "zombie source")
check(SL.classify(other, me) == "player", "other player source")
check(SL.classify("IsoFoo@1234", me):find("^other:"), "unknown source falls back to a trimmed name")

-- start registers one handler and prints the header
check(SL.start() == true and SL.enabled and handlerCount() == 1, "start registers the handler")
check(SL.start() == false and handlerCount() == 1, "second start does nothing")
check(lines("detection range 6.50 tiles; keen=true hardOfHearing=false deaf=false") == 1, "header shows range and trait state, missing constant counts as false")

-- distance filter: a sound whose radius does not reach the player is not counted
SL.onSound(200, 100, 0, 30, 30, zed)
check(SL.total == 0, "out of range sound is ignored")
SL.onSound(110, 100, 0, 30, 20, zed)
SL.onSound(120, 100, 0, 30, 20, zed)
SL.onSound(105, 100, 0, 30, 20, zed)
check(SL.total == 3, "in range sounds counted")
check(lines("new: zombie") == 1, "first of a bucket prints once")
local b = SL.buckets["zombie|30|20"]
check(b and b.count == 3 and b.dmin == 5 and b.dmax == 20, "bucket count, nearest and farthest")
SL.onSound(100, 103, 0, 90, 90, nil)
check(SL.buckets["none|90|90"] and lines("new: none") == 1, "a different radius and volume is a new bucket")

-- dead players are skipped
me.dead = true
SL.onSound(100, 100, 0, 50, 50, zed)
check(SL.buckets["zombie|50|50"] == nil, "dead player hears nothing")
me.dead = false

-- automatic summary after 60 s, biggest radius first
local before = lines("summary:")
clock = clock + 61
SL.onSound(101, 100, 0, 30, 20, zed)
check(lines("summary:") == before + 1, "summary prints after 60 s")
local firstRow
for i, l in ipairs(printed) do if l:find("radius  90 volume  90", 1, true) then firstRow = i end end
check(firstRow ~= nil, "summary lists the biggest radius row")
local rows = SL.summary()
check(rows[1].radius == 90 and rows[2].radius == 30, "summary sorted biggest radius first")

-- row cap
for i = 1, 40 do SL.record("zombie", 100 + i, 5, 1) end
SL.summary()
check(lines("smaller rows not shown") >= 1, "long tables are trimmed")

-- stop prints a final summary and removes the handler
local s2 = lines("summary:")
check(SL.stop() == true and not SL.enabled and handlerCount() == 0, "stop removes the handler")
check(lines("summary:") == s2 + 1, "stop prints a final summary")
check(SL.stop() == false, "stop twice does nothing")
check(SL.toggle() == true and handlerCount() == 1 and SL.total == 0, "toggle starts a fresh session")
SL.toggle()

-- panel and chat wiring
local dbg = assert(io.open(root .. "/42/media/lua/client/WTAGarouDebug.lua")):read("*a")
check(dbg:find('require "WTAGarouSoundLog"', 1, true) and dbg:find('cmd == "soundlog"', 1, true), "debug command wired")
local panel = assert(io.open(root .. "/42/media/lua/client/WTAGarouTestPanel.lua")):read("*a")
check(panel:find('"soundlog summary"', 1, true), "panel button wired")

io.write(string.format("PASS: %d sound log assertions.\n", checks))
