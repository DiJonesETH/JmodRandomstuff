local CAGM = JMod.CAGM
local S, Order = {}, {}
local function Scenario(name, fn) S[name] = fn Order[#Order + 1] = name end
function ScenarioNames() return Order end
function RunScenario(name)
	math.randomseed(1)
	local ok, a, b = xpcall(S[name], function(e) return debug.traceback(e, 2) end)
	if not ok then return false, a end
	return a, b
end

local Boom
local function MakeBomb(class, pos, vel, ang)
	local b = ents.Create(class)
	b:SetPos(pos)
	if ang then b:SetAngles(ang) end
	b:Spawn()
	b._phys.mass = b.Mass
	b:SetState(1)
	b.Detonate = function(s) if not Boom then Boom = {pos = s:GetPos(), time = CurTime(), vel = s:GetVelocity()} s:Remove() end end
	-- JMod's PhysicsCollide in short: a hard hit sets an armed bomb off
	b.OnGroundHit = function(s, d) if s:GetState() == 1 and d.OurOldVelocity:Length() > s.DetSpeed then s:Detonate() end end
	b._phys.vel = vel or Vector()
	return b
end

local function MakeModule(kind, bomb)
	local m = ents.Create("ent_jack_gmod_ezcagm_" .. kind)
	m:SetPos(bomb:LocalToWorld(Vector(0, 0, 40)))
	m:Spawn()
	m:AttachToBomb(bomb)
	return m
end

local function AddMotor(m, class)
	local r = ents.Create(class)
	r._mins, r._maxs = Vector(-10, -10, -6), Vector(10, 10, 6)
	r:SetPos(m:GetPos())
	r:Spawn()
	assert(m:AttachMotor(r), "motor refused")
	return r
end

-- aligned with +X: nose of a JMod base bomb is +Y
local EAST = Angle(0, -90, 0)

local function MakeTarget(pos, vel, path, class)
	local t = ents.Create(class or "lvs_plane")
	t.LVS = class == nil
	t:SetPos(pos)
	t._vel = vel
	t._path = path or function(s, dt) s:SetPos(s:GetPos() + s._vel * dt) end
	return t
end

local function Run(seconds, each)
	Boom = nil
	local stop = CurTime() + seconds
	while CurTime() < stop and not Boom do
		StepWorld()
		if each then each() end
	end
	return Boom
end

Scenario("mount geometry", function()
	local worst = 0
	for class, info in pairs(CAGM.BombGeometry) do
		if baseclass.Get(class) then
			local b = MakeBomb(class, Vector(0, 0, 500), nil, Angle(20, 40, 60))
			local m = MakeModule("gnss", b)
			local nose = b:LocalToWorld(info.nose) - b:GetPos()
			local mf, mu = m:LocalToWorld(Vector(0, 1, 0)) - m:GetPos(), m:GetUp()
			assert(mf:Dot(nose) > .999, class .. ": module does not look along the nose")
			local side = b:LocalToWorld(m.Side) - b:GetPos()
			assert(mu:Dot(side) > .999, class .. ": module lies on its side")
			local n, c, r = CAGM.GetBombGeometry(b)
			local d = m:WorldSpaceCenter() - b:LocalToWorld(c)
			worst = math.max(worst, math.abs(d:Length() - r - 5 * m:GetVisScale()))
			local mot = AddMotor(m, "ent_jack_gmod_ezrocketmotor")
			assert(mot:GetUp():Dot(nose) > .999, class .. ": motor thrust is off axis")
			assert((mot:WorldSpaceCenter() - m:WorldSpaceCenter()):Dot(nose) < -24 * m:GetVisScale(), "motor is not behind the module")
			assert(mot.StuckTo == b)
			local rel = mot:WorldSpaceCenter() - m:WorldSpaceCenter()
			assert((rel - nose * rel:Dot(nose)):Length() < .01, class .. ": motor is not coaxial with the module")
		end
	end
	return worst < .01, "all bombs, offset error " .. math.Round(worst, 4)
end)

-- axis height of the visible body: height in the model file * draw scale + draw offset, both from JMod's ENT:Draw
Scenario("kit is centered on the visible bomb body", function()
	for class, z in pairs({ezbomb = 10.1 * .9 - 3, ezbigbomb = 10.1 * 1.5 - 15, ezsmallbomb = 6, ezhebomb = 7.8 * .8}) do
		local got = CAGM.BombGeometry["ent_jack_gmod_" .. class].center.z
		assert(math.abs(got - z) < .3, class .. ": axis at " .. got .. ", body at " .. z)
	end
	return true, "EZ Bomb, Big Bomb, Small Bomb, Thin-Skinned Bomb"
end)

Scenario("jmod_ez_flare fires own launchers remotely", function()
	local function Launcher(owner)
		local t = MakeTarget(Vector(0, 0, 3000), Vector())
		local l = ents.Create("ent_jack_gmod_ezcmlauncher")
		l:SetPos(t:GetPos()) l:Spawn() l:SetParent(t)
		l.EZowner = owner
		return l
	end
	local ply = ents.Create("player")
	ply.Alive, ply.InVehicle = function() return true end, function() return false end
	local mine, other = Launcher(ply), Launcher(NULL)
	World.time = 5
	assert(CAGM.FireCountermeasures(ply) == 2 and mine:GetFlares() == 29 and mine:GetChaff() == 29)
	World.time = 6
	assert(CAGM.FireCountermeasures(ply, "flare") == 1 and mine:GetFlares() == 28 and mine:GetChaff() == 29)
	return other:GetFlares() == 30, "only the owner's launcher fired"
end)

for _, c in ipairs({{"ezbomb", 0}, {"ezsmallbomb", 0}, {"ezbigbomb", 0}, {"ezmoab", 180}, {"ezthermobaricbomb", 90}}) do
	Scenario("GNSS drop, " .. c[1], function()
		local b = MakeBomb("ent_jack_gmod_" .. c[1], Vector(0, 0, 5000), Vector(1200, 0, 0), Angle(0, c[2] - 90, 0))
		local m = MakeModule("gnss", b)
		local target = Vector(9000, 2500, 0)
		m:Upload(target)
		local hit = Run(40)
		if not hit then return false, "no impact, bomb at " .. tostring(b:GetPos()) end
		local miss = hit.pos:Distance(target)
		return miss < 120, string.format("miss %.0f u, %.1f s, %.0f u/s", miss, hit.time, hit.vel:Length())
	end)
end

Scenario("GNSS without the kit misses", function()
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 5000), Vector(1200, 0, 0), EAST)
	local hit = Run(40)
	return hit.pos:Distance(Vector(9000, 2500, 0)) > 2500, "reference, ballistic impact at " .. tostring(hit.pos)
end)

Scenario("GNSS hover drop", function()
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 4000), Vector(), EAST)
	local m = MakeModule("gnss", b)
	m:Upload(Vector(-1500, 800, 0))
	local hit = Run(40)
	local miss = hit and hit.pos:Distance(Vector(-1500, 800, 0)) or 1e9
	return miss < 150, string.format("miss %.0f u", miss)
end)

Scenario("GNSS with motor, long range", function()
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 2500), Vector(900, 0, 0), EAST)
	local m = MakeModule("gnss", b)
	AddMotor(m, "ent_jack_gmod_ezrocketmotor")
	local target, top = Vector(26000, -3000, 0), 0
	m:Upload(target)
	local hit = Run(60, function() if IsValid(b) then top = math.max(top, b:GetVelocity():Length()) end end)
	local miss = hit and hit.pos:Distance(target) or 1e9
	return miss < 200 and top > 2000, string.format("miss %.0f u, top speed %.0f", miss, top)
end)

Scenario("GNSS motor launch from the ground", function()
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 20), Vector(), EAST)
	local m = MakeModule("gnss", b)
	AddMotor(m, "ent_jack_gmod_ezrocketmotor")
	local target, zmax = Vector(15000, 4000, 0), 0
	m:Upload(target)
	m:FireMotor(NULL)
	local hit = Run(60, function() if IsValid(b) then zmax = math.max(zmax, b:GetPos().z) end end)
	local miss = hit and hit.pos:Distance(target) or 1e9
	return miss < 200, string.format("miss %.0f u, apex %.0f, sky at %d", miss, zmax, World.sky)
end)

Scenario("module stays quiet on a rack", function()
	local plane = MakeTarget(Vector(0, 0, 4000), Vector(1500, 0, 0))
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 3950), Vector(1500, 0, 0), EAST)
	constraint.Weld(b, plane)
	local m = MakeModule("gnss", b)
	AddMotor(m, "ent_jack_gmod_ezrocketmotor")
	m:Upload(Vector(12000, 0, 0))
	Run(3, function() assert(not m.InFlight and m:GetMotor():GetState() < 2, "started on the rack") end)
	b:Drop(NULL)
	local hit = Run(40)
	local miss = hit and hit.pos:Distance(Vector(12000, 0, 0)) or 1e9
	return miss < 150, string.format("miss %.0f u after release", miss)
end)

