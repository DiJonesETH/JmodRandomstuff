-- ramjet: strong enough for every bomb, holds one speed, burns its fuel in 20 seconds
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezcagm_engine"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ Ramjet Engine"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.BurnRate = 5
ENT.Accel = 1500 -- has to beat gravity
ENT.HoldsSpeed = true

function ENT:GetCruiseSpeed()
	return JMod.CAGM.CV.RamjetSpeed:GetFloat()
end

if CLIENT then
	language.Add("ent_jack_gmod_ezramjet", "EZ Ramjet Engine")
end
