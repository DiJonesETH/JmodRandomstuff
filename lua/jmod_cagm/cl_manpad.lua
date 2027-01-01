-- EZ MANPAD: models of the launcher and of the gloved hands, and the first person animation.
-- Same conventions as cl_models.lua: X = forward, Y = left, Z = up, origin = on the axis of the tube above the grip.
local CAGM = JMod.CAGM
local NewBuilder = CAGM.NewBuilder
local function V(x, y, z) return {x, y, z} end

---------------------------------------------------------------- models
CAGM.ManpadSight = {12, 5.5, 3.6} -- center of the sight frame
local LeftHold = Vector(23, 0, -3.5) -- where the left hand carries the tube
local SideHold, SideRoll = Vector(8, 1.95, -2.8), Vector(0, 0, 35) -- on the left flank of the tube, to take it off
local BatteryPos = Vector(18.5, 0, -6.4)

-- the disposable part: launch tube with flared ends
CAGM.Models.manpad_tube = function()
	local b = NewBuilder()
	local o = {0, 0, 0}
	b:revolve("paint_olive", "x", o, {{-30.5, 3.3}, {34, 3.3}}, 28)
	b:revolve("metal_dark", "x", o, {{-34, 4.1}, {-32.5, 4.1}, {-30.5, 3.3}}, 28)
	b:revolve("metal_dark", "x", o, {{34, 3.3}, {35, 3.9}, {38, 3.9}}, 28)
	b:revolve("metal_dark", "x", o, {{38, 3.9}, {38, 3}}, 28)
	b:revolve("metal_dark", "x", o, {{20, 2.95}, {38, 3}}, 24, {flip = true})
	b:revolve("scorched", "x", o, {{-34, 3.9}, {-31, 3}, {-26, 2.9}, {-25.9, 0}}, 24, {flip = true})
	for _, x in ipairs({-22, -7, 19, 29}) do b:cyl("rubber", "x", {x, 0, 0}, -.5, .5, 3.5, nil, 28) end
	b:revolve("paint_tan", "x", o, {{31, 3.3}, {31, 3.36}, {32.6, 3.36}, {32.6, 3.3}}, 28)
	b:wrapX("manpad", 1.5, 14, 3.33, .28)
	b:wrapX("hazard", -30, -23, 3.33, .18)
	-- sling
	b:tube("cloth", V(-21, -3.4, -1.4), V(-10, -4, -5.6), .32, .32, 8)
	b:tube("cloth", V(-10, -4, -5.6), V(0, -3.6, -5), .32, .32, 8)
	return b.mats
end

-- seeker of the rocket, seen through the open front end
CAGM.Models.manpad_nose = function()
	local b = NewBuilder()
	b:revolve("metal_dark", "x", {0, 0, 0}, {{22, 2.9}, {34, 2.2}, {35, 1.9}}, 24)
	b:sphere("glass_ir", "x", {34.7, 0, 0}, 1.85, 24, 0, 1)
	return b.mats
end

-- half ring the tube lies in, open at the top
local function Cradle(b, x, half)
	local lower = {from = math.pi * .96, to = math.pi * 2.04}
	local o = {x, 0, 0}
	b:revolve("metal_bare", "x", o, {{-half, 3.66}, {half, 3.66}}, 20, lower)
	b:revolve("metal_bare", "x", o, {{-half, 3.36}, {half, 3.36}}, 20, {from = lower.from, to = lower.to, flip = true})
	b:revolve("metal_bare", "x", o, {{-half, 3.36}, {-half, 3.66}}, 20, lower)
	b:revolve("metal_bare", "x", o, {{half, 3.66}, {half, 3.36}}, 20, lower)
	for s = -1, 1, 2 do b:box("metal_dark", x - half, s * 3.75 - .45, -.3, x + half, s * 3.75 + .45, .7) end -- latches
end

