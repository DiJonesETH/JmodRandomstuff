-- holder for four EZ rockets on a turntable: follows the target that the linked terminal has locked
AddCSLuaFile()
ENT.Type = "anim"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.Information = "Holds four EZ rockets, aimed and fired by a terminal"
ENT.PrintName = "EZ Rocket Launcher"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.NoSitAllowed = true
ENT.IsRocketLauncher = true
---
ENT.JModPreferredCarryAngles = Angle(0, 0, 0)
ENT.Model = "models/hunter/blocks/cube075x075x075.mdl" -- collision only, the visible model is procedural
ENT.Mass = 200
ENT.SpawnHeight = 20
ENT.ShortName = "LAUNCHER"
ENT.MeshName, ENT.HeadMesh = "launcher_base", "launcher_head"
ENT.LabelPos = Vector(17.9, 0, 2) -- number of loaded rockets
---
ENT.RocketClasses = {
	ent_jack_gmod_ezherocket_sarh = true,
	ent_jack_gmod_ezherocket_arh = true,
	ent_jack_gmod_ezherocket_ir = true,
	ent_jack_gmod_ezherocket = true,
	ent_jack_gmod_ezheatrocket = true
}
-- position, direction of the nose and of the launch lugs; in the space of the head if there is one
ENT.Slots = {
	{Vector(8, 9, 9), Vector(1, 0, 0), Vector(0, 0, -1)},
	{Vector(8, -9, 9), Vector(1, 0, 0), Vector(0, 0, -1)},
	{Vector(8, 9, -9), Vector(1, 0, 0), Vector(0, 0, 1)},
	{Vector(8, -9, -9), Vector(1, 0, 0), Vector(0, 0, 1)}
}
ENT.HeadPos = Vector(0, 0, 48) -- axle, from the center of the collision box
ENT.YawRate, ENT.PitchRate = 100, 60 -- deg/s
ENT.MinPitch, ENT.MaxPitch = -5, 75
ENT.ParkPitch = 10
ENT.LoadRadius = 65 -- around the rails
ENT.AimError = 6 -- degrees
ENT.StraightTime = .12 -- seconds a rocket flies straight before it starts to steer

-- see LaunchStatus
local EMPTY, WRONG, NO_TARGET, TURNING, READY = 0, 1, 2, 3, 4
local StatusKeys = {[EMPTY] = "cagm norockets", [WRONG] = "cagm wrongrockets", [NO_TARGET] = "cagm nolock", [TURNING] = "cagm turning", [READY] = "cagm ready"}

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "Status")
	self:NetworkVar("Int", 1, "Rockets")
	self:NetworkVar("Entity", 0, "Radar") -- linked terminal
end

function ENT:IsFlying()
	return false
end

function ENT:LaunchStatus()
	return StatusKeys[self:GetStatus()], self:GetStatus() == READY
