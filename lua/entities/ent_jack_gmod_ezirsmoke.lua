-- IR smoke screen: three mortars that hide a vehicle from TV and IR seekers
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezcagm_sticker"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ IR Smoke Screen"
ENT.Information = "Three IR smoke charges"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Model = "models/hunter/blocks/cube025x05x025.mdl" -- collision only
ENT.Mass = 25
ENT.MeshName = "smoke"
ENT.MeshYaw = 90
ENT.MaxCharges = 3
ENT.ChargeCost = 5 -- chemicals per charge
ENT.EZconsumes = {JMod.EZ_RESOURCE_TYPES.CHEMICALS}

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "Charges")
end

if SERVER then
	function ENT:CustomInit()
		self.NextLoad = 0

		if not self.Loaded then
			self.Loaded = true
			self:SetCharges(self.MaxCharges)
		end
	end

	-- fires everything that is loaded, returns the number of charges
	function ENT:Fire3()
		local n = self.Broken and 0 or self:GetCharges()
		if n <= 0 then return 0 end
		self:SetCharges(0)
		local vel = JMod.CAGM.TargetVel(self)

		for i = 1, n do
			local tube = JMod.CAGM.SmokeTubes[i]
			local lean, yaw = math.rad(40), math.rad(tube[2])
			-- same tubes as in the model, turned by MeshYaw: entity +X is the front
			local dir = Vector(math.sin(lean) * math.cos(yaw), math.sin(lean) * math.sin(yaw), math.cos(lean))
			local ent = ents.Create("ent_jack_gmod_ezcagm_smoke")

			if IsValid(ent) then
				ent:SetPos(self:LocalToWorld(self:OBBCenter() + Vector(-2, tube[1], 0) + dir * 12))
				ent.LaunchVel = vel + (self:LocalToWorld(dir) - self:GetPos()) * 520
				JMod.SetEZowner(ent, JMod.GetEZowner(self))
				ent:Spawn()
				ent:Activate()
			end
		end

		self:EmitSound("snd_jack_grenadethrow.ogg", 80, 80)

		return n
	end

	function ENT:OnUsed(ply)
		if self:Fire3() == 0 then self:EmitSound("snd_jack_turretclick.ogg", 60, 100) end
		JMod.Hint(ply, "cagm hint smoke")
	end

	function ENT:TryLoadResource(typ, amt)
		if typ ~= JMod.EZ_RESOURCE_TYPES.CHEMICALS or self.NextLoad > CurTime() then return 0 end
		local add = math.min(self.MaxCharges - self:GetCharges(), math.floor(amt / self.ChargeCost))
		if add <= 0 then return 0 end
		self.NextLoad = CurTime() + .5
		self:SetCharges(self:GetCharges() + add)
		self:EmitSound("snd_jack_turretammoload.ogg", 65, 90)

		return add * self.ChargeCost
	end

	function ENT:Think()
		self:PollCrates()
		self:NextThink(CurTime() + .5)

		return true
	end
elseif CLIENT then
	language.Add("ent_jack_gmod_ezirsmoke", "EZ IR Smoke Screen")
end
