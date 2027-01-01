local CAGM = JMod.CAGM

---------------------------------------------------------------- settings
local Flags = bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY)
CAGM.CV = {
	RadarRange = CreateConVar("jmod_cagm_radar_range", "62000", Flags, "Detection range of the EZ SARH radar, in units (52.5 units = 1 m).", 1000, 100000),
	SeekerRange = CreateConVar("jmod_cagm_tvir_range", "9000", Flags, "Acquisition range of the TV/IR seeker, in units.", 1000, 60000),
	TargetPlayers = CreateConVar("jmod_cagm_target_players", "1", Flags, "May CAGM seekers and the radar track players on foot?", 0, 1),
	AirborneHeight = CreateConVar("jmod_cagm_air_height", "150", Flags, "Clearance below an entity needed to count as airborne, in units.", 16, 5000)
}

CAGM.CV.IRRange = CreateConVar("jmod_cagm_ir_range", "33000", Flags, "Detection range of the EZ IR Terminal, in units (52.5 units = 1 m).", 1000, 100000)

-- the engine itself stops everything at 4000 units/s
CAGM.CV.RamjetSpeed = CreateConVar("jmod_cagm_ramjet_speed", "2200", Flags, "Speed the EZ Ramjet Engine holds, in units per second.", 500, 3900)

-- everything is calculated in units of the engine, screens show meters and km/h
CAGM.UNITS_PER_METER = 52.4934 -- 1 unit = 0.75 inch

function CAGM.Meters(units)
	return units / CAGM.UNITS_PER_METER
end

function CAGM.Kmh(unitsPerSecond)
	return CAGM.Meters(unitsPerSecond) * 3.6
end

-- commands sent from terminal menus to the server
CAGM.CMD = {
	SET_TARGET = 1,
	CLEAR_TARGET = 2,
	UPLOAD = 3,
	LOCK = 4,
	UNLOCK = 5,
	LINK = 6,
	LAUNCH = 7,
	POWER = 8,
	VIEWING = 9,
	TV_PICK = 10,
	TV_AUTO = 11,
	TV_WATCH = 12
}

CAGM.LINK_RANGE = 200 -- how close a module has to be to a terminal
CAGM.USE_RANGE = 250 -- how close a player has to be to a terminal

-- smoke mortars: offset along the block, fan angle
CAGM.SmokeTubes = {{-7, -26}, {0, 0}, {7, 26}}

-- RWR threat levels
CAGM.THREAT_NONE, CAGM.THREAT_SEARCH, CAGM.THREAT_LOCK, CAGM.THREAT_LAUNCH = 0, 1, 2, 3

-- Guidance kits hang on bombs of very different shapes, and the visible model of a JMod bomb is often offset from
-- its collision model. nose: unit vector in bomb space, center/radius: middle of the visible body in bomb space.
-- Bombs that are not listed work too, see CAGM.GetBombGeometry.
local Y, NY, X, Z = Vector(0, 1, 0), Vector(0, -1, 0), Vector(1, 0, 0), Vector(0, 0, 1)
CAGM.BombGeometry = {
	ent_jack_gmod_ezbomb = {nose = Y, center = Vector(-6, 8, 6.1), radius = 8.3},
	ent_jack_gmod_ezbigbomb = {nose = Y, center = Vector(0, 15, .15), radius = 13.8},
	ent_jack_gmod_ezsmallbomb = {nose = Y, center = Vector(-6, -12, 6), radius = 5.5},
	ent_jack_gmod_ezhebomb = {nose = Y, center = Vector(-6, -15, 6.4), radius = 6},
	ent_jack_gmod_ezmoab = {nose = NY, center = Vector(-6, -50, 6), radius = 18.6},
	ent_jack_gmod_eznuke_big = {nose = NY, center = Vector(0, -20, -1), radius = 25},
	ent_jack_gmod_eznuke_small = {nose = NY},
	ent_jack_gmod_eznuke = {nose = Z, center = Vector(0, 0, 8), radius = 11},
	ent_jack_gmod_ezincendiarybomb = {nose = X},
	ent_jack_gmod_ezthermobaricbomb = {nose = X},
	ent_jack_gmod_ezclusterbomb = {nose = X},
	ent_jack_gmod_ezclusterbuster = {nose = X, center = Vector(0, 0, 0), radius = 8},
	ent_jack_gmod_ezclusterminebomb = {nose = X, center = Vector(0, 0, 0), radius = 8}
}

