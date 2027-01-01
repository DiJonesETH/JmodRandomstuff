-- strings go into JMod's own locale and hint tables. English only: JMod.Lang falls back to it for every other language
local CAGM = JMod.CAGM

local Text = {
	-- hints
	["cagm hint module"] = "Push the module against an EZ bomb while holding it to mount it. Hold a rocket motor near its tail to add thrust. ALT+E takes the module off.",
	["cagm hint armbomb"] = "The bomb has to be armed, an unarmed bomb falls unguided.",
	["cagm hint gnss"] = "Bring the module to an EZ GNSS Terminal to upload coordinates.",
	["cagm hint tvir"] = "The seeker finds vehicles and NPCs in front of it after release. Flares can distract it.",
	["cagm hint sarh"] = "Link the module at an EZ SARH Radar. The radar has to keep the target locked until impact.",
	["cagm hint terminal"] = "E: map. Click a point, bring a CAGM GNSS close and press upload.",
	["cagm hint radar"] = "E: radar screen. ALT+E: power. Lock an air target, link a CAGM SARH and launch.",
	["cagm hint sticker"] = "Hold it against a vehicle and release E to stick it there. ALT+E takes it off.",
	["cagm hint launcher"] = "E: test shot. Flares are reloaded with chemicals, chaff with aluminum. Remotely: jmod_ez_flare",
	["cagm hint motor"] = "High-Energy motors only fit the EZ CAGM SARH.",
	["cagm hint engine mount"] = "Push the engine against an EZ bomb while holding it to mount it. Hold an EZ Fuel Can against it to refuel. ALT+E takes it off.",
	["cagm hint engine"] = "It starts by itself after the drop. The bomb has to be armed and the tank must not be empty.",
	["cagm hint weak engine"] = "This bomb is too big for this engine, it runs with reduced power. Turbojet: up to 200 kg, ramjet: any bomb.",
	["cagm hint rocketlauncher"] = "Hold an EZ HE Rocket next to the rails to load it, up to four, guided or not (the vertical launcher takes guided ones only). ALT+E unloads one. Link it at a radar or IR terminal, lock a target and launch.",
	["cagm hint ramp"] = "Hold an EZ bomb with a CAGM module against the rail to load it. Set its target, then press E on the red button to launch. ALT+E unloads.",
	["cagm hint ramp module"] = "Mount a CAGM module on the bomb first.",
	["cagm hint manpad"] = "Hold RMB and keep an aircraft inside the circle until the tone is fast, then press LMB. Mind the blast behind you.",
	["cagm hint manpad off"] = "Press R to switch the launcher on. You have one minute to fire, after that it is ruined for good.",
	["cagm hint manpad dead"] = "The battery is dead and the launcher is scrap. Press R to throw it away.",
	["cagm hint manpad reload"] = "Put an EZ HE Rocket IR next to you or into your inventory and press R.",
	["cagm hint phased"] = "Operated from its terminal. ALT+E switches the power, supply it with EZ batteries.",
	["cagm hint phasedterm"] = "E: map. ALT+E: power. Shows everything the phased array radar can see, lock a target and launch linked SARH weapons.",
	["cagm hint smoke"] = "E or jmod_ez_smoke: fire all loaded smoke charges. Reload with chemicals.",
	["cagm hint ircm"] = "Works on its own. E switches it on and off.",
	["cagm hint rocket"] = "E: pick up, ALT+E: arm. Link it at a terminal, lock an airborne vehicle and launch.",
	["cagm hint irterm"] = "E: screen. ALT+E: power. Lock an air target, link an EZ HE Rocket IR and launch.",
	["cagm hint tvterm"] = "E: screen. Link a CAGM TV-IR nearby, then click on the picture to change its target.",
	-- menus
	["cagm ir title"] = "IR SEARCH AND TRACK",
	["cagm irhelp"] = "RMB drag or WASD: turn   wheel: zoom   LMB on a frame: lock",
	["cagm tv title"] = "TV/IR WEAPON CONTROL",
	["cagm tvhelp"] = "LMB: set target   RMB drag: look around   wheel: zoom",
	["cagm novideo"] = "NO VIDEO: link a CAGM TV-IR",
	["cagm thermal"] = "THERMAL",
	["cagm auto"] = "AUTO TARGETING",
	["cagm tracking"] = "TRACKING",
	["cagm map title"] = "GNSS MISSION TERMINAL",
	["cagm sat"] = "SATELLITE",
	["cagm topo"] = "TERRAIN",
	["cagm target"] = "TARGET COORDINATES",
	["cagm set"] = "SET COORDINATES",
	["cagm clear"] = "CLEAR",
	["cagm center"] = "CENTER ON TERMINAL",
	["cagm modules"] = "MODULES IN RANGE",
	["cagm nomodules"] = "Bring a module close to the terminal",
	["cagm upload"] = "UPLOAD COORDINATES",
	["cagm uploaded"] = "loaded",
	["cagm empty"] = "empty",
	["cagm maphelp"] = "LMB: select point   RMB drag: pan   wheel: zoom",
	["cagm m"] = "m",
	["cagm kmh"] = "km/h",
	["cagm notarget"] = "NO TARGET",
	["cagm radar title"] = "SARH FIRE CONTROL RADAR",
	["cagm contacts"] = "AIR CONTACTS",
	["cagm nocontacts"] = "No air contacts",
	["cagm lock"] = "LOCK",
	["cagm unlock"] = "DROP LOCK",
	["cagm link"] = "LINK",
	["cagm launch"] = "LAUNCH",
	["cagm linked"] = "linked",
	["cagm unlinked"] = "not linked",
	["cagm nomotor"] = "no motor",
	["cagm nobomb"] = "no bomb",
	["cagm ready"] = "ready",
	["cagm inflight"] = "in flight",
	["cagm power on"] = "RADAR ON",
	["cagm power off"] = "RADAR OFF",
	["cagm standby"] = "STANDBY",
	["cagm radarhelp"] = "LMB on a contact: lock   wheel: scale",
	-- RWR
	["cagm rwr clear"] = "CLEAR",
	["cagm rwr search"] = "SEARCH",
	["cagm rwr lock"] = "LOCK",
	["cagm rwr launch"] = "MISSILE",
	["cagm ramp empty"] = "NO BOMB",
	["cagm ramp launch"] = "LAUNCH",
	["cagm ramp nomodule"] = "no CAGM module",
	["cagm ramp noengine"] = "no engine: short range",
	["cagm ramp nofuel"] = "engine has no fuel",
	["cagm ramp motor"] = "rocket motor ready",
	["cagm ramp engine"] = "engine ready",
	["cagm manpad off"] = "off, R: switch on",
	["cagm manpad spinup"] = "starting",
	["cagm manpad dead"] = "battery dead, R: throw away",
	["cagm manpad empty"] = "empty, R: load",
	["cagm manpad loading"] = "loading",
	["cagm phased title"] = "PHASED ARRAY AREA SURVEILLANCE",
	["cagm phased nostation"] = "NO RADAR",
	["cagm phasedhelp"] = "LMB on a contact: lock   RMB drag: pan   wheel: zoom",
	["cagm norockets"] = "no rockets",
	["cagm wrongrockets"] = "rockets do not fit this terminal",
	["cagm nolock"] = "no target",
	["cagm turning"] = "turning",
	["cagm power"] = "POWER",
	["cagm fuel"] = "FUEL",
	["cagm flares"] = "FLARE",
	["cagm chaff"] = "CHAFF"
}

