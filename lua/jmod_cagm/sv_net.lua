local CAGM = JMod.CAGM
local CMD = CAGM.CMD

for _, n in ipairs({"CAGM_Map", "CAGM_Radar", "CAGM_Contacts", "CAGM_Cmd", "CAGM_Result"}) do util.AddNetworkString(n) end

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
	net.WriteUInt(#list, 6)

	for _, c in ipairs(list) do
		local name = c.ent:IsPlayer() and c.ent:Nick() or (isstring(c.ent.PrintName) and c.ent.PrintName ~= "" and c.ent.PrintName) or c.ent:GetClass()
		net.WriteUInt(c.ent:EntIndex(), 13)
		net.WriteString(string.sub(name, 1, 40))
		net.WriteBool(c.friendly)
		WritePos(CAGM.TargetPos(c.ent))
		net.WriteFloat(CAGM.TargetVel(c.ent):Length())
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
	if not IsValid(mod) or mod:GetClass() ~= class then return false end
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
		if not ModuleOK(mod, ent, ply, "ent_jack_gmod_ezcagm_sarh") or mod.InFlight then return false end
		mod:SetRadar(ent)
		mod:EmitSound("snds_jack_gmod/tone_good.ogg", 65, 110)

		return true
	end,
	[CMD.LAUNCH] = function(ply, ent, mod)
		if not ModuleOK(mod, ent, ply, "ent_jack_gmod_ezcagm_sarh", true) or mod:GetRadar() ~= ent then return false end
		if not IsValid(ent:GetIlluminated()) then return false end

		return mod:FireMotor(ply)
	end,
	[CMD.POWER] = function(ply, ent)
		if ent:GetState() == 1 then ent:TurnOff() else ent:TurnOn(ply) end

		return true
	end
}

net.Receive("CAGM_Cmd", function(_, ply)
	local ent, cmd = net.ReadEntity(), net.ReadUInt(4)
	if not (IsValid(ply) and ply:Alive() and IsValid(ent)) then return end
	local class = ent:GetClass()
	local commands = class == "ent_jack_gmod_ezgnssterminal" and MapCommands or class == "ent_jack_gmod_ezsarhradar" and RadarCommands
	if not commands or ent:GetState() < 0 then return end
	if ent:GetPos():DistToSqr(ply:GetPos()) > CAGM.USE_RANGE ^ 2 then return end

	if cmd == CMD.VIEWING then
		if ent.Viewers then ent.Viewers[ply] = CurTime() + 3 end

		return
	end

	local fn = commands[cmd]
	if not fn or (ply.CAGM_NextCmd or 0) > CurTime() then return end
	ply.CAGM_NextCmd = CurTime() + .1
	if not JMod.ShouldAllowControl(ent, ply, true) then return Result(ply, false) end
	local arg

	if cmd == CMD.SET_TARGET then
		arg = ReadPos()
	elseif cmd == CMD.UPLOAD or cmd == CMD.LOCK or cmd == CMD.LINK or cmd == CMD.LAUNCH then
		arg = net.ReadEntity()
	end

	Result(ply, fn(ply, ent, arg))
end)
