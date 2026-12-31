-- CAGM: shared part of the three guidance modules
AddCSLuaFile()
ENT.Type = "anim"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.Information = "Correction and gliding module"
ENT.PrintName = "EZ CAGM"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.NoSitAllowed = true
ENT.IsCAGM = true
---
ENT.JModPreferredCarryAngles = Angle(0, -90, 0)
ENT.JModEZstorable = true
ENT.Model = "models/hunter/blocks/cube025x125x025.mdl" -- collision only, the visible model is procedural
ENT.Mass = 25
---
ENT.Kind = "gnss" -- key into CAGM.Models
ENT.MotorClasses = {ent_jack_gmod_ezrocketmotor = true}

-- see CAGM.StepVelocity
ENT.Flight = {
	Stall = 420,
	TurnRate = 55,
	Lift = .95,
	Drag = 4e-5,
	Glide = 7,
	TurnDrag = .1,
	BodyRate = 240
}

ENT.BoostSpeed = 2600 -- airframe limit while a normal rocket motor pushes
ENT.BoostSpeedHE = 6500 -- same for the High-Energy motor
ENT.FuseRadius = 0 -- proximity fuse, 0 = impact only

local STATE_BROKEN, STATE_OFF, STATE_ON = -1, 0, 1
local MOTOR_LAUNCHED = 2

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "State")
	self:NetworkVar("Bool", 0, "Deployed")
	self:NetworkVar("Bool", 1, "Mounted")
	self:NetworkVar("Float", 0, "BandRadius")
	self:NetworkVar("Float", 1, "VisScale")
	self:NetworkVar("Vector", 0, "Target") -- GNSS: coordinates, others: where the seeker looks
	self:NetworkVar("Bool", 2, "HasTarget")
	self:NetworkVar("Entity", 0, "Radar")
	self:NetworkVar("Entity", 1, "Motor")
end

ENT.ShortName = "CAGM"

function ENT:IsFlying()
	return self:GetState() == STATE_ON
end

-- text key, is it ready to launch
function ENT:LaunchStatus()
	if not self:GetMounted() then return "cagm nobomb", false end
	if not IsValid(self:GetMotor()) then return "cagm nomotor", false end

	return "cagm ready", true
end

-- where the camera of the seeker is; entity +Y is forward
function ENT:GetSeekerPos()
	return self:LocalToWorld(self:OBBCenter() + Vector(0, 31, .4) * math.max(self:GetVisScale(), .5))
end

