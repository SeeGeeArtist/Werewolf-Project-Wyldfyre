--[[
    WTAGarou - Selene's Pact client modal (0.5.6)

    Two-step controller-compatible offer shown once to a living human player
    who has a real Knox virus infection and reaches >= 60 percent nighttime
    moon exposure while AllowLycanthropyPact is enabled:

      Screen 1 ("offer")          : archaic bargain, buttons "Accept" | "Refuse"
      Screen 2A ("confirm_accept"): plain-English consequences + "Are you sure?",
                                    buttons "Yes" | "No" ("No" -> Screen 1)
      Screen 2B ("confirm_refuse"): plain-English consequences + "Are you sure?",
                                    buttons "Yes" | "No" ("No" -> Screen 1)
]]

WTAGarou = WTAGarou or {}
require "WTAGarouNet"
require "WTAGarouAudio"

WTAGarou.Pact = WTAGarou.Pact or {}
local P = WTAGarou.Pact

P.TEXT = {
    offer = "Dost thou fear death?\n\n"
        .. "A foul rot creepeth through thy veins, and ere long thy flesh shall rise hollow and unthinking.\n\n"
        .. "Yet the pale moon beholdeth thee, and offereth an escape.\n\n"
        .. "Speak thine oath to fair Selene. Pray that she burn the undead plague from thy blood and grant life anew - bought in hunger, bound to the moon, and paid in endless rage.\n\n"
        .. "Wilt thou make the pact, or will ye go quiet into the dark?",

    confirm_accept = "Accepting this pact will immediately cure your Knox infection, though any physical wounds must still heal on their own.\n\n"
        .. "In exchange, you will contract a hidden lycanthropy curse. Nothing will show at first, while moonlight slowly feeds an unseen Rage meter over the next two days. When full Rage forces your first change, or once the curse fully matures, you will permanently gain Cursed Werewolf along with Cat's Eyes, Fast Healer, Keen Hearing and Hearty Appetite (replacing Slow Healer, Light Eater, Deaf and Hard of Hearing if you have them). You will not be able to shift at will, silver will burn you, and your beast-form attacks can pass the curse to other players.\n\n"
        .. "Are you sure?",

    confirm_refuse = "Refusing this pact will leave you human, and your Knox infection will remain fatal.\n\n"
        .. "This offer will never appear again for this character.\n\n"
        .. "Are you sure?",
}

local sessions = setmetatable({}, { __mode = "k" })

local function session(player)
    if not sessions[player] then sessions[player] = {} end
    return sessions[player]
end

local function closeModal(s)
    if s and s.modal then
        s.modal:destroy()
        s.modal = nil
    end
end

