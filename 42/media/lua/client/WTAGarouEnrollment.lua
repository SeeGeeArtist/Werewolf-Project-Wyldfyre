-- One first-load offer per character, saved by the server. No debug mode
-- needed in solo, or for ordinary MP users when the host allows it.
require "WTAGarouNet"
require "WTAGarouTraitBundle"
WTAGarou.Enrollment = WTAGarou.Enrollment or {}
local E = WTAGarou.Enrollment
local sessions = setmetatable({}, {__mode = "k"})
local function session(player)
    if not sessions[player] then sessions[player] = {} end
    return sessions[player]
end
local function close(s)
    if s.modal then s.modal:destroy(); s.modal = nil end
end
local function notify(player, text)
    print("[WTAGarou][Enrollment] " .. text)
    local hud = WTAGarou.HUDFor(player)
    if hud and hud.pushNotice then
        hud:pushNotice(text)
    elseif WTAGarou.Halo then
        WTAGarou.Halo(player, text, 0.9, 0.9, 0.75)
    end
    if WTAGarou.TestPanel and WTAGarou.TestPanel.notify then WTAGarou.TestPanel.notify(text) end
end
-- kind: "garou" or "cursed" (0.5.4); ignored when accept is false.
function E.answer(player, accept, kind)
    if not player or player:isDead() then return end
    local s = session(player)
    close(s)
    s.done, s.pending, s.last = false, accept == true, getTimestamp()
    s.kind = accept == true and kind or nil
    WTAGarou.Net.ToServer(player, "AnswerWerewolfOffer", {accept = accept == true, kind = s.kind})
end
E.TEXT = {
    garou = "Add Werewolf, Cat's Eyes, Fast Healer,\nKeen Hearing and Hearty Appetite to this character?\n"
        .. "No trait points required.\n"
        .. "Replaces Slow Healer, Light Eater, Deaf and Hard of Hearing if present.\n",
    cursed = "Add Cursed Werewolf to this character?\n"
        .. "Moonlight builds your Rage and full Rage forces the change.\n"
        .. "No trait points given or taken.\n",
}
-- Pure: the dialog text for the kinds the host offers.
function E.offerText(offerGarou, offerCursed)
    local text = "Become a werewolf?\n\n"
    if offerGarou and offerCursed then
        text = text .. "Werewolf (Garou): " .. E.TEXT.garou .. "\nCursed Werewolf: " .. E.TEXT.cursed
    elseif offerCursed then
        text = text .. E.TEXT.cursed
    else
        text = text .. E.TEXT.garou
    end
    text = text .. "Your other traits and learned skills are kept.\n\n"
    if offerGarou and offerCursed then
        return text .. "Either choice opens Werewolf Startup.\nStay Human keeps you human and stops this offer."
    end
    return text .. "Yes opens Werewolf Startup.\nNo keeps you human and stops this offer."
end

-- Both kinds allowed: three buttons. Built on ISPanelJoypad so a controller
-- can move between them (not yet checked on a controller).
local function showChoice(player, s, text)
    require "ISUI/ISPanelJoypad"
    require "ISUI/ISButton"
    local n = player:getPlayerNum()
    local font = UIFont.Small
    local tm = getTextManager()
    local w = 480
    local lines = 1
    for _ in text:gmatch("\n") do lines = lines + 1 end
    local textH = lines * tm:getFontHeight(font)
    local h = 20 + textH + 20 + 30 + 16
    local x = getPlayerScreenLeft(n) + (getPlayerScreenWidth(n) - w) / 2
    local y = getPlayerScreenTop(n) + (getPlayerScreenHeight(n) - h) / 2
    local panel = ISPanelJoypad:new(x, y, w, h)
    panel:initialise()
    panel.backgroundColor = {r=0, g=0, b=0, a=0.85}
    panel.moveWithMouse = true
    function panel:prerender()
        ISPanelJoypad.prerender(self)
        local yy = 20
        for line in (text .. "\n"):gmatch("(.-)\n") do
            self:drawTextCentre(line, self.width / 2, yy, 1, 1, 1, 1, font)
            yy = yy + tm:getFontHeight(font)
        end
    end
    function panel:destroy()
        self:setVisible(false)
        self:removeFromUIManager()
        if self.prevFocus ~= nil and setJoypadFocus then setJoypadFocus(n, self.prevFocus) end
    end
    local buttons = {}
    local labels = {{"Werewolf", "garou"}, {"Cursed Werewolf", "cursed"}, {"Stay Human", nil}}
    local bw, gap = 140, 10
    local bx = (w - (3 * bw + 2 * gap)) / 2
    for i, entry in ipairs(labels) do
        local b = ISButton:new(bx + (i - 1) * (bw + gap), h - 30 - 16, bw, 30, entry[1], panel, function()
            s.modal = nil
            panel:destroy()
            E.answer(player, entry[2] ~= nil, entry[2])
        end)
        b:initialise()
        panel:addChild(b)
        buttons[i] = b
    end
    panel:addToUIManager()
    if panel.setAlwaysOnTop then panel:setAlwaysOnTop(true) end
    s.modal = panel
    if player.getJoypadBind and player:getJoypadBind() ~= -1 and setJoypadFocus then
        panel.prevFocus = JoypadState and JoypadState.players[n + 1]
            and JoypadState.players[n + 1].focus or nil
        if panel.insertNewLineOfButtons then
            panel:insertNewLineOfButtons(buttons[1], buttons[2], buttons[3])
            panel.joypadIndex, panel.joypadIndexY = 1, 1
            panel.joypadButtons = panel.joypadButtonsY[1]
            buttons[1]:setJoypadFocused(true)
        end
        setJoypadFocus(n, panel)
    end
