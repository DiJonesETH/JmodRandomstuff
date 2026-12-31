-- the part of the rocket launcher that turns, the rockets are parented to it
AddCSLuaFile()
ENT.Type = "anim"
ENT.Author = "CAGM"
ENT.PrintName = "EZ Rocket Launcher Head"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.DisableDuplicator = true
ENT.DoNotDuplicate = true
ENT.IsRocketLauncher = true

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "MeshName")
end

if SERVER then
	function ENT:Initialize()
		self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_NONE)
		self:DrawShadow(false)
	end
elseif CLIENT then
	local CAGM = JMod.CAGM
	CAGM.SetupRender(ENT)

	function ENT:Draw()
		if self:GetMeshName() == "" then return end
		self:SetRenderBounds(Vector(-60, -60, -60), Vector(60, 60, 60))
		CAGM.DrawPart(self, CAGM.GetModel(self:GetMeshName()), Matrix())
	end
end
