--[[
    WTAGarou - Silver on doors, bars and barricades: server commands (Next update)

    Two client commands, both re-checked here (the client is only a report):
      SilverObjectTouch  a werewolf's bare hand met a coat: kind nil/"window"
                         (opened a window with coated bars), "door" (opened
                         a coated door), "hit" (punched or clawed a coated
                         barricade). Next update: door and hit added.
      SilverObjectSpend  a savage werewolf burned on a coated door or barricade; spend a use
    SilverObjectSync is sent the other way (server to every client) by
    SO.sync whenever a coat changes.
    The coat action, the unbarricade burn and the barricade coat hand-over
    run inside the vanilla actions' complete() (WTAGarouSilverObjects.lua),
    so they need no command.
]]

require "WTAGarouSilverObjects"

local SO = WTAGarou.SilverObjects

if Events and Events.OnClientCommand then
    Events.OnClientCommand.Add(function(module, command, player, args)
        if module ~= "WTAGarou" or not (isServer and isServer()) then return end
        if command == SO.CMD_TOUCH then
            local ok, err = pcall(SO.serveTouch, player, args)
            if not ok then print("[WTAGarou][Silver] SilverObjectTouch failed: " .. tostring(err)) end
        elseif command == SO.CMD_SPEND then
            local ok, err = pcall(SO.serveSpend, player, args)
            if not ok then print("[WTAGarou][Silver] SilverObjectSpend failed: " .. tostring(err)) end
        end
    end)
end
