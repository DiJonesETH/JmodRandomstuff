local CAGM = JMod.CAGM
Me = ents.Create("player")
Me._pos = Vector(50, 0, 0)
function Me:Alive() return true end
function Me:InVehicle() return true end

local made, spawned = {}, {}
for _, c in ipairs({"ezcagm_gnss", "ezcagm_tvir", "ezcagm_sarh", "ezrocketmotor_he", "ezgnssterminal", "ezsarhradar", "ezrwr", "ezcmlauncher", "ezcagm_decoy"}) do
	local e = ents.Create("ent_jack_gmod_" .. c)
	if c == "ezrocketmotor_he" then e.SetupDataTables = function(s) s:NetworkVar("Int", 0, "State") end end
	if c == "ezgnssterminal" or c == "ezsarhradar" then e.PhysicsInit = function() end e.CustomInit = nil end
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
map:Changed()
World.time = World.time + 1
map:Think()
hook._h.PreRender.CAGM_Map()
map:Paint(700, 700)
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
N.queue = {radar, 2, made.ezcagm_tvir:EntIndex(), "Plane", false, 900, 900, 2000, 1100, 77, "Friend", true, -900, 100, 800, 0}
N.handlers.CAGM_Contacts()
assert(#N.queue == 0, "server and client disagree about the contact message")
made.ezcagm_sarh:SetRadar(radar)
for _ = 1, 6 do World.time = World.time + .3 Poke() end
assert(#N.sent > gnssSent)
return string.format("client ok: %d meshes, %d triangles, %d texts, %d commands sent", Drawn.meshes, Drawn.tris, Drawn.texts, #N.sent)
