-- the screen of the SARH radar
local CAGM = JMod.CAGM
local Contacts = {} -- [radar] = {time, list}

net.Receive("CAGM_Contacts", function()
	local radar, n, list = net.ReadEntity(), net.ReadUInt(8), {}

	for i = 1, n do
		list[i] = {
			index = net.ReadUInt(13),
			name = net.ReadString(),
			friendly = net.ReadBool(),
			air = net.ReadBool(),
			pos = Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat()),
			vel = Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat()),
			time = CurTime()
		}
		list[i].speed = list[i].vel:Length()
	end

	if IsValid(radar) then Contacts[radar] = list end
end)

-- the list arrives four times a second, a fast aircraft is somewhere else by the time it is drawn
function CAGM.ContactPos(c)
	local ent = Entity(c.index)
	if IsValid(ent) and not ent:IsDormant() then return ent:LocalToWorld(ent:OBBCenter()) end

	return c.pos + c.vel * math.Clamp(CurTime() - c.time, 0, 1)
end

local function OpenRadar(ent)
	local C, CMD = CAGM.Colors, CAGM.CMD
	local frame = CAGM.MakeFrame(ent, CAGM.L(ent.MenuTitle), 1000, 700)
	Contacts[ent] = {}
	local side = vgui.Create("DPanel", frame)
	side:Dock(RIGHT)
	side:SetWide(310)
	side:DockMargin(8, 6, 4, 4)
	side.Paint = nil
	local scope = vgui.Create("DPanel", frame)
	scope:Dock(FILL)
	scope:DockMargin(4, 6, 0, 4)
	scope:SetCursor("crosshair")
	scope.Range = ent:GetRange()
	local selected -- contact index

	local function IsLocked(c)
		local lock = ent:GetLock()

		return IsValid(lock) and lock:EntIndex() == c.index
	end

	local function Lock(c)
		selected = c.index
		local target = Entity(c.index)
		if IsValid(target) then CAGM.SendCmd(ent, CMD.LOCK, target) end
	end

	-- north (+Y) is up, like on the GNSS map
	function scope:ToScreen(pos)
		local d = pos - ent:GetPos()
		local r = math.min(self:GetWide(), self:GetTall()) / 2 - 16
		local k = r / self.Range

		return self:GetWide() / 2 + d.x * k, self:GetTall() / 2 - d.y * k, r
	end

	function scope:OnMouseWheeled(delta)
		self.Range = math.Clamp(self.Range * (delta > 0 and .8 or 1.25), 1000, ent:GetRange())

		return true
	end

	function scope:OnMousePressed()
		local mx, my = self:CursorPos()
		local best, bestDist

		for _, c in ipairs(Contacts[ent] or {}) do
			local x, y = self:ToScreen(c.pos)
			local d = (x - mx) ^ 2 + (y - my) ^ 2
			if d < 18 ^ 2 and (not best or d < bestDist) then best, bestDist = c, d end
		end

		if best then Lock(best) end
	end

	function scope:Paint(w, h)
		surface.SetDrawColor(6, 13, 8)
		surface.DrawRect(0, 0, w, h)
		if not IsValid(ent) then return end
		local cx, cy = w / 2, h / 2
		local r = math.min(w, h) / 2 - 16

		for i = 1, 4 do
			surface.DrawCircle(cx, cy, r * i / 4, 80, 180, 105, i == 4 and 200 or 80)
			draw.SimpleText(CAGM.DistText(self.Range * i / 4), "CAGM-Small", cx + 4, cy - r * i / 4 + 2, Color(110, 180, 125, 160))
		end

		surface.SetDrawColor(80, 180, 105, 60)
		surface.DrawLine(cx - r, cy, cx + r, cy)
		surface.DrawLine(cx, cy - r, cx, cy + r)

		if ent:GetState() < 1 then
			draw.SimpleText(CAGM.L("cagm standby"), "CAGM-Title", cx, cy, C.amber, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

			return
		end

		-- sweep with an afterglow, in step with the dish
		local yaw = math.rad((ent.HeadYaw or 0) + ent:GetAngles().y)

		for i = 0, 24 do
			local a = yaw - math.rad(i * 1.4)
			surface.SetDrawColor(110, 255, 150, 150 - i * 6)
			surface.DrawLine(cx, cy, cx + math.cos(a) * r, cy - math.sin(a) * r)
		end

		for _, c in ipairs(Contacts[ent] or {}) do
			local x, y = self:ToScreen(c.pos)

			if (x - cx) ^ 2 + (y - cy) ^ 2 <= r * r then
				local locked = IsLocked(c)
				local col = locked and C.red or c.friendly and C.blue or C.green
				surface.SetDrawColor(col)
				surface.DrawRect(x - 3, y - 3, 7, 7)

				if locked then
					surface.DrawOutlinedRect(x - 11, y - 11, 23, 23)
					surface.DrawLine(cx, cy, x, y)
				elseif selected == c.index then
					surface.DrawCircle(x, y, 11, col.r, col.g, col.b, 160)
				end

				draw.SimpleText(c.name, "CAGM-Small", x + 14, y - 12, col)
				draw.SimpleText("H " .. CAGM.DistText(c.pos.z - ent:GetPos().z), "CAGM-Small", x + 14, y + 1, C.dim)
			end
		end

		-- own missiles in flight
		for _, m in ipairs(CAGM.FindModules(ent, ent.LinkClasses, function() return true end)) do
			if m:GetRadar() == ent and m:IsFlying() then
				local x, y = self:ToScreen(m:GetPos())
				draw.SimpleText("M", "CAGM-Menu", x, y, C.amber, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end

		draw.SimpleText(CAGM.L("cagm radarhelp"), "CAGM-Small", 8, h - 8, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		surface.SetDrawColor(C.line)
		surface.DrawOutlinedRect(0, 0, w, h)
	end

	if ent.CameraView then CAGM.SetupIRView(ent, scope, function() return Contacts[ent] or {} end, Lock, IsLocked) end
	if ent.MapView then CAGM.SetupMapView(ent, scope, function() return Contacts[ent] or {} end, Lock, IsLocked, function(c) return c.index == selected end) end
	-------------------------------------------------------- side panel
	local power = CAGM.MakeButton(side, function() return CAGM.L(IsValid(ent) and ent:GetState() == 1 and "cagm power off" or "cagm power on") end, C.amber, function() CAGM.SendCmd(ent, CMD.POWER) end)
	power:Dock(TOP)
	power:SetTall(30)

	if ent.CameraView then
		local thermal = CAGM.MakeButton(side, CAGM.L("cagm thermal"), C.green, CAGM.ToggleIRThermal)
		thermal:Dock(TOP)
		thermal:DockMargin(0, 5, 0, 0)
		thermal:SetTall(26)
	end
	CAGM.MakeHeader(side, function() return CAGM.L("cagm contacts") .. "  " .. #(Contacts[ent] or {}) end)
	local list = vgui.Create("DPanel", side)
	list:Dock(TOP)
	list:SetTall(230)

	function list:Paint(w, h)
		surface.SetDrawColor(C.panel)
		surface.DrawRect(0, 0, w, h)
		local cs = Contacts[ent] or {}
		self.First = math.Clamp(self.First or 0, 0, math.max(#cs - math.floor(h / 36), 0)) -- scrolled by the wheel
		if #cs == 0 then draw.SimpleText(CAGM.L("cagm nocontacts"), "CAGM-Small", w / 2, 12, C.dim, TEXT_ALIGN_CENTER) end

		for i, c in ipairs(cs) do
			local y = (i - 1 - self.First) * 36
			if y > h - 36 then break end

			if y >= 0 then
				local locked = IsLocked(c)
				local col = locked and C.red or c.friendly and C.blue or C.text
				surface.SetDrawColor(col.r, col.g, col.b, (locked or selected == c.index) and 45 or 12)
				surface.DrawRect(2, y + 2, w - 4, 33)
				draw.SimpleText(c.name, "CAGM-Menu", 8, y + 3, col)
				draw.SimpleText(string.format("%s   H %s   V %s", CAGM.DistText(c.pos:Distance(ent:GetPos())), CAGM.DistText(c.pos.z - ent:GetPos().z), CAGM.SpeedText(c.speed)), "CAGM-Small", 8, y + 19, C.dim)
			end
		end
	end

	function list:OnMouseWheeled(delta)
		self.First = (self.First or 0) - delta * 2

		return true
	end

	function list:OnMousePressed()
		local _, y = self:CursorPos()
		local c = (Contacts[ent] or {})[math.floor(y / 36) + 1 + (self.First or 0)]
		if c then Lock(c) end
	end

	local unlock = CAGM.MakeButton(side, CAGM.L("cagm unlock"), C.red, function() CAGM.SendCmd(ent, CMD.UNLOCK) end)
	unlock:Dock(TOP)
	unlock:DockMargin(0, 5, 0, 0)
	unlock:SetTall(26)
	CAGM.MakeHeader(side, CAGM.L("cagm modules"))
	local buttons = vgui.Create("DPanel", side)
	buttons:Dock(BOTTOM)
	buttons:SetTall(42)
	buttons.Paint = nil
	local mods = vgui.Create("DPanel", side)
	mods:Dock(FILL)
	mods:DockMargin(0, 0, 0, 6)
	mods.Mods = {}
	local link = CAGM.MakeButton(buttons, CAGM.L("cagm link"), C.blue, function() if IsValid(mods.Sel) then CAGM.SendCmd(ent, CMD.LINK, mods.Sel) end end)
	link:Dock(LEFT)
	link:SetWide(130)
	link:DockMargin(0, 0, 5, 0)
	local launch = CAGM.MakeButton(buttons, CAGM.L("cagm launch"), C.red, function() if IsValid(mods.Sel) then CAGM.SendCmd(ent, CMD.LAUNCH, mods.Sel) end end)
	launch:Dock(FILL)

	local function Status(m)
		return CAGM.StatusText(m, ent)
	end

	function mods:Paint(w, h)
		surface.SetDrawColor(C.panel)
		surface.DrawRect(0, 0, w, h)
		if #self.Mods == 0 then draw.DrawText(CAGM.L("cagm nomodules"), "CAGM-Small", w / 2, 12, C.dim, TEXT_ALIGN_CENTER) end

		for i, m in ipairs(self.Mods) do
			if IsValid(m) then
				local y, sel = (i - 1) * 40, m == self.Sel
				surface.SetDrawColor(110, 240, 145, sel and 45 or 12)
				surface.DrawRect(2, y + 2, w - 4, 37)
				draw.SimpleText(m.ShortName .. " #" .. m:EntIndex(), "CAGM-Menu", 8, y + 5, sel and C.green or C.text)
				local text, col = Status(m)
				draw.SimpleText(text, "CAGM-Small", 8, y + 22, col)
			end
		end
	end

	function mods:OnMousePressed()
		local _, y = self:CursorPos()
		local m = self.Mods[math.floor(y / 40) + 1]
		if IsValid(m) then self.Sel = m end
	end

	function frame:OnThink()
		if not IsValid(ent) then return end

		if (self.NextBeat or 0) < RealTime() then
			self.NextBeat = RealTime() + 1
			CAGM.SendCmd(ent, CMD.VIEWING)
		end

		if (self.NextList or 0) < RealTime() then
			self.NextList = RealTime() + .25
			mods.Mods = CAGM.FindModules(ent, ent.LinkClasses, function(m) return m:GetRadar() == ent end)
			if not table.HasValue(mods.Mods, mods.Sel) then mods.Sel = mods.Mods[1] end
		end

		local sel = IsValid(mods.Sel) and mods.Sel
		local ready = sel and select(3, Status(sel))
		link:SetEnabled(sel and sel:GetRadar() ~= ent and not sel:IsFlying() or false)
		launch:SetEnabled(ready and IsValid(ent:GetLock()) or false)
		unlock:SetEnabled(IsValid(ent:GetLock()))
	end

	function frame:OnRemove()
		Contacts[ent] = nil
	end
end

net.Receive("CAGM_Radar", function()
	local ent = net.ReadEntity()
	if IsValid(ent) then OpenRadar(ent) end
end)
