-- 500cc boxer with a pusher propeller: slow and frugal, for bombs smaller and lighter than the EZ Bomb
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezcagm_engine"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ 500cc 4-Stroke Engine"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Mass = 25
ENT.BurnRate = 100 / 120 -- two minutes
ENT.Speed = 1000
ENT.Accel = 350
ENT.RatedMass = 100 -- the EZ Bomb has 150
ENT.RatedLength = 96
ENT.MeshName = "piston"
ENT.BurnSound = "vehicles/airboat/fan_motor_fullthrottle_loop1.wav"
ENT.BurnPitch = 115
ENT.StartSound = "vehicles/airboat/fan_motor_start1.wav"
ENT.StartPitch = 115

if CLIENT then
	ENT.GaugeSide, ENT.GaugeUp = 1.7, -1.5

	function ENT:DrawExtra(base, burning)
		self:SpinPart("piston_prop", base, {-21.5, 0, 8}, burning, 2600)
	end

	function ENT:DrawFlame()
	end

	language.Add("ent_jack_gmod_ezpistonengine", "EZ 500cc 4-Stroke Engine")
end
