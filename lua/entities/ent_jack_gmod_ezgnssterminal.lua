-- map terminal: pick a coordinate, upload it into a CAGM GNSS nearby
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezmachine_base"
ENT.PrintName = "EZ GNSS Terminal"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.Information = "Pick a coordinate, upload it into a CAGM GNSS"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Model = "models/hunter/blocks/cube075x075x075.mdl" -- collision only
ENT.Mass = 100
ENT.SpawnHeight = 20
ENT.JModPreferredCarryAngles = Angle(0, 180, 0)
ENT.EZbuoyancy = .3

ENT.StaticPerfSpecs = {
	MaxDurability = 100,
	MaxElectricity = 100,
	Armor = 1
}

function ENT:CustomSetupDataTables()
	self:NetworkVar("Vector", 0, "Target")
	self:NetworkVar("Bool", 0, "HasTarget")
end

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:Use(ply)
		if not (IsValid(ply) and ply:IsPlayer()) then return end
		if self:GetState() < 0 then return JMod.Hint(ply, "destroyed") end
		if self:GetElectricity() <= 0 then return JMod.Hint(ply, "nopower") end
		if not IsValid(JMod.GetEZowner(self)) then JMod.SetEZowner(self, ply) end
		CAGM.OpenMap(self, ply)
		JMod.Hint(ply, "cagm hint terminal")
	end

	function ENT:ChooseTarget(pos)
		if self:GetState() < 0 or self:GetElectricity() <= 0 then return end
		self:ConsumeElectricity(.2)
		self:SetTarget(pos)
		self:SetHasTarget(true)
	end

	function ENT:ClearTarget()
		self:SetHasTarget(false)
	end

	function ENT:Upload(mod)
		if self:GetState() < 0 or self:GetElectricity() <= 0 or not self:GetHasTarget() then return false end
		if not mod:Upload(self:GetTarget()) then return false end
		self:ConsumeElectricity(1)
		self:EmitSound("snd_jack_uisuccess.ogg", 65, 100)

		return true
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	CAGM.SetupRender(ENT)

	function ENT:Draw()
		self:SetRenderBounds(Vector(-40, -40, -40), Vector(40, 40, 60))
		CAGM.DrawPart(self, CAGM.GetModel("terminal"), CAGM.BaseMatrix(self))
		if self:GetState() < 0 or self:GetElectricity() <= 0 or EyePos():DistToSqr(self:GetPos()) > 600 * 600 then return end

		CAGM.DrawConsoleScreen(self, function(w, h)
			surface.SetDrawColor(90, 220, 130, 35)
			for i = 1, 11 do surface.DrawRect(w * i / 12, 0, 1, h) end
			for i = 1, 6 do surface.DrawRect(0, h * i / 7, w, 1) end
			draw.SimpleText(CAGM.L("cagm map title"), "CAGM-Title", w / 2, 30, Color(120, 255, 160), TEXT_ALIGN_CENTER)

			if self:GetHasTarget() then
				local t = self:GetTarget()
				draw.SimpleText(CAGM.L("cagm target"), "CAGM-Text", w / 2, 95, Color(120, 220, 150), TEXT_ALIGN_CENTER)
				draw.SimpleText(string.format("X %d", t.x), "CAGM-Title", w / 2, 130, Color(255, 200, 60), TEXT_ALIGN_CENTER)
				draw.SimpleText(string.format("Y %d", t.y), "CAGM-Title", w / 2, 175, Color(255, 200, 60), TEXT_ALIGN_CENTER)
				draw.SimpleText(string.format("Z %d", t.z), "CAGM-Title", w / 2, 220, Color(255, 200, 60), TEXT_ALIGN_CENTER)
			else
				draw.SimpleText(CAGM.L("cagm notarget"), "CAGM-Title", w / 2, h / 2 - 20, Color(120, 255, 160, 120 + math.sin(CurTime() * 4) * 100), TEXT_ALIGN_CENTER)
			end
		end)
	end

	language.Add("ent_jack_gmod_ezgnssterminal", "EZ GNSS Terminal")
end
