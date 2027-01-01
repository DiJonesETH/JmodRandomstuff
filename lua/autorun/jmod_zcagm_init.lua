-- CAGM (Correction And Gliding Module) - add-on for JMod
-- The name keeps this file after jmod_init.lua in the autorun order.
AddCSLuaFile()

JMod = JMod or {}
JMod.CAGM = JMod.CAGM or {}

local Shared = {"sh_core.lua", "sh_lang.lua"}
local Client = {"cl_models.lua", "cl_manpad.lua", "cl_ui_gnss.lua", "cl_ui_radar.lua", "cl_ui_tv.lua", "cl_ui_ir.lua", "cl_ui_phased.lua", "cl_hud.lua"}
local Server = {"sv_targets.lua", "sv_guidance.lua", "sv_net.lua"}

for _, f in ipairs(Shared) do
	AddCSLuaFile("jmod_cagm/" .. f)
	include("jmod_cagm/" .. f)
end

for _, f in ipairs(Client) do
	if SERVER then
		AddCSLuaFile("jmod_cagm/" .. f)
	else
		include("jmod_cagm/" .. f)
	end
end

if SERVER then
	for _, f in ipairs(Server) do include("jmod_cagm/" .. f) end
end

hook.Add("Initialize", "CAGM_CheckJMod", function()
	if not JMod.EZ_RESOURCE_TYPES then
		ErrorNoHalt("[CAGM] JMod is not installed, this add-on can not work without it: https://github.com/Jackarunda/gmod\n")
	end
end)
