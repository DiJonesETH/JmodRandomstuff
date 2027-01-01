local CAGM = JMod.CAGM
local CMD = CAGM.CMD

for _, n in ipairs({"CAGM_Map", "CAGM_Radar", "CAGM_TV", "CAGM_Contacts", "CAGM_Cmd", "CAGM_Result"}) do util.AddNetworkString(n) end

local function WritePos(v)
	net.WriteFloat(v.x)
	net.WriteFloat(v.y)
	net.WriteFloat(v.z)
end

local function ReadPos()
	return Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
end

function CAGM.GetMapBounds()
	if CAGM.MapBounds then return CAGM.MapBounds[1], CAGM.MapBounds[2] end
	local world = game.GetWorld()
	local mins, maxs = world:GetModelBounds()
	if not mins or mins:DistToSqr(maxs) < 1000 then mins, maxs = Vector(-16384, -16384, -16384), Vector(16384, 16384, 16384) end
	CAGM.MapBounds = {mins, maxs}

	return mins, maxs
end

function CAGM.OpenMap(ent, ply)
	local mins, maxs = CAGM.GetMapBounds()
	net.Start("CAGM_Map")
	net.WriteEntity(ent)
	WritePos(mins)
	WritePos(maxs)
	net.Send(ply)
end

function CAGM.OpenRadar(ent, ply)
	net.Start("CAGM_Radar")
	net.WriteEntity(ent)
	net.Send(ply)
end