Scenario("unarmed bomb falls unguided", function()
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 3000), Vector(800, 0, 0), EAST)
	b:SetState(0)
	local m = MakeModule("gnss", b)
	m:Upload(Vector(0, 5000, 0))
	Run(6)
	return math.abs(b:GetPos().y) < 1 and not m.InFlight, "no guidance"
end)

Scenario("module can be taken off and mounted again", function()
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 100), Vector(), EAST)
	b._static = true
	local m = MakeModule("gnss", b)
	m:Detach()
	assert(not IsValid(b.CAGM_Module) and not m:GetMounted())
	b:Remove()
	assert(IsValid(m), "detached module was removed with the bomb")
	local b2 = MakeBomb("ent_jack_gmod_ezbigbomb", Vector(0, 0, 100), Vector(), EAST)
	World.time = World.time + 5
	assert(m:TryAttach(b2), "refused")
	b2:Remove()
	return not IsValid(m), "mounted module goes with the bomb"
end)

Scenario("TV/IR hits a driving vehicle", function()
	local t = MakeTarget(Vector(7000, 600, 20), Vector(350, 250, 0))
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 3500), Vector(1200, 0, 0), EAST)
	MakeModule("tvir", b)
	local hit = Run(40)
	local miss = hit and hit.pos:Distance(CAGM.TargetPos(t)) or 1e9
	return miss < 200, string.format("miss %.0f u", miss)
end)

Scenario("TV/IR finds an NPC", function()
	local t = MakeTarget(Vector(5000, -500, 10), Vector(0, 0, 0), nil, "npc_test")
	t._IsNPC = true
	local b = MakeBomb("ent_jack_gmod_ezsmallbomb", Vector(0, 0, 3000), Vector(1000, 0, 0), EAST)
	MakeModule("tvir", b)
	local hit = Run(40)
	local miss = hit and hit.pos:Distance(CAGM.TargetPos(t)) or 1e9
	return miss < 200, string.format("miss %.0f u", miss)
end)

Scenario("TV/IR ignores the aircraft it was dropped from", function()
	local plane = MakeTarget(Vector(0, 0, 4000), Vector(1200, 0, 0))
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 3940), Vector(1200, 0, 0), EAST)
	constraint.Weld(b, plane)
	local m = MakeModule("tvir", b)
	Run(3)
	b:Drop(NULL)
	Run(4, function() assert(m.Prey ~= plane, "locked its carrier") end)
	return true, "carrier excluded"
end)

local function RadarShot(motor, target, fly, bombClass)
	local radar = ents.Create("ent_jack_gmod_ezsarhradar")
	radar:SetPos(Vector(0, 0, 18))
	radar:Spawn()
	radar:TurnOn(NULL)
	local b = MakeBomb(bombClass or "ent_jack_gmod_ezsmallbomb", Vector(200, 0, 20), Vector(), EAST)
	local m = MakeModule("sarh", b)
	AddMotor(m, motor)
	m:SetRadar(radar)
	Run(1.2)
	assert(#radar.Contacts > 0, "radar sees nothing")
	assert(radar:TryLock(target), "no lock")
	assert(m:FireMotor(NULL), "no launch")
	local top, best = 0, 1e9
	local t0 = CurTime()
	local hit = Run(fly or 15, function()
		if IsValid(b) then
			top = math.max(top, b:GetVelocity():Length())
			best = math.min(best, b:GetPos():Distance(CAGM.TargetPos(target)))
		end
	end)
	return hit, best, top, hit and hit.time - t0, radar, m
end

for _, motor in ipairs({"ent_jack_gmod_ezrocketmotor", "ent_jack_gmod_ezrocketmotor_he"}) do
	Scenario("SARH vs crossing aircraft, " .. motor:sub(15), function()
		local t = MakeTarget(Vector(7000, -5000, 4000), Vector(0, 1100, 0))
		local hit, best, top, time = RadarShot(motor, t)
		return hit ~= nil and best < 260, string.format("closest %.0f u, top speed %.0f, %s s", best, top, time and math.Round(time, 1) or "-")
	end)
end

Scenario("SARH vs weaving aircraft", function()
	local t = MakeTarget(Vector(9000, 0, 3500), Vector(-900, 0, 0), function(s, dt)
		s._t = (s._t or 0) + dt
		s._vel = Vector(-900, math.sin(s._t * 1.5) * 700, 0)
		s:SetPos(s:GetPos() + s._vel * dt)
	end)
	local hit, best = RadarShot("ent_jack_gmod_ezrocketmotor_he", t)
	return hit ~= nil and best < 260, string.format("closest %.0f u", best)
end)

Scenario("radar ignores what stands on the ground", function()
	MakeTarget(Vector(3000, 0, 15), Vector())
	local radar = ents.Create("ent_jack_gmod_ezsarhradar")
	radar:SetPos(Vector(0, 0, 18))
	radar:Spawn()
	radar:TurnOn(NULL)
	Run(1.5)
	return #radar.Contacts == 0, "0 contacts"
end)

Scenario("losing the lock loses the target", function()
	local t = MakeTarget(Vector(12000, -4000, 4000), Vector(0, 900, 0))
	local r = ents.Create("ent_jack_gmod_ezsarhradar")
	r:SetPos(Vector(0, 0, 18)) r:Spawn() r:TurnOn(NULL)
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(200, 0, 20), Vector(), EAST)
	local m = MakeModule("sarh", b)
	AddMotor(m, "ent_jack_gmod_ezrocketmotor")
	m:SetRadar(r)
	Run(1.2)
	assert(r:TryLock(t) and m:FireMotor(NULL))
	Run(1)
	assert(IsValid(m.Prey), "was not guiding")
	r:TurnOff()
	Run(.3)
	return m.Prey == nil or not IsValid(m.Prey), "missile is blind without illumination"
end)

Scenario("RWR reports and dispenses", function()
	local t = MakeTarget(Vector(9000, -3000, 4000), Vector(0, 900, 0))
	local rwr, l = ents.Create("ent_jack_gmod_ezrwr"), ents.Create("ent_jack_gmod_ezcmlauncher")
	for _, e in ipairs({rwr, l}) do e:SetPos(t:GetPos()) e:Spawn() e:SetParent(t) end
	local seen, before = {}, l:GetFlares()
	local radar = ents.Create("ent_jack_gmod_ezsarhradar")
	radar:SetPos(Vector(0, 0, 18)) radar:Spawn()
	Run(.5)
	assert(rwr:GetLevel() == 0, "false alarm")
	radar:TurnOn(NULL)
	Run(.8)
	seen[1] = rwr:GetLevel()
	assert(radar:TryLock(t))
	Run(.5)
	seen[2] = rwr:GetLevel()
	assert(l:GetFlares() == before, "dispensed without a launch")
	local b = MakeBomb("ent_jack_gmod_ezsmallbomb", Vector(200, 0, 20), Vector(), EAST)
	local m = MakeModule("sarh", b)
	AddMotor(m, "ent_jack_gmod_ezrocketmotor")
	m:SetRadar(radar)
	assert(m:FireMotor(NULL))
	Run(1.5)
	seen[3] = rwr:GetLevel()
	local decoys = #ents.FindByClass("ent_jack_gmod_ezcagm_decoy")
	return seen[1] == 1 and seen[2] == 2 and seen[3] == 3 and decoys >= 4, string.format("levels %d %d %d, %d decoys out, flares left %d", seen[1], seen[2], seen[3], decoys, l:GetFlares())
end)

Scenario("chaff and flares pull missiles away sometimes", function()
	local fooled, n = {chaff = 0, flare = 0}, 4000
	for kind, chance in pairs({chaff = .25, flare = .3}) do
		local t = MakeTarget(Vector(5000, 0, 3000), Vector())
		local d = ents.Create("ent_jack_gmod_ezcagm_decoy")
		d.DecoyKind = kind
		d:SetPos(Vector(5100, 100, 2950))
		d:Spawn()
		for _ = 1, n do if CAGM.RollDecoys(Vector(0, 0, 3000), t, kind, {}, chance) == d then fooled[kind] = fooled[kind] + 1 end end
		assert(not CAGM.RollDecoys(Vector(0, 0, 3000), t, kind == "chaff" and "flare" or "chaff", {}, 1), "wrong decoy type worked")
		d:Remove()
	end
	return math.abs(fooled.chaff / n - .25) < .03 and math.abs(fooled.flare / n - .3) < .03, string.format("chaff %.2f, flare %.2f", fooled.chaff / n, fooled.flare / n)
end)

Scenario("defended aircraft survives part of the attacks", function()
	local hits, shots = 0, 12
	for i = 1, shots do
		local t = MakeTarget(Vector(9000, -3000, 4000), Vector(0, 1000, 0))
		for _, c in ipairs({"ent_jack_gmod_ezrwr", "ent_jack_gmod_ezcmlauncher"}) do
			local e = ents.Create(c)
			e:SetPos(t:GetPos()) e:Spawn() e:SetParent(t)
		end
		local hit, best = RadarShot("ent_jack_gmod_ezrocketmotor", t, 12)
		if hit and best < 260 then hits = hits + 1 end
		for _, e in ents.Iterator() do e:Remove() end
	end
	return hits > 0 and hits < shots, hits .. " of " .. shots .. " missiles hit through chaff"
end)

