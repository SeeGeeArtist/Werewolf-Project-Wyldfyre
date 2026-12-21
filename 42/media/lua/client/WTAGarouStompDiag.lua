-- Log only (Dec 2): why does a highlighted downed zombie lose its highlight when a stomp
-- starts in a big form (Hispo, Crinos)? While a local wolf-form player is aiming at the floor,
-- or for 1.2 s after that stops, this prints (at most every 0.1 s, 250 lines per session)
-- the player's position, facing, state and the nearest downed zombie: distance, bearing
-- off the facing, and whether the zombie is still on the floor. It never changes game state.
-- Console lines start with [WTAGarou][StompDiag].
if not (WTAGarou and Events and Events.OnPlayerUpdate) then return end

local Diag = { lines = 0, maxLines = 250, last = 0, lastFloor = false, holdUntil = 0, lastState = nil }
WTAGarou.StompDiag = Diag

-- Dec 2 late: Homid is logged too, so a human stomp can be compared line for line with a wolf stomp.
local WOLF = { Lupus = true, Hispo = true, Crinos = true, Glabro = true, Homid = true }

local function nowMs()
    if getTimestampMs then return getTimestampMs() end
    return math.floor(os.clock() * 1000)
end

local function nearestDowned(player)
    local cell = getCell and getCell()
    local list = cell and cell.getZombieList and cell:getZombieList()
    if not list then return nil end
    local px, py = player:getX(), player:getY()
    local best, bestD
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z and z.isOnFloor and z:isOnFloor() and not (z.isDead and z:isDead()) then
            local dx, dy = z:getX() - px, z:getY() - py
            local d = math.sqrt(dx * dx + dy * dy)
            if d < 4 and (not bestD or d < bestD) then best, bestD = z, d end
        end
    end
    return best, bestD
end

local function describe(player, floorNow)
    local fx, fy = 0, 0
    local fwd = player.getForwardDirection and player:getForwardDirection()
    if fwd then fx, fy = fwd:getX(), fwd:getY() end
    local z, d = nearestDowned(player)
    local zs = "no downed zombie within 4"
    if z then
        local dx, dy = z:getX() - player:getX(), z:getY() - player:getY()
        local len = math.sqrt(dx * dx + dy * dy)
        local fl = math.sqrt(fx * fx + fy * fy)
        local bearing = "?"
        if len > 0.001 and fl > 0.001 then
            local c = (dx * fx + dy * fy) / (len * fl)
            bearing = string.format("%.0f", math.deg(math.acos(math.max(-1, math.min(1, c)))))
        end
        -- Which way the body lies, measured against the player's facing: 0 or 180 = lying
        -- along the facing line, 90 = lying across it (the case that misses).
        local body = "?"
        local zf = z.getForwardDirection and z:getForwardDirection()
        if zf then
            local zl = math.sqrt(zf:getX() * zf:getX() + zf:getY() * zf:getY())
            if zl > 0.001 and fl > 0.001 then
                local c = (zf:getX() * fx + zf:getY() * fy) / (zl * fl)
                body = string.format("%.0f", math.deg(math.acos(math.max(-1, math.min(1, c)))))
            end
        end
        zs = string.format("downed zombie dist=%.2f off-facing=%s deg body-vs-facing=%s deg onFloor=%s", d, bearing, body, tostring(z:isOnFloor()))
    end
    local state = player.getCurrentState and player:getCurrentState()
    state = state and tostring(state):gsub("^.*%.", "") or "?"
    local data = player:getModData()
    local form = data and data.WTAGarou and data.WTAGarou.form or "Homid"
    -- The engine only leaves aim-at-floor alone while one of these is true (it clears or
    -- re-sets it from the valid-target search otherwise), so they are worth seeing.
    local function flag(name)
        local ok, v = pcall(function() return player:getVariableBoolean(name) end)
        return ok and (v and "1" or "0") or "?"
    end
    local flags = string.format("StompAnim=%s ShoveAnim=%s AttackAnim=%s bDoStomp=%s", flag("StompAnim"), flag("ShoveAnim"), flag("AttackAnim"), flag("bDoStomp"))
    return string.format("form=%s aimAtFloor=%s state=%s pos=(%.2f,%.2f) facing=(%.2f,%.2f) shove=%s %s | %s",
        form, tostring(floorNow), state, player:getX(), player:getY(), fx, fy,
        tostring(player.isDoShove and player:isDoShove()), flags, zs)
end

