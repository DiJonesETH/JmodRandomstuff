function EFFECT:Init(data)
	local pos, vel = data:GetOrigin(), data:GetStart()
	local flare = data:GetFlags() == 1
	local emitter = ParticleEmitter(pos)
	if not emitter then return end

	if flare then
		local p = emitter:Add("particle/smokestack", pos)

		if p then
			p:SetVelocity(vel * .1 + VectorRand() * 15)
			p:SetDieTime(math.Rand(1, 2.5))
			p:SetStartAlpha(110)
			p:SetEndAlpha(0)
			p:SetStartSize(5)
			p:SetEndSize(math.Rand(25, 40))
			p:SetRoll(math.Rand(-3, 3))
			p:SetColor(205, 200, 195)
			p:SetAirResistance(60)
			p:SetGravity(Vector(0, 0, 12))
		end

		local s = emitter:Add("sprites/mat_jack_nicespark", pos)

		if s then
			s:SetVelocity(vel * .4 + VectorRand() * 90)
			s:SetDieTime(math.Rand(.2, .7))
			s:SetStartAlpha(255)
			s:SetEndAlpha(0)
			s:SetStartSize(2)
			s:SetEndSize(0)
			s:SetColor(255, 200, 130)
			s:SetGravity(Vector(0, 0, -500))
		end
	else
		-- tumbling strips of foil: every particle glints for a moment
		for _ = 1, 9 do
			local p = emitter:Add("sprites/light_glow02_add", pos + VectorRand() * math.Rand(5, 90))

			if p then
				local g = math.random(190, 255)
				p:SetVelocity(VectorRand() * 25)
				p:SetDieTime(math.Rand(.15, .6))
				p:SetStartAlpha(255)
				p:SetEndAlpha(0)
				p:SetStartSize(math.Rand(3, 9))
				p:SetEndSize(1)
				p:SetColor(g, g, 255)
				p:SetGravity(Vector(0, 0, -30))
			end
		end
	end

	emitter:Finish()
end

function EFFECT:Think()
	return false
end

function EFFECT:Render()
end