if SERVER then
	local CAGM = JMod.CAGM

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
		self.FreeSince = nil
		self.NextPoll = 0
		self.LastFly = CurTime()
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
		if IsValid(self.Bomb) or self.NextAttach > CurTime() then return false end
		if CAGM.GetModule(bomb) or (bomb.GetState and bomb:GetState() < 0) then return false end
		local ply = JMod.GetEZowner(self)
		self:AttachToBomb(bomb)
		self:EmitSound("snd_jack_metallicload.ogg", 65, 100)

		for _ = 1, 4 do
			self:EmitSound("snds_jack_gmod/ez_tools/" .. math.random(1, 27) .. ".ogg", 60, math.random(90, 110))
		end

		JMod.Hint(ply, "cagm hint armbomb")

		return true
	end

	-- side: unit vector in bomb space across the nose, by default the side the module is on right now
	function ENT:AttachToBomb(bomb, side)
		local nose, center, radius = CAGM.GetBombGeometry(bomb)

		if not side then
			local rel = bomb:WorldToLocal(self:LocalToWorld(self:OBBCenter())) - center
			side = rel - nose * rel:Dot(nose)
			-- snap to 45 degree steps so that the kit does not sit crooked
			if side:LengthSqr() < 1 then side = Vector(0, 0, 1) - nose * nose.z end
			if side:LengthSqr() < .01 then side = Vector(1, 0, 0) end
			side:Normalize()
			local a = math.abs(nose.z) > .7 and Vector(1, 0, 0) or Vector(0, 0, 1)
			local b = nose:Cross(a)
			local ang = math.rad(math.Round(math.deg(math.atan2(side:Dot(b), side:Dot(a))) / 45) * 45)
			side = a * math.cos(ang) + b * math.sin(ang)
		end

		if self:IsPlayerHolding() then self:ForcePlayerDrop() end
		local scale = math.Clamp(radius / 8.3, .6, 2)
		self.Bomb, self.Nose, self.Side = bomb, nose, side
		bomb.CAGM_Module = self
		self:SetVisScale(scale)
		self:SetBandRadius(radius)

		-- entity +Y is the nose of the module, entity +Z points away from the bomb
		local fwd = bomb:LocalToWorld(nose) - bomb:GetPos()
		local up = bomb:LocalToWorld(side) - bomb:GetPos()
		local ang = fwd:Cross(up):AngleEx(up) -- entity +X = right of the flight direction
		self:SetAngles(ang)
		local pos = bomb:LocalToWorld(center + side * (radius + 5 * scale))
		self:SetPos(pos)
		self:SetPos(pos - (self:LocalToWorld(self:OBBCenter()) - pos))
		self:SetParent(bomb)
		self:SetMounted(true)
		bomb:DeleteOnRemove(self)
		self:SetState(STATE_OFF)
		self:PlaceMotor()
	end

	function ENT:Detach(ply)
		local bomb = self.Bomb
		self:EndFlight()

		if IsValid(bomb) then
			bomb.CAGM_Module = nil
			bomb:DontDeleteOnRemove(self)
		end

		self.Bomb = nil
		self.NextAttach = CurTime() + 1.5
		self:SetParent(nil)
		self:SetMounted(false)
		self:SetVisScale(1)
		self:PlaceMotor()
		local phys = self:GetPhysicsObject()

		if IsValid(phys) then
			phys:EnableMotion(true)
			phys:Wake()
		end

		self:EmitSound("snd_jack_metallicclick.ogg", 65, 90)
	end

	function ENT:Use(activator)
		if not (IsValid(activator) and activator:IsPlayer()) then return end
		if not JMod.ShouldAllowControl(self, activator, true) then return end
		JMod.SetEZowner(self, activator)

		if IsValid(self.Bomb) then
			if self.InFlight then return end

			if JMod.IsAltUsing(activator) then
				self:Detach(activator)
				self:SetPos(activator:GetShootPos() + activator:GetAimVector() * 45 - Vector(0, 0, 5))
				activator:PickupObject(self)
			else
				JMod.Hint(activator, "cagm hint armbomb")
				self.Bomb:Use(activator, activator, SIMPLE_USE, 1) -- the kit covers the bomb, let it still be armed
			end
		else
			activator:PickupObject(self)
			JMod.Hint(activator, self:GetClass())
		end
	end

	---------------------------------------------------------------- rocket motor
	function ENT:PlaceMotor()
		local motor = self:GetMotor()
		if not IsValid(motor) then return end
		local scale = self:GetVisScale()
		-- the stock motor is thicker than the module: shrink the visible model so that both share one axis
		local stock = not motor.CAGM_HighEnergy
		local len = (stock and 6 * .62 or motor.CAGM_HalfLength) * scale
		if stock then motor:SetModelScale(.62 * scale, 0) end
		-- thrust axis of JMod motors is their +Z
		local fwd, up = self:LocalToWorld(Vector(0, 1, 0)) - self:GetPos(), self:GetUp()
		motor:SetParent(nil)
		motor:SetAngles(up:AngleEx(fwd))
		local center = self:LocalToWorld(self:OBBCenter())
		local want = center - fwd * (24 * scale + len)
		motor:SetPos(want)
		motor:SetPos(want - (motor:LocalToWorld(motor:OBBCenter()) - want))
		motor:SetParent(self)
		motor.StuckTo = IsValid(self.Bomb) and self.Bomb or self
	end

	function ENT:AttachMotor(motor)
		if IsValid(self:GetMotor()) or not self.MotorClasses[motor:GetClass()] then return false end
		if motor:GetState() < 0 or motor:GetState() == MOTOR_LAUNCHED then return false end
		if motor:IsPlayerHolding() then motor:ForcePlayerDrop() end
		constraint.RemoveAll(motor)
		self:SetMotor(motor)
		self:PlaceMotor()
		self:EmitSound("snd_jack_metallicload.ogg", 65, 120)

		return true
	end

	-- a motor held near the tail snaps on, one that was taken off by the player is forgotten
	function ENT:PollMotor()
		local motor = self:GetMotor()

		if IsValid(motor) then
			if motor:GetParent() ~= self then
				motor.CAGM_NextAttach = CurTime() + 2
				if not motor.CAGM_HighEnergy then motor:SetModelScale(1, 0) end
				self:SetMotor(NULL)
			end

			return
		end

		local tail = self:LocalToWorld(self:OBBCenter() - Vector(0, 28 * self:GetVisScale(), 0))

		for _, ent in ipairs(ents.FindInSphere(tail, 26)) do
			local class = ent:GetClass()

			if string.StartWith(class, "ent_jack_gmod_ezrocketmotor") and (ent.CAGM_NextAttach or 0) < CurTime() then
				if ent:IsPlayerHolding() or ent.StuckTo == self then
					if self.MotorClasses[class] then
						self:AttachMotor(ent)
					else
						JMod.Hint(JMod.GetEZowner(ent), "cagm hint motor")
					end

					return
				end
			end
		end
	end

	function ENT:IsBoosting()
		local motor = self:GetMotor()

		return IsValid(motor) and motor:GetState() == MOTOR_LAUNCHED and (motor.FuelLeft or 0) > 0, motor
	end

	-- used by the radar terminal: launch from the ground or a rack
	function ENT:FireMotor(ply)
		local motor, bomb = self:GetMotor(), self.Bomb
		if not (IsValid(motor) and IsValid(bomb)) or self.InFlight then return false end
		if bomb:GetState() < 0 or motor:GetState() == MOTOR_LAUNCHED then return false end
		if IsValid(ply) then
			JMod.SetEZowner(self, ply)
			JMod.SetEZowner(bomb, ply)
			JMod.SetEZowner(motor, ply)
		end
		motor:Launch() -- drops and arms the bomb by itself

		return true
	end

	---------------------------------------------------------------- flight
	-- children return: direction to fly to (nil = none), target entity (for the fuse), target velocity
	function ENT:Guide(phys, pos, vel, dt)
	end

	function ENT:OnFlightStart()
	end

	function ENT:BeginFlight()
		if self.InFlight then return end
		local bomb = self.Bomb
		self.InFlight = true
		self.LastFly = CurTime()
		self.FlightStart = CurTime()
		self.RestingSince = nil
		self:SetState(STATE_ON)
		self:SetDeployed(true)
		self:EmitSound("snd_jack_metallicclick.ogg", 75, 80)
		if not IsValid(JMod.GetEZowner(self)) then JMod.SetEZowner(self, JMod.GetEZowner(bomb)) end

		if not self.CollideHooked then
			self.CollideHooked = bomb
			bomb:AddCallback("PhysicsCollide", function(_, data)
				if IsValid(self) and self.Bomb == bomb and self.InFlight then self:OnBombCollide(data) end
			end)
		end

		self:OnFlightStart()
	end

	function ENT:EndFlight()
		if not self.InFlight then return end
		self.InFlight = false
		self.FreeSince = nil
		self:SetState(STATE_OFF)
		self:SetDeployed(false)
	end

	-- JMod bombs need a hard hit to go off, a gliding one arrives slower than that
	function ENT:OnBombCollide(data)
		local bomb = self.Bomb
		if bomb.Exploded or bomb:GetState() ~= STATE_ON then return end
		if CurTime() - self.FlightStart < .6 or data.Speed < 200 then return end
		if data.Speed > (bomb.DetSpeed or 700) then return end -- the bomb handles this itself, including penetration
		if IsValid(data.HitEntity) and self:IsOwnStuff(data.HitEntity) then return end

		if data.HitEntity == game.GetWorld() then
			local from = bomb:LocalToWorld(bomb:OBBCenter())
			if util.TraceLine({start = from, endpos = from + data.OurOldVelocity, filter = bomb}).HitSky then return end
		end

		timer.Simple(0, function()
			if IsValid(bomb) and not bomb.Exploded then bomb:Detonate() end
		end)
	end

	function ENT:IsOwnStuff(ent)
		return ent == self or ent == self.Bomb or ent == self:GetMotor() or (self.LaunchPlatform and self.LaunchPlatform[CAGM.Root(ent)]) or false
	end

	function ENT:Fly()
		local bomb, now = self.Bomb, CurTime()
		local dt = math.Clamp(now - self.LastFly, 0, .1)
		self.LastFly = now
		if dt <= 0 then return end
		local phys = bomb:GetPhysicsObject()
		-- JMod freezes bombs while they are above the skybox
		if not IsValid(phys) or not phys:IsMotionEnabled() then return end
		if bomb:GetState() ~= STATE_ON or bomb:IsPlayerHolding() or bomb.CAGM_Physgunned then return self:EndFlight() end
		local vel, pos = phys:GetVelocity(), bomb:LocalToWorld(phys:GetMassCenter())
		local spd = vel:Length()
		local boosting, motor = self:IsBoosting()

		if spd < 40 and not boosting then
			self.RestingSince = self.RestingSince or now
			if now - self.RestingSince > 1.5 then return self:EndFlight() end
		else
			self.RestingSince = nil
		end

		-- clear of the aircraft: light the motor
		if IsValid(motor) and motor:GetState() ~= MOTOR_LAUNCHED and now - self.FlightStart > .5 and not self.MotorUsed then
			self.MotorUsed = true
			JMod.SetEZowner(motor, JMod.GetEZowner(bomb))
			motor:Launch()
		end

		if bomb:WaterLevel() >= 3 then return end
		local spec = self.Flight
		local aim, target, tvel = self:Guide(phys, pos, vel, dt)
		if not IsValid(bomb) or bomb.Exploded then return end

		if IsValid(target) and self.FuseRadius > 0 and now - self.FlightStart > .8 then
			local radius = self.FuseRadius + math.min(target:BoundingRadius() * .5, 200)

			if CAGM.ShouldFuse(pos, vel, CAGM.TargetPos(target), tvel or vector_origin, dt, radius) then
				bomb:Detonate()

				return
			end
		end

		local dir = spd > 1 and vel / spd or bomb:LocalToWorld(self.Nose) - bomb:GetPos()

		if aim then
			if boosting then
				local he = motor.CAGM_HighEnergy
				self.MaxSpeed = math.max(self.MaxSpeed or 0, he and self.BoostSpeedHE or self.BoostSpeed)
			else
				aim = CAGM.AvoidStall(aim, spd, spec)
			end

			local new = CAGM.StepVelocity(vel, aim, dt, spec, physenv.GetGravity(), boosting, self.MaxSpeed)
			phys:ApplyForceCenter((new - vel) * phys:GetMass())
			if new:LengthSqr() > 1 then dir = new:GetNormalized() end
			if boosting then dir = (dir + aim * 1.5):GetNormalized() end -- thrust vectoring: nose leads the flight path
		end

		CAGM.PointBody(phys, self.Nose, self.Side, dir, spec.BodyRate)
		if boosting then motor.LaunchedDir = bomb:LocalToWorld(self.Nose) - bomb:GetPos() end
	end

	function ENT:Think()
		local now = CurTime()
		local bomb = self.Bomb

		if self:GetMounted() and not IsValid(bomb) then
			self:Remove()

			return
		end

		if self.InFlight then
			self:Fly()
			self:NextThink(now)

			return true
		end

		self:PollMotor()

		if IsValid(bomb) then
			local free = bomb.GetState and bomb:GetState() == STATE_ON and CAGM.IsBombFree(bomb)

			if free then
				self.FreeSince = self.FreeSince or now
				local phys = bomb:GetPhysicsObject()

				if self:IsBoosting() then
					self:BeginFlight()
				elseif now - self.FreeSince >= .25 and phys:GetVelocity():Length() > 100 then
					-- rolling off a table is not a drop
					local pos = bomb:LocalToWorld(bomb:OBBCenter())
					local tr = util.TraceLine({start = pos, endpos = pos - Vector(0, 0, 100), mask = MASK_SOLID, filter = {bomb, self, self:GetMotor()}})
					if not tr.Hit then self:BeginFlight() end
				end
			else
				self.FreeSince = nil

				if self.NextPoll < now then
					self.NextPoll = now + 2
					if constraint.HasConstraints(bomb) then self.LaunchPlatform = CAGM.Platform(bomb) end
				end
			end
		end

		self:NextThink(now + .1)

		return true
	end

	---------------------------------------------------------------- damage, saving
	function ENT:OnTakeDamage(dmg)
		local infl = dmg:GetInflictor()
		if IsValid(infl) and (infl == self:GetMotor() or infl == self) then return end -- back blast
		if IsValid(self.Bomb) and not dmg:IsBulletDamage() then return end -- blasts already hit the bomb itself
		if not IsValid(self.Bomb) then self:TakePhysicsDamage(dmg) end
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
		if IsValid(self.Bomb) and self.Bomb.CAGM_Module == self then self.Bomb.CAGM_Module = nil end
	end

	function ENT:Export()
		return {
			Class = self:GetClass(),
			Side = self.Side,
			Target = self:GetHasTarget() and self:GetTarget() or nil,
			Radar = IsValid(self:GetRadar()) and self:GetRadar() or nil,
			Motor = IsValid(self:GetMotor()) and self:GetMotor():GetClass() or nil
		}
	end

	function ENT:Import(data)
		if data.Target then
			self:SetTarget(data.Target)
			self:SetHasTarget(true)
		end

		if IsValid(data.Radar) then self:SetRadar(data.Radar) end
	end

	function ENT:PreEntityCopy()
		self.CAGM_Dupe = {
			Bomb = IsValid(self.Bomb) and self.Bomb:EntIndex() or nil,
			Motor = IsValid(self:GetMotor()) and self:GetMotor():EntIndex() or nil,
			Side = self.Side
		}
	end

	function ENT:PostEntityPaste(ply, _, created)
		local d = self.CAGM_Dupe
		JMod.SetEZowner(self, ply)
		-- references to the originals must not survive the copy
		self.Bomb, self.InFlight, self.CollideHooked, self.LaunchPlatform, self.MotorUsed = nil, false, nil, nil, nil
		self:SetMounted(false)
		self:SetDeployed(false)
		self:SetVisScale(1)
		self:SetMotor(NULL)
		if not d then return end
		local bomb, motor = d.Bomb and created[d.Bomb], d.Motor and created[d.Motor]

		if IsValid(bomb) then
			bomb.CAGM_Module = nil
			self:AttachToBomb(bomb, d.Side)
		end

		if IsValid(motor) then
			motor.StuckTo = nil
			self:AttachMotor(motor)
		end
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	CAGM.SetupRender(ENT)

	function ENT:Initialize()
		self.Open = 0
	end

	-- entity +Y is forward, the mesh is authored along +X
	function ENT:Draw()
		local scale = self:GetVisScale()
		if scale <= 0 then scale = 1 end
		self:SetRenderBounds(Vector(-40, -45, -40) * scale, Vector(40, 45, 40) * scale)
		local base = CAGM.BaseMatrix(self, 90, scale)
		CAGM.DrawPart(self, CAGM.GetModel(self.Kind), base)
		-- wings
		self.Open = math.Approach(self.Open or 0, self:GetDeployed() and 1 or 0, FrameTime() * 2.5)
		local k = self.Open * self.Open * (3 - 2 * self.Open)
		local wing = CAGM.GetModel(self.Kind .. "_wing")

		for i, pivot in ipairs(CAGM.WingPivot[self.Kind]) do
			local left = i == 1
			-- folded wings lie along the body, the right one is the left one rolled over
			local yaw = (1 - k) * 88 * (left and 1 or -1)
			local m = CAGM.SubMatrix(base, pivot, Angle(0, yaw, 0))
			if not left then m:Rotate(Angle(0, 0, 180)) end
			CAGM.DrawPart(self, wing, m)
		end

		if self.DrawExtra then self:DrawExtra(base) end

		-- straps around the bomb
		if self:GetMounted() then
			local r = self:GetBandRadius() / scale
			local band = CAGM.GetBand(r)
			for _, x in ipairs({-13.25, 11.25}) do CAGM.DrawPart(self, band, CAGM.SubMatrix(base, {x, 0, -5 - r})) end
		end
	end
end
