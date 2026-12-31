-- flight model and the glue to JMod's bombs
local CAGM = JMod.CAGM

---------------------------------------------------------------- flight model
-- turns unit vector `a` towards unit vector `b` by at most `maxAng` radians; returns result, turned angle
function CAGM.RotateTowards(a, b, maxAng)
	local dot = math.Clamp(a:Dot(b), -1, 1)
	local ang = math.acos(dot)
	if ang <= maxAng or ang < 1e-4 then return b, ang end
	local side = b - a * dot

	if side:LengthSqr() < 1e-8 then -- exactly opposite: any perpendicular will do
		side = a:Cross(math.abs(a.z) < .9 and Vector(0, 0, 1) or Vector(1, 0, 0))
	end

	side:Normalize()

	return a * math.cos(maxAng) + side * math.sin(maxAng), maxAng
end

--[[ One step of the aerodynamics. The engine applies gravity by itself, the wings here only add lift and drag.
	spec: Stall     speed at which the wings carry the full load
	      TurnRate  deg/s at and above stall speed
	      Lift      share of gravity across the flight path that is held by the wings
	      Drag      1/unit, deceleration = Drag * speed^2
	      Glide     lift to drag ratio: units flown forward per unit of height lost. nil = lift is free
	      TurnDrag  share of speed lost per radian turned
	maxSpeed: nil or the speed at which the airframe refuses to go faster
	boosting: motor burns, thrust vectoring steers even at low speed ]]
function CAGM.StepVelocity(vel, aimDir, dt, spec, gravity, boosting, maxSpeed)
	local spd = vel:Length()
	local dir = spd > 1 and vel / spd or aimDir
	local authority = math.Clamp((spd / spec.Stall - .4) / .6, 0, 1)
	if boosting then authority = math.max(authority, .7) end
	local turned
	dir, turned = CAGM.RotateTowards(dir, aimDir, math.rad(spec.TurnRate) * authority * dt)
	local loss = spec.Drag * spd * spd * dt + spec.TurnDrag * turned * spd
	if maxSpeed and spd > maxSpeed then loss = math.max(loss, (spd - maxSpeed) * math.min(dt * 12, 1)) end
	local across = gravity - dir * gravity:Dot(dir)
	-- lift is paid for with speed, so without a motor the only way to keep flying is down
	if spec.Glide then loss = loss + across:Length() * spec.Lift * authority / spec.Glide * dt end

	return dir * math.max(spd - loss, 0) - across * (spec.Lift * authority * dt)
end

-- where to aim so that a missile at constant speed meets a target at constant velocity
function CAGM.LeadPoint(pos, spd, tpos, tvel)
	local d = tpos - pos
	local a, b, c = tvel:LengthSqr() - spd * spd, 2 * d:Dot(tvel), d:LengthSqr()
	local t

	if math.abs(a) < 1 then
		t = b < 0 and -c / b or nil
	else
		local disc = b * b - 4 * a * c

		if disc >= 0 then
			local s = math.sqrt(disc)
			local t1, t2 = (-b - s) / (2 * a), (-b + s) / (2 * a)
			if t1 > t2 then t1, t2 = t2, t1 end
			t = t1 > 0 and t1 or t2 > 0 and t2 or nil
		end
	end

	t = math.min(t or math.sqrt(c) / math.max(spd, 100), 8)

	return tpos + tvel * t, t
end

--[[ Aim point for a stand-off attack on a ground position: glide in shallow, then dive.
	ceiling: highest z the weapon may climb to while it has thrust ]]
function CAGM.LoftPoint(pos, target, ceiling, boosting)
	local dx, dy = target.x - pos.x, target.y - pos.y
	local dist = math.sqrt(dx * dx + dy * dy)
	local above = math.max(pos.z - target.z, 0)
	local lift = math.min(math.max(dist - 900, 0) * .3, above * .85)

	if boosting then
		-- climb while the motor burns, there is no other way to get range from the ground
		lift = math.max(lift, math.min(dist * .8, math.max((ceiling or pos.z + 4000) - target.z, 0)))
	end

	return Vector(target.x, target.y, target.z + lift)
end

-- too slow to fly: push the nose down
function CAGM.AvoidStall(aimDir, spd, spec)
	local k = math.Clamp((spec.Stall * 1.25 - spd) / spec.Stall, 0, .7)
	if k <= 0 then return aimDir end

	return (aimDir - Vector(0, 0, k)):GetNormalized()
end

-- turns a physics object so that noseLocal looks along dir and upLocal points as far up as possible
function CAGM.PointBody(phys, noseLocal, upLocal, dir, maxRate)
	local nose, up = phys:LocalToWorldVector(noseLocal), phys:LocalToWorldVector(upLocal)
	local axis = nose:Cross(dir)
	local ang = math.deg(math.atan2(axis:Length(), nose:Dot(dir)))
	if axis:LengthSqr() < 1e-8 then axis = up end
	local omega = axis:GetNormalized() * math.min(ang * 7, maxRate)
	local want = Vector(0, 0, 1) - nose * nose.z

	if want:LengthSqr() > .05 then -- near vertical flight has no useful roll reference
		want:Normalize()
		local cur = (up - nose * up:Dot(nose)):GetNormalized()
		local roll = math.deg(math.atan2(cur:Cross(want):Dot(nose), cur:Dot(want)))
		omega = omega + nose * math.Clamp(roll * 4, -200, 200)
	end

	phys:AddAngleVelocity(phys:WorldToLocalVector(omega) - phys:GetAngleVelocity())
