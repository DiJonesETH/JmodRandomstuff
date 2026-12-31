AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "ent_jack_gmod_ezherocket_guided"
ENT.Author = "CAGM"
ENT.Category = "JMod - EZ CAGM"
ENT.PrintName = "EZ HE Rocket IR"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.MeshName = "rocket_ir"
ENT.ShortName = "HE-T"
ENT.TerminalClass = "ent_jack_gmod_ezirterminal"
ENT.KeepsTarget = true
ENT.UsesRadar = false
ENT.DecoyKind = "flare"
ENT.DecoyChance = .25
ENT.IRCMChance = .16

if CLIENT then language.Add("ent_jack_gmod_ezherocket_ir", "EZ HE Rocket IR") end
