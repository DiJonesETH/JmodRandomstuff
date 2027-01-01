-- shoulder launcher for the EZ HE Rocket IR
AddCSLuaFile()
SWEP.PrintName = "EZ MANPAD"
SWEP.Author = "CAGM"
SWEP.Category = "JMod - EZ CAGM"
SWEP.Purpose = "Shoots down aircraft with an EZ HE Rocket IR"
SWEP.Instructions = "R: switch on, the battery lasts one minute   RMB: aim and track   LMB: launch when locked   R when empty: load a rocket"
SWEP.Spawnable = true
SWEP.AdminSpawnable = true
SWEP.EZdroppable = true
SWEP.UseHands = false -- hands are part of our own model
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.ViewModel = "models/weapons/c_rpg.mdl" -- both are never seen, the engine only wants to have some
SWEP.WorldModel = "models/weapons/w_rocket_launcher.mdl"
SWEP.ViewModelFOV = 62
SWEP.Slot = 4
SWEP.SlotPos = 6
SWEP.Weight = 5
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = true
SWEP.Secondary.Ammo = "none"
---
SWEP.RocketClass = "ent_jack_gmod_ezherocket_ir"
SWEP.SearchCone = 5 -- degrees around the sight in which a target is picked up
SWEP.TrackCone = 11 -- degrees in which it is kept
SWEP.LockTime = 1.2
SWEP.ReloadTime = 4.2 -- same as CAGM.MANPAD_RELOAD
SWEP.DeployTime = .8
SWEP.ReachRange = 100 -- how close a rocket has to lie for loading
SWEP.LaunchSpeed = 1200
SWEP.Superelevation = .17 -- the tube points this much above the line of sight when it fires
SWEP.IRCMChance = .16
SWEP.BatteryTime = 60 -- seconds from switching on until the launcher is ruined
SWEP.SpinUpTime = 1.5 -- seconds before the seeker works
SWEP.WreckTime = 20 -- seconds a ruined launcher stays on the ground
SWEP.HumSound = "snds_jack_gmod/electric_machine_low_hum_loop.wav"

function SWEP:SetupDataTables()
	self:NetworkVar("Bool", 0, "Loaded")
	self:NetworkVar("Bool", 1, "Locked")
	self:NetworkVar("Entity", 0, "Target")
	self:NetworkVar("Float", 0, "TrackStart")
	self:NetworkVar("Float", 1, "ReloadStart") -- 0 = not loading
	self:NetworkVar("Float", 2, "FireTime")
	self:NetworkVar("Float", 3, "DeployStart")
	self:NetworkVar("Bool", 2, "Active") -- switched on, the battery is running
	self:NetworkVar("Bool", 3, "Dead") -- battery used up without a shot, for good
	self:NetworkVar("Float", 4, "BatteryStart")
end

function SWEP:SeekerReady()
	return self:GetActive() and self:GetLoaded() and CurTime() > self:GetBatteryStart() + self.SpinUpTime
end

function SWEP:Initialize()
	self:SetHoldType("rpg")
	if SERVER then self:SetLoaded(true) end
end

function SWEP:IsReloading()
	return self:GetReloadStart() > 0
end

function SWEP:IsAiming()
	local ply = self:GetOwner()

	return IsValid(ply) and ply:IsPlayer() and ply:KeyDown(IN_ATTACK2) and not ply:KeyDown(IN_SPEED) and not self:IsReloading() and CurTime() > self:GetDeployStart() + self.DeployTime
end

function SWEP:Deploy()
	self:SetDeployStart(CurTime())
	self:SetReloadStart(0)

	if SERVER then
		self:DropTarget()
		self:Hum(self:GetActive())
	end

	return true
end

function SWEP:Holster()
	self:SetReloadStart(0)

	if SERVER then
		self:DropTarget()
		self:Hum(false) -- the battery goes on running
	end

	return true
end

function SWEP:SecondaryAttack()
end

