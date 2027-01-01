-- fire control radar: finds airborne targets, illuminates one of them for CAGM SARH modules
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezmachine_base"
ENT.PrintName = "EZ SARH Radar"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.Information = "Finds air targets and illuminates them"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Model = "models/hunter/blocks/cube075x075x075.mdl" -- collision only
ENT.Mass = 200
ENT.SpawnHeight = 20
ENT.JModPreferredCarryAngles = Angle(0, 180, 0)
ENT.EZbuoyancy = .3

ENT.StaticPerfSpecs = {
	MaxDurability = 100,
	MaxElectricity = 200,
	Armor = 1
}

ENT.LinkClasses = {
	ent_jack_gmod_ezcagm_sarh = true,
	ent_jack_gmod_ezherocket_sarh = true,
	ent_jack_gmod_ezherocket_arh = true,
	ent_jack_gmod_ezrocketlauncher = true,
	ent_jack_gmod_ezrocketlauncher_v = true
}
ENT.Emits = true -- seen by RWRs
ENT.MaxContacts = 40
ENT.ScanTime, ENT.SendTime = .5, .25
ENT.HintKey = "cagm hint radar"
ENT.MenuTitle = "cagm radar title"
ENT.MeshBody, ENT.MeshHead, ENT.HeadAxle = "radar", "radar_head", 9

local STATE_BROKEN, STATE_OFF, STATE_ON = -1, 0, 1

function ENT:CustomSetupDataTables()
	self:NetworkVar("Entity", 0, "Lock")
	self:NetworkVar("Int", 2, "ContactCount")
end

function ENT:GetRange()
	return JMod.CAGM.CV.RadarRange:GetFloat()
end

-- above the console, where the dish is
function ENT:GetAntennaPos()
	return self:LocalToWorld(self:OBBCenter() + Vector(-4, 0, 35))
