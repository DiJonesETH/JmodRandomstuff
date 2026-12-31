-- turbojet: for everything up to the size of the EZ Bomb and the EZ Nuke, too weak for the really big bombs
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezcagm_engine"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ Turbojet Engine"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Mass = 35
ENT.BurnRate = 100 / 45
ENT.Speed = 1700
ENT.Accel = 800
ENT.RatedMass = 200 -- the EZ Big Bomb has 300
ENT.RatedLength = 160
ENT.MeshName = "turbojet"
ENT.BurnSound = "thrusters/jet02.wav"
ENT.BurnPitch = 110
ENT.StartSound = "snds_jack_gmod/ezsentry_startup.ogg"
ENT.StartPitch = 70

if CLIENT then
	ENT.GaugeSide, ENT.GaugeUp = 6.6, 1.2

	function ENT:DrawExtra(base, burning)
		self:SpinPart("turbojet_fan", base, {15.5, 0, 1.2}, burning, 2100)
	end

	language.Add("ent_jack_gmod_ezturbojet", "EZ Turbojet Engine")
end
