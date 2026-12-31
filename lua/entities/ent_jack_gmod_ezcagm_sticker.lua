-- base for equipment that sticks to vehicles (RWR, countermeasure launcher)
AddCSLuaFile()
ENT.Type = "anim"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ Vehicle Equipment"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.NoSitAllowed = true
ENT.JModEZstorable = true
ENT.JModPreferredCarryAngles = Angle(0, 0, 0)
ENT.Model = "models/hunter/blocks/cube025x025x025.mdl" -- collision only
ENT.Mass = 15
ENT.Integrity = 100
ENT.MeshName = "rwr"
ENT.MeshYaw = 0

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:SpawnFunction(ply, tr, class)
		local ent = ents.Create(class or self.ClassName)
		ent:SetAngles(Angle(0, ply:EyeAngles().y, 0))
		ent:SetPos(tr.HitPos + tr.HitNormal * 10)
		JMod.SetEZowner(ent, ply)
		ent.SpawnFull = true
		ent:Spawn()
		ent:Activate()
		JMod.Hint(ply, ent:GetClass())

		return ent
	end

	function ENT:Initialize()
		self:SetModel(self.Model)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		self:DrawShadow(true)
		self:SetUseType(ONOFF_USE)
		local phys = self:GetPhysicsObject()

		if IsValid(phys) then
			phys:SetMass(self.Mass)
			phys:SetMaterial("metal")
			phys:Wake()
		end

		self.NextStick = 0
		if self.CustomInit then self:CustomInit() end
	end

	function ENT:PhysicsCollide(data)
		if data.DeltaTime > .2 and data.Speed > 50 then self:EmitSound("Metal_Box.ImpactSoft") end
	end

	function ENT:Use(ply, _, useType)
		if not (IsValid(ply) and ply:IsPlayer()) then return end

		if useType == USE_ON then
			if not JMod.ShouldAllowControl(self, ply, true) then return end
			JMod.SetEZowner(self, ply)
			local stuck = IsValid(self:GetParent())

			if stuck and not JMod.IsAltUsing(ply) then
				if self.OnUsed then self:OnUsed(ply) end

				return
			end

			if stuck then
				self:Unstick()
				self:SetPos(ply:GetShootPos() + ply:GetAimVector() * 35)
			end

			ply:PickupObject(self)
			self.NextStick = CurTime() + .4
			JMod.Hint(ply, "cagm hint sticker")
		elseif useType == USE_OFF and self:IsPlayerHolding() and self.NextStick < CurTime() then
			local tr = util.QuickTrace(ply:GetShootPos(), ply:GetAimVector() * 100, {self, ply})
			local ent = tr.Entity
			if not (tr.Hit and IsValid(ent)) or ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot() then return end
			if not IsValid(CAGM.Root(ent):GetPhysicsObject()) then return end
			ply:DropObject()
			self:StickTo(ent, tr.HitPos, tr.HitNormal, ply:GetAimVector())
		end
	end

	function ENT:StickTo(ent, pos, normal, dir)
		self.NextStick = CurTime() + .5
		local fwd = dir - normal * dir:Dot(normal)
		if fwd:LengthSqr() < .01 then fwd = normal:Angle():Up() end
		self:SetAngles(fwd:GetNormalized():AngleEx(normal))
		pos = pos + normal * (self:OBBMaxs().z - self:OBBMins().z) * .5
		self:SetPos(pos)
		self:SetPos(pos - (self:LocalToWorld(self:OBBCenter()) - pos))
		self:SetParent(ent)
		self:EmitSound("snd_jack_metallicload.ogg", 65, 110)
	end

	function ENT:Unstick()
		self:SetParent(nil)
		local phys = self:GetPhysicsObject()

		if IsValid(phys) then
			phys:EnableMotion(true)
			phys:Wake()
		end

		self:EmitSound("snd_jack_metallicclick.ogg", 65, 90)
	end

	function ENT:OnTakeDamage(dmg)
		if not IsValid(self:GetParent()) then self:TakePhysicsDamage(dmg) end
		self.Integrity = self.Integrity - dmg:GetDamage()

		if self.Integrity <= 0 and not self.Broken then
			self.Broken = true
			self:EmitSound("snd_jack_turretbreak.ogg", 70, math.random(80, 120))
			for _ = 1, 8 do JMod.DamageSpark(self) end
			SafeRemoveEntityDelayed(self, .1)
		end
	end

	-- mounted equipment has no collisions of its own, so look for a resource crate held next to it
	function ENT:PollCrates()
		if not IsValid(self:GetParent()) then return end

		for _, ent in ipairs(ents.FindInSphere(self:GetPos(), 40)) do
			if ent.IsJackyEZresource and ent.GetResource and ent:IsPlayerHolding() then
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

	-- parents are not kept by the duplicator
	function ENT:PreEntityCopy()
		local parent = self:GetParent()
		self.CAGM_DupeParent = IsValid(parent) and {Index = parent:EntIndex(), Pos = parent:WorldToLocal(self:GetPos()), Ang = parent:WorldToLocalAngles(self:GetAngles())} or nil
	end

	function ENT:PostEntityPaste(ply, _, created)
		JMod.SetEZowner(self, ply)
		if self.CustomInit then self:CustomInit() end
		local d = self.CAGM_DupeParent
		local parent = d and created[d.Index]

		if IsValid(parent) then
			self:SetPos(parent:LocalToWorld(d.Pos))
			self:SetAngles(parent:LocalToWorldAngles(d.Ang))
			self:SetParent(parent)
		end
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	CAGM.SetupRender(ENT)

	function ENT:Draw()
		CAGM.DrawPart(self, CAGM.GetModel(self.MeshName), CAGM.BaseMatrix(self, self.MeshYaw))
		if self.DrawExtra then self:DrawExtra() end
	end
end
