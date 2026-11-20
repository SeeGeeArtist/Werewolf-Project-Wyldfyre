-- 0.4.83: the silver smoke vision veil (client presentation only).
local root = arg[1] or "."
package.path = root .. "/42/media/lua/client/?.lua;" .. package.path
local n = 0
local function check(ok, why) n = n + 1; assert(ok, why) end

-- No ISUIElement here: the pure part (touch/step/paint) must work without it.
WTAGarou = WTAGarou or {}
require "WTAGarouSmokeVeil"
local V = WTAGarou.SmokeVeil
check(V and V.touch and V.step and V.paint and V.active, "module loaded without the UI")
check(V.alpha == 0 and not V.active(), "clear at start")

-- Untouched: stays clear.
check(V.step(0.5, 100) == 0, "no dust, no veil")

-- First cue: the sting rises fast.
V.touch(100)
local a1 = V.step(0.1, 100.1)
check(a1 > 0 and a1 <= V.MAX_ALPHA and V.active(), "rises after the server's cue: " .. tostring(a1))
V.step(0.5, 100.6)
local a2 = V.step(0.5, 101.1)
check(math.abs(a2 - V.MAX_ALPHA) < 1e-6, "reaches MAX_ALPHA within about half a second")

-- Cues once a second keep it up (HOLD covers a server sweep gap).
V.touch(101)
V.step(1.0, 102.0)
V.touch(102)
V.step(1.0, 103.0)
check(math.abs(V.alpha - V.MAX_ALPHA) < 1e-6, "steady cues keep the veil at full")

-- Silence: fades over a few seconds, never below zero.
local last = V.alpha
local t = 103.0
local cleared
for i = 1, 40 do
    t = t + 0.25
    local a = V.step(0.25, t)
    check(a <= last + 1e-9, "fades monotonically")
    last = a
    if a == 0 and not cleared then cleared = t end
end
check(cleared and (cleared - 103.0 - V.HOLD) >= 2.5 and (cleared - 103.0 - V.HOLD) <= 4.0,
      "clears about three seconds after the hold ends: " .. tostring(cleared and cleared - 103.0 - V.HOLD))
check(not V.active(), "inactive once clear")

-- Huge frame gaps are clamped so a hitch cannot pop the veil to full.
V.alpha = 0
V.touch(200)
V.step(5.0, 200.1)
check(V.alpha <= V.RISE_PER_S * 0.5 + 1e-6, "dt is clamped to half a second: " .. tostring(V.alpha))

