-- EZ HE Rocket that heads off the airborne vehicle its terminal has locked and explodes next to it
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezherocket"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ HE Rocket Guided"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.JModEZstorable = true
ENT.FuelBurn = 1.25 -- the motor runs for 10 / FuelBurn seconds
ENT.ThrustForce = 120000
ENT.FuseTime = 20
ENT.Mass = 40
ENT.AeroDragMult = .1
---
ENT.MeshName = "rocket_sarh"
ENT.ShortName = "HE-S"
ENT.TerminalClass = "ent_jack_gmod_ezsarhradar"
ENT.KeepsTarget = false -- goes on without the lock of the terminal
ENT.DecoyKind = "chaff"
ENT.DecoyChance = .08
ENT.IRCMChance = 0
ENT.UsesRadar = true
ENT.MaxSpeed = 3200
ENT.FuseRadius = 262 -- 5 meters (1 unit = 0.75 inch) between the rocket and the hull of the target
-- the stock warhead only reaches 300 units, that would be a scratch at fuse distance
ENT.AirburstDamage = 300
ENT.AirburstRadius = 700

ENT.Flight = {
	Stall = 500,
	TurnRate = 130,
	Lift = 1,
	Drag = 1.6e-5,
	TurnDrag = .06,
	BodyRate = 420
}

local STATE_ARMED, STATE_LAUNCHED = 1, 2

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "State")
	self:NetworkVar("Entity", 0, "Radar") -- linked terminal
end

function ENT:IsFlying()
	return self:GetState() == STATE_LAUNCHED
end

function ENT:LaunchStatus()
	return "cagm ready", self:GetState() >= 0
end