-- flyable and drivable things of the popular vehicle bases plus everything the engine calls a vehicle
function CAGM.IsBigVehicle(ent)
	if ent.LVS or ent.IsGlideVehicle or ent.isWacAircraft or ent.IS_DRONE or ent.IsSimfphyscar or ent.IsSWVehicle or ent.IsGredVehicle then return true end
	if ent:GetClass() == "gmod_sent_vehicle_fphysics_base" then return true end

	return ent:IsVehicle() and ent:GetClass() ~= "prop_vehicle_prisoner_pod"
end

function CAGM.IsBomb(ent)
	return IsValid(ent) and ent.EZbomb == true
end

-- returns nose, center, radius in bomb space
function CAGM.GetBombGeometry(bomb)
	local info = CAGM.BombGeometry[bomb:GetClass()] or {}
	local mins, maxs = bomb:OBBMins(), bomb:OBBMaxs()
	local size = maxs - mins
	local nose = info.nose or bomb.CAGM_NoseLocal

	if not nose then
		-- unknown bomb: the long side of its box, the way JMod's own base bomb points
		if size.x >= size.y and size.x >= size.z then
			nose = X
		elseif size.y >= size.z then
			nose = Y
		else
			nose = Z
		end
	end

	local radius = info.radius
	if not radius then
		local ax, ay, az = math.abs(nose.x), math.abs(nose.y), math.abs(nose.z)
		local a, b = size.y, size.z
		if ay > ax and ay >= az then
			a, b = size.x, size.z
		elseif az > ax and az > ay then
			a, b = size.x, size.y
		end
		-- fins stick out of the box, the body is slimmer
		radius = math.Clamp(math.min(a, b) * .5 * .85, 2, 40)
	end

	return nose, info.center or (mins + maxs) * .5, radius
end

