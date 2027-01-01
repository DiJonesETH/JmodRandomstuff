-- CAGM-G: flies to coordinates
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezcagm_base"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ CAGM GNSS"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Kind = "gnss"
ENT.ShortName = "CAGM-G"

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:Upload(pos)
		if self.InFlight then return false end
		self:SetTarget(pos)
		self:SetHasTarget(true)
		self:EmitSound("snds_jack_gmod/tone_good.ogg", 65, 110)

		return true
	end

	function ENT:Guide(phys, pos, vel, dt)
		if not self:GetHasTarget() then return end
		local target = self:GetTarget()
		local to = target - pos
		local dist, spd = to:Length(), vel:Length()
		local boosting = self:IsBoosting()

		-- the target slipped inside the turn circle: come down instead of circling around it
		local turnRadius = spd / math.rad(self.Flight.TurnRate)
		if vel:Dot(to) < 0 and dist < turnRadius * 2 and not boosting then return (to:GetNormalized() - Vector(0, 0, 1.5)):GetNormalized() end

		if not self.Ceiling then
			local up = CAGM.WorldTrace(pos, pos + Vector(0, 0, 30000))
			self.Ceiling = up.HitPos.z - 600
		end

		if not boosting and self:IsPowered() then
			local cruise = CAGM.CruisePoint(pos, target, self.Ceiling)
			if cruise then return (cruise - pos):GetNormalized() end
		end

		return (CAGM.LoftPoint(pos, target, self.Ceiling, boosting) - pos):GetNormalized()
	end

	function ENT:OnFlightStart()
		self.Ceiling = nil
	end
elseif CLIENT then
	language.Add("ent_jack_gmod_ezcagm_gnss", "EZ CAGM GNSS")
end
