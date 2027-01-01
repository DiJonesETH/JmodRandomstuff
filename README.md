# JMod CAGM

An add-on for [JMod](https://github.com/Jackarunda/gmod): gliding and correction modules for bombs, a GNSS terminal, a fire control radar, a radar warning receiver and countermeasures.

![Models](docs/preview.png)

## Installation

Copy the repository into `garrysmod/addons/`. JMod is required, WireMod is optional. The items are in the spawn menu under **JMod - EZ CAGM**, the recipes appear on the JMod workbench.

## Items

| Item | Class | Workbench tab |
|---|---|---|
| EZ CAGM GNSS | `ent_jack_gmod_ezcagm_gnss` | Explosives |
| EZ CAGM TV-IR | `ent_jack_gmod_ezcagm_tvir` | Explosives |
| EZ CAGM SARH | `ent_jack_gmod_ezcagm_sarh` | Explosives |
| EZ High-Energy Rocket Motor | `ent_jack_gmod_ezrocketmotor_he` | Other |
| EZ 500cc 4-Stroke Engine | `ent_jack_gmod_ezpistonengine` | Other |
| EZ Turbojet Engine | `ent_jack_gmod_ezturbojet` | Other |
| EZ Ramjet Engine | `ent_jack_gmod_ezramjet` | Other |
| EZ GNSS Terminal | `ent_jack_gmod_ezgnssterminal` | Machines |
| EZ SARH Radar | `ent_jack_gmod_ezsarhradar` | Machines |
| EZ Rocket Launcher | `ent_jack_gmod_ezrocketlauncher` | Machines |
| EZ Vertical Rocket Launcher | `ent_jack_gmod_ezrocketlauncher_v` | Machines |
| EZ CAGM Launcher | `ent_jack_gmod_ezcagmlauncher` | Machines |
| EZ MANPAD | `wep_jack_gmod_ezmanpad` (weapon) | Weapons |
| EZ Phased Array Radar | `ent_jack_gmod_ezphasedradar` | Machines (toolbox) |
| EZ Phased Array Terminal | `ent_jack_gmod_ezphasedterminal` | Machines |
| EZ RWR | `ent_jack_gmod_ezrwr` | Machines |
| EZ Countermeasure Launcher | `ent_jack_gmod_ezcmlauncher` | Machines |
| EZ IR Smoke Screen | `ent_jack_gmod_ezirsmoke` | Machines |
| EZ IRCM | `ent_jack_gmod_ezircm` | Machines |
| EZ IR Terminal | `ent_jack_gmod_ezirterminal` | Machines |
| EZ TV-IR Terminal | `ent_jack_gmod_eztvterminal` | Machines |
| EZ HE Rocket SARH / ARH / IR | `ent_jack_gmod_ezherocket_sarh`, `_arh`, `_ir` | Explosives |

## How to use

**Assembly.** Hold a module and push it against a bomb: it mounts on the side you approached from. Any JMod bomb works (`ENT.EZbomb`). Then hold a rocket motor near the tail of the module. ALT+E takes the module off, E on the motor takes the motor off. The High-Energy motor only fits the SARH module.

**Drop.** Arm the bomb with a double E and drop it as usual (`jmod_ez_bombdrop`, EZ Hardpoint, EZ Bomb Bay). The wings open in free flight and the motor lights up after 0.5 s. An unarmed bomb falls unguided. The bomb bay remembers the module, the motor and the coordinates.

**Engines.** Push an engine against an EZ bomb, like a module, and hold an EZ Fuel Can against it: a new engine is empty. Arm the bomb and drop it. After 0.5 s of free flight the engine starts by itself and runs until the tank (100 units of fuel) is empty. One engine fits on a bomb, with or without a CAGM module: without one the bomb flies an arc, with one it is steered to the target. ALT+E takes the engine off, the bomb bay remembers it together with its fuel.

| Engine | Full power on bombs up to | Speed | One tank lasts |
|---|---|---|---|
| EZ 500cc 4-Stroke Engine | 100 kg: smaller and lighter than the EZ Bomb | 69 km/h | 120 s |
| EZ Turbojet Engine | 200 kg: EZ Bomb, EZ Nuke | 117 km/h | 45 s |
| EZ Ramjet Engine | any bomb | 151 km/h | 20 s |

On a bigger bomb the power drops with the third power of the overload: the EZ Big Bomb leaves 30 % of a turbojet and 4 % of the piston engine. The power that is left is written on the engine. The ramjet also slows down to its speed in a dive, the other two only push. While the rocket motor of a module burns, engines do not interfere.

**GNSS.** Open the terminal (E), pick a point on the map with the left button, bring a module closer than 4 meters and press UPLOAD COORDINATES. The wheel zooms, the right button pans the map. SATELLITE shows a real top view of the map that is taken again every 5 minutes, TERRAIN draws a height map. Coordinates can also be typed in.

**TV/IR.** Finds its target by itself after the drop: vehicles (LVS, simfphys, Glide, WAC, engine vehicles), NPCs, NextBots and players. The owner, their friends, friendly NPCs and the carrier are excluded.

**SARH.** Switch the radar on (E), click an air target to lock it, link a module next to the radar and press LAUNCH. The radar has to keep the lock until impact. Launching from an aircraft works too: a module that is not linked takes a friendly radar with an active lock. It has a proximity fuse.

**RWR and countermeasures.** Pick up the device, hold it against a vehicle and release E. The RWR shows search (S), lock (L) and launch (M) on the HUD. When a missile is launched, all launchers on that vehicle release chaff and flares by themselves. E on the RWR switches between AUTO and MANUAL. Remote release: `bind g jmod_ez_flare`. Inside a vehicle the command fires the launchers of that vehicle, outside of one it fires all mounted launchers you own. The argument `flare` or `chaff` selects the type. Flares are reloaded with chemicals, chaff with aluminum. Chaff works best when flying across the radar beam.

**IR smoke.** Mounts on a vehicle like the RWR. E or `jmod_ez_smoke` fires all three charges. The clouds last about 14 seconds and hide the vehicle from TV/IR, radar sees through them. Reload with chemicals, 5 units per charge.

**IRCM.** Mounts on a vehicle and breaks the lock of IR missiles by itself. It has less effect on the TV/IR module. E switches it on and off.

**HE Rocket SARH, ARH, IR.** They lead the target: they fly in the direction the locked vehicle is moving, to the point where both meet. They explode in the air 5 meters from the hull of the target. The motor burns for 8 seconds. Link a rocket to a terminal, lock a target and press LAUNCH. SARH and ARH work with the radar, IR with the IR terminal. SARH needs the lock until it explodes, ARH and IR track the target on their own after launch. SARH and ARH can be fooled by chaff, IR by flares and IRCM.

**Rocket launchers.** Hold an EZ HE Rocket next to the rails to load it, four fit in. ALT+E unloads one. Link the launcher at an EZ SARH Radar or EZ IR Terminal like a module, lock a target and press LAUNCH: every press fires one rocket that fits the terminal (SARH and ARH for the radar, IR for the IR terminal). The normal launcher turns to the locked target by itself and also takes the unguided EZ HE and HEAT rockets. The vertical one takes guided rockets only and does not have to turn: they rise first and then head for the target.

**CAGM launcher.** A ramp for any EZ bomb with a CAGM module. Hold the bomb against the rail (the physgun works for heavy ones) and it locks in place. Set the target of the module as usual: upload coordinates, pick a target on the TV-IR terminal or link it to the radar. Then press E on the red button. The ramp throws the bomb at 62 km/h, arms it and starts the rocket motor or engine that is attached to it. Without an engine the bomb only glides a short way. The display shows what is loaded. LAUNCH on a radar or TV-IR terminal and `jmod_ez_bombdrop` fire the ramp too. ALT+E unloads. With a running engine the module climbs about 40 meters above the target and cruises there until it is close.

**Phased array radar.** A building of 6 x 6 x 6 meters with an antenna on each of its four walls, and the most expensive thing to craft in JMod. It is too big for the workbench: build it with the EZ Toolbox and look at a free spot some meters away. It comes frozen and with its own terminal, which stands in front of it. The radar sees every vehicle, NPC and player on the map, in the air and on the ground. Terrain and map buildings block it, props do not. E on the terminal opens a map of the whole area: aircraft are amber, things on the ground green, friends blue. LMB locks a target, RMB pans, the wheel zooms. SARH weapons can be linked to this terminal like to the EZ SARH Radar. Both the building and the terminal need power, the switch on the terminal works for both. More terminals can be crafted, they link themselves to your nearest radar at any distance.

**MANPAD.** A shoulder launcher, in the weapons tab of the spawn menu under **JMod - EZ CAGM**. It fires the EZ HE Rocket IR and needs no terminal. It is off at first: R switches it on, the gyro hums and the seeker works after 1.5 s. The battery lasts one minute, also while the launcher is put away or lies on the ground. Without a shot in that time it is ruined for good: R throws it away, nobody can pick it up again and it disappears after 20 s. Hold RMB and keep an aircraft inside the circle: after 1.2 s the corners close, the tone gets fast and LMB launches. Without a lock it does not fire. The seeker has the range of the IR terminal and is fooled by smoke and IRCM, the rocket by flares. Put an EZ HE Rocket IR next to you or into your JMod inventory and press R to load it again. A new rocket comes with a new battery, and the launcher is off until the next R. The blast behind the tube hurts.

**IR terminal.** Shows a camera with a 360° view: RMB or WASD turns it, the wheel zooms, a click on a frame locks the target. The camera follows a locked target, turning it by hand stops that until the next click. Only targets in the air are listed. The strip at the bottom marks the bearing of every target. There is a normal and a thermal mode. RWRs do not notice this terminal, smoke blocks its view.

**Gliding.** Lift costs speed, so a module without a motor always comes down. The glide ratio of GNSS and TV/IR is 7, that of SARH is 4: every 10 meters of height give about 70 or 40 meters of range, plus what the initial speed adds. The value is set in `ENT.Flight.Glide`.

**TV-IR terminal.** Shows live video from a linked CAGM TV-IR module. A click on any object or on the ground changes the target, also in flight. A picked object is tracked before the drop as well, while the bomb hangs on its rack. The wheel zooms, the right button turns the camera, there is a thermal mode. AUTO TARGETING lets the module choose its target by itself again.

## Server settings

| ConVar | Default | Meaning |
|---|---|---|
| `jmod_cagm_radar_range` | 62000 | range of the radar (1181 m) |
| `jmod_cagm_tvir_range` | 9000 | acquisition range of TV/IR (171 m) |
| `jmod_cagm_ir_range` | 33000 | range of the IR terminal (629 m) |
| `jmod_cagm_ramjet_speed` | 2200 | speed the EZ Ramjet Engine holds (151 km/h) |
| `jmod_cagm_target_players` | 1 | target players on foot |
| `jmod_cagm_air_height` | 150 | height from which a target counts as airborne (3 m) |

The terminal screens show meters and km/h. Settings and GNSS coordinates stay in engine units: 1 meter = 52.5 units, 1 km/h = 14.6 units/s.

Recipes are added to `JMod.Config.Craftables`. A recipe that already exists in the config under the same name is left unchanged.

## Models and textures

The geometry is described in `lua/jmod_cagm/cl_models.lua` and drawn through `ENT:GetRenderMesh`. Collisions use the standard `models/hunter/blocks`, like JMod's own bombs. Textures, icons and previews are made by the scripts in `tools/`.

```
python3 tools/gen_textures.py --png /tmp/tex
python3 tools/export_models.py /tmp/models.json
node tools/render_previews.js /tmp/models.json /tmp/tex /tmp/shots 512
```

## Tests

The scripts run the add-on in a simplified imitation of the engine (needs the `lupa` package). The first one uses the real bombs and rocket motor from the JMod repository.

```
python3 tools/test/run.py /path/to/Jackarunda-gmod
python3 tools/test/client.py
```
