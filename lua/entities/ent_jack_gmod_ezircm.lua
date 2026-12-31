-- IRCM: passively breaks the lock of IR seekers that chase the vehicle
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezcagm_sticker"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ IRCM"
ENT.Information = "Infrared jammer"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.Mass = 20
ENT.MeshName = "ircm"

function ENT:SetupDataTables()
	self:NetworkVar("Bool", 0, "Active")
end

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:CustomInit()
		self:SetActive(true)
		CAGM.IRCMs[self] = true
	end

	function ENT:OnRemove()
		CAGM.IRCMs[self] = nil
	end

	function ENT:OnUsed(ply)
		self:SetActive(not self:GetActive())
		self:EmitSound("buttons/button14.wav", 60, self:GetActive() and 120 or 80)
		JMod.Hint(ply, "cagm hint ircm")
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	local Glow = Material("sprites/light_glow02_add")

	function ENT:DrawExtra()
		local on = self:GetActive() and IsValid(self:GetParent())
		if on then self.Spin = ((self.Spin or 0) + FrameTime() * 540) % 360 end
		local m = CAGM.SubMatrix(CAGM.BaseMatrix(self), {0, 0, .1}, Angle(0, self.Spin or 0, 0))
		CAGM.DrawPart(self, CAGM.GetModel("ircm_lamp"), m)

		if on then
			local size = 12 + math.sin(CurTime() * 40) * 5
			render.SetMaterial(Glow)
			render.DrawSprite(self:LocalToWorld(self:OBBCenter() + Vector(0, 0, 2.7)), size, size, Color(255, 40, 30, 130))
		end
	end

	language.Add("ent_jack_gmod_ezircm", "EZ IRCM")
end