---------------------------------------------------------------- workbench recipes
local function Recipes()
	local R = JMod.EZ_RESOURCE_TYPES

	return {
		["EZ CAGM GNSS"] = {
			results = "ent_jack_gmod_ezcagm_gnss",
			craftingReqs = {
				[R.BASICPARTS] = 40,
				[R.PRECISIONPARTS] = 20,
				[R.ALUMINUM] = 30,
				[R.POWER] = 20
			},
			category = "Explosives",
			description = "Correction and gliding module for any EZ bomb. Flies to coordinates uploaded from the EZ GNSS Terminal. Accepts an EZ Rocket Motor."
		},
		["EZ CAGM TV-IR"] = {
			results = "ent_jack_gmod_ezcagm_tvir",
			craftingReqs = {
				[R.BASICPARTS] = 40,
				[R.PRECISIONPARTS] = 30,
				[R.ADVANCEDPARTS] = 2,
				[R.ALUMINUM] = 30,
				[R.GLASS] = 10,
				[R.POWER] = 20
			},
			category = "Explosives",
			description = "Correction and gliding module for any EZ bomb. Finds vehicles, NPCs and other targets by itself. Can be fooled by flares. Accepts an EZ Rocket Motor."
		},
		["EZ CAGM SARH"] = {
			results = "ent_jack_gmod_ezcagm_sarh",
			craftingReqs = {
				[R.BASICPARTS] = 40,
				[R.PRECISIONPARTS] = 30,
				[R.ADVANCEDPARTS] = 2,
				[R.TITANIUM] = 20,
				[R.CERAMIC] = 10,
				[R.POWER] = 20
			},
			category = "Explosives",
			description = "Agile short-winged module that turns any EZ bomb into an anti-air missile. Homes in on what the linked EZ SARH Radar illuminates. Accepts normal and High-Energy rocket motors."
		},
		["EZ High-Energy Rocket Motor"] = {
			results = "ent_jack_gmod_ezrocketmotor_he",
			craftingReqs = {
				[R.STEEL] = 20,
				[R.CERAMIC] = 10,
				[R.PROPELLANT] = 100,
				[R.EXPLOSIVES] = 10
			},
			category = "Other",
			description = "Rocket motor for the EZ CAGM SARH, far faster than the regular one. Sticks to other objects too, if you dare."
		},
		["EZ Ramjet Engine"] = {
			results = "ent_jack_gmod_ezramjet",
			craftingReqs = {
				[R.BASICPARTS] = 30,
				[R.PRECISIONPARTS] = 10,
				[R.STEEL] = 30,
				[R.TITANIUM] = 10,
				[R.CERAMIC] = 10
			},
			category = "Other",
			description = "Straps to any EZ bomb. Lights up in the air after the drop and holds a constant speed while it has fuel. Comes empty, fill it from an EZ Fuel Can."
		},
		["EZ 500cc 4-Stroke Engine"] = {
			results = "ent_jack_gmod_ezpistonengine",
			craftingReqs = {
				[R.BASICPARTS] = 40,
				[R.PRECISIONPARTS] = 5,
				[R.STEEL] = 20,
				[R.ALUMINUM] = 20
			},
			category = "Other",
			description = "Boxer engine with a pusher propeller. Slow, runs two minutes on one EZ Fuel Can. Only strong enough for bombs smaller and lighter than the EZ Bomb. Starts in the air after the drop."
		},
		["EZ Turbojet Engine"] = {
			results = "ent_jack_gmod_ezturbojet",
			craftingReqs = {
				[R.BASICPARTS] = 50,
				[R.PRECISIONPARTS] = 20,
				[R.STEEL] = 30,
				[R.TITANIUM] = 10
			},
			category = "Other",
			description = "Handles bombs up to the EZ Bomb and EZ Nuke, 45 seconds on one EZ Fuel Can. Too weak for the EZ Big Bomb and bigger, use a ramjet there. Starts in the air after the drop."
		},
		["EZ Rocket Launcher"] = {
			results = "ent_jack_gmod_ezrocketlauncher",
			craftingReqs = {
				[R.BASICPARTS] = 100,
				[R.PRECISIONPARTS] = 20,
				[R.STEEL] = 60,
				[R.COPPER] = 20
			},
			category = "Machines",
			description = "Turntable for four EZ HE Rockets. Link it to an EZ SARH Radar or EZ IR Terminal: it follows the locked target and fires from the terminal."
		},
		["EZ Vertical Rocket Launcher"] = {
			results = "ent_jack_gmod_ezrocketlauncher_v",
			craftingReqs = {
				[R.BASICPARTS] = 100,
				[R.PRECISIONPARTS] = 20,
				[R.STEEL] = 80,
				[R.COPPER] = 20
			},
			category = "Machines",
			description = "Four vertical cells for guided EZ HE Rockets. Needs no aiming, fires in every direction from an EZ SARH Radar or EZ IR Terminal."
		},
		["EZ CAGM Launcher"] = {
			results = "ent_jack_gmod_ezcagmlauncher",
			craftingReqs = {
				[R.BASICPARTS] = 100,
				[R.PRECISIONPARTS] = 10,
				[R.STEEL] = 100
			},
			category = "Machines",
			description = "Ramp for any EZ bomb with a CAGM module. The button throws the bomb into the air and starts the rocket motor or engine that is attached to it."
		},
		["EZ GNSS Terminal"] = {
			results = "ent_jack_gmod_ezgnssterminal",
			craftingReqs = {
				[R.BASICPARTS] = 100,
				[R.PRECISIONPARTS] = 30,
				[R.GLASS] = 20,
				[R.COPPER] = 20
			},
			category = "Machines",
			description = "Satellite map of the area. Pick a coordinate, bring an EZ CAGM GNSS close and upload the target into it."
		},
		["EZ SARH Radar"] = {
			results = "ent_jack_gmod_ezsarhradar",
			craftingReqs = {
				[R.BASICPARTS] = 150,
				[R.PRECISIONPARTS] = 50,
				[R.ADVANCEDPARTS] = 5,
				[R.GLASS] = 20,
				[R.COPPER] = 50
			},
			category = "Machines",
			description = "Finds airborne vehicles and other flying targets, illuminates one of them for linked EZ CAGM SARH modules and launches them."
		},
		["EZ RWR"] = {
			results = "ent_jack_gmod_ezrwr",
			craftingReqs = {
				[R.BASICPARTS] = 20,
				[R.PRECISIONPARTS] = 15,
				[R.COPPER] = 10
			},
			category = "Machines",
			description = "Radar warning receiver. Stick it to a vehicle: it reports SARH radar illumination and fires the EZ Countermeasure Launchers of that vehicle when a missile is launched."
		},
		["EZ Countermeasure Launcher"] = {
			results = "ent_jack_gmod_ezcmlauncher",
			craftingReqs = {
				[R.BASICPARTS] = 30,
				[R.PRECISIONPARTS] = 5,
				[R.ALUMINUM] = 30,
				[R.PROPELLANT] = 10
			},
			category = "Machines",
			description = "Chaff and flare dispenser. Stick it to a vehicle. Reload flares with chemicals and chaff with aluminum."
		},
		["EZ IR Smoke Screen"] = {
			results = "ent_jack_gmod_ezirsmoke",
			craftingReqs = {
				[R.BASICPARTS] = 20,
				[R.STEEL] = 20,
				[R.CHEMICALS] = 15,
				[R.PROPELLANT] = 5
			},
			category = "Machines",
			description = "Three smoke mortars for a vehicle. One use fires all three and hides it from TV and IR seekers. Reload with chemicals."
		},
		["EZ IRCM"] = {
			results = "ent_jack_gmod_ezircm",
			craftingReqs = {
				[R.BASICPARTS] = 30,
				[R.PRECISIONPARTS] = 20,
				[R.ADVANCEDPARTS] = 1,
				[R.GLASS] = 10
			},
			category = "Machines",
			description = "Infrared jammer. Stick it to a vehicle: it passively breaks the lock of IR seekers."
		},
		["EZ HE Rocket SARH"] = {
			results = "ent_jack_gmod_ezherocket_sarh",
			craftingReqs = {
				[R.BASICPARTS] = 50,
				[R.EXPLOSIVES] = 50,
				[R.PROPELLANT] = 100,
				[R.PRECISIONPARTS] = 20,
				[R.ADVANCEDPARTS] = 1
			},
			category = "Explosives",
			description = "Heads off the airborne vehicle locked by the linked EZ SARH Radar. Needs the lock until it explodes 5 m from the target."
		},
		["EZ HE Rocket ARH"] = {
			results = "ent_jack_gmod_ezherocket_arh",
			craftingReqs = {
				[R.BASICPARTS] = 50,
				[R.EXPLOSIVES] = 50,
				[R.PROPELLANT] = 100,
				[R.PRECISIONPARTS] = 20,
				[R.ADVANCEDPARTS] = 2
			},
			category = "Explosives",
			description = "Like the SARH rocket, and keeps chasing after the radar lock is lost."
		},
		["EZ HE Rocket IR"] = {
			results = "ent_jack_gmod_ezherocket_ir",
			craftingReqs = {
				[R.BASICPARTS] = 50,
				[R.EXPLOSIVES] = 50,
				[R.PROPELLANT] = 100,
				[R.PRECISIONPARTS] = 20,
				[R.GLASS] = 10
			},
			category = "Explosives",
			description = "Heads off the airborne vehicle locked by the linked EZ IR Terminal. Can be fooled by flares and IRCM."
		},
		["EZ MANPAD"] = {
			results = "wep_jack_gmod_ezmanpad",
			craftingReqs = {
				[R.BASICPARTS] = 80,
				[R.PRECISIONPARTS] = 40,
				[R.ADVANCEDPARTS] = 1,
				[R.GLASS] = 10,
				[R.EXPLOSIVES] = 50,
				[R.PROPELLANT] = 100
			},
			category = "Weapons",
			description = "Shoulder launcher against aircraft, comes with one rocket. Locks on by heat and fires the EZ HE Rocket IR. Once switched on it has to be fired within a minute or it is ruined. Load it again with the same rocket."
		},
		-- the most expensive thing there is. built on the spot with the toolbox, it is as big as a house
		["EZ Phased Array Radar"] = {
			results = "ent_jack_gmod_ezphasedradar",
			craftingReqs = {
				[R.BASICPARTS] = 600,
				[R.PRECISIONPARTS] = 600,
				[R.ADVANCEDPARTS] = 100,
				[R.STEEL] = 600,
				[R.COPPER] = 400,
				[R.TITANIUM] = 200,
				[R.CERAMIC] = 200,
				[R.GOLD] = 50
			},
			category = "Machines",
			craftingType = "toolbox",
			sizeScale = 16,
			EZpreview = {Box = {mins = Vector(-158, -158, -158), maxs = Vector(158, 158, 158)}, sizeScale = 16, SpawnAngles = Angle(0, 0, 0)},
			description = "Building of 6 x 6 x 6 meters with antennas on all sides. Sees every vehicle, NPC and player on the map, in the air and on the ground, as long as no terrain or building is in between. Comes with its terminal."
		},
		["EZ Phased Array Terminal"] = {
			results = "ent_jack_gmod_ezphasedterminal",
			craftingReqs = {
				[R.BASICPARTS] = 100,
				[R.PRECISIONPARTS] = 50,
				[R.ADVANCEDPARTS] = 5,
				[R.GLASS] = 30,
				[R.COPPER] = 30
			},
			category = "Machines",
			description = "Another console for an EZ Phased Array Radar, links itself to the nearest one of yours at any distance. Guides SARH weapons like the EZ SARH Radar."
		},
		["EZ IR Terminal"] = {
			results = "ent_jack_gmod_ezirterminal",
			craftingReqs = {
				[R.BASICPARTS] = 100,
				[R.PRECISIONPARTS] = 50,
				[R.ADVANCEDPARTS] = 2,
				[R.GLASS] = 30
			},
			category = "Machines",
			description = "Passive sensor that finds flying targets without alerting their RWR. Locks them for EZ HE Rocket IR."
		},
		["EZ TV-IR Terminal"] = {
			results = "ent_jack_gmod_eztvterminal",
			craftingReqs = {
				[R.BASICPARTS] = 100,
				[R.PRECISIONPARTS] = 40,
				[R.GLASS] = 30,
				[R.COPPER] = 20
			},
			category = "Machines",
			description = "Shows live video from a linked EZ CAGM TV-IR and lets you change its target in flight."
		}
	}