Scenario("bomb bay remembers the module", function()
	local real = ents.Create("ent_jack_gmod_ezbombbay")
	real:SetPos(Vector(0, 0, 3000))
	real.Bombs, real.UpdateWireOutputs = {}, function() end
	real:PhysicsInit()
	real._static = true
	constraint.NoCollide = function() return NULL end
	local b = MakeBomb("ent_jack_gmod_ezsmallbomb", Vector(0, 0, 3000), Vector(), EAST)
	b._IsPlayerHolding = true
	b.EZbombBaySize = b.EZbombBaySize or 20
	local m = MakeModule("gnss", b)
	AddMotor(m, "ent_jack_gmod_ezrocketmotor")
	m:Upload(Vector(100, 200, 0))
	real:LoadBomb(b)
	real:LoadBomb(b)
	assert(#real.Bombs == 1, "loaded " .. #real.Bombs)
	Run(.5)
	assert(not IsValid(b) and not IsValid(m))
	real:BombRelease(1, true, NULL)
	local out = ents.FindByClass("ent_jack_gmod_ezsmallbomb")[1]
	assert(IsValid(out) and IsValid(out.CAGM_Module), "module is gone")
	assert(out.CAGM_Module:GetTarget() == Vector(100, 200, 0) and IsValid(out.CAGM_Module:GetMotor()), "settings are gone")
	return true, "module, motor and coordinates survive"
end)

Scenario("every item has a workbench recipe", function()
	local cfg = {Craftables = {}}
	hook.Run("JMod_PostLuaConfigLoad", cfg)
	local by, n = {}, 0
	for name, r in pairs(cfg.Craftables) do
		assert((r.craftingType == "workbench" or r.craftingType == "toolbox") and r.description and next(r.craftingReqs), name)
		assert(baseclass.Get(r.results), "no such entity " .. r.results)
		assert(baseclass.Get(r.results).PrintName == name, name .. " differs from the PrintName")
		by[r.results] = true
		n = n + 1
	end
	for _, c in ipairs({"ezcagm_gnss", "ezcagm_tvir", "ezcagm_sarh", "ezrocketmotor_he", "ezgnssterminal", "ezsarhradar", "ezrwr", "ezcmlauncher", "ezirsmoke", "ezircm", "ezherocket_sarh", "ezherocket_arh", "ezherocket_ir", "ezirterminal", "eztvterminal", "ezramjet", "ezpistonengine", "ezturbojet", "ezrocketlauncher", "ezrocketlauncher_v", "ezcagmlauncher", "ezphasedradar", "ezphasedterminal"}) do assert(by["ent_jack_gmod_" .. c], c) end
	assert(by.wep_jack_gmod_ezmanpad)
	return true, n .. " recipes"
end)

local function Terminal(class)
	local r = ents.Create("ent_jack_gmod_" .. class)
	r:SetPos(Vector(0, 0, 18)) r:Spawn()
	if r.TurnOn then r:TurnOn(NULL) end
	return r
end

local function Mounted(class, on)
	local e = ents.Create("ent_jack_gmod_" .. class)
	e:SetPos(on:GetPos()) e:Spawn() e:SetParent(on)
	return e
end

-- cutAfter: seconds after launch at which the terminal is switched off
local function RocketShot(kind, term, setup, cutAfter)
	local r = Terminal(term)
	local t = MakeTarget(Vector(5000, -1500, 2500), Vector(0, 350, 0))
	if setup then setup(t) end
	local k = ents.Create("ent_jack_gmod_ezherocket_" .. kind)
	k:SetPos(Vector(200, 0, 20)) k:SetAngles(EAST) k:Spawn() k._phys.mass = k.Mass
	k:SetRadar(r)
	Run(1.2)
	assert(not k:FireMotor(NULL), "launched without a lock")
	assert(r:TryLock(t), "no lock")
	k.Detonate = function(s) if not Boom then Boom = {pos = s:GetPos()} s:Remove() end end
	assert(k:FireMotor(NULL), "no launch")
	local best, t0 = 1e9, CurTime()
	World.blast = nil
	local hit = Run(12, function()
		if cutAfter and CurTime() - t0 > cutAfter then r:TurnOff() end
		if IsValid(k) then best = math.min(best, CAGM.HullDistance(t, k:GetPos())) end
	end)
	if hit then best = CAGM.HullDistance(t, hit.pos) assert(World.blast and World.blast.radius > best, "blast does not reach") end
	return hit ~= nil and best > 190 and best <= 263, string.format("%.0f u from the hull, %.1f s", best, CurTime() - t0)
end

Scenario("HE Rocket SARH hits an airborne vehicle", function() return RocketShot("sarh", "ezsarhradar") end)
Scenario("HE Rocket ARH hits an airborne vehicle", function() return RocketShot("arh", "ezsarhradar") end)
Scenario("HE Rocket IR hits an airborne vehicle", function() return RocketShot("ir", "ezirterminal") end)
Scenario("HE rockets fly ahead of the target", function()
	local r = Terminal("ezsarhradar")
	local t = MakeTarget(Vector(9000, -3000, 3000), Vector(0, 1200, 0))
	local k = ents.Create("ent_jack_gmod_ezherocket_arh")
	k:SetPos(Vector(200, 0, 20)) k:SetAngles(EAST) k:Spawn() k._phys.mass = k.Mass
	k:SetRadar(r)
	Run(1.2)
	assert(r:TryLock(t) and k:FireMotor(NULL))
	k.Detonate = function(s) Boom = {pos = s:GetPos()} s:Remove() end
	Run(1.5)
	local pos, vel, at = k:GetPos(), k:GetVelocity():GetNormalized(), CAGM.TargetPos(t)
	-- how far along the target's course the rocket is pointing once it is as far out as the target
	local ahead = (pos + vel * ((at.x - pos.x) / vel.x)).y - at.y
	assert(ahead > 1000, "points " .. ahead .. " u ahead")
	return Run(10) ~= nil, string.format("points %.0f u ahead of it", ahead)
end)

Scenario("HE rocket motor burns for 8 seconds", function()
	local k = ents.Create("ent_jack_gmod_ezherocket_ir")
	k:SetPos(Vector(0, 0, 3000)) k:SetAngles(EAST) k:Spawn() k._phys.mass = k.Mass
	k:SetState(1) k:Launch()
	k.Detonate = function(s) s:Remove() end
	World.gravity = Vector()
	local t0, out = CurTime()
	Run(12, function() if not out and k.FuelLeft <= 0 then out = CurTime() - t0 end end)
	return out and math.abs(out - 8) < .1, string.format("%.2f s", out or -1)
end)

Scenario("ARH goes on without the lock, SARH does not", function()
	local a, am = RocketShot("arh", "ezsarhradar", nil, .5)
	for _, e in ents.Iterator() do e:Remove() end
	local s, sm = RocketShot("sarh", "ezsarhradar", nil, .5)
	return a and not s, "ARH " .. am .. ", SARH " .. sm
end)

Scenario("IR terminal does not alert the RWR", function()
	local t = MakeTarget(Vector(5000, 0, 2500), Vector())
	local rwr, r = Mounted("ezrwr", t), Terminal("ezirterminal")
	Run(1.2)
	assert(r:TryLock(t))
	Run(1)
	return rwr:GetLevel() == 0, "quiet"
end)

Scenario("smoke screen: three charges, blocks TV/IR and lets radar through", function()
	local t = MakeTarget(Vector(5000, 0, 60), Vector())
	local s = Mounted("ezirsmoke", t)
	local from = Vector(0, 0, 1500)
	assert(CAGM.HasOptics(from, CAGM.TargetPos(t)))
	assert(s:Fire3() == 3 and s:GetCharges() == 0 and s:Fire3() == 0)
	Run(2.5)
	local clouds = 0
	for _ in pairs(CAGM.Smokes) do clouds = clouds + 1 end
	assert(clouds == 3, clouds .. " clouds")
	assert(not CAGM.HasOptics(from, CAGM.TargetPos(t)), "seeker still sees the target")
	assert(CAGM.HasLOS(from, CAGM.TargetPos(t)))
	assert(s:TryLoadResource(JMod.EZ_RESOURCE_TYPES.CHEMICALS, 100) == 15 and s:GetCharges() == 3, "reload")
	Run(15)
	return CAGM.HasOptics(from, CAGM.TargetPos(t)) and next(CAGM.Smokes) == nil, "3 clouds, gone after 14 s, reloaded"
end)

Scenario("smoke screen makes TV/IR lose the target", function()
	local t = MakeTarget(Vector(6000, 0, 20), Vector())
	local s = Mounted("ezirsmoke", t)
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 3500), Vector(1200, 0, 0), EAST)
	local m = MakeModule("tvir", b)
	Run(1.5)
	assert(m.Prey == t, "was not tracking")
	s:Fire3()
	Run(2.6)
	return m.Prey ~= t, "lock is gone"
