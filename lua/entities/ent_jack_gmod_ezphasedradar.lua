-- a building, 6 x 6 x 6 meters: four fixed antenna arrays that watch the whole map. Operated from an EZ Phased Array Terminal
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezmachine_base"
ENT.PrintName = "EZ Phased Array Radar"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.Information = "Sees the whole map, comes with its terminal"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Model = "models/hunter/blocks/cube075x075x075.mdl" -- never seen, the shape below is used for collisions
ENT.Mass = 20000
ENT.SpawnHeight = 158
ENT.JModPreferredCarryAngles = Angle(0, 0, 0)
ENT.IsPhasedRadar = true

ENT.StaticPerfSpecs = {
	MaxDurability = 1500,
	MaxElectricity = 1000,
	Armor = 3
}

ENT.Half = 157.5 -- 3 meters
ENT.TopHalf = 72 -- half width of the roof
ENT.PowerUse = .1 -- per tenth of a second
ENT.TerminalClass = "ent_jack_gmod_ezphasedterminal"

local STATE_OFF, STATE_ON = 0, 1

-- the same shape on server and client, so that predicted movement and traces agree
function ENT:BuildShape()
	local h, t = self.Half, self.TopHalf
	local points = {}

	for _, s in ipairs({{1, 1}, {1, -1}, {-1, 1}, {-1, -1}}) do
		points[#points + 1] = Vector(s[1] * h, s[2] * h, -h)
		points[#points + 1] = Vector(s[1] * t, s[2] * t, h)
	end

	self:PhysicsInitConvex(points)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	self:EnableCustomCollisions(true)
	self:SetCollisionBounds(Vector(-h, -h, -h), Vector(h, h, h))
	local phys = self:GetPhysicsObject()

	if IsValid(phys) then
		phys:SetMass(self.Mass)
		phys:EnableMotion(false) -- it stands on its foundation, the physgun can still move it
	end
end

-- points the beams start from: above the roof and in front of every array
function ENT:GetArrayPoints()
	if not self.ArrayPoints then
		local h, t = self.Half, self.TopHalf
		local out = (h + t) / 2 + 6
		self.ArrayPoints = {Vector(0, 0, h + 20), Vector(out, 0, 0), Vector(-out, 0, 0), Vector(0, out, 0), Vector(0, -out, 0)}
	end

	return self.ArrayPoints
end

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:CustomInit()
		self:BuildShape()
		self:DrawShadow(false)
		self.EZinstalled = true
		self.NextUseTime = 0

		-- it comes with its terminal, however it was made. copies of the duplicator bring their own
		timer.Simple(.1, function()
			if IsValid(self) and not self.NoTerminal then self:MakeTerminal() end
		end)
	end

	function ENT:MakeTerminal()
		self.NoTerminal = true
		local term = ents.Create(self.TerminalClass)
		if not IsValid(term) then return end
		local pos = self:LocalToWorld(Vector(self.Half + 50, 0, -self.Half + 20))
		local tr = util.TraceLine({start = pos + Vector(0, 0, 60), endpos = pos - Vector(0, 0, 200), mask = MASK_SOLID, filter = self})
		if tr.Hit and not tr.StartSolid then pos = tr.HitPos + Vector(0, 0, 19) end
		term:SetPos(pos)
		term:SetAngles(Angle(0, self:GetAngles().y, 0))
		JMod.SetEZowner(term, JMod.GetEZowner(self))
		term.SpawnFull = self.SpawnFull
		term:Spawn()
		term:Activate()
		term:SetStation(self)
		self:DeleteOnRemove(term) -- goes away with an undo
		self.Terminal = term

		return term
	end

	function ENT:TurnOn(ply)
		if self:GetState() ~= STATE_OFF then return self:GetState() == STATE_ON end

		if self:GetElectricity() <= 0 then
			JMod.Hint(ply or JMod.GetEZowner(self), "nopower")

			return false
		end

		self:SetState(STATE_ON)
		self:EmitSound("snds_jack_gmod/ezsentry_startup.ogg", 80, 60)

		return true
	end

	function ENT:TurnOff()
		if self:GetState() <= STATE_OFF then return end
		self:SetState(STATE_OFF)
		self:EmitSound("snds_jack_gmod/ezsentry_shutdown.ogg", 80, 60)
	end

	-- a wreck leaves its terminal behind, it can be linked to a new radar
	function ENT:OnBreak()
		if IsValid(self.Terminal) then self:DontDeleteOnRemove(self.Terminal) end
	end

	function ENT:Use(ply)
		if not (IsValid(ply) and ply:IsPlayer()) or self.NextUseTime > CurTime() then return end
		self.NextUseTime = CurTime() + .5
		if self:GetState() < 0 then return JMod.Hint(ply, "destroyed") end
		if not JMod.ShouldAllowControl(self, ply, true) then return end
		if not IsValid(JMod.GetEZowner(self)) then JMod.SetEZowner(self, ply) end

		if JMod.IsAltUsing(ply) then
			if self:GetState() == STATE_ON then self:TurnOff() else self:TurnOn(ply) end
		else
			JMod.Hint(ply, "cagm hint phased")
		end
	end

	-- does any of the arrays have a free line to this entity
	function ENT:CanReach(ent)
		if self:GetState() ~= STATE_ON then return false end
		local target = self:WorldToLocal(CAGM.TargetPos(ent))

		for i, point in ipairs(self:GetArrayPoints()) do
			-- an array does not look through its own building
			if (i == 1 or point:Dot(target - point) > 0) and CAGM.CanSeeEntity(self:LocalToWorld(point), ent) then return true end
		end

		return false
	end

	function ENT:Think()
		if self:GetState() == STATE_ON then self:ConsumeElectricity(self.PowerUse) end
		self:NextThink(CurTime() + .1)

		return true
	end

	function ENT:OnPostEntityPaste()
		self.NoTerminal, self.Terminal, self.NextUseTime = true, nil, 0
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	local Glow = Material("sprites/light_glow02_add")
	CAGM.SetupRender(ENT)

	function ENT:CustomInit()
		self:BuildShape()
		self:DrawShadow(false)
	end

	-- the collision shape of the client has to be taken along by hand
	function ENT:Think()
		local phys = self:GetPhysicsObject()

		if IsValid(phys) then
			phys:EnableMotion(false)
			phys:SetPos(self:GetPos())
			phys:SetAngles(self:GetAngles())
		end
	end

	function ENT:Draw()
		self:SetRenderBounds(Vector(-170, -170, -165), Vector(170, 170, 230))
		CAGM.DrawPart(self, CAGM.GetModel("phased_station"), Matrix())
		if self:GetState() ~= STATE_ON then return end
		-- warning lights on the roof
		if CurTime() % 1.6 > .5 then return end
		render.SetMaterial(Glow)
		for _, s in ipairs({-1, 1}) do render.DrawSprite(self:LocalToWorld(Vector(s * 62, s * 62, 168)), 60, 60, Color(255, 40, 30)) end
	end

	language.Add("ent_jack_gmod_ezphasedradar", "EZ Phased Array Radar")
end
