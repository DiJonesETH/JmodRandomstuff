-- one charge of IR smoke: flies for a moment, then becomes a cloud
AddCSLuaFile()
ENT.Type = "anim"
ENT.Author = "CAGM"
ENT.PrintName = "EZ IR Smoke"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.Model = "models/hunter/blocks/cube025x025x025.mdl" -- never drawn
ENT.Radius = 330
ENT.FlyTime = .7
ENT.CloudTime = 14

function ENT:SetupDataTables()
	self:NetworkVar("Bool", 0, "Cloud")
end

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:Initialize()
		self:SetModel(self.Model)
		self:PhysicsInitSphere(3, "metal")
		self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
		self:DrawShadow(false)
		local phys = self:GetPhysicsObject()

		if IsValid(phys) then
			phys:SetMass(3)
			phys:Wake()
			phys:SetVelocity(self.LaunchVel or vector_origin)
		end

		self.BurstAt = CurTime() + self.FlyTime
	end

	function ENT:Think()
		local now = CurTime()

		if not self:GetCloud() then
			if now >= self.BurstAt then
				self:SetCloud(true)
				local phys = self:GetPhysicsObject()
				if IsValid(phys) then phys:EnableMotion(false) end
				self:SetNotSolid(true)
				self:EmitSound("snd_jack_sminepop.ogg", 80, 90)
				SafeRemoveEntityDelayed(self, self.CloudTime)
			end
		else
			-- grows within a second, thins out at the end
			local age = now - self.BurstAt
			CAGM.Smokes[self] = self.Radius * math.Clamp(math.min(age, (self.CloudTime - age) / 3), 0, 1)
		end

		self:NextThink(now + .05)

		return true
	end

	function ENT:OnRemove()
		CAGM.Smokes[self] = nil
	end
elseif CLIENT then
	function ENT:Initialize()
		self.NextPuff, self.Puffs = 0, 0
	end

	function ENT:Think()
		if self.NextPuff > CurTime() then return end
		local cloud = self:GetCloud()
		-- a quick burst first, then just enough to keep the cloud thick
		self.NextPuff = CurTime() + (not cloud and .04 or self.Puffs < 25 and .03 or .22)
		local pos = self:GetPos()
		local emitter = ParticleEmitter(pos)
		if not emitter then return end
		if cloud then self.Puffs = self.Puffs + 1 end

		for _ = 1, cloud and 2 or 1 do
			local p = emitter:Add("particle/smokestack", pos + (cloud and VectorRand() * self.Radius * .35 or vector_origin))

			if p then
				local c = math.random(150, 185)
				p:SetVelocity(cloud and VectorRand() * 130 or vector_origin)
				p:SetAirResistance(120)
				p:SetDieTime(cloud and math.Rand(3, 5) or .5)
				p:SetStartAlpha(cloud and 235 or 120)
				p:SetEndAlpha(0)
				p:SetStartSize(cloud and 90 or 6)
				p:SetEndSize(cloud and math.random(190, 260) or 22)
				p:SetRoll(math.Rand(-3, 3))
				p:SetRollDelta(math.Rand(-.3, .3))
				p:SetColor(c, c, c + 8)
				p:SetLighting(false)
			end
		end

		emitter:Finish()
	end

	function ENT:Draw()
	end
end