end)

Scenario("IRCM breaks IR locks and only those", function()
	local t = MakeTarget(Vector(5000, 0, 2500), Vector())
	assert(not CAGM.RollIRCM(t, 1), "jammed without a jammer")
	local j, n = Mounted("ezircm", t), 0
	for _ = 1, 4000 do if CAGM.RollIRCM(t, .16) then n = n + 1 end end
	j:OnUsed(NULL)
	assert(not CAGM.RollIRCM(t, 1), "works while switched off")
	assert(baseclass.Get("ent_jack_gmod_ezherocket_sarh").IRCMChance == 0)
	return math.abs(n / 4000 - .16) < .03, string.format("%.2f per roll", n / 4000)
end)

Scenario("TV operator changes the target in flight", function()
	local a = MakeTarget(Vector(7000, 0, 20), Vector())
	local b2 = MakeTarget(Vector(6500, 1800, 20), Vector())
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 3500), Vector(1200, 0, 0), EAST)
	local m = MakeModule("tvir", b)
	Run(1)
	local from = m:GetSeekerPos()
	local ent = CAGM.PickTarget(m, from, (CAGM.TargetPos(b2) - from):GetNormalized())
	assert(ent == b2, "click missed the vehicle")
	m:SetOperatorTarget(ent)
	Run(.5)
	assert(m.Prey == b2)
	-- then a place on the ground
	local want = Vector(5500, -900, 0)
	from = m:GetSeekerPos()
	local none, pos = CAGM.PickTarget(m, from, (want - from):GetNormalized())
	assert(not none and pos:Distance(want) < 5)
	m:SetOperatorTarget(nil, pos)
	local hit = Run(30)
	return hit and hit.pos:Distance(want) < 150, string.format("vehicle picked, then ground point hit with %.0f u", hit and hit.pos:Distance(want) or -1)
end)

Scenario("rocket launched through JMod's own command", function()
	local r = Terminal("ezsarhradar")
	local t = MakeTarget(Vector(5000, -1500, 2500), Vector(0, 350, 0))
	Run(1.2)
	assert(r:TryLock(t))
	-- not linked, armed by hand, Launch() called directly; the second one only had its state changed
	for i = 1, 2 do
		local k = ents.Create("ent_jack_gmod_ezherocket_sarh")
		k:SetPos(Vector(200, i * 50, 20)) k:SetAngles(EAST) k:Spawn() k._phys.mass = k.Mass
		k:SetState(1)
		if i == 1 then k:Launch() else k:SetState(2) end
		k.Detonate = function(s) s:Remove() end
		Run(.5)
		assert(k.LaunchTime and k:GetRadar() == r and k:GetVelocity():Length() > 500, "is not flying")
	end
	return true, "flies, finds the radar by itself"
end)

Scenario("gliding costs height", function()
	-- the target is far out of reach, the module has to come down on the way
	local out = {}
	for _, h in ipairs({2000, 4000, 8000}) do
		for _, k in ipairs({"gnss", "tvir"}) do
			local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, h), Vector(1000, 0, 0), EAST)
			local m = MakeModule(k, b)
			if k == "gnss" then m:Upload(Vector(200000, 0, 0)) end
			local t0, top = CurTime(), h
			while IsValid(b) and b:GetPos().z > 5 and CurTime() - t0 < 400 do StepWorld() if IsValid(b) then top = math.max(top, b:GetPos().z) end Boom = nil end
			local time, x = CurTime() - t0, IsValid(b) and b:GetPos().x or 0
			assert(time < 120, k .. " hangs in the air")
			assert(top < h + 700, k .. " climbed to " .. top)
			assert(x / (h + 1000 * 1000 / 1200) < 7.5, "glides too well: " .. x)
			out[#out + 1] = string.format("%s %d: %d u in %d s", k, h, x, time)
			if IsValid(b) then b:Remove() end
		end
	end
	return true, table.concat(out, "; ")
end)

local function MakeRamjet(bomb, fuel, class)
	local r = ents.Create("ent_jack_gmod_" .. (class or "ezramjet"))
	r:SetPos(bomb:LocalToWorld(Vector(0, 0, 40)))
	r:Spawn()
	r:SetFuel(fuel or 100)
	assert(r:TryAttach(bomb), "ramjet refused")
	return r
end

Scenario("ramjet lights up in the air and holds its speed", function()
	local out = {}
	for class, yaw in pairs({ezbomb = -90, ezsmallbomb = -90, ezbigbomb = -90, ezmoab = 90, ezthermobaricbomb = 0}) do
		World.sky = 90000
		local b = MakeBomb("ent_jack_gmod_" .. class, Vector(0, 0, 60000), Vector(900, 0, 0), Angle(0, yaw, 0))
		local r = MakeRamjet(b)
		local t0, lo, hi, lit = CurTime(), 1e9, 0
		Run(19, function()
			if r:GetState() == 1 then lit = lit or CurTime() - t0 end
			if CurTime() - t0 > 3 then
				local v = b:GetVelocity():Length()
				lo, hi = math.min(lo, v), math.max(hi, v)
			end
		end)
		assert(lit and lit >= .5 and lit < .8, class .. ": ignition at " .. tostring(lit))
		assert(lo > 2150 and hi < 2250, class .. ": speed " .. lo .. ".." .. hi)
		Run(3)
		assert(r:GetState() == 0 and r:GetFuel() == 0, class .. ": still burning")
		out[#out + 1] = string.format("%s %.0f..%.0f", class, lo, hi)
		b:Remove()
		assert(not IsValid(r), "ramjet outlived its bomb")
	end
	return true, table.concat(out, ", ")
end)

Scenario("ramjet stays off when it should", function()
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 5000), Vector(900, 0, 0), EAST)
	local r = MakeRamjet(b)
	local plane = MakeTarget(Vector(0, 0, 5000), Vector(900, 0, 0))
	constraint.Weld(b, plane)
	Run(2)
	assert(r:GetState() == 0 and r:GetFuel() == 100, "burns on the rack")
	b:SetState(0)
	constraint.RemoveAll(b)
	Run(1)
	assert(r:GetState() == 0, "burns on an unarmed bomb")
	b:SetState(1) r:SetFuel(0)
	Run(1)
	assert(r:GetState() == 0, "burns without fuel")
	local g = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 20), Vector(), EAST)
	g._static = true
	local rg = MakeRamjet(g)
	Run(2)
	assert(rg:GetState() == 0, "burns on the ground")
	return true, "rack, unarmed, empty tank, ground"
end)

Scenario("ramjet takes fuel from an EZ Fuel Can", function()
	local function Can(pos, amount, typ)
		local c = ents.Create("ent_jack_gmod_ezfuel")
		c.IsJackyEZresource, c.EZsupplies, c._IsPlayerHolding, c.res = true, typ or JMod.EZ_RESOURCE_TYPES.FUEL, true, amount
		c.GetResource = function(s) return s.res end
		c.SetEZsupplies = function(s, _, n) s.res = n end
		c:SetPos(pos)
		return c
	end
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 20), Vector(), EAST)
	b._static = true
	local r = MakeRamjet(b, 30)
	local water = Can(r:GetPos(), 100, "water")
	Run(1)
	assert(r:GetFuel() == 30 and water.res == 100, "took something else")
	local can = Can(r:GetPos(), 100)
	Run(1)
	assert(r:GetFuel() == 100 and can.res == 30, "tank " .. r:GetFuel() .. ", can " .. can.res)
	r:SetFuel(0)
	Run(1)
	assert(r:GetFuel() == 30 and not IsValid(can), "empty can is still there")
	return true, "partial and full transfer"
end)

Scenario("ramjet and CAGM share a bomb", function()
	for i = 1, 2 do
		local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 500), Vector(), EAST)
		local r, m
		if i == 1 then r = MakeRamjet(b) m = MakeModule("gnss", b) else m = MakeModule("gnss", b) r = MakeRamjet(b) end
		assert(r.Side:Dot(m.Side) < -.99, "they overlap")
		b:Remove()
	end
	local target, res = Vector(30000, 4000, 0), {}
	for i = 1, 2 do
		local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 4000), Vector(1000, 0, 0), EAST)
		local m = MakeModule("gnss", b)
		if i == 2 then MakeRamjet(b) end
		m:Upload(target)
		local t0, last = CurTime(), 0
		-- the ground of the mock engine eats speed before the bomb goes off, so take it from the step before
		local hit = Run(90, function() if not Boom then last = b:GetVelocity():Length() end end)
		res[i] = {miss = hit and hit.pos:Distance(target) or 1e9, time = CurTime() - t0, spd = last}
	end
	assert(res[2].miss < 150 and res[2].spd > 2000, "miss " .. res[2].miss .. " at " .. res[2].spd)
	return res[2].time < res[1].time, string.format("miss %.0f u, %.0f s instead of %.0f s", res[2].miss, res[2].time, res[1].time)
end)