if SERVER then
	local CAGM = JMod.CAGM

	---------------------------------------------------------------- battery
	function SWEP:Hum(on)
		if self.Humming == on then return end
		self.Humming = on
		if on then self:EmitSound(self.HumSound, 65, 165) else self:StopSound(self.HumSound) end
	end

	function SWEP:SwitchOn()
		if self:GetDead() or self:GetActive() or not self:GetLoaded() then return false end
		local start = CurTime()
		self:SetActive(true)
		self:SetBatteryStart(start)
		self:EmitSound("snd_jack_metallicclick.ogg", 65, 110)
		self:EmitSound("snds_jack_gmod/ezsentry_startup.ogg", 60, 150)
		self:Hum(true)
		JMod.Hint(self:GetOwner(), "cagm hint manpad")

		-- a timer, because weapons that are put away or lie around do not think
		timer.Simple(self.BatteryTime, function()
			if IsValid(self) and self:GetActive() and self:GetBatteryStart() == start then self:Ruin() end
		end)

		return true
	end

	function SWEP:SwitchOff()
		self:SetActive(false)
		self:DropTarget()
		self:Hum(false)
	end

	-- one minute without a shot: the launcher is scrap
	function SWEP:Ruin()
		self:SwitchOff()
		self:SetDead(true)
		self:SetReloadStart(0)
		self:EmitSound("snds_jack_gmod/ezsentry_shutdown.ogg", 65, 130)
		local ply = self:GetOwner()
		if IsValid(ply) then JMod.Hint(ply, "cagm hint manpad dead") else self:Vanish() end
	end

	function SWEP:Vanish()
		if self.Vanishing then return end
		self.Vanishing = true
		SafeRemoveEntityDelayed(self, self.WreckTime)
	end

	function SWEP:OnRemove()
		self:Hum(false)
	end

	hook.Add("PlayerCanPickupWeapon", "CAGM_DeadManpad", function(_, wep)
		if wep:GetClass() == "wep_jack_gmod_ezmanpad" and wep:GetDead() then return false end
	end)

	---------------------------------------------------------------- seeker
	function SWEP:DropTarget()
		if IsValid(self:GetTarget()) then self:SetTarget(NULL) end
		if self:GetLocked() then self:SetLocked(false) end
	end

	-- can the seeker see it; cone in degrees around the line of sight. returns the angle
	function SWEP:Sees(ply, ent, cone)
		if not (IsValid(ent) and CAGM.IsAirPrey(ent) and CAGM.IsAirborne(ent)) or CAGM.SamePlatform(ply, ent) then return end
		local eye = ply:GetShootPos()
		local to = CAGM.TargetPos(ent) - eye
		local range = CAGM.CV.IRRange:GetFloat()
		if to:LengthSqr() > range * range then return end
		local off = math.deg(math.acos(math.Clamp(to:GetNormalized():Dot(ply:GetAimVector()), -1, 1)))
		if off <= cone and CAGM.CanSeeEntity(eye, ent, true) then return off end
	end

	function SWEP:Track(ply)
		local now, target = CurTime(), self:GetTarget()

		if not self:Sees(ply, target, self.TrackCone) then
			self:DropTarget()
			local best, bestOff

			for _, c in ipairs(CAGM.GetCandidates()) do
				local off = self:Sees(ply, c.ent, self.SearchCone)
				if off and (not best or off < bestOff) and not CAGM.IsFriendly(ply, c.ent) then best, bestOff = c.ent, off end
			end

			if best then
				self:SetTarget(best)
				self:SetTrackStart(now)
				self.NextJam = now + .25
			end

			return
		end

		-- a jammer on the target throws the seeker back to the start
		if self.NextJam <= now then
			self.NextJam = now + .25

			if CAGM.RollIRCM(target, self.IRCMChance) then
				self:SetTrackStart(now)
				self:SetLocked(false)
			end
		end

		local locked = now - self:GetTrackStart() >= self.LockTime
		if self:GetLocked() ~= locked then self:SetLocked(locked) end
	end

	---------------------------------------------------------------- launch
	function SWEP:PrimaryAttack()
		local now, ply = CurTime(), self:GetOwner()
		if not IsValid(ply) or self:IsReloading() then return end
		self:SetNextPrimaryFire(now + .4)

		if self:GetDead() then
			JMod.Hint(ply, "cagm hint manpad dead")

			return self:EmitSound("snd_jack_turretclick.ogg", 60, 70)
		end

		if not self:GetLoaded() then
			JMod.Hint(ply, "cagm hint manpad reload")

			return self:EmitSound("snd_jack_turretclick.ogg", 60, 100)
		end

		if not self:SeekerReady() or not self:IsAiming() or not self:GetLocked() or not IsValid(self:GetTarget()) then
			JMod.Hint(ply, self:GetActive() and "cagm hint manpad" or "cagm hint manpad off")

			return self:EmitSound("snd_jack_turretclick.ogg", 60, 120)
		end

		if self:LaunchRocket(ply, self:GetTarget()) then self:SetNextPrimaryFire(now + 1) else self:EmitSound("snd_jack_turretclick.ogg", 60, 80) end
	end

	function SWEP:LaunchRocket(ply, target)
		local eye, aim = ply:GetShootPos(), ply:GetAimVector()
		local right = aim:Cross(Vector(0, 0, 1))
		right = right:LengthSqr() > .001 and right:GetNormalized() or Vector(0, -1, 0)
		local up = right:Cross(aim)
		local dir = (aim + up * self.Superelevation):GetNormalized()
		local muzzle = eye + aim * 55 + right * 5 - up * 2
		-- not into a wall right in front of the tube
		if util.TraceLine({start = eye, endpos = muzzle + dir * 40, mask = MASK_SOLID, filter = {ply, self}}).Hit then return false end
		local rocket = ents.Create(self.RocketClass)
		if not IsValid(rocket) then return false end
		local rup = right:Cross(dir)
		rocket:SetPos(muzzle)
		rocket:SetAngles(dir:Cross(rup):AngleEx(rup)) -- the nose of a rocket is its +Y
		JMod.SetEZowner(rocket, ply)
		rocket:SetOwner(ply) -- no collisions with the shooter
		rocket:Spawn()
		rocket:Activate()
		rocket.EZlauncher = self
		rocket.Main = target -- seeker is already locked, no terminal involved
		rocket.StraightUntil = CurTime() + .2
		rocket:SetState(1)
		rocket:Launch(ply)
		local phys = rocket:GetPhysicsObject()
		if IsValid(phys) then phys:SetVelocity(ply:GetVelocity() + dir * self.LaunchSpeed) end

		timer.Simple(.6, function()
			if IsValid(rocket) then rocket:SetOwner(NULL) end
		end)

		self:SetLoaded(false)
		self:SetFireTime(CurTime())
		self:SwitchOff() -- the next rocket brings a new battery
		ply:SetAnimation(PLAYER_ATTACK1)
		ply:ViewPunch(Angle(-5, math.Rand(-1, 1), 0))

		-- what comes out of the rear end hurts whoever stands there
		for i = 1, 3 do util.BlastDamage(self, ply, eye - aim * (60 + i * 45), 45, 40) end
		local eff = EffectData()
		eff:SetOrigin(eye - aim * 40 + right * 5)
		eff:SetNormal(-aim)
		eff:SetScale(2)
		util.Effect("eff_jack_gmod_rocketthrust", eff, true, true)

		return true
	end

	---------------------------------------------------------------- loading
	-- a rocket in the hands, on the ground next to the player or in the JMod inventory
	function SWEP:FindRocket(ply)
		local function Usable(ent)
			return IsValid(ent) and ent:GetClass() == self.RocketClass and ent:GetState() >= 0 and ent:GetState() < 2 and not ent.Exploded and not IsValid(ent.CAGM_Launcher)
		end

		for _, item in ipairs(ply.JModInv and ply.JModInv.items or {}) do
			if Usable(item.ent) then return item.ent end
		end

		local best, bestDist

		for _, ent in ipairs(ents.FindInSphere(ply:GetPos() + Vector(0, 0, 36), self.ReachRange)) do
			if Usable(ent) and not IsValid(ent:GetParent()) then
				local d = ent:GetPos():DistToSqr(ply:GetShootPos())
				if not best or d < bestDist then best, bestDist = ent, d end
			end
		end

		return best
	end

	function SWEP:Reload()
		local ply, now = self:GetOwner(), CurTime()
		-- called every tick while the key is down: one press does one thing
		local held = now - (self.LastReloadKey or -1) < .2
		self.LastReloadKey = now
		if held or not IsValid(ply) or self:IsReloading() then return end

		if self:GetDead() then
			if ply:GetActiveWeapon() == self then ply:DropWeapon(self) end

			return
		end

		if self:GetLoaded() then return self:SwitchOn() end
		if (self.NextReload or 0) > now or now < self:GetFireTime() + .8 then return end
		self.NextReload = now + 1

		if not self:FindRocket(ply) then
			JMod.Hint(ply, "cagm hint manpad reload")

			return self:EmitSound("snd_jack_turretclick.ogg", 60, 100)
		end

		self:SetReloadStart(now)
		self.ReloadSounds = {{.2, "snd_jack_metallicclick.ogg", 90}, {.45, "Canister.ImpactSoft", 100}, {.74, "snd_jack_metallicload.ogg", 110}, {.86, "snd_jack_metallicclick.ogg", 130}}
		ply:SetAnimation(PLAYER_RELOAD)
	end

	function SWEP:FinishReload(ply)
		self:SetReloadStart(0)
		-- the rocket is only used up now, somebody may have taken it in the meantime
		local rocket = self:FindRocket(ply)
		if not rocket then return end
		if JMod.IsEntContained(rocket) then JMod.RemoveFromInventory(ply, rocket, ply:GetShootPos()) end
		rocket:Remove()
		self:SetLoaded(true)
		self:EmitSound("snds_jack_gmod/tone_good.ogg", 60, 120)
	end

	function SWEP:Think()
		local now, ply = CurTime(), self:GetOwner()
		if not IsValid(ply) then return end

		if self:IsReloading() then
			local k = (now - self:GetReloadStart()) / self.ReloadTime

			while self.ReloadSounds and self.ReloadSounds[1] and self.ReloadSounds[1][1] <= k do
				local snd = table.remove(self.ReloadSounds, 1)
				self:EmitSound(snd[2], 65, snd[3])
			end

			if k >= 1 then self:FinishReload(ply) end

			return
		end

		if (self.NextTrack or 0) > now then return end
		self.NextTrack = now + .1
		if self:SeekerReady() and self:IsAiming() then self:Track(ply) else self:DropTarget() end
	end

	function SWEP:OnDrop()
		self:SetReloadStart(0)
		self:DropTarget()
		if self:GetDead() then self:Vanish() end
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	local Icon = Material("entities/wep_jack_gmod_ezmanpad.png")
	local Zero = Vector(0, 0, 0)
	local Grip = Vector(5.6, 0, -8.2) -- where the right hand is, in the space of the launcher

	function SWEP:PrimaryAttack()
	end

	function SWEP:Reload()
	end

	function SWEP:GetProp()
		if not IsValid(self.Prop) then
			self.Prop = ents.CreateClientside("ent_jack_gmod_ezcagm_viewprop")
			self.Prop:Spawn()
		end

		return self.Prop
	end

	function SWEP:OnRemove()
		if IsValid(self.Prop) then self.Prop:Remove() end
	end

	---------------------------------------------------------------- first person
	-- state for CAGM.ManpadPose. Everything hangs on networked times, so it looks the same in singleplayer
	function SWEP:AnimState()
		local now, ft, ply = CurTime(), FrameTime(), self:GetOwner()
		local aiming = self:IsAiming()
		self.AimFrac = math.Approach(self.AimFrac or 0, aiming and 1 or 0, ft * 4)
		local speed = ply:GetVelocity():Length()
		local running = ply:KeyDown(IN_SPEED) and speed > 150
		self.SprintFrac = math.Approach(self.SprintFrac or 0, running and 1 or 0, ft * 3.5)
		self.MoveFrac = math.Approach(self.MoveFrac or 0, ply:OnGround() and math.Clamp(speed / 250, 0, 1) or 0, ft * 4)

		return {
			aim = self.AimFrac,
			sprint = self.SprintFrac,
			move = self.MoveFrac,
			deploy = math.Clamp((now - self:GetDeployStart()) / self.DeployTime, 0, 1),
			fire = self:GetFireTime() > 0 and now - self:GetFireTime() or nil,
			reload = self:IsReloading() and math.Clamp((now - self:GetReloadStart()) / self.ReloadTime, 0, 1) or nil,
			activate = self:GetActive() and (now - self:GetBatteryStart()) / .9 or nil,
			loaded = self:GetLoaded(),
			time = now
		}
	end

	function SWEP:PreDrawViewModel()
		render.SetBlend(0) -- the stock model stays invisible
	end

	function SWEP:GetViewModelPosition(pos, ang)
		self.ViewPos, self.ViewAng = Vector(pos.x, pos.y, pos.z), Angle(ang.p, ang.y, ang.r)

		return pos, ang
	end

	function SWEP:PostDrawViewModel()
		render.SetBlend(1)
		if not (self.ViewPos and IsValid(self:GetOwner())) then return end
		local off, turn, parts = CAGM.ManpadPose(self:AnimState())
		local pos, ang = LocalToWorld(off, Angle(turn.x, turn.y, turn.z), self.ViewPos, self.ViewAng)
		self:GetProp():DrawParts(pos, ang, parts)
	end

	---------------------------------------------------------------- third person
	function SWEP:DrawWorldModel()
		local ply = self:GetOwner()
		local pos, ang = self:GetPos(), self:GetAngles()

		if IsValid(ply) then
			local bone = ply:LookupBone("ValveBiped.Bip01_R_Hand")
			local m = bone and ply:GetBoneMatrix(bone)
			if not m then return end
			ang = ply:EyeAngles()
			ang.r = 0
			pos = m:GetTranslation() + m:GetAngles():Forward() * 3 -- palm
			pos = LocalToWorld(-Grip, Angle(0, 0, 0), pos, ang)
		end

		local parts = {{"manpad_body", Zero, Zero}, {"manpad_tube", Zero, Zero}, {"manpad_trigger", Vector(8.7, 0, -5.9), Zero}, {"manpad_battery", Vector(18.5, 0, -6.4), Zero}}
		if self:GetLoaded() then parts[#parts + 1] = {"manpad_nose", Zero, Zero} end
		self:GetProp():DrawParts(pos, ang, parts)
	end

	---------------------------------------------------------------- sight
	function SWEP:TranslateFOV(fov)
		return fov - 25 * (self.AimFrac or 0)
	end

	function SWEP:AdjustMouseSensitivity()
		return 1 - .5 * (self.AimFrac or 0)
	end

	function SWEP:DrawHUD()
		local C, w, h = CAGM.Colors, ScrW(), ScrH()
		local cx, cy = w / 2, h / 2
		local left = math.max(self:GetBatteryStart() + self.BatteryTime - CurTime(), 0)
		local status, color = "cagm manpad off", C.amber

		if self:GetDead() then
			status, color = "cagm manpad dead", C.red
		elseif self:IsReloading() then
			status = "cagm manpad loading"
		elseif not self:GetLoaded() then
			status = "cagm manpad empty"
		elseif self:GetActive() then
			status, color = self:SeekerReady() and "cagm ready" or "cagm manpad spinup", left > 15 and C.green or C.red
		end

		draw.SimpleTextOutlined(CAGM.L(status), "CAGM-Text", w - 40, h - 60, color, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM, 1, color_black)

		if self:GetActive() then
			-- what is left of the battery
			surface.SetDrawColor(0, 0, 0, 150)
			surface.DrawRect(w - 190, h - 54, 150, 8)
			surface.SetDrawColor(color)
			surface.DrawRect(w - 190, h - 54, 150 * left / self.BatteryTime, 8)
			draw.SimpleTextOutlined(math.ceil(left), "CAGM-Menu", w - 198, h - 50, color, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER, 1, color_black)
		end

		if (self.AimFrac or 0) < .9 or not self:SeekerReady() then return end
		-- the cone in which the seeker picks up targets
		local fov = math.rad(math.max(LocalPlayer():GetFOV(), 10)) / 2
		local r = math.tan(math.rad(self.SearchCone)) / math.tan(fov) * w / 2
		local target, locked = self:GetTarget(), self:GetLocked()
		local col = locked and C.red or IsValid(target) and C.amber or C.green
		surface.DrawCircle(cx, cy, r, col.r, col.g, col.b, 150)
		surface.SetDrawColor(col)
		surface.DrawRect(cx - 1, cy - 1, 3, 3)

		if not IsValid(target) then
			draw.SimpleTextOutlined(CAGM.L("cagm rwr search"), "CAGM-Menu", cx, cy + r + 8, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, 1, color_black)

			return
		end

		local tpos = target:LocalToWorld(target:OBBCenter())
		local p = tpos:ToScreen()
		local k = math.Clamp((CurTime() - self:GetTrackStart()) / self.LockTime, 0, 1)
		-- corners close in on the target until the lock
		local s = 18 + (1 - k) * 40

		for sx = -1, 1, 2 do
			for sy = -1, 1, 2 do
				surface.DrawLine(p.x + sx * s, p.y + sy * s, p.x + sx * (s - 9), p.y + sy * s)
				surface.DrawLine(p.x + sx * s, p.y + sy * s, p.x + sx * s, p.y + sy * (s - 9))
			end
		end

		draw.SimpleTextOutlined(CAGM.DistText(tpos:Distance(EyePos())), "CAGM-Menu", p.x + s + 8, p.y, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 1, color_black)
		draw.SimpleTextOutlined(CAGM.L(locked and "cagm rwr lock" or "cagm tracking"), "CAGM-Text", cx, cy + r + 8, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, 1, color_black)

		-- seeker tone, here because weapons do not think on the client in singleplayer
		if (self.NextTone or 0) < CurTime() then
			self.NextTone = CurTime() + (locked and .09 or .35)
			self:EmitSound("buttons/blip1.wav", 55, locked and 190 or 110, .5)
		end
	end

	function SWEP:DrawWeaponSelection(x, y, w, h, a)
		surface.SetDrawColor(255, 255, 255, a)
		surface.SetMaterial(Icon)
		local s = math.min(w, h)
		surface.DrawTexturedRect(x + (w - s) / 2, y + (h - s) / 2, s, s)
	end

	language.Add("wep_jack_gmod_ezmanpad", "EZ MANPAD")
end
