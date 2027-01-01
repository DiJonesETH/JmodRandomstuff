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

--[[ Aim point while an engine runs: climb gently to a cruising height, stay there and leave the rest to LoftPoint
	once the target is close. Returns nil when LoftPoint should take over ]]
function CAGM.CruisePoint(pos, target, ceiling)
	local flat = Vector(target.x - pos.x, target.y - pos.y, 0)
	local dist = flat:Length()
	local height = math.min(target.z + 2000, ceiling or pos.z + 2000)
	local missing = height - pos.z
	if missing <= 0 or dist < (pos.z - target.z) * 2 + 900 then return end

	return pos + flat / dist * 1000 + Vector(0, 0, math.min(missing, 260))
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

-- distance from a point to the bounding box of an entity
function CAGM.HullDistance(ent, pos)
	local p, mins, maxs = ent:WorldToLocal(pos), ent:OBBMins(), ent:OBBMaxs()

	return p:Distance(Vector(math.Clamp(p.x, mins.x, maxs.x), math.Clamp(p.y, mins.y, maxs.y), math.Clamp(p.z, mins.z, maxs.z)))
end

-- closer to the hull than radius now, or slipping past it before the next tick. relVel: own velocity minus the target's
function CAGM.HullFuse(ent, pos, relVel, dt, radius)
	if CAGM.HullDistance(ent, pos) <= radius then return true end
	local vv = relVel:LengthSqr()
	if vv < 1 then return false end
	local t = (CAGM.TargetPos(ent) - pos):Dot(relVel) / vv

	return t > 0 and t < dt and CAGM.HullDistance(ent, pos + relVel * t) <= radius
end

---------------------------------------------------------------- bombs
-- duplicated bombs carry a reference to the module of the original, hence the second check
function CAGM.GetModule(bomb)
	local mod = bomb.CAGM_Module

	return IsValid(mod) and mod.Bomb == bomb and mod or nil
end

function CAGM.GetEngine(bomb)
	if not IsValid(bomb) then return end
	local ram = bomb.CAGM_Engine

	return IsValid(ram) and ram.Bomb == bomb and ram or nil
end

--[[ Straps an entity to the outside of a bomb: entity +Y looks along the nose, entity +Z points away from the bomb.
	side: unit vector in bomb space across the nose, by default the side the entity is on right now
	other: something that is already strapped on, the opposite side is taken if it is in the way
	returns nose and side in bomb space, radius of the bomb, visual scale ]]
function CAGM.MountOnBomb(ent, bomb, side, other)
	local nose, center, radius = CAGM.GetBombGeometry(bomb)

	if not side then
		local rel = bomb:WorldToLocal(ent:LocalToWorld(ent:OBBCenter())) - center
		side = rel - nose * rel:Dot(nose)
		-- snap to 45 degree steps so that the kit does not sit crooked
		if side:LengthSqr() < 1 then side = Vector(0, 0, 1) - nose * nose.z end
		if side:LengthSqr() < .01 then side = Vector(1, 0, 0) end
		side:Normalize()
		local a = math.abs(nose.z) > .7 and Vector(1, 0, 0) or Vector(0, 0, 1)
		local b = nose:Cross(a)
		local ang = math.rad(math.Round(math.deg(math.atan2(side:Dot(b), side:Dot(a))) / 45) * 45)
		side = a * math.cos(ang) + b * math.sin(ang)
		if other and other.Side and side:Dot(other.Side) > .5 then side = -other.Side end
	end

	local scale = math.Clamp(radius / 8.3, .6, 2)
	local fwd = bomb:LocalToWorld(nose) - bomb:GetPos()
	local up = bomb:LocalToWorld(side) - bomb:GetPos()
	ent:SetAngles(fwd:Cross(up):AngleEx(up)) -- entity +X = right of the flight direction
	local pos = bomb:LocalToWorld(center + side * (radius + 5 * scale))
	ent:SetPos(pos)
	ent:SetPos(pos - (ent:LocalToWorld(ent:OBBCenter()) - pos))
	ent:SetParent(bomb)
	bomb:DeleteOnRemove(ent)

	return nose, side, radius, scale
end

-- turns an entity so that two of its own directions point along two directions in the world
function CAGM.OrientLocal(ent, localNose, localUp, fwd, up)
	local right, side = localNose:Cross(localUp), fwd:Cross(up)
	-- image of a local axis: its share of nose, up and right carried over
	local function Image(axis) return fwd * axis:Dot(localNose) + up * axis:Dot(localUp) + side * axis:Dot(right) end
	ent:SetAngles(Image(Vector(1, 0, 0)):AngleEx(Image(Vector(0, 0, 1))))
end

-- nothing but air below the bomb; whatever is strapped to it does not count
function CAGM.IsClearOfGround(bomb)
	local filter = {bomb, CAGM.GetEngine(bomb)}
	local mod = CAGM.GetModule(bomb)

	if mod then
		filter[#filter + 1] = mod
		if IsValid(mod:GetMotor()) then filter[#filter + 1] = mod:GetMotor() end
	end

	local pos = bomb:LocalToWorld(bomb:OBBCenter())

	return not util.TraceLine({start = pos, endpos = pos - Vector(0, 0, 100), mask = MASK_SOLID, filter = filter}).Hit
end

-- mounted equipment has no collisions of its own, so it looks for a resource crate held next to it
function CAGM.PollCrates(taker, radius)
	for _, ent in ipairs(ents.FindInSphere(taker:GetPos(), radius)) do
		if ent.IsJackyEZresource and ent.GetResource and ent:IsPlayerHolding() then
			local have = ent:GetResource()
			local used = taker:TryLoadResource(ent.EZsupplies, have)

			if used >= have and used > 0 then
				ent:Remove()
			elseif used > 0 then
				ent:SetEZsupplies(ent.EZsupplies, have - used)
			end
		end
	end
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

-- same for an engine described by engine:Export()
function CAGM.EquipEngine(bomb, data)
	local ram = ents.Create(data.Class)
	if not IsValid(ram) then return end
	ram:SetPos(bomb:GetPos())
	JMod.SetEZowner(ram, JMod.GetEZowner(bomb))
	ram:Spawn()
	ram:Activate()
	ram:SetFuel(data.Fuel)
	ram:AttachToBomb(bomb, data.Side)

	return ram
end

-- the bomb bay stores bombs as class names only, so it has to be taught to remember modules and engines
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
		local ram = CAGM.GetEngine(bomb)
		local ramData = ram and ram:Export()
		local ret = Load(self, bomb, ...)

		if #self.Bombs > before then
			bomb.CAGM_InBay = true
			self.Bombs[#self.Bombs].CAGM_Module = data or nil
			self.Bombs[#self.Bombs].CAGM_Engine = ramData or nil
		end

		return ret
	end

	function ENT:BombRelease(slot, arm, ply, ...)
		local num = slot or #self.Bombs
		local info = self.Bombs[num]
		local data, ramData, class = info and info.CAGM_Module, info and info.CAGM_Engine, info and info[1]
		if not (data or ramData) then return Release(self, slot, arm, ply, ...) end
		local known = {}
		for _, ent in ipairs(ents.FindByClass(class)) do known[ent] = true end
		local ret = Release(self, slot, arm, ply, ...)
		local dropped

		for _, ent in ipairs(ents.FindByClass(class)) do
			if not known[ent] then dropped = ent end
		end


		if IsValid(dropped) then
			local mod = data and CAGM.Equip(dropped, data)
			if ramData then CAGM.EquipEngine(dropped, ramData) end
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