-- Paint: a haze plus a vignette of rings, all inside the screen.
local rects = {}
local ui = { drawRect = function(_, x, y, w, h, a, r, g, b) rects[#rects + 1] = { x = x, y = y, w = w, h = h, a = a, r = r, g = g, b = b } end }
check(V.paint(ui, 1920, 1080, 0) == 0 and #rects == 0, "nothing drawn when clear")
local drawn = V.paint(ui, 1920, 1080, V.MAX_ALPHA)
check(drawn == 1 + 4 * V.BANDS and #rects == drawn, "no texture: haze plus four strips per vignette band (fallback)")
check(rects[1].w == 1920 and rects[1].h == 1080 and rects[1].a < V.MAX_ALPHA and rects[1].r > 0.7, "the haze covers the screen and is pale silver, not opaque")
for _, r in ipairs(rects) do
    check(r.x >= 0 and r.y >= 0 and r.x + r.w <= 1920 and r.y + r.h <= 1080, "every rect stays on screen")
    check(r.a > 0 and r.a <= 1, "alpha in range")
end
check(rects[2].a > rects[#rects].a, "outer vignette bands are darker than inner ones")
check(rects[2].a > 0.85 and rects[2].a / V.MAX_ALPHA > 0.95, "0.4.94: the outermost band is nearly solid")
local span = 0
for i = 2, #rects do span = math.max(span, rects[i].y + rects[i].h) end
check(span >= 1080 * 0.9 and #rects >= 1 + 4 * 12, "0.4.94: finer rings reach well toward the centre")

-- 0.4.94: with the gradient texture present, one stretched draw replaces the rings
V.texture = { name = "smoke_vignette" }
local draws = {}
local ui2 = {
    drawRect = function(_, x, y, w, h, a, r, g, b) draws[#draws + 1] = { kind = "rect", a = a } end,
    drawTextureScaled = function(_, tex, x, y, w, h, a, r, g, b) draws[#draws + 1] = { kind = "tex", tex = tex, x = x, y = y, w = w, h = h, a = a, r = r, g = g, b = b } end,
}
check(V.paint(ui2, 1920, 1080, V.MAX_ALPHA) == 2 and #draws == 2 and draws[2].kind == "tex", "haze plus the radial-gradient texture")
check(draws[2].x == 0 and draws[2].y == 0 and draws[2].w == 1920 and draws[2].h == 1080 and draws[2].tex == V.texture, "texture stretched over the whole screen")
check(draws[2].a > 0.85 and draws[2].r < 0.2 and draws[2].g < 0.2 and draws[2].b < 0.2, "tinted dark, nearly solid at full alpha")
check(V.TEXTURE == "media/ui/WTAGarou/smoke_vignette.png", "texture path")
local f = io.open(root .. "/42/" .. V.TEXTURE, "rb"); check(f ~= nil, "the vignette PNG ships"); if f then f:close() end
V.texture = nil

-- Furniture / moveable UI regression: UIElement.isMouseOver() ignores
-- wantMouseEvents/consumeMouseEvents and only checks isVisible() + bounds,
-- which tripped ISMoveableCursor and ISMoveableInfoWindow isMouseOverUI()
-- whenever the full-screen veil stayed visible at alpha 0.
do
    local uiList = {}
    local onGameStart = {}
    local fakeClockMs = 10000

    getTimestampMs = function() return fakeClockMs end
    getCore = function() return { getScreenWidth = function() return 1920 end, getScreenHeight = function() return 1080 end } end
    Events = { OnGameStart = { Add = function(fn) onGameStart[#onGameStart + 1] = fn end } }
    UIManager = {
        getUI = function()
            return {
                size = function() return #uiList end,
                get = function(_, idx) return uiList[idx + 1] end,
            }
        end,
    }

    ISUIElement = {}
    ISUIElement.__index = ISUIElement
    function ISUIElement:derive(name)
        local sub = { Type = name }
        sub.__index = sub
        return setmetatable(sub, { __index = self })
    end
    function ISUIElement:new(x, y, w, h)
        local o = { x = x, y = y, width = w, height = h, visible = true, wantMouseEvents = true, isBack = false }
        o.javaObject = {
            isMouseOver = function()
                -- Mirrors zombie.ui.UIElement.isPointOver: checks visible + bounds, ignores wantMouseEvents.
                return o.visible and o.width > 0 and o.height > 0
            end,
        }
        return setmetatable(o, self)
    end
    function ISUIElement:initialise() end
    function ISUIElement:addToUIManager() uiList[#uiList + 1] = self.javaObject end
    function ISUIElement:backMost() self.isBack = true end
    function ISUIElement:setVisible(v) self.visible = not not v end
    function ISUIElement:isVisible() return self.visible end
    function ISUIElement:getWidth() return self.width end
    function ISUIElement:getHeight() return self.height end
    function ISUIElement:setWidth(w) self.width = w end
    function ISUIElement:setHeight(h) self.height = h end
    function ISUIElement:drawRect() end

    local function isMouseOverUI()
        local uis = UIManager.getUI()
        for i = 1, uis:size() do
            if uis:get(i - 1):isMouseOver() then return true end
        end
        return false
    end

    V.reset()
    V.installUI()
    check(#onGameStart == 1, "registers OnGameStart handler")
    onGameStart[1]()
    check(V.element ~= nil and #uiList == 1, "creates and registers veil element on OnGameStart")
    check(V.element.wantMouseEvents == false and V.element.isBack, "veil stays backMost and non-consuming")
    check(not V.element:isVisible(), "veil starts hidden so idle gameplay has no full-screen visible UIElement")
    check(not isMouseOverUI(), "ISMoveableCursor / ISMoveableInfoWindow isMouseOverUI() stays false when clear")

    -- Server SilverSmoke cue wakes the veil; a 0 ms frame right after touch keeps it visible.
    fakeClockMs = 50000
    V.touch()
    check(V.element:isVisible() and isMouseOverUI(), "veil becomes visible as soon as SilverSmoke touches it")
    V.element:prerender()
    check(V.element:isVisible() and V.alpha == 0, "0 ms frame after touch does not prematurely hide the veil")

    -- Smooth rise over the next frames (not an instant clamp jump).
    fakeClockMs = 50100
    V.element:prerender()
    check(V.alpha > 0.15 and V.alpha < 0.25 and V.element:isVisible(), "first 100 ms step rises smoothly: " .. tostring(V.alpha))

    fakeClockMs = 50600
    V.element:prerender()
    check(math.abs(V.alpha - V.MAX_ALPHA) < 1e-6 and V.element:isVisible(), "reaches MAX_ALPHA while in cloud")

    -- Step out of the cloud: stays visible while holding and fading, then hides once clear.
    for step = 1, 30 do
        fakeClockMs = fakeClockMs + 250
        if V.element:isVisible() then
            V.element:prerender()
        end
    end
    check(V.alpha == 0 and not V.active(), "veil alpha returns to zero after leaving cloud")
    check(not V.element:isVisible() and not isMouseOverUI(), "veil hides itself once clear, restoring furniture rotation and pickup UI")

    -- Second cloud minutes later starts smoothly from zero instead of using a stale lastTick.
    fakeClockMs = fakeClockMs + 300000
    V.touch()
    check(V.element:isVisible(), "second cloud re-shows veil")
    fakeClockMs = fakeClockMs + 50
    V.element:prerender()
    check(V.alpha > 0.05 and V.alpha < 0.15, "second cloud rises smoothly without a stale-tick pop: " .. tostring(V.alpha))

    -- New session OnGameStart clears any active veil and starts hidden again.
    uiList = {}
    onGameStart[1]()
    check(V.alpha == 0 and not V.element:isVisible() and not isMouseOverUI(), "OnGameStart resets veil to hidden for a new session")
end

print(string.format("PASS: %d smoke veil assertions.", n))
