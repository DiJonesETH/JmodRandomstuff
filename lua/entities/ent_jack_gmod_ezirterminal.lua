-- passive counterpart of the radar: finds flying targets by their heat, RWRs stay silent
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezsarhradar"
ENT.PrintName = "EZ IR Terminal"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.Information = "Passive IR search and track"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Emits = false
ENT.CameraView = true -- thermal camera instead of the scope
ENT.HintKey = "cagm hint irterm"
ENT.MenuTitle = "cagm ir title"
ENT.MeshBody, ENT.MeshHead = "ir_terminal", "ir_head"
-- set to false because GMod merges tables with those of the base class
ENT.LinkClasses = {
	ent_jack_gmod_ezherocket_ir = true,
	ent_jack_gmod_ezcagm_sarh = false,
	ent_jack_gmod_ezherocket_sarh = false,
	ent_jack_gmod_ezherocket_arh = false
}

function ENT:GetRange()
	return JMod.CAGM.CV.IRRange:GetFloat()
end

if CLIENT then language.Add("ent_jack_gmod_ezirterminal", "EZ IR Terminal") end
