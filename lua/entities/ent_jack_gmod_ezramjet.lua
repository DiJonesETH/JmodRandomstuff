-- Ramjet pod for EZ bombs: lights up in the air and holds one speed until the fuel runs out
AddCSLuaFile()
ENT.Type = "anim"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.Information = "Sticks to any EZ bomb, runs on EZ Fuel"
ENT.PrintName = "EZ Ramjet Engine"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.NoSitAllowed = true
---
ENT.JModPreferredCarryAngles = Angle(0, -90, 0)
ENT.JModEZstorable = true
ENT.Model = "models/hunter/blocks/cube025x125x025.mdl" -- collision only, the visible model is procedural
ENT.Mass = 30
---
ENT.EZconsumes = {JMod.EZ_RESOURCE_TYPES.FUEL}
ENT.MaxFuel = 100 -- one full EZ Fuel Can
ENT.BurnRate = 5 -- fuel per second
ENT.Accel = 1500 -- units/s^2 the engine can add or hold back, has to beat gravity
ENT.IgnitionDelay = .5 -- seconds of free flight, keeps the flame away from the aircraft

local STATE_BROKEN, STATE_OFF, STATE_BURNING = -1, 0, 1
local BOMB_ARMED = 1

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "State")
	self:NetworkVar("Bool", 0, "Mounted")
	self:NetworkVar("Float", 0, "Fuel")
	self:NetworkVar("Float", 1, "BandRadius")
	self:NetworkVar("Float", 2, "VisScale")
end

