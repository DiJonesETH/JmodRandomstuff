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
ENT.SearchCone = 55 -- degrees around a line that points somewhat below the nose
ENT.TrackCone = 85 -- degrees off the nose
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
		self.Prey, self.Picked, self.OperatorPos, self.LostSince = ent, ent, pos, nil
		self:ShowTarget(ent, pos)
	end

	function ENT:ClearOperatorTarget()
		self.Prey, self.Picked, self.OperatorPos, self.LostSince = nil, nil, nil, nil
		self:ShowTarget()
	end

	-- tells the terminal and the eyeball where to look
	function ENT:ShowTarget(ent, pos)
		local has = IsValid(ent) or pos ~= nil
		self:SetTargetEnt(IsValid(ent) and ent or NULL)
		if has then self:SetTarget(pos or CAGM.TargetPos(ent)) end
		if self:GetHasTarget() ~= has then self:SetHasTarget(has) end
	end

	-- the operator may pick anything, also props and machines the seeker would not look for by itself
	function ENT:IsTrackable(ent)
		if not IsValid(ent) then return false end
		if CAGM.Decoys[ent] or CAGM.Classify(ent) then return true end
		if ent ~= self.Picked then return false end

		return not (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) or ent:Health() > 0
	end

	-- before the drop: keep following what the operator picked
	function ENT:IdleTrack(now)
		local ent = self.Picked
		if not ent then return end

		if self:IsTrackable(ent) and CAGM.CanSeeEntity(self:GetSeekerPos(), ent, true) then
			self.LostSince = nil
		else
			self.LostSince = self.LostSince or now
			if not self:IsTrackable(ent) or now - self.LostSince > 3 then return self:ClearOperatorTarget() end
		end

		self:ShowTarget(ent)
	end

	function ENT:PostEntityPaste(...)
		baseclass.Get("ent_jack_gmod_ezcagm_base").PostEntityPaste(self, ...)
		self:ClearOperatorTarget()
	end

	function ENT:FindPrey(pos, look)
		local range = CAGM.CV.SeekerRange:GetFloat()
		local owner = JMod.GetEZowner(self)
		-- targets of a bomb are mostly below it
		look = (look - Vector(0, 0, .35)):GetNormalized()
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

						if (not best or score > bestScore) and CAGM.CanSeeEntity(pos, ent, true) then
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
			local alive = self:IsTrackable(prey)
			local d = CAGM.TargetPos(prey) - pos
			local visible = alive and d:GetNormalized():Dot(look) > math.cos(math.rad(self.TrackCone)) and CAGM.CanSeeEntity(pos, prey, true)

			if visible then
				self.LostSince = nil
			else
				self.LostSince = self.LostSince or now
				if not alive or now - self.LostSince > (prey == self.Picked and 2 or .7) then prey, self.LostSince = nil, nil end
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
			if self:GetHasTarget() then self:ShowTarget() end
			-- keep gliding ahead, slightly nose down, while the seeker looks around
			local flat = Vector(vel.x, vel.y, 0)
			if flat:LengthSqr() < 1 then flat = Vector(look.x, look.y, 0) end
			flat:Normalize()

			-- with thrust there is no need to come down: search from a safe height
			if self:IsPowered() or self:IsBoosting() then
				return CAGM.WorldTrace(pos, pos - Vector(0, 0, 1200)).Hit and (flat + Vector(0, 0, .26)):GetNormalized() or flat
			end

			return (flat - Vector(0, 0, .3)):GetNormalized()
		end

		local tpos, tvel = CAGM.TargetPos(prey), CAGM.TargetVel(prey)

		if (self.NextLook or 0) < now then
			self.NextLook = now + .1
			self:ShowTarget(prey)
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