Scenario("bomb bay and duplicator remember the ramjet", function()
	local bay = ents.Create("ent_jack_gmod_ezbombbay")
	bay:SetPos(Vector(0, 0, 3000))
	bay.Bombs, bay.UpdateWireOutputs, bay._static = {}, function() end, true
	bay:PhysicsInit()
	constraint.NoCollide = function() return NULL end
	local b = MakeBomb("ent_jack_gmod_ezsmallbomb", Vector(0, 0, 3000), Vector(), EAST)
	b._IsPlayerHolding, b.EZbombBaySize = true, b.EZbombBaySize or 20
	MakeRamjet(b, 55)
	bay:LoadBomb(b)
	Run(.5)
	bay:BombRelease(1, true, NULL)
	local out = ents.FindByClass("ent_jack_gmod_ezsmallbomb")[1]
	local r = CAGM.GetEngine(out)
	assert(r and r:GetFuel() == 55 and not CAGM.GetModule(out), "bay lost it")

	r:PreEntityCopy()
	local b2 = MakeBomb("ent_jack_gmod_ezsmallbomb", Vector(500, 0, 3000), Vector(), EAST)
	b2.CAGM_Engine = r -- what the duplicator leaves behind
	local r2 = ents.Create("ent_jack_gmod_ezramjet")
	r2:Spawn()
	r2.CAGM_Dupe, r2.Bomb = r.CAGM_Dupe, out
	r2:PostEntityPaste(NULL, r2, {[out:EntIndex()] = b2})
	return CAGM.GetEngine(b2) == r2 and CAGM.GetEngine(out) == r, "fuel level and side survive"
end)

Scenario("ramjet can be taken off", function()
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 5000), Vector(900, 0, 0), EAST)
	local r = MakeRamjet(b)
	Run(1)
	assert(r:GetState() == 1)
	r:Detach()
	assert(r:GetState() == 0 and not CAGM.GetEngine(b) and not r:GetMounted())
	b:Remove()
	assert(IsValid(r), "went away with the bomb")
	return true, "engine stops, bomb is free"
end)

Scenario("sensors are not blocked by the target, props or the own bomb", function()
	local r = Terminal("ezirterminal")
	local plane = MakeTarget(Vector(4000, 0, 2500), Vector())
	local prop = MakeTarget(Vector(2000, 0, 1270), Vector(), nil, "prop_physics")
	World.solids = {plane, prop, r}
	Run(1.2)
	assert(CAGM.IsAirborne(plane), "the plane stands on itself")
	assert(r:TryLock(plane), "not seen")
	plane:Remove()
	local car = MakeTarget(Vector(5000, 0, 20), Vector(0, 300, 0))
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 3500), Vector(1200, 0, 0), EAST)
	local m = MakeModule("tvir", b)
	World.solids = {b, m, car}
	Run(1.5)
	assert(m.Prey == car and m:GetTargetEnt() == car, "seeker does not see the car")
	return true, "IR terminal and TV/IR seeker"
end)

Scenario("TV seeker follows a picked entity before and after the drop", function()
	local out = {}
	for _, class in ipairs({"prop_physics", "simfphys"}) do
		local t = MakeTarget(Vector(4000, -500, 20), Vector(0, 300, 0), nil, class)
		if class == "simfphys" then t.IsSimfphyscar = true end
		local plane = MakeTarget(Vector(0, 0, 3000), Vector(0, 0, 0))
		local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 0, 3000), Vector(), EAST)
		local m = MakeModule("tvir", b)
		constraint.Weld(b, plane)
		World.solids = {t, b, m}
		Run(.5)
		local from = m:GetSeekerPos()
		local ent, pos = CAGM.PickTarget(m, from, (CAGM.TargetPos(t) - from):GetNormalized())
		assert(ent == t and not pos, class .. ": click missed")
		m:SetOperatorTarget(ent)
		Run(2)
		assert(m:GetHasTarget() and m:GetTarget():Distance(CAGM.TargetPos(t)) < 60, class .. ": not followed on the rack")
		constraint.RemoveAll(b)
		b._phys.vel = Vector(900, 0, 0)
		local miss
		assert(Run(30, function() if IsValid(b) then miss = CAGM.HullDistance(t, b:GetPos()) end end), "no impact")
		assert(miss < 150, class .. ": miss " .. miss)
		out[#out + 1] = string.format("%s: %.0f u", class, miss)
		t:Remove() plane:Remove()
	end
	return true, table.concat(out, ", ")
end)