end

-- closest approach within the next moment: used by the proximity fuse
function CAGM.ShouldFuse(pos, vel, tpos, tvel, dt, radius)
	local r, v = tpos - pos, tvel - vel
	local dist = r:Length()
	local vv = v:LengthSqr()
	if vv < 1 then return dist < radius * .5 end
	local t = -r:Dot(v) / vv
	if t > dt * 1.5 then return false end -- still closing in
	if t < -.15 then return false end -- long gone

	return (r + v * math.max(t, 0)):Length() < radius
end

---------------------------------------------------------------- bombs
-- duplicated bombs carry a reference to the module of the original, hence the second check
function CAGM.GetModule(bomb)
	local mod = bomb.CAGM_Module

	return IsValid(mod) and mod.Bomb == bomb and mod or nil
end

-- JMod stabilizes bombs along their velocity on its own. A guided bomb does that itself, and as a bonus
-- the wrapper tells where the nose of bombs we do not know is.
local function WrapAeroDrag()
	if not JMod.AeroDrag or JMod.AeroDrag == CAGM.AeroDragWrapper then return end
	local Old = JMod.AeroDrag

	CAGM.AeroDragWrapper = function(ent, forward, ...)
		if ent.EZbomb then
			ent.CAGM_NoseLocal = ent.CAGM_NoseLocal or ent:WorldToLocal(ent:GetPos() + forward)
			local mod = CAGM.GetModule(ent)
			if mod and mod.InFlight then return end
		end

		return Old(ent, forward, ...)
	end

	JMod.AeroDrag = CAGM.AeroDragWrapper
end

-- nothing holds the bomb any more
function CAGM.IsBombFree(bomb)
	if bomb:IsPlayerHolding() or bomb.CAGM_Physgunned or IsValid(bomb:GetParent()) then return false end
	local phys = bomb:GetPhysicsObject()
	if not (IsValid(phys) and phys:IsMotionEnabled()) then return false end

	for _, con in pairs(constraint.GetTable(bomb)) do
		if con.Type ~= "NoCollide" then return false end -- the bomb bay leaves a nocollide behind for a second
	end

	return true
end

hook.Add("OnPhysgunPickup", "CAGM_Physgun", function(_, ent) if CAGM.IsBomb(ent) then ent.CAGM_Physgunned = true end end)
hook.Add("PhysgunDrop", "CAGM_Physgun", function(_, ent) ent.CAGM_Physgunned = nil end)

-- puts a module (and motor) described by module:Export() onto a fresh bomb
function CAGM.Equip(bomb, data)
	local mod = ents.Create(data.Class)
	if not IsValid(mod) then return end
	mod:SetPos(bomb:GetPos())
	JMod.SetEZowner(mod, JMod.GetEZowner(bomb))
	mod:Spawn()
	mod:Activate()
	mod:Import(data)
	mod:AttachToBomb(bomb, data.Side)

	if data.Motor then
		local motor = ents.Create(data.Motor)

		if IsValid(motor) then
			motor:SetPos(bomb:GetPos())
			JMod.SetEZowner(motor, JMod.GetEZowner(bomb))
			motor:Spawn()
			motor:Activate()
			mod:AttachMotor(motor)
		end
	end

	return mod
end

-- the bomb bay stores bombs as class names only, so it has to be taught to remember modules
local function WrapBombBay()
	local stored = scripted_ents.GetStored("ent_jack_gmod_ezbombbay")
	local ENT = stored and stored.t
	if not ENT or ENT.CAGM_Wrapped or not (ENT.LoadBomb and ENT.BombRelease) then return end
	ENT.CAGM_Wrapped = true
	local Load, Release = ENT.LoadBomb, ENT.BombRelease

	function ENT:LoadBomb(bomb, ...)
		if not IsValid(bomb) or bomb.CAGM_InBay then return end -- it is about to be removed, do not load it twice
		local mod, before = CAGM.GetModule(bomb), #self.Bombs
		local data = mod and mod:Export()
		local ret = Load(self, bomb, ...)

		if #self.Bombs > before then
			bomb.CAGM_InBay = true
			self.Bombs[#self.Bombs][3] = data or nil
		end

		return ret
	end

	function ENT:BombRelease(slot, arm, ply, ...)
		local num = slot or #self.Bombs
		local info = self.Bombs[num]
		local data, class = info and info[3], info and info[1]
		if not data then return Release(self, slot, arm, ply, ...) end
		local known = {}
		for _, ent in ipairs(ents.FindByClass(class)) do known[ent] = true end
		local ret = Release(self, slot, arm, ply, ...)
		local dropped

		for _, ent in ipairs(ents.FindByClass(class)) do
			if not known[ent] then dropped = ent end
		end


		if IsValid(dropped) then
			local mod = CAGM.Equip(dropped, data)
			if mod then mod.LaunchPlatform = CAGM.Platform(self) end
		end

		return ret
	end
end

hook.Add("Initialize", "CAGM_Glue", function()
	WrapAeroDrag()
	WrapBombBay()
end)

WrapAeroDrag()
