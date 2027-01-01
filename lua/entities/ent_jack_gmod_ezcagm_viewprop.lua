-- client side helper: weapons can not use GetRenderMesh, so the meshes of a weapon are drawn through this entity.
-- One is shared by everything, see CAGM.DrawWeaponParts
AddCSLuaFile()
ENT.Type = "anim"
ENT.Author = "CAGM"
ENT.PrintName = "CAGM weapon mesh"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.DisableDuplicator = true

if CLIENT then
	JMod.CAGM.SetupRender(ENT)

	function ENT:Initialize()
		self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
		self:SetNoDraw(true)
		self:DrawShadow(false)
	end

	-- parts: {model, position, angle as a vector}, in the space given by pos and ang
	function ENT:DrawParts(pos, ang, parts)
		local CAGM = JMod.CAGM
		self:SetPos(pos)
		self:SetAngles(ang)
		self:SetRenderOrigin(pos)
		self:SetRenderAngles(ang)
		self:SetupBones()

		for _, p in ipairs(parts) do
			local m = Matrix()
			m:Translate(p[2])
			m:Rotate(Angle(p[3].x, p[3].y, p[3].z))
			CAGM.DrawPart(self, CAGM.GetModel(p[1]), m)
		end
	end
end