-- reusable grip stock with sight and shoulder rest
CAGM.Models.manpad_body = function()
	local b = NewBuilder()
	b:loft("metal_dark", {{-2, 1.5, -5.4, -2.9, .4}, {1, 1.9, -6, -2.9, .5}, {15, 1.9, -6, -2.9, .5}, {21, 1.5, -5.2, -2.9, .5}})
	for _, x in ipairs({0, 15.5}) do Cradle(b, x, .9) end
	b:box("paint_olive", 2.5, 1.9, -5.4, 13.5, 2.15, -3.6)
	b:bolts("y", {{3.2, 2.15, -4.5}, {12.8, 2.15, -4.5}}, .28, .15)
	b:cyl("paint_red", "y", {10.5, 2.1, -4.5}, 0, .5, .55, nil, 14) -- safety
	-- pistol grip, raked back
	b:tube("rubber", V(6.2, 0, -5.8), V(5, 0, -10.6), 1.05, 1.15, 14)
	b:tube("metal_dark", V(5, 0, -10.6), V(4.9, 0, -11), 1.25, 1.2, 14)
	-- trigger guard
	b:tube("metal_dark", V(7, 0, -7.9), V(9.6, 0, -8), .22, .22, 8)
	b:tube("metal_dark", V(9.6, 0, -8), V(10.6, 0, -5.9), .22, .22, 8)
	-- shoulder rest
	b:loft("rubber", {{-14, 2.1, -5.4, -2.6, .7}, {-12.5, 2.5, -5, -2.4, .7}, {-7, 2.5, -4.4, -2.4, .7}, {-5.5, 2, -3.9, -2.4, .6}})
	Cradle(b, -10, .6)
	-- sight: bracket, open frame, rear post
	b:box("metal_dark", 11, 2.2, 1.6, 13, 4, 2.8)
	local c = CAGM.ManpadSight
	for s = -1, 1, 2 do
		b:box("metal_dark", c[1] - .7, c[2] + s * 1.75 - .18, c[3] - 1.9, c[1] + .7, c[2] + s * 1.75 + .18, c[3] + 1.9)
		b:box("metal_dark", c[1] - .7, c[2] - 1.9, c[3] + s * 1.75 - .18, c[1] + .7, c[2] + 1.9, c[3] + s * 1.75 + .18)
		b:box("paint_red", c[1] - .1, c[2] + s * 1.2 - .4, c[3] - .05, c[1] + .1, c[2] + s * 1.2 + .4, c[3] + .05)
	end
	b:box("paint_red", c[1] - .1, c[2] - .05, c[3] - 1.6, c[1] + .1, c[2] + .05, c[3] - .8)
	b:box("metal_dark", 1.6, 2.2, 1.4, 2.6, 5.6, 1.9)
	b:box("metal_dark", 1.9, 5.42, 1.4, 2.3, 5.58, 3.2)
	return b.mats
end

CAGM.Models.manpad_trigger = function()
	local b = NewBuilder()
	b:tube("metal_bare", V(0, 0, 0), V(.5, 0, -.9), .24, .22, 8)
	b:tube("metal_bare", V(.5, 0, -.9), V(.3, 0, -1.6), .22, .16, 8)
	return b.mats
end

-- battery and coolant bottle, screwed in from below
CAGM.Models.manpad_battery = function()
	local b = NewBuilder()
	b:cyl("metal_bare", "z", {0, 0, -1}, 0, 1.6, .9, nil, 14)
	b:cyl("paint_tan", "z", {0, 0, -4.2}, 0, 3.2, 1.5, nil, 20)
	b:revolve("metal_dark", "z", {0, 0, -4.2}, {{-.9, 0}, {-.7, .9}, {0, 1.5}}, 20)
	for i = 0, 2 do b:cyl("metal_dark", "z", {0, 0, -3.8 + i * 1.1}, 0, .25, 1.58, nil, 20) end
	return b.mats
end

