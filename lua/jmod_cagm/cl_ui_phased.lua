-- the phased array terminal shows a map of the whole area with all contacts on it
local CAGM = JMod.CAGM

-- replaces the behavior of the scope panel in the radar menu
function CAGM.SetupMapView(ent, map, getContacts, lock, isLocked, isSelected)
	local C = CAGM.Colors
	local mins, maxs = ent:GetMapMins(), ent:GetMapMaxs()
	local maxHalf = math.max((maxs.x - mins.x) / 2, (maxs.y - mins.y) / 2, 1024)
	-- view: center and half size in units. starts with everything in sight
	map.X, map.Y, map.Half = (mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, maxHalf
	map.Size, map.OX, map.OY = 1, 0, 0

	function map:ToScreen(pos)
		local k = self.Size / (self.Half * 2)

		return self.OX + (pos.x - self.X + self.Half) * k, self.OY + (self.Y + self.Half - pos.y) * k
	end

	function map:ToWorld(px, py)
		local k = self.Half * 2 / self.Size

		return self.X - self.Half + (px - self.OX) * k, self.Y + self.Half - (py - self.OY) * k
	end

	-- the picture is retaken shortly after the view stops moving
	function map:Changed()
		self.X, self.Y = math.Clamp(self.X, mins.x, maxs.x), math.Clamp(self.Y, mins.y, maxs.y)
		self.Dirty = SysTime() + .15
	end

	function map:PerformLayout(w, h)
		self.Size = math.min(w, h)
		self.OX, self.OY = (w - self.Size) / 2, (h - self.Size) / 2
		self:Changed()
	end

	function map:OnMouseWheeled(delta)
		-- zoom around the cursor
		local mx, my = self:CursorPos()
		local wx, wy = self:ToWorld(mx, my)
		self.Half = math.Clamp(self.Half * (delta > 0 and .8 or 1.25), 512, maxHalf)
		local nx, ny = self:ToWorld(mx, my)
		self.X, self.Y = self.X + wx - nx, self.Y + wy - ny
		self:Changed()

		return true
	end

	function map:OnMousePressed(code)
		local mx, my = self:CursorPos()

		if code ~= MOUSE_LEFT then
			self.Drag = {mx, my}
			self:MouseCapture(true)

			return
		end

		local best, bestDist

		for _, c in ipairs(getContacts()) do
			local x, y = self:ToScreen(CAGM.ContactPos(c))
			local d = (x - mx) ^ 2 + (y - my) ^ 2
			if d < 16 ^ 2 and (not best or d < bestDist) then best, bestDist = c, d end
		end

		if best then lock(best) end
	end

	function map:OnMouseReleased()
		self.Drag = nil
		self:MouseCapture(false)
	end

	function map:Think()
		if self.Dirty and SysTime() > self.Dirty then
			self.Dirty = nil
			self.Shot = {x = self.X, y = self.Y, half = self.Half}
			CAGM.RequestMapShot(self.X, self.Y, self.Half, mins, maxs)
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

	function map:Paint(w, h)
		surface.SetDrawColor(6, 13, 8)
		surface.DrawRect(0, 0, w, h)
		if not IsValid(ent) then return end
		local k = self.Size / (self.Half * 2)

		if self.Shot then
			-- dimmed, so that the contacts stand out
			local s = self.Shot
			local x0, y0 = self:ToScreen(Vector(s.x - s.half, s.y + s.half, 0))
			surface.SetDrawColor(95, 130, 105)
			surface.SetMaterial(CAGM.GetMapMaterial())
			surface.DrawTexturedRect(x0, y0, s.half * 2 * k, s.half * 2 * k)
		end

		-- grid of full hundreds of meters
		local step = 100 * CAGM.UNITS_PER_METER
		while self.Half * 2 / step > 9 do step = step * 2 end
		surface.SetDrawColor(140, 230, 160, 35)

		for x = math.ceil((self.X - self.Half) / step) * step, self.X + self.Half, step do
			surface.DrawRect(self.OX + (x - self.X + self.Half) * k, self.OY, 1, self.Size)
		end

		for y = math.ceil((self.Y - self.Half) / step) * step, self.Y + self.Half, step do
			surface.DrawRect(self.OX, self.OY + (self.Y + self.Half - y) * k, self.Size, 1)
		end

		draw.SimpleTextOutlined("# " .. CAGM.DistText(step), "CAGM-Small", w - 8, h - 8, C.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM, 1, color_black)
		local station = ent:GetStation()

		if IsValid(station) then
			local x, y = self:ToScreen(station:GetPos())
			surface.SetDrawColor(C.blue)
			surface.DrawOutlinedRect(x - 6, y - 6, 13, 13)
			surface.DrawRect(x - 2, y - 2, 5, 5)
		end

		if ent:GetState() < 1 or not ent:GetRunningStation() then
			draw.SimpleTextOutlined(CAGM.L(IsValid(station) and "cagm standby" or "cagm phased nostation"), "CAGM-Title", w / 2, h / 2, C.amber, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 2, color_black)
		else
			-- names only while there is room for them
			local names = self.Half < 6000 or #getContacts() < 25

			for _, c in ipairs(getContacts()) do
				local pos = CAGM.ContactPos(c)
				local x, y = self:ToScreen(pos)

				if x > 0 and y > 0 and x < w and y < h then
					local locked = isLocked(c)
					local col = locked and C.red or c.friendly and C.blue or c.air and C.amber or C.green
					surface.SetDrawColor(col)

					if c.air then
						-- aircraft: triangle and a line to where it is going to be in two seconds
						surface.DrawLine(x - 5, y + 4, x + 5, y + 4)
						surface.DrawLine(x - 5, y + 4, x, y - 6)
						surface.DrawLine(x + 5, y + 4, x, y - 6)
						local tx, ty = self:ToScreen(pos + c.vel * 2)
						surface.DrawLine(x, y, tx, ty)
					else
						surface.DrawRect(x - 2, y - 2, 5, 5)
					end

					if locked or isSelected(c) then surface.DrawOutlinedRect(x - 11, y - 11, 23, 23) end
					if names or locked then draw.SimpleTextOutlined(c.name, "CAGM-Small", x + 13, y - 7, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black) end
				end
			end
		end

		draw.SimpleTextOutlined(CAGM.L("cagm phasedhelp"), "CAGM-Small", 8, h - 8, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM, 1, color_black)
		surface.SetDrawColor(C.line)
		surface.DrawOutlinedRect(0, 0, w, h)
	end
end
