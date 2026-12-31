-- fonts, shared drawing helpers and the RWR scope on the HUD
local CAGM = JMod.CAGM
surface.CreateFont("CAGM-Title", {font = "Roboto", size = 38, weight = 800, extended = true, antialias = true})
surface.CreateFont("CAGM-Text", {font = "Roboto", size = 22, weight = 600, extended = true, antialias = true})
surface.CreateFont("CAGM-Menu", {font = "Roboto", size = 17, weight = 600, extended = true, antialias = true})
surface.CreateFont("CAGM-Small", {font = "Roboto", size = 14, weight = 500, extended = true, antialias = true})

CAGM.Colors = {
	back = Color(17, 21, 18, 250),
	panel = Color(27, 33, 28),
	line = Color(70, 92, 74),
	text = Color(205, 222, 205),
	dim = Color(125, 145, 128),
	green = Color(110, 240, 145),
	amber = Color(250, 195, 60),
	red = Color(250, 75, 55),
	blue = Color(100, 175, 255)
}

-- fn(w, h) paints the screen of a terminal in pixels
function CAGM.DrawConsoleScreen(ent, fn)
	local S = CAGM.ConsoleScreen
	local t = math.rad(S.tilt)
	local normal = Vector(math.cos(t), 0, math.sin(t))
	local ang = Vector(0, 1, 0):AngleEx(normal)
	local scale = .04
	local w, h = S.w / scale, S.h / scale
	local center = ent:OBBCenter() + Vector(S.center[1], S.center[2], S.center[3]) + normal * .12
	local corner = center - ang:Forward() * S.w / 2 - ang:Right() * S.h / 2
	cam.Start3D2D(ent:LocalToWorld(corner), ent:LocalToWorldAngles(ang), scale)
	fn(w, h)
	cam.End3D2D()
end

local LevelColors = {CAGM.Colors.green, CAGM.Colors.amber, CAGM.Colors.red}
local LevelSigns = {"S", "L", "M"}