if SERVER then
	local CAGM = JMod.CAGM
	local Aircraft = {npc_helicopter = true, npc_combinegunship = true, npc_combinedropship = true}
	local NoseLocal, UpLocal = Vector(0, 1, 0), Vector(0, 0, 1)

	function ENT:IsPrey(ent)
		return IsValid(ent) and (CAGM.Classify(ent) == "vehicle" or Aircraft[ent:GetClass()] == true and ent:Health() > 0)
	end

	-- button of the terminal
	function ENT:FireMotor(ply)
		local state, radar = self:GetState(), self:GetRadar()
		if state < 0 or state == STATE_LAUNCHED or not IsValid(radar) or not self:IsPrey(radar:GetIlluminated()) then return false end
		if IsValid(ply) then JMod.SetEZowner(self, ply) end
		self:SetState(STATE_ARMED)
		self:Launch()

		return true
	end

	-- The rocket of JMod was rewritten in June 2026. Everything that happens after the launch is done here,
	-- so that both the old and the new version work as a base.
	function ENT:GetNoseDir()
		return -self:GetRight()
	end

	function ENT:Launch(...)
		baseclass.Get("ent_jack_gmod_ezherocket").Launch(self, ...)
		if self:GetState() == STATE_LAUNCHED and not self.LaunchTime then self:StartFlight() end
	end

	function ENT:StartFlight()
		self.LaunchTime, self.LastFly, self.NextTrail = CurTime(), CurTime(), 0
		self.FuelLeft = 100
		self.SeenDecoys, self.NextJam, self.NextNotify = {}, 0, 0

		-- not linked by hand: use a friendly terminal that has a lock
		if not IsValid(self:GetRadar()) then
			for _, r in ipairs(ents.FindByClass(self.TerminalClass)) do
				if self:IsPrey(r:GetIlluminated()) and JMod.ShouldAllowControl(r, JMod.GetEZowner(self), false) then
					self:SetRadar(r)
					break
				end
			end
		end
	end

	-- only called by the new version: thrust and steering are in Fly
	function ENT:PhysicsSimulate(phys, dt)
		if self:GetState() ~= STATE_LAUNCHED then self:AeroDrag(self:GetNoseDir(), self.AeroDragMult, nil, dt) end

		return SIM_NOTHING
	end

	function ENT:FindPrey(pos)
		local prey, radar = self.Prey, self:GetRadar()

		-- busy with a decoy until it is gone or passed
		if IsValid(prey) and CAGM.Decoys[prey] and (prey:GetPos() - pos):Dot(self:GetNoseDir()) > 0 then return prey end
		if (self.JammedUntil or 0) > CurTime() then return end
		local lock = IsValid(radar) and radar:GetIlluminated() or nil
		if self:IsPrey(lock) then self.Main = lock elseif not self.KeepsTarget then self.Main = nil end
		if not self:IsPrey(self.Main) then return end
		local tpos = CAGM.TargetPos(self.Main)
		if not (self.UsesRadar and CAGM.HasLOS or CAGM.HasOptics)(pos, tpos) then return end

		return self.Main
	end

	-- where to fly to: ahead of the target, to the place where both meet
	function ENT:AimPoint(pos, vel, tpos, tvel, boosting)
		local spd = vel:Length()
		-- still accelerating: count on the speed it is going to have
		if boosting then spd = math.max(spd, self.MaxSpeed * .8) end
		local lead = CAGM.LeadPoint(pos, math.max(spd, 200), tpos, tvel)
		-- a diving target will not go through the ground
		local tr = CAGM.WorldTrace(tpos, lead)

		return tr.Hit and tr.HitPos or lead
	end

	function ENT:Airburst()
		local pos, owner = self:GetPos(), JMod.GetEZowner(self)
		self:Detonate()
		local dmg = DamageInfo()
		dmg:SetDamage(self.AirburstDamage)
		dmg:SetDamageType(DMG_BLAST)
		dmg:SetDamagePosition(pos)
		dmg:SetAttacker(IsValid(owner) and owner or game.GetWorld())
		dmg:SetInflictor(game.GetWorld())
		util.BlastDamageInfo(dmg, pos, self.AirburstRadius)
	end

	function ENT:Fly()
		local now = CurTime()
		local dt = math.Clamp(now - self.LastFly, 0, .1)
		self.LastFly = now
		local phys = self:GetPhysicsObject()
		if dt <= 0 or not IsValid(phys) or not phys:IsMotionEnabled() then return end
		if now - self.LaunchTime > self.FuseTime then return self:Detonate() end
		local pos, vel = self:GetPos(), phys:GetVelocity()
		local prey = self:FindPrey(pos)
		local boosting = self.FuelLeft > 0
		local nose = self:GetNoseDir()

		if boosting then
			self.FuelLeft = math.max(self.FuelLeft - self.FuelBurn * 10 * dt, 0)
			local push = nose * (self.ThrustForce / self.Mass * dt)
			phys:ApplyForceCenter(push * phys:GetMass())
			vel = vel + push

			if self.NextTrail <= now then
				self.NextTrail = now + .05
				local eff = EffectData()
				eff:SetOrigin(pos)
				eff:SetNormal(-nose)
				eff:SetScale(1)
				util.Effect("eff_jack_gmod_rockettrail", eff, true, true)
			end
		end

		if IsValid(prey) and not CAGM.Decoys[prey] then
			if self.UsesRadar and self.NextNotify <= now then
				self.NextNotify = now + .1
				CAGM.NotifyThreat(prey, CAGM.THREAT_LAUNCH, self)
			end

			prey = CAGM.RollDecoys(pos, prey, self.DecoyKind, self.SeenDecoys, self.DecoyChance) or prey

			if self.IRCMChance > 0 and self.NextJam <= now then
				self.NextJam = now + .25

				if CAGM.RollIRCM(prey, self.IRCMChance) then
					self.JammedUntil = now + 2
					prey = nil
				end
			end
		end

		self.Prey = prey
		local dir = vel:LengthSqr() > 2500 and vel:GetNormalized() or nose

		-- StraightUntil: still leaving a launcher
		if IsValid(prey) and (self.StraightUntil or 0) <= now then
			local tpos = CAGM.TargetPos(prey)
			local tvel = CAGM.TargetVel(prey)
			local aim = (self:AimPoint(pos, vel, tpos, tvel, boosting) - pos):GetNormalized()

			if now - self.LaunchTime > .5 and CAGM.HullFuse(prey, pos, vel - tvel, dt, self.FuseRadius) then
				self:Airburst()

				return
			end

			local new = CAGM.StepVelocity(vel, aim, dt, self.Flight, physenv.GetGravity(), boosting, self.MaxSpeed)
			phys:ApplyForceCenter((new - vel) * phys:GetMass())
			dir = boosting and (dir + aim * 1.5):GetNormalized() or new:GetNormalized()
		end

		CAGM.PointBody(phys, NoseLocal, UpLocal, dir, self.Flight.BodyRate)
	end

	function ENT:Think()
		if self:GetState() ~= STATE_LAUNCHED then return baseclass.Get("ent_jack_gmod_ezherocket").Think(self) end

		-- launched by something that only changed the state
		if not self.LaunchTime then self:StartFlight() end

		if istable(WireLib) then
			WireLib.TriggerOutput(self, "State", self:GetState())
			WireLib.TriggerOutput(self, "Fuel", self.FuelLeft)
		end

		self:Fly()
		self:NextThink(CurTime())

		return true
	end

	function ENT:PostEntityPaste(ply)
		JMod.SetEZowner(self, ply)
		self:SetRadar(NULL)
		self.Prey, self.Main, self.LaunchTime = nil, nil, nil
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	local Glow = Material("mat_jack_gmod_glowsprite")
	CAGM.SetupRender(ENT)

	function ENT:Initialize()
	end

	function ENT:Draw()
		self:SetRenderBounds(Vector(-20, -50, -20), Vector(20, 55, 20))
		-- same place where the stock rocket draws its model
		local m = Matrix()
		m:Translate(Vector(0, -1, 1.5))
		m:Rotate(Angle(0, 90, 0))
		CAGM.DrawPart(self, CAGM.GetModel(self.MeshName), m)
		if self:GetState() ~= STATE_LAUNCHED then return end
		self.FlameUntil = self.FlameUntil or CurTime() + 10 / self.FuelBurn
		if self.FlameUntil < CurTime() then return end
		local pos, back = self:GetPos(), self:GetRight()
		render.SetMaterial(Glow)
		for i = 1, 10 do render.DrawSprite(pos + back * (i * 10 + math.random(30, 40)), 50 - i * 5, 50 - i * 5, Color(255, 255 - i * 10, 255 - i * 20)) end
	end
end
