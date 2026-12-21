--[[
    WTAGarou - Frenzy Dream black screen (next update)

    The sleep fade-out is vanilla's. When the engine ends the sleep before the
    dream's actions are done (the teleport, the zombie sweeps), vanilla fades the
    screen back in and the player sees it happen. This puts a plain black cover
    over the screen from the dream's sound cue until the server sends the final
    "wake" message, then fades it out.

    Server decides when the dream is done (WTAGarouFrenzyDream.lua). This file
    only draws. It never touches the sleep itself, the player, or any setting.
    A safety timer removes the cover if the "wake" message never arrives.
]]
WTAGarou = WTAGarou or {}
WTAGarou.DreamBlackout = WTAGarou.DreamBlackout or {}
local DB = WTAGarou.DreamBlackout

DB.HOLD_AFTER_WAKE = 0.5   -- seconds the cover stays after the wake message
DB.FADE_OUT        = 1.5   -- seconds to fade the cover away
DB.MAX_SECONDS     = 60    -- safety: the cover never lasts longer than this

local function clock()
    if getTimestampMs then return getTimestampMs() / 1000 end
    return os.time()
end

-- Pure: how opaque is the cover? state = { startedAt, releasedAt }.
-- Returns alpha 0..1, and true once it is finished and should be removed.
function DB.alphaAt(state, now)
    if not state then return 0, true end
    if now - state.startedAt >= DB.MAX_SECONDS then return 0, true end
    if not state.releasedAt then return 1, false end
    local t = now - state.releasedAt - DB.HOLD_AFTER_WAKE
    if t <= 0 then return 1, false end
    if t >= DB.FADE_OUT then return 0, true end
    return 1 - t / DB.FADE_OUT, false
end

DB.state = DB.state or nil
DB.panel = DB.panel or nil

local function makePanel()
    if DB.panel then return DB.panel end
    if not (ISPanel and getCore) then return nil end
    local core = getCore()
    local p = ISPanel:new(0, 0, core:getScreenWidth(), core:getScreenHeight())
    p:initialise()
    p:instantiate()
    p.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    p.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    p.alpha = 1
    p.prerender = function(self)
        self:drawRect(0, 0, self:getWidth(), self:getHeight(), self.alpha, 0, 0, 0)
    end
    p.onMouseDown = function() return false end
    -- Next update: the cover goes behind every other UI element. Always-on-top
    -- put it over the health panel, hotbar and clock too, so the whole UI
    -- vanished during the dream (Dec 13 test). backMost keeps it above the
    -- world and below the UI. If the call is missing the old order stands.
    p:addToUIManager()
    if p.backMost then pcall(function() p:backMost() end)
    else pcall(function() p:setAlwaysOnTop(true) end) end
    DB.panel = p
    return p
end

local function removePanel()
    if DB.panel then
        pcall(function() DB.panel:removeFromUIManager() end)
        DB.panel = nil
    end
end

function DB.start(player)
    DB.state = { startedAt = clock(), releasedAt = nil, player = player }
    local p = makePanel()
    if p then p.alpha = 1 end
    print("[WTAGarou][FrenzyDream] client: screen held black")
end

function DB.release(player)
    if DB.state and not DB.state.releasedAt then
        DB.state.releasedAt = clock()
        print("[WTAGarou][FrenzyDream] client: dream done, fading the black screen out")
    end
end

function DB.stop()
    DB.state = nil
    removePanel()
end

function DB.tick()
    local st = DB.state
    if not st then return end
    local alpha, done = DB.alphaAt(st, clock())
    if done then
        DB.stop()
        return
    end
    if DB.panel then DB.panel.alpha = alpha end
end

if Events then
    if Events.OnTick then Events.OnTick.Add(DB.tick) end
    if Events.OnPlayerDeath then Events.OnPlayerDeath.Add(function() DB.stop() end) end
end

return DB