end

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:SpawnFunction(ply, tr, class)
		local ent = ents.Create(class or self.ClassName)
		ent:SetAngles(Angle(0, ply:EyeAngles().y, 0))
		ent:SetPos(tr.HitPos + tr.HitNormal * self.SpawnHeight)
		JMod.SetEZowner(ent, ply)
		ent:Spawn()
		ent:Activate()
		JMod.Hint(ply, ent:GetClass())

		return ent
	end

	function ENT:InitPhysics()
		self:PhysicsInit(SOLID_VPHYSICS)
	end

	function ENT:Initialize()
		self:SetModel(self.Model)
		self:InitPhysics()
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

		self.Loaded = {} -- [slot] = rocket
		self.Integrity = 250
		self.NextLoad, self.NextFire, self.LastTurn = 0, 0, CurTime()
		self.Yaw, self.Pitch = 0, self.ParkPitch

		if self.HeadMesh then
			local head = ents.Create("ent_jack_gmod_ezcagm_launcherhead")
			head.MeshOwner = self
			head:SetPos(self:LocalToWorld(self:OBBCenter() + self.HeadPos))
			head:SetAngles(self:GetAngles())
			head:Spawn()
			head:SetMeshName(self.HeadMesh)
			head:SetParent(self)
			head:SetLocalAngles(Angle(-self.Pitch, self.Yaw, 0))
			self.Head = head
		end
	end

	---------------------------------------------------------------- loading
	function ENT:PhysicsCollide(data)
		if data.DeltaTime > .2 and data.Speed > 50 then self:EmitSound("Metal_Box.ImpactHard") end
		local ent = data.HitEntity
		if not (IsValid(ent) and self.RocketClasses[ent:GetClass()] and ent:IsPlayerHolding()) then return end

		timer.Simple(0, function() -- never touch parents inside a physics callback
			if IsValid(self) and IsValid(ent) then self:LoadRocket(ent) end
		end)
	end

	-- The rails have no collisions of their own, so look for something held next to them.
	-- What was just taken off has to be carried away before it can be loaded again.
	function ENT:PollHeld(pos, wanted, load)
		if self.NextLoad > CurTime() then return end

		for _, ent in ipairs(ents.FindInSphere(pos, self.LoadRadius * 2)) do
			if ent ~= self and wanted(ent) then
				local held, near = ent:IsPlayerHolding(), ent:WorldSpaceCenter():Distance(pos) < self.LoadRadius
				if ent.CAGM_Unloaded and not (held and near) then ent.CAGM_Unloaded = nil end
				if held and near and not ent.CAGM_Unloaded and load(self, ent) then return end
			end
		end
	end

	-- how many are left; forgets rockets that were destroyed or removed
	function ENT:CountRockets()
		local n = 0

		for i = 1, #self.Slots do
			local r = self.Loaded[i]
			if IsValid(r) and not r.Exploded and r:GetState() >= 0 then n = n + 1 else self.Loaded[i] = nil end
		end

		if self:GetRockets() ~= n then self:SetRockets(n) end

		return n
	end

	function ENT:LoadRocket(rocket)
		if self.Broken or self.NextLoad > CurTime() or not self.RocketClasses[rocket:GetClass()] then return false end
		local state = rocket:GetState()
		if rocket.CAGM_Launcher or rocket.Exploded or state < 0 or state > 1 then return false end
		self:CountRockets()
		local slot
		for i = 1, #self.Slots do if not self.Loaded[i] then slot = i break end end
		if not slot then return false end
		self.NextLoad = CurTime() + .5
		if rocket:IsPlayerHolding() then rocket:ForcePlayerDrop() end
		constraint.RemoveAll(rocket)
		local holder, place = self.Head or self, self.Slots[slot]
		local origin = holder:GetPos()
		local nose, up = holder:LocalToWorld(place[2]) - origin, holder:LocalToWorld(place[3]) - origin
		rocket:SetAngles(nose:Cross(up):AngleEx(up)) -- the nose of a rocket is its +Y
		rocket:SetPos(holder:LocalToWorld(place[1] + (self.Head and vector_origin or self:OBBCenter())))
		rocket:SetParent(holder)
		rocket:SetState(0)
		-- JMod's own launch command must not fire it from here
		rocket.EZlaunchableWeaponArmedTime = nil
		rocket.EZlauncher, rocket.CAGM_Launcher = self, self
		self.Loaded[slot] = rocket
		local launcher = self
		-- through GetTable: rocket.Use would be the engine function, and putting that back makes Use call itself forever
		local own = rocket:GetTable()
		rocket.CAGM_Stock = {Use = own.Use, Launch = own.Launch}

		function rocket:Use(...)
			if IsValid(launcher) then launcher:Use(...) end
		end

		function rocket:Launch(...) -- wire, fire, terminals
			if IsValid(launcher) then launcher:Release(self) end

			return self:Launch(...)
		end

		self:CountRockets()
		self:EmitSound("snd_jack_metallicload.ogg", 70, 90)

		return true
	end

	-- takes a rocket off the rail and leaves it hanging in the air
	function ENT:Release(rocket)
		for i, r in pairs(self.Loaded) do if r == rocket then self.Loaded[i] = nil end end
		local stock = rocket.CAGM_Stock
		if stock then rocket.Use, rocket.Launch, rocket.CAGM_Stock = stock.Use, stock.Launch, nil end
		rocket.CAGM_Launcher = nil
		rocket:SetParent(nil)
		local phys, mine = rocket:GetPhysicsObject(), self:GetPhysicsObject()

		if IsValid(phys) then
			phys:EnableMotion(true)
			phys:Wake()
			if IsValid(mine) then phys:SetVelocity(mine:GetVelocity()) end
		end

		self:CountRockets()
	end

	function ENT:Unload(ply)
		for i = #self.Slots, 1, -1 do
			local r = self.Loaded[i]

			if IsValid(r) then
				self:Release(r)
				r.EZlauncher, r.CAGM_Unloaded = nil, self
				self.NextLoad = CurTime() + 1.5

				if IsValid(ply) then
					r:SetPos(ply:GetShootPos() + ply:GetAimVector() * 50)
					ply:PickupObject(r)
				end

				self:EmitSound("snd_jack_metallicclick.ogg", 65, 90)

				return r
			end
		end
	end

	function ENT:Use(ply)
		if self.Broken or not (IsValid(ply) and ply:IsPlayer()) or not JMod.ShouldAllowControl(self, ply, true) then return end
		JMod.SetEZowner(self, ply)
		if JMod.IsAltUsing(ply) then self:Unload(ply) else JMod.Hint(ply, "cagm hint rocketlauncher") end
	end

	---------------------------------------------------------------- aiming and firing
	function ENT:GetLock()
		local radar = self:GetRadar()
		local lock = IsValid(radar) and radar.GetIlluminated and radar:GetIlluminated()

		return IsValid(lock) and lock or nil
	end

	-- can this rocket be guided by the linked terminal; unguided ones have to be aimed by the launcher
	function ENT:Fits(rocket)
		local radar = self:GetRadar()
		if not rocket.TerminalClass then return self.Head ~= nil end

		return IsValid(radar) and istable(radar.LinkClasses) and radar.LinkClasses[rocket:GetClass()] == true
	end

	function ENT:NextRocket()
		for i = 1, #self.Slots do
			local r = self.Loaded[i]
			if IsValid(r) and self:Fits(r) then return r end
		end
	end

	-- turns the head towards the lock (or back to rest), returns whether it is on target
	function ENT:Aim(lock, dt)
		local head = self.Head
		if not IsValid(head) then return lock ~= nil end
		local yaw, pitch = 0, self.ParkPitch

		if lock then
			local pos, tpos = head:GetPos(), CAGM.TargetPos(lock)
			local rel = self:WorldToLocal(CAGM.LeadPoint(pos, 2500, tpos, CAGM.TargetVel(lock))) - self:WorldToLocal(pos)
			yaw = math.deg(math.atan2(rel.y, rel.x))
			pitch = math.deg(math.atan2(rel.z, math.sqrt(rel.x ^ 2 + rel.y ^ 2)))
		end

		local want = math.Clamp(pitch, self.MinPitch, self.MaxPitch)
		local dy = (yaw - self.Yaw + 180) % 360 - 180
		local dp = want - self.Pitch
		local sy, sp = math.Clamp(dy, -self.YawRate * dt, self.YawRate * dt), math.Clamp(dp, -self.PitchRate * dt, self.PitchRate * dt)

		if sy ~= 0 or sp ~= 0 then
			self.Yaw, self.Pitch = (self.Yaw + sy) % 360, self.Pitch + sp
			head:SetLocalAngles(Angle(-self.Pitch, self.Yaw, 0))
		end

		-- straight above the turntable the bearing does not matter much, guided rockets do the rest
		return lock ~= nil and math.abs(dy - sy) * math.cos(math.rad(self.Pitch)) < self.AimError and math.abs(dp - sp) < self.AimError
	end

	function ENT:UpdateStatus(lock, aimed)
		local status = READY

		if self:CountRockets() == 0 then
			status = EMPTY
		elseif not self:NextRocket() then
			status = WRONG
		elseif not lock then
			status = NO_TARGET
		elseif not aimed then
			status = TURNING
		end

		if self:GetStatus() ~= status then self:SetStatus(status) end
	end

	-- button of the terminal
	function ENT:FireMotor(ply)
		if self.Broken or self:GetStatus() ~= READY or self.NextFire > CurTime() or not self:GetLock() then return false end
		local rocket = self:NextRocket()
		if not rocket then return false end
		self.NextFire = CurTime() + .5
		local owner = IsValid(ply) and ply or JMod.GetEZowner(self)
		if IsValid(owner) then JMod.SetEZowner(rocket, owner) end
		self:Release(rocket)
		if rocket.SetRadar then rocket:SetRadar(self:GetRadar()) end
		rocket.StraightUntil = CurTime() + self.StraightTime
		-- it must not get caught on the rails or on its neighbors
		rocket:SetCollisionGroup(COLLISION_GROUP_WORLD)

		timer.Simple(.4, function()
			if IsValid(rocket) then rocket:SetCollisionGroup(COLLISION_GROUP_NONE) end
		end)

		rocket:SetState(1)
		rocket:Launch(owner)

		return true
	end

	function ENT:Think()
		local now = CurTime()
		local dt = math.Clamp(now - self.LastTurn, 0, .15)
		self.LastTurn = now
		if self.Broken then return end
		if (self.NextPoll or 0) < now then
			self.NextPoll = now + .2
			local rails = IsValid(self.Head) and self.Head:GetPos() or self:LocalToWorld(self:OBBCenter() + Vector(0, 0, 40))
			self:PollHeld(rails, function(e) return self.RocketClasses[e:GetClass()] == true end, self.LoadRocket)
		end

		local lock = self:GetLock()
		self:UpdateStatus(lock, self:Aim(lock, dt))
		self:NextThink(lock and now or now + .05)

		return true
	end

	---------------------------------------------------------------- damage, saving
	function ENT:OnTakeDamage(dmg)
		local infl = dmg:GetInflictor()
		if IsValid(infl) and infl.EZlauncher == self and not infl.Exploded then return end -- back blast
		self:TakePhysicsDamage(dmg)
		self.Integrity = self.Integrity - dmg:GetDamage()
		if self.Integrity > 0 or self.Broken then return end
		self.Broken = true
		self:EmitSound("snd_jack_turretbreak.ogg", 75, math.random(80, 110))
		for _ = 1, 15 do JMod.DamageSpark(self) end
		while self:Unload() do end
		SafeRemoveEntityDelayed(self, .1)
	end

	function ENT:PostEntityPaste(ply)
		JMod.SetEZowner(self, ply)
		-- the copy has a head of its own and comes empty
		for _, child in ipairs(self:GetChildren()) do
			if child:GetClass() == "ent_jack_gmod_ezcagm_launcherhead" then self.Head = child end
		end

		self.Loaded, self.LastTurn, self.NextLoad, self.NextFire = {}, CurTime(), 0, 0
		self:SetRadar(NULL)
		self:CountRockets()
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	CAGM.SetupRender(ENT)

	function ENT:Draw()
		self:SetRenderBounds(Vector(-60, -60, -60), Vector(60, 60, 100))
		CAGM.DrawPart(self, CAGM.GetModel(self.MeshName), CAGM.BaseMatrix(self))
		if EyePos():DistToSqr(self:GetPos()) > 400 * 400 then return end
		cam.Start3D2D(self:LocalToWorld(self:OBBCenter() + self.LabelPos), self:LocalToWorldAngles(Angle(0, 90, 90)), .12)
		draw.SimpleText(self:GetRockets() .. " / " .. #self.Slots, "CAGM-Title", 0, 0, self:GetRockets() > 0 and Color(255, 200, 60) or Color(255, 70, 50), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		cam.End3D2D()
	end

	language.Add("ent_jack_gmod_ezrocketlauncher", "EZ Rocket Launcher")
end
