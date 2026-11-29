--[[
    WTAGarou - the shift yell (next update)

    A shift channel started at Resolve level 0 (before level 1) has a chance
    to make a yell the server hears. The server rolls ONCE when it accepts the
    channel (Y.begin). On a hit the yell goes off at a random point inside the
    channel (Y.step, called from the Rage update):
      - a world sound with the manual shout's radius: addSound(player, x, y, z,
        radius, radius), run on the server (or in single player, which runs the
        same file). Zombies react to it like a Q shout.
      - a "ShiftYell" command to the shifter's client, which plays the
        audible part (the form's roar or bark, or the human shout) through its
        own emitter, so nearby players hear it.
    Voice choice follows the channel voice (client/WTAGarouShiftSounds.lua):
    Crinos involved -> Crinos roar, currently Lupus/Hispo -> that form's bark,
    otherwise the human "Hey". Cursed and Garou alike. A cancelled channel
    drops a yell that has not gone off yet. Config: WTAGarou.ShiftYell.
]]
WTAGarou = WTAGarou or {}
WTAGarou.ShiftYell = WTAGarou.ShiftYell or {}
local Y = WTAGarou.ShiftYell

Y.pending = Y.pending or setmetatable({}, { __mode = "k" })   -- [player] = { at, current, target }

function Y.random()
    if ZombRand then return ZombRand(1000) / 1000 end
    return math.random()
end

local function nowSeconds()
    if WTAGarou.NowSeconds then return WTAGarou.NowSeconds() end
    return os.time()
end

-- Same split as the channel voice (SS.voiceKind), so the yell and the grunts
-- always agree: returns { kind, form, radius, sound, text }.
function Y.profile(current, target)
    local kind = "human"
    local form = nil
    if target == "Crinos" or current == "Crinos" then
        kind, form = "crinos", "Crinos"
    elseif current == "Lupus" or current == "Hispo" then
        kind, form = "wolf", current
    end
    local cfg = WTAGarou.ShiftYell or {}
    if kind == "human" then
        return { kind = kind, radius = tonumber(cfg.HUMAN_RADIUS) or 30, text = cfg.HUMAN_TEXT or "Hey!" }
    end
    local voice = (WTAGarou.Voice or {})[form] or {}
    return { kind = kind, form = form, radius = tonumber(voice.radiusStanding) or 30,
             sound = voice.standing, text = voice.textStanding }
end

-- True when a channel at this Resolve level rolls for a yell.
function Y.eligible(level)
    local cfg = WTAGarou.ShiftYell or {}
    return (tonumber(level) or 0) <= (tonumber(cfg.MAX_RESOLVE_LEVEL) or 0)
end

-- Roll for one accepted channel. Returns true when a yell is now scheduled.
function Y.begin(player, level, seconds, current, target)
    Y.pending[player] = nil
    if not player or not Y.eligible(level) then return false end
    local cfg = WTAGarou.ShiftYell or {}
    if Y.random() >= (tonumber(cfg.CHANCE) or 0) then return false end
    local lo = tonumber(cfg.EARLIEST) or 0.2
    local hi = math.max(lo, tonumber(cfg.LATEST) or 0.8)
    local when = nowSeconds() + (tonumber(seconds) or 0) * (lo + Y.random() * (hi - lo))
    Y.pending[player] = { at = when, current = current, target = target }
    return true
end

function Y.cancel(player)
    if player then Y.pending[player] = nil end
end

-- Fire a due yell. Returns true when one went off.
function Y.step(player, now)
    local p = Y.pending[player]
    if not p then return false end
    now = now or nowSeconds()
    if now < p.at then return false end
    Y.pending[player] = nil
    if not player or (player.isDead and player:isDead()) then return false end
    local prof = Y.profile(p.current, p.target)
    local ok, err = true, nil
    if addSound and player.getX then
        ok, err = pcall(addSound, player, player:getX(), player:getY(), player:getZ(), prof.radius, prof.radius)
        if not ok then print("[WTAGarou][ShiftYell] world sound failed: " .. tostring(err)) end
    end
    if WTAGarou.Net and WTAGarou.Net.ToClient then
        WTAGarou.Net.ToClient(player, "ShiftYell", { kind = prof.kind, form = prof.form,
            sound = prof.sound, text = prof.text, radius = prof.radius })
    end
    print(string.format("[WTAGarou][ShiftYell] %s yell, radius %d (%s -> %s)", prof.kind, prof.radius,
        tostring(p.current), tostring(p.target)))
    return true
end

return Y
