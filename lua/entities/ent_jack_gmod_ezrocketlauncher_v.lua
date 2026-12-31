-- four cells that point straight up: needs no aiming, the rockets turn to the target after the launch
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezrocketlauncher"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.Information = "Holds four guided EZ rockets, launches them upwards"
ENT.PrintName = "EZ Vertical Rocket Launcher"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Mass = 300
ENT.SpawnHeight = 58
ENT.ShortName = "VLS"
ENT.MeshName, ENT.HeadMesh = "launcher_v", false
ENT.LabelPos = Vector(17.6, 0, 22)
ENT.StraightTime = .3
ENT.HalfSize = Vector(17, 17, 56)
-- unguided rockets would come down on the launcher. set to false because GMod merges tables with those of the base class
ENT.RocketClasses = {ent_jack_gmod_ezherocket = false, ent_jack_gmod_ezheatrocket = false}
ENT.Slots = {
	{Vector(8.3, 8.3, 9), Vector(0, 0, 1), Vector(1, 0, 0)},
	{Vector(8.3, -8.3, 9), Vector(0, 0, 1), Vector(1, 0, 0)},
	{Vector(-8.3, 8.3, 9), Vector(0, 0, 1), Vector(1, 0, 0)},
	{Vector(-8.3, -8.3, 9), Vector(0, 0, 1), Vector(1, 0, 0)}
}

if SERVER then
	function ENT:InitPhysics()
		self:PhysicsInitBox(-self.HalfSize, self.HalfSize)
		self:SetCollisionBounds(-self.HalfSize, self.HalfSize)
	end
end

if CLIENT then language.Add("ent_jack_gmod_ezrocketlauncher_v", "EZ Vertical Rocket Launcher") end
