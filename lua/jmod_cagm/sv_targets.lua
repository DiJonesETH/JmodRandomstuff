-- what can be tracked, who belongs to whom, decoys and radar warning
local CAGM = JMod.CAGM

---------------------------------------------------------------- platforms
-- top of the parent chain; a player in a seat counts as the vehicle
function CAGM.Root(ent)
	if not IsValid(ent) then return ent end

	if ent:IsPlayer() then
		local veh = ent:GetVehicle()
		if IsValid(veh) then ent = veh end
	end

	for _ = 1, 16 do
		local parent = ent:GetParent()
		if not IsValid(parent) then break end
		ent = parent
	end

	return ent
end

local PlatformCache = setmetatable({}, {__mode = "k"})

-- set of everything that is constrained to the root of an entity (props of a contraption, wheels, ...)
function CAGM.Platform(ent)
	local root = CAGM.Root(ent)
	if not IsValid(root) then return {} end
	local cached = PlatformCache[root]
	if cached and cached.time > CurTime() then return cached.set end
	local set = {[root] = true}

	for _, e in pairs(constraint.GetAllConstrainedEntities(root) or {}) do
		if IsValid(e) then set[e] = true end
	end

	PlatformCache[root] = {time = CurTime() + 1.5, set = set}

	return set
end

function CAGM.SamePlatform(a, b)
	if not (IsValid(a) and IsValid(b)) then return false end
	local ra, rb = CAGM.Root(a), CAGM.Root(b)

	return ra == rb or CAGM.Platform(ra)[rb] == true
end

---------------------------------------------------------------- classification
local function CallNumber(ent, name)
	if isfunction(ent[name]) then
		local ok, val = pcall(ent[name], ent)
		if ok and isnumber(val) then return val end
	end
end

local function IsWreck(ent)
	if ent.ExplodedAlready or ent.Destroyed or ent.IsWreck == true then return true end
	local hp = CallNumber(ent, "GetHP") or CallNumber(ent, "GetCurHealth") or CallNumber(ent, "GetHealth") or (ent.IsGlideVehicle and CallNumber(ent, "GetChassisHealth"))

	return hp ~= nil and hp <= 0
end

function CAGM.GetDriver(ent)
	if ent:IsPlayer() then return ent end

	if isfunction(ent.GetDriver) then
		local ok, drv = pcall(ent.GetDriver, ent)
		if ok and IsValid(drv) then return drv end
	end
end

-- "vehicle", "npc", "player" or nil
function CAGM.Classify(ent)
	if not IsValid(ent) or ent:IsWorld() then return end

	if ent:IsPlayer() then
		if not ent:Alive() or ent:InVehicle() or ent:GetObserverMode() ~= OBS_MODE_NONE then return end
		if ent:GetMoveType() == MOVETYPE_NOCLIP or bit.band(ent:GetFlags(), FL_NOTARGET) ~= 0 then return end

		return CAGM.CV.TargetPlayers:GetBool() and "player" or nil
	end

	if ent:IsNPC() or ent:IsNextBot() then
		if ent:Health() <= 0 or ent:GetNoDraw() then return end

		return "npc"
	end

	if CAGM.IsBigVehicle(ent) then
		if IsWreck(ent) then return end
		-- parts of a bigger vehicle are represented by the vehicle itself
		local root = CAGM.Root(ent)
		if root ~= ent and CAGM.IsBigVehicle(root) then return end

		return "vehicle"
	end

	-- an occupied seat stands for a player-built contraption
	if ent:IsVehicle() and IsValid(ent:GetDriver()) and not CAGM.IsBigVehicle(CAGM.Root(ent)) then return "vehicle" end
end

local Aircraft = {npc_helicopter = true, npc_combinegunship = true, npc_combinedropship = true}

-- what the HE rockets and the MANPAD are made for, in the air or not
function CAGM.IsAirPrey(ent)
	return IsValid(ent) and (CAGM.Classify(ent) == "vehicle" or Aircraft[ent:GetClass()] == true and ent:Health() > 0)
end

