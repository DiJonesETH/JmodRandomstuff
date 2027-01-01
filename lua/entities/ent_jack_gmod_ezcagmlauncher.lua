-- ramp for one EZ bomb with a CAGM module: throws it into the air and starts whatever engine is attached to it
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezrocketlauncher"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.Information = "Launches an EZ bomb with a CAGM module"
ENT.PrintName = "EZ CAGM Launcher"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.IsRocketLauncher = false
ENT.IsBombLauncher = true
ENT.Mass = 400
ENT.SpawnHeight = 24
ENT.ShortName = "RAMP"
ENT.MeshName, ENT.HeadMesh = "ramp_base", false
ENT.HalfSize = Vector(58, 17, 22)
---
ENT.RailPos = Vector(0, 0, 14) -- middle of the rail
ENT.RailPitch = 20
ENT.SaddleHeight = 4 -- rail to the skin of the bomb
ENT.LaunchSpeed = 900 -- units/s, enough for the wings to carry
ENT.ButtonPos = Vector(-40, 25.8, 3)
ENT.LoadRadius = 75

local BUTTON_RADIUS = 6

function ENT:SetupDataTables()
	self:NetworkVar("Entity", 0, "Bomb")
	self:NetworkVar("String", 0, "Info") -- text key for the display
end