if SERVER then
	local CAGM = JMod.CAGM
	local BurnSound = "snds_jack_gmod/intense_fire_loop.wav"

	function ENT:SpawnFunction(ply, tr, class)
		local ent = ents.Create(class or self.ClassName)
		ent:SetAngles(Angle(0, ply:EyeAngles().y - 90, 0))
		ent:SetPos(tr.HitPos + tr.HitNormal * 20)
		JMod.SetEZowner(ent, ply)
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
		self:SetUseType(SIMPLE_USE)
		local phys = self:GetPhysicsObject()

		if IsValid(phys) then
			phys:SetMass(self.Mass)
			phys:SetMaterial("metal")
			phys:Wake()
		end

		self:SetState(STATE_OFF)
		self:SetVisScale(1)
		self.Integrity = 60
		self.NextAttach = 0
		self.NextLoad = 0
		self.LastBurn = 0
	end

	---------------------------------------------------------------- mounting
	function ENT:PhysicsCollide(data)
		if data.DeltaTime > .2 and data.Speed > 50 then self:EmitSound("Canister.ImpactSoft") end
		local ent = data.HitEntity
		if not self:IsPlayerHolding() or not CAGM.IsBomb(ent) then return end

		timer.Simple(0, function() -- never touch parents inside a physics callback
			if IsValid(self) and IsValid(ent) then self:TryAttach(ent) end
		end)
	end

	function ENT:TryAttach(bomb)
		if self.Broken or IsValid(self.Bomb) or self.NextAttach > CurTime() then return false end
		if CAGM.GetRamjet(bomb) or (bomb.GetState and bomb:GetState() < 0) then return false end
		self:AttachToBomb(bomb)
		self:EmitSound("snd_jack_metallicload.ogg", 65, 90)
		JMod.Hint(JMod.GetEZowner(self), "cagm hint ramjet")

		return true
	end

	-- side: see CAGM.MountOnBomb
	function ENT:AttachToBomb(bomb, side)
		if self:IsPlayerHolding() then self:ForcePlayerDrop() end
		local nose, up, radius, scale = CAGM.MountOnBomb(self, bomb, side, CAGM.GetModule(bomb))
		self.Bomb, self.Nose, self.Side = bomb, nose, up
		bomb.CAGM_Ramjet = self
		self:SetVisScale(scale)
		self:SetBandRadius(radius)
		self:SetMounted(true)
		self.FreeSince = nil
	end

	function ENT:Detach()
		local bomb = self.Bomb
		self:Shutdown()

		if IsValid(bomb) then
			if bomb.CAGM_Ramjet == self then bomb.CAGM_Ramjet = nil end
			bomb:DontDeleteOnRemove(self)
		end

		self.Bomb = nil
		self.NextAttach = CurTime() + 1.5
		self:SetParent(nil)
		self:SetMounted(false)
		self:SetVisScale(1)
		local phys = self:GetPhysicsObject()

		if IsValid(phys) then
			phys:EnableMotion(true)
			phys:Wake()
		end

		self:EmitSound("snd_jack_metallicclick.ogg", 65, 90)
	end

	function ENT:Use(activator)
		if self.Broken or not (IsValid(activator) and activator:IsPlayer()) then return end
		if not JMod.ShouldAllowControl(self, activator, true) then return end
		JMod.SetEZowner(self, activator)

		if IsValid(self.Bomb) then
			if self:GetState() == STATE_BURNING then return end

			if JMod.IsAltUsing(activator) then
				self:Detach()
				self:SetPos(activator:GetShootPos() + activator:GetAimVector() * 45 - Vector(0, 0, 5))
				activator:PickupObject(self)
			else
				JMod.Hint(activator, "cagm hint ramjet")
				self.Bomb:Use(activator, activator, SIMPLE_USE, 1) -- the pod covers the bomb, let it still be armed
			end
		else
			activator:PickupObject(self)
			JMod.Hint(activator, self:GetClass())
		end
	end

	---------------------------------------------------------------- fuel
	function ENT:TryLoadResource(typ, amt)
		if amt <= 0 or typ ~= JMod.EZ_RESOURCE_TYPES.FUEL then return 0 end
		if self.Broken or self:GetState() == STATE_BURNING or self.NextLoad > CurTime() then return 0 end
		local have = self:GetFuel()
		local add = math.min(self.MaxFuel - have, amt)
		if add <= 0 then return 0 end
		self.NextLoad = CurTime() + .5
		self:SetFuel(have + add)
		self:EmitSound("snds_jack_gmod/liquid_load.ogg", 65, math.random(95, 110))

		return math.ceil(add)
	end

	---------------------------------------------------------------- burning
	function ENT:StartEngine()
		self:SetState(STATE_BURNING)
		self.LastBurn = CurTime()
		self.StuckSince = nil
		self:EmitSound("snds_jack_gmod/rocket_launch.ogg", 85, 80)
		self:EmitSound(BurnSound, 90, 130)
	end

	function ENT:Shutdown()
		if self:GetState() ~= STATE_BURNING then return end
		self:SetState(STATE_OFF)
		self.FreeSince = nil
		self:StopSound(BurnSound)
		self:EmitSound("snd_jack_metallicclick.ogg", 75, 70)
	end

	function ENT:CanBurn()
		local bomb = self.Bomb

		return self:GetFuel() > 0 and not bomb.Exploded and bomb:GetState() == BOMB_ARMED and CAGM.IsBombFree(bomb) and bomb:WaterLevel() < 3
	end

	function ENT:Burn()
		local now, bomb = CurTime(), self.Bomb
		local dt = math.Clamp(now - self.LastBurn, 0, .1)
		self.LastBurn = now
		if not self:CanBurn() then return self:Shutdown() end
		if dt <= 0 then return end
		self:SetFuel(math.max(self:GetFuel() - self.BurnRate * dt, 0))
		local phys = bomb:GetPhysicsObject()
		local vel = phys:GetVelocity()
		local spd = vel:Length()

		if spd < 40 then
			self.StuckSince = self.StuckSince or now
			if now - self.StuckSince > 1.5 then return self:Shutdown() end
		else
			self.StuckSince = nil
		end

		-- a rocket motor on the same bomb is faster than the ramjet, do not fight it
		local mod = CAGM.GetModule(bomb)
		if mod and mod:IsBoosting() then return end
		local lack = CAGM.CV.RamjetSpeed:GetFloat() - spd
		local push

		if lack > 0 then
			push = (bomb:LocalToWorld(self.Nose) - bomb:GetPos()) * math.min(lack, self.Accel * dt)
		else
			push = vel / spd * math.max(lack, -self.Accel * dt)
		end

		phys:ApplyForceCenter(push * phys:GetMass())
	end

	function ENT:Think()
		local now, bomb = CurTime(), self.Bomb

		if self:GetMounted() and not IsValid(bomb) then
			self:Remove()

			return
		end

		if self:GetState() == STATE_BURNING then
			self:Burn()
			self:NextThink(now)

			return true
		end

		if IsValid(bomb) then
			CAGM.PollCrates(self, 25 + self:GetBandRadius() * 2)

			if self:CanBurn() then
				self.FreeSince = self.FreeSince or now
				if now - self.FreeSince >= self.IgnitionDelay and CAGM.IsClearOfGround(bomb) then self:StartEngine() end
			else
				self.FreeSince = nil
			end
		end

		self:NextThink(now + .1)

		return true
	end

	---------------------------------------------------------------- damage, saving
	function ENT:OnTakeDamage(dmg)
		if IsValid(self.Bomb) then
			if not dmg:IsBulletDamage() then return end -- blasts already hit the bomb itself
		else
			self:TakePhysicsDamage(dmg)
		end

		self.Integrity = self.Integrity - dmg:GetDamage()
		if self.Integrity <= 0 then self:Break() end
	end

	function ENT:Break()
		if self.Broken then return end
		self.Broken = true
		self:EmitSound("snd_jack_turretbreak.ogg", 70, math.random(80, 120))
		for _ = 1, 8 do JMod.DamageSpark(self) end
		if IsValid(self.Bomb) then self:Detach() end
		self:SetState(STATE_BROKEN)
		SafeRemoveEntityDelayed(self, .1)
	end

	function ENT:OnRemove()
		self:StopSound(BurnSound)
		if IsValid(self.Bomb) and self.Bomb.CAGM_Ramjet == self then self.Bomb.CAGM_Ramjet = nil end
	end

	-- used by the bomb bay
	function ENT:Export()
		return {Class = self:GetClass(), Side = self.Side, Fuel = self:GetFuel()}
	end

	function ENT:PreEntityCopy()
		self.CAGM_Dupe = {Bomb = IsValid(self.Bomb) and self.Bomb:EntIndex() or nil, Side = self.Side}
	end

	function ENT:PostEntityPaste(ply, _, created)
		local d = self.CAGM_Dupe
		JMod.SetEZowner(self, ply)
		-- references to the original must not survive the copy, nor do its timers
		self.Bomb, self.FreeSince, self.StuckSince = nil, nil, nil
		self.NextAttach, self.NextLoad = 0, 0
		self:SetState(STATE_OFF)
		self:SetMounted(false)
		self:SetVisScale(1)
		local bomb = d and d.Bomb and created[d.Bomb]
		if IsValid(bomb) then self:AttachToBomb(bomb, d.Side) end
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	local Glow = Material("mat_jack_gmod_glowsprite")
	CAGM.SetupRender(ENT)

	-- entity +Y is forward, the mesh is authored along +X
	function ENT:Draw()
		local scale = self:GetVisScale()
		if scale <= 0 then scale = 1 end
		local burning = self:GetState() == STATE_BURNING
		local reach = burning and 160 or 45
		self:SetRenderBounds(Vector(-40, -reach, -40) * scale, Vector(40, 45, 40) * scale)
		local base = CAGM.BaseMatrix(self, 90, scale)
		CAGM.DrawPart(self, CAGM.GetModel("ramjet"), base)

		if self:GetMounted() then
			local r = self:GetBandRadius() / scale
			local band = CAGM.GetBand(r)
			for _, x in ipairs({-8, 6}) do CAGM.DrawPart(self, band, CAGM.SubMatrix(base, {x, 0, -5 - r})) end
		end

		if burning then
			self:DrawFlame(scale)
		elseif EyePos():DistToSqr(self:GetPos()) < 200 * 200 then
			self:DrawGauge(scale)
		end
	end

	function ENT:DrawFlame(scale)
		local tail = self:LocalToWorld(self:OBBCenter() + Vector(0, -24, .6) * scale)
		local back = self:LocalToWorld(Vector(0, -1, 0)) - self:GetPos()
		render.SetMaterial(Glow)

		for i = 1, 14 do
			local size = (15 - i) * 2.2 * scale
			render.DrawSprite(tail + back * (i * 7 + math.Rand(0, 4)) * scale, size, size, Color(150 + i * 7, 190 - i * 5, 255 - i * 14, 255))
		end

		local light = DynamicLight(self:EntIndex())

		if light then
			light.pos = tail + back * 30
			light.r, light.g, light.b = 190, 180, 255
			light.brightness = 2
			light.Decay = 400
			light.Size = 500
			light.DieTime = CurTime() + .2
		end
	end

	-- fuel level on both sides of the pylon
	function ENT:DrawGauge(scale)
		local text = CAGM.L("cagm fuel") .. " " .. math.ceil(self:GetFuel()) .. "/" .. self.MaxFuel
		local color = self:GetFuel() > 0 and Color(255, 200, 60) or Color(255, 70, 50)

		for s = -1, 1, 2 do
			cam.Start3D2D(self:LocalToWorld(self:OBBCenter() + Vector(s * 5.3, -7, .6) * scale), self:LocalToWorldAngles(Angle(0, s * 90, 90)), .035 * scale)
			draw.SimpleText(text, "CAGM-Title", 0, 0, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			cam.End3D2D()
		end
	end

	language.Add("ent_jack_gmod_ezramjet", "EZ Ramjet Engine")
end
