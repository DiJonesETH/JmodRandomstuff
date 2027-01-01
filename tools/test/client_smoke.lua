local CAGM = JMod.CAGM
Me = ents.Create("player")
Me._pos = Vector(50, 0, 0)
function Me:Alive() return true end
function Me:InVehicle() return true end

local made, spawned = {}, {}
for _, c in ipairs({"ezcagm_gnss", "ezcagm_tvir", "ezcagm_sarh", "ezrocketmotor_he", "ezgnssterminal", "ezsarhradar", "ezrwr", "ezcmlauncher", "ezcagm_decoy", "ezirsmoke", "ezcagm_smoke", "ezircm", "ezherocket_sarh", "ezherocket_arh", "ezherocket_ir", "ezramjet", "ezpistonengine", "ezturbojet", "ezrocketlauncher", "ezrocketlauncher_v", "ezcagmlauncher", "ezphasedradar", "ezphasedterminal", "ezcagm_launcherhead", "ezirterminal", "eztvterminal"}) do
	local e = ents.Create("ent_jack_gmod_" .. c)
	if c == "ezrocketmotor_he" then e.SetupDataTables = function(s) s:NetworkVar("Int", 0, "State") end end
	if c:find("terminal") or c == "ezsarhradar" or c == "ezphasedradar" then e.PhysicsInit = function() end e.CustomInit = nil end
	e:Spawn()
	made[c] = e
	spawned[#spawned + 1] = e
	e:Draw()
end

-- everything switched on
for _, k in ipairs({"gnss", "tvir", "sarh"}) do
	local m = made["ezcagm_" .. k]
	m:SetVisScale(1.4) m:SetBandRadius(11) m:SetMounted(true) m:SetDeployed(true) m:SetHasTarget(true) m:SetTarget(Vector(500, 80, 40))
	for _ = 1, 40 do World.time = World.time + .02 m:Draw() end
	assert(m.Open > .9, "wings did not open")
end
made.ezrocketmotor_he:SetState(2) made.ezrocketmotor_he:Draw()
local ram = made.ezramjet
ram:SetFuel(40) ram:SetMounted(true) ram:SetBandRadius(8.3) ram:SetPos(EyePos()) ram:Draw() ram:SetState(1) ram:Draw()
for _, k in ipairs({"ezpistonengine", "ezturbojet"}) do
	local e = made[k]
	e:SetMounted(true) e:SetEfficiency(.3) e:SetBandRadius(8) e:SetPos(EyePos()) e:Draw() e:SetState(1)
	for _ = 1, 100 do World.time = World.time + .02 e:Draw() end
	assert(e.Rate > 1000, k .. " does not spin")
end
for _, k in ipairs({"ezrocketlauncher", "ezrocketlauncher_v"}) do made[k]:SetPos(EyePos()) made[k]:SetStatus(4) made[k]:SetRockets(3) made[k]:Draw() assert(select(2, made[k]:LaunchStatus())) end
made.ezcagm_launcherhead:SetMeshName("launcher_head") made.ezcagm_launcherhead:Draw()
-- a loaded rocket is not listed on its own
made.ezherocket_ir:SetParent(made.ezcagm_launcherhead)
for _, m in ipairs(CAGM.FindModules(made.ezirterminal, made.ezirterminal.LinkClasses, function() return true end)) do assert(m ~= made.ezherocket_ir, "loaded rocket is listed") end
made.ezherocket_ir:SetParent(nil)
made.ezcagmlauncher:SetPos(EyePos()) made.ezcagmlauncher:SetBomb(made.ezcagm_sarh) made.ezcagmlauncher:SetInfo("cagm ramp motor") made.ezcagmlauncher:Draw()
local term, radar, rwr = made.ezgnssterminal, made.ezsarhradar, made.ezrwr
term:SetElectricity(50) term:SetHasTarget(true) term:SetTarget(Vector(1, 2, 3)) term:Draw()
radar:SetElectricity(50) radar:SetState(1) radar:Draw() radar:SetLock(made.ezcagm_tvir) radar:Draw()
for i = 1, 4 do rwr["SetThreatLevel" .. i](rwr, i % 4) rwr["SetThreatPos" .. i](rwr, Vector(100 * i, 50, 0)) end
rwr:SetLevel(3) rwr:Draw()
made.ezcagm_decoy:SetFlare(true) made.ezcagm_decoy:Think() made.ezcagm_decoy:Draw()
function Me:GetNW2Entity() return rwr end
hook._h.HUDPaint.CAGM_RWR()

local function Poke()
	for _, p in ipairs(Panels) do
		if not p.removed then
			for _, m in ipairs({"PerformLayout", "Think", "Paint", "OnMouseWheeled", "OnMousePressed", "Think", "OnMouseReleased", "Paint"}) do
				local f = rawget(p, m)
				if f then if m == "OnMouseWheeled" then f(p, 1) elseif m == "OnMousePressed" then f(p, 107) else f(p, 700, 700) end end
			end
			World.time = World.time + .2
		end
	end
	for _, p in ipairs(Panels) do if rawget(p, "DoClick") and not p.removed then p:DoClick() end end
end

local N = Net
N.queue = {term, -8000, -8000, -1000, 8000, 8000, 9000}
N.handlers.CAGM_Map()
Poke()
local map
for _, p in ipairs(Panels) do if rawget(p, "Mode") then map = p end end
for _ = 1, 40 do map:Think() map:Paint(700, 700) end -- terrain mode is on after clicking both buttons
assert(map.Grid and map.Grid.row == map.Grid.n, "height grid is not finished")
map.Mode = "sat"
map:Think()
hook._h.PreRender.CAGM_Map()
map:Paint(700, 700)
assert(Drawn.shots == 1 and Drawn.view.ortho.right == 8000, "picture does not show the whole map")
-- RMB moves the map, also when the cursor leaves the panel. the picture is not taken again
local function Drag(m)
	m.Half = 2000 m:SetView(0, 0) m:Paint(700, 700)
	local sx, sy = m:ToScreen(500, 500)
	Mouse.x, Mouse.y, Mouse.down = 300, 300, MOUSE_RIGHT m:Think()
	m.IsHovered = function() return false end
	for i = 1, 10 do Mouse.x, Mouse.y = 300 + i * 10, 300 - i * 5 World.time = World.time + .2 m:Think() hook._h.PreRender.CAGM_Map() m:Paint(700, 700) end
	local ex, ey = m:ToScreen(500, 500)
	assert(math.abs(ex - sx - 100) < .01 and math.abs(ey - sy + 50) < .01, "map does not follow the mouse")
	Mouse.down = false m:Think() Mouse.x = 900 m:Think()
	assert(m:ToScreen(500, 500) == ex, "moves without the button")
	Mouse.down = MOUSE_RIGHT m:Think() Mouse.x = 950 m:Think()
	assert(m:ToScreen(500, 500) == ex, "drag started outside of the map")
	Mouse.down = false m:Think() m.IsHovered = nil
	assert(Drawn.shots == 1, "picture taken again: " .. Drawn.shots)
end
Drag(map)
map:OnMouseWheeled(1) World.time = World.time + 100 map:Think() hook._h.PreRender.CAGM_Map()
assert(Drawn.shots == 1)
-- the height map: old one stays until the new one is complete
map.Mode = "topo" map:SetView(1000, 0) World.time = World.time + 1 map:Think()
assert(map.Grid.row == map.Grid.n and map.NextGrid, "height map disappears")
for _ = 1, 30 do map:Think() map:Paint(700, 700) end
assert(map.Grid.x == 1000 and not map.NextGrid)
map.Mode = "sat"
-- screen <-> world has to round trip
local wx, wy = map:ToWorld(map:ToScreen(1234, -567))
assert(math.abs(wx - 1234) < .01 and math.abs(wy + 567) < .01)
assert(Drawn.view, "no map picture was taken")
-- the sky is a one way surface at 9000, ground at 0
assert(CAGM.GroundAt(10, 10, Vector(-8000, -8000, -1000), Vector(8000, 8000, 8990)) == 0)
local gnssSent = #N.sent
assert(gnssSent > 0)

N.queue = {radar}
N.handlers.CAGM_Radar()
N.queue = {radar, 2, made.ezcagm_tvir:EntIndex(), "Plane", false, true, 900, 900, 2000, 1100, 0, 0, 77, "Friend", true, false, -900, 100, 800, 0, 0, 0}
N.handlers.CAGM_Contacts()
assert(#N.queue == 0, "server and client disagree about the contact message")
made.ezcagm_sarh:SetRadar(radar)
for _ = 1, 6 do World.time = World.time + .3 Poke() end
assert(#N.sent > gnssSent)

-- IR terminal shares the menu, TV terminal has a picture
N.queue = {made.ezirterminal} made.ezirterminal:SetElectricity(50)
made.ezherocket_ir:SetRadar(made.ezirterminal)
N.handlers.CAGM_Radar()
made.ezirterminal:SetState(1)
hook._h.PreRender.CAGM_IR()
assert(Drawn.tv and CAGM.IRCam.pos, "no picture from the IR camera")
N.queue = {made.ezirterminal, 1, 5, "Plane", false, true, CAGM.IRCam.pos.x + 900, CAGM.IRCam.pos.y, CAGM.IRCam.pos.z, 1000, 0, 0}
assert(math.abs(CAGM.IRCam.tan - math.tan(math.rad(CAGM.IRCam.fov) / 2)) < 1e-9, "took the field of view of the player")
N.handlers.CAGM_Contacts()
Poke()
made.ezirterminal:Draw()
-- the camera turns to a locked target
made.ezcagm_tvir:SetPos(CAGM.IRCam.pos + Vector(0, 900, 300))
made.ezirterminal:SetLock(made.ezcagm_tvir)
hook._h.PreRender.CAGM_IR()
local aim = made.ezcagm_tvir:LocalToWorld(made.ezcagm_tvir:OBBCenter()) - CAGM.IRCam.pos
assert(CAGM.IRCam.f:Dot(aim:GetNormalized()) > .999, "camera does not follow the lock")
for _, k in ipairs({"sarh", "arh", "ir"}) do made["ezherocket_" .. k]:SetState(2) made["ezherocket_" .. k]:Draw() end
made.ezircm:SetActive(true) made.ezircm:SetParent(made.ezcagm_tvir) made.ezircm:Draw()
made.ezcagm_smoke:SetCloud(true) made.ezcagm_smoke:Think()
-- phased array: building, console, map with many contacts
local st, pt = made.ezphasedradar, made.ezphasedterminal
st:Draw() st:SetState(1) for _ = 1, 20 do World.time = World.time + .1 st:Draw() end
pt:SetMapMins(Vector(-16000, -12000, -4000)) pt:SetMapMaxs(Vector(16000, 12000, 9000)) pt:SetElectricity(50)
N.queue = {pt} N.handlers.CAGM_Radar() Poke() -- no radar linked
pt:SetStation(st) pt:SetState(1) pt:Draw()
assert(pt:GetRunningStation() == st)
N.queue = {pt, 100}
for i = 1, 100 do for _, v in ipairs({7000 + i, "Unit " .. i, i % 9 == 0, i % 2 == 0, i * 100, -i * 50, 300, 500, 0, 0}) do N.queue[#N.queue + 1] = v end end
N.handlers.CAGM_Contacts() assert(#N.queue == 0)
N.queue = {pt} N.handlers.CAGM_Radar()
N.queue = {pt, 100}
for i = 1, 100 do for _, v in ipairs({7000 + i, "Unit " .. i, i % 9 == 0, i % 2 == 0, i * 100, -i * 50, 300, 500, 0, 0}) do N.queue[#N.queue + 1] = v end end
N.handlers.CAGM_Contacts()
local pmap
for _, p in ipairs(Panels) do if rawget(p, "Half") and rawget(p, "ToWorld") and not p.removed then pmap = p end end
pmap:PerformLayout(700, 700) pmap:Paint(700, 700)
assert(pmap.Half == 16000, "does not start with the whole map")
Drag(pmap)
-- five minutes later there is a new picture, one
World.time = World.time + 301
for _ = 1, 5 do pmap:Think() hook._h.PreRender.CAGM_Map() pmap:Paint(700, 700) World.time = World.time + .1 end
assert(Drawn.shots == 2, "pictures after five minutes: " .. Drawn.shots)
pmap.Half = 16000 pmap:SetView(0, 0)
local px, py = pmap:ToScreen(1234, -567) local qx, qy = pmap:ToWorld(px, py)
assert(math.abs(qx - 1234) < .01 and math.abs(qy + 567) < .01)
-- a click locks what is drawn there
-- (an entity the client knows is drawn where it really is, not where the message said)
pmap.CursorPos = function() local p = made.ezcagm_tvir:LocalToWorld(made.ezcagm_tvir:OBBCenter()) return pmap:ToScreen(p.x, p.y) end
local before = #N.sent
function Entity(i) return i == 7050 and made.ezcagm_tvir or NULL end
pmap:OnMousePressed(MOUSE_LEFT)
assert(N.sent[#N.sent][3] == CAGM.CMD.LOCK and #N.sent == before + 1, "click did not lock")
Entity = function() return NULL end
pmap.CursorPos = nil
Poke()
local tv, mod = made.eztvterminal, made.ezcagm_tvir
tv:SetElectricity(50) mod:SetRadar(tv)
N.queue = {tv}
N.handlers.CAGM_TV()
World.time = World.time + 1
local sent = #N.sent
for _ = 1, 3 do World.time = World.time + .3 Poke() hook._h.PreRender.CAGM_TV() end
assert(Drawn.tv and CAGM.TVCam.pos, "no picture from the seeker")
tv:Draw()
-- a click has to point at what is drawn there
local x, y = CAGM.TVProject(CAGM.TVCam.pos + CAGM.TVRay(500, 130, 700) * 900, 700)
assert(math.abs(x - 500) < .01 and math.abs(y - 130) < .01, "click and picture disagree")
Poke()
local pick
for i = sent, #N.sent do if N.sent[i][3] == CAGM.CMD.TV_PICK then pick = N.sent[i] end end
assert(pick and #pick == 10, "pick message is incomplete")

-- MANPAD: every phase of the animation, both views, the sight
local gun = ents.Create("wep_jack_gmod_ezmanpad")
gun:Spawn()
-- no helper entity yet, and none to be had: the weapon has to be drawn all the same
Rendering, NoEntities = true, true
gun:DrawWorldModel()
hook._h.Think.CAGM_ViewProp()
gun:DrawWorldModel()
assert(Drawn.direct > 10 and Drawn.pushed == 0, "nothing was drawn without the helper entity")
Rendering, NoEntities = false, false
World.time = World.time + 2
hook._h.Think.CAGM_ViewProp()
Rendering = true
local direct = Drawn.direct
gun:DrawWorldModel()
assert(Drawn.direct == direct, "helper entity is not used")
gun._owner = Me
Me._IsPlayer = true
Me.EyeAngles, Me.KeyDown = function() return Angle(-10, 40, 0) end, function(_, k) return k == IN_ATTACK2 and Me.aims or false end
local function Frames(n) for _ = 1, n do World.time = World.time + .05 gun:GetViewModelPosition(Vector(1, 2, 3), Angle(5, 30, 0)) gun:PreDrawViewModel() gun:PostDrawViewModel() gun:DrawWorldModel() gun:DrawHUD() gun:TranslateFOV(90) gun:AdjustMouseSensitivity() end end
gun:SetLoaded(true) gun:SetDeployStart(World.time) Frames(30)
gun:SetActive(true) gun:SetBatteryStart(World.time) Frames(40)
Me.aims = true Frames(20)
assert(gun.AimFrac == 1)
gun:SetTarget(made.ezcagm_tvir) gun:SetTrackStart(World.time) Frames(20) gun:SetLocked(true) Frames(5)
gun:SetLoaded(false) gun:SetFireTime(World.time) Frames(20)
gun:SetReloadStart(World.time) Frames(90)
gun:SetDead(true) gun:SetActive(false) Frames(3)
assert(gun.ReloadTime == CAGM.MANPAD_RELOAD, "animation and weapon disagree about the time")
-- no jumps: nothing moves more than a few units between two frames
local last
for i = 0, 400 do
	local p, a, parts = CAGM.ManpadPose({reload = i / 400})
	local here = {p, a}
	for _, q in ipairs(parts) do if q[1] ~= "manpad_nose" then here[#here + 1] = q[2] end end
	if last then for k, v in ipairs(here) do assert(v:Distance(last[k]) < 3, "jump at " .. i / 400 .. " in part " .. k .. ": " .. v:Distance(last[k])) end end
	last = here
end
last = nil
for i = 0, 200 do
	local p, _, parts = CAGM.ManpadPose({activate = i / 200, loaded = true})
	local here = {p} for _, q in ipairs(parts) do here[#here + 1] = q[2] end
	if last then for k, v in ipairs(here) do assert(v:Distance(last[k]) < 1, "jump while switching on") end end
	last = here
end
local p0, a0 = CAGM.ManpadPose({deploy = 1}) local p1, a1 = CAGM.ManpadPose({reload = 1})
assert(p0:Distance(p1) < .2 and a0:Distance(a1) < .2, "reload does not end where it began")
return string.format("client ok: %d meshes, %d triangles, %d texts, %d commands sent", Drawn.meshes, Drawn.tris, Drawn.texts, #N.sent)
