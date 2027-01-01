-- the map of the GNSS terminal
local CAGM = JMod.CAGM
local RT_SIZE = 1024
local RT, RTMat
local Pending -- {x, y, half, z}: capture requested by the menu, taken on the next frame
local Capturing = false

---------------------------------------------------------------- satellite picture
local function GetRT()
	if not RT then
		RT = GetRenderTargetEx("cagm_map_rt", RT_SIZE, RT_SIZE, RT_SIZE_LITERAL or 8, MATERIAL_RT_DEPTH_SEPARATE, bit.bor(4, 8), 0, IMAGE_FORMAT_RGBA8888)
		RTMat = CreateMaterial("cagm_map_mat", "UnlitGeneric", {["$basetexture"] = RT:GetName(), ["$ignorez"] = 1})
		RTMat:SetTexture("$basetexture", RT)
	end

	return RT, RTMat
end

-- The camera floats above the world. Outside of the map the engine does not cull by visibility and the sky and
-- ceilings are not drawn from behind, so the whole area is seen from the top.
hook.Add("PreRender", "CAGM_Map", function()
	if not Pending or Capturing then return end
	local p = Pending
	Pending = nil
	Capturing = true
	render.PushRenderTarget(GetRT())
	render.Clear(10, 14, 12, 255, true, true)

	local ok, err = pcall(render.RenderView, {
		origin = Vector(p.x, p.y, p.z),
		angles = Angle(90, 90, 0), -- top of the picture = +Y, right = +X
		x = 0, y = 0, w = RT_SIZE, h = RT_SIZE,
		aspect = 1,
		znear = 1,
		zfar = p.depth,
		ortho = {left = -p.half, right = p.half, top = -p.half, bottom = p.half},
		drawviewmodel = false,
		drawviewer = true,
		drawhud = false,
		drawmonitors = false,
		dopostprocess = false,
		bloomtone = false
	})

	render.PopRenderTarget()
	Capturing = false
	if not ok then ErrorNoHalt("[CAGM] map capture failed: " .. tostring(err) .. "\n") end
end)

-- used by the phased array terminal too, there is one picture at a time
function CAGM.RequestMapShot(x, y, half, mins, maxs)
	GetRT()
	Pending = {x = x, y = y, half = half, z = maxs.z + 64, depth = maxs.z - mins.z + 256}
end

function CAGM.GetMapMaterial()
	return select(2, GetRT())
end

local function NoFog()
	if Capturing then
		render.FogMode(MATERIAL_FOG_NONE)

		return true
	end
end

hook.Add("SetupWorldFog", "CAGM_Map", NoFog)
hook.Add("SetupSkyboxFog", "CAGM_Map", NoFog)

---------------------------------------------------------------- heights
-- top surface of the world at x, y. Client side traces work everywhere on the map
local function GroundAt(x, y, mins, maxs)
	local z = maxs.z - 1

	for _ = 1, 40 do -- the first solid thing from above is usually the lid of the skybox, go through it
		local tr = util.TraceLine({start = Vector(x, y, z), endpos = Vector(x, y, mins.z), mask = MASK_SOLID_BRUSHONLY})

		if tr.StartSolid then
			z = (tr.FractionLeftSolid > 0 and tr.FractionLeftSolid < 1) and z + (mins.z - z) * tr.FractionLeftSolid - 1 or z - math.max(64, (z - mins.z) * .06)
		elseif tr.Hit and not tr.HitSky then
			return tr.HitPos.z
		else
			return nil
		end

		if z <= mins.z then return nil end
	end
end

CAGM.GroundAt = GroundAt

-- hypsometric colors, 0..1
local Ramp = {{0, 24, 52, 60}, {.2, 44, 88, 60}, {.45, 104, 122, 66}, {.7, 142, 112, 74}, {1, 214, 208, 198}}

local function HeightColor(f)
	for i = 1, #Ramp - 1 do
		local a, b = Ramp[i], Ramp[i + 1]

		if f <= b[1] then
			local k = (f - a[1]) / (b[1] - a[1])

			return a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, a[4] + (b[4] - a[4]) * k
		end
	end

	return 214, 208, 198
end