end

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:CustomInit()
		self.Contacts, self.Viewers = {}, {}
		self.NextScan, self.NextSend, self.NextUseTime = 0, 0, 0
	end

	function ENT:TurnOn(ply)
		if self:GetState() ~= STATE_OFF then return end

		if self:GetElectricity() <= 0 then
			JMod.Hint(ply or JMod.GetEZowner(self), "nopower")

			return
		end

		self:SetState(STATE_ON)
		self:EmitSound("snds_jack_gmod/ezsentry_startup.ogg", 65, 110)
	end

	function ENT:TurnOff()
		if self:GetState() <= STATE_OFF then return end
		self:SetState(STATE_OFF)
		self:StopWork()
		self:EmitSound("snds_jack_gmod/ezsentry_shutdown.ogg", 65, 110)
	end

	function ENT:StopWork()
		self.Contacts = {}
		self:SetContactCount(0)
		self:SetLock(NULL)
	end

	ENT.OnBreak = ENT.StopWork

	function ENT:Use(ply)
		if not (IsValid(ply) and ply:IsPlayer()) or self.NextUseTime > CurTime() then return end
		self.NextUseTime = CurTime() + .3
		if self:GetState() < 0 then return JMod.Hint(ply, "destroyed") end
		if not IsValid(JMod.GetEZowner(self)) then JMod.SetEZowner(self, ply) end

		if JMod.IsAltUsing(ply) then
			if not JMod.ShouldAllowControl(self, ply, true) then return end
			if self:GetState() == STATE_ON then self:TurnOff() else self:TurnOn(ply) end

			return
		end

		if self:GetState() == STATE_OFF and JMod.ShouldAllowControl(self, ply, true) then self:TurnOn(ply) end
		self.Viewers[ply] = CurTime() + 3
		CAGM.OpenRadar(self, ply)
		JMod.Hint(ply, self.HintKey)
	end

	-- what RWRs point to
	function ENT:GetEmitter()
		return self
	end

	-- is this something for the list, apart from being in sight
	function ENT:IsContact(ent)
		return CAGM.IsAirborne(ent)
	end

	-- can the beam reach this entity
	function ENT:CanSee(ent, rangeMult)
		local pos, from = CAGM.TargetPos(ent), self:GetAntennaPos()
		local range = self:GetRange() * (rangeMult or 1)

		return pos:DistToSqr(from) < range * range and CAGM.CanSeeEntity(from, ent, not self.Emits)
	end

	function ENT:Scan()
		local contacts = {}

		for _, c in ipairs(CAGM.GetCandidates()) do
			local ent = c.ent

			if IsValid(ent) and CAGM.Classify(ent) and not CAGM.SamePlatform(ent, self) and self:IsContact(ent) and self:CanSee(ent) then
				contacts[#contacts + 1] = {ent = ent, kind = c.kind, friendly = CAGM.IsFriendly(JMod.GetEZowner(self), ent), air = CAGM.IsAirborne(ent)}
				if self.Emits then CAGM.NotifyThreat(ent, CAGM.THREAT_SEARCH, self:GetEmitter()) end
				if #contacts >= self.MaxContacts then break end
			end
		end

		if #contacts > #self.Contacts then self:EmitSound("buttons/blip1.wav", 60, 130) end
		self.Contacts = contacts
		self:SetContactCount(#contacts)
	end

	function ENT:TryLock(ent)
		if self:GetState() ~= STATE_ON or not IsValid(ent) then return false end

		for _, c in ipairs(self.Contacts) do
			if c.ent == ent then
				self:SetLock(ent)
				self.LostSince = nil
				self:EmitSound("snd_jack_missilelock.ogg", 65, 100)

				return true
			end
		end

		return false
	end

	-- the entity a missile can home in on right now
	function ENT:GetIlluminated()
		if self:GetState() ~= STATE_ON or self.LostSince then return end
		local lock = self:GetLock()

		return IsValid(lock) and lock or nil
	end

	function ENT:KeepLock()
		local lock = self:GetLock()
		if not IsValid(lock) then return end
		local now = CurTime()
		-- a tracked target may dip lower than what is needed to be detected
		if CAGM.Classify(lock) and self:CanSee(lock, 1.1) then
			self.LostSince = nil
			if self.Emits then CAGM.NotifyThreat(lock, CAGM.THREAT_LOCK, self:GetEmitter()) end
		else
			self.LostSince = self.LostSince or now

			if now - self.LostSince > 1.5 then
				self:SetLock(NULL)
				self.LostSince = nil
				self:EmitSound("snd_jack_uifail.ogg", 65, 100)
			end
		end
	end

	function ENT:Think()
		local now = CurTime()

		if self:GetState() == STATE_ON then
			self:ConsumeElectricity(.03)

			if self:GetState() == STATE_ON then
				self:KeepLock()

				if self.NextScan < now then
					self.NextScan = now + self.ScanTime
					self:Scan()
				end
			end
		end

		if self.NextSend < now then
			self.NextSend = now + self.SendTime
			CAGM.SendContacts(self)
		end

		self:NextThink(now + .1)

		return true
	end

	function ENT:OnPostEntityPaste()
		self.Viewers, self.Contacts = {}, {}
		self:SetLock(NULL)
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	CAGM.SetupRender(ENT)

	function ENT:Draw()
		self:SetRenderBounds(Vector(-40, -40, -40), Vector(40, 40, 70))
		local base = CAGM.BaseMatrix(self)
		CAGM.DrawPart(self, CAGM.GetModel(self.MeshBody), base)
		-- dish: sweeps, or stares at the locked target
		local on, lock = self:GetState() == STATE_ON, self:GetLock()
		self.HeadYaw, self.HeadPitch = self.HeadYaw or 0, self.HeadPitch or 0

		if on and (self.ViewUntil or 0) > CurTime() then
			self.HeadYaw, self.HeadPitch = self.ViewYaw, self.ViewPitch
		elseif on and IsValid(lock) then
			local rel = self:WorldToLocal(lock:WorldSpaceCenter()) - self:WorldToLocal(self:GetAntennaPos())
			local ang = rel:Angle()
			self.HeadYaw = math.ApproachAngle(self.HeadYaw, ang.y, FrameTime() * 360)
			self.HeadPitch = math.ApproachAngle(self.HeadPitch, math.Clamp(math.NormalizeAngle(ang.p), -80, 10), FrameTime() * 180)
		elseif on then
			self.HeadYaw = (self.HeadYaw + FrameTime() * 180) % 360
			self.HeadPitch = math.ApproachAngle(self.HeadPitch, -12, FrameTime() * 60)
		end

		if self.MeshHead then
			local m = CAGM.SubMatrix(base, CAGM.RadarMast, Angle(0, self.HeadYaw, 0))
			-- tilt around the yoke axle, 9 units above the mast
			m:Translate(Vector(0, 0, self.HeadAxle))
			m:Rotate(Angle(self.HeadPitch, 0, 0))
			m:Translate(Vector(0, 0, -self.HeadAxle))
			CAGM.DrawPart(self, CAGM.GetModel(self.MeshHead), m)
		end

		if self:GetState() < 0 or self:GetElectricity() <= 0 or EyePos():DistToSqr(self:GetPos()) > 600 * 600 then return end

		CAGM.DrawConsoleScreen(self, function(w, h)
			local cx, cy, r = h / 2, h / 2, h / 2 - 14
			local col = Color(110, 255, 150)
			for i = 1, 3 do surface.DrawCircle(cx, cy, r * i / 3, 110, 255, 150, 90) end

			if on then
				local a = math.rad(self.HeadYaw)
				surface.SetDrawColor(col)
				surface.DrawLine(cx, cy, cx - math.sin(a) * r, cy - math.cos(a) * r)
			end

			local x = h + (w - h) / 2
			draw.SimpleText(on and "ON" or CAGM.L("cagm standby"), "CAGM-Title", x, 30, on and col or Color(220, 180, 60), TEXT_ALIGN_CENTER)
			draw.SimpleText(CAGM.L("cagm contacts"), "CAGM-Text", x, 95, col, TEXT_ALIGN_CENTER)
			draw.SimpleText(self:GetContactCount(), "CAGM-Title", x, 120, col, TEXT_ALIGN_CENTER)

			if IsValid(lock) and CurTime() % .6 < .4 then
				draw.SimpleText(CAGM.L("cagm lock"), "CAGM-Title", x, 200, Color(255, 70, 50), TEXT_ALIGN_CENTER)
			end
		end)
	end

	language.Add("ent_jack_gmod_ezsarhradar", "EZ SARH Radar")
end
