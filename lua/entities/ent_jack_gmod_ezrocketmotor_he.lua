-- High-Energy version of JMod's rocket motor, made for the CAGM SARH
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezrocketmotor"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ High-Energy Rocket Motor"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.ThrustPower = 60000 -- the regular motor has 20000
ENT.CAGM_HighEnergy = true
ENT.CAGM_HalfLength = 10.3 -- mesh origin to the front end

if SERVER then
	function ENT:Launch()
		-- the physics engine caps everything at 4000 units/s by default
		local settings = physenv.GetPerformanceSettings()

		if settings and (settings.MaxVelocity or 0) < 7500 then
			settings.MaxVelocity = 7500
			physenv.SetPerformanceSettings(settings)
		end

		baseclass.Get("ent_jack_gmod_ezrocketmotor").Launch(self)
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	local Glow = Material("mat_jack_gmod_glowsprite")
	CAGM.SetupRender(ENT)

	function ENT:Draw()
		self:SetRenderBounds(Vector(-20, -20, -30), Vector(20, 20, 20))
		-- a mounted motor follows the size of its module
		local parent = self:GetParent()
		local scale = IsValid(parent) and parent.IsCAGM and parent:GetVisScale() or 1
		CAGM.DrawPart(self, CAGM.GetModel("motor_he"), CAGM.BaseMatrix(self, nil, scale))
		if self:GetState() ~= 2 then return end
		self.BurnoutTime = self.BurnoutTime or CurTime() + 2.5
		if self.BurnoutTime < CurTime() then return end
		local pos, dir = self:GetPos(), -self:GetUp()
		render.SetMaterial(Glow)

		for i = 1, 14 do
			local size = (15 - i) * 7
			render.DrawSprite(pos + dir * (14 + i * 13 + math.random(0, 10)), size, size, Color(255, 235 - i * 9, 190 - i * 13, 255))
		end

		local light = DynamicLight(self:EntIndex())

		if light then
			light.pos = pos + dir * 60
			light.r, light.g, light.b = 255, 200, 140
			light.brightness = 4
			light.Decay = 400
			light.Size = 900
			light.DieTime = CurTime() + .3
		end
	end

	language.Add("ent_jack_gmod_ezrocketmotor_he", "EZ High-Energy Rocket Motor")
end