if SERVER then
	local CAGM = JMod.CAGM
	local MOTOR_LAUNCHED = 2

	function ENT:InitPhysics()
		self:PhysicsInitBox(-self.HalfSize, self.HalfSize)
		self:SetCollisionBounds(-self.HalfSize, self.HalfSize)
	end

	---------------------------------------------------------------- loading
	function ENT:PhysicsCollide(data)
		if data.DeltaTime > .2 and data.Speed > 50 then self:EmitSound("Metal_Box.ImpactHard") end
		local ent = data.HitEntity
		if not CAGM.IsBomb(ent) or not ent:IsPlayerHolding() then return end

		timer.Simple(0, function() -- never touch parents inside a physics callback
			if IsValid(self) and IsValid(ent) then self:LoadBomb(ent) end
		end)
	end

	-- which side of the bomb goes down: the one that is farthest from the module and the engine
	function ENT:FindUnderside(bomb)
		local nose = CAGM.GetBombGeometry(bomb)
		local mod, engine = CAGM.GetModule(bomb), CAGM.GetEngine(bomb)
		local a = math.abs(nose.z) > .7 and Vector(1, 0, 0) or Vector(0, 0, 1)
		local b = nose:Cross(a)
		local best, bestScore

		for i = 0, 7 do
			local ang = math.rad(i * 45)
			local down = a * math.cos(ang) + b * math.sin(ang)
			local score = -1
			if mod then score = math.max(score, down:Dot(mod.Side)) end
			if engine then score = math.max(score, down:Dot(engine.Side)) end
			if not best or score < bestScore - .01 then best, bestScore = down, score end
		end

		return best, nose
	end

	function ENT:LoadBomb(bomb)
		if self.Broken or IsValid(self:GetBomb()) or self.NextLoad > CurTime() then return false end
		if not CAGM.IsBomb(bomb) or bomb.Exploded or bomb:GetState() < 0 or IsValid(bomb:GetParent()) then return false end

		if not CAGM.GetModule(bomb) then
			JMod.Hint(JMod.GetEZowner(bomb), "cagm hint ramp module")

			return false
		end

		if bomb:IsPlayerHolding() then bomb:ForcePlayerDrop() end
		constraint.RemoveAll(bomb)
		local phys = bomb:GetPhysicsObject()
		if IsValid(phys) then phys:EnableMotion(false) end -- also shakes off a physgun

		local down, nose = self:FindUnderside(bomb)
		local _, center, radius = CAGM.GetBombGeometry(bomb)
		-- sideways the visible body counts, lengthways the whole bomb
		center = center + nose * (bomb:OBBCenter() - center):Dot(nose)
		local origin = self:GetPos()
		local pitch = math.rad(self.RailPitch)
		local fwd = self:LocalToWorld(Vector(math.cos(pitch), 0, math.sin(pitch))) - origin
		local up = self:LocalToWorld(Vector(-math.sin(pitch), 0, math.cos(pitch))) - origin
		CAGM.OrientLocal(bomb, nose, -down, fwd, up)
		local spot = self:LocalToWorld(self:OBBCenter() + self.RailPos) + up * (self.SaddleHeight + radius)
		bomb:SetPos(bomb:GetPos() + spot - bomb:LocalToWorld(center))
		bomb:SetParent(self)
		bomb:SetState(0)
		bomb.EZlauncher, bomb.CAGM_Launcher = self, self
		self:SetBomb(bomb)
		self.NextLoad = CurTime() + .5
		local ramp = self
		-- through GetTable: bomb.Use would be the engine function, and putting that back makes Use call itself forever
		local own = bomb:GetTable()
		bomb.CAGM_Stock = {Use = own.Use, Drop = own.Drop}

		function bomb:Use(...)
			if IsValid(ramp) then ramp:Use(...) end
		end

		-- JMod's drop command, wire and rocket motors that were lit by something else
		function bomb:Drop(ply)
			if IsValid(ramp) then ramp:FireMotor(ply) end
		end

		self:UpdateInfo()
		self:EmitSound("snd_jack_metallicload.ogg", 75, 75)
		JMod.Hint(JMod.GetEZowner(bomb), "cagm hint ramp")

		return true
	end

	function ENT:Release(bomb)
		local stock = bomb.CAGM_Stock
		if stock then bomb.Use, bomb.Drop, bomb.CAGM_Stock = stock.Use, stock.Drop, nil end
		bomb.CAGM_Launcher = nil
		bomb:SetParent(nil)
		self:SetBomb(NULL)
		local phys, mine = bomb:GetPhysicsObject(), self:GetPhysicsObject()

		if IsValid(phys) then
			phys:EnableMotion(true)
			phys:Wake()
			if IsValid(mine) then phys:SetVelocity(mine:GetVelocity()) end
		end

		self:UpdateInfo()
	end

	function ENT:Unload(ply)
		local bomb = self:GetBomb()
		if not IsValid(bomb) then return end
		self:Release(bomb)
		bomb.EZlauncher, bomb.CAGM_Unloaded = nil, self
		self.NextLoad = CurTime() + 1.5

		if IsValid(ply) then
			bomb:SetPos(ply:GetShootPos() + ply:GetAimVector() * 60)
			ply:PickupObject(bomb)
		end

		self:EmitSound("snd_jack_metallicclick.ogg", 65, 90)

		return bomb
	end

	---------------------------------------------------------------- button and launch
	function ENT:LooksAtButton(ply)
		local eye, dir = ply:GetShootPos(), ply:GetAimVector()
		local to = self:LocalToWorld(self:OBBCenter() + self.ButtonPos) - eye
		local along = to:Dot(dir)

		return along > 0 and along < 130 and (to - dir * along):Length() < BUTTON_RADIUS
	end

	function ENT:Use(ply)
		if self.Broken or not (IsValid(ply) and ply:IsPlayer()) or not JMod.ShouldAllowControl(self, ply, true) then return end
		JMod.SetEZowner(self, ply)

		if JMod.IsAltUsing(ply) then
			self:Unload(ply)
		elseif self:LooksAtButton(ply) then
			if not self:FireMotor(ply) then self:EmitSound("snd_jack_turretclick.ogg", 65, 100) end
		else
			JMod.Hint(ply, "cagm hint ramp")
		end
	end

	-- the button, also called for modules that are launched from a radar or TV-IR terminal
	function ENT:FireMotor(ply)
		local bomb = self:GetBomb()
		if self.Broken or self.NextFire > CurTime() or not IsValid(bomb) or bomb.Exploded or bomb:GetState() < 0 then return false end
		self.NextFire = CurTime() + 1
		self.NextLoad = CurTime() + 1
		local owner = IsValid(ply) and ply or JMod.GetEZowner(self)
		local mod, engine = CAGM.GetModule(bomb), CAGM.GetEngine(bomb)
		local motor = mod and IsValid(mod:GetMotor()) and mod:GetMotor() or nil

		for _, e in pairs({bomb = bomb, mod = mod, engine = engine, motor = motor}) do
			if IsValid(owner) then JMod.SetEZowner(e, owner) end
			e.EZlauncher = self -- its exhaust does not hurt the ramp
		end

		self:Release(bomb)
		bomb:SetState(1)
		-- it must not get caught on the ramp
		bomb:SetCollisionGroup(COLLISION_GROUP_WORLD)

		timer.Simple(.5, function()
			if IsValid(bomb) then bomb:SetCollisionGroup(COLLISION_GROUP_NONE) end
		end)

		local phys = bomb:GetPhysicsObject()
		local pitch = math.rad(self.RailPitch)
		local dir = self:LocalToWorld(Vector(math.cos(pitch), 0, math.sin(pitch))) - self:GetPos()
		phys:SetVelocity(phys:GetVelocity() + dir * self.LaunchSpeed)
		self:EmitSound("ambient/machines/catapult_throw.wav", 85, 90)
		if engine and engine:GetFuel() > 0 then engine:StartEngine() end

		if mod then
			mod.LaunchPlatform = CAGM.Platform(self)
			mod.StraightUntil = CurTime() + .3
			if motor and motor:GetState() >= 0 and motor:GetState() ~= MOTOR_LAUNCHED then motor:Launch() end
			mod.MotorUsed = true
			mod:BeginFlight()
		end

		return true
	end

	---------------------------------------------------------------- housekeeping
	function ENT:UpdateInfo()
		local bomb, info = self:GetBomb(), "cagm ramp empty"

		if IsValid(bomb) then
			local mod, engine = CAGM.GetModule(bomb), CAGM.GetEngine(bomb)
			info = "cagm ramp noengine"

			if not mod then
				info = "cagm ramp nomodule"
			elseif IsValid(mod:GetMotor()) then
				info = "cagm ramp motor"
			elseif engine then
				info = engine:GetFuel() > 0 and "cagm ramp engine" or "cagm ramp nofuel"
			end
		end

		if self:GetInfo() ~= info then self:SetInfo(info) end
	end

	function ENT:Think()
		if self.Broken then return end
		self:PollHeld(self:LocalToWorld(self:OBBCenter() + self.RailPos), function(e) return CAGM.IsBomb(e) and CAGM.GetModule(e) ~= nil end, self.LoadBomb)
		self:UpdateInfo()
		self:NextThink(CurTime() + .2)

		return true
	end

	function ENT:PostEntityPaste(ply)
		JMod.SetEZowner(self, ply)
		self.NextLoad, self.NextFire = 0, 0
		self:SetBomb(NULL)
		self:UpdateInfo()
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	CAGM.SetupRender(ENT)

	function ENT:Draw()
		self:SetRenderBounds(Vector(-70, -30, -30), Vector(70, 30, 50))
		local base = CAGM.BaseMatrix(self)
		CAGM.DrawPart(self, CAGM.GetModel(self.MeshName), base)
		local p = self.RailPos
		CAGM.DrawPart(self, CAGM.GetModel("ramp_rail"), CAGM.SubMatrix(base, {p.x, p.y, p.z}, Angle(-self.RailPitch, 0, 0)))
		if EyePos():DistToSqr(self:GetPos()) > 400 * 400 then return end
		local loaded = IsValid(self:GetBomb())
		cam.Start3D2D(self:LocalToWorld(self:OBBCenter() + self.ButtonPos + Vector(0, .1, 8.5)), self:LocalToWorldAngles(Angle(0, 180, 90)), .07)
		draw.SimpleText(CAGM.L(loaded and "cagm ramp launch" or "cagm ramp empty"), "CAGM-Title", 0, 0, loaded and Color(255, 200, 60) or Color(255, 70, 50), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		if loaded and self:GetInfo() ~= "" then draw.SimpleText(CAGM.L(self:GetInfo()), "CAGM-Text", 0, 32, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
		cam.End3D2D()
	end

	language.Add("ent_jack_gmod_ezcagmlauncher", "EZ CAGM Launcher")
end
