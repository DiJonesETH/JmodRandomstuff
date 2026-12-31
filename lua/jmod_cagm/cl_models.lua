-- CAGM: procedural models.
-- All geometry is authored here and drawn through ENT:GetRenderMesh(), so it gets normal model lighting.
-- Mesh space: X = forward, Y = left, Z = up, origin = center of the collision box.
-- The file only touches engine functions inside CAGM.DrawParts and friends, so tools/ can run it offline.
local CAGM = JMod.CAGM
CAGM.Models = CAGM.Models or {}
local TEX_SCALE = 32 -- units covered by one repeat of a tiling texture
local pi, sin, cos, sqrt, abs, max, min = math.pi, math.sin, math.cos, math.sqrt, math.abs, math.max, math.min

-- regions of the decals atlas: x, y, w, h (fractions)
CAGM.DecalRects = {
	gnss = {0, 0, .5, .125},
	tvir = {.5, 0, .5, .125},
	sarh = {0, .125, .5, .125},
	motor = {.5, .125, .5, .125},
	hazard = {0, .25, .5, .0625},
	stripe = {0, .3125, .5, .0625},
	rwr = {.5, .25, .25, .125},
	cm = {.75, .25, .25, .125},
	vent = {0, .375, .25, .125},
	ports = {.25, .375, .25, .125},
	keys = {.5, .375, .5, .25},
	tubes = {0, .5, .5, .25},
	terminal = {.5, .625, .5, .125},
	radar = {.5, .75, .5, .125},
	bezel = {0, .75, .5, .25},
	arrow = {.5, .875, .25, .125},
	data = {.75, .875, .25, .125}
}

---------------------------------------------------------------- builder
local B = {}
B.__index = B

local function V(x, y, z) return {x, y, z} end
local function sub(a, b) return {a[1] - b[1], a[2] - b[2], a[3] - b[3]} end
local function cross(a, b) return {a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1]} end
local function norm(a)
	local l = sqrt(a[1] ^ 2 + a[2] ^ 2 + a[3] ^ 2)
	if l < 1e-9 then return {0, 0, 1} end
	return {a[1] / l, a[2] / l, a[3] / l}
end

local function NewBuilder() return setmetatable({mats = {}}, B) end

function B:list(mat)
	local l = self.mats[mat]
	if not l then l = {} self.mats[mat] = l end
	return l
end

