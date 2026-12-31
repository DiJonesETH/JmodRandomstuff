-- screen of the TV-IR terminal: camera of the linked module, drawn every frame while the menu is open
local CAGM = JMod.CAGM
local SIZE = 768
local RT, Mat, GrayMat
local Cam = {} -- term, mod, fov, yaw, pitch, thermal; pos/right/up/forward/tan of the last picture
local Current -- camera whose picture is being drawn right now

-- Draws what a camera sees into a render target and remembers the geometry of the picture for the overlay.
-- hide: entities that would block the view
function CAGM.CaptureView(cam, rt, origin, ang, hide)
	if Current then return end
	local hidden = {}

	for _, ent in ipairs(hide) do
		if not ent:GetNoDraw() then
			ent:SetNoDraw(true)
			hidden[#hidden + 1] = ent
		end
	end

	Current = cam
	cam.origin, cam.realFov = origin, cam.fov
	render.PushRenderTarget(rt)
	render.Clear(0, 0, 0, 255, true, true)

	local ok, err = pcall(render.RenderView, {
		origin = origin, angles = ang, x = 0, y = 0, w = SIZE, h = SIZE, aspect = 1, fov = cam.fov, znear = 4,
		drawviewmodel = false, drawviewer = true, drawhud = false, drawmonitors = false, dopostprocess = false, bloomtone = false
	})

	render.PopRenderTarget()
	Current = nil

	for _, ent in ipairs(hidden) do
		if IsValid(ent) then ent:SetNoDraw(false) end
	end

	if not ok then ErrorNoHalt("[CAGM] camera picture failed: " .. tostring(err) .. "\n") end
	cam.pos, cam.f, cam.r, cam.u = origin, ang:Forward(), ang:Right(), ang:Up()
	cam.tan = math.tan(math.rad(cam.realFov) / 2)
end

-- The engine may rescale the field of view, overlay and clicks need the one that was really used.
-- GetViewSetup can also answer with the view of the player: only trust it when it is about our camera.
hook.Add("PreDrawOpaqueRenderables", "CAGM_Camera", function(_, sky)
	if not Current or sky or not render.GetViewSetup then return end
	local view = render.GetViewSetup(true)
	if not (view and view.origin and view.fov) or view.origin:DistToSqr(Current.origin) > 1 then return end
	if view.fov > 1 and view.fov < 170 then Current.realFov = view.fov end
end)

hook.Add("PostDrawOpaqueRenderables", "CAGM_Camera", function(_, sky)
	if Current and not sky and Current.thermal then CAGM.DrawHotEntities() end
end)

-- a thermal camera sees through haze
local function NoFog()
	if Current and Current.thermal then
		render.FogMode(MATERIAL_FOG_NONE)

		return true
	end
end

hook.Add("SetupWorldFog", "CAGM_Camera", NoFog)
hook.Add("SetupSkyboxFog", "CAGM_Camera", NoFog)

local function WithChildren(ent, list)
	list[#list + 1] = ent
	for _, child in ipairs(ent:GetChildren()) do WithChildren(child, list) end

	return list
end

-- where the target is on this screen right now, the networked position is only for entities the client does not have
local function TargetPos(mod)
	local ent = mod:GetTargetEnt()
	if IsValid(ent) and not ent:IsDormant() then return ent:LocalToWorld(ent:OBBCenter()) end

	return mod:GetTarget()
end

-- color and black-and-white material for a render target
function CAGM.PictureMaterials(name, rt)
	local color = CreateMaterial(name .. "_mat", "UnlitGeneric", {["$basetexture"] = rt:GetName(), ["$ignorez"] = 1})
	color:SetTexture("$basetexture", rt)
	local gray = CreateMaterial(name .. "_gray", "g_colourmodify", {
		["$fbtexture"] = rt:GetName(), ["$ignorez"] = 1, ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
		["$pp_colour_brightness"] = -.05, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 0,
		["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0
	})
	gray:SetTexture("$fbtexture", rt)

	return color, gray
end

local function Setup()
	if RT then return end
	RT = GetRenderTargetEx("cagm_tv_rt", SIZE, SIZE, RT_SIZE_LITERAL or 8, MATERIAL_RT_DEPTH_SEPARATE, bit.bor(4, 8), 0, IMAGE_FORMAT_RGBA8888)
	Mat, GrayMat = CAGM.PictureMaterials("cagm_tv", RT)
end

local function Active()
	return IsValid(Cam.term) and IsValid(Cam.mod) and Cam.mod:GetRadar() == Cam.term
end

hook.Add("PreRender", "CAGM_TV", function()
	if Current or not RT or not Active() then return end
	local mod = Cam.mod
	local origin = mod:GetSeekerPos()
	local fwd = mod:LocalToWorld(Vector(0, 1, 0)) - mod:GetPos()
	if mod:GetHasTarget() then fwd = (TargetPos(mod) - origin):GetNormalized() end
	local ang = fwd:Angle()
	-- looking around with the mouse is relative to where the seeker points
	ang.p, ang.y, ang.r = math.Clamp(math.NormalizeAngle(ang.p) + Cam.pitch, -89, 89), ang.y + Cam.yaw, 0
	-- the bomb and everything on it is closer to the camera than the target
	CAGM.CaptureView(Cam, RT, origin, ang, WithChildren(IsValid(mod:GetParent()) and mod:GetParent() or mod, {}))
end)

local White = Material("models/debug/debugwhite")

local function IsHot(ent)
	return ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot() or ent:IsVehicle() or CAGM.IsBigVehicle(ent)
end

-- warm things glow white
function CAGM.DrawHotEntities()
	render.SuppressEngineLighting(true)
	render.MaterialOverride(White)

	for _, ent in ents.Iterator() do
		if IsHot(ent) and not ent:GetNoDraw() and not ent:IsDormant() and not (ent:IsPlayer() and not ent:Alive()) then ent:DrawModel() end
	end

	render.MaterialOverride()
	render.SuppressEngineLighting(false)
end

function CAGM.DrawTVPicture(term, x, y, w, h)
	if Cam.term ~= term or not Active() or not Cam.pos then return false end
	surface.SetDrawColor(255, 255, 255)
	surface.SetMaterial(Cam.thermal and GrayMat or Mat)
	surface.DrawTexturedRect(x, y, w, h)

	return true
end

-- world position -> place on a square picture of size s, nil when behind the camera
local function Project(pos, s)
	local d = pos - Cam.pos
	local z = d:Dot(Cam.f)
	if z <= 1 then return end

	return s / 2 * (1 + d:Dot(Cam.r) / (z * Cam.tan)), s / 2 * (1 - d:Dot(Cam.u) / (z * Cam.tan))
end

local function Ray(px, py, s)
	return (Cam.f + Cam.r * ((px / s * 2 - 1) * Cam.tan) - Cam.u * ((py / s * 2 - 1) * Cam.tan)):GetNormalized()
end

CAGM.TVProject, CAGM.TVRay, CAGM.TVCam = Project, Ray, Cam

local function OpenTV(ent)
	Setup()
	local C, CMD = CAGM.Colors, CAGM.CMD
	local frame = CAGM.MakeFrame(ent, CAGM.L("cagm tv title"), 1000, 730)
	Cam.term, Cam.mod, Cam.pos = ent, nil, nil
	Cam.fov, Cam.yaw, Cam.pitch, Cam.thermal = 50, 0, 0, false
	local side = vgui.Create("DPanel", frame)
	side:Dock(RIGHT)
	side:SetWide(270)
	side:DockMargin(8, 6, 4, 4)
	side.Paint = nil
	local pic = vgui.Create("DPanel", frame)
	pic:Dock(FILL)
	pic:DockMargin(4, 6, 0, 4)
	pic:SetCursor("crosshair")
	pic.Size, pic.OX, pic.OY = 1, 0, 0

	function pic:PerformLayout(w, h)
		self.Size = math.min(w, h)
		self.OX, self.OY = (w - self.Size) / 2, (h - self.Size) / 2
	end

	function pic:OnMouseWheeled(delta)
		Cam.fov = math.Clamp(Cam.fov * (delta > 0 and .8 or 1.25), 6, 80)

		return true
	end

	function pic:OnMousePressed(code)
		local mx, my = self:CursorPos()

		if code == MOUSE_LEFT then
			if not Active() or not Cam.pos then return end
			mx, my = mx - self.OX, my - self.OY
			if mx < 0 or my < 0 or mx > self.Size or my > self.Size then return end
			CAGM.SendCmd(ent, CMD.TV_PICK, Cam.mod, Cam.pos, Ray(mx, my, self.Size))
			Cam.yaw, Cam.pitch = 0, 0
		else
			self.Drag = {mx, my}
			self:MouseCapture(true)
		end
	end

	function pic:OnMouseReleased()
		self.Drag = nil
		self:MouseCapture(false)
	end

	function pic:Think()
		if not self.Drag then return end
		local mx, my = self:CursorPos()
		local k = Cam.fov / self.Size
		Cam.yaw = math.Clamp(Cam.yaw + (mx - self.Drag[1]) * k, -60, 60)
		Cam.pitch = math.Clamp(Cam.pitch - (my - self.Drag[2]) * k, -60, 60)
		self.Drag = {mx, my}
	end

	function pic:Paint(w, h)
		surface.SetDrawColor(6, 9, 7)
		surface.DrawRect(0, 0, w, h)
		local s, ox, oy = self.Size, self.OX, self.OY

		if CAGM.DrawTVPicture(ent, ox, oy, s, s) then
			local cx, cy = ox + s / 2, oy + s / 2
			surface.SetDrawColor(210, 255, 215, 170)
			surface.DrawRect(cx - 40, cy, 30, 1)
			surface.DrawRect(cx + 10, cy, 30, 1)
			surface.DrawRect(cx, cy - 40, 1, 30)
			surface.DrawRect(cx, cy + 10, 1, 30)
			local mod = Cam.mod

			if mod:GetHasTarget() then
				local x, y = Project(TargetPos(mod), s)

				if x and x > 0 and y > 0 and x < s and y < s then
					surface.SetDrawColor(C.red)
					surface.DrawOutlinedRect(ox + x - 18, oy + y - 18, 36, 36)
				end

				draw.SimpleTextOutlined(CAGM.L("cagm tracking") .. "  " .. CAGM.DistText(TargetPos(mod):Distance(Cam.pos)), "CAGM-Menu", ox + 12, oy + 10, C.red, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black)
			end

			draw.SimpleTextOutlined(string.format("%s   H %s   FOV %d", CAGM.SpeedText(mod:GetVelocity():Length()), CAGM.DistText(Cam.pos.z), Cam.fov), "CAGM-Menu", ox + s - 12, oy + 10, C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP, 1, color_black)
		else
			draw.SimpleText(CAGM.L("cagm novideo"), "CAGM-Text", w / 2, h / 2, C.amber, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		draw.SimpleTextOutlined(CAGM.L("cagm tvhelp"), "CAGM-Small", 8, h - 8, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM, 1, color_black)
		surface.SetDrawColor(C.line)
		surface.DrawOutlinedRect(0, 0, w, h)
	end

	local thermal = CAGM.MakeButton(side, CAGM.L("cagm thermal"), C.dim, function() Cam.thermal = not Cam.thermal end)
	thermal:Dock(TOP)
	thermal:SetTall(30)

	function thermal:Think()
		self.Col = Cam.thermal and C.green or C.dim
	end

	local auto = CAGM.MakeButton(side, CAGM.L("cagm auto"), C.amber, function() if IsValid(Cam.mod) then CAGM.SendCmd(ent, CMD.TV_AUTO, Cam.mod) end end)
	auto:Dock(TOP)
	auto:DockMargin(0, 6, 0, 0)
	auto:SetTall(30)
	CAGM.MakeHeader(side, CAGM.L("cagm modules"))
	local launch = CAGM.MakeButton(side, CAGM.L("cagm launch"), C.red, function() if IsValid(Cam.mod) then CAGM.SendCmd(ent, CMD.LAUNCH, Cam.mod) end end)
	launch:Dock(BOTTOM)
	launch:DockMargin(0, 5, 0, 0)
	launch:SetTall(38)
	local link = CAGM.MakeButton(side, CAGM.L("cagm link"), C.blue, function() if IsValid(Cam.mod) then CAGM.SendCmd(ent, CMD.LINK, Cam.mod) end end)
	link:Dock(BOTTOM)
	link:SetTall(38)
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
				local y, sel = (i - 1) * 40, m == Cam.mod
				surface.SetDrawColor(110, 240, 145, sel and 45 or 12)
				surface.DrawRect(2, y + 2, w - 4, 37)
				draw.SimpleText(m.ShortName .. " #" .. m:EntIndex(), "CAGM-Menu", 8, y + 5, sel and C.green or C.text)
				local text, col = CAGM.StatusText(m, ent)
				draw.SimpleText(text, "CAGM-Small", 8, y + 22, col)
			end
		end
	end

	function list:OnMousePressed()
		local _, y = self:CursorPos()
		local m = self.Mods[math.floor(y / 40) + 1]
		if IsValid(m) then Cam.mod, Cam.pos, Cam.yaw, Cam.pitch = m, nil, 0, 0 end
	end

	function frame:OnThink()
		if not IsValid(ent) then return end

		if (self.NextList or 0) < RealTime() then
			self.NextList = RealTime() + .25
			list.Mods = CAGM.FindModules(ent, ent.LinkClasses, function(m) return m:GetRadar() == ent end)
			if not table.HasValue(list.Mods, Cam.mod) then Cam.mod, Cam.pos = list.Mods[1], nil end
		end

		if (self.NextBeat or 0) < RealTime() and Active() then
			self.NextBeat = RealTime() + .5
			CAGM.SendCmd(ent, CMD.TV_WATCH, Cam.mod)
		end

		local mod = IsValid(Cam.mod) and Cam.mod
		local linked = mod and mod:GetRadar() == ent or false
		link:SetEnabled(mod and not linked and not mod:IsFlying() or false)
		auto:SetEnabled(linked and mod:GetHasTarget() or false)
		launch:SetEnabled(linked and select(3, CAGM.StatusText(mod, ent)) or false)
	end

	function frame:OnRemove()
		if Cam.term == ent then Cam.term, Cam.mod, Cam.pos = nil, nil, nil end
	end
end

net.Receive("CAGM_TV", function()
	local ent = net.ReadEntity()
	if IsValid(ent) then OpenTV(ent) end
end)