Scenario("terminal ranges and metric units", function()
	assert(math.abs(CAGM.Meters(262.467) - 5) < .01 and math.abs(CAGM.Kmh(CAGM.UNITS_PER_METER * 10) - 36) < .01)
	World.sky = 90000
	local out = {}
	for class, range in pairs({ezirterminal = 629, ezsarhradar = 1181}) do
		local r = Terminal(class)
		assert(math.abs(CAGM.Meters(r:GetRange()) - range) < 1, class .. ": " .. CAGM.Meters(r:GetRange()))
		local near = MakeTarget(Vector((range - 10) * CAGM.UNITS_PER_METER, 0, 2500), Vector())
		local far = MakeTarget(Vector((range + 10) * CAGM.UNITS_PER_METER, 0, 2500), Vector())
		Run(1.2)
		assert(r:TryLock(near) and not r:TryLock(far), class .. ": wrong range")
		near:Remove() far:Remove() r:Remove()
		out[#out + 1] = class .. " " .. range .. " m"
	end
	return true, table.concat(out, ", ")
end)

Scenario("engines suit bombs of different size", function()
	local out = {}
	local function Power(engine, bomb)
		local b = MakeBomb("ent_jack_gmod_" .. bomb, Vector(0, 0, 500), Vector(), EAST)
		local e = MakeRamjet(b, 0, engine)
		local p = e:GetEfficiency()
		b:Remove()
		return p
	end
	for engine, list in pairs({ezpistonengine = {ezsmallbomb = 1, ezhebomb = 1, ezthermobaricbomb = 1, ezbomb = .3, ezbigbomb = .04}, ezturbojet = {ezsmallbomb = 1, ezbomb = 1, eznuke = 1, ezbigbomb = .3, ezmoab = .04}, ezramjet = {ezbigbomb = 1, ezmoab = 1}}) do
		for bomb, want in pairs(list) do
			local got = Power(engine, bomb)
			assert(math.abs(got - want) < .01, engine .. " on " .. bomb .. ": " .. got)
		end
	end
	return true, "piston below EZ Bomb, turbojet up to EZ Bomb, ramjet everything"
end)

Scenario("engines carry a gliding bomb to a far target", function()
	local out = {}
	-- bomb, engine, does it arrive
	for _, c in ipairs({{"ezsmallbomb", nil, false}, {"ezsmallbomb", "ezpistonengine", true}, {"ezbigbomb", "ezpistonengine", false}, {"ezbomb", "ezturbojet", true}, {"ezmoab", "ezturbojet", false}}) do
		local yaw = c[1] == "ezmoab" and 90 or -90
		local b = MakeBomb("ent_jack_gmod_" .. c[1], Vector(0, 0, 2500), Vector(900, 0, 0), Angle(0, yaw, 0))
		local m = MakeModule("gnss", b)
		local e = c[2] and MakeRamjet(b, 100, c[2])
		local target, top, last = Vector(38000, 0, 0), 0, 0
		m:Upload(target)
		local t0 = CurTime()
		-- a bomb that lands too slowly to go off lies still
		Run(150, function() if IsValid(b) and not Boom then last = b:GetPos() top = math.max(top, CurTime() - t0 > 5 and b:GetVelocity():Length() or 0) end end)
		local miss = last:Distance(target)
		assert((miss < 200) == c[3], c[1] .. " with " .. tostring(c[2]) .. ": miss " .. miss)
		out[#out + 1] = string.format("%s+%s: x %.0f, %.0f u/s", c[1], c[2] or "nothing", last.x, top)
		if IsValid(b) then b:Remove() end
	end
	return true, table.concat(out, "; ")
end)

local function LoadedLauncher(class, kinds)
	local l = ents.Create("ent_jack_gmod_" .. class)
	l:SetPos(Vector(100, 0, class == "ezrocketlauncher" and 18 or 56)) l:SetAngles(Angle(0, 30, 0))
	if class == "ezrocketlauncher" then l._mins, l._maxs = Vector(-18, -18, -18), Vector(18, 18, 18) end
	l:Spawn() l._static = true
	local rockets = {}
	for i, k in ipairs(kinds) do
		local r = ents.Create("ent_jack_gmod_ezherocket" .. k)
		r:SetPos(l:GetPos()) r:Spawn() r._phys.mass = r.Mass
		l.NextLoad = 0
		assert(l:LoadRocket(r) == (i <= 4), "rocket " .. i)
		rockets[i] = r
	end
	return l, rockets
end

for _, class in ipairs({"ezrocketlauncher", "ezrocketlauncher_v"}) do
	Scenario(class .. " fires four rockets from the terminal", function()
		local radar = Terminal("ezsarhradar")
		local l, rockets = LoadedLauncher(class, {"_sarh", "_arh", "_sarh", "_arh", "_sarh"})
		assert(l:GetRockets() == 4)
		local up = rockets[1]:GetNoseDir()
		assert((class == "ezrocketlauncher_v") == (up.z > .99), "nose points to " .. tostring(up))
		Run(1.2)
		assert(not l:LaunchStatus() == false and not select(2, l:LaunchStatus()) and not l:FireMotor(NULL), "fired without a terminal")
		l:SetRadar(radar)
		local hits = {}
		for i = 1, 4 do
			-- all around the launcher
			local a = math.rad(100 * i)
			local t = MakeTarget(Vector(math.cos(a) * 6000, math.sin(a) * 6000, 3000), Vector(-math.sin(a) * 300, math.cos(a) * 300, 0))
			Run(.7)
			assert(radar:TryLock(t))
			local waited = CurTime()
			while not select(2, l:LaunchStatus()) and CurTime() - waited < 5 do StepWorld() end
			assert(CurTime() - waited < 3, "did not turn to the target: " .. l:LaunchStatus())
			if l.Head then
				local dir = (CAGM.TargetPos(t) - l.Head:GetPos()):GetNormalized()
				assert(l.Head:GetForward():Dot(dir) > .97, "looks elsewhere")
			end
			local k = l:NextRocket()
			if l.Head then assert(k:GetNoseDir():Dot(l.Head:GetForward()) > .999, "rocket did not turn with the head") end
			k.Detonate = function(s) if not Boom then Boom = {pos = s:GetPos()} end s:Remove() end
			assert(l:FireMotor(NULL) and l:GetRockets() == 4 - i, "no launch")
			assert(not IsValid(k:GetParent()) and k:GetState() == 2 and k.CAGM_Stock == nil)
			local hit = Run(12)
			local d = hit and CAGM.HullDistance(t, hit.pos) or 1e9
			assert(d <= 263, "rocket " .. i .. " missed by " .. d)
			hits[i] = math.floor(d)
			t:Remove()
		end
		Run(.2)
		assert(not l:FireMotor(NULL) and l:LaunchStatus() == "cagm norockets")
		return true, table.concat(hits, ", ") .. " u from the hull"
	end)
end

Scenario("rocket launcher: wrong rockets, unloading, JMod commands", function()
	local ir = Terminal("ezirterminal")
	local l, r = LoadedLauncher("ezrocketlauncher", {"_sarh", "_ir", ""})
	l:SetRadar(ir)
	local t = MakeTarget(Vector(6000, 0, 2500), Vector())
	Run(1.2)
	assert(ir:TryLock(t))
	Run(3)
	assert(l:NextRocket() == r[2], "takes a rocket that this terminal can not guide")
	assert(l:Unload(NULL) == r[3] and l:GetRockets() == 2 and not IsValid(r[3]:GetParent()))
	-- fired by wire or fire: leaves the rail properly
	r[1]:SetState(1) r[1]:Launch()
	assert(l:GetRockets() == 1 and r[1]:GetState() == 2 and not IsValid(r[1]:GetParent()), "still on the rail")
	r[2]:Remove()
	Run(.2)
	assert(l:GetRockets() == 0, "counts a destroyed rocket")
	local v = ents.Create("ent_jack_gmod_ezrocketlauncher_v")
	v:Spawn()
	v.RocketClasses = {ent_jack_gmod_ezherocket = false, ent_jack_gmod_ezherocket_ir = true}
	local plain = ents.Create("ent_jack_gmod_ezherocket") plain:Spawn()
	assert(not v:LoadRocket(plain), "vertical launcher took an unguided rocket")
	return true, "ok"
end)

Scenario("launcher takes every rocket that is held next to its rails", function()
	for _, class in ipairs({"ezrocketlauncher", "ezrocketlauncher_v"}) do
		for _, kind in ipairs({"_sarh", "_arh", "_ir", ""}) do
			local l = LoadedLauncher(class, {})
			local r = ents.Create("ent_jack_gmod_ezherocket" .. kind)
			r:Spawn() r._static = true r._IsPlayerHolding = true
			r:SetPos(Vector(600, 0, 100))
			Run(.5)
			assert(l:GetRockets() == 0, "loaded from afar")
			r:SetPos(l:GetPos() + Vector(10, 30, 50))
			Run(.5)
			local takes = class == "ezrocketlauncher" or kind ~= ""
			assert((l:GetRockets() == 1) == takes, class .. " and rocket " .. kind)
			if takes then
				-- a rocket that was taken off stays in the hands until it is carried away
				l:Unload(NULL) r:SetPos(l:GetPos() + Vector(10, 30, 50))
				Run(3)
				assert(l:GetRockets() == 0, "went back by itself")
				r:SetPos(l:GetPos() + Vector(0, 110, 50)) Run(.5)
				r:SetPos(l:GetPos() + Vector(10, 30, 50)) Run(.5)
				assert(l:GetRockets() == 1, "can not be loaded again")
			end
			r:Remove() l:Remove()
		end
	end
	return true, "SARH, ARH, IR on both, unguided on the normal one"
end)

local function Ramp(yaw)
	local l = ents.Create("ent_jack_gmod_ezcagmlauncher")
	l:SetPos(Vector(0, 0, 22)) l:SetAngles(Angle(0, yaw or 0, 0)) l:Spawn() l._static = true
	return l
end

Scenario("CAGM ramp holds every bomb", function()
	for class, info in pairs(CAGM.BombGeometry) do
		if baseclass.Get(class) then
			for _, engine in ipairs({false, true}) do
				local l = Ramp(35)
				local b = MakeBomb(class, Vector(0, 300, 100), nil, Angle(20, 40, 60))
				assert(not l:LoadBomb(b), "took a bomb without a module")
				local m = MakeModule("gnss", b)
				local e = engine and MakeRamjet(b, 100, "ezramjet")
				b._IsPlayerHolding = true
				assert(l:LoadBomb(b), class .. " refused")
				b._IsPlayerHolding = false
				local nose = b:LocalToWorld(info.nose) - b:GetPos()
				local p = math.rad(20)
				local fwd = l:LocalToWorld(Vector(math.cos(p), 0, math.sin(p))) - l:GetPos()
				local up = l:LocalToWorld(Vector(-math.sin(p), 0, math.cos(p))) - l:GetPos()
				assert(nose:Dot(fwd) > .999, class .. " points elsewhere")
				-- nothing may be squeezed between bomb and rail
				assert(m:GetUp():Dot(up) > -.01 and (not e or e:GetUp():Dot(up) > -.01), class .. " lies on its module or engine")
				Run(1)
				assert(not m.InFlight and (not e or e:GetState() == 0), "started on the ramp")
				b:Remove() l:Remove()
			end
		end
	end
	return true, "nose along the rail, module and engine free"
end)

Scenario("CAGM ramp: button launches and starts the engine", function()
	local out = {}
	for _, c in ipairs({{"ezbomb", "ezramjet", 30000}, {"ezbomb", "ezturbojet", 30000}, {"ezsmallbomb", "ezpistonengine", 30000}, {"ezbomb", "motor", 15000}, {"ezmoab", "ezramjet", 30000}, {"ezbomb", "none", 1500}}) do
		local l = Ramp()
		local b = MakeBomb("ent_jack_gmod_" .. c[1], Vector(0, 300, 100), nil, EAST)
		local m = MakeModule("gnss", b)
		local e = c[2]:find("^ez") and MakeRamjet(b, 100, c[2])
		local motor = c[2] == "motor" and AddMotor(m, "ent_jack_gmod_ezrocketmotor")
		assert(l:LoadBomb(b))
		local target = Vector(c[3], c[3] / 6, 0)
		assert(m:Upload(target))
		local ply = ents.Create("player")
		ply._IsPlayer = true
		local button = l:LocalToWorld(l.ButtonPos)
		ply.GetShootPos = function() return button + Vector(0, 60, 30) end
		ply.GetAimVector = function() return Vector(1, 0, 0) end
		l:Use(ply)
		assert(l:GetBomb() == b, "launched without the button")
		ply.GetAimVector = function(s) return (button - s:GetShootPos()):GetNormalized() end
		l:Use(ply)
		assert(not IsValid(l:GetBomb()) and not IsValid(b:GetParent()) and b:GetState() == 1 and m.InFlight, "no launch")
		assert(not e or e:GetState() == 1, "engine is off")
		assert(not motor or motor:GetState() == 2, "motor is off")
		local t0, last, top = CurTime(), Vector(), 0
		Run(150, function() if IsValid(b) and not Boom then last = b:GetPos() top = math.max(top, last.z) end end)
		local miss = last:Distance(target)
		out[#out + 1] = string.format("%s %s: miss %.0f, top %.0f, %.0f s", c[1], c[2], miss, top, CurTime() - t0)
		if c[2] ~= "none" then assert(miss < 200, out[#out]) else assert(last.x > 800, out[#out]) end
		if IsValid(b) then b:Remove() end
		l:Remove() ply:Remove()
	end
	return true, table.concat(out, "; ")
end)

Scenario("CAGM ramp works with the TV-IR and SARH terminals", function()
	local l = Ramp()
	local b = MakeBomb("ent_jack_gmod_ezbomb", Vector(0, 300, 100), nil, EAST)
	local m = MakeModule("tvir", b)
	local e = MakeRamjet(b, 100, "ezturbojet")
	assert(l:LoadBomb(b))
	local ok
	ok = select(2, m:LaunchStatus())
	assert(ok, "terminal shows it as not ready")
	assert(m:FireMotor(NULL) and e:GetState() == 1, "TV-IR launch")
	-- nothing in sight for a while: it has to stay in the air and find the car later
	local low = 1e9
	local t0 = CurTime()
	Run(8, function() if CurTime() - t0 > 3 then low = math.min(low, b:GetPos().z) end end)
	assert(low > 200, "flew into the ground: " .. low)
	local p, v = b:GetPos(), b:GetVelocity()
	local car = MakeTarget(Vector(p.x + v:GetNormalized().x * 5000, p.y, 20), Vector(0, 200, 0))
	local miss = 1e9
	assert(Run(30, function() if IsValid(b) then miss = CAGM.HullDistance(car, b:GetPos()) end end), "no impact")
	assert(miss < 200, "TV-IR missed by " .. miss)
	car:Remove()
	local r = Terminal("ezsarhradar")
	local plane = MakeTarget(Vector(9000, 2000, 3000), Vector(0, 300, 0))
	local b2 = MakeBomb("ent_jack_gmod_ezsmallbomb", Vector(0, 300, 100), nil, EAST)
	local s = MakeModule("sarh", b2)
	AddMotor(s, "ent_jack_gmod_ezrocketmotor")
	l.NextLoad = 0
	assert(l:LoadBomb(b2))
	s:SetRadar(r)
	Run(1.2)
	assert(r:TryLock(plane) and s:FireMotor(NULL), "SARH launch")
	local best = 1e9
	local hit = Run(20, function() if IsValid(b2) then best = math.min(best, b2:GetPos():Distance(CAGM.TargetPos(plane))) end end)
	return hit and best < 300, string.format("car %.0f u, plane %.0f u", miss, best)
end)

local function Shooter(off)
	local ply = ents.Create("player")
	ply:SetPos(Vector(0, 0, 0)) ply._IsPlayer = true ply.keys = {}
	ply.GetShootPos = function(p) return p:GetPos() + Vector(0, 0, 64) end
	ply.LookAt = Vector(1, 0, 0)
	ply.GetAimVector = function(p) return p.LookAt end
	ply.KeyDown = function(p, k) return p.keys[k] == true end
	ply.GetVehicle, ply.InVehicle, ply.GetMoveType, ply.GetFlags, ply.GetObserverMode, ply.Alive = function() return NULL end, function() return false end, function() return 2 end, function() return 0 end, function() return 0 end, function() return true end
	ply.OnGround = function() return true end
	local w = ents.Create("wep_jack_gmod_ezmanpad")
	w:SetOwner(ply) w:Spawn() w:Deploy()
	ply.GetActiveWeapon = function() return w end
	ply.DropWeapon = function(_, x) x:SetOwner(nil) x:OnDrop() end
	if not off then w:Reload() assert(w:GetActive(), "R does not switch it on") end
	return ply, w
end

local function AimAt(ply, t) ply.LookAt = (CAGM.TargetPos(t) - ply:GetShootPos()):GetNormalized() end

Scenario("MANPAD locks, launches the IR rocket and hits", function()
	local ply, w = Shooter()
	local t = MakeTarget(Vector(6000, -2000, 2500), Vector(0, 500, 0))
	Run(1)
	local function Follow() AimAt(ply, t) end
	Run(2, Follow)
	assert(not IsValid(w:GetTarget()), "tracks without aiming")
	w:PrimaryAttack() assert(w:GetLoaded(), "fired without a lock")
	ply.keys[IN_ATTACK2] = true
	Run(.7, Follow)
	assert(w:GetTarget() == t and not w:GetLocked())
	w:PrimaryAttack() assert(w:GetLoaded(), "fired before the lock")
	Run(1.5, Follow)
	assert(w:GetLocked(), "no lock")
	-- a terminal with another target nearby must not take over
	local other = MakeTarget(Vector(-5000, 0, 2500), Vector())
	local term = Terminal("ezirterminal")
	Run(1.2, Follow) assert(term:TryLock(other))
	w:PrimaryAttack()
	local k = ents.FindByClass("ent_jack_gmod_ezherocket_ir")[1]
	assert(IsValid(k) and not w:GetLoaded() and k:GetState() == 2 and k.Main == t and not IsValid(k:GetRadar()), "no launch")
	assert(k.EZowner == ply and k:GetNoseDir():Dot(ply.LookAt) > .95, "rocket points elsewhere")
	k._phys.mass = k.Mass
	k.Detonate = function(s) if not Boom then Boom = {pos = s:GetPos()} end s:Remove() end
	local hit = Run(12)
	local d = hit and CAGM.HullDistance(t, hit.pos) or 1e9
	return d <= 263, string.format("%.0f u from the hull", d)
end)

Scenario("MANPAD ignores what it is not made for", function()
	local ply, w = Shooter()
	ply.keys[IN_ATTACK2] = true
	Run(1)
	local car = MakeTarget(Vector(4000, 0, 20), Vector())
	AimAt(ply, car) Run(2)
	assert(not IsValid(w:GetTarget()), "tracks a car")
	local far = MakeTarget(Vector(40000, 0, 5000), Vector())
	AimAt(ply, far) Run(1)
	assert(not IsValid(w:GetTarget()), "tracks beyond its range")
	local side = MakeTarget(Vector(4000, 0, 2500), Vector())
	ply.LookAt = Vector(1, .3, .4):GetNormalized() Run(1)
	assert(not IsValid(w:GetTarget()), "sees around the corner")
	AimAt(ply, side) Run(2)
	assert(w:GetLocked())
	ply.LookAt = Vector(1, .6, .4):GetNormalized() Run(.3)
	assert(not w:GetLocked() and not IsValid(w:GetTarget()), "keeps the lock when looking away")
	AimAt(ply, side) Run(2) assert(w:GetLocked())
	ply.keys[IN_ATTACK2] = nil Run(.3)
	assert(not w:GetLocked(), "keeps the lock without aiming")
	return true, "cars, distance, angle"
end)

Scenario("MANPAD is loaded with a rocket", function()
	local ply, w = Shooter(true)
	w:SetLoaded(false)
	Run(2)
	w:Reload() assert(not w:IsReloading(), "loads out of nothing")
	local function Rocket(pos) local r = ents.Create("ent_jack_gmod_ezherocket_ir") r:SetPos(pos) r:Spawn() r._static = true return r end
	local wrong = ents.Create("ent_jack_gmod_ezherocket_sarh") wrong:SetPos(Vector(40, 0, 10)) wrong:Spawn() wrong._static = true
	local far = Rocket(Vector(400, 0, 10))
	Run(1.1) w:Reload() assert(not w:IsReloading(), "takes a rocket it should not")
	local near = Rocket(Vector(50, 0, 10))
	Run(1.1) w:Reload() assert(w:IsReloading())
	Run(2) assert(IsValid(near) and not w:GetLoaded())
	w:Holster() Run(4) assert(IsValid(near) and not w:GetLoaded(), "put away and loaded anyway")
	w:Deploy() Run(1.1) w:Reload() Run(w.ReloadTime + .2)
	assert(w:GetLoaded() and not w:IsReloading() and not IsValid(near) and IsValid(far) and IsValid(wrong))
	assert(not w:GetActive(), "is on right after loading")
	-- from the inventory
	w:SetLoaded(false)
	local stored = Rocket(Vector(0, 0, 0))
	stored._parent = ply ply.JModInv = {items = {{ent = stored}}}
	local contained = JMod.IsEntContained
	JMod.IsEntContained = function(e) return e == stored end
	Run(1.1) w:Reload() Run(w.ReloadTime + .2)
	JMod.IsEntContained = contained
	assert(w:GetLoaded() and not IsValid(stored), "inventory")
	return true, "from the ground and from the inventory"
end)

Scenario("MANPAD is off at first and dies after a minute", function()
	local ply, w = Shooter(true)
	local t = MakeTarget(Vector(6000, 0, 2500), Vector())
	local function Follow() AimAt(ply, t) end
	ply.keys[IN_ATTACK2] = true
	Run(4, Follow)
	assert(not w:GetActive() and not w.Humming and not IsValid(w:GetTarget()), "works without being switched on")
	w:PrimaryAttack() assert(w:GetLoaded())
	w:Reload()
	assert(w:GetActive() and w.Humming, "no hum")
	Run(1, Follow) assert(not IsValid(w:GetTarget()), "no spin-up")
	Run(3, Follow) assert(w:GetLocked())
	-- put away: silent, but the clock is running
	w:Holster() assert(not w.Humming) Run(20)
	w:Deploy() assert(w.Humming and w:GetActive())
	Run(35.5, Follow) assert(w:GetActive() and w:GetLocked(), "died too early")
	Run(1, Follow)
	assert(w:GetDead() and not w:GetActive() and not w.Humming and not w:GetLocked(), "still alive")
	w:PrimaryAttack() assert(#ents.FindByClass("ent_jack_gmod_ezherocket_ir") == 0, "fired with a dead battery")
	Run(30) assert(IsValid(w), "vanished out of the hands")
	w:Reload()
	assert(not IsValid(w:GetOwner()) and not w:GetActive(), "was not thrown away")
	assert(hook.Run("PlayerCanPickupWeapon", ply, w) == false, "can be picked up")
	Run(19.5) assert(IsValid(w), "gone too early")
	Run(1) assert(not IsValid(w), "still lies there")

	-- dropped while running: dies on the ground. a working one may be picked up
	local p2, w2 = Shooter()
	p2:DropWeapon(w2)
	Run(30) assert(IsValid(w2) and hook.Run("PlayerCanPickupWeapon", p2, w2) == nil)
	Run(31) assert(w2:GetDead()) Run(20) assert(not IsValid(w2))

	-- a shot in time saves it, and the old timer must not kill the next rocket
	local p3, w3 = Shooter()
	p3.keys[IN_ATTACK2] = true
	Run(4, function() AimAt(p3, t) end)
	w3:PrimaryAttack() assert(not w3:GetLoaded() and not w3:GetActive() and not w3.Humming, "no shot")
	for _, k in ipairs(ents.FindByClass("ent_jack_gmod_ezherocket_ir")) do k.Detonate = function(x) x:Remove() end end
	Run(30) w3:SetLoaded(true) w3:Reload() assert(w3:GetActive())
	Run(40) assert(w3:GetActive() and not w3:GetDead(), "killed by the first battery")
	-- holding the key does one thing only
	local _, w4 = Shooter(true)
	for _ = 1, 100 do w4:Reload() StepWorld() end
	assert(w4:GetActive() and IsValid(w4:GetOwner()))
	return true, "hum, 60 s, no pick up, gone after 20 s"
end)

local function PhasedRadar(pos)
	CAGM.MapBounds = {Vector(-16000, -16000, -1000), Vector(16000, 16000, 9000)}
	local st = ents.Create("ent_jack_gmod_ezphasedradar")
	st:SetPos(pos or Vector(0, 0, 158)) st:Spawn()
	Run(.3)
	local term = st.Terminal
	assert(IsValid(term) and term:GetStation() == st, "came without its terminal")
	return st, term
end

Scenario("phased array radar sees the whole map", function()
	local st, term = PhasedRadar()
	local size = st:OBBMaxs() - st:OBBMins()
	for _, k in ipairs({"x", "y", "z"}) do assert(math.abs(CAGM.Meters(size[k]) - 6) < .01, "is not 6 m") end
	assert(#ents.FindByClass("ent_jack_gmod_ezphasedterminal") == 1)
	local all = {}
	for i = 0, 7 do
		local a = i * math.pi / 4 + .2
		all[#all + 1] = MakeTarget(Vector(math.cos(a) * 20000, math.sin(a) * 20000, i % 2 == 0 and 30 or 5000), Vector(0, 100, 0))
	end
	local npc = MakeTarget(Vector(300, 0, 40), Vector(), nil, "npc_citizen") npc._IsNPC = true
	Run(1.5)
	assert(#term.Contacts == 0, "sees while it is switched off")
	term:TurnOn(NULL)
	assert(st:GetState() == 1 and term:GetState() == 1)
	Run(1.5)
	assert(#term.Contacts == 9, "sees " .. #term.Contacts .. " of 9")
	local air = 0
	for _, c in ipairs(term.Contacts) do if c.air then air = air + 1 end end
	assert(air == 4, air .. " in the air")
	-- a mountain hides what is behind it
	World.walls = {{Vector(9000, 1000, 0), Vector(9500, 9000, 2500)}}
	Run(1.5)
	assert(#term.Contacts == 8, "sees through the mountain: " .. #term.Contacts)
	assert(term:TryLock(all[3]))
	local r = Mounted("ezrwr", all[3])
	Run(1) assert(r:GetLevel() == 2 and term:GetIlluminated() == all[3])
	-- no power for the building: blind
	st:SetElectricity(0) st:TurnOff()
	Run(2.5) assert(#term.Contacts == 0 and not IsValid(term:GetLock()), "sees without the building")
	return true, "8 vehicles 380 m away and an NPC at the wall"
end)

Scenario("phased array terminal guides SARH weapons", function()
	local st, term = PhasedRadar()
	term:TurnOn(NULL)
	local t = MakeTarget(Vector(6000, -2000, 3000), Vector(0, 300, 0))
	local l, rockets = LoadedLauncher("ezrocketlauncher", {"_sarh", "_arh"})
	l:SetPos(Vector(700, 0, 18))
	l:SetRadar(term)
	Run(1.5)
	assert(term:TryLock(t))
	Run(3)
	assert(select(2, l:LaunchStatus()), "launcher: " .. l:LaunchStatus())
	local k = l:NextRocket()
	k.Detonate = function(s) if not Boom then Boom = {pos = s:GetPos()} end s:Remove() end
	assert(l:FireMotor(NULL))
	local hit = Run(12)
	local d = hit and CAGM.HullDistance(t, hit.pos) or 1e9
	return d <= 263, string.format("%.0f u from the hull", d)
end)

Scenario("phased array terminals find their radar", function()
	local st, term = PhasedRadar()
	local extra = ents.Create("ent_jack_gmod_ezphasedterminal")
	extra:SetPos(Vector(9000, 9000, 20)) extra:Spawn()
	Run(3)
	assert(extra:GetStation() == st, "second terminal is not linked")
	-- copies of the duplicator do not breed terminals
	local copy = ents.Create("ent_jack_gmod_ezphasedradar")
	copy:SetPos(Vector(3000, 0, 158)) copy:Spawn() copy:OnPostEntityPaste()
	Run(1)
	assert(#ents.FindByClass("ent_jack_gmod_ezphasedterminal") == 2, "a copy made one more terminal")
	-- an undo takes the terminal along, a wreck leaves it
	st:Remove() assert(not IsValid(term) and IsValid(extra))
	Run(3) assert(extra:GetStation() == copy, "does not look for another radar")
	return true, "link at any distance"
end)

Scenario("phased array radar is the most expensive recipe", function()
	local cfg = {Craftables = {}}
	hook.Run("JMod_PostLuaConfigLoad", cfg)
	local function Sum(r) local n = 0 for _, v in pairs(r.craftingReqs) do n = n + v end return n end
	local mine = Sum(cfg.Craftables["EZ Phased Array Radar"])
	assert(mine > 1600, "the EZ Mega Bomb of JMod takes 1600")
	for name, r in pairs(cfg.Craftables) do assert(name == "EZ Phased Array Radar" or Sum(r) < mine, name) end
	return true, mine .. " units of resources"
end)

Scenario("bombs and rockets taken off a launcher can be used", function()
	local ply = ents.Create("player") ply._IsPlayer = true
	ply.GetShootPos, ply.GetAimVector = function() return Vector(-300, 0, 60) end, function() return Vector(-1, 0, 0) end
	ply.PickupObject = function() end
	for _, class in ipairs({"ezbigbomb", "ezbomb", "ezmoab"}) do
		for _, touch in ipairs({"bomb", "module", "engine"}) do
			local l = Ramp()
			local b = MakeBomb("ent_jack_gmod_" .. class, Vector(0, 300, 100), nil, EAST)
			local m = MakeModule("gnss", b)
			local e = MakeRamjet(b, 100, "ezramjet")
			b:SetState(0)
			b.LastUse = -10
			local original = b:GetTable().Use
			assert(l:LoadBomb(b))
			local at = touch == "bomb" and b or touch == "module" and m or e
			at:Use(ply, ply, 3, 1)
			assert(b:GetState() == 0 and l:GetBomb() == b, "armed on the ramp")
			l:Unload(ply)
			assert(b:GetTable().Use == original, class .. " did not get its own Use back")
			at:Use(ply, ply, 3, 1) at:Use(ply, ply, 3, 1)
			assert(b:GetState() == 1, class .. ": two presses on the " .. touch .. " do not arm it")
			b:Remove() l:Remove()
		end
	end
	for _, class in ipairs({"ezrocketlauncher", "ezrocketlauncher_v"}) do
		local l, r = LoadedLauncher(class, {"_sarh"})
		local picked
		ply.PickupObject = function(_, x) picked = x end
		r[1]:Use(ply, ply, 3, 1) assert(l:GetRockets() == 1)
		l:Unload(ply) picked = nil
		r[1]:Use(ply, ply, 3, 1)
		assert(picked == r[1], "rocket can not be picked up")
		l:Remove() r[1]:Remove()
	end
	return true, "by bomb, module and engine"
end)