-- upYaw: world yaw that points to the top of the scope
function CAGM.DrawRWRScope(rwr, cx, cy, r, upYaw)
	surface.DrawCircle(cx, cy, r, 90, 170, 110, 200)
	surface.DrawCircle(cx, cy, r * .62, 90, 170, 110, 110)
	surface.DrawCircle(cx, cy, r * .25, 90, 170, 110, 110)
	surface.SetDrawColor(90, 170, 110, 110)
	surface.DrawLine(cx - r, cy, cx + r, cy)
	surface.DrawLine(cx, cy - r, cx, cy + r)
	local from = rwr:GetPos()

	for i = 1, rwr.MAX_THREATS do
		local level = rwr["GetThreatLevel" .. i](rwr)

		if level > 0 and (level < 3 or CurTime() % .24 < .16) then
			local d = rwr["GetThreatPos" .. i](rwr) - from
			local rel = math.atan2(d.y, d.x) - math.rad(upYaw)
			local dist = r * (level == 3 and .3 or level == 2 and .55 or .82)
			local x, y = cx - math.sin(rel) * dist, cy - math.cos(rel) * dist
			local col = LevelColors[level]
			surface.DrawCircle(x, y, r * .13, col.r, col.g, col.b, 255)
			draw.SimpleText(LevelSigns[level], "CAGM-Menu", x, y, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
end

hook.Add("HUDPaint", "CAGM_RWR", function()
	local ply = LocalPlayer()
	if not (IsValid(ply) and ply:InVehicle()) then return end
	local rwr = ply:GetNW2Entity("CAGM_RWR")
	if not IsValid(rwr) or not rwr.GetThreatLevel1 then return end
	local C = CAGM.Colors
	local r = math.max(58, ScrH() * .075)
	local cx, cy = ScrW() - r - 36, ScrH() * .55
	draw.RoundedBox(8, cx - r - 14, cy - r - 36, r * 2 + 28, r * 2 + 88, Color(10, 14, 11, 190))
	local level = rwr:GetLevel()
	local names = {"cagm rwr search", "cagm rwr lock", "cagm rwr launch"}
	local flash = level == 3 and CurTime() % .3 < .15
	draw.SimpleText(level > 0 and CAGM.L(names[level]) or CAGM.L("cagm rwr clear"), "CAGM-Menu", cx, cy - r - 20, flash and color_white or LevelColors[level] or C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	CAGM.DrawRWRScope(rwr, cx, cy, r, EyeAngles().y)
	draw.SimpleText(CAGM.L("cagm flares") .. " " .. rwr:GetFlares(), "CAGM-Menu", cx - r, cy + r + 10, rwr:GetFlares() > 0 and C.text or C.red)
	draw.SimpleText(CAGM.L("cagm chaff") .. " " .. rwr:GetChaff(), "CAGM-Menu", cx + r, cy + r + 10, rwr:GetChaff() > 0 and C.text or C.red, TEXT_ALIGN_RIGHT)
	draw.SimpleText(rwr:GetAuto() and "AUTO" or "MANUAL", "CAGM-Small", cx, cy + r + 32, rwr:GetAuto() and C.green or C.amber, TEXT_ALIGN_CENTER)
end)

---------------------------------------------------------------- menu helpers
function CAGM.SendCmd(ent, cmd, ...)
	net.Start("CAGM_Cmd")
	net.WriteEntity(ent)
	net.WriteUInt(cmd, 4)

	for _, arg in ipairs({...}) do
		if isvector(arg) then
			net.WriteFloat(arg.x)
			net.WriteFloat(arg.y)
			net.WriteFloat(arg.z)
		elseif isentity(arg) then
			net.WriteEntity(arg)
		end
	end

	net.SendToServer()
end

net.Receive("CAGM_Result", function() surface.PlaySound(net.ReadBool() and "snds_jack_gmod/ez_gui/click_smol.ogg" or "snds_jack_gmod/ez_gui/miss.ogg") end)

function CAGM.MakeFrame(ent, title, w, h)
	local C = CAGM.Colors
	if IsValid(CAGM.Menu) then CAGM.Menu:Remove() end
	local f = vgui.Create("DFrame")
	CAGM.Menu = f
	f:SetSize(math.min(ScrW() - 20, w), math.min(ScrH() - 20, h))
	f:Center()
	f:SetTitle("")
	f:MakePopup()

	function f:Paint(pw, ph)
		draw.RoundedBox(6, 0, 0, pw, ph, C.back)
		surface.SetDrawColor(C.line)
		surface.DrawOutlinedRect(0, 0, pw, ph)
		surface.DrawRect(0, 28, pw, 1)
		draw.SimpleText(title, "CAGM-Menu", 12, 14, C.green, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	local BaseThink = f.Think -- dragging lives there

	function f:Think()
		if BaseThink then BaseThink(self) end
		local ply = LocalPlayer()
		if not IsValid(ent) or ent:GetState() < 0 or not ply:Alive() or ent:GetPos():Distance(ply:GetPos()) > CAGM.USE_RANGE then return self:Close() end
		if self.OnThink then self:OnThink() end
	end

	return f
end

function CAGM.MakeButton(parent, text, col, click)
	local C = CAGM.Colors
	local b = vgui.Create("DButton", parent)
	b:SetText("")
	b.Label, b.Col = text, col or C.green

	function b:Paint(w, h)
		local on = self:IsEnabled()
		local c = on and self.Col or C.dim
		surface.SetDrawColor(c.r, c.g, c.b, on and (self:IsDown() and 110 or self:IsHovered() and 70 or 30) or 12)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(c.r, c.g, c.b, on and 200 or 70)
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText(isfunction(self.Label) and self.Label() or self.Label, "CAGM-Menu", w / 2, h / 2, on and c or Color(c.r, c.g, c.b, 120), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	b.DoClick = click

	return b
end

function CAGM.MakeHeader(parent, text)
	local l = vgui.Create("DPanel", parent)
	l:Dock(TOP)
	l:DockMargin(0, 8, 0, 4)
	l:SetTall(20)

	function l:Paint(w, h)
		draw.SimpleText(isfunction(text) and text() or text, "CAGM-Menu", 0, h / 2, CAGM.Colors.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	return l
end

-- text, color, ready to launch
function CAGM.StatusText(m, ent)
	local C = CAGM.Colors
	if m:IsFlying() then return CAGM.L("cagm inflight"), C.amber end
	if m:GetRadar() ~= ent then return CAGM.L("cagm unlinked"), C.dim end
	local key, ready = m:LaunchStatus()

	return ready and CAGM.L(key) or CAGM.L("cagm linked") .. ", " .. CAGM.L(key), ready and C.green or C.amber, ready
end

-- modules of a class (or a set of classes) around a terminal, nearest first. extra(mod) may let distant ones in
function CAGM.FindModules(ent, class, extra)
	local out = {}

	for c in pairs(istable(class) and class or {[class] = true}) do
		if isstring(c) and (not istable(class) or class[c] == true) then
			for _, m in ipairs(ents.FindByClass(c)) do
				local near = m:GetPos():DistToSqr(ent:GetPos()) <= CAGM.LINK_RANGE ^ 2
				local parent = m:GetParent() -- rockets on a launcher are fired through the launcher
				local loaded = IsValid(parent) and parent.IsRocketLauncher
				if not loaded and (near or (extra and extra(m))) then out[#out + 1] = m end
			end
		end
	end

	table.sort(out, function(a, b)
		local da, db = a:GetPos():DistToSqr(ent:GetPos()), b:GetPos():DistToSqr(ent:GetPos())
		if da == db then return a:EntIndex() < b:EntIndex() end

		return da < db
	end)

	return out
end