-- triangle, normals point to the viewer; winding is clockwise as seen from outside
function B:tri(mat, a, b, c, na, nb, nc, uva, uvb, uvc)
	local fn = norm(cross(sub(b, a), sub(c, a)))
	na, nb, nc = na or fn, nb or fn, nc or fn
	local function uv(p)
		local x, y, z = abs(fn[1]), abs(fn[2]), abs(fn[3])
		if z >= x and z >= y then return {p[1] / TEX_SCALE, p[2] / TEX_SCALE} end
		if y >= x then return {p[1] / TEX_SCALE, -p[3] / TEX_SCALE} end
		return {p[2] / TEX_SCALE, -p[3] / TEX_SCALE}
	end
	local l = self:list(mat)
	l[#l + 1] = {a, na, uva or uv(a)}
	l[#l + 1] = {c, nc, uvc or uv(c)}
	l[#l + 1] = {b, nb, uvb or uv(b)}
end

function B:quad(mat, a, b, c, d) -- counter-clockwise seen from outside
	self:tri(mat, a, b, c)
	self:tri(mat, a, c, d)
end

function B:box(mat, x0, y0, z0, x1, y1, z1)
	local p = {V(x0, y0, z0), V(x1, y0, z0), V(x1, y1, z0), V(x0, y1, z0), V(x0, y0, z1), V(x1, y0, z1), V(x1, y1, z1), V(x0, y1, z1)}
	self:quad(mat, p[4], p[3], p[2], p[1])
	self:quad(mat, p[5], p[6], p[7], p[8])
	self:quad(mat, p[1], p[2], p[6], p[5])
	self:quad(mat, p[3], p[4], p[8], p[7])
	self:quad(mat, p[2], p[3], p[7], p[6])
	self:quad(mat, p[4], p[1], p[5], p[8])
end

-- loft along X through chamfered rectangles {x, halfWidth, z0, z1, chamfer}
function B:loft(mat, secs, capMat)
	local rings = {}
	for i, s in ipairs(secs) do
		local x, w, z0, z1, c = s[1], s[2], s[3], s[4], s[5]
		rings[i] = {V(x, -w + c, z0), V(x, w - c, z0), V(x, w, z0 + c), V(x, w, z1 - c), V(x, w - c, z1), V(x, -w + c, z1), V(x, -w, z1 - c), V(x, -w, z0 + c)}
	end
	for i = 1, #rings - 1 do
		local r, s = rings[i], rings[i + 1] -- s has the greater x
		for j = 1, 8 do
			local k = j % 8 + 1
			self:quad(mat, r[k], s[k], s[j], r[j])
		end
	end
	local f, l = rings[1], rings[#rings]
	for j = 2, 7 do
		self:tri(capMat or mat, f[1], f[j + 1], f[j])
		self:tri(capMat or mat, l[1], l[j], l[j + 1])
	end
end

local Axes = {
	x = function(o, a, r, t) return V(o[1] + a, o[2] + r * cos(t), o[3] + r * sin(t)) end,
	y = function(o, a, r, t) return V(o[1] + r * sin(t), o[2] + a, o[3] + r * cos(t)) end,
	z = function(o, a, r, t) return V(o[1] + r * cos(t), o[2] + r * sin(t), o[3] + a) end
}

-- surface of revolution, profile = {{a, r}, ...} with ascending a: smooth around the axis.
-- opts.flip turns the surface inside out (dishes, nozzles)
function B:revolve(mat, axis, o, profile, segs, opts)
	opts = opts or {}
	local P, zero = Axes[axis], V(0, 0, 0)
	local a0, a1 = opts.from or 0, opts.to or 2 * pi
	for i = 1, #profile - 1 do
		local p, q = profile[i], profile[i + 1]
		local da, dr = q[1] - p[1], q[2] - p[2]
		local l = sqrt(da * da + dr * dr)
		if l > 1e-6 then
			local na, nr = -dr / l, da / l
			if opts.flip then na, nr = -na, -nr end
			for s = 0, segs - 1 do
				local t0, t1 = a0 + (a1 - a0) * s / segs, a0 + (a1 - a0) * (s + 1) / segs
				local A, Bb, C, D = P(o, p[1], p[2], t0), P(o, p[1], p[2], t1), P(o, q[1], q[2], t1), P(o, q[1], q[2], t0)
				local n0, n1 = P(zero, na, nr, t0), P(zero, na, nr, t1)
				local r = max(p[2], q[2])
				local u0, u1 = r * t0 / TEX_SCALE, r * t1 / TEX_SCALE
				local v0, v1 = p[1] / TEX_SCALE, q[1] / TEX_SCALE
				local function add(a, na_, ua, b, nb_, ub, c, nc_, uc)
					if opts.flip then
						self:tri(mat, a, c, b, na_, nc_, nb_, ua, uc, ub)
					else
						self:tri(mat, a, b, c, na_, nb_, nc_, ua, ub, uc)
					end
				end
				if p[2] > 1e-6 then add(A, n0, {u0, v0}, Bb, n1, {u1, v0}, C, n1, {u1, v1}) end
				if q[2] > 1e-6 then add(A, n0, {u0, v0}, C, n1, {u1, v1}, D, n0, {u0, v1}) end
			end
		end
	end
end

function B:cyl(mat, axis, o, a0, a1, r0, r1, segs)
	self:revolve(mat, axis, o, {{a0, 0}, {a0, r0}, {a1, r1 or r0}, {a1, 0}}, segs or 16)
end

function B:sphere(mat, axis, o, r, segs, from, to)
	local prof, n = {}, 8
	from, to = from or -1, to or 1
	for i = 0, n do
		local a = -pi / 2 + pi * i / n
		local s = sin(a)
		if s >= from - 1e-6 and s <= to + 1e-6 then prof[#prof + 1] = {s * r, max(cos(a) * r, 0)} end
	end
	self:revolve(mat, axis, o, prof, segs or 16)
end

-- flat lifting surface in the XY plane with a diamond section. Root at o, spanning along dir (+1 = +Y).
-- rootChord/tipChord along X, sweep = how far the tip is shifted back
function B:wing(mat, o, span, rootChord, tipChord, sweep, thick, up)
	local tipX = -sweep
	local function P(x, s, t)
		if up then return V(o[1] + x, o[2] + t, o[3] + s) end
		return V(o[1] + x, o[2] + s, o[3] + t)
	end
	local t0, t1 = thick / 2, thick / 4
	local rl, rm, rt = P(rootChord / 2, 0, 0), {P(rootChord * .15, 0, t0), P(rootChord * .15, 0, -t0)}, P(-rootChord / 2, 0, 0)
	local tl, tm, tt = P(tipX + tipChord / 2, span, 0), {P(tipX + tipChord * .15, span, t1), P(tipX + tipChord * .15, span, -t1)}, P(tipX - tipChord / 2, span, 0)
	local function q(a, b, c, d, s)
		local n = norm(cross(sub(b, a), sub(c, a)))
		local comp = up and n[2] or n[3]
		if comp * s < 0 then self:quad(mat, d, c, b, a) else self:quad(mat, a, b, c, d) end
	end
	q(rl, tl, tm[1], rm[1], 1)
	q(rm[1], tm[1], tt, rt, 1)
	q(rl, tl, tm[2], rm[2], -1)
	q(rm[2], tm[2], tt, rt, -1)
	-- tip and root caps (drawn two sided)
	self:tri(mat, tl, tt, tm[1]) self:tri(mat, tl, tm[2], tt)
	self:tri(mat, rl, rm[1], rt) self:tri(mat, rl, rt, rm[2])
end

-- decal quad: center c, half vectors along texture right / texture up
function B:decal(name, c, right, up)
	local r = CAGM.DecalRects[name]
	local function P(a, b) return V(c[1] + right[1] * a + up[1] * b, c[2] + right[2] * a + up[2] * b, c[3] + right[3] * a + up[3] * b) end
	local pad = 1 / 1024
	local u0, v0, u1, v1 = r[1] + pad, r[2] + pad, r[1] + r[3] - pad, r[2] + r[4] - pad
	local a, b, c_, d = P(-1, -1), P(1, -1), P(1, 1), P(-1, 1)
	self:tri("decals", a, b, c_, nil, nil, nil, {u0, v1}, {u1, v1}, {u1, v0})
	self:tri("decals", a, c_, d, nil, nil, nil, {u0, v1}, {u1, v0}, {u0, v0})
end

function B:bolts(axis, pts, r, h)
	for _, p in ipairs(pts) do self:cyl("metal_bare", axis, p, 0, h or .25, r or .3, nil, 6) end
end

---------------------------------------------------------------- CAGM modules
CAGM.WingPivot = {
	gnss = {{5, 3.6, 3.0}, {5, -3.6, 3.0}},
	tvir = {{5, 3.6, 3.0}, {5, -3.6, 3.0}},
	sarh = {{0, 4.2, 1.2}, {0, -4.2, 1.2}}
}
CAGM.SeekerPos = {gnss = {21, 0, 3.6}, tvir = {25.5, 0, .4}, sarh = {23, 0, .2}}

local function ModuleBody(b, paint)
	-- saddle that rests on the bomb
	b:box("metal_dark", -19, -4.6, -5, 17, 4.6, -4.1)
	b:box("rubber", -15, -5, -5, -11.5, 5, -3.4)
	b:box("rubber", 9.5, -5, -5, 13, 5, -3.4)
	-- strap lugs
	for _, x in ipairs({-13.25, 11.25}) do
		for s = -1, 1, 2 do
			b:box("metal_bare", x - 1.4, s * 5.6 - .8, -4.8, x + 1.4, s * 5.6 + .8, -2.6)
			b:cyl("metal_dark", "x", {x, s * 5.6, -2.7}, -1.7, 1.7, .5, nil, 8)
		end
	end
	-- access panels, bolts, connector
	b:box("metal_dark", -17, -2.6, 2.45, -9.5, 2.6, 2.75)
	b:bolts("z", {{-16.4, -2.1, 2.75}, {-16.4, 2.1, 2.75}, {-10.1, -2.1, 2.75}, {-10.1, 2.1, 2.75}})
	b:cyl("metal_bare", "z", {-13.25, 0, 2.7}, 0, .9, 1.1, nil, 12)
	b:cyl("rubber", "z", {-13.25, 0, 3.3}, 0, .5, .8, nil, 12)
	-- motor socket at the back
	b:cyl("metal_dark", "x", {-22.6, 0, 0}, -1.2, .8, 3.3, 3.5, 20)
	b:cyl("metal_bare", "x", {-23.6, 0, 0}, -.5, .2, 1.4, nil, 12)
	-- fixed tail fins
	for s = -1, 1, 2 do
		b:wing(paint, {-18.6, s * 4.4, .4}, s * 4.4, 5.4, 3, 1.6, .5)
	end
end

local function WingBox(b)
	-- turntable the wings swing on
	b:box("metal_dark", -.5, -4.6, 2.3, 8.6, 4.6, 2.75)
	for s = -1, 1, 2 do
		b:cyl("metal_bare", "z", {5, s * 3.6, 2.6}, 0, 1.15, 1.25, nil, 14)
		b:cyl("metal_dark", "z", {5, s * 3.6, 3.7}, 0, .2, .6, nil, 6)
	end
end

CAGM.Models.gnss = function()
	local b = NewBuilder()
	b:loft("paint_olive", {{-22, 4.2, -4.2, 2.0, 1.2}, {-19, 5, -4.2, 2.5, 1.2}, {13, 5, -4.2, 2.5, 1.2}, {19, 4.2, -4.0, 2.1, 1.3}, {23.5, 2.2, -2.9, .4, .9}}, "metal_dark")
	ModuleBody(b, "paint_olive")
	WingBox(b)
	-- satellite antenna dome
	b:cyl("metal_dark", "z", {-5, 0, 2.3}, 0, .5, 2.5, nil, 20)
	b:revolve("radome", "z", {-5, 0, 2.8}, {{0, 2.2}, {.5, 2.1}, {.95, 1.5}, {1.2, .6}, {1.25, 0}}, 20)
	-- star tracker / landmark optic in a small hood
	b:loft("metal_dark", {{12.5, 1.6, 2.2, 3.2, .4}, {15, 2.1, 2.0, 5.2, .6}, {20.4, 2.1, 1.5, 5.3, .6}}, "metal_dark")
	b:cyl("metal_bare", "x", {20.3, 0, 3.6}, 0, .7, 1.45, nil, 20)
	b:sphere("glass", "x", {20.2, 0, 3.6}, 1.3, 20, 0, 1)
	b:decal("gnss", {-3.5, -5.04, -.9}, {8.5, 0, 0}, {0, 0, 1.6})
	b:decal("gnss", {-3.5, 5.04, -.9}, {-8.5, 0, 0}, {0, 0, 1.6})
	b:decal("stripe", {-17.2, -5.05, -.9}, {1.8, 0, 0}, {0, 0, 2.2})
	b:decal("stripe", {-17.2, 5.05, -.9}, {-1.8, 0, 0}, {0, 0, 2.2})
	b:decal("ports", {10, -5.05, -.9}, {2.6, 0, 0}, {0, 0, 1.3})
	b:decal("arrow", {10, 5.05, -.9}, {-2.6, 0, 0}, {0, 0, 1.3})
	return b.mats
end

CAGM.Models.tvir = function()
	local b = NewBuilder()
	b:loft("paint_gray", {{-22, 4.2, -4.2, 2.0, 1.2}, {-19, 5, -4.2, 2.5, 1.2}, {15, 5, -4.2, 2.5, 1.2}, {20.5, 4.4, -3.8, 2.4, 1.6}}, "metal_dark")
	ModuleBody(b, "paint_gray")
	WingBox(b)
	-- gimbal fork
	b:cyl("metal_dark", "x", {20, 0, -.4}, 0, 2.2, 3.5, 3.9, 24)
	for s = -1, 1, 2 do
		b:box("metal_dark", 21.5, s * 3.9 - .45, -2, 27, s * 3.9 + .45, 2)
		b:cyl("metal_bare", "y", {25.5, s * 4.4, .4}, -.3, .3, 1.2, nil, 12)
	end
	-- cryo bottle
	b:cyl("metal_bare", "x", {0, 0, 3.4}, -8.5, -1.2, 1.2, nil, 16)
	b:sphere("metal_bare", "x", {-1.2, 0, 3.4}, 1.2, 16, 0, 1)
	b:decal("tvir", {-3.5, -5.04, -.9}, {8.5, 0, 0}, {0, 0, 1.6})
	b:decal("tvir", {-3.5, 5.04, -.9}, {-8.5, 0, 0}, {0, 0, 1.6})
	b:decal("stripe", {-17.2, -5.05, -.9}, {1.8, 0, 0}, {0, 0, 2.2})
	b:decal("stripe", {-17.2, 5.05, -.9}, {-1.8, 0, 0}, {0, 0, 2.2})
	b:decal("vent", {11, -5.05, -.9}, {2.6, 0, 0}, {0, 0, 1.3})
	b:decal("arrow", {11, 5.05, -.9}, {-2.6, 0, 0}, {0, 0, 1.3})
	return b.mats
end

-- the gimballed eyeball, origin at its own center
CAGM.Models.tvir_eye = function()
	local b = NewBuilder()
	b:sphere("metal_dark", "x", {0, 0, 0}, 3.4, 24, -1, .85)
	b:cyl("metal_bare", "x", {0, 1.1, .5}, 2.4, 3.25, 1.75, 1.6, 20)
	b:sphere("glass", "x", {2.4, 1.1, .5}, 1.4, 20, 0, 1)
	b:cyl("metal_bare", "x", {0, -1.7, -.2}, 2.3, 3.05, 1.0, .9, 16)
	b:sphere("glass_ir", "x", {2.4, -1.7, -.2}, .8, 16, 0, 1)
	b:cyl("rubber", "x", {0, -.6, -2}, 2.0, 2.75, .5, nil, 10)
	return b.mats
end

CAGM.Models.sarh = function()
	local b = NewBuilder()
	b:loft("paint_white", {{-22, 4.2, -4.2, 2.6, 1.6}, {-19, 4.8, -4.4, 3.4, 1.9}, {10, 4.8, -4.4, 3.4, 1.9}, {15, 4.2, -3.8, 3.4, 1.9}}, "metal_dark")
	ModuleBody(b, "paint_white")
	-- radome
	b:cyl("metal_dark", "x", {14.6, 0, -.1}, 0, 1.2, 3.9, 3.9, 24)
	b:revolve("radome", "x", {15.8, 0, -.1}, {{0, 3.8}, {2.5, 3.55}, {5, 3}, {7.5, 2.1}, {9.5, 1.1}, {10.6, 0}}, 24)
	b:cyl("metal_bare", "x", {26, 0, -.1}, 0, 1.6, .28, .1, 8)
	-- small boresight optic under a hood
	b:loft("metal_dark", {{6.5, 1, 3.2, 3.6, .2}, {8.5, 1.3, 3.0, 5, .4}, {12.6, 1.3, 2.8, 5, .4}}, "metal_dark")
	b:sphere("glass", "x", {12.4, 0, 3.95}, .95, 16, 0, 1)
	-- rear reference antennas
	for s = -1, 1, 2 do
		b:cyl("radome", "x", {-16, s * 2.6, 3.2}, -3.5, 2.5, .55, .35, 10)
	end
	for i = 0, 1 do b:cyl("metal_dark", "y", {0, i == 0 and 4.6 or -4.6, 1.2}, -.35, .35, 1.6, nil, 14) end
	b:decal("sarh", {-8.5, -4.84, -1}, {6.4, 0, 0}, {0, 0, 1.2})
	b:decal("sarh", {-8.5, 4.84, -1}, {-6.4, 0, 0}, {0, 0, 1.2})
	b:decal("hazard", {-17.6, -4.85, -1}, {1.4, 0, 0}, {0, 0, 1.9})
	b:decal("hazard", {-17.6, 4.85, -1}, {-1.4, 0, 0}, {0, 0, 1.9})
	b:decal("ports", {7, -4.85, -1}, {2.2, 0, 0}, {0, 0, 1.1})
	b:decal("arrow", {7, 4.85, -1}, {-2.2, 0, 0}, {0, 0, 1.1})
	return b.mats
end

-- wings have their pivot at the origin and are authored deployed, spanning +Y
local function LongWing(paint)
	return function()
		local b = NewBuilder()
		b:cyl("metal_bare", "z", {0, 0, 0}, -.25, .5, 1.1, nil, 14)
		b:wing(paint, {-1, .6, .15}, 26, 5.6, 3.6, 3, .7)
		b:wing("metal_dark", {-3.6, 8, .15}, 14, 1.1, .9, 1.6, .75) -- flaperon
		return b.mats
	end
end
CAGM.Models.gnss_wing = LongWing("paint_olive")
CAGM.Models.tvir_wing = LongWing("paint_gray")
CAGM.Models.sarh_wing = function()
	local b = NewBuilder()
	b:cyl("metal_bare", "y", {0, 0, 0}, -.2, .8, 1.2, nil, 14)
	b:wing("paint_white", {-1, .4, 0}, 9.5, 11, 4.5, 3.6, .8)
	return b.mats
end

-- metal band around a bomb, radius baked in
CAGM.BandModel = function(radius)
	local b, w, segs = NewBuilder(), 1.1, 32
	b:revolve("metal_bare", "x", {0, 0, 0}, {{-w, radius}, {-w, radius + .35}, {w, radius + .35}, {w, radius}}, segs)
	b:box("metal_dark", -w - .2, -1.3, -radius - 1.1, w + .2, 1.3, -radius)
	return b.mats
end

---------------------------------------------------------------- motors, terminals, defensive gear
-- thrust axis is Z like the stock rocket motor, nozzle down
CAGM.Models.motor_he = function()
	local b = NewBuilder()
	b:revolve("paint_white", "z", {0, 0, 0}, {{-9, 0}, {-9, 5.4}, {-8.4, 5.9}, {9.6, 5.9}, {10.4, 5.4}, {10.4, 0}}, 28)
	b:cyl("metal_dark", "z", {0, 0, 10.3}, 0, 1.6, 3.4, 3.2, 20)
	b:cyl("metal_bare", "z", {0, 0, 11.9}, 0, .6, 1.4, nil, 12)
	for _, z in ipairs({-7.6, 7.8}) do b:cyl("metal_dark", "z", {0, 0, z}, 0, 1.3, 6.15, nil, 28) end
	-- bell nozzle
	b:revolve("metal_dark", "z", {0, 0, 0}, {{-14.6, 4.9}, {-13, 4.4}, {-11, 3.2}, {-9, 2.2}}, 24)
	b:revolve("scorched", "z", {0, 0, 0}, {{-14.6, 4.7}, {-13, 4.2}, {-11, 3.0}, {-9.4, 1.8}, {-9.3, 0}}, 24, {flip = true})
	for i = 0, 3 do
		local a = pi / 4 + i * pi / 2
		local c, s = cos(a), sin(a)
		local function P(r, z, t) return V(c * r - s * t, s * r + c * t, z) end
		local A, Bb, C, D = {5.7, -1}, {9.6, -7.5}, {9.6, -10.5}, {5.7, -9}
		for side = -1, 1, 2 do
			local t = .3 * side
			local a_, b_, c_, d_ = P(A[1], A[2], t), P(Bb[1], Bb[2], t * .4), P(C[1], C[2], t * .4), P(D[1], D[2], t)
			if side < 0 then b:quad("paint_red", a_, d_, c_, b_) else b:quad("paint_red", a_, b_, c_, d_) end
		end
		b:quad("paint_red", P(A[1], A[2], -.3), P(Bb[1], Bb[2], -.12), P(Bb[1], Bb[2], .12), P(A[1], A[2], .3))
	end
	-- wrapped label and hazard ring
	local n = 14
	for k = 0, 1 do
		for i = 0, n - 1 do
			local t0, t1 = k * pi + (i / n - .5) * pi * .8, k * pi + ((i + 1) / n - .5) * pi * .8
			for _, d in ipairs({{"motor", 1.8, 6.0}, {"hazard", -6.1, -4.1}}) do
				local r, R = CAGM.DecalRects[d[1]], 6.02
				local u0, u1, v0, v1 = r[1] + r[3] * i / n, r[1] + r[3] * (i + 1) / n, r[2] + .002, r[2] + r[4] - .002
				local a_, b_ = V(R * cos(t0), R * sin(t0), d[2]), V(R * cos(t1), R * sin(t1), d[2])
				local c_, d_ = V(R * cos(t1), R * sin(t1), d[3]), V(R * cos(t0), R * sin(t0), d[3])
				local n0, n1 = V(cos(t0), sin(t0), 0), V(cos(t1), sin(t1), 0)
				b:tri("decals", a_, b_, c_, n0, n1, n1, {u0, v1}, {u1, v1}, {u1, v0})
				b:tri("decals", a_, c_, d_, n0, n1, n0, {u0, v1}, {u1, v0}, {u0, v0})
			end
		end
	end
	return b.mats
end

-- shared ruggedized console; the screen faces +X and leans back
-- screen quad corners are exported so the entity can draw 3D2D on it
CAGM.ConsoleScreen = {center = {11.05, 0, 9.5}, tilt = 14, w = 24, h = 14}
local function Console(b, paint, label)
	-- side profile extruded along Y
	local prof = {{-15, -17.8}, {17, -17.8}, {17, -4}, {16, -1.6}, {13.2, -.2}, {9, 17}, {7, 17.8}, {-13, 17.8}, {-15, 16}}
	local w = 15
	for i = 1, #prof do
		local p, q = prof[i], prof[i % #prof + 1]
		b:quad(paint, V(p[1], w, p[2]), V(q[1], w, q[2]), V(q[1], -w, q[2]), V(p[1], -w, p[2]))
	end
	for i = 2, #prof - 1 do
		local a, p, q = prof[1], prof[i], prof[i + 1]
		b:tri(paint, V(a[1], -w, a[2]), V(p[1], -w, p[2]), V(q[1], -w, q[2]))
		b:tri(paint, V(a[1], w, a[2]), V(q[1], w, q[2]), V(p[1], w, p[2]))
	end
	-- corner bumpers and feet
	for sx = -1, 1, 2 do
		for sy = -1, 1, 2 do
			b:box("rubber", sx * 14.8 + (sx > 0 and 1.2 or 0) - 1.4, sy * 14.4 - 1.2, -17.9, sx * 14.8 + (sx > 0 and 1.2 or 0) + 1.4, sy * 14.4 + 1.2, -13.5)
		end
	end
	-- keyboard shelf
	b:box("metal_dark", 9.5, -13.4, -3.2, 21.5, 13.4, -1.6)
	b:decal("keys", {15.6, 0, -1.55}, {0, 11.8, 0}, {-5.2, 0, 0})
	-- side handles
	for s = -1, 1, 2 do
		b:box("metal_bare", -8, s * 16.2 - .5, 5, 4, s * 16.2 + .5, 6.2)
		b:box("metal_bare", -8, s * 15.6 - .9, 5, -6.8, s * 15.6 + .9, 6.2)
		b:box("metal_bare", 2.8, s * 15.6 - .9, 5, 4, s * 15.6 + .9, 6.2)
		b:decal("vent", {-3, s * 15.05, -8}, {-7 * s, 0, 0}, {0, 0, 3.5})
	end
	b:decal(label, {17.05, 0, -8.5}, {0, 12, 0}, {0, 0, 3})
	b:decal("hazard", {17.05, 0, -14.6}, {0, 12, 0}, {0, 0, 1.1})
	b:decal("ports", {-15.05, 0, 4}, {0, -8, 0}, {0, 0, 4})
	b:decal("vent", {-15.05, 0, -8}, {0, -10, 0}, {0, 0, 5})
	-- screen frame
	local S, t = CAGM.ConsoleScreen, 14 * pi / 180
	local up = V(-sin(t), 0, cos(t))
	local c = S.center
	b:decal("bezel", {c[1] - .02, c[2], c[3]}, {0, S.w / 2 + 1.4, 0}, {up[1] * (S.h / 2 + 1.1), 0, up[3] * (S.h / 2 + 1.1)})
	local visor = {c[1] + up[1] * (S.h / 2 + 1), c[3] + up[3] * (S.h / 2 + 1)}
	b:box("metal_dark", visor[1] - 1.5, -13.6, visor[2], visor[1] + 3.6, 13.6, visor[2] + .6)
end

CAGM.Models.terminal = function()
	local b = NewBuilder()
	Console(b, "paint_olive", "terminal")
	-- satellite antenna on a stub mast
	b:cyl("metal_dark", "z", {-9, 9, 17.8}, 0, 3, 1.3, nil, 12)
	b:cyl("metal_bare", "z", {-9, 9, 20.8}, 0, 3.4, .6, nil, 8)
	b:cyl("metal_dark", "z", {-9, 9, 24.2}, 0, .8, 4.2, nil, 24)
	b:revolve("radome", "z", {-9, 9, 25}, {{0, 4}, {1.4, 3.7}, {2.6, 2.7}, {3.3, 1.3}, {3.5, 0}}, 24)
	-- upload cradle for the module
	b:box("metal_dark", -12.5, -12.5, 17.8, 3, -1, 18.5)
	b:box("rubber", -12.5, -12.5, 18.5, -10.8, -1, 20)
	b:box("rubber", 1.3, -12.5, 18.5, 3, -1, 20)
	b:cyl("rubber", "z", {-4.6, -6.7, 18.5}, 0, .5, 2.4, nil, 16)
	return b.mats
end

CAGM.RadarMast = {-4, 0, 24}
CAGM.Models.radar = function()
	local b = NewBuilder()
	Console(b, "paint_gray", "radar")
	b:cyl("metal_dark", "z", {-4, 0, 17.8}, 0, 1.6, 6, nil, 24)
	b:cyl("paint_gray", "z", {-4, 0, 19.4}, 0, 3.6, 3.4, 2.8, 20)
	b:cyl("metal_bare", "z", {-4, 0, 23}, 0, 1, 2.2, nil, 16)
	return b.mats
end

-- rotating head, origin on the mast
CAGM.Models.radar_head = function()
	local b = NewBuilder()
	b:cyl("metal_dark", "z", {0, 0, 0}, 0, 3, 2.4, 2, 16)
	b:box("metal_dark", -4, -1.3, 2.4, 1.5, 1.3, 5)
	b:cyl("metal_dark", "y", {0, 0, 9}, -3.2, 3.2, 1.2, nil, 14)
	for s = -1, 1, 2 do b:box("paint_gray", -1.4, s * 2.6 - .4, 2.6, 1.2, s * 2.6 + .4, 9.6) end
	-- parabolic dish looking along +X
	local o, prof, n = {1, 0, 11}, {}, 6
	for i = 0, n do
		local r = 13 * i / n
		prof[#prof + 1] = {r * r / 34, r}
	end
	b:revolve("paint_white", "x", o, prof, 32, {flip = true})
	local back = {}
	for i = 1, #prof do back[i] = {prof[i][1] - .35, prof[i][2]} end
	b:revolve("paint_gray", "x", o, back, 32)
	b:revolve("metal_dark", "x", {o[1] + 169 / 34, 0, 11}, {{-.5, 12.9}, {-.5, 13.4}, {.3, 13.4}, {.3, 12.9}}, 32)
	-- feed horn on a tripod
	b:cyl("metal_dark", "x", {o[1], 0, 11}, 9.5, 12, 1.2, .8, 12)
	b:cyl("radome", "x", {o[1], 0, 11}, 9, 9.6, .9, 1.2, 12)
	for i = 0, 2 do
		local a = pi / 2 + i * 2 * pi / 3
		local y, z = cos(a), sin(a)
		local A, Bb = V(o[1] + 4, y * 11.6, 11 + z * 11.6), V(o[1] + 10.5, y * 1, 11 + z * 1)
		local w = .28
		b:quad("metal_bare", V(A[1], A[2] - z * w, A[3] + y * w), V(A[1], A[2] + z * w, A[3] - y * w), V(Bb[1], Bb[2] + z * w, Bb[3] - y * w), V(Bb[1], Bb[2] - z * w, Bb[3] + y * w))
		b:quad("metal_bare", V(A[1] - w, A[2], A[3]), V(A[1] + w, A[2], A[3]), V(Bb[1] + w, Bb[2], Bb[3]), V(Bb[1] - w, Bb[2], Bb[3]))
	end
	-- counterweight
	b:box("metal_dark", -8.5, -4.5, 8, -4, 4.5, 14)
	b:box("metal_bare", -4, -1, 10, 1, 1, 12)
	return b.mats
end

-- RWR: sits on its bottom (-Z), display on top, four spiral antennas
CAGM.RWRScreen = {center = {0, 0, 2.05}, size = 6}
CAGM.Models.rwr = function()
	local b = NewBuilder()
	b:box("rubber", -5.6, -5.6, -5.9, 5.6, 5.6, -5)
	b:loft("paint_gray", {{-4.7, 3.9, -5, 1.4, .8}, {-4.1, 4.6, -5, 2, .8}, {4.1, 4.6, -5, 2, .8}, {4.7, 3.9, -5, 1.4, .8}})
	for i = 0, 3 do
		local a = pi / 4 + i * pi / 2
		local x, y = 5.9 * cos(a), 5.9 * sin(a)
		b:cyl("metal_dark", "z", {x, y, -4.4}, 0, 3.6, 1.7, nil, 16)
		b:revolve("radome", "z", {x, y, -.8}, {{0, 1.5}, {.7, 1.3}, {1.2, .7}, {1.35, 0}}, 16)
	end
	b:cyl("metal_dark", "z", {0, 0, 1.9}, 0, .35, 3.7, 3.5, 28)
	b:decal("rwr", {4.75, 0, -2}, {0, 2.3, 0}, {0, 0, 1.15})
	b:decal("ports", {-4.75, 0, -2}, {0, -2.3, 0}, {0, 0, 1.15})
	return b.mats
end

-- countermeasure dispenser: long axis X, tubes look up and to both sides
CAGM.Models.launcher = function()
	local b = NewBuilder()
	b:box("rubber", -11.4, -5.4, -5.9, 11.4, 5.4, -5.1)
	b:loft("paint_olive", {{-11.8, 4.8, -5.1, 3, 1}, {-11, 5.6, -5.1, 3.6, 1}, {11, 5.6, -5.1, 3.6, 1}, {11.8, 4.8, -5.1, 3, 1}})
	b:box("metal_dark", -10.4, -4.6, 3.5, 10.4, 4.6, 4)
	for ix = 0, 5 do
		for iy = 0, 2 do
			local o = {-8.5 + ix * 3.4, -2.9 + iy * 2.9, 0}
			local flare = ix < 3
			b:revolve("metal_bare", "z", o, {{4, 1.25}, {4.9, 1.25}, {4.9, 1.05}}, 14)
			b:revolve(flare and "paint_red" or "metal_bare", "z", o, {{4.55, 1.05}, {4.55, 0}}, 14)
		end
	end
	b:box("metal_dark", -.15, -4.6, 4, .15, 4.6, 5)
	b:decal("cm", {-5.5, -5.65, -1}, {4.4, 0, 0}, {0, 0, 2.1})
	b:decal("hazard", {5.5, -5.65, -1}, {4.4, 0, 0}, {0, 0, 1.2})
	b:decal("cm", {5.5, 5.65, -1}, {-4.4, 0, 0}, {0, 0, 2.1})
	b:decal("hazard", {-5.5, 5.65, -1}, {-4.4, 0, 0}, {0, 0, 1.2})
	b:decal("ports", {11.85, 0, -1}, {0, 3.4, 0}, {0, 0, 1.6})
	return b.mats
end

---------------------------------------------------------------- engine side
local MeshCache, MatCache = {}, {}

local function GetMat(name)
	MatCache[name] = MatCache[name] or Material("models/jmod_cagm/" .. name)
	return MatCache[name]
end

local function Compile(mats)
	local out = {}
	for mat, verts in pairs(mats) do
		local tab = {}
		for i, v in ipairs(verts) do
			tab[i] = {
				pos = Vector(v[1][1], v[1][2], v[1][3]),
				normal = Vector(v[2][1], v[2][2], v[2][3]),
				u = v[3][1],
				v = v[3][2]
			}
		end
		local msh = Mesh(GetMat(mat))
		msh:BuildFromTriangles(tab)
		out[#out + 1] = {Mesh = msh, Material = GetMat(mat)}
	end
	return out
end

function CAGM.GetModel(name)
	if not MeshCache[name] then MeshCache[name] = Compile(CAGM.Models[name]()) end
	return MeshCache[name]
end

function CAGM.GetBand(radius)
	radius = math.Round(radius * 2) / 2
	local key = "band" .. radius
	if not MeshCache[key] then MeshCache[key] = Compile(CAGM.BandModel(radius)) end
	return MeshCache[key]
end

-- draws a compiled model on a scripted entity with entity-local matrix `mtx`
function CAGM.DrawPart(ent, model, mtx)
	for _, piece in ipairs(model) do
		ent.CAGM_RenderMesh = {Mesh = piece.Mesh, Material = piece.Material, Matrix = mtx}
		ent:DrawModel()
	end
	ent.CAGM_RenderMesh = nil
end

-- mixin for scripted entities that use procedural models
function CAGM.SetupRender(ENT)
	function ENT:GetRenderMesh()
		return self.CAGM_RenderMesh
	end
end

-- matrix that puts mesh space onto the collision box center.
-- yaw turns mesh +X towards entity +Y (the long side of the blocks used for collision)
function CAGM.BaseMatrix(ent, yaw, scale)
	local m = Matrix()
	m:Translate(ent:OBBCenter())
	if yaw and yaw ~= 0 then m:Rotate(Angle(0, yaw, 0)) end
	if scale and scale ~= 1 then m:Scale(Vector(scale, scale, scale)) end
	return m
end

function CAGM.SubMatrix(base, pos, ang)
	local m = Matrix()
	m:Set(base)
	m:Translate(Vector(pos[1], pos[2], pos[3]))
	if ang then m:Rotate(ang) end
	return m
end
