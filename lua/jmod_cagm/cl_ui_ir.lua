-- the IR terminal shows a thermal camera instead of a scope: turns through 360 degrees, zooms
local CAGM = JMod.CAGM
local SIZE = 768
local RT, Mat, GrayMat
local Cam = {} -- term, fov, yaw, pitch, thermal, visible; pos/f/r/u/tan describe the last picture
local Capturing = false
CAGM.IRCam = Cam

local function Setup()
	if RT then return end
	RT = GetRenderTargetEx("cagm_ir_rt", SIZE, SIZE, RT_SIZE_LITERAL or 8, MATERIAL_RT_DEPTH_SEPARATE, bit.bor(4, 8), 0, IMAGE_FORMAT_RGBA8888)
	Mat, GrayMat = CAGM.PictureMaterials("cagm_ir", RT)
end

hook.Add("PreRender", "CAGM_IR", function()
	if Capturing or not RT or not Cam.visible or not IsValid(Cam.term) or Cam.term:GetState() ~= 1 then return end
	local ang = Angle(Cam.pitch, Cam.yaw, 0)
	local origin = Cam.term:GetAntennaPos() + ang:Forward() * 10
	Cam.realFov = Cam.fov
	Capturing = true
	render.PushRenderTarget(RT)
	render.Clear(0, 0, 0, 255, true, true)

	local ok, err = pcall(render.RenderView, {
		origin = origin, angles = ang, x = 0, y = 0, w = SIZE, h = SIZE, aspect = 1, fov = Cam.fov, znear = 4,
		drawviewmodel = false, drawviewer = true, drawhud = false, drawmonitors = false, dopostprocess = false, bloomtone = false
	})

	render.PopRenderTarget()
	Capturing = false
	if not ok then ErrorNoHalt("[CAGM] IR camera failed: " .. tostring(err) .. "\n") end
	Cam.pos, Cam.f, Cam.r, Cam.u = origin, ang:Forward(), ang:Right(), ang:Up()
	Cam.tan = math.tan(math.rad(Cam.realFov) / 2)
end)

-- the engine may rescale the field of view, the overlay needs the real one
hook.Add("PreDrawOpaqueRenderables", "CAGM_IR", function()
	if not Capturing or not render.GetViewSetup then return end
	local view = render.GetViewSetup()
	if view and view.fov and view.fov > 1 and view.fov < 170 then Cam.realFov = view.fov end
end)

hook.Add("PostDrawOpaqueRenderables", "CAGM_IR", function(_, sky)
	if Capturing and not sky and Cam.thermal then CAGM.DrawHotEntities() end
end)

local function Project(pos, s)
	local d = pos - Cam.pos
	local z = d:Dot(Cam.f)
	if z <= 1 then return end

	return s / 2 * (1 + d:Dot(Cam.r) / (z * Cam.tan)), s / 2 * (1 - d:Dot(Cam.u) / (z * Cam.tan))
end

