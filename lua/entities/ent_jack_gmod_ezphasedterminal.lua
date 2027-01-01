-- console of the EZ Phased Array Radar: everything on the map that its arrays can reach, in the air and on the ground
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezsarhradar"
ENT.PrintName = "EZ Phased Array Terminal"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.Information = "Shows what an EZ Phased Array Radar sees"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Mass = 150
ENT.MapView = true -- map with contacts instead of the scope
ENT.HintKey = "cagm hint phasedterm"
ENT.MenuTitle = "cagm phased title"
ENT.MeshBody, ENT.MeshHead = "phased_terminal", false
ENT.MaxContacts = 120
ENT.ScanTime, ENT.SendTime = 1, .5

local STATE_ON = 1

function ENT:CustomSetupDataTables()
	self:NetworkVar("Entity", 0, "Lock")
	self:NetworkVar("Int", 2, "ContactCount")
	self:NetworkVar("Entity", 1, "Station")
	self:NetworkVar("Vector", 0, "MapMins") -- clients do not know the bounds of the map
	self:NetworkVar("Vector", 1, "MapMaxs")
end

function ENT:GetRange()
	return 1e6
end

-- the radar this terminal shows, if it is running
function ENT:GetRunningStation()
	local station = self:GetStation()

	return IsValid(station) and station.IsPhasedRadar and station:GetState() == STATE_ON and station or nil
end

function ENT:GetAntennaPos()
	local station = self:GetStation()

	return IsValid(station) and station.GetArrayPoints and station:LocalToWorld(station:GetArrayPoints()[1]) or self:LocalToWorld(self:OBBCenter())
end

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:CustomInit()
		baseclass.Get("ent_jack_gmod_ezsarhradar").CustomInit(self)
		local mins, maxs = CAGM.GetMapBounds()
		self:SetMapMins(mins)
		self:SetMapMaxs(maxs)
		self.NextLink = CurTime() + .5
	end

	-- RWRs point to the building
	function ENT:GetEmitter()
		local station = self:GetStation()

		return IsValid(station) and station or self
	end

	-- nearest radar on the map that the owner may use, for terminals without one
	function ENT:FindStation()
		local owner, best, bestDist = JMod.GetEZowner(self)

		for _, s in ipairs(ents.FindByClass("ent_jack_gmod_ezphasedradar")) do
			if s:GetState() >= 0 and (JMod.GetEZowner(s) == owner or JMod.ShouldAllowControl(s, owner, true)) then
				local d = s:GetPos():DistToSqr(self:GetPos())
				if not best or d < bestDist then best, bestDist = s, d end
			end
		end

		if best then self:SetStation(best) end
	end

	function ENT:TurnOn(ply)
		local station = self:GetStation()
		if IsValid(station) then station:TurnOn(ply) end
		baseclass.Get("ent_jack_gmod_ezsarhradar").TurnOn(self, ply)
	end

	function ENT:CanSee(ent)
		local station = self:GetRunningStation()

		return station ~= nil and station:CanReach(ent)
	end

	function ENT:IsContact(ent)
		return not CAGM.SamePlatform(ent, self:GetEmitter())
	end

	function ENT:Think()
		if self.NextLink < CurTime() then
			self.NextLink = CurTime() + 2
			local station = self:GetStation()
			if not IsValid(station) or station:GetState() < 0 then self:FindStation() end
		end

		return baseclass.Get("ent_jack_gmod_ezsarhradar").Think(self)
	end
elseif CLIENT then
	language.Add("ent_jack_gmod_ezphasedterminal", "EZ Phased Array Terminal")
end
