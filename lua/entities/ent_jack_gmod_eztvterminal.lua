-- live picture from a CAGM TV-IR, the operator can change its target in flight
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezmachine_base"
ENT.PrintName = "EZ TV-IR Terminal"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.Information = "Live video from a CAGM TV-IR"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Model = "models/hunter/blocks/cube075x075x075.mdl" -- collision only
ENT.Mass = 100
ENT.SpawnHeight = 20
ENT.JModPreferredCarryAngles = Angle(0, 180, 0)
ENT.EZbuoyancy = .3
ENT.LinkClasses = {ent_jack_gmod_ezcagm_tvir = true}

ENT.StaticPerfSpecs = {
	MaxDurability = 100,
	MaxElectricity = 100,
	Armor = 1
}

if SERVER then
	function ENT:Use(ply)
		if not (IsValid(ply) and ply:IsPlayer()) then return end
		if self:GetState() < 0 then return JMod.Hint(ply, "destroyed") end
		if self:GetElectricity() <= 0 then return JMod.Hint(ply, "nopower") end
		if not IsValid(JMod.GetEZowner(self)) then JMod.SetEZowner(self, ply) end
		JMod.CAGM.OpenTV(self, ply)
		JMod.Hint(ply, "cagm hint tvterm")
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	CAGM.SetupRender(ENT)

	function ENT:Draw()
		self:SetRenderBounds(Vector(-40, -40, -40), Vector(40, 40, 60))
		CAGM.DrawPart(self, CAGM.GetModel("tv_terminal"), CAGM.BaseMatrix(self))
		if self:GetState() < 0 or self:GetElectricity() <= 0 or EyePos():DistToSqr(self:GetPos()) > 600 * 600 then return end

		CAGM.DrawConsoleScreen(self, function(w, h)
			-- the picture itself while someone here has the menu open, otherwise an idle screen
			if CAGM.DrawTVPicture and CAGM.DrawTVPicture(self, 0, 0, w, h) then return end
			draw.SimpleText(CAGM.L("cagm tv title"), "CAGM-Title", w / 2, h / 2 - 40, CAGM.Colors.green, TEXT_ALIGN_CENTER)
			draw.SimpleText(CAGM.L("cagm standby"), "CAGM-Text", w / 2, h / 2 + 10, CAGM.Colors.amber, TEXT_ALIGN_CENTER)
		end)
	end

	language.Add("ent_jack_gmod_eztvterminal", "EZ TV-IR Terminal")
end
