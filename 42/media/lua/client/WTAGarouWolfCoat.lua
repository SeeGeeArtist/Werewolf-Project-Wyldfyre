require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "WTAGarouWolfCoats"
require "WTAGarouWolfGear"
require "WTAGarouAudio"
require "WTAGarouNet"
require "WTAGarouLocalPlayers"
require "WTAGarouState"
require "WTAGarouIdentityLedger"
WTAGarou.WolfCoat = WTAGarou.WolfCoat or {}
local Coat = WTAGarou.WolfCoat

Coat.COSMETIC_WHOOSH_COOLDOWN = 1.0
local lastCosmeticWhoosh = setmetatable({}, {__mode="k"})
local function cosmeticNowSeconds()
    if getTimestampMs then return getTimestampMs() / 1000 end
    if getTimestamp then return getTimestamp() end
    return os.time()
end
function Coat.playCosmeticWhoosh(player)
    if not player then return nil end
    local t = cosmeticNowSeconds()
    local cooldown = tonumber(Coat.COSMETIC_WHOOSH_COOLDOWN) or 1.0
    local prev = lastCosmeticWhoosh[player]
    if prev and (t - prev) < cooldown then return nil end
    local names = WTAGarou.ShiftSounds or {}
    local sound = names.CHANNEL_END or "WTAGarou_FormShiftEnd"
    local gain = tonumber(names.CHANNEL_END_GAIN) or 1.0
    local handle = nil
    if WTAGarou.ShiftSoundsRuntime and WTAGarou.ShiftSoundsRuntime.play then
        handle = WTAGarou.ShiftSoundsRuntime.play(player, "cosmetic", sound, gain)
    elseif WTAGarou.Audio and WTAGarou.Audio.play then
        handle = WTAGarou.Audio.play(player, sound, nil, gain)
    end
    lastCosmeticWhoosh[player] = t
    return handle
end

-- 0.5.4: werewolf UI only for a known werewolf (a hidden cursed bite shows nothing).
local function showWerewolfUI(player)
    if WTAGarou.ShowWerewolfUI then return WTAGarou.ShowWerewolfUI(player) end
    return not WTAGarou.HasGarouTrait or WTAGarou.HasGarouTrait(player)
end
local prompted = setmetatable({}, {__mode="k"})
local windows = setmetatable({}, {__mode="k"})
local windowStale
local ready = setmetatable({}, {__mode="k"})
local requested = setmetatable({}, {__mode="k"})
WTAGarouCoatWindow = ISCollapsableWindow:derive("WTAGarouCoatWindow")

-- 0.4.39 layout (340 wide): true-form row (3 buttons), staged coat grid,
-- 0.4.45: a "Baseline Rage" row (one button per auspice: 30 40 50 60 70),
-- a Confirm button that opens "Are you sure?", then the Wolf Gear row.
-- True form, coat and baseline lock after one confirmation; gear changes
-- any time. Saves locked before 0.4.45 may still confirm their baseline.
local TRUE_FORMS={"Homid","Lupus","Glabro"}
local COSMETIC_ROW_STRIDE=56 -- 0.5.7: non-locked cosmetic rows below Confirm
-- "[Moon] Werewolf. As a [Auspice], rage value gravitates to [n] when
-- you're healthy and happy." Highlights via WTAGarou.Rich (tags stand alone
-- between spaces + <SPACE>, so the gaps survive Build 42's rich text).
function Coat.auspiceTooltip(auspice)
    local R=WTAGarou.Rich
    return R.lead(auspice.moon,"lore").."Werewolf. As a"..R.kw(auspice.key..",","lore")
        .."rage value gravitates to"..R.kw(tostring(auspice.baseline),"rage").."when you're healthy and happy."