-- replaces the behavior of the scope panel in the radar menu
function CAGM.SetupIRView(ent, pic, getContacts, lock, isLocked)
	Setup()
	local C = CAGM.Colors
	Cam.term, Cam.pos, Cam.visible = ent, nil, true
	Cam.fov, Cam.yaw, Cam.pitch, Cam.thermal = 70, ent:GetAngles().y, 0, true
	pic.Size, pic.OX, pic.OY = 1, 0, 0

	function pic:PerformLayout(w, h)
		self.Size = math.min(w, h)
		self.OX, self.OY = (w - self.Size) / 2, (h - self.Size) / 2
	end

	local function Turn(yaw, pitch)
		Cam.yaw = (Cam.yaw + yaw) % 360
		Cam.pitch = math.Clamp(Cam.pitch + pitch, -85, 40)
	end

	function pic:OnMouseWheeled(delta)
		Cam.fov = math.Clamp(Cam.fov * (delta > 0 and .8 or 1.25), 3, 90)

		return true
	end

	function pic:OnMousePressed(code)
		local mx, my = self:CursorPos()

		if code ~= MOUSE_LEFT then
			self.Drag = {mx, my}
			self:MouseCapture(true)

			return
		end

		if not Cam.pos then return end
		local best, bestDist

		for _, c in ipairs(getContacts()) do
			local x, y = Project(c.pos, self.Size)

			if x then
				local d = (self.OX + x - mx) ^ 2 + (self.OY + y - my) ^ 2
				if d < 24 ^ 2 and (not best or d < bestDist) then best, bestDist = c, d end
			end
		end

		if best then lock(best) end
	end

	function pic:OnMouseReleased()
		self.Drag = nil
		self:MouseCapture(false)
	end

	function pic:Think()
		if not IsValid(ent) then return end
		local speed = Cam.fov * FrameTime()
		local dx = (input.IsKeyDown(KEY_A) and 1 or 0) - (input.IsKeyDown(KEY_D) and 1 or 0)
		local dy = (input.IsKeyDown(KEY_S) and 1 or 0) - (input.IsKeyDown(KEY_W) and 1 or 0)
		if dx ~= 0 or dy ~= 0 then Turn(dx * speed, dy * speed) end

		if self.Drag then
			local mx, my = self:CursorPos()
			local k = Cam.fov / self.Size
			Turn((mx - self.Drag[1]) * k, -(my - self.Drag[2]) * k)
			self.Drag = {mx, my}
		end

		-- the head on the mast looks where the operator looks
		ent.ViewYaw, ent.ViewPitch, ent.ViewUntil = Cam.yaw - ent:GetAngles().y, Cam.pitch, CurTime() + .3
	end

	function pic:Paint(w, h)
		surface.SetDrawColor(6, 9, 7)
		surface.DrawRect(0, 0, w, h)
		if not IsValid(ent) then return end
		local s, ox, oy = self.Size, self.OX, self.OY

		if ent:GetState() ~= 1 or not Cam.pos then
			draw.SimpleText(CAGM.L("cagm standby"), "CAGM-Title", w / 2, h / 2, C.amber, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

			return
		end

		surface.SetDrawColor(255, 255, 255)
		surface.SetMaterial(Cam.thermal and GrayMat or Mat)
		surface.DrawTexturedRect(ox, oy, s, s)
		local cx, cy = ox + s / 2, oy + s / 2
		surface.SetDrawColor(210, 255, 215, 170)
		surface.DrawRect(cx - 30, cy, 22, 1)
		surface.DrawRect(cx + 9, cy, 22, 1)
		surface.DrawRect(cx, cy - 30, 1, 22)
		surface.DrawRect(cx, cy + 9, 1, 22)

		-- 360 degree strip: field of view and bearing of every contact
		local by = oy + s - 34
		surface.SetDrawColor(0, 0, 0, 170)
		surface.DrawRect(ox, by, s, 14)
		local function StripX(yaw) return ox + (.5 - math.NormalizeAngle(yaw - Cam.yaw) / 360) * s end
		surface.SetDrawColor(110, 240, 145, 60)
		surface.DrawRect(cx - Cam.fov / 720 * s, by, Cam.fov / 360 * s, 14)

		for i, name in ipairs({"E", "N", "W", "S"}) do
			draw.SimpleText(name, "CAGM-Small", StripX((i - 1) * 90), by + 7, C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		for _, c in ipairs(getContacts()) do
			local locked = isLocked(c)
			local col = locked and C.red or c.friendly and C.blue or C.amber
			local d = c.pos - Cam.pos
			surface.SetDrawColor(col)
			surface.DrawRect(StripX(math.deg(math.atan2(d.y, d.x))) - 1, by, 3, 14)
			local x, y = Project(c.pos, s)

			if x and x > 0 and y > 0 and x < s and y < s then
				surface.DrawOutlinedRect(ox + x - 16, oy + y - 16, 32, 32)
				draw.SimpleTextOutlined(string.format("%s  %d u", c.name, d:Length()), "CAGM-Small", ox + x + 20, oy + y - 8, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black)
			end
		end

		draw.SimpleTextOutlined(string.format("%03d   %d   FOV %d", (90 - Cam.yaw) % 360, -Cam.pitch, Cam.fov), "CAGM-Menu", ox + s - 10, oy + 8, C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP, 1, color_black)
		draw.SimpleTextOutlined(CAGM.L("cagm irhelp"), "CAGM-Small", 8, h - 6, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM, 1, color_black)
		surface.SetDrawColor(C.line)
		surface.DrawOutlinedRect(0, 0, w, h)
	end

	function pic:OnRemove()
		if Cam.term == ent then Cam.term, Cam.pos, Cam.visible = nil, nil, false end
	end
end

function CAGM.ToggleIRThermal()
	Cam.thermal = not Cam.thermal
end