-- is this something the owner of the weapon would not want to hit
function CAGM.IsFriendly(owner, ent)
	if not (IsValid(owner) and owner:IsPlayer()) then return false end

	if ent:IsNPC() then
		if not ent.Disposition then return false end
		local d = ent:Disposition(owner)

		return d == D_LI
	end

	local who = CAGM.GetDriver(ent)
	if not (IsValid(who) and who:IsPlayer()) then return CAGM.SamePlatform(owner, ent) and owner:InVehicle() end
	if who == owner then return true end
	if owner.JModFriends and table.HasValue(owner.JModFriends, who) then return true end

	return engine.ActiveGamemode() ~= "sandbox" and owner:Team() ~= TEAM_UNASSIGNED and who:Team() == owner:Team()
end

local Candidates, NextScan = {}, 0

-- everything trackable on the map, rescanned at most twice a second for all seekers and radars together
function CAGM.GetCandidates()
	local now = CurTime()

	if now >= NextScan or NextScan > now + 1 then
		NextScan = now + .5
		Candidates = {}

		for _, ent in ents.Iterator() do
			local kind = CAGM.Classify(ent)
			if kind then Candidates[#Candidates + 1] = {ent = ent, kind = kind} end
		end
	end

	return Candidates
end

---------------------------------------------------------------- geometry helpers
function CAGM.TargetPos(ent)
	return ent:LocalToWorld(ent:OBBCenter())
end

function CAGM.TargetVel(ent)
	local root = CAGM.Root(ent)
	local phys = root:GetPhysicsObject()
	if IsValid(phys) and not (root:IsPlayer() or root:IsNPC() or root:IsNextBot()) then return phys:GetVelocity() end

	return root:GetVelocity()
end

-- the mask alone does not keep a trace from hitting props, vehicles and our own bomb
local function OnlyBrushes(ent)
	return string.StartWith(ent:GetClass(), "func_")
end

function CAGM.WorldTrace(from, to, mask)
	return util.TraceLine({start = from, endpos = to, mask = mask or MASK_SOLID_BRUSHONLY, filter = OnlyBrushes})
end

-- terrain and buildings block sensors; glass, fences, props and entities do not
function CAGM.HasLOS(from, to)
	local tr = CAGM.WorldTrace(from, to, MASK_OPAQUE)

	return not tr.Hit or tr.HitPos:DistToSqr(to) < 32 * 32
end

-- smoke clouds: [ent] = radius
CAGM.Smokes = CAGM.Smokes or {}

function CAGM.SmokeBlocks(from, to)
	local d = to - from
	local len = d:LengthSqr()

	for cloud, radius in pairs(CAGM.Smokes) do
		if not IsValid(cloud) then
			CAGM.Smokes[cloud] = nil
		else
			local c = cloud:GetPos()
			local t = len > 0 and math.Clamp((c - from):Dot(d) / len, 0, 1) or 0
			if (from + d * t):DistToSqr(c) < radius * radius then return true end
		end
	end

	return false
end

-- for TV and IR sensors
function CAGM.HasOptics(from, to)
	return CAGM.HasLOS(from, to) and not CAGM.SmokeBlocks(from, to)
end

-- is any part of the entity in sight: center, roof, sides. optics: smoke gets in the way
function CAGM.CanSeeEntity(from, ent, optics)
	local center = CAGM.TargetPos(ent)
	if optics and CAGM.SmokeBlocks(from, center) then return false end
	if CAGM.HasLOS(from, center) then return true end
	local mins, maxs = ent:WorldSpaceAABB()
	local half = (maxs - mins) * .4
	local mid = (mins + maxs) * .5

	for _, o in ipairs({Vector(0, 0, half.z), Vector(half.x, 0, half.z * .5), Vector(-half.x, 0, half.z * .5), Vector(0, half.y, half.z * .5), Vector(0, -half.y, half.z * .5)}) do
		if CAGM.HasLOS(from, mid + o) then return true end
	end

	return false
end

function CAGM.IsAirborne(ent)
	if ent:WaterLevel() > 0 then return false end
	if ent:IsPlayer() and ent:OnGround() then return false end
	local pos = CAGM.TargetPos(ent)
	local bottom = pos.z - ent:WorldSpaceAABB().z

	return not CAGM.WorldTrace(pos, pos - Vector(0, 0, math.max(bottom, 0) + CAGM.CV.AirborneHeight:GetFloat())).Hit
end

---------------------------------------------------------------- decoys
CAGM.Decoys = CAGM.Decoys or {} -- [ent] = "flare" | "chaff"

-- Every decoy gets one chance per missile. Returns the decoy that won, if any.
-- seekerPos/targetPos: geometry, kind: what this seeker can be fooled by, seen: table owned by the missile
function CAGM.RollDecoys(seekerPos, target, kind, seen, chance)
	local tpos = CAGM.TargetPos(target)
	local dir = (tpos - seekerPos):GetNormalized()

	for decoy, dkind in pairs(CAGM.Decoys) do
		if not IsValid(decoy) then
			CAGM.Decoys[decoy] = nil
		elseif dkind == kind and not seen[decoy] then
			local dpos = decoy:GetPos()

			if dpos:DistToSqr(tpos) < 1200 * 1200 and (dpos - seekerPos):GetNormalized():Dot(dir) > .9 then
				seen[decoy] = true
				if math.Rand(0, 1) < chance then return decoy end
			end
		end
	end
end

-- [ent] = true
CAGM.IRCMs = CAGM.IRCMs or {}

-- called four times a second by IR seekers that track something: did a jammer on it win this time
function CAGM.RollIRCM(target, chance)
	for ircm in pairs(CAGM.IRCMs) do
		if not IsValid(ircm) then
			CAGM.IRCMs[ircm] = nil
		elseif ircm:GetActive() and IsValid(ircm:GetParent()) and CAGM.SamePlatform(ircm, target) and math.Rand(0, 1) < chance then
			return true
		end
	end

	return false
end

---------------------------------------------------------------- radar warning
CAGM.RWRs = CAGM.RWRs or {} -- [ent] = true

function CAGM.NotifyThreat(target, level, source)
	if not (IsValid(target) and IsValid(source)) then return end

	for rwr in pairs(CAGM.RWRs) do
		if not IsValid(rwr) then
			CAGM.RWRs[rwr] = nil
		elseif CAGM.SamePlatform(rwr, target) then
			rwr:RegisterThreat(level, source)
		end
	end
end

-- launchers mounted on the same platform
function CAGM.GetLaunchers(ent, class)
	local out = {}

	for _, l in ipairs(ents.FindByClass(class or "ent_jack_gmod_ezcmlauncher")) do
		if IsValid(l:GetParent()) and CAGM.SamePlatform(l, ent) then out[#out + 1] = l end
	end

	return out
end

-- equipment of the vehicle the player sits in, otherwise everything mounted that the player owns
local function RemoteList(ply, class)
	local list = ply:InVehicle() and CAGM.GetLaunchers(ply, class) or {}

	if #list == 0 then
		for _, l in ipairs(ents.FindByClass(class)) do
			if IsValid(l:GetParent()) and JMod.GetEZowner(l) == ply then list[#list + 1] = l end
		end
	end

	return list
end

local function CanFire(ply)
	if not (IsValid(ply) and ply:Alive()) or (ply.CAGM_NextCM or 0) > CurTime() then return false end
	ply.CAGM_NextCM = CurTime() + .3

	return true
end

function CAGM.FireCountermeasures(ply, kind)
	if not CanFire(ply) then return 0 end
	local fired = 0

	for _, l in ipairs(RemoteList(ply, "ent_jack_gmod_ezcmlauncher")) do
		if kind ~= "chaff" and l:Dispense("flare") then fired = fired + 1 end
		if kind ~= "flare" and l:Dispense("chaff") then fired = fired + 1 end
	end

	return fired
end

function CAGM.FireSmoke(ply)
	if not CanFire(ply) then return 0 end
	local fired = 0
	for _, l in ipairs(RemoteList(ply, "ent_jack_gmod_ezirsmoke")) do fired = fired + l:Fire3() end

	return fired
end

local function Command(ply, _, args)
	CAGM.FireCountermeasures(ply, args and args[1])
end

concommand.Add("jmod_ez_flare", Command, nil, "Remotely fires your chaff/flare launchers. Optional argument: flare or chaff.")
concommand.Add("jmod_cagm_countermeasures", Command, nil, "Same as jmod_ez_flare.")
concommand.Add("jmod_ez_smoke", function(ply) CAGM.FireSmoke(ply) end, nil, "Remotely fires your IR smoke screens.")