-- Pure word-wrapper. `measure` returns pixel width for a candidate line.
function P.wrapLines(text, maxWidth, measure)
    maxWidth = tonumber(maxWidth) or 440
    measure = measure or function(str) return #tostring(str) * 7 end
    local out = {}
    for para in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
        if para == "" then
            out[#out + 1] = ""
        else
            local cur = ""
            for word in para:gmatch("%S+") do
                local nextLine = cur == "" and word or (cur .. " " .. word)
                if cur ~= "" and measure(nextLine) > maxWidth then
                    out[#out + 1] = cur
                    cur = word
                else
                    cur = nextLine
                end
            end
            if cur ~= "" then out[#out + 1] = cur end
        end
    end
    return out
end

function P.stepSpec(step)
    if step == "confirm_accept" then
        return P.TEXT.confirm_accept, "Yes", "No"
    elseif step == "confirm_refuse" then
        return P.TEXT.confirm_refuse, "Yes", "No"
    end
    return P.TEXT.offer, "Accept", "Refuse"
end

-- Clear local Knox flags immediately when the server accepts the pact so the
-- Queasy / infection readout drops without waiting for the next body packet.
local function clearLocalKnox(player)
    if not (player and player.getBodyDamage) then return end
    local bd = player:getBodyDamage()
    if not bd then return end
    local stats = player.getStats and player:getStats() or nil
    if stats and CharacterStat and stats.set then
        for _, key in ipairs({ "ZOMBIE_INFECTION", "ZOMBIE_FEVER" }) do
            local stat = CharacterStat[key]
            if stat then pcall(function() stats:set(stat, 0) end) end
        end
    end
    pcall(function()
        local parts = bd:getBodyParts()
        for i = 0, parts:size() - 1 do
            local bp = parts:get(i)
            pcall(function() if bp.SetInfected then bp:SetInfected(false) end end)
            pcall(function() if bp.SetFakeInfected then bp:SetFakeInfected(false) end end)
            pcall(function() if bp.DisableFakeInfection then bp:DisableFakeInfection() end end)
        end
    end)
    pcall(function() if bd.setInfectionLevel then bd:setInfectionLevel(0) end end)
    pcall(function() if bd.setInfected then bd:setInfected(false) end end)
    pcall(function() if bd.setIsFakeInfected then bd:setIsFakeInfected(false) end end)
    pcall(function() if bd.setReduceFakeInfection then bd:setReduceFakeInfection(false) end end)
    pcall(function() if bd.setInfectionTime then bd:setInfectionTime(-1) end end)
    pcall(function() if bd.setInfectionMortalityDuration then bd:setInfectionMortalityDuration(-1) end end)
end

local showStep

function P.choose(player, s, choice)
    if not player or (player.isDead and player:isDead()) then closeModal(s); return end
    s = s or session(player)
    local step = s.step or "offer"
    if step == "offer" then
        if choice == "primary" then
            showStep(player, s, "confirm_accept")
        else
            showStep(player, s, "confirm_refuse")
        end
        return
    end
    if choice ~= "primary" then
        showStep(player, s, "offer")
        return
    end
    local accept = (step == "confirm_accept")
    closeModal(s)
    s.step = nil
    s.pending = accept
    s.last = getTimestamp and getTimestamp() or 0
    WTAGarou.Net.ToServer(player, "AnswerKnoxPact", { accept = accept })
end

showStep = function(player, s, step)
    closeModal(s)
    s.step = step or "offer"
    if not (ISPanelJoypad or pcall(require, "ISUI/ISPanelJoypad")) then return end
    pcall(require, "ISUI/ISButton")
    if not (ISPanelJoypad and ISButton) then return end

    local rawText, leftLabel, rightLabel = P.stepSpec(s.step)
    local n = (player.getPlayerNum and player:getPlayerNum()) or 0
    local font = UIFont and UIFont.Small or nil
    local tm = getTextManager and getTextManager() or nil
    local lineH = (tm and font and tm.getFontHeight and tm:getFontHeight(font)) or 18
    local w = 500
    local padX = 28
    local lines = P.wrapLines(rawText, w - padX * 2, function(str)
        if tm and font and tm.MeasureStringX then return tm:MeasureStringX(font, str) end
        return #str * 7
    end)
    local textH = #lines * lineH
    local h = 24 + textH + 24 + 30 + 18
    local sx = (getPlayerScreenLeft and getPlayerScreenLeft(n)) or 0
    local sy = (getPlayerScreenTop and getPlayerScreenTop(n)) or 0
    local sw = (getPlayerScreenWidth and getPlayerScreenWidth(n)) or 1280
    local sh = (getPlayerScreenHeight and getPlayerScreenHeight(n)) or 800
    local x = sx + (sw - w) / 2
    local y = sy + (sh - h) / 2

    local panel = ISPanelJoypad:new(x, y, w, h)
    panel:initialise()
    panel.backgroundColor = { r = 0.03, g = 0.03, b = 0.05, a = 0.90 }
    panel.borderColor = { r = 0.55, g = 0.60, b = 0.72, a = 0.85 }
    panel.moveWithMouse = true
    panel.pactStep = s.step
    panel.pactLines = lines

    function panel:prerender()
        ISPanelJoypad.prerender(self)
        local yy = 24
        for _, line in ipairs(self.pactLines) do
            if line ~= "" then
                local r, g, b = 0.92, 0.92, 0.95
                if self.pactStep == "offer" then r, g, b = 0.86, 0.90, 0.98 end
                self:drawTextCentre(line, self.width / 2, yy, r, g, b, 1, font)
            end
            yy = yy + lineH
        end
    end

    function panel:destroy()
        self:setVisible(false)
        self:removeFromUIManager()
        if self.prevFocus ~= nil and setJoypadFocus then setJoypadFocus(n, self.prevFocus) end
    end

    function panel:onJoypadDown(button)
        if Joypad and button == Joypad.BButton and self.pactStep ~= "offer" then
            P.choose(player, s, "secondary")
            return
        end
        if ISPanelJoypad.onJoypadDown then ISPanelJoypad.onJoypadDown(self, button) end
    end

    local bw, gap = 140, 20
    local bx = (w - (2 * bw + gap)) / 2
    local by = h - 30 - 18
    local btnPrimary = ISButton:new(bx, by, bw, 30, leftLabel, panel, function()
        P.choose(player, s, "primary")
    end)
    btnPrimary:initialise()
    panel:addChild(btnPrimary)

    local btnSecondary = ISButton:new(bx + bw + gap, by, bw, 30, rightLabel, panel, function()
        P.choose(player, s, "secondary")
    end)
    btnSecondary:initialise()
    panel:addChild(btnSecondary)

    panel.primaryButton = btnPrimary
    panel.secondaryButton = btnSecondary
    panel:addToUIManager()
    if panel.setAlwaysOnTop then panel:setAlwaysOnTop(true) end
    s.modal = panel

    if player.getJoypadBind and player:getJoypadBind() ~= -1 and setJoypadFocus then
        panel.prevFocus = JoypadState and JoypadState.players and JoypadState.players[n + 1]
            and JoypadState.players[n + 1].focus or nil
        if panel.insertNewLineOfButtons then
            panel:insertNewLineOfButtons(btnPrimary, btnSecondary)
            panel.joypadIndex, panel.joypadIndexY = 1, 1
            panel.joypadButtons = panel.joypadButtonsY[1]
            btnPrimary:setJoypadFocused(true)
        end
        setJoypadFocus(n, panel)
    end
end

function P.onOffer(player)
    if not player or (player.isDead and player:isDead()) then return false end
    local d = WTAGarou.GetData(player)
    if d.knoxPactDecision ~= nil then return false end
    local s = session(player)
    if s.done or s.pending ~= nil or s.modal then return false end
    showStep(player, s, "offer")
    return true
end

function P.onResult(player, args)
    if not player then return end
    args = args or {}
    local s = session(player)
    closeModal(s)
    s.pending = nil
    local d = WTAGarou.GetData(player)
    local st = args.status
    if st == "accepted" then
        s.done = true
        d.knoxPactDecision = "accepted"
        d.lycanActive = true
        d.lycanSource = "pact"
        if args.hours then d.lycanHours = tonumber(args.hours) end
        clearLocalKnox(player)
        if WTAGarou.PlayCurseWhoosh then WTAGarou.PlayCurseWhoosh(player) end
        print("[WTAGarou][Pact] Selene's pact accepted; Knox purged, hidden lycanthropy started.")
    elseif st == "refused" then
        s.done = true
        d.knoxPactDecision = "refused"
        print("[WTAGarou][Pact] Selene's pact refused.")
    elseif st == "existing" then
        s.done = true
        if args.decision then d.knoxPactDecision = args.decision end
    else
        s.done = false
        print("[WTAGarou][Pact] pact answer not applied: " .. tostring(args.reason or st))
    end
end

function P.reset(player)
    if not player then return end
    local s = sessions[player]
    if s then closeModal(s); sessions[player] = nil end
    local d = WTAGarou.GetData(player)
    d.knoxPactDecision = nil
end

function P.sessionOf(player)
    return sessions[player]
end

if Events and Events.OnPlayerDeath then
    Events.OnPlayerDeath.Add(function(player)
        if sessions[player] then closeModal(sessions[player]); sessions[player] = nil end
    end)
end

return P
