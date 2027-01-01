-- A very small stand-in for the Garry's Mod server: vectors, angles, rigid bodies, a flat map with a sky.
-- Only as much as the CAGM entities and JMod's own bomb and rocket motor need to fly.
SERVER, CLIENT = true, false
local pi, sin, cos, sqrt, rad, deg = math.pi, math.sin, math.cos, math.sqrt, math.rad, math.deg
function AddCSLuaFile() end
function isfunction(x) return type(x) == "function" end
function isnumber(x) return type(x) == "number" end
function isstring(x) return type(x) == "string" end
function istable(x) return type(x) == "table" end
function math.Clamp(x, a, b) return math.min(math.max(x, a), b) end
function math.Round(x, d) local m = 10 ^ (d or 0) return math.floor(x * m + .5) / m end
function math.Rand(a, b) return a + (b - a) * math.random() end
function string.StartWith(s, p) return s:sub(1, #p) == p end
function string.Explode(sep, s) local t = {} for w in s:gmatch("[^" .. sep .. "]+") do t[#t + 1] = w end return t end
function table.HasValue(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
function tobool(x) return x and x ~= 0 and true or false end

---------------------------------------------------------------- math types
local VM = {} VM.__index = VM
function Vector(x, y, z)
	if type(x) == "table" then return Vector(x.x, x.y, x.z) end
	return setmetatable({x = x or 0, y = y or 0, z = z or 0}, VM)
end
function isvector(v) return getmetatable(v) == VM end
VM.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__unm = function(a) return Vector(-a.x, -a.y, -a.z) end
VM.__mul = function(a, b) if type(a) == "number" then a, b = b, a end if type(b) == "table" then return Vector(a.x * b.x, a.y * b.y, a.z * b.z) end return Vector(a.x * b, a.y * b, a.z * b) end
VM.__div = function(a, b) return Vector(a.x / b, a.y / b, a.z / b) end
VM.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end
VM.__tostring = function(a) return string.format("%.1f %.1f %.1f", a.x, a.y, a.z) end
function VM:Dot(b) return self.x * b.x + self.y * b.y + self.z * b.z end
function VM:Cross(b) return Vector(self.y * b.z - self.z * b.y, self.z * b.x - self.x * b.z, self.x * b.y - self.y * b.x) end
function VM:LengthSqr() return self:Dot(self) end
function VM:Length() return sqrt(self:Dot(self)) end
function VM:Distance(b) return (self - b):Length() end
function VM:DistToSqr(b) return (self - b):LengthSqr() end
function VM:GetNormalized() local l = self:Length() return l > 0 and self / l or Vector() end
function VM:Normalize() local n = self:GetNormalized() self.x, self.y, self.z = n.x, n.y, n.z end
function VectorRand() return Vector(math.Rand(-1, 1), math.Rand(-1, 1), math.Rand(-1, 1)) end
vector_origin = Vector()

-- orientation = {f, l, u}: world directions of the local X, Y, Z axes
local function FromAngles(p, y, r)
	local sp, cp, sy, cy, sr, cr = sin(rad(p)), cos(rad(p)), sin(rad(y)), cos(rad(y)), sin(rad(r)), cos(rad(r))
	return {Vector(cp * cy, cp * sy, -sp), Vector(sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, sr * cp), Vector(cr * sp * cy + sr * sy, cr * sp * sy - sr * cy, cr * cp)}
end
local AM = {}
AM.__index = AM
AM.__add = function(a, b) return Angle(a.p + b.p, a.y + b.y, a.r + b.r) end
local function FromBasis(m)
	local f, l, u = m[1], m[2], m[3]
	local xy = sqrt(f.x ^ 2 + f.y ^ 2)
	if xy > .001 then return Angle(deg(math.atan2(-f.z, xy)), deg(math.atan2(f.y, f.x)), deg(math.atan2(l.z, u.z))) end
	return Angle(deg(math.atan2(-f.z, xy)), deg(math.atan2(-l.x, l.y)), 0)
end
function Angle(p, y, r) return setmetatable({p = p or 0, y = y or 0, r = r or 0}, AM) end
function AM:Basis() return FromAngles(self.p, self.y, self.r) end
function AM:Forward() return self:Basis()[1] end
function AM:Right() return -self:Basis()[2] end
function AM:Up() return self:Basis()[3] end
local function Rot(v, axis, a)
	local c, s = cos(a), sin(a)
	return v * c + axis:Cross(v) * s + axis * (axis:Dot(v) * (1 - c))
end
function AM:RotateAroundAxis(axis, d)
	local m = self:Basis()
	for i = 1, 3 do m[i] = Rot(m[i], axis:GetNormalized(), rad(d)) end
	local a = FromBasis(m)
	self.p, self.y, self.r = a.p, a.y, a.r
end
function VM:AngleEx(up)
	local f = self:GetNormalized()
	local l = up:Cross(f):GetNormalized()
	return FromBasis({f, l, f:Cross(l)})
end
function VM:Angle() return self:AngleEx(math.abs(self:GetNormalized().z) > .999 and Vector(1, 0, 0) or Vector(0, 0, 1)) end

---------------------------------------------------------------- world
World = {time = 0, dt = 1 / 66, sky = 9000, gravity = Vector(0, 0, -600), walls = {}}
function CurTime() return World.time end
function FrameTime() return World.dt end
physenv = {GetGravity = function() return World.gravity end, _s = {MaxVelocity = 4000}, GetPerformanceSettings = function() return physenv._s end, SetPerformanceSettings = function(s) physenv._s = s end}
MASK_SOLID, MASK_SOLID_BRUSHONLY, MASK_OPAQUE = 1, 2, 3
util = {
	AddNetworkString = function() end, Effect = function() end, BlastDamage = function() end, BlastDamageInfo = function(d, pos, r) World.blast = {pos = pos, radius = r} end, ScreenShake = function() end, Decal = function() end,
	GetSurfaceData = function() end,
	TraceLine = function(t)
		local a, b = t.start, t.endpos
		local r = {Hit = false, HitPos = b, Fraction = 1, HitNormal = Vector(0, 0, 1), Entity = NULL, HitSky = false, HitWorld = false}
		local function plane(z, sky)
			if (a.z - z) * (b.z - z) < 0 then
				local f = (a.z - z) / (a.z - b.z)
				if f < r.Fraction then r.Hit, r.Fraction, r.HitPos, r.HitSky, r.HitWorld = true, f, a + (b - a) * f, sky, true end
			end
		end
		plane(0, false) plane(World.sky, true)
		-- walls of the map: {mins, maxs}
		for _, w in ipairs(World.walls) do
			local t0, t1, d = 0, 1, b - a
			for _, k in ipairs({"x", "y", "z"}) do
				if math.abs(d[k]) < 1e-9 then
					if a[k] < w[1][k] or a[k] > w[2][k] then t0, t1 = 1, 0 end
				else
					local u, v = (w[1][k] - a[k]) / d[k], (w[2][k] - a[k]) / d[k]
					t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
				end
			end
			if t0 <= t1 and t0 < r.Fraction then r.Hit, r.Fraction, r.HitPos, r.HitSky, r.HitWorld = true, t0, a + d * t0, false, true end
		end
		-- entities listed in World.solids block traces like props do in the game, unless they are filtered out
		for _, e in ipairs(World.solids or {}) do
			local f = t.filter
			local skip = e._removed or f == e or type(f) == "function" and not f(e) or type(f) == "table" and not f._ent and table.HasValue(f, e)
			local ab, c = b - a, e:LocalToWorld(e:OBBCenter())
			local k = math.Clamp((c - a):Dot(ab) / math.max(ab:LengthSqr(), 1e-6), 0, 1)
			if not skip and (a + ab * k):Distance(c) < 40 and k < r.Fraction then
				r.Hit, r.Fraction, r.HitPos, r.HitSky, r.HitWorld, r.Entity = true, k, a + (c - a):GetNormalized() * ((c - a):Length() - 40), false, false, e
			end
		end
		return r
	end,
	QuickTrace = function(p, d, f) return util.TraceLine({start = p, endpos = p + d, filter = f}) end
}

local Timers = {}
timer = {Simple = function(t, f) Timers[#Timers + 1] = {CurTime() + t, f} end}

---------------------------------------------------------------- entities
local EM, All, Classes, NextIndex = {}, {}, {}, 1
NULL = setmetatable({_null = true}, {__index = function(_, k) if k == "IsValid" then return function() return false end end end})
function IsValid(e) return type(e) == "table" and e.IsValid ~= nil and e:IsValid() or false end
function isentity(e) return type(e) == "table" and e._ent or false end
function EM:IsValid() return not self._removed end
function EM:EntIndex() return self._index end
function EM:GetClass() return self._class end
for _, n in ipairs({"SetModel", "SetSolid", "SetMoveType", "DrawShadow", "SetUseType", "EmitSound", "StopSound", "SetMaterial", "SetSkin", "SetCollisionGroup", "SetNoDraw", "SetNotSolid", "TakePhysicsDamage", "RemoveCallback", "Fire", "ForcePlayerDrop", "SetModelScale", "SetNW2Bool"}) do EM[n] = function() end end
for _, n in ipairs({"IsPlayer", "IsNPC", "IsNextBot", "IsWorld", "IsVehicle", "IsPlayerHolding", "GetNoDraw", "IsOnFire"}) do EM[n] = function(s) return s["_" .. n] or false end end
function EM:GetOwner() return IsValid(self._owner) and self._owner or NULL end
function EM:SetOwner(o) self._owner = o end
for _, n in ipairs({"SetHoldType", "SetNextPrimaryFire", "SetAnimation", "ViewPunch", "SetActiveWeapon"}) do EM[n] = function() end end
function EM:StartMotionController() self._motion = true end
function EM:WaterLevel() return 0 end
function EM:Health() return 100 end
function EM:PhysicsInit()
	self._phys = setmetatable({ent = self, mass = 10, vel = Vector(), ang = Vector(), motion = true}, {__index = PhysMeta})
end
EM.PhysicsInitSphere = EM.PhysicsInit
function EM:PhysicsInitBox() self:PhysicsInit() end
function EM:PhysicsInitConvex(points) assert(#points >= 4) self:PhysicsInit() end
function EM:EnableCustomCollisions() end
function EM:SetCollisionBounds(a, b) self._mins, self._maxs = a, b end
function EM:SetLocalAngles(a) if IsValid(self._parent) then self._m = a:Basis() else self:SetAngles(a) end end
function EM:GetPhysicsObject() return self._phys or NULL end
function EM:GetParent() return IsValid(self._parent) and self._parent or NULL end
function EM:GetChildren() local t = {} for _, e in ipairs(All) do if not e._removed and e._parent == self then t[#t + 1] = e end end return t end
function EM:SetParent(p)
	local pos, m = self:GetPos(), self:GetBasis()
	self._parent = IsValid(p) and p or nil
	self:SetPos(pos) self:SetBasis(m)
end
local function rotv(m, v) return m[1] * v.x + m[2] * v.y + m[3] * v.z end
local function unrot(m, v) return Vector(m[1]:Dot(v), m[2]:Dot(v), m[3]:Dot(v)) end
function EM:GetBasis()
	if IsValid(self._parent) then local pm = self._parent:GetBasis() return {rotv(pm, self._m[1]), rotv(pm, self._m[2]), rotv(pm, self._m[3])} end
	return self._m
end
function EM:SetBasis(m)
	if IsValid(self._parent) then local pm = self._parent:GetBasis() m = {unrot(pm, m[1]), unrot(pm, m[2]), unrot(pm, m[3])} end
	self._m = m
end
function EM:GetPos()
	if IsValid(self._parent) then return self._parent:GetPos() + rotv(self._parent:GetBasis(), self._pos) end
	return Vector(self._pos)
end
function EM:SetPos(p)
	if IsValid(self._parent) then self._pos = unrot(self._parent:GetBasis(), p - self._parent:GetPos()) else self._pos = Vector(p) end
end
function EM:SetAngles(a) self:SetBasis(a:Basis()) end
function EM:GetAngles() return FromBasis(self:GetBasis()) end
function EM:GetForward() return self:GetBasis()[1] end
function EM:GetRight() return -self:GetBasis()[2] end
function EM:GetUp() return self:GetBasis()[3] end
function EM:LocalToWorld(v) return self:GetPos() + rotv(self:GetBasis(), v) end
function EM:WorldToLocal(v) return unrot(self:GetBasis(), v - self:GetPos()) end
function EM:OBBMins() return self._mins or Vector(-6, -30, -6) end
function EM:OBBMaxs() return self._maxs or Vector(6, 30, 6) end
function EM:OBBCenter() return (self:OBBMins() + self:OBBMaxs()) * .5 end
function EM:WorldSpaceCenter() return self:LocalToWorld(self:OBBCenter()) end
function EM:WorldSpaceAABB() local c = self:WorldSpaceCenter() return c - Vector(20, 20, 20), c + Vector(20, 20, 20) end
function EM:BoundingRadius() return 60 end
function EM:GetVelocity() return self._phys and self._phys.vel or self._vel or Vector() end
function EM:DeleteOnRemove(e) self._del = self._del or {} self._del[e] = true end
function EM:DontDeleteOnRemove(e) if self._del then self._del[e] = nil end end
function EM:AddCallback(_, f) self._cb = self._cb or {} table.insert(self._cb, f) end
function EM:NextThink(t) self._next = t end
function EM:Activate() end
function EM:GetNW2Entity(_, d) return d or NULL end
function EM:Remove()
	if self._removed then return end
	if self.OnRemove then self:OnRemove() end
	self._removed = true
	for e in pairs(self._del or {}) do if IsValid(e) then e:Remove() end end
	for _, e in ipairs(All) do if e._parent == self then e:Remove() end end
end
function EM:NetworkVar(_, _, name)
	self["Set" .. name] = function(s, v) s._nw[name] = v end
	self["Get" .. name] = function(s) local v = s._nw[name] if v == nil then return s._nwd[name] end return v end
end
function EM:Spawn()
	if self.SetupDataTables then
		local real = self.NetworkVar
		self.NetworkVar = function(s, typ, slot, name)
			assert(type(slot) == "number" and slot >= 0, "bad slot")
			local key = typ .. slot
			assert(not s._slots[key], self._class .. ": NetworkVar slot used twice: " .. key) s._slots[key] = true
			s._nwd[name] = ({Int = 0, Float = 0, Bool = false, Vector = Vector(), Entity = NULL, String = "", Angle = Angle()})[typ]
			real(s, typ, slot, name)
		end
		self:SetupDataTables()
	end
	if self.Initialize then self:Initialize() end
end

PhysMeta = {}
function PhysMeta:IsValid() return not self.ent._removed end
function PhysMeta:GetMass() return self.mass end
function PhysMeta:SetMass(m) self.mass = m end
function PhysMeta:GetVelocity() return Vector(self.vel) end
function PhysMeta:SetVelocity(v) self.vel = Vector(v) end
function PhysMeta:ApplyForceCenter(f) if self.motion then self.vel = self.vel + f / self.mass end end
function PhysMeta:GetAngleVelocity() return Vector(self.ang) end
function PhysMeta:AddAngleVelocity(v) self.ang = self.ang + v end
function PhysMeta:LocalToWorldVector(v) return rotv(self.ent:GetBasis(), v) end
function PhysMeta:WorldToLocalVector(v) return unrot(self.ent:GetBasis(), v) end
function PhysMeta:GetMassCenter() return self.ent:OBBCenter() end
function PhysMeta:LocalToWorld(v) return self.ent:LocalToWorld(v) end
function PhysMeta:EnableMotion(b) self.motion = b end
function PhysMeta:IsMotionEnabled() return self.motion end
function PhysMeta:EnableGravity(b) self.nograv = not b end
function PhysMeta:SetDamping(l) self.damp = l end
for _, n in ipairs({"Wake", "Sleep", "EnableDrag", "SetMaterial", "SetDragCoefficient", "SetBuoyancyRatio", "ApplyForceOffset"}) do PhysMeta[n] = function() end end

function RegisterClass(class, ENT) Classes[class] = ENT end
function ClassTable(class)
	local E = Classes[class]
	if not E then return end
	if not E._linked then
		E._linked = true
		local base = E.Base and ClassTable(E.Base)
		setmetatable(E, {__index = base or EM})
		-- GMod merges tables of a class with those of its base
		for k, v in pairs(base or {}) do
			local own = rawget(E, k)
			if type(own) == "table" and type(v) == "table" and not getmetatable(own) and k ~= "Slots" then
				for kk, vv in pairs(v) do if own[kk] == nil then own[kk] = vv end end
			end
		end
	end
	return E
end
baseclass = {Get = function(c) return ClassTable(c) end}
scripted_ents = {GetStored = function(c) return Classes[c] and {t = Classes[c]} end}
hook = {_h = {}, Add = function(n, id, f) hook._h[n] = hook._h[n] or {} hook._h[n][id] = f end, Remove = function(n, id) if hook._h[n] then hook._h[n][id] = nil end end,
	Run = function(n, ...) for _, f in pairs(hook._h[n] or {}) do local r = f(...) if r ~= nil then return r end end end}
-- Like in the game, methods of the engine win over fields of the entity. That matters for Use, which is both:
-- ent.Use is always the engine function, the handler of the entity is only found in ent:GetTable().
local depth = 0
function EM.EngineUse(ent, ...)
	local handler = ent:GetTable().Use
	if not handler then return end
	depth = depth + 1
	if depth > 50 then depth = 0 error("the game crashes here: Use calls itself without end") end
	local ok, err = pcall(handler, ent, ...)
	depth = math.max(depth - 1, 0)
	if not ok then error(err, 0) end
end
function EntityMeta(E)
	return {
		__index = function(t, k) if k == "Use" then return EM.EngineUse end return E[k] end,
		__newindex = function(t, k, v) if k == "Use" then rawget(t, "_tab").Use = v else rawset(t, k, v) end end
	}
end
function EM:GetTable()
	local t = self
	return setmetatable({}, {__index = function(_, k)
		if k ~= "Use" then return t[k] end
		if t._tab.Use ~= nil then return t._tab.Use end
		local E = ClassTable(t._class)
		return E and E.Use
	end})
end
EntityMethods = EM
ents = {
	Create = function(class)
		local E = ClassTable(class) or setmetatable({}, {__index = EM})
		local e = setmetatable({_tab = {}, _ent = true, _class = class, _index = NextIndex, _pos = Vector(), _m = Angle():Basis(), _nw = {}, _nwd = {}, _slots = {}, _next = 0, _born = CurTime()}, EntityMeta(E))
		NextIndex = NextIndex + 1
		All[#All + 1] = e
		return e
	end,
	FindByClass = function(c) local t = {} for _, e in ipairs(All) do if not e._removed and e._class == c then t[#t + 1] = e end end return t end,
	FindInSphere = function(p, r) local t = {} for _, e in ipairs(All) do if not e._removed and e:GetPos():Distance(p) <= r then t[#t + 1] = e end end return t end,
	Iterator = function()
		local t = {} for _, e in ipairs(All) do if not e._removed then t[#t + 1] = e end end
		return ipairs(t)
	end
}
player = {Iterator = function() return ipairs({}) end}
game = {GetWorld = function() return NULL end}
constraint = {
	_w = {},
	RemoveAll = function(e) constraint._w[e] = nil end,
	GetTable = function(e) return constraint._w[e] or {} end,
	HasConstraints = function(e) return constraint._w[e] ~= nil end,
	FindConstraint = function(e) return constraint._w[e] and constraint._w[e][1] end,
	GetAllConstrainedEntities = function(e) local t = {[e] = e} for _, c in ipairs(constraint._w[e] or {}) do t[c.Other] = c.Other end return t end,
	Weld = function(a, b) constraint._w[a] = {{Type = "Weld", Other = b}} end
}
function SafeRemoveEntityDelayed(e, t) timer.Simple(t, function() if IsValid(e) then e:Remove() end end) end
function SafeRemoveEntity(e) if IsValid(e) then e:Remove() end end
concommand = {Add = function() end}
engine = {ActiveGamemode = function() return "sandbox" end}
sound = {Play = function() end}
net = setmetatable({}, {__index = function() return function() end end})
bit = bit or require("bit")
function CreateConVar(_, d) return {GetFloat = function() return tonumber(d) end, GetBool = function() return tonumber(d) ~= 0 end} end
function GetConVar() return {GetFloat = function() return 600 end} end
EffectData = function() return setmetatable({}, {__index = function() return function() end end}) end
DamageInfo = EffectData
DMG_BLAST = 64
language = {Add = function() end}
function ErrorNoHalt(m) error(m) end
IN_ATTACK2, IN_SPEED, PLAYER_ATTACK1, PLAYER_RELOAD = 2048, 131072, 5, 1
FL_NOTARGET, MOVETYPE_NOCLIP = 65536, 8
FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY = 1, 2, 4
SIM_NOTHING, SIM_LOCAL_ACCELERATION = 0, 1
COLLISION_GROUP_NONE, COLLISION_GROUP_WORLD, SOLID_NONE, MOVETYPE_NONE = 0, 20, 0, 0
SOLID_VPHYSICS, MOVETYPE_VPHYSICS, SIMPLE_USE, ONOFF_USE, USE_ON, USE_OFF, OBS_MODE_NONE, D_LI, TEAM_UNASSIGNED = 1, 2, 3, 4, 1, 0, 0, 3, 1001

---------------------------------------------------------------- simulation
function StepWorld()
	World.time = World.time + World.dt
	local due = {}
	for i = #Timers, 1, -1 do if Timers[i][1] <= CurTime() then due[#due + 1] = table.remove(Timers, i) end end
	for i = #due, 1, -1 do due[i][2]() end
	local list = {}
	for _, e in ipairs(All) do if not e._removed then list[#list + 1] = e end end
	All = list
	for _, e in ipairs({unpack(All)}) do
		if not e._removed and e.Think and e._next <= CurTime() then e:Think() end
	end
	for _, e in ipairs({unpack(All)}) do
		local p = e._phys
		if p and not e._removed and p.motion and not IsValid(e._parent) and not constraint._w[e] and not e._static then
			if not p.nograv then p.vel = p.vel + World.gravity * World.dt end
			if p.damp then p.vel = p.vel * math.max(0, 1 - p.damp * World.dt) end
			if e._motion and e.PhysicsSimulate then
				local _, lin, mode = e:PhysicsSimulate(p, World.dt)
				if mode == SIM_LOCAL_ACCELERATION then p.vel = p.vel + rotv(e._m, lin) * World.dt end
			end
			local mv, l = physenv._s.MaxVelocity, p.vel:Length()
			if l > mv then p.vel = p.vel * (mv / l) end
			local old = Vector(p.vel)
			e._pos = e._pos + p.vel * World.dt
			local w = rotv(e._m, p.ang)
			local a = w:Length()
			if a > 1e-6 then for i = 1, 3 do e._m[i] = Rot(e._m[i], w / a, rad(a * World.dt)) end end
			if e._pos.z < 0 then
				e._pos.z = 0
				p.vel = Vector(p.vel.x * .5, p.vel.y * .5, 0)
				p.ang = p.ang * .5
				local data = {DeltaTime = 1, Speed = math.abs(old.z), OurOldVelocity = old, HitEntity = game.GetWorld()}
				if data.Speed > 30 then
					if e.OnGroundHit then e:OnGroundHit(data) end
					for _, f in ipairs(e._cb or {}) do f(e, data) end
				end
			end
		elseif p and constraint._w[e] then
			local o = constraint._w[e][1].Other
			p.vel = o:GetVelocity()
			e._pos = e._pos + p.vel * World.dt
		elseif e._path then
			e:_path(World.dt)
		end
	end
end
