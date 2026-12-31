-- a burning flare or a cloud of chaff
AddCSLuaFile()
ENT.Type = "anim"
ENT.Author = "CAGM"
ENT.PrintName = "EZ Decoy"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.Model = "models/hunter/blocks/cube025x025x025.mdl" -- never drawn

function ENT:SetupDataTables()
	self:NetworkVar("Bool", 0, "Flare")
end

if SERVER then
	local CAGM = JMod.CAGM

	function ENT:Initialize()
		local flare = self.DecoyKind == "flare"
		self:SetFlare(flare)
		self:SetModel(self.Model)
		self:PhysicsInitSphere(2, "metal")
		self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
		self:DrawShadow(false)
		local phys = self:GetPhysicsObject()

		if IsValid(phys) then
			phys:SetMass(2)
			phys:EnableDrag(false)
			-- chaff stops almost at once and hangs in the air
			phys:SetDamping(flare and .5 or 2.5, 1)
			phys:EnableGravity(flare)
			phys:Wake()
			phys:SetVelocity(self.LaunchVel or vector_origin)
		end

		CAGM.Decoys[self] = flare and "flare" or "chaff"
		if flare then self:EmitSound("snds_jack_gmod/flareburn.wav", 65, 110) end
		SafeRemoveEntityDelayed(self, flare and 5 or 7)
	end

	function ENT:Think()
		local phys = self:GetPhysicsObject()
		if IsValid(phys) and not self:GetFlare() then phys:ApplyForceCenter(Vector(0, 0, -25)) end
		self:NextThink(CurTime() + .1)

		return true
	end

	function ENT:OnRemove()
		CAGM.Decoys[self] = nil
		self:StopSound("snds_jack_gmod/flareburn.wav")
	end
elseif CLIENT then
	local Glow = Material("sprites/light_glow02_add")

	function ENT:Initialize()
		self.Born = CurTime()
		self.NextPuff = 0
		self:SetRenderBounds(Vector(-300, -300, -300), Vector(300, 300, 300))
	end

	function ENT:Think()
		if self.NextPuff > CurTime() or EyePos():DistToSqr(self:GetPos()) > 12000 ^ 2 then return end
		self.NextPuff = CurTime() + (self:GetFlare() and .04 or .12)
		local eff = EffectData()
		eff:SetOrigin(self:GetPos())
		eff:SetStart(self:GetVelocity())
		eff:SetFlags(self:GetFlare() and 1 or 0)
		util.Effect("eff_jack_gmod_cagm_decoy", eff)
	end

	function ENT:Draw()
		if not self:GetFlare() then return end
		local pos, size = self:GetPos(), math.Rand(.85, 1.15)
		render.SetMaterial(Glow)
		render.DrawSprite(pos, 260 * size, 260 * size, Color(255, 120, 40))
		render.DrawSprite(pos, 90 * size, 90 * size, Color(255, 240, 210))
		local light = DynamicLight(self:EntIndex())

		if light then
			light.pos = pos
			light.r, light.g, light.b = 255, 150, 80
			light.brightness = 3
			light.Decay = 1000
			light.Size = 500
			light.DieTime = CurTime() + .2
		end
	end
end
