-- CAGM-T: finds its target with a TV/IR seeker
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezcagm_base"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ CAGM TV-IR"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Kind = "tvir"
ENT.ShortName = "CAGM-T"
ENT.FuseRadius = 60
ENT.SearchCone = 45 -- degrees off the nose
ENT.TrackCone = 65
ENT.FlareChance = .2 -- per flare
ENT.IRCMChance = .06 -- per quarter second, the TV channel helps against jammers

ENT.Flight = {
	Stall = 420,
	TurnRate = 75,
	Lift = .95,
	Drag = 4e-5,
	Glide = 7,
	TurnDrag = .1,
	BodyRate = 260
}

if SERVER then
	local CAGM = JMod.CAGM

	-- how well something stands out for the seeker
	local function Signature(ent, kind)
		local s = kind == "vehicle" and 1.6 or kind == "npc" and 1 or .8

		for _, fn in ipairs({"GetEngineActive", "EngineActive", "IsEngineOn"}) do
			if isfunction(ent[fn]) then
				local ok, on = pcall(ent[fn], ent)
				if ok and on == true then s = s + .8 break end
			end
		end

		if ent:IsOnFire() then s = s + 1 end

		return s
	end

	function ENT:OnFlightStart()
		self.NextSearch, self.NextJam, self.LostSince, self.SeenDecoys = 0, 0, nil, {}
	end

	-- the operator of the TV-IR terminal points at an entity or at a place
	function ENT:SetOperatorTarget(ent, pos)
		self.Prey, self.OperatorPos, self.LostSince = ent, pos, nil
		self:SetTarget(pos or CAGM.TargetPos(ent))
		self:SetHasTarget(true)
	end

	function ENT:ClearOperatorTarget()
		self.Prey, self.OperatorPos = nil, nil
		self:SetHasTarget(false)
	end

	function ENT:FindPrey(pos, look)
		local range = CAGM.CV.SeekerRange:GetFloat()
		local owner = JMod.GetEZowner(self)
		local minDot = math.cos(math.rad(self.SearchCone))
		local best, bestScore

		for _, c in ipairs(CAGM.GetCandidates()) do
			local ent = c.ent

			if IsValid(ent) and CAGM.Classify(ent) and not self:IsOwnStuff(ent) and not CAGM.IsFriendly(owner, ent) then
				local d = CAGM.TargetPos(ent) - pos
				local dist = d:Length()

				if dist < range and dist > 1 then
					local dot = d:Dot(look) / dist

					if dot > minDot then
						local score = Signature(ent, c.kind) * (dot - minDot + .15) * (1.3 - dist / range)

						if (not best or score > bestScore) and CAGM.HasOptics(pos, CAGM.TargetPos(ent)) then
							best, bestScore = ent, score
						end
					end
				end
			end
		end

		return best
	end

	function ENT:Guide(phys, pos, vel, dt)
		local now, spd = CurTime(), vel:Length()
		local look = phys:LocalToWorldVector(self.Nose)
		if self.OperatorPos then return (self.OperatorPos - pos):GetNormalized() end
		local prey = self.Prey

		if IsValid(prey) then
			local alive = CAGM.Decoys[prey] or CAGM.Classify(prey)
			local d = CAGM.TargetPos(prey) - pos
			local visible = alive and d:GetNormalized():Dot(look) > math.cos(math.rad(self.TrackCone)) and CAGM.HasOptics(pos, CAGM.TargetPos(prey))

			if visible then
				self.LostSince = nil
			else
				self.LostSince = self.LostSince or now
				if not alive or now - self.LostSince > .7 then prey, self.LostSince = nil, nil end
			end
		else
			prey = nil
		end

		if not prey and self.NextSearch < now then
			self.NextSearch = now + .2
			prey = self:FindPrey(pos, look)
			if prey then self:EmitSound("snd_jack_missilelock.ogg", 75, 110) end
		end

		if prey and not CAGM.Decoys[prey] then prey = CAGM.RollDecoys(pos, prey, "flare", self.SeenDecoys, self.FlareChance) or prey end
		if prey and self.NextJam < now then
			self.NextJam = now + .25

			if CAGM.RollIRCM(prey, self.IRCMChance) then
				prey = nil
				self.NextSearch = now + 2
			end
		end

		self.Prey = prey

		if not prey then
			if self:GetHasTarget() then self:SetHasTarget(false) end
			-- keep gliding ahead, slightly nose down, while the seeker looks around
			local flat = Vector(vel.x, vel.y, 0)
			if flat:LengthSqr() < 1 then flat = Vector(look.x, look.y, 0) end
			flat:Normalize()

			return (flat - Vector(0, 0, .3)):GetNormalized()
		end

		local tpos, tvel = CAGM.TargetPos(prey), CAGM.TargetVel(prey)

		if (self.NextLook or 0) < now then
			self.NextLook = now + .1
			self:SetTarget(tpos)
			self:SetHasTarget(true)
		end

		return (CAGM.LeadPoint(pos, math.max(spd, 200), tpos, tvel) - pos):GetNormalized(), prey, tvel
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	local Glow = Material("sprites/light_glow02_add")

	function ENT:DrawExtra(base)
		-- the eyeball follows the target, or slowly scans when there is none
		local want = Angle(0, 0, 0)
		local eye = CAGM.SeekerPos.tvir
		local m = CAGM.SubMatrix(base, eye)

		if self:GetHasTarget() then
			local origin = self:LocalToWorld(m:GetTranslation())
			local rel = self:WorldToLocal(origin + (self:GetTarget() - origin):GetNormalized() * 100) - m:GetTranslation()
			-- entity space -> mesh space (yaw 90)
			want = Vector(rel.y, -rel.x, rel.z):Angle()
			want:Normalize()
			want.p, want.y = math.Clamp(want.p, -60, 60), math.Clamp(want.y, -60, 60)
		elseif self:GetDeployed() then
			want = Angle(math.sin(CurTime() * 1.7) * 14 + 10, math.sin(CurTime() * 2.6) * 32, 0)
		end

		self.EyeAng = LerpAngle(math.min(FrameTime() * 8, 1), self.EyeAng or Angle(0, 0, 0), want)
		m:Rotate(self.EyeAng)
		CAGM.DrawPart(self, CAGM.GetModel("tvir_eye"), m)

		if self:GetHasTarget() then
			render.SetMaterial(Glow)
			m:Translate(Vector(4.4, 1.1, .5))
			render.DrawSprite(self:LocalToWorld(m:GetTranslation()), 5, 5, Color(255, 60, 40))
		end
	end

	language.Add("ent_jack_gmod_ezcagm_tvir", "EZ CAGM TV-IR")
end
