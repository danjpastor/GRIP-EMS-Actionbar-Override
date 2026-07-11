local ADDON_NAME, NS = ...

NS.addonName = ADDON_NAME
NS.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")) or "dev"
NS.GRIPEMS = nil
NS.PLUGIN_ID = "grip_ems_actionbar_overrides"
NS.PLUGIN_NAME = "GRIP-EMS Actionbar Overrides"
NS.ActionBarOverrides = NS.ActionBarOverrides or {}

_G.GRIPEMS_ActionBarOverrides = NS

function NS:Print(msg)
    local ems = _G.GRIPEMS
    if ems and ems.Print then
        ems:Print(msg)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cff00cc66GRIP-EMS Actionbar Overrides:|r " .. tostring(msg))
    end
end

function NS:Debug(msg)
    local ems = _G.GRIPEMS
    if ems and ems.Debug then
        ems:Debug("[Actionbar Overrides Plugin] %s", tostring(msg))
    end
end


local function DispatchStandaloneSlash(input)
    local abo = NS.ActionBarOverrides
    if abo and abo.HandleSlashCommand then
        abo:HandleSlashCommand(input)
        return
    end
    NS:Print("Actionbar Overrides is loading. Try /reload, or check the AddOns list if this repeats.")
end

SLASH_GRIPEMSABO1 = "/gemsabo"
SLASH_GRIPEMSABO2 = "/gripabo"
SlashCmdList["GRIPEMSABO"] = DispatchStandaloneSlash