end
local TRUE_FORM_TIPS={
    Homid="Human-born (Homid). Starts as, and returns to, Human at 0 Rage.",
    Lupus="Wolf-born (Lupus). Starts as, and returns to, Wolf at 0 Rage.",
    Glabro="Metis breed: born of two Garou, never fully at home in either skin. "
        .."Starts as, and returns to, Near-Human at 0 Rage. "
        .."Berzerker form needs no Rage floor (cost 10) and burns half as fast, "
        .."but will not let you out above 55 Rage.",
}
-- 0.4.40: the selected option is shown by colour and a heavier border, not
-- by a text suffix (the true-form row was too crowded for it).
Coat.SELECTED_BORDER={r=1.0,g=0.82,b=0.30,a=1.0}
Coat.SELECTED_BACKGROUND={r=0.42,g=0.33,b=0.10,a=1.0}
Coat.DEFAULT_BORDER={r=0.7,g=0.7,b=0.7,a=0.4}
Coat.DEFAULT_BACKGROUND={r=0.0,g=0.0,b=0.0,a=0.25}
local function markSelected(button,selected)
    if not button then return end
    button.selected=selected and true or false
    if button.baseLabel then button:setTitle(button.baseLabel) end
    button.borderColor=selected and Coat.SELECTED_BORDER or Coat.DEFAULT_BORDER
    button.backgroundColor=selected and Coat.SELECTED_BACKGROUND or Coat.DEFAULT_BACKGROUND
