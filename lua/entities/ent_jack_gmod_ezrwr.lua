-- radar warning receiver: shows who paints the vehicle and fires countermeasures on a missile launch
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezcagm_sticker"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ RWR"
ENT.Information = "Radar warning receiver"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.MeshName = "rwr"
ENT.MAX_THREATS = 4

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "Level")
	self:NetworkVar("Bool", 0, "Auto")
	self:NetworkVar("Int", 1, "Flares")
	self:NetworkVar("Int", 2, "Chaff")

	for i = 1, self.MAX_THREATS do
		self:NetworkVar("Int", 2 + i, "ThreatLevel" .. i)
		self:NetworkVar("Vector", i - 1, "ThreatPos" .. i)
	end
end

if SERVER then
	local CAGM = JMod.CAGM
	local Memory = {[1] = 1.6, [2] = .6, [3] = .5} -- seconds a threat is remembered, by level
	local Beep = {[1] = {1.6, 90}, [2] = {.35, 130}, [3] = {.12, 180}} -- interval, pitch

	function ENT:CustomInit()
		self.Threats = {}
		self.NextBeep, self.NextBurst, self.NextCrew = 0, 0, 0
		self:SetAuto(true)
		self:SetLevel(0)
		CAGM.RWRs[self] = true
	end

	function ENT:OnRemove()
		CAGM.RWRs[self] = nil
	end

	function ENT:OnUsed(ply)
		self:SetAuto(not self:GetAuto())
		self:EmitSound("buttons/button14.wav", 60, self:GetAuto() and 120 or 80)
	end

	function ENT:RegisterThreat(level, source)
		if not IsValid(self:GetParent()) then return end
		local t = self.Threats[source]

		if not t then
			t = {level = 0, bursts = 0}
			self.Threats[source] = t
		end

		-- a radar that both searches and locks counts as a lock until the lock fades
		if level >= t.level or t.expires < CurTime() then
			t.level = level
			t.expires = CurTime() + Memory[level]
		end
	end

	function ENT:Countermeasures(now)
		if not self:GetAuto() or self.NextBurst > now then return end

		for _, t in pairs(self.Threats) do
			if t.level == CAGM.THREAT_LAUNCH and t.bursts < 10 then
				t.bursts = t.bursts + 1
				self.NextBurst = now + .45

				for _, l in ipairs(CAGM.GetLaunchers(self)) do
					l:Dispense("chaff")
					l:Dispense("flare")
				end

				return
			end
		end
	end

	function ENT:Think()
		local now, list = CurTime(), {}

		for source, t in pairs(self.Threats) do
			if not IsValid(source) or t.expires < now then
				self.Threats[source] = nil
			else
				list[#list + 1] = {level = t.level, pos = source:GetPos()}
			end
		end

		table.sort(list, function(a, b) return a.level > b.level end)
		local top = list[1] and list[1].level or 0
		self:SetLevel(top)

		for i = 1, self.MAX_THREATS do
			self["SetThreatLevel" .. i](self, list[i] and list[i].level or 0)
			if list[i] then self["SetThreatPos" .. i](self, list[i].pos) end
		end

		if top > 0 and self.NextBeep < now then
			self.NextBeep = now + Beep[top][1]
			self:EmitSound("buttons/blip1.wav", top == 3 and 80 or 70, Beep[top][2])
		end

		if top == CAGM.THREAT_LAUNCH then self:Countermeasures(now) end

		if self.NextCrew < now then
			self.NextCrew = now + .5
			self:UpdateCrew()
		end

		self:NextThink(now + .1)

		return true
	end

	-- tells everyone aboard which RWR to show on their HUD
	function ENT:UpdateCrew()
		if not IsValid(self:GetParent()) then return end
		local flares, chaff = 0, 0

		for _, l in ipairs(CAGM.GetLaunchers(self)) do
			flares, chaff = flares + l:GetFlares(), chaff + l:GetChaff()
		end

		self:SetFlares(flares)
		self:SetChaff(chaff)

		for _, ply in player.Iterator() do
			if ply:InVehicle() and ply:GetNW2Entity("CAGM_RWR") ~= self and CAGM.SamePlatform(ply, self) then ply:SetNW2Entity("CAGM_RWR", self) end
		end
	end

	hook.Add("PlayerLeaveVehicle", "CAGM_RWR", function(ply) ply:SetNW2Entity("CAGM_RWR", NULL) end)
elseif CLIENT then
	local CAGM = JMod.CAGM

	function ENT:DrawExtra()
		if EyePos():DistToSqr(self:GetPos()) > 300 * 300 then return end
		local top = self:LocalToWorld(self:OBBCenter() + Vector(0, 0, 2.35))
		cam.Start3D2D(top, self:LocalToWorldAngles(Angle(0, -90, 0)), .025)
		CAGM.DrawRWRScope(self, 0, 0, 125, self:GetAngles().y)
		cam.End3D2D()
	end

	language.Add("ent_jack_gmod_ezrwr", "EZ RWR")
end