end

-- JMod runs this after its config was loaded and before recipes are sent to clients and benches.
-- Recipes that already exist are left alone, so a server owner's edits in the config survive.
local function AddRecipes(config)
	if not (config and config.Craftables and JMod.EZ_RESOURCE_TYPES) then return end

	for name, info in pairs(Recipes()) do
		if not config.Craftables[name] then
			info.sizeScale = info.sizeScale or 1
			info.craftingType = info.craftingType or "workbench"
			config.Craftables[name] = info
		end
	end
end

hook.Add("JMod_PostLuaConfigLoad", "CAGM_Recipes", AddRecipes)
CAGM.AddRecipes = AddRecipes
if SERVER and JMod.Config then AddRecipes(JMod.Config) end -- lua autorefresh

-- buttons in JMod's inventory menu, the commands themselves live in sv_targets.lua
hook.Add("Initialize", "CAGM_Commands", function()
	if not JMod.EZ_CONCOMMANDS then return end
	local known = {}
	for _, c in ipairs(JMod.EZ_CONCOMMANDS) do known[c.name] = true end

	for _, c in ipairs({{"flare", "Fires your chaff/flare launchers."}, {"smoke", "Fires your IR smoke screens."}}) do
		if not known[c[1]] then table.insert(JMod.EZ_CONCOMMANDS, {name = c[1], func = function() end, helpTxt = c[2]}) end
	end
end)