-- contacts go only to players that have the radar screen open
function CAGM.SendContacts(radar)
	local to = {}

	for ply, expires in pairs(radar.Viewers) do
		if IsValid(ply) and expires > CurTime() then to[#to + 1] = ply else radar.Viewers[ply] = nil end
	end

	if #to == 0 then return end
	local list = {}

	for _, c in ipairs(radar.Contacts) do
		if IsValid(c.ent) then list[#list + 1] = c end
	end

	net.Start("CAGM_Contacts")
	net.WriteEntity(radar)
	net.WriteUInt(#list, 8)

	for _, c in ipairs(list) do
		local name = c.ent:IsPlayer() and c.ent:Nick() or (isstring(c.ent.PrintName) and c.ent.PrintName ~= "" and c.ent.PrintName) or c.ent:GetClass()
		net.WriteUInt(c.ent:EntIndex(), 13)
		net.WriteString(string.sub(name, 1, 40))
		net.WriteBool(c.friendly)
		net.WriteBool(c.air ~= false)
		WritePos(CAGM.TargetPos(c.ent))
		WritePos(CAGM.TargetVel(c.ent))
	end

	net.Send(to)
end

local function Result(ply, ok)
	net.Start("CAGM_Result")
	net.WriteBool(ok == true)
	net.Send(ply)
end

-- is this a module next to the terminal that the player may configure
local function ModuleOK(mod, term, ply, class, anywhere)
	if not IsValid(mod) or not (istable(class) and class[mod:GetClass()] or mod:GetClass() == class) then return false end
	if not JMod.ShouldAllowControl(mod, ply, true) then return false end

	return anywhere or mod:GetPos():DistToSqr(term:GetPos()) <= CAGM.LINK_RANGE ^ 2
end

local MapCommands = {
	[CMD.SET_TARGET] = function(ply, ent, pos)
		-- NaN is the only number that differs from itself
		if pos.x ~= pos.x or pos.y ~= pos.y or pos.z ~= pos.z then return false end
		local mins, maxs = CAGM.GetMapBounds()
		if pos.x < mins.x or pos.y < mins.y or pos.x > maxs.x or pos.y > maxs.y then return false end
		pos.z = math.Clamp(pos.z, mins.z, maxs.z)
		ent:ChooseTarget(pos)

		return true
	end,
	[CMD.CLEAR_TARGET] = function(ply, ent)
		ent:ClearTarget()

		return true
	end,
	[CMD.UPLOAD] = function(ply, ent, mod) return ModuleOK(mod, ent, ply, "ent_jack_gmod_ezcagm_gnss") and ent:Upload(mod) end
}

local RadarCommands = {
	[CMD.LOCK] = function(ply, ent, target) return ent:TryLock(target) end,
	[CMD.UNLOCK] = function(ply, ent)
		ent:SetLock(NULL)

		return true
	end,
	[CMD.LINK] = function(ply, ent, mod)
		if not ModuleOK(mod, ent, ply, ent.LinkClasses) or mod:IsFlying() then return false end
		mod:SetRadar(ent)
		mod:EmitSound("snds_jack_gmod/tone_good.ogg", 65, 110)

		return true
	end,
	[CMD.LAUNCH] = function(ply, ent, mod)
		if not ModuleOK(mod, ent, ply, ent.LinkClasses, true) or mod:GetRadar() ~= ent then return false end
		if not IsValid(ent:GetIlluminated()) then return false end

		return mod:FireMotor(ply)
	end,
	[CMD.POWER] = function(ply, ent)
		local station = ent.GetStation and ent:GetStation()

		-- the switch of a terminal works for the building behind it
		if ent:GetState() == 1 and (not ent.GetStation or ent:GetRunningStation()) then
			ent:TurnOff()
			if IsValid(station) then station:TurnOff() end
		else
			ent:TurnOn(ply)
		end

		return true
	end
}

---------------------------------------------------------------- TV-IR terminal
function CAGM.OpenTV(ent, ply)
	net.Start("CAGM_TV")
	net.WriteEntity(ent)
	net.Send(ply)
end

-- what the operator clicked on: the vehicle, NPC or player on or right next to the line, any other entity on it,
-- otherwise the place behind it
function CAGM.PickTarget(mod, from, dir)
	local tr = util.TraceLine({start = from, endpos = from + dir * 40000, mask = MASK_SOLID, filter = function(e) return not mod:IsOwnStuff(e) end})
	local hit = IsValid(tr.Entity) and not string.StartWith(tr.Entity:GetClass(), "func_") and CAGM.Root(tr.Entity) or nil
	if hit and (mod:IsOwnStuff(hit) or CAGM.SmokeBlocks(from, tr.HitPos)) then hit = nil end
	if hit and CAGM.Classify(hit) then return hit end
	local best, bestOff

	for _, c in ipairs(CAGM.GetCandidates()) do
		local ent = c.ent

		if IsValid(ent) and not mod:IsOwnStuff(ent) then
			local tpos = CAGM.TargetPos(ent)
			local to = tpos - from
			local off = math.deg(math.acos(math.Clamp(to:GetNormalized():Dot(dir), -1, 1)))
			-- its apparent size and a little more
			local allowed = math.deg(math.atan(ent:BoundingRadius() * .7 / math.max(to:Length(), 1))) + 1
			if off < allowed and (not best or off < bestOff) and CAGM.CanSeeEntity(from, ent, true) then best, bestOff = ent, off end
		end
	end

	if best or hit then return best or hit end
	tr = CAGM.WorldTrace(from, from + dir * 40000)
	if tr.Hit and not tr.HitSky then return nil, tr.HitPos end
end

local TVCommands = {
	[CMD.LINK] = RadarCommands[CMD.LINK],
	[CMD.LAUNCH] = function(ply, ent, mod) return ModuleOK(mod, ent, ply, ent.LinkClasses, true) and mod:GetRadar() == ent and mod:FireMotor(ply) end,
	[CMD.TV_AUTO] = function(ply, ent, mod)
		if not ModuleOK(mod, ent, ply, ent.LinkClasses, true) or mod:GetRadar() ~= ent then return false end
		mod:ClearOperatorTarget()

		return true
	end,
	[CMD.TV_PICK] = function(ply, ent, mod)
		local from, dir = ReadPos(), ReadPos()
		if not ModuleOK(mod, ent, ply, ent.LinkClasses, true) or mod:GetRadar() ~= ent then return false end
		-- the client is a little behind, so its camera position is used if it is plausible
		if not (from:DistToSqr(mod:GetPos()) < 3000 ^ 2) then return false end
		if not (dir:LengthSqr() > .5 and dir:LengthSqr() < 2) then return false end
		local target, pos = CAGM.PickTarget(mod, from, dir:GetNormalized())
		if not (target or pos) then return false end
		mod:SetOperatorTarget(target, pos)

		return true
	end
}

-- the operator has to receive what the camera sees
hook.Add("SetupPlayerVisibility", "CAGM_TV", function(ply)
	local mod = ply.CAGM_Watch
	if IsValid(mod) and (ply.CAGM_WatchUntil or 0) > CurTime() then AddOriginToPVS(mod:GetSeekerPos()) end
	local radar = ply.CAGM_Camera
	if IsValid(radar) and radar.CameraView and (radar.Viewers[ply] or 0) > CurTime() then AddOriginToPVS(radar:GetAntennaPos()) end
end)

local Terminals = {
	ent_jack_gmod_ezgnssterminal = MapCommands,
	ent_jack_gmod_ezsarhradar = RadarCommands,
	ent_jack_gmod_ezphasedterminal = RadarCommands,
	ent_jack_gmod_ezirterminal = RadarCommands,
	ent_jack_gmod_eztvterminal = TVCommands
}

net.Receive("CAGM_Cmd", function(_, ply)
	local ent, cmd = net.ReadEntity(), net.ReadUInt(4)
	if not (IsValid(ply) and ply:Alive() and IsValid(ent)) then return end
	local commands = Terminals[ent:GetClass()]
	if not commands or ent:GetState() < 0 then return end
	if ent:GetPos():DistToSqr(ply:GetPos()) > CAGM.USE_RANGE ^ 2 then return end

	if cmd == CMD.VIEWING then
		if ent.Viewers then ent.Viewers[ply], ply.CAGM_Camera = CurTime() + 3, ent end

		return
	end

	if cmd == CMD.TV_WATCH then
		local mod = net.ReadEntity()

		if commands == TVCommands and ent:GetElectricity() > 0 and ModuleOK(mod, ent, ply, ent.LinkClasses, true) and mod:GetRadar() == ent then
			ply.CAGM_Watch, ply.CAGM_WatchUntil = mod, CurTime() + 1.5
			ent:ConsumeElectricity(.1)
		end

		return
	end

	local fn = commands[cmd]
	if not fn or (ply.CAGM_NextCmd or 0) > CurTime() then return end
	ply.CAGM_NextCmd = CurTime() + .1
	if not JMod.ShouldAllowControl(ent, ply, true) then return Result(ply, false) end
	local arg

	if cmd == CMD.SET_TARGET then
		arg = ReadPos()
	elseif cmd == CMD.UPLOAD or cmd == CMD.LOCK or cmd == CMD.LINK or cmd == CMD.LAUNCH or cmd == CMD.TV_AUTO or cmd == CMD.TV_PICK then
		arg = net.ReadEntity()
	end

	Result(ply, fn(ply, ent, arg))
end)