function Diag.tick(player)
    if Diag.lines >= Diag.maxLines then return end
    if not (WTAGarou.Diagnostics and WTAGarou.Diagnostics.STOMP == true) then return end  -- Dec 2 night: off
    local ok, err = pcall(function()
        if not (player and player.isLocalPlayer and player:isLocalPlayer()) then return end
        local data = player:getModData()
        local form = data and data.WTAGarou and data.WTAGarou.form or "Homid"
        if not WOLF[form] then return end
        local floorNow = player.isAimAtFloor and player:isAimAtFloor() or false
        local t = nowMs()
        local changed = floorNow ~= Diag.lastFloor
        if floorNow then Diag.holdUntil = t + 1200 end
        if floorNow or t < Diag.holdUntil then
            if changed or t - Diag.last >= 100 then
                Diag.last = t
                Diag.lines = Diag.lines + 1
                print("[WTAGarou][StompDiag] " .. (changed and (floorNow and "AIM AT FLOOR BEGINS " or "AIM AT FLOOR ENDS ") or "") .. describe(player, floorNow))
            end
        end
        Diag.lastFloor = floorNow
    end)
    if not ok and not Diag.warned then
        Diag.warned = true
        print("[WTAGarou][StompDiag] unavailable: " .. tostring(err))
    end
end

Events.OnPlayerUpdate.Add(Diag.tick)

-- Dec 2 (log only): ground speed per gait. Wolf movement is animation root motion, so a
-- sprint that is slower than it should be shows up here as tiles per second. Once a second,
-- while the local wolf-form player moves, this prints the form, the gait and the distance
-- covered in that second (300 lines per session). Sprint should read clearly above run.
local Speed = { lines = 0, maxLines = 300, t0 = nil, x0 = 0, y0 = 0, gait = nil, form = nil }
WTAGarou.SpeedDiag = Speed

local function gaitOf(player)
    if player.isSprinting and player:isSprinting() then return "sprint" end
    if player.isRunning and player:isRunning() then return "run" end
    if player.isSneaking and player:isSneaking() then return "sneak" end
    return "walk"
end

function Speed.tick(player)
    if Speed.lines >= Speed.maxLines then return end
    if WTAGarou.Diagnostics and WTAGarou.Diagnostics.SPEED == false then return end
    local ok, err = pcall(function()
        if not (player and player.isLocalPlayer and player:isLocalPlayer()) then return end
        local data = player:getModData()
        local form = data and data.WTAGarou and data.WTAGarou.form or "Homid"
        if not WOLF[form] then Speed.t0 = nil return end
        local t = nowMs()
        local g = gaitOf(player)
        local x, y = player:getX(), player:getY()
        if not Speed.t0 or g ~= Speed.gait or form ~= Speed.form then
            Speed.t0, Speed.x0, Speed.y0, Speed.gait, Speed.form = t, x, y, g, form
            return
        end
        if t - Speed.t0 >= 1000 then
            local dx, dy = x - Speed.x0, y - Speed.y0
            local dist = math.sqrt(dx * dx + dy * dy)
            local secs = (t - Speed.t0) / 1000
            if dist > 0.2 then
                Speed.lines = Speed.lines + 1
                local state = player.getCurrentState and player:getCurrentState()
                state = state and tostring(state):gsub("^.*%.", "") or "?"
                -- Next update (log only): what drives the paw cadence besides the clip itself. The
                -- engine plays a gait clip at (node speed scale x WalkSpeed/RunSpeed variable), and a
                -- low frame rate samples a 0.4 s gallop cycle in only a few poses. fps is the game's
                -- own average; viewpoint says whether the Viewpoint mod is in the mod list.
                local fps, walkV, runV = "?", "?", "?"
                pcall(function() fps = tostring(getAverageFPS()) end)
                pcall(function() walkV = string.format("%.2f", player:getVariableFloat("WalkSpeed", 0)) end)
                pcall(function() runV = string.format("%.2f", player:getVariableFloat("RunSpeed", 0)) end)
                if Speed.viewpoint == nil then
                    Speed.viewpoint = false
                    pcall(function() Speed.viewpoint = getActivatedMods():contains("Viewpoint") end)
                end
                print(string.format("[WTAGarou][SpeedDiag] form=%s gait=%s speed=%.2f tiles/s over %.1fs state=%s fps=%s WalkSpeed=%s RunSpeed=%s viewpoint=%s",
                    form, g, dist / secs, secs, state, fps, walkV, runV, tostring(Speed.viewpoint)))
            end
            Speed.t0, Speed.x0, Speed.y0 = t, x, y
        end
    end)
    if not ok and not Speed.warned then
        Speed.warned = true
        print("[WTAGarou][SpeedDiag] unavailable: " .. tostring(err))
    end
end

Events.OnPlayerUpdate.Add(Speed.tick)