end

local function show(player, s, args)
    if s.modal or player:isDead() then return end
    args = args or {}
    -- Old servers send neither flag: the Garou-only offer.
    local offerGarou, offerCursed = args.offerGarou, args.offerCursed
    if offerGarou == nil and offerCursed == nil then offerGarou = true end
    local text = E.offerText(offerGarou, offerCursed)
    if offerGarou and offerCursed then return showChoice(player, s, text) end
    local kind = offerCursed and not offerGarou and "cursed" or "garou"
    require "ISUI/ISModalDialog"
    local n = player:getPlayerNum()
    local w, h = ISModalDialog.CalcSize(440, 280, text)
    local x = getPlayerScreenLeft(n) + (getPlayerScreenWidth(n) - w) / 2
    local y = getPlayerScreenTop(n) + (getPlayerScreenHeight(n) - h) / 2
    local modal = ISModalDialog:new(x, y, w, h, text, true, player,
        function(owner, button)
            s.modal = nil -- vanilla already destroyed it
            E.answer(owner, button and button.internal == "YES", kind)
        end, n)
    s.modal = modal
    modal:initialise()
    modal:addToUIManager()
    if modal.setAlwaysOnTop then modal:setAlwaysOnTop(true) end
    if player.getJoypadBind and player:getJoypadBind() ~= -1 and setJoypadFocus then
        modal.prevFocus = JoypadState and JoypadState.players[n + 1]
            and JoypadState.players[n + 1].focus or nil
        setJoypadFocus(n, modal)
    end
end
-- Only invoked after the normal client router resolves the recipient.
function E.receive(player, args)
    local s = session(player)
    if player:isDead() then close(s); s.done = true; return end
    local status = args.status
    if status == "offer" then
        if not s.done and s.pending == nil then show(player, s, args) end
        return
    end
    close(s)
    local d = WTAGarou.GetData(player)
    if status == "accepted" or status == "removed" then
        local kind = args.kind == "cursed" and "cursed" or "garou"
        local ok, reason = WTAGarou.TraitBundle.apply(player, status == "removed", kind)
        if not ok then
            notify(player, "Server replied, but local traits could not update: " .. reason)
            s.done = false
            s.last = getTimestamp() -- retry, never claim success locally
            return
        end
        if kind == "garou" then d.isGarou = status == "accepted" end
        if status == "removed" then d.form = "Homid" end
        d.werewolfOfferKind = status == "accepted" and kind or nil
        if getPlayerInfoPanel then
            local panel = getPlayerInfoPanel(player:getPlayerNum())
            if panel and panel.charScreen then panel.charScreen.refreshNeeded = true end
        end
    end
    if args.decision then d.werewolfOfferDecision = args.decision end
    s.done, s.pending = true, nil
    if status == "accepted" and args.kind == "cursed" then
        notify(player, "Cursed Werewolf, Cat's Eyes, Fast Healer, Keen Hearing and Hearty Appetite granted.")
    elseif status == "accepted" then
        notify(player, "Werewolf, Cat's Eyes, Fast Healer, Keen Hearing and Hearty Appetite granted.")
        -- Existing HUD/Startup hooks now see a native Garou. In MP Startup
        -- requests the authoritative locked identity before opening.
    elseif status == "removed" then
        notify(player, args.kind == "cursed" and "Cursed Werewolf removed; companion traits kept." or "Werewolf removed; companion traits kept.")
    elseif status == "error" or (status == "disabled" and args.reason) then
        notify(player, args.reason or "Werewolf grant failed.")
    end
end
function E.update(player)
    if not player or (player.isLocalPlayer and not player:isLocalPlayer()) then return end
    local s = session(player)
    if player:isDead() then close(s); return end
    if s.done or s.modal then return end
    local now = getTimestamp()
    if s.last and now - s.last < 5 then return end
    s.last = now
    if s.pending ~= nil then
        WTAGarou.Net.ToServer(player, "AnswerWerewolfOffer", {accept = s.pending, kind = s.kind})
    else
        WTAGarou.Net.ToServer(player, "RequestWerewolfOffer", {})
    end
end
-- A newly created human already chose at character creation. Queue a saved
-- decline on the first update, rather than presenting a retrofit offer or
-- sending a command before the new player has entered the network/world.
if Events.OnNewGame then Events.OnNewGame.Add(function(player)
    if not player or WTAGarou.HasGarouTrait(player) then return end
    local s = session(player)
    close(s)
    s.done, s.pending, s.last = false, false, nil
end) end
if Events.OnPlayerUpdate then Events.OnPlayerUpdate.Add(E.update) end
if Events.OnPlayerDeath then Events.OnPlayerDeath.Add(function(player)
    if sessions[player] then close(sessions[player]); sessions[player] = nil end
end) end
return E