---------------------------------------------------------------- menu
local function OpenMap(ent, mins, maxs)
	local C, CMD = CAGM.Colors, CAGM.CMD
	local frame = CAGM.MakeFrame(ent, CAGM.L("cagm map title"), 1060, 780)
	local side = vgui.Create("DPanel", frame)
	side:Dock(RIGHT)
	side:SetWide(270)
	side:DockMargin(8, 6, 4, 4)
	side.Paint = nil
	local map = vgui.Create("DPanel", frame)
	map:Dock(FILL)
	map:DockMargin(4, 6, 0, 4)
	map:SetCursor("crosshair")

	local maxHalf = math.max(maxs.x - mins.x, maxs.y - mins.y) / 2
	local pos = ent:GetPos()
	-- view: center and half size in units
	map.X, map.Y, map.Half = pos.x, pos.y, math.min(4096, maxHalf)
	map.Mode = "sat"
	map.Size, map.OX, map.OY = 1, 0, 0 -- real values arrive with the first layout
	map.Dirty = 0

	function map:ToScreen(x, y)
		local k = self.Size / (self.Half * 2)

		return self.OX + (x - self.X + self.Half) * k, self.OY + (self.Y + self.Half - y) * k
	end

	function map:ToWorld(px, py)
		local k = self.Half * 2 / self.Size

		return self.X - self.Half + (px - self.OX) * k, self.Y + self.Half - (py - self.OY) * k
	end

	function map:PerformLayout(w, h)
		self.Size = math.min(w, h)
		self.OX, self.OY = (w - self.Size) / 2, (h - self.Size) / 2
		self:Changed()
	end

	-- the picture is retaken shortly after the view stops moving
	function map:Changed()
		self.X = math.Clamp(self.X, mins.x, maxs.x)
		self.Y = math.Clamp(self.Y, mins.y, maxs.y)
		self.Dirty = SysTime() + .12
		self.Grid = nil
	end

	function map:Think()
		if self.Dirty and SysTime() > self.Dirty then
			self.Dirty = nil

			if self.Mode == "sat" then
				self.Shot = {x = self.X, y = self.Y, half = self.Half}
				Pending = {x = self.X, y = self.Y, half = self.Half, z = maxs.z + 64, depth = maxs.z - mins.z + 256}
			end
		end

		-- terrain mode: trace a few rows of the height grid every frame
		if self.Mode == "topo" then
			local N = 96

			if not self.Grid then self.Grid = {n = N, row = 0, x = self.X, y = self.Y, half = self.Half, lo = 1e9, hi = -1e9} end
			local g = self.Grid

			for _ = 1, 4 do
				if g.row >= N then break end
				local row = {}

				for i = 1, N do
					local x = g.x - g.half + (i - .5) * g.half * 2 / N
					local y = g.y + g.half - (g.row + .5) * g.half * 2 / N
					local z = GroundAt(x, y, mins, maxs)

					if z then
						row[i] = z
						g.lo, g.hi = math.min(g.lo, z), math.max(g.hi, z)
					end
				end

				g.row = g.row + 1
				g[g.row] = row
			end
		end

		if self.Drag then
			local mx, my = self:CursorPos()
			local k = self.Half * 2 / self.Size

			if mx ~= self.Drag[1] or my ~= self.Drag[2] then
				self.X, self.Y = self.X - (mx - self.Drag[1]) * k, self.Y + (my - self.Drag[2]) * k
				self.Drag = {mx, my}
				self:Changed()
			end
		end
	end

	function map:OnMouseWheeled(delta)
		-- zoom around the cursor
		local mx, my = self:CursorPos()
		local wx, wy = self:ToWorld(mx, my)
		self.Half = math.Clamp(self.Half * (delta > 0 and .8 or 1.25), 128, maxHalf)
		local nx, ny = self:ToWorld(mx, my)
		self.X, self.Y = self.X + wx - nx, self.Y + wy - ny
		self:Changed()

		return true
	end

	function map:OnMousePressed(code)
		if code == MOUSE_LEFT then
			local x, y = self:ToWorld(self:CursorPos())
			local z = GroundAt(x, y, mins, maxs)
			if not z then return surface.PlaySound("snds_jack_gmod/ez_gui/miss.ogg") end
			CAGM.SendCmd(ent, CMD.SET_TARGET, Vector(x, y, z))
		else
			self.Drag = {self:CursorPos()}
			self:MouseCapture(true)
		end
	end

	function map:OnMouseReleased()
		self.Drag = nil
		self:MouseCapture(false)
	end

	function map:Marker(x, y, col, text, size)
		local sx, sy = self:ToScreen(x, y)
		surface.SetDrawColor(0, 0, 0, 200)
		surface.DrawRect(sx - size / 2 - 1, sy - size / 2 - 1, size + 2, size + 2)
		surface.SetDrawColor(col)
		surface.DrawRect(sx - size / 2, sy - size / 2, size, size)
		if text then draw.SimpleTextOutlined(text, "CAGM-Small", sx + size, sy, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 1, color_black) end
	end

	function map:Paint(w, h)
		surface.SetDrawColor(8, 11, 9)
		surface.DrawRect(0, 0, w, h)
		local k = self.Size / (self.Half * 2)

		if self.Mode == "sat" and self.Shot and RTMat then
			-- the last shot follows pan and zoom until the new one is ready
			local s = self.Shot
			local x0, y0 = self:ToScreen(s.x - s.half, s.y + s.half)
			surface.SetDrawColor(255, 255, 255)
			surface.SetMaterial(RTMat)
			surface.DrawTexturedRect(x0, y0, s.half * 2 * k, s.half * 2 * k)
		elseif self.Mode == "topo" and self.Grid then
			local g = self.Grid
			local cell = self.Size / g.n
			local span = math.max(g.hi - g.lo, 1)

			for r = 1, g.row do
				local row, up = g[r], g[r - 1]

				for i = 1, g.n do
					local z = row[i]

					if z then
						local cr, cg, cb = HeightColor((z - g.lo) / span)
						-- light from the north-west, slopes give relief
						local ref = up and up[i - 1] or z
						local shade = math.Clamp(1 + (z - ref) / (g.half * 4 / g.n), .55, 1.45)
						surface.SetDrawColor(math.min(cr * shade, 255), math.min(cg * shade, 255), math.min(cb * shade, 255))
						surface.DrawRect(self.OX + (i - 1) * cell, self.OY + (r - 1) * cell, math.ceil(cell), math.ceil(cell))
					end
				end
			end
		end

		-- grid with coordinates
		local step = 256
		while self.Half * 2 / step > 9 do step = step * 2 end
		surface.SetDrawColor(140, 230, 160, 40)

		for x = math.ceil((self.X - self.Half) / step) * step, self.X + self.Half, step do
			local sx = self:ToScreen(x, 0)
			surface.DrawRect(sx, self.OY, 1, self.Size)
			draw.SimpleText(x, "CAGM-Small", sx + 3, self.OY + 2, Color(170, 230, 180, 150))
		end

		for y = math.ceil((self.Y - self.Half) / step) * step, self.Y + self.Half, step do
			local _, sy = self:ToScreen(0, y)
			surface.DrawRect(self.OX, sy, self.Size, 1)
			draw.SimpleText(y, "CAGM-Small", self.OX + 3, sy + 2, Color(170, 230, 180, 150))
		end

		if not IsValid(ent) then return end
		local me, tp = LocalPlayer():GetPos(), ent:GetPos()
		self:Marker(tp.x, tp.y, C.blue, "GNSS", 7)
		self:Marker(me.x, me.y, C.green, nil, 5)

		if ent:GetHasTarget() then
			local t = ent:GetTarget()
			local sx, sy = self:ToScreen(t.x, t.y)
			surface.SetDrawColor(C.red)
			surface.DrawLine(sx - 16, sy, sx - 4, sy)
			surface.DrawLine(sx + 4, sy, sx + 16, sy)
			surface.DrawLine(sx, sy - 16, sx, sy - 4)
			surface.DrawLine(sx, sy + 4, sx, sy + 16)
			surface.DrawCircle(sx, sy, 10, 250, 75, 55, 255)
			local dist = math.sqrt((t.x - tp.x) ^ 2 + (t.y - tp.y) ^ 2)
			draw.SimpleTextOutlined(CAGM.DistText(dist), "CAGM-Small", sx + 14, sy + 14, C.red, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black)
		end

		if self:IsHovered() then
			local x, y = self:ToWorld(self:CursorPos())
			draw.SimpleTextOutlined(string.format("X %d   Y %d", x, y), "CAGM-Menu", w - 8, h - 8, C.amber, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM, 1, color_black)
		end

		draw.SimpleTextOutlined(CAGM.L("cagm maphelp"), "CAGM-Small", 8, h - 8, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM, 1, color_black)
		surface.SetDrawColor(C.line)
		surface.DrawOutlinedRect(0, 0, w, h)
	end

	-------------------------------------------------------- side panel
	local modes = vgui.Create("DPanel", side)
	modes:Dock(TOP)
	modes:SetTall(28)
	modes.Paint = nil

	for i, m in ipairs({"sat", "topo"}) do
		local b = CAGM.MakeButton(modes, CAGM.L("cagm " .. m), nil, function()
			map.Mode = m
			map:Changed()
		end)

		b:Dock(i == 1 and LEFT or FILL)
		b:SetWide(133)
		b:DockMargin(0, 0, i == 1 and 4 or 0, 0)

		function b:Think()
			self.Col = map.Mode == m and C.green or C.dim
		end
	end

	local center = CAGM.MakeButton(side, CAGM.L("cagm center"), C.blue, function()
		local p = ent:GetPos()
		map.X, map.Y = p.x, p.y
		map:Changed()
	end)

	center:Dock(TOP)
	center:DockMargin(0, 6, 0, 0)
	center:SetTall(28)
	CAGM.MakeHeader(side, CAGM.L("cagm target"))
	local entries = {}

	for _, axis in ipairs({"x", "y", "z"}) do
		local row = vgui.Create("DPanel", side)
		row:Dock(TOP)
		row:DockMargin(0, 0, 0, 3)
		row:SetTall(26)

		function row:Paint(w, h)
			draw.SimpleText(string.upper(axis), "CAGM-Menu", 6, h / 2, C.amber, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		local e = vgui.Create("DTextEntry", row)
		e:Dock(FILL)
		e:DockMargin(26, 0, 0, 0)
		e:SetNumeric(true)
		e:SetFont("CAGM-Menu")
		entries[axis] = e
	end

	local set = CAGM.MakeButton(side, CAGM.L("cagm set"), C.amber, function()
		local x, y, z = tonumber(entries.x:GetValue()), tonumber(entries.y:GetValue()), tonumber(entries.z:GetValue())
		if not (x and y) then return surface.PlaySound("snds_jack_gmod/ez_gui/miss.ogg") end
		z = z or GroundAt(x, y, mins, maxs)
		if not z then return surface.PlaySound("snds_jack_gmod/ez_gui/miss.ogg") end
		CAGM.SendCmd(ent, CMD.SET_TARGET, Vector(x, y, z))
	end)

	set:Dock(TOP)
	set:DockMargin(0, 3, 0, 0)
	set:SetTall(28)
	local clear = CAGM.MakeButton(side, CAGM.L("cagm clear"), C.dim, function() CAGM.SendCmd(ent, CMD.CLEAR_TARGET) end)
	clear:Dock(TOP)
	clear:DockMargin(0, 4, 0, 0)
	clear:SetTall(24)
	CAGM.MakeHeader(side, CAGM.L("cagm modules"))
	local upload = CAGM.MakeButton(side, CAGM.L("cagm upload"), C.green)
	upload:Dock(BOTTOM)
	upload:SetTall(42)
	local list = vgui.Create("DPanel", side)
	list:Dock(FILL)
	list:DockMargin(0, 0, 0, 6)
	list.Mods = {}

	function list:Paint(w, h)
		surface.SetDrawColor(C.panel)
		surface.DrawRect(0, 0, w, h)
		if #self.Mods == 0 then draw.DrawText(CAGM.L("cagm nomodules"), "CAGM-Small", w / 2, 12, C.dim, TEXT_ALIGN_CENTER) end

		for i, m in ipairs(self.Mods) do
			if IsValid(m) then
				local y, sel = (i - 1) * 40, m == self.Sel
				surface.SetDrawColor(110, 240, 145, sel and 45 or 12)
				surface.DrawRect(2, y + 2, w - 4, 37)
				draw.SimpleText("CAGM-G #" .. m:EntIndex() .. (m:GetMounted() and "  +" or ""), "CAGM-Menu", 8, y + 5, sel and C.green or C.text)
				local has = m:GetHasTarget()
				local t = m:GetTarget()
				draw.SimpleText(has and string.format("%s: %d %d %d", CAGM.L("cagm uploaded"), t.x, t.y, t.z) or CAGM.L("cagm empty"), "CAGM-Small", 8, y + 22, has and C.amber or C.dim)
			end
		end
	end

	function list:OnMousePressed()
		local _, y = self:CursorPos()
		local m = self.Mods[math.floor(y / 40) + 1]
		if IsValid(m) then self.Sel = m end
	end

	upload.DoClick = function()
		if IsValid(list.Sel) then CAGM.SendCmd(ent, CMD.UPLOAD, list.Sel) end
	end

	local lastTarget

	function frame:OnThink()
		if not IsValid(ent) then return end

		if (self.NextList or 0) < RealTime() then
			self.NextList = RealTime() + .25
			list.Mods = CAGM.FindModules(ent, "ent_jack_gmod_ezcagm_gnss")
			if not table.HasValue(list.Mods, list.Sel) then list.Sel = list.Mods[1] end
		end

		upload:SetEnabled(ent:GetHasTarget() and IsValid(list.Sel) or false)
		local t = ent:GetHasTarget() and ent:GetTarget()

		if t and t ~= lastTarget then
			lastTarget = t
			for _, a in ipairs({"x", "y", "z"}) do entries[a]:SetValue(math.Round(t[a])) end
		end
	end
end

net.Receive("CAGM_Map", function()
	local ent = net.ReadEntity()
	local mins = Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
	local maxs = Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
	if not IsValid(ent) then return end
	GetRT()
	OpenMap(ent, mins, maxs)
end)