end
Coat.markSelected=markSelected
function WTAGarouCoatWindow:new(player)
    local keys=WTAGarou.WolfCoatKeys()
    local rows=math.ceil(#keys/2)
    -- 0.5.4: a cursed werewolf picks only the coat (Origin is human, no
    -- baseline Rage, no Near-Human form), so Origin, baseline and Near-Human
    -- Head rows are left out.
    local cursed=WTAGarou.IsCursed and WTAGarou.IsCursed(player) or false
    local coatTop=cursed and 54 or 131
    local coatLabelY=coatTop-30
    local auspiceLabelY=coatTop+rows*38+4
    local auspiceY=auspiceLabelY+22
    local confirmY=cursed and (coatTop+rows*38+10) or (auspiceY+30+10)
    local gearY=confirmY+30+28
    local tailY=gearY+COSMETIC_ROW_STRIDE
    local legsY=tailY+COSMETIC_ROW_STRIDE
    local glabroHeadY=(not cursed) and (legsY+COSMETIC_ROW_STRIDE) or nil
    local lastRowBottom=(glabroHeadY or legsY)+30
    local footerY=lastRowBottom+10
    local height=footerY+26
    local x,y=getPlayerScreenLeft(player:getPlayerNum())+40,getPlayerScreenTop(player:getPlayerNum())+100
    local hud=WTAGarou.HUDFor(player)
    local left=getPlayerScreenLeft(player:getPlayerNum())
    if hud then x=hud:getX(); y=hud:getY()+hud:getHeight()+12 end
    x=math.max(left+40,x)
    if getPlayerScreenWidth and getPlayerScreenHeight then
        local left,top=getPlayerScreenLeft(player:getPlayerNum()),getPlayerScreenTop(player:getPlayerNum())
        x=math.max(left+40,math.min(x,left+getPlayerScreenWidth(player:getPlayerNum())-340-16))
        y=math.max(top,math.min(y,top+getPlayerScreenHeight(player:getPlayerNum())-height))
    end
    local o=ISCollapsableWindow.new(self,x,y,340,height)
    local data=WTAGarou.GetData(player)
    o.coatKeys=keys
    o.cursed=cursed
    o.coatTop=coatTop
    o.coatLabelY=coatLabelY
    o.auspiceLabelY=auspiceLabelY
    o.auspiceY=auspiceY
    o.confirmY=confirmY
    o.gearY=gearY
    o.wolfGear=WTAGarou.WolfGearKey(data.wolfGearVariant)
    o.tailY=tailY
    o.crinosTail=WTAGarou.CrinosTailOn(data.crinosTail)
    o.legsY=legsY
    o.crinosLegs=WTAGarou.CrinosLegsOn(data.crinosLegs)
    o.glabroHeadY=glabroHeadY
    o.glabroHead=WTAGarou.GlabroHeadOn(data.glabroHead)
    o.footerY=footerY
    o.player=player
    o.trueForm=WTAGarou.BaseForm(data)
    o.coat=WTAGarou.ValidWolfCoat(data.wolfCoat) and data.wolfCoat or nil
    o.locked=WTAGarou.IdentityLocked(data)
    o.auspice=WTAGarou.ValidAuspice(data.auspice) and data.auspice or nil
    o.auspiceLocked=WTAGarou.AuspiceLocked(data)
    o.resizable=false
    o:setTitle(Coat.TITLE)
    return o
end
function WTAGarouCoatWindow:createChildren()
    ISCollapsableWindow.createChildren(self)
    self.trueButtons={}
    for i,form in ipairs(self.cursed and {} or TRUE_FORMS) do
        local label=WTAGarou.TrueFormLabel(form)
        local button=ISButton:new(16+(i-1)*104,54,98,30,label,self,WTAGarouCoatWindow.chooseTrueForm)
        button.trueForm=form; button.baseLabel=label
        button:initialise(); self:addChild(button)
        markSelected(button,self.trueForm==form)
        button:setTooltip(TRUE_FORM_TIPS[form])
        self.trueButtons[#self.trueButtons+1]=button
    end
    self.coatButtons={}
    for i,key in ipairs(self.coatKeys) do
        local button=ISButton:new(16+((i-1)%2)*156,self.coatTop+math.floor((i-1)/2)*38,150,30,
            WTAGarou.WolfCoats[key].label,self,WTAGarouCoatWindow.choose)
        button.coat=key; button.baseLabel=WTAGarou.WolfCoats[key].label
        button:initialise()
        self:addChild(button)
        markSelected(button,self.coat==key)
        if not getTexture(WTAGarou.WolfCoats[key].path) then
            button.enable=false
            button:setTooltip("Texture missing. Pull the texture file and restart.")
        end
        self.coatButtons[#self.coatButtons+1]=button
    end
    self.auspiceButtons={}
    for i,auspice in ipairs(self.cursed and {} or WTAGarou.Auspices) do
        local label=tostring(auspice.baseline)
        local button=ISButton:new(16+(i-1)*63,self.auspiceY,56,30,label,self,WTAGarouCoatWindow.chooseAuspice)
        button.auspice=auspice.key; button.baseLabel=label
        button:initialise(); self:addChild(button)
        markSelected(button,self.auspice==auspice.key)
        button:setTooltip(Coat.auspiceTooltip(auspice))
        self.auspiceButtons[#self.auspiceButtons+1]=button
    end
    self.confirmButton=ISButton:new(16,self.confirmY,308,30,"Confirm Origin, coat and baseline Rage",self,WTAGarouCoatWindow.confirm)
    self.confirmButton:initialise(); self:addChild(self.confirmButton)
    self.confirmButton:setTooltip("Locks your Origin form, coat and baseline Rage for this character. Wolf gear and cosmetics below stay changeable.")
    if self.cursed then
        self.confirmButton:setTitle("Confirm coat")
        self.confirmButton:setTooltip("Locks your coat for this character. Wolf gear and cosmetics below stay changeable.")
    end
    self.gearButtons={}
    for i,key in ipairs({"Black","Camo"}) do
        local button=ISButton:new(16+(i-1)*156,self.gearY,150,30,key,self,WTAGarouCoatWindow.chooseGear)
        button.gear=key; button.baseLabel=key
        button:initialise(); self:addChild(button)
        markSelected(button,self.wolfGear==key)
        self.gearButtons[#self.gearButtons+1]=button
    end
    -- 0.4.67 / 0.5.7: Berzerker tail on/off (default ON).
    self.tailButtons={}
    for i,opt in ipairs({{tail=true,label="Tail"},{tail=false,label="No tail"}}) do
        local button=ISButton:new(16+(i-1)*156,self.tailY,150,30,opt.label,self,WTAGarouCoatWindow.chooseTail)
        button.tail=opt.tail; button.baseLabel=opt.label
        button:initialise(); self:addChild(button)
        markSelected(button,self.crinosTail==opt.tail)
        button:setTooltip(opt.tail and "Berzerker form grows a wolf tail." or "Tail-less Berzerker form.")
        self.tailButtons[#self.tailButtons+1]=button
    end
    -- 0.5.7: Berzerker digitigrade vs human legs (default Digitigrade).
    self.legsButtons={}
    for i,opt in ipairs({{legs=true,label="Digitigrade"},{legs=false,label="Human legs"}}) do
        local button=ISButton:new(16+(i-1)*156,self.legsY,150,30,opt.label,self,WTAGarouCoatWindow.chooseLegs)
        button.legs=opt.legs; button.baseLabel=opt.label
        button:initialise(); self:addChild(button)
        markSelected(button,self.crinosLegs==opt.legs)
        button:setTooltip(opt.legs
            and "Clawed digitigrade wolf legs in Berzerker form; lower-body clothing and footwear are hidden."
            or "Human legs in Berzerker form; lower-body clothing and footwear stay visible.")
        self.legsButtons[#self.legsButtons+1]=button
    end
    -- 0.5.7: Near-Human wolf head toggle (Garou only; default Human head).
    self.glabroHeadButtons={}
    if not self.cursed and self.glabroHeadY then
        for i,opt in ipairs({{head=false,label="Human head"},{head=true,label="Wolf head"}}) do
            local button=ISButton:new(16+(i-1)*156,self.glabroHeadY,150,30,opt.label,self,WTAGarouCoatWindow.chooseGlabroHead)
            button.head=opt.head; button.baseLabel=opt.label
            button:initialise(); self:addChild(button)
            markSelected(button,self.glabroHead==opt.head)
            button:setTooltip(opt.head
                and "Applies the Berzerker wolf head to Near-Human form."
                or "Standard Near-Human head with your character's hair and face.")
            self.glabroHeadButtons[#self.glabroHeadButtons+1]=button
        end
    end
    self:refreshLock()
end
function WTAGarouCoatWindow:refreshLock()
    local locked=self.locked==true
    for _,b in ipairs(self.trueButtons or {}) do
        b.enable=not locked
        if locked then b:setTooltip("Locked in. Your Origin was confirmed.") end
    end
    for _,b in ipairs(self.coatButtons or {}) do
        if locked then b.enable=false; b:setTooltip("Locked in. Your coat was confirmed.") end
    end
    local auspiceLocked=self.auspiceLocked==true
    for _,b in ipairs(self.auspiceButtons or {}) do
        b.enable=not auspiceLocked
        if auspiceLocked then b:setTooltip("Locked in. Your baseline Rage was confirmed.") end
    end
    if self.confirmButton then
        if self.cursed then
            self.confirmButton.enable=not locked and self.coat~=nil
            if locked then self.confirmButton:setTitle("Confirmed") end
        elseif locked and auspiceLocked then
            self.confirmButton.enable=false
            self.confirmButton:setTitle("Confirmed")
        elseif locked then
            -- A save confirmed before 0.4.45: only the baseline is still open.
            self.confirmButton.enable=self.auspice~=nil
            self.confirmButton:setTitle("Confirm baseline Rage")
        else
            self.confirmButton.enable=self.coat~=nil and self.auspice~=nil
        end
    end
end
function WTAGarouCoatWindow:prerender()
    -- Next update: a panel whose character died or was replaced never draws.
    if self.destroyed or windowStale(self) then
        if self.setVisible then self:setVisible(false) end
        self.stale=true
        return
    end
    ISCollapsableWindow.prerender(self)
    if self.cursed then
        if self.locked then
            self:drawText("Coat (locked)",16,self.coatLabelY,0.8,0.8,0.8,1,UIFont.Small)
        else
            self:drawText("Coat: pick one, then Confirm below.",16,self.coatLabelY,1,1,1,1,UIFont.Small)
        end
    elseif self.locked then
        self:drawText("Origin and coat are locked in.",16,31,0.8,0.8,0.8,1,UIFont.Small)
        self:drawText("Coat (locked)",16,101,0.8,0.8,0.8,1,UIFont.Small)
    else
        self:drawText("Origin: starting / zero-Rage form.",16,31,1,1,1,1,UIFont.Small)
        self:drawText("Coat: pick one, then Confirm below.",16,101,1,1,1,1,UIFont.Small)
    end
    if self.cursed then
        -- no baseline row
    elseif self.auspiceLocked then
        self:drawText("Baseline Rage (locked)",16,self.auspiceLabelY,0.8,0.8,0.8,1,UIFont.Small)
    else
        self:drawText("Baseline Rage (hover a number for details)",16,self.auspiceLabelY,1,1,1,1,UIFont.Small)
    end
    self:drawText("Wolf Gear (saves immediately, change any time)",16,self.gearY-21,1,1,1,1,UIFont.Small)
    self:drawText("Berzerker Tail (saves immediately, change any time)",16,self.tailY-21,1,1,1,1,UIFont.Small)
    self:drawText("Berzerker Legs (saves immediately, change any time)",16,self.legsY-21,1,1,1,1,UIFont.Small)
    if not self.cursed and self.glabroHeadY then
        self:drawText("Near-Human Head (saves immediately, change any time)",16,self.glabroHeadY-21,1,1,1,1,UIFont.Small)
    end
    self:drawText(Coat.footerText(self.locked),16,self.footerY,0.8,0.8,0.8,1,UIFont.Small)
    -- Heavier (2 px) outline around whichever option is selected in each row.
    if self.drawRectBorder then
        local c=Coat.SELECTED_BORDER
        for _,list in ipairs({self.trueButtons or {},self.coatButtons or {},self.auspiceButtons or {},
                self.gearButtons or {},self.tailButtons or {},self.legsButtons or {},self.glabroHeadButtons or {}}) do
            for _,b in ipairs(list) do
                if b.selected and b.getX then
                    local bx,by,bw,bh=b:getX(),b:getY(),b:getWidth(),b:getHeight()
                    self:drawRectBorder(bx-1,by-1,bw+2,bh+2,c.a,c.r,c.g,c.b)
                    self:drawRectBorder(bx-2,by-2,bw+4,bh+4,c.a*0.6,c.r,c.g,c.b)
                end
            end
        end
    end
end
-- 0.4.42: one name for the window and the footer tip. 0.4.45: "Werewolf
-- Startup"; reopened from the Rage panel's Startup button (the world
-- context entry is gone).
Coat.TITLE = "Werewolf Startup"
Coat.REOPEN_BUTTON = "Startup"
function Coat.footerText(locked)
    return "Reopen later: Rage panel > " .. Coat.REOPEN_BUTTON .. "."
end
function WTAGarouCoatWindow:chooseGear(button)
    local player=self.player
    if player:isDead() or not WTAGarou.HasGarouTrait(player) then self:close(); return end
    WTAGarou.Net.ToServer(player,"SelectWolfGear",{variant=button.gear})
end
function WTAGarouCoatWindow:updateGear(key)
    self.wolfGear=WTAGarou.WolfGearKey(key)
    for _,button in ipairs(self.gearButtons or {}) do
        markSelected(button,button.gear==self.wolfGear)
    end
end
function WTAGarouCoatWindow:chooseTail(button)
    local player=self.player
    if player:isDead() or not WTAGarou.HasGarouTrait(player) then self:close(); return end
    local wanted=(button.tail==true)
    local changed=(wanted~=self.crinosTail)
    self:updateTail(wanted)
    WTAGarou.Net.ToServer(player,"SelectCrinosTail",{tail=wanted})
    if changed then Coat.playCosmeticWhoosh(player) end
end
function WTAGarouCoatWindow:updateTail(on)
    self.crinosTail=WTAGarou.CrinosTailOn(on)
    for _,button in ipairs(self.tailButtons or {}) do
        markSelected(button,button.tail==self.crinosTail)
    end
end
function WTAGarouCoatWindow:chooseLegs(button)
    local player=self.player
    if player:isDead() or not WTAGarou.HasGarouTrait(player) then self:close(); return end
    local wanted=(button.legs==true)
    local changed=(wanted~=self.crinosLegs)
    self:updateLegs(wanted)
    WTAGarou.Net.ToServer(player,"SelectCrinosLegs",{legs=wanted})
    if changed then Coat.playCosmeticWhoosh(player) end
end
function WTAGarouCoatWindow:updateLegs(on)
    self.crinosLegs=WTAGarou.CrinosLegsOn(on)
    for _,button in ipairs(self.legsButtons or {}) do
        markSelected(button,button.legs==self.crinosLegs)
    end
end
function WTAGarouCoatWindow:chooseGlabroHead(button)
    local player=self.player
    if self.cursed or player:isDead() or not WTAGarou.HasGarouTrait(player) then self:close(); return end
    local wanted=(button.head==true)
    local changed=(wanted~=self.glabroHead)
    self:updateGlabroHead(wanted)
    WTAGarou.Net.ToServer(player,"SelectGlabroHead",{head=wanted})
    if changed then Coat.playCosmeticWhoosh(player) end
end
function WTAGarouCoatWindow:updateGlabroHead(on)
    self.glabroHead=WTAGarou.GlabroHeadOn(on)
    for _,button in ipairs(self.glabroHeadButtons or {}) do
        markSelected(button,button.head==self.glabroHead)
    end
end
function WTAGarouCoatWindow:chooseAuspice(button)
    if self.auspiceLocked then return end
    self.auspice=button.auspice
    for _,b in ipairs(self.auspiceButtons or {}) do markSelected(b,b.auspice==self.auspice) end
    self:refreshLock()
end
function WTAGarouCoatWindow:chooseTrueForm(button)
    if self.locked then return end
    self.trueForm=button.trueForm
    for _,b in ipairs(self.trueButtons) do markSelected(b,b.trueForm==self.trueForm) end
end
-- Coat clicks only stage the choice; nothing is sent until Confirm.
function WTAGarouCoatWindow:choose(button)
    if self.locked then return end
    self.coat=button.coat
    for _,b in ipairs(self.coatButtons or {}) do markSelected(b,b.coat==self.coat) end
    self:refreshLock()
end
function WTAGarouCoatWindow:confirm()
    local player=self.player
    if player:isDead() or not WTAGarou.HasGarouTrait(player) then self:close(); return end
    if self.cursed then
        if self.locked or not WTAGarou.ValidWolfCoat(self.coat) then return end
        local text=string.format("Are you sure?\n\nCoat: %s\n\nThis locks for this character. Wolf gear and cosmetics can still be changed.",
            WTAGarou.WolfCoats[self.coat].label)
        if ISModalDialog then
            local w,h=340,160
            local modal=ISModalDialog:new(self.x+(self.width-w)/2,self.y+(self.height-h)/2,w,h,text,true,self,WTAGarouCoatWindow.onConfirmDialog)
            modal:initialise(); modal:addToUIManager()
            if modal.setAlwaysOnTop then modal:setAlwaysOnTop(true) end
            self.modal=modal
        else
            self:onConfirmDialog({internal="YES"})
        end
        return
    end
    if self.auspiceLocked or not WTAGarou.ValidAuspice(self.auspice) then return end
    if not self.locked and not WTAGarou.ValidWolfCoat(self.coat) then return end
    local a=WTAGarou.AuspiceByKey(self.auspice)
    local text
    if self.locked then
        text=string.format("Are you sure?\n\nBaseline Rage: %d (%s)\n\nThis locks for this character.",a.baseline,a.moon)
    else
        text=string.format("Are you sure?\n\nOrigin: %s\nCoat: %s\nBaseline Rage: %d (%s)\n\nThese lock for this character. Wolf gear and cosmetics can still be changed.",
            WTAGarou.TrueFormLabel(self.trueForm),WTAGarou.WolfCoats[self.coat].label,a.baseline,a.moon)
    end
    if ISModalDialog then
        local w,h=340,190
        local modal=ISModalDialog:new(self.x+(self.width-w)/2,self.y+(self.height-h)/2,w,h,text,true,self,WTAGarouCoatWindow.onConfirmDialog)
        modal:initialise(); modal:addToUIManager()
        if modal.setAlwaysOnTop then modal:setAlwaysOnTop(true) end
        self.modal=modal
    else
        self:onConfirmDialog({internal="YES"})
    end
end
function WTAGarouCoatWindow:onConfirmDialog(button)
    self.modal=nil
    if not button or button.internal~="YES" then return end
    local player=self.player
    if player:isDead() or not WTAGarou.HasGarouTrait(player) then self:close(); return end
    local d=WTAGarou.GetData(player)
    if self.cursed then
        if self.locked or not WTAGarou.ValidWolfCoat(self.coat) then return end
        WTAGarou.Net.ToServer(player,"SelectWolfCoat",{coat=self.coat,trueForm="Homid",confirm=true})
        if WTAGarou.IdentityLocked(d) then
            self:applyLock({identityLocked=true,coat=d.wolfCoat,trueForm=d.trueForm,auspiceLocked=true})
        end
        return
    end
    if self.auspiceLocked or not WTAGarou.ValidAuspice(self.auspice) then return end
    if self.locked then
        -- Pre-0.4.45 save: the coat/true form are already locked, send them back unchanged.
        WTAGarou.Net.ToServer(player,"SelectWolfCoat",{coat=d.wolfCoat,trueForm=d.trueForm,auspice=self.auspice,confirm=true})
    else
        if not WTAGarou.ValidWolfCoat(self.coat) then return end
        WTAGarou.Net.ToServer(player,"SelectWolfCoat",{coat=self.coat,trueForm=self.trueForm,auspice=self.auspice,confirm=true})
    end
    -- Single player answers in-process; multiplayer locks when the reply lands.
    if WTAGarou.IdentityLocked(d) then
        self:applyLock({identityLocked=true,coat=d.wolfCoat,trueForm=d.trueForm,
            auspice=d.auspice,auspiceLocked=WTAGarou.AuspiceLocked(d)})
    end
    -- Keep the picker open so the gear row below remains reachable.
end
function WTAGarouCoatWindow:applyLock(args)
    if args.identityLocked then
        self.locked=true
        if WTAGarou.ValidWolfCoat(args.coat) then self.coat=args.coat end
        if WTAGarou.ValidTrueForm(args.trueForm) then self.trueForm=args.trueForm end
        for _,b in ipairs(self.trueButtons or {}) do markSelected(b,b.trueForm==self.trueForm) end
        for _,b in ipairs(self.coatButtons or {}) do markSelected(b,b.coat==self.coat) end
        self:setTitle(Coat.TITLE)
    end
    if args.auspiceLocked then
        self.auspiceLocked=true
        if WTAGarou.ValidAuspice(args.auspice) then self.auspice=args.auspice end
        for _,b in ipairs(self.auspiceButtons or {}) do markSelected(b,b.auspice==self.auspice) end
    end
    self:refreshLock()
end
function Coat.open(player)
    if not player or player:isDead() or not showWerewolfUI(player) then return end
    if windows[player] then windows[player]:close() end
    local window=WTAGarouCoatWindow:new(player)
    window:initialise(); window:addToUIManager()
    windows[player]=window
end
function Coat.receive(args, recipient)
    if type(args)~="table" or (args.coat~="" and not WTAGarou.ValidWolfCoat(args.coat)) then return end
    if args.wolfGearVariant~=nil and not WTAGarou.ValidWolfGear(args.wolfGearVariant) then return end
    if args.crinosTail~=nil and type(args.crinosTail)~="boolean" then return end
    if args.crinosLegs~=nil and type(args.crinosLegs)~="boolean" then return end
    if args.glabroHead~=nil and type(args.glabroHead)~="boolean" then return end
    local player=recipient
    if not player and WTAGarou.Net.IsSinglePlayer() then
        player=getSpecificPlayer(tonumber(args.playerNum) or 0)
    elseif not player and type(args.onlineID)=="number" and args.onlineID>=0 then
        -- Server playerNum is NOT the receiving client's split-screen index.
        for i=0,(getNumActivePlayers and getNumActivePlayers() or 4)-1 do
            local p=getSpecificPlayer(i)
            if p and p:getOnlineID()==args.onlineID then player=p; break end
        end
    end
    if not player then return end
    ready[player]=true
    local data=WTAGarou.GetData(player)
    data.wolfGearVariant=WTAGarou.WolfGearKey(args.wolfGearVariant)
    if args.crinosTail~=nil then data.crinosTail=(args.crinosTail==true) end
    if args.crinosLegs~=nil then data.crinosLegs=(args.crinosLegs==true) end
    if args.glabroHead~=nil then data.glabroHead=args.glabroHead==true or nil end
    data.wolfCoat=args.coat~="" and args.coat or nil
    if WTAGarou.ValidTrueForm(args.trueForm) then data.trueForm=args.trueForm end
    data.identityLocked=args.identityLocked==true or nil
    if args.auspiceLocked~=nil then
        data.auspiceLocked=args.auspiceLocked==true or nil
        data.auspice=WTAGarou.ValidAuspice(args.auspice) and args.auspice or nil
    end
    if windows[player] then
        windows[player]:updateGear(data.wolfGearVariant)
        windows[player]:updateTail(data.crinosTail)
        windows[player]:updateLegs(data.crinosLegs)
        windows[player]:updateGlabroHead(data.glabroHead)
        windows[player]:applyLock(args)
    end
    if WTAGarou.ValidWolfCoat(args.coat) then
        data.isGarou=true
        data.wolfCoatTexture=WTAGarou.WolfCoats[args.coat].path
    end
    if WTAGarou.Forms and WTAGarou.Forms[args.form] then data.form=args.form end
    if WTAGarou.Visual then WTAGarou.Visual.refresh(player,true) end
end
Events.OnPlayerUpdate.Add(function(player)
    if player.isLocalPlayer and not player:isLocalPlayer() then return end
    if not player:isDead() then Coat.sweepStale() end
    if prompted[player] or player:isDead() or not showWerewolfUI(player) then return end
    if not WTAGarou.Net.IsSinglePlayer() and not ready[player] then
        local now=getTimestamp()
        if not requested[player] or now-requested[player]>=5 then
            requested[player]=now
            WTAGarou.Net.ToServer(player,"RequestWolfCoat",{})
        end
        return
    end
    prompted[player]=true
    -- Next update (single player): a respawned character that is the same
    -- person gets its locked Startup choices back before the panel decision.
    -- Multiplayer asks the server, which does the same before replying.
    if WTAGarou.Net.IsSinglePlayer() then WTAGarou.IdentityLedger.reconcile(player) end
    local data=WTAGarou.GetData(player)
    if not WTAGarou.ValidWolfCoat(data.wolfCoat) or not WTAGarou.ValidTrueForm(data.trueForm)
            or not WTAGarou.AuspiceLocked(data) then Coat.open(player) end
end)
-- 0.4.45: no world context entry any more; the Rage panel's Startup button
-- (WTAGarouHUD) calls Coat.open / Coat.toggle.
function Coat.toggle(player)
    player=player or getPlayer()
    if windows[player] then windows[player]:close(); return end
    Coat.open(player)
end
function WTAGarouCoatWindow:close()
    if windows[self.player]==self then windows[self.player]=nil end
    ISCollapsableWindow.close(self)
end
-- Next update: the Startup panel must not outlive its character. A new
-- character in single player ("Continue with a new character") reuses slot 0,
-- so the old panel (and its staged Origin/coat/baseline picks) could be
-- carried onto the next character. close() only hides the window; these
-- helpers remove it and drop every per-character flag.
windowStale=function(w)
    local p=w and w.player
    if not p then return true end
    if p:isDead() then return true end
    local cur=getSpecificPlayer and getSpecificPlayer(p:getPlayerNum()) or nil
    return cur~=nil and cur~=p
end
function Coat.destroy(w)
    if not w then return end
    if w.modal and w.modal.removeFromUIManager then pcall(w.modal.removeFromUIManager,w.modal) end
    w.modal=nil
    if windows[w.player]==w then windows[w.player]=nil end
    w.destroyed=true
    if w.setVisible then w:setVisible(false) end
    if w.removeFromUIManager then w:removeFromUIManager() end
end
function Coat.windowFor(player) return windows[player] end
function Coat.forgetPlayer(player)
    ready[player]=nil; requested[player]=nil; prompted[player]=nil; lastCosmeticWhoosh[player]=nil
end
-- Remove every panel that belongs to a dead or replaced character.
function Coat.sweepStale()
    for _,w in pairs(windows) do
        if windowStale(w) then Coat.destroy(w) end
    end
end
Events.OnPlayerDeath.Add(function(player)
    if windows[player] then Coat.destroy(windows[player]) end
    Coat.forgetPlayer(player)
end)
-- The new character starts clean: no leftover panel from the old one, and the
-- Startup prompt is evaluated again from the new character's own data.
if Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function(_index,player)
    if not player then return end
    Coat.sweepStale()
    local num=player.getPlayerNum and player:getPlayerNum() or nil
    for _,w in pairs(windows) do
        if w.player~=player and w.player.getPlayerNum and w.player:getPlayerNum()==num then Coat.destroy(w) end
    end
    if windows[player] and windows[player].player~=player then Coat.destroy(windows[player]) end
    Coat.forgetPlayer(player)
end) end
