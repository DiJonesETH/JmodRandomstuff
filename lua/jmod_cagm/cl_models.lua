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
	data = {.75, .875, .25, .125},
	-- second atlas
	laser = {0, 0, .5, .125, "decals2"},
	irterm = {.5, 0, .5, .125, "decals2"},
	tvterm = {0, .125, .5, .125, "decals2"},
	ircm = {.5, .125, .25, .125, "decals2"},
	smoke = {.75, .125, .25, .125, "decals2"},
	rocket_sarh = {0, .25, .5, .0625, "decals2"},
	rocket_arh = {.5, .25, .5, .0625, "decals2"},
	rocket_ir = {0, .3125, .5, .0625, "decals2"},
	designator = {.5, .3125, .5, .0625, "decals2"},
	ramjet = {0, .375, .5, .0625, "decals2"},
	piston = {.5, .375, .5, .0625, "decals2"},
	turbojet = {0, .4375, .5, .0625, "decals2"},
	launcher = {.5, .4375, .5, .0625, "decals2"},
	manpad = {0, .5, .5, .0625, "decals2"},
	phased = {.5, .5, .5, .125, "decals2"}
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
CAGM.NewBuilder = NewBuilder

function B:list(mat)
	local l = self.mats[mat]
	if not l then l = {} self.mats[mat] = l end
	return l
end

-- triangle, normals point to the viewer; winding is clockwise as seen from outside
function B:tri(mat, a, b, c, na, nb, nc, uva, uvb, uvc)
	local fn = norm(cross(sub(b, a), sub(c, a)))
	na, nb, nc = na or fn, nb or fn, nc or fn
	local size = self.tex or TEX_SCALE -- big things need a coarser pattern
	local function uv(p)
		local x, y, z = abs(fn[1]), abs(fn[2]), abs(fn[3])
		if z >= x and z >= y then return {p[1] / size, p[2] / size} end
		if y >= x then return {p[1] / size, -p[3] / size} end
		return {p[2] / size, -p[3] / size}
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
	self:tri(r[5] or "decals", a, b, c_, nil, nil, nil, {u0, v1}, {u1, v1}, {u1, v0})
	self:tri(r[5] or "decals", a, c_, d, nil, nil, nil, {u0, v1}, {u1, v0}, {u0, v0})
end

-- label bent around a body along X, on both sides. half: half of the angle it covers
function B:wrapX(name, x0, x1, R, half)
	local r, n = CAGM.DecalRects[name], 6
	local mat = r[5] or "decals"

	for side = 0, 1 do
		for i = 0, n - 1 do
			-- k0/k1 run from the lower to the upper edge
			local k0, k1 = i / n, (i + 1) / n
			local t0, t1 = (k0 * 2 - 1) * half, (k1 * 2 - 1) * half
			if side == 1 then t0, t1 = pi - t0, pi - t1 end
			local v0, v1 = r[2] + r[4] * (1 - k0), r[2] + r[4] * (1 - k1)
			-- text runs to the right for whoever looks at this side
			local xl, xr = side == 0 and x1 or x0, side == 0 and x0 or x1
			local function P(x, t) return V(x, R * cos(t), R * sin(t)) end
			local n0, n1 = V(0, cos(t0), sin(t0)), V(0, cos(t1), sin(t1))
			local a, b, c, d = P(xl, t0), P(xr, t0), P(xr, t1), P(xl, t1)
			local u0, u1 = r[1] + .001, r[1] + r[3] - .001
			self:tri(mat, a, b, c, n0, n0, n1, {u0, v0}, {u1, v0}, {u1, v1})
			self:tri(mat, a, c, d, n0, n1, n1, {u0, v0}, {u1, v1}, {u0, v1})
		end
	end
end

