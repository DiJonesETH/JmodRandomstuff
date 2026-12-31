AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezherocket_guided"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ HE Rocket ARH"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.MeshName = "rocket_arh"
ENT.ShortName = "HE-A"
-- the rocket has a radar of its own and does not need the lock after launch
ENT.KeepsTarget = true
ENT.DecoyChance = .05

if CLIENT then language.Add("ent_jack_gmod_ezherocket_arh", "EZ HE Rocket ARH") end