JMod.Locales = JMod.Locales or {}
JMod.Hints = JMod.Hints or {}

local function Register()
	JMod.Locales.en = JMod.Locales.en or {}
	for key, str in pairs(Text) do JMod.Locales.en[key] = str end

	local H = JMod.Hints
	for key in pairs(Text) do
		if string.StartWith(key, "cagm hint ") then H[key] = {LangKey = key, RepeatCount = 2} end
	end

	-- the workbench shows a hint named after the crafted class
	H["ent_jack_gmod_ezcagm_gnss"] = {LangKey = "cagm hint module", Followup = "cagm hint gnss"}
	H["ent_jack_gmod_ezcagm_tvir"] = {LangKey = "cagm hint module", Followup = "cagm hint tvir"}
	H["ent_jack_gmod_ezcagm_sarh"] = {LangKey = "cagm hint module", Followup = "cagm hint sarh"}
	H["ent_jack_gmod_ezrocketmotor_he"] = {LangKey = "cagm hint motor"}
	for _, k in ipairs({"ramjet", "turbojet", "pistonengine"}) do H["ent_jack_gmod_ez" .. k] = {LangKey = "cagm hint engine mount", Followup = "cagm hint engine"} end
	H["wep_jack_gmod_ezmanpad"] = {LangKey = "cagm hint manpad off", Followup = "cagm hint manpad"}
	H["ent_jack_gmod_ezphasedradar"] = {LangKey = "cagm hint phased"}
	H["ent_jack_gmod_ezphasedterminal"] = {LangKey = "cagm hint phasedterm"}
	H["ent_jack_gmod_ezcagmlauncher"] = {LangKey = "cagm hint ramp"}
	H["ent_jack_gmod_ezrocketlauncher"] = {LangKey = "cagm hint rocketlauncher"}
	H["ent_jack_gmod_ezrocketlauncher_v"] = {LangKey = "cagm hint rocketlauncher"}
	H["ent_jack_gmod_ezgnssterminal"] = {LangKey = "cagm hint terminal"}
	H["ent_jack_gmod_ezsarhradar"] = {LangKey = "cagm hint radar"}
	H["ent_jack_gmod_ezirsmoke"] = {LangKey = "cagm hint sticker", Followup = "cagm hint smoke"}
	H["ent_jack_gmod_ezircm"] = {LangKey = "cagm hint sticker", Followup = "cagm hint ircm"}
	for _, k in ipairs({"sarh", "arh", "ir"}) do H["ent_jack_gmod_ezherocket_" .. k] = {LangKey = "cagm hint rocket"} end
	H["ent_jack_gmod_ezirterminal"] = {LangKey = "cagm hint irterm"}
	H["ent_jack_gmod_eztvterminal"] = {LangKey = "cagm hint tvterm"}
	H["ent_jack_gmod_ezrwr"] = {LangKey = "cagm hint sticker"}
	H["ent_jack_gmod_ezcmlauncher"] = {LangKey = "cagm hint sticker", Followup = "cagm hint launcher"}
end

Register()
hook.Add("Initialize", "CAGM_Lang", Register) -- in case JMod was loaded after us

if CLIENT then
	function CAGM.L(key)
		return JMod.Lang and JMod.Lang(key) or Text[key] or key
	end

	function CAGM.DistText(units)
		return math.Round(CAGM.Meters(units)) .. " " .. CAGM.L("cagm m")
	end

	function CAGM.SpeedText(unitsPerSecond)
		return math.Round(CAGM.Kmh(unitsPerSecond)) .. " " .. CAGM.L("cagm kmh")
	end
end
