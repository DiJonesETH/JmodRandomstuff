-- chaff and flare dispenser
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezcagm_sticker"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ Countermeasure Launcher"
ENT.Information = "Chaff and flare dispenser"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Model = "models/hunter/blocks/cube025x05x025.mdl"
ENT.Mass = 25
ENT.MeshName = "launcher"
ENT.MeshYaw = 90
ENT.MaxLoad = 30 -- of each kind

ENT.EZconsumes = {JMod.EZ_RESOURCE_TYPES.CHEMICALS, JMod.EZ_RESOURCE_TYPES.ALUMINUM}

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "Flares")
	self:NetworkVar("Int", 1, "Chaff")
end

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:CustomInit()
		self.NextShot = {flare = 0, chaff = 0}
		self.NextLoad = 0

		if not self.Loaded then
			self.Loaded = true
			-- crafted launchers come loaded as well, the recipe has the propellant and aluminum for it
			self:SetFlares(self.MaxLoad)
			self:SetChaff(self.MaxLoad)
		end
	end

	function ENT:Dispense(kind)
		local now = CurTime()
		if self.Broken or self.NextShot[kind] > now then return false end
		local flare = kind == "flare"
		local left = flare and self:GetFlares() or self:GetChaff()
		if left <= 0 then return false end
		self.NextShot[kind] = now + .2
		if flare then self:SetFlares(left - 1) else self:SetChaff(left - 1) end
		local up, side = self:GetUp(), self:GetRight() * math.random(-1, 1)
		local ent = ents.Create("ent_jack_gmod_ezcagm_decoy")
		if not IsValid(ent) then return false end
		ent.DecoyKind = kind
		-- flares sit in the front half of the block, chaff in the rear half
		ent:SetPos(self:LocalToWorld(self:OBBCenter() + Vector(0, flare and -5 or 5, 10)))
		ent.LaunchVel = CAGM.TargetVel(self) + (up + side * .6 + VectorRand() * .15):GetNormalized() * 550
		JMod.SetEZowner(ent, JMod.GetEZowner(self))
		ent:Spawn()
		ent:Activate()
		self:EmitSound(flare and "snds_jack_gmod/flaregun_fire.ogg" or "snd_jack_grenadethrow.ogg", 75, math.random(95, 110))

		return true
	end

	function ENT:OnUsed(ply)
		if not (self:Dispense("flare") or self:Dispense("chaff")) then self:EmitSound("snd_jack_turretclick.ogg", 60, 100) end
		JMod.Hint(ply, "cagm hint launcher")
	end

	-- one unit of chemicals is one flare, one unit of aluminum is one chaff cartridge
	function ENT:TryLoadResource(typ, amt)
		if amt <= 0 or self.NextLoad > CurTime() then return 0 end
		local flare = typ == JMod.EZ_RESOURCE_TYPES.CHEMICALS
		if not flare and typ ~= JMod.EZ_RESOURCE_TYPES.ALUMINUM then return 0 end
		local have = flare and self:GetFlares() or self:GetChaff()
		local add = math.floor(math.min(self.MaxLoad - have, amt))
		if add <= 0 then return 0 end
		self.NextLoad = CurTime() + .5
		if flare then self:SetFlares(have + add) else self:SetChaff(have + add) end
		self:EmitSound("snd_jack_turretammoload.ogg", 65, math.random(95, 110))

		return add
	end

	-- a mounted launcher has no collisions of its own, so look for a crate held next to it
	function ENT:Think()
		if IsValid(self:GetParent()) then
			for _, ent in ipairs(ents.FindInSphere(self:GetPos(), 40)) do
				if ent.IsJackyEZresource and ent:IsPlayerHolding() and ent.GetResource then
					local have = ent:GetResource()
					local used = self:TryLoadResource(ent.EZsupplies, have)

					if used >= have and used > 0 then
						ent:Remove()
					elseif used > 0 then
						ent:SetEZsupplies(ent.EZsupplies, have - used)
					end
				end
			end
		end

		self:NextThink(CurTime() + .5)

		return true
	end
elseif CLIENT then
	function ENT:DrawExtra()
		if EyePos():DistToSqr(self:GetPos()) > 200 * 200 then return end
		local c = self:OBBCenter()

		for s = -1, 1, 2 do
			-- on both ends of the block
			local ang = self:LocalToWorldAngles(Angle(0, s > 0 and 180 or 0, 90))
			cam.Start3D2D(self:LocalToWorld(c + Vector(0, s * 11.95, 2.2)), ang, .035)
			draw.SimpleText("F " .. self:GetFlares() .. "  C " .. self:GetChaff(), "CAGM-Title", 0, 0, Color(255, 200, 60), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			cam.End3D2D()
		end
	end

	language.Add("ent_jack_gmod_ezcmlauncher", "EZ Countermeasure Launcher")
end