-- flat fin on a body along X. pts: outline {x, r}, counter-clockwise when x points right and r up; ang: around the body
function B:fin(mat, pts, ang, thick)
	local c, s, h = cos(ang), sin(ang), thick / 2
	local function P(p, t) return V(p[1], c * p[2] - s * t, s * p[2] + c * t) end

	for i = 2, #pts - 1 do
		self:tri(mat, P(pts[1], -h), P(pts[i], -h), P(pts[i + 1], -h))
		self:tri(mat, P(pts[1], h), P(pts[i + 1], h), P(pts[i], h))
	end

	for i = 1, #pts do
		local p, q = pts[i], pts[i % #pts + 1]
		self:quad(mat, P(p, h), P(p, -h), P(q, -h), P(q, h))
	end
end

function B:fins(mat, pts, thick, offset)
	for i = 0, 3 do self:fin(mat, pts, (offset or pi / 4) + i * pi / 2, thick) end
end

function B:scale(k)
	for _, l in pairs(self.mats) do
		for _, v in ipairs(l) do
			v[1] = {v[1][1] * k, v[1][2] * k, v[1][3] * k}
		end
	end
end

-- round bar between any two points, smooth around its axis, with flat ends
function B:tube(mat, a, b, r0, r1, segs)
	segs = segs or 12
	local d = norm(sub(b, a))
	local u = norm(cross(d, abs(d[3]) < .9 and V(0, 0, 1) or V(1, 0, 0)))
	local v = cross(d, u)
	local function N(t) return V(u[1] * cos(t) + v[1] * sin(t), u[2] * cos(t) + v[2] * sin(t), u[3] * cos(t) + v[3] * sin(t)) end
	local function P(o, n, r) return V(o[1] + n[1] * r, o[2] + n[2] * r, o[3] + n[3] * r) end
	for i = 0, segs - 1 do
		local n0, n1 = N(2 * pi * i / segs), N(2 * pi * (i + 1) / segs)
		local A, Bb, C, D = P(a, n0, r0), P(a, n1, r0), P(b, n1, r1), P(b, n0, r1)
		self:tri(mat, A, Bb, C, n0, n1, n1)
		self:tri(mat, A, C, D, n0, n1, n0)
		self:tri(mat, a, Bb, A)
		self:tri(mat, b, D, C)
	end
end

-- copies another builder's triangles, moved by o
function B:add(other, o)
	for mat, verts in pairs(other.mats) do
		local l = self:list(mat)
		for _, v in ipairs(verts) do l[#l + 1] = {V(v[1][1] + o[1], v[1][2] + o[2], v[1][3] + o[3]), v[2], v[3]} end
	end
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
	b:scale(.82) -- as thick as the CAGM SARH body, so that both share one axis
	return b.mats
end

-- ramjet pod: open intake with a shock cone, pylon towards the bomb (-Z)
CAGM.Models.ramjet = function()
	local b = NewBuilder()
	local o = {0, 0, .6}
	b:revolve("paint_gray", "x", o, {{-17, 3.9}, {-14, 4.6}, {13, 4.6}, {19, 4.0}, {22, 3.5}}, 28)
	-- intake: lip, duct and cone
	b:revolve("metal_bare", "x", o, {{22, 3.5}, {22.5, 3.3}, {22.5, 3.1}}, 28)
	b:revolve("metal_dark", "x", o, {{11, 0}, {11.1, 3.4}, {22.5, 3.1}}, 28, {flip = true})
	b:revolve("metal_bare", "x", o, {{11, 1.7}, {19, 1.7}, {25.5, 0}}, 20)
	-- combustion chamber and nozzle
	b:revolve("metal_dark", "x", o, {{-23.5, 4.1}, {-20, 3.1}, {-17, 3.7}, {-16.8, 3.9}}, 28)
	b:revolve("scorched", "x", o, {{-23.5, 3.9}, {-20, 2.9}, {-15, 3.3}, {-14.9, 0}}, 28, {flip = true})
	b:revolve("metal_dark", "x", o, {{-23.5, 3.9}, {-23.5, 4.1}}, 28, {flip = true})
	for _, x in ipairs({-13.4, 12}) do b:cyl("metal_dark", "x", {x, 0, .6}, -.6, .6, 4.8, nil, 28) end
	-- pylon and strap lugs
	b:box("metal_dark", -13, -1.5, -5, 11, 1.5, -3.6)
	b:box("rubber", -10, -3.4, -5, -6, 3.4, -4.2)
	b:box("rubber", 4, -3.4, -5, 8, 3.4, -4.2)
	-- filler cap on top
	b:cyl("metal_bare", "z", {8, 0, 5}, 0, .7, 1.5, nil, 14)
	b:cyl("paint_red", "z", {8, 0, 5.7}, 0, .5, 1.1, nil, 6)
	-- stabilizers, clear of the bomb
	for _, a in ipairs({pi / 6, pi / 2, pi * 5 / 6}) do
		local f = NewBuilder()
		f:fin("paint_red", {{-16.5, 4}, {-9, 4.4}, {-13.5, 8}, {-17, 8}}, a, .35)
		b:add(f, o)
	end
	local w = NewBuilder()
	w:wrapX("ramjet", -5, 10, 4.63, .33)
	b:add(w, o)
	return b.mats
end

-- 500cc boxer engine on a tall pylon, axle at z = 8 so that the propeller clears the bomb
CAGM.Models.piston = function()
	local b = NewBuilder()
	local o = {0, 0, 8}
	-- pylon
	b:loft("metal_dark", {{-12, 1.6, -5, 5, .4}, {9, 1.6, -5, 5, .4}})
	b:box("rubber", -10, -3.4, -5, -6, 3.4, -4.2)
	b:box("rubber", 4, -3.4, -5, 8, 3.4, -4.2)
	-- crankcase, gearbox, shaft
	b:revolve("metal_bare", "x", o, {{-15, 0}, {-15, 2.6}, {-12, 3.6}, {-11, 4}, {5, 4}, {6.5, 3}, {6.5, 0}}, 22)
	b:cyl("metal_dark", "x", {0, 0, 8}, -20.5, -15, 1.3, 1.9, 14)
	for _, x in ipairs({-11, 4.6}) do b:cyl("metal_dark", "x", {x, 0, 8}, -.35, .35, 4.35, nil, 22) end
	-- two cylinders with cooling fins, heads, spark plugs and exhausts
	for s = -1, 1, 2 do
		local x = s * 1.4 - 3.4 -- boxer cylinders are never exactly opposite
		b:cyl("metal_dark", "y", {x, 0, 8}, math.min(s * 3, s * 10), math.max(s * 3, s * 10), 2.5, nil, 18)
		for i = 0, 6 do b:cyl("metal_bare", "y", {x, s * (4.4 + i * .75), 8}, -.16, .16, 3.5, nil, 18) end
		b:box("metal_bare", x - 3, math.min(s * 9.6, s * 11.4), 5, x + 3, math.max(s * 9.6, s * 11.4), 11)
		b:box("paint_red", x - 2.4, math.min(s * 11.4, s * 12.2), 5.8, x + 2.4, math.max(s * 11.4, s * 12.2), 10.2)
		b:cyl("ceramic", "z", {x, s * 10.5, 11}, 0, 1.3, .35, nil, 8)
		b:cyl("rubber", "z", {x, s * 10.5, 12.1}, 0, .8, .5, nil, 8)
		b:cyl("rust", "z", {x, s * 10.5, 2.6}, 0, 2.5, .8, nil, 10)
		b:cyl("rust", "x", {0, s * 10.5, 2.8}, -13, x + .8, .9, nil, 12)
		b:revolve("scorched", "x", {0, s * 10.5, 2.8}, {{-13.05, .7}, {-11, .6}, {-10.9, 0}}, 12, {flip = true})
	end
	-- carburetor with an air filter
	b:cyl("metal_dark", "z", {-1, 0, 11.6}, 0, 1.6, 1.2, nil, 12)
	b:cyl("rubber", "z", {-1, 0, 13.2}, 0, 1.9, 2.3, nil, 18)
	b:cyl("metal_bare", "z", {-1, 0, 15.1}, 0, .35, 2.45, nil, 18)
	-- fuel tank in front
	b:revolve("paint_olive", "x", o, {{7, 0}, {7, 3.6}, {8, 4.3}, {17, 4.3}, {21, 3.2}, {23, 1.6}, {23.6, 0}}, 24)
	b:box("metal_dark", 6.5, -1.6, 3.4, 9, 1.6, 5.2)
	b:cyl("paint_red", "z", {14, 0, 12.1}, 0, .9, 1.1, nil, 6)
	local w = NewBuilder()
	w:wrapX("piston", 8, 17, 4.33, .24)
	b:add(w, o)
	return b.mats
end

-- three twisted blades in the YZ plane
CAGM.Models.piston_prop = function()
	local b = NewBuilder()
	b:revolve("metal_bare", "x", {0, 0, 0}, {{-3, 0}, {-2.4, .9}, {-1, 1.6}, {1, 1.7}, {1, 0}}, 18)
	local secs = {{1.2, .8, 48}, {3.5, 1.15, 38}, {7, 1.05, 26}, {10, .75, 19}, {11.5, .35, 16}} -- radius, half chord, pitch
	for k = 0, 2 do
		local a = k * 2 * pi / 3
		local c, s = cos(a), sin(a)
		local function P(r, chord, pitch, t)
			local x, y = chord * sin(pitch) + t * cos(pitch), chord * cos(pitch) - t * sin(pitch)
			return V(x, c * y - s * r, s * y + c * r)
		end
		for i = 1, #secs - 1 do
			local p, q = secs[i], secs[i + 1]
			local pa, qa = p[3] * pi / 180, q[3] * pi / 180
			local mat = i == #secs - 1 and "paint_red" or "metal_dark"
			for side = -1, 1, 2 do
				local t = .14 * side
				local A, Bb, C, D = P(p[1], -p[2], pa, t), P(p[1], p[2], pa, t), P(q[1], q[2], qa, t), P(q[1], -q[2], qa, t)
				if side < 0 then b:quad(mat, A, D, C, Bb) else b:quad(mat, A, Bb, C, D) end
			end
		end
	end
	return b.mats
end

-- turbojet nacelle: wide intake with a separate fan, accessory boxes, exhaust cone
CAGM.Models.turbojet = function()
	local b = NewBuilder()
	local o = {0, 0, 1.2}
	b:revolve("paint_white", "x", o, {{-15, 4.4}, {-10, 5.6}, {8, 5.9}, {17, 5.7}, {20, 5.1}}, 30)
	b:revolve("metal_bare", "x", o, {{20, 5.1}, {21, 4.8}, {21.2, 4.5}, {20.8, 4.3}}, 30)
	b:revolve("metal_dark", "x", o, {{12.5, 0}, {12.6, 4.9}, {20.8, 4.3}}, 30, {flip = true})
	-- hot section
	b:revolve("rust", "x", o, {{-21, 3.5}, {-15, 4.4}}, 30)
	b:revolve("scorched", "x", o, {{-21, 3.3}, {-15, 4.1}, {-14.9, 0}}, 30, {flip = true})
	b:revolve("metal_bare", "x", o, {{-21, 3.5}, {-21, 3.3}}, 30)
	b:revolve("scorched", "x", o, {{-23.5, 0}, {-20, 1.2}, {-15, 2.2}}, 18)
	for _, x in ipairs({-10, 8, 16.6}) do b:cyl("metal_dark", "x", {x, 0, 1.2}, -.35, .35, 6, nil, 30) end
	-- pylon
	b:box("metal_dark", -12, -1.7, -5, 12, 1.7, -4)
	b:box("rubber", -10, -3.6, -5, -6, 3.6, -4.1)
	b:box("rubber", 4, -3.6, -5, 8, 3.6, -4.1)
	-- starter, fuel control and filler on top
	b:box("metal_dark", -7, -2, 6, -1, 2, 8.2)
	b:cyl("metal_bare", "x", {0, 1, 7.6}, -1, 5.5, .8, nil, 12)
	b:cyl("rubber", "x", {0, -1, 7.2}, -1, 8, .35, nil, 8)
	b:cyl("metal_bare", "z", {10, 0, 6.9}, 0, .6, 1.5, nil, 14)
	b:cyl("paint_red", "z", {10, 0, 7.5}, 0, .5, 1.1, nil, 6)
	local w = NewBuilder()
	w:wrapX("turbojet", -9, 7, 5.98, .28)
	b:add(w, o)
	return b.mats
end

CAGM.Models.turbojet_fan = function()
	local b = NewBuilder()
	b:revolve("metal_bare", "x", {0, 0, 0}, {{-1.4, 1.5}, {0, 1.5}, {1.6, 1.1}, {3.2, .4}, {3.6, 0}}, 18)
	for k = 0, 13 do
		local a = k * 2 * pi / 14
		local c, s = cos(a), sin(a)
		local function P(x, y, r) return V(x, c * y - s * r, s * y + c * r) end
		local A, Bb, C, D = P(-.9, -.25, 1.3), P(.6, .2, 1.3), P(.5, .6, 4.4), P(-.9, -.4, 4.4)
		b:quad("metal_bare", A, Bb, C, D)
		b:quad("metal_bare", D, C, Bb, A)
	end
	return b.mats
end

---------------------------------------------------------------- rocket launchers
CAGM.Models.launcher_base = function()
	local b = NewBuilder()
	b:box("paint_olive", -16.5, -16.5, -15.5, 16.5, 16.5, 9)
	b:box("metal_dark", -17.6, -17.6, -17.8, 17.6, 17.6, -15.5)
	for sx = -1, 1, 2 do
		for sy = -1, 1, 2 do
			b:box("rubber", sx * 16 - 1.8, sy * 16 - 1.8, -17.9, sx * 16 + 1.8, sy * 16 + 1.8, -12)
			b:cyl("metal_bare", "z", {sx * 14, sy * 14, 9}, 0, .5, .8, nil, 6)
		end
	end
	-- turntable, mast
	b:cyl("metal_dark", "z", {0, 0, 9}, 0, 2.5, 14.5, 13.8, 32)
	b:cyl("metal_bare", "z", {0, 0, 11.5}, 0, 1, 12.5, nil, 32)
	b:cyl("paint_olive", "z", {0, 0, 12.5}, 0, 10, 8.5, 5.5, 24)
	b:cyl("paint_olive", "z", {0, 0, 22.5}, 0, 20, 5.5, 4.6, 24)
	b:cyl("metal_dark", "z", {0, 0, 22}, 0, 1.2, 6.2, nil, 24)
	for s = -1, 1, 2 do
		b:decal("launcher", {0, s * 16.55, 4}, {-13 * s, 0, 0}, {0, 0, 1.7})
		b:decal("vent", {0, s * 16.55, -7}, {-9 * s, 0, 0}, {0, 0, 4.5})
	end
	b:decal("hazard", {16.55, 0, -12}, {0, 14, 0}, {0, 0, 1.4})
	b:box("metal_dark", 16.5, -10, -4, 17.7, 10, 7) -- plate for the counter
	b:decal("ports", {-16.55, 0, 0}, {0, -9, 0}, {0, 0, 4.5})
	return b.mats
end

-- origin on the elevation axle, rockets sit at y = +-9, z = +-9
CAGM.Models.launcher_head = function()
	local b = NewBuilder()
	b:cyl("metal_dark", "y", {0, 0, 0}, -6.5, 6.5, 5.2, nil, 24)
	b:loft("paint_olive", {{-26, 2.8, -2.6, 2.6, .8}, {-22, 3.6, -3, 3, .8}, {24, 3.6, -3, 3, .8}, {30, 2.4, -2.2, 2.2, .8}}, "metal_dark")
	for sz = -1, 1, 2 do
		local function box(mat, x0, y0, z0, x1, y1, z1) b:box(mat, x0, y0, math.min(sz * z0, sz * z1), x1, y1, math.max(sz * z0, sz * z1)) end
		for _, x in ipairs({-16, 22}) do box("paint_olive", x - 2, -10.5, 2.4, x + 2, 10.5, 4.5) end
		for sy = -1, 1, 2 do
			box("metal_bare", -20, sy * 9 - .9, 4.5, 28, sy * 9 + .9, 5.9)
			box("metal_dark", -21.5, sy * 9 - 1.4, 4.3, -20, sy * 9 + 1.4, 6.4) -- stop and igniter plug
		end
	end
	for s = -1, 1, 2 do b:decal("hazard", {-4, s * 3.65, 0}, {-10 * s, 0, 0}, {0, 0, 1.25}) end
	return b.mats
end

-- four open cells, 34 x 34 x 112
CAGM.Models.launcher_v = function()
	local b = NewBuilder()
	local top = 54
	for s = -1, 1, 2 do
		local a, c = math.min(s * 15.6, s * 16.6), math.max(s * 15.6, s * 16.6)
		b:box("paint_gray", a, -16.6, -54, c, 16.6, top)
		b:box("paint_gray", -15.6, a, -54, 15.6, c, top)
	end
	b:box("metal_dark", -.6, -15.6, -50, .6, 15.6, top - 1)
	b:box("metal_dark", -15.6, -.6, -50, 15.6, .6, top - 1)
	b:box("scorched", -15.6, -15.6, -54, 15.6, 15.6, -49.5)
	-- frame around the cells, corner posts
	for s = -1, 1, 2 do
		local a, c = math.min(s * 15, s * 17), math.max(s * 15, s * 17)
		b:box("metal_dark", a, -17, top - 2, c, 17, top + 1.6)
		b:box("metal_dark", -15, a, top - 2, 15, c, top + 1.6)
		for t = -1, 1, 2 do
			b:box("metal_dark", s * 16 - 1.2, t * 16 - 1.2, -56, s * 16 + 1.2, t * 16 + 1.2, top)
			b:cyl("metal_bare", "z", {s * 16, t * 16, top + 1.6}, 0, .5, .7, nil, 6)
		end
	end
	-- skirt with exhaust vents
	for _, z in ipairs({-56, -20, 12}) do
		for s = -1, 1, 2 do
			local a, c = math.min(s * 16.6, s * 17.3), math.max(s * 16.6, s * 17.3)
			b:box("metal_dark", a, -17.3, z, c, 17.3, z + 2)
			b:box("metal_dark", -16.6, a, z, 16.6, c, z + 2)
		end
	end
	for s = -1, 1, 2 do
		b:decal("launcher", {0, s * 16.65, 24}, {-13 * s, 0, 0}, {0, 0, 1.7})
		b:decal("launcher", {s * 16.65, 0, 34}, {0, 13 * s, 0}, {0, 0, 1.7})
		b:decal("vent", {0, s * 16.65, -38}, {-11 * s, 0, 0}, {0, 0, 8})
		b:decal("vent", {s * 16.65, 0, -38}, {0, 11 * s, 0}, {0, 0, 8})
		b:decal("hazard", {0, s * 16.65, 47}, {-13 * s, 0, 0}, {0, 0, 1.3})
		b:decal("hazard", {s * 16.65, 0, 47}, {0, 13 * s, 0}, {0, 0, 1.3})
	end
	return b.mats
end

---------------------------------------------------------------- ramp for bombs
CAGM.Models.ramp_base = function()
	local b = NewBuilder()
	-- skids and cross members
	for s = -1, 1, 2 do
		b:box("paint_olive", -58, s * 14 - 2.5, -22, 58, s * 14 + 2.5, -17)
		b:box("rubber", -54, s * 14 - 3.2, -22.2, -42, s * 14 + 3.2, -20)
		b:box("rubber", 42, s * 14 - 3.2, -22.2, 54, s * 14 + 3.2, -20)
	end
	for _, x in ipairs({-52, -18, 18, 48}) do b:box("metal_dark", x - 2, -12, -21, x + 2, 12, -17.5) end
	-- legs up to the rail, whose height is 14 + x * tan(20 deg) in the middle
	for _, x in ipairs({-46, 0, 44}) do
		local top = 11 + x * .364
		for s = -1, 1, 2 do
			if top > -12 then b:box("paint_olive", x - 1.8, s * 8 - 1.5, -17.5, x + 1.8, s * 8 + 1.5, top) end
		end
		b:box("metal_dark", x - 2.4, -10, math.max(top - 3, -17), x + 2.4, 10, math.max(top, -15))
	end
	-- catapult cylinder
	b:cyl("metal_bare", "x", {0, 0, -11}, -40, 36, 2.6, nil, 20)
	for _, x in ipairs({-40, -14, 12, 34}) do b:cyl("metal_dark", "x", {x, 0, -11}, -1, 1, 3.3, nil, 20) end
	b:cyl("paint_red", "x", {0, 5.5, -13}, -34, -6, 2.3, nil, 18)
	-- control box with the button on the left side
	b:box("paint_olive", -50, 16, -17, -30, 24, 18)
	b:box("metal_dark", -49, 24, -3, -31, 24.8, 17)
	b:decal("hazard", {-40, 24.05, -10}, {-9, 0, 0}, {0, 0, 1.3})
	b:cyl("metal_bare", "y", {-40, 0, 3}, 24.8, 25.3, 3.6, nil, 24)
	b:cyl("paint_red", "y", {-40, 0, 3}, 25.3, 26.4, 2.7, 2.4, 24)
	b:cyl("rubber", "x", {0, 14, -14}, -30, -20, .6, nil, 10)
	return b.mats
end

-- along X, origin in the middle of its top
CAGM.Models.ramp_rail = function()
	local b = NewBuilder()
	b:box("metal_dark", -58, -4, -4, 58, 4, -1.6)
	for s = -1, 1, 2 do b:box("metal_bare", -60, s * 3.4 - 1, -1.6, 62, s * 3.4 + 1, 0) end
	for x = -48, 48, 16 do b:box("paint_olive", x - 1.2, -6, -3.4, x + 1.2, 6, -2) end
	-- saddles that hold the bomb, rear stop
	for _, x in ipairs({-22, 22}) do
		b:box("metal_dark", x - 2.5, -6, 0, x + 2.5, 6, 2)
		b:box("rubber", x - 2.5, -5, 2, x + 2.5, 5, 3.8)
		for s = -1, 1, 2 do b:quad("metal_dark", V(x - 2.5, s * 6, 0), V(x + 2.5, s * 6, 0), V(x + 2.5, s * 8, 5), V(x - 2.5, s * 8, 5)) b:quad("metal_dark", V(x - 2.5, s * 8, 5), V(x + 2.5, s * 8, 5), V(x + 2.5, s * 6, 0), V(x - 2.5, s * 6, 0)) end
	end
	b:box("paint_red", -61, -4.5, -4, -58, 4.5, 3)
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

---------------------------------------------------------------- phased array radar
-- 315 units in every direction. The walls lean inwards, each one carries a round antenna
CAGM.Models.phased_station = function()
	local b = NewBuilder()
	b.tex = 110
	local h, t, cut, roof = 157.5, 72, 20, 146
	local function W(z) return h + (t - h) * (z + h) / (2 * h) end -- half width at height z
	-- eight sided rings, the corners are cut off
	local function Ring(z, grow)
		local w = W(z) + (grow or 0)
		local c = cut * w / h
		return {V(w, -w + c, z), V(w, w - c, z), V(w - c, w, z), V(-w + c, w, z), V(-w, w - c, z), V(-w, -w + c, z), V(-w + c, -w, z), V(w - c, -w, z)}
	end
	local function Band(mat, z0, z1, g0, g1)
		local r, s = Ring(z0, g0), Ring(z1, g1 or g0)
		for i = 1, 8 do
			local k = i % 8 + 1
			b:quad(mat, r[i], r[k], s[k], s[i])
		end
	end
	local function Lid(mat, z, grow)
		local r = Ring(z, grow)
		for i = 2, 7 do b:tri(mat, r[1], r[i], r[i + 1]) end
	end
	-- plinth, walls in courses with seams, parapet with a warning band
	Band("metal_dark", -h, -h + 9, 0)
	Lid("metal_dark", -h + 9, 0)
	local courses = 7
	for i = 0, courses - 1 do
		local z0 = -h + 9 + (roof - 14 + h - 9) * i / courses
		local z1 = -h + 9 + (roof - 14 + h - 9) * (i + 1) / courses
		Band("paint_tan", z0, z1 - 1.2, -2.5)
		Band("metal_dark", z1 - 1.2, z1, -3.2)
	end
	Band("paint_red", roof - 14, roof, -1)
	Lid("metal_dark", roof, -1)
	-- antennas: frame n = out of the wall, r = to the right, u = up along the slope
	local slope = math.atan2(h - t, 2 * h)
	for side = 0, 3 do
		local a = side * pi / 2
		local ca, sa = math.floor(cos(a) + .5), math.floor(sin(a) + .5)
		local n = V(ca * cos(slope), sa * cos(slope), sin(slope))
		local r = V(-sa, ca, 0)
		local u = V(-ca * sin(slope), -sa * sin(slope), cos(slope))
		local z = -22
		local o = V(ca * (W(z) - 2.5), sa * (W(z) - 2.5), z)
		local function P(x, y, d) return V(o[1] + r[1] * x + u[1] * y + n[1] * d, o[2] + r[2] * x + u[2] * y + n[2] * d, o[3] + r[3] * x + u[3] * y + n[3] * d) end
		local segs, R = 44, 88
		for i = 0, segs - 1 do
			local t0, t1 = 2 * pi * i / segs, 2 * pi * (i + 1) / segs
			local function C(rad, ang, d) return P(cos(ang) * rad, sin(ang) * rad, d) end
			-- outer collar, its rim, recessed face
			b:quad("paint_olive", C(R + 9, t0, 0), C(R + 9, t1, 0), C(R + 5, t1, 6), C(R + 5, t0, 6))
			b:quad("paint_olive", C(R + 5, t0, 6), C(R + 5, t1, 6), C(R, t1, 6), C(R, t0, 6))
			b:quad("metal_dark", C(R, t0, 6), C(R, t1, 6), C(R, t1, 2.5), C(R, t0, 2.5))
			b:tri("ceramic", P(0, 0, 2.5), C(R, t0, 2.5), C(R, t1, 2.5))
		end
		-- radiating elements in hexagonal order, as little pyramids
		local step = 11.5
		for row = -9, 9 do
			for col = -9, 9 do
				local x, y = (col + (row % 2) * .5) * step, row * step * .87
				if x * x + y * y < (R - 7) ^ 2 then
					local q = 3.6
					local top = P(x, y, 6)
					local c1, c2, c3, c4 = P(x - q, y - q, 2.5), P(x + q, y - q, 2.5), P(x + q, y + q, 2.5), P(x - q, y + q, 2.5)
					local mat = (row + col) % 7 == 0 and "metal_bare" or "radome"
					b:tri(mat, c1, c2, top) b:tri(mat, c2, c3, top) b:tri(mat, c3, c4, top) b:tri(mat, c4, c1, top)
				end
			end
		end
	end
	-- door with a step and a lamp at the corner of the front wall
	local d = W(-130)
	b:box("metal_dark", d - 2, 108, -h, d + 9, 136, -h + 10)
	b:box("paint_gray", d - 8, 110, -h + 10, d + 5, 134, -h + 52)
	b:box("metal_dark", d + 5, 113, -h + 12, d + 5.6, 131, -h + 49)
	b:box("metal_bare", d + 5.6, 127.5, -h + 28, d + 7, 129.5, -h + 31)
	b:decal("phased", {d + 5.2, 122, -h + 57}, {0, 18, 0}, {0, 0, 4.5})
	b:box("metal_dark", d - 8, 104, -h + 51, d + 5, 140, -h + 63)
	-- roof: cooling units, mast, warning lights
	b:box("paint_gray", -42, -40, roof, 2, -6, roof + 20)
	b:box("metal_dark", -38, -36, roof + 20, -2, -10, roof + 21)
	for i = 0, 1 do b:cyl("metal_dark", "z", {-30 + i * 20, -23, roof + 21}, 0, 3, 8, nil, 20) end
	b:box("paint_gray", 14, 10, roof, 44, 40, roof + 12)
	b:cyl("metal_bare", "z", {-20, 25, roof}, 0, 66, 2, 1, 10)
	for i = 0, 2 do b:box("metal_bare", -32, 24.4, roof + 30 + i * 12, -8, 25.6, roof + 31.2 + i * 12) end
	for s = -1, 1, 2 do
		b:cyl("metal_dark", "z", {s * 62, s * 62, roof - 2}, 0, 18, 1.4, nil, 10)
		b:cyl("glass_red", "z", {s * 62, s * 62, roof + 16}, 0, 6, 3, 2.4, 14)
	end
	return b.mats
end

CAGM.Models.phased_terminal = function()
	local b = NewBuilder()
	Console(b, "paint_tan", "phased")
	-- flat antenna for the link to the radar
	b:cyl("metal_dark", "z", {-4, 0, 17.8}, 0, 1.6, 4, 3.4, 18)
	b:cyl("metal_bare", "z", {-4, 0, 19.4}, 0, 8, .8, nil, 12)
	b:box("metal_dark", -5, -6, 24, -3, 6, 36)
	for y = -4, 4, 4 do for z = 26, 34, 4 do b:box("radome", -3, y - 1.3, z - 1.3, -2.3, y + 1.3, z + 1.3) end end
	return b.mats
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

---------------------------------------------------------------- second generation: laser, terminals, IRCM, smoke, rockets
CAGM.WingPivot.laser = CAGM.WingPivot.gnss
CAGM.SeekerPos.laser = {30, 0, .2}
CAGM.Models.laser_wing = LongWing("paint_tan")

CAGM.Models.laser = function()
	local b = NewBuilder()
	b:loft("paint_tan", {{-22, 4.2, -4.2, 2.0, 1.2}, {-19, 5, -4.2, 2.5, 1.2}, {14, 5, -4.2, 2.5, 1.2}, {18.5, 3.6, -3.4, 2.4, 1.5}}, "metal_dark")
	ModuleBody(b, "paint_tan")
	WingBox(b)
	-- free swinging seeker head with a ring tail, like on the first laser guided bombs
	local o = {0, 0, 0}
	b:cyl("metal_dark", "x", o, 18, 20, 3, 2, 20)
	b:sphere("metal_bare", "x", {20.3, 0, 0}, 1.5, 16)
	b:revolve("paint_tan", "x", o, {{21, 0}, {21, 1.5}, {22, 1.9}, {27.5, 1.9}, {28.6, 1.6}}, 20)
	b:cyl("metal_bare", "x", o, 28.4, 29.2, 1.6, nil, 20)
	b:sphere("glass_red", "x", {28.9, 0, 0}, 1.35, 20, 0, 1)
	b:revolve("metal_dark", "x", o, {{21.4, 3.5}, {21.4, 3.8}, {24.6, 3.8}, {24.6, 3.5}, {21.4, 3.5}}, 24)
	for i = 0, 3 do
		local a = pi / 4 + i * pi / 2
		b:fin("metal_dark", {{21.6, 1.5}, {24.4, 1.8}, {24.4, 3.6}, {21.6, 3.6}}, a, .22)
	end
	b:decal("laser", {-3.5, -5.04, -.9}, {8.5, 0, 0}, {0, 0, 1.6})
	b:decal("laser", {-3.5, 5.04, -.9}, {-8.5, 0, 0}, {0, 0, 1.6})
	b:decal("stripe", {-17.2, -5.05, -.9}, {1.8, 0, 0}, {0, 0, 2.2})
	b:decal("stripe", {-17.2, 5.05, -.9}, {-1.8, 0, 0}, {0, 0, 2.2})
	b:decal("ports", {10, -5.05, -.9}, {2.6, 0, 0}, {0, 0, 1.3})
	b:decal("arrow", {10, 5.05, -.9}, {-2.6, 0, 0}, {0, 0, 1.3})
	return b.mats
end

-- rockets keep the proportions and the paint job of the EZ HE Rocket: 77 units long, body radius 2.3
local function RocketBody(b, noseX)
	local o = {0, 0, 0}
	b:revolve("paint_olive", "x", o, {{-35, 0}, {-35, 2.1}, {-34.6, 2.3}, {-17, 2.3}}, 20)
	b:revolve("rust", "x", o, {{-17, 2.3}, {-17, 2.36}, {-15.6, 2.36}, {-15.6, 2.3}}, 20)
	b:revolve("paint_white", "x", o, {{-15.6, 2.3}, {noseX, 2.3}}, 20)
	-- nozzle
	b:revolve("metal_dark", "x", o, {{-37, 1.9}, {-35.6, 1.5}, {-35, 1.2}}, 16)
	b:revolve("scorched", "x", o, {{-37, 1.75}, {-35.6, 1.35}, {-34.9, .8}, {-34.8, 0}}, 16, {flip = true})
	-- tail fins, control surfaces with a visible hinge gap
	b:fins("paint_olive", {{-34.6, 2.2}, {-26.5, 2.2}, {-31, 6.2}, {-34.6, 6.2}}, .3)
	b:cyl("metal_dark", "x", o, -26, -25.4, 2.45, nil, 20)
	-- launch lugs
	for _, x in ipairs({-8, 12}) do b:box("metal_bare", x - .9, -.35, 2.1, x + .9, .35, 3) end
end

CAGM.Models.rocket_sarh = function()
	local b = NewBuilder()
	local o = {0, 0, 0}
	RocketBody(b, 29)
	b:cyl("metal_dark", "x", o, 29, 30, 2.4, nil, 24)
	b:revolve("radome", "x", o, {{30, 2.3}, {33, 2.1}, {36, 1.7}, {39, 1.1}, {41, .55}, {42, 0}}, 24)
	-- cropped delta wings in the middle, rear link antennas
	b:fins("paint_white", {{-4, 2.2}, {9, 2.2}, {1, 6.6}, {-4, 6.6}}, .28)
	for i = 0, 1 do b:cyl("radome", "x", {-20, i == 0 and 2.5 or -2.5, 0}, -3, 3, .45, .3, 8) end
	b:wrapX("rocket_sarh", 12, 27, 2.33, .42)
	return b.mats
end

CAGM.Models.rocket_arh = function()
	local b = NewBuilder()
	local o = {0, 0, 0}
	RocketBody(b, 25)
	b:cyl("metal_bare", "x", o, 25, 25.8, 2.42, nil, 24)
	b:revolve("metal_dark", "x", o, {{25.8, 2.35}, {30, 2.3}}, 24)
	b:revolve("ceramic", "x", o, {{30, 2.3}, {34, 2.0}, {38, 1.45}, {42, .7}, {44, .2}, {44.4, 0}}, 24)
	-- long strakes and big tail for hard turns
	b:fins("paint_white", {{-12, 2.2}, {14, 2.2}, {9, 3.7}, {-12, 3.7}}, .26)
	b:fins("paint_white", {{-24, 2.2}, {-17.8, 2.2}, {-21.5, 5.4}, {-24, 5.4}}, .28)
	-- proximity fuse windows
	for i = 0, 3 do
		local a = i * pi / 2
		b:cyl("glass_ir", "x", {21, 2.05 * cos(a), 2.05 * sin(a)}, -1.2, 1.2, .5, nil, 8)
	end
	b:wrapX("rocket_arh", 3, 18, 2.33, .42)
	return b.mats
end

CAGM.Models.rocket_ir = function()
	local b = NewBuilder()
	local o = {0, 0, 0}
	RocketBody(b, 26)
	b:revolve("metal_dark", "x", o, {{26, 2.3}, {33, 2.3}, {35.5, 1.9}}, 24)
	b:cyl("metal_bare", "x", o, 35.3, 36.2, 1.9, 1.75, 24)
	b:sphere("glass_ir", "x", {35.9, 0, 0}, 1.7, 24, 0, 1)
	b:sphere("metal_dark", "x", {35.4, 0, 0}, 1.25, 16, 0, 1)
	-- double canards
	b:fins("paint_olive", {{29.2, 2.2}, {33, 2.2}, {30.4, 5.2}, {29.2, 5.2}}, .24)
	b:fins("paint_olive", {{25.6, 2.2}, {27.4, 2.2}, {26.4, 3.8}, {25.6, 3.8}}, .24)
	-- rolleron tabs on small mid wings
	b:fins("paint_white", {{-12, 2.2}, {-5, 2.2}, {-9, 5}, {-12, 5}}, .28)
	b:cyl("rubber", "x", o, 22.6, 23.2, 2.38, nil, 20)
	b:wrapX("rocket_ir", 4, 19, 2.33, .42)
	return b.mats
end

CAGM.Models.ir_terminal = function()
	local b = NewBuilder()
	Console(b, "paint_tan", "irterm")
	b:cyl("metal_dark", "z", {-4, 0, 17.8}, 0, 1.6, 6, nil, 24)
	b:cyl("paint_tan", "z", {-4, 0, 19.4}, 0, 3.6, 3.4, 2.8, 20)
	b:cyl("metal_bare", "z", {-4, 0, 23}, 0, 1, 2.2, nil, 16)
	return b.mats
end

-- thermal ball on the mast of the IR terminal
CAGM.Models.ir_head = function()
	local b = NewBuilder()
	b:cyl("metal_dark", "z", {0, 0, 0}, 0, 2, 3.2, 3.6, 20)
	for s = -1, 1, 2 do
		b:box("paint_tan", -2.2, s * 6.4 - .7, 1, 2.2, s * 6.4 + .7, 10.5)
		b:cyl("metal_bare", "y", {0, s * 7.2, 9}, -.3, .3, 1.8, nil, 14)
	end
	b:box("paint_tan", -2.2, -6.4, .8, 2.2, 6.4, 2.2)
	b:sphere("metal_dark", "x", {0, 0, 9}, 5.6, 24, -1, .8)
	b:cyl("metal_bare", "x", {0, 1.4, 9.6}, 4, 5.6, 2.9, 2.7, 24)
	b:sphere("glass_ir", "x", {3.6, 1.4, 9.6}, 2.9, 24, .55, 1)
	b:cyl("metal_bare", "x", {0, -2.9, 7.4}, 3.6, 5.2, 1.4, 1.3, 18)
	b:sphere("glass", "x", {4.2, -2.9, 7.4}, 1.3, 18, .3, 1)
	return b.mats
end

CAGM.Models.tv_terminal = function()
	local b = NewBuilder()
	Console(b, "paint_gray", "tvterm")
	-- joystick
	b:cyl("rubber", "z", {15, -10.5, -1.6}, 0, .8, 2, 1.4, 14)
	b:cyl("metal_dark", "z", {15, -10.5, -.8}, 0, 3.4, .5, nil, 10)
	b:sphere("paint_red", "z", {15, -10.5, 3}, 1.1, 12)
	-- video link: small dish and two whips
	b:cyl("metal_dark", "z", {-8, 8, 17.8}, 0, 6, .9, nil, 12)
	b:revolve("paint_white", "x", {-6.5, 8, 25}, {{0, 0}, {.4, 2}, {1.4, 4}, {2.8, 5.6}}, 24, {flip = true})
	b:revolve("paint_gray", "x", {-6.8, 8, 25}, {{0, 0}, {.4, 2}, {1.4, 4}, {2.8, 5.6}}, 24)
	b:cyl("metal_bare", "x", {-6.5, 8, 25}, 0, 4, .25, nil, 8)
	b:cyl("radome", "x", {-6.5, 8, 25}, 4, 4.8, .7, .5, 10)
	for _, x in ipairs({-11, 1}) do
		b:cyl("metal_dark", "z", {x, -11, 17.8}, 0, 2, .8, .5, 10)
		b:cyl("rubber", "z", {x, -11, 19.8}, 0, 15, .22, .12, 6)
	end
	return b.mats
end

-- IRCM: armored base, the lantern is a separate rotating part
CAGM.Models.ircm = function()
	local b = NewBuilder()
	b:box("rubber", -5.6, -5.6, -5.9, 5.6, 5.6, -5)
	b:loft("paint_olive", {{-5.4, 4.6, -5, -1.2, .8}, {-4.8, 5.4, -5, -.6, .8}, {4.8, 5.4, -5, -.6, .8}, {5.4, 4.6, -5, -1.2, .8}})
	b:cyl("metal_dark", "z", {0, 0, -.7}, 0, .9, 4.6, 4.2, 24)
	-- cap on four posts
	for i = 0, 3 do
		local a = pi / 4 + i * pi / 2
		b:cyl("metal_bare", "z", {3.9 * cos(a), 3.9 * sin(a), .1}, 0, 5.2, .28, nil, 6)
	end
	b:cyl("paint_olive", "z", {0, 0, 5.2}, 0, .8, 4.6, 3.6, 24)
	b:decal("ircm", {5.45, 0, -3.1}, {0, 3.4, 0}, {0, 0, 1.4})
	b:decal("vent", {-5.45, 0, -3.1}, {0, -3.4, 0}, {0, 0, 1.4})
	return b.mats
end

CAGM.Models.ircm_lamp = function()
	local b, n = NewBuilder(), 8
	b:cyl("scorched", "z", {0, 0, .2}, 0, 5, 1.2, nil, 12)
	-- faceted reflector: every other facet is a shutter, that is what modulates the signal
	for i = 0, n - 1 do
		local t0, t1 = i * 2 * pi / n, (i + 1) * 2 * pi / n
		local r = 3.2
		b:quad(i % 2 == 0 and "glass_red" or "metal_dark", V(r * cos(t0), r * sin(t0), .3), V(r * cos(t1), r * sin(t1), .3), V(r * cos(t1), r * sin(t1), 5), V(r * cos(t0), r * sin(t0), 5))
	end
	return b.mats
end

-- three smoke mortars in a fan, long axis X like the chaff launcher, muzzles towards -Y of the mesh (front of the block)
CAGM.SmokeTubes = CAGM.SmokeTubes or {{-7, -26}, {0, 0}, {7, 26}} -- x, fan angle
CAGM.Models.smoke = function()
	local b = NewBuilder()
	b:box("rubber", -11.4, -5.4, -5.9, 11.4, 5.4, -5.1)
	b:loft("paint_olive", {{-11.6, 4.6, -5.1, -1.4, .8}, {-11, 5.4, -5.1, -.8, .8}, {11, 5.4, -5.1, -.8, .8}, {11.6, 4.6, -5.1, -1.4, .8}})
	for _, t in ipairs(CAGM.SmokeTubes) do
		-- build a tube along Z, then lean it 40 degrees forward and turn it into the fan
		local tube = NewBuilder()
		tube:revolve("paint_olive", "z", {0, 0, 0}, {{-1, 0}, {-1, 2.7}, {9, 2.7}, {9, 2.3}}, 18)
		tube:revolve("metal_dark", "z", {0, 0, 0}, {{7.4, 0}, {7.4, 2.3}, {9, 2.3}}, 18, {flip = true})
		tube:revolve("rust", "z", {0, 0, 0}, {{7.5, 0}, {8, 1.2}, {7.6, 2.25}}, 18, {flip = true})
		tube:cyl("metal_dark", "z", {0, 0, 0}, 5.6, 6.6, 2.95, nil, 18)
		local lean, yaw = 40 * pi / 180, t[2] * pi / 180
		local function R(p)
			-- around X towards -Y, then around Z
			local y, z = p[2] * cos(lean) - p[3] * sin(lean), p[2] * sin(lean) + p[3] * cos(lean)
			return p[1] * cos(yaw) - y * sin(yaw), p[1] * sin(yaw) + y * cos(yaw), z
		end
		for mat, l in pairs(tube.mats) do
			local out = b:list(mat)
			for _, v in ipairs(l) do
				local x, y, z = R(v[1])
				local nx, ny, nz = R(v[2])
				out[#out + 1] = {{x + t[1], y + 2, z - 1.2}, {nx, ny, nz}, v[3]}
			end
		end
	end
	b:decal("smoke", {0, 5.45, -3}, {-4.6, 0, 0}, {0, 0, 1.9})
	b:decal("hazard", {0, -5.45, -3}, {8, 0, 0}, {0, 0, 1})
	b:decal("ports", {11.65, 0, -3.2}, {0, 3, 0}, {0, 0, 1.3})
	return b.mats
end

-- handheld laser designator: looks along X
CAGM.Models.designator = function()
	local b = NewBuilder()
	b:loft("paint_tan", {{-6, 3.4, -1.8, 2.2, .7}, {-5, 3.8, -2.2, 2.6, .7}, {4.5, 3.8, -2.2, 2.6, .7}, {5.5, 3.4, -1.9, 2.3, .7}}, "metal_dark")
	-- objective, laser window, range finder window
	b:cyl("metal_dark", "x", {5, 1.5, .4}, 0, 2.6, 1.75, 1.9, 24)
	b:sphere("glass", "x", {6.6, 1.5, .4}, 1.6, 20, 0, 1)
	b:cyl("metal_dark", "x", {5, -2, .9}, 0, 1.8, 1.1, 1.2, 18)
	b:sphere("glass_red", "x", {6.2, -2, .9}, 1, 16, 0, 1)
	b:cyl("metal_bare", "x", {5, -2, -1.1}, 0, 1, .6, nil, 12)
	-- eyepiece and eye cup
	b:cyl("metal_dark", "x", {-6, 1.5, .4}, -1.6, .2, 1.2, 1.4, 18)
	b:revolve("rubber", "x", {-7.6, 1.5, .4}, {{-1.3, 1.7}, {0, 1.2}, {0, 1}, {-1.3, 1.5}}, 18)
	-- grips and buttons, rail with a red dot housing
	for s = -1, 1, 2 do b:box("rubber", -4.4, s * 4 - .35, -2, 3.4, s * 4 + .35, 2) end
	b:cyl("paint_red", "z", {1.5, -2, 2.9}, 0, .5, .8, nil, 14)
	b:cyl("metal_bare", "z", {-1.2, -2, 2.9}, 0, .35, .6, nil, 12)
	b:box("metal_dark", -4, .6, 2.6, 3, 2.4, 3.2)
	b:decal("designator", {-.4, -4.4, .2}, {3.4, 0, 0}, {0, 0, .8})
	b:decal("designator", {-.4, 4.4, .2}, {-3.4, 0, 0}, {0, 0, .8})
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
