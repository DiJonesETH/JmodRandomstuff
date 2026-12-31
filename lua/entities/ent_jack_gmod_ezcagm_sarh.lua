-- CAGM-S: homes in on whatever the linked radar illuminates
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezcagm_base"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ CAGM SARH"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Kind = "sarh"
ENT.ShortName = "CAGM-S"
ENT.FuseRadius = 170
ENT.TrackCone = 75

ENT.MotorClasses = {
	ent_jack_gmod_ezrocketmotor = true,
	ent_jack_gmod_ezrocketmotor_he = true
}

ENT.Flight = {
	Stall = 500,
	TurnRate = 170,
	Lift = 1,
	Drag = 1.6e-5,
	Glide = 4,
	TurnDrag = .06,
	BodyRate = 420
}

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:OnFlightStart()
		self.Prey, self.SeenDecoys, self.NextNotify = nil, {}, 0

		-- not linked by hand: take any friendly radar that has a lock right now
		if not IsValid(self:GetRadar()) then
			for _, r in ipairs(ents.FindByClass("ent_jack_gmod_ezsarhradar")) do
				if IsValid(r:GetLock()) and JMod.ShouldAllowControl(r, JMod.GetEZowner(self), false) then
					self:SetRadar(r)
					break
				end
			end
		end
	end

	-- Doppler gate: a target flying across the beam looks just as slow as a chaff cloud
	function ENT:ChaffChance(target, radar)
		local vel = CAGM.TargetVel(target)
		local spd = vel:Length()
		if spd < 50 then return .15 end
		local radial = math.abs(vel:Dot((CAGM.TargetPos(target) - radar:GetPos()):GetNormalized())) / spd

		return .03 + .12 * (1 - radial) -- per cartridge, an RWR fires a whole series
	end

	function ENT:Guide(phys, pos, vel, dt)
		local now = CurTime()
		local radar = self:GetRadar()
		local lit = IsValid(radar) and radar:GetIlluminated() or nil
		local look = phys:LocalToWorldVector(self.Nose)
		local prey = self.Prey

		-- the target sees the guidance illumination for as long as the missile is on its way, fooled or not
		if IsValid(lit) and self.NextNotify <= now and (now - self.FlightStart < 2.5 or (CAGM.TargetPos(lit) - pos):Dot(vel) > 0) then
			self.NextNotify = now + .1
			CAGM.NotifyThreat(lit, CAGM.THREAT_LAUNCH, self)
		end

		if IsValid(prey) and CAGM.Decoys[prey] and IsValid(lit) then
			-- guiding on chaff: stay on it until it is gone or passed
			if (CAGM.TargetPos(prey) - pos):Dot(vel) < 0 then prey = nil end
		else
			prey = nil
		end

		if not IsValid(prey) and IsValid(lit) then
			local d = (CAGM.TargetPos(lit) - pos):GetNormalized()
			-- while boosting off the rail the missile still has to turn towards the target
			local cone = now - self.FlightStart < 2.5 and 180 or self.TrackCone

			if d:Dot(look) >= math.cos(math.rad(cone)) - 1e-3 and CAGM.HasLOS(pos, CAGM.TargetPos(lit)) then
				prey = CAGM.RollDecoys(pos, lit, "chaff", self.SeenDecoys, self:ChaffChance(lit, radar)) or lit
			end
		end

		self.Prey = prey

		if not IsValid(prey) then
			if self:GetHasTarget() then self:SetHasTarget(false) end
			-- coast and hope that the lock comes back
			if vel:LengthSqr() < 1 then return look end

			return self:IsBoosting() and vel:GetNormalized() or nil
		end

		if (self.NextLook or 0) < now then
			self.NextLook = now + .1
			self:SetTarget(CAGM.TargetPos(prey))
			self:SetHasTarget(true)
		end

		local tpos, tvel = CAGM.TargetPos(prey), CAGM.TargetVel(prey)

		return (CAGM.LeadPoint(pos, math.max(vel:Length(), 800), tpos, tvel) - pos):GetNormalized(), prey, tvel
	end
elseif CLIENT then
	language.Add("ent_jack_gmod_ezcagm_sarh", "EZ CAGM SARH")
end