-- fingers and arms are chains of round segments
local function Chain(b, mat, pts, r0, r1)
	for i = 1, #pts - 1 do
		local a, c = r0 + (r1 - r0) * (i - 1) / (#pts - 1), r0 + (r1 - r0) * i / (#pts - 1)
		b:tube(mat, pts[i], pts[i + 1], a, c, 10)
		b:sphere(mat, "z", pts[i + 1], c, 10)
	end
	b:sphere(mat, "z", pts[1], r0, 10)
end

CAGM.Models.glove_right = function()
	local b = NewBuilder()
	-- palm behind the grip
	Chain(b, "glove", {V(4.6, -1, -5.9), V(4.2, -1, -7.6), V(3.9, -.9, -9.2)}, 1.05, 1.1)
	Chain(b, "glove", {V(4.1, .2, -6.2), V(3.7, .1, -8.9)}, .95, .95)
	-- three fingers around the grip, the index finger on the trigger
	for i = 0, 2 do
		local z, x = -7.1 - i * 1.02, -.25 * i
		Chain(b, "glove", {V(4.7 + x, -1.6, z), V(6.3 + x, -1.75, z), V(7.35 + x, -.85, z), V(7.3 + x, .7, z), V(6.3 + x, 1.3, z)}, .56, .44)
	end
	Chain(b, "glove", {V(4.9, -1.6, -6), V(7, -1.7, -6), V(8.6, -1.1, -6.2), V(9, .1, -6.3)}, .56, .4)
	Chain(b, "glove", {V(4.3, .7, -6.3), V(5.3, 1.6, -6), V(6.9, 1.7, -6.1)}, .62, .48)
	-- knuckle guard, cuff, sleeve
	b:tube("rubber", V(5.6, -2.15, -6.1), V(4.9, -2.1, -9), .42, .4, 8)
	Chain(b, "glove", {V(3.9, -.6, -8.6), V(.5, -2, -11.2)}, 1.25, 1.35)
	b:tube("rubber", V(.9, -1.8, -10.9), V(-.3, -2.3, -11.8), 1.62, 1.68, 14)
	Chain(b, "cloth", {V(0, -2.2, -11.6), V(-8, -5.6, -16), V(-18, -9, -22)}, 1.85, 2.9)
	return b.mats
end

-- origin = contact point of the palm with what it carries from below
CAGM.Models.glove_left = function()
	local b = NewBuilder()
	for i = 0, 1 do Chain(b, "glove", {V(1.1 - i * 2, 1.9, -1), V(1.1 - i * 2, -.9, -1)}, 1, .95) end
	for i = 0, 3 do
		local x = 1.75 - i * 1.15
		local l = (i == 0 or i == 3) and .9 or 1
		Chain(b, "glove", {V(x, -1, -.8), V(x, -2.7, -.1), V(x, -3.9 * l, 1.6 * l), V(x, -3.95, 3.2 * l)}, .6, .46)
	end
	Chain(b, "glove", {V(1.2, 1.8, -.9), V(2.1, 3.3, .3), V(2, 4, 2)}, .68, .5)
	b:tube("rubber", V(1.8, -2, -1.15), V(-1.9, -2, -1.15), .42, .42, 8)
	Chain(b, "glove", {V(-.4, 2, -1.3), V(-3, 4.4, -4)}, 1.25, 1.35)
	b:tube("rubber", V(-2.6, 4.1, -3.6), V(-3.5, 4.9, -4.6), 1.62, 1.68, 14)
	Chain(b, "cloth", {V(-3.3, 4.7, -4.4), V(-10, 9, -10), V(-19, 13, -19)}, 1.85, 2.9)
	return b.mats
end

---------------------------------------------------------------- animation
CAGM.MANPAD_RELOAD = 4.2 -- seconds, the weapon uses the same number

local function Smooth(k)
	k = math.Clamp(k, 0, 1)

	return k * k * (3 - 2 * k)
end

-- keys: {time, offset, angle}
local function Track(keys, t)
	if t <= keys[1][1] then return keys[1][2], keys[1][3] end

	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]

		if t <= b[1] then
			local k = Smooth((t - a[1]) / (b[1] - a[1]))

			return a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k
		end
	end

	return keys[#keys][2], keys[#keys][3]
end

-- angles are kept as vectors (pitch, yaw, roll) so that they can be blended
local Zero = Vector(0, 0, 0)
local Rest, RestAng = Vector(9, -7.6, -6.4), Vector(-1, 2.5, 0)
local Eye = CAGM.ManpadSight
local Aim = Vector(8, -Eye[2], -Eye[3]) -- puts the sight in front of the eye

local BodyReload = {
	{0, Rest, RestAng},
	{.13, Vector(23, -6, -7), Vector(-8, 20, -16)},
	{.86, Vector(23, -6, -7), Vector(-8, 20, -16)},
	{1, Rest, RestAng}
}

-- the old tube is lifted off and dropped to the left, a new one comes back from there
local TubeReload = {
	{.2, Zero, Zero},
	{.27, Vector(0, .5, 3), Zero},
	{.38, Vector(2, 10, -3), Vector(6, 10, -12)},
	{.47, Vector(-6, 26, -42), Vector(24, 24, -40)},
	{.5, Vector(-6, 26, -42), Vector(24, 24, -40)},
	{.62, Vector(3, 9, 2.5), Vector(3, 8, -10)},
	{.71, Vector(1, .5, 3.4), Zero},
	{.76, Zero, Zero}
}

local HandReload = { -- on top of the movement of the tube
	{0, LeftHold, Zero},
	{.13, LeftHold + Vector(-8, 5, -3), Vector(0, 0, 20)},
	{.2, SideHold, SideRoll},
	{.77, SideHold, SideRoll},
	{.83, BatteryPos + Vector(0, 0, -5.4), Vector(0, -25, 0)},
	{.89, BatteryPos + Vector(0, 0, -5.4), Vector(0, 50, 0)},
	{.96, LeftHold, Zero}
}

-- switching on: the left hand turns the battery
local HandSwitch = {
	{0, LeftHold, Zero},
	{.35, BatteryPos + Vector(0, 0, -5.4), Vector(0, -25, 0)},
	{.65, BatteryPos + Vector(0, 0, -5.4), Vector(0, 50, 0)},
	{1, LeftHold, Zero}
}

--[[ One frame of the first person animation, no engine calls in here.
	s: aim, sprint, deploy (0..1), fire (seconds since the shot or nil), reload (0..1 or nil), activate (0..1 or more, nil), loaded, time, move (0..1)
	returns position and angle of the launcher in view space (forward, left, up) and a list of {model, position, angle} in launcher space ]]
function CAGM.ManpadPose(s)
	local r = s.reload
	local aim = r and 0 or Smooth(s.aim or 0)
	local pos, ang = Rest + (Aim - Rest) * aim, RestAng * (1 - aim)
	if r then pos, ang = Track(BodyReload, r) end

	-- carried low while running, raised from below when drawn
	local low = math.max(Smooth(s.sprint or 0) * (r and 0 or 1) * .6, 1 - Smooth(s.deploy or 1))
	pos = pos + Vector(-3, 2, -15) * low
	ang = ang + Vector(-24, 22, -18) * low

	-- breathing and steps
	local t, calm = s.time or 0, 1 - aim * .8
	pos = pos + Vector(0, math.sin(t * .9) * .12, math.sin(t * 1.8) * .1) * calm
	local step = (s.move or 0) * calm
	pos = pos + Vector(0, math.sin(t * 8) * .45, -math.abs(math.cos(t * 8)) * .5) * step
	ang = ang + Vector(0, 0, math.sin(t * 8) * .8) * step

	local pull = 0

	if s.fire and s.fire >= 0 and s.fire < 2 then
		-- hard shove back, the muzzle rises a little later and settles
		local shove = math.exp(-s.fire * 7)
		local rise = math.exp(-s.fire * 3.2) * math.sin(math.min(s.fire * 9, math.pi))
		pos = pos + Vector(-5 * shove, 0, .6 * rise)
		ang = ang + Vector(-8 * rise, 0, -3 * rise)
		pull = math.Clamp(1 - (s.fire - .1) / .15, 0, 1)
	end

	local parts = {{"manpad_body", Zero, Zero}, {"glove_right", Zero, Zero}}
	parts[#parts + 1] = {"manpad_trigger", Vector(8.7, 0, -5.9), Vector(28 * pull, 0, 0)}
	local tpos, tang = Zero, Zero
	local hpos, hang = LeftHold, Zero
	local twist = 0
	local loaded = s.loaded

	if s.activate and s.activate < 1 and not r then
		hpos, hang = Track(HandSwitch, s.activate)
		twist = Smooth((s.activate - .35) / .3) * 90
		-- tilts a little, so that the hand can be seen
		local tilt = math.sin(s.activate * math.pi)
		pos, ang = pos + Vector(3, 1, 3) * tilt, ang + Vector(-5, 6, -16) * tilt
	end

	if r then
		tpos, tang = Track(TubeReload, r)
		hpos, hang = Track(HandReload, r)
		twist = Smooth((r - .83) / .06) * 90
		loaded = r > .485
	end

	parts[#parts + 1] = {"manpad_tube", tpos, tang}
	if loaded then parts[#parts + 1] = {"manpad_nose", tpos, tang} end
	parts[#parts + 1] = {"manpad_battery", BatteryPos, Vector(0, twist, 0)}

	-- while the tube is off, the hand hangs on to it
	if tpos:LengthSqr() > 0 or tang:LengthSqr() > 0 then
		local m = Angle(tang.x, tang.y, tang.z)
		hpos = tpos + m:Forward() * hpos.x - m:Right() * hpos.y + m:Up() * hpos.z
		hang = hang + tang
	end

	parts[#parts + 1] = {"glove_left", hpos, hang}

	return pos, ang, parts
end

---------------------------------------------------------------- drawing
local Prop
local NextTry = 0

-- The engine refuses to create entities at times: while a frame is drawn, or when it has too many of them.
-- So it is done here, between frames, and tried again later if it did not work.
hook.Add("Think", "CAGM_ViewProp", function()
	if IsValid(Prop) or NextTry > RealTime() then return end
	NextTry = RealTime() + 1
	local ent = ents.CreateClientside("ent_jack_gmod_ezcagm_viewprop")
	if not IsValid(ent) then return end
	ent:Spawn()
	Prop = ent
end)

-- world directions of the six sides of the light cube around a model
local Sides = {Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 1, 0), Vector(0, -1, 0), Vector(0, 0, 1), Vector(0, 0, -1)}

-- without the helper entity: meshes are drawn by hand, lit by what the place around them looks like
local function DrawDirect(pos, ang, parts)
	render.SuppressEngineLighting(true)

	for i, dir in ipairs(Sides) do
		local light = render.ComputeLighting(pos, dir)
		render.SetModelLighting(i - 1, light.x, light.y, light.z)
	end

	for _, p in ipairs(parts) do
		local m = Matrix()
		m:Translate(pos)
		m:Rotate(ang)
		m:Translate(p[2])
		m:Rotate(Angle(p[3].x, p[3].y, p[3].z))
		cam.PushModelMatrix(m)

		for _, piece in ipairs(CAGM.GetModel(p[1])) do
			render.SetMaterial(piece.Material)
			piece.Mesh:Draw()
		end

		cam.PopModelMatrix()
	end

	render.SuppressEngineLighting(false)
end

-- parts: {model, position, angle as a vector}, in the space given by pos and ang
function CAGM.DrawWeaponParts(pos, ang, parts)
	if IsValid(Prop) and Prop.DrawParts then Prop:DrawParts(pos, ang, parts) else DrawDirect(pos, ang, parts) end
end
