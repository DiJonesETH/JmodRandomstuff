-- strings go into JMod's own locale and hint tables. Missing languages fall back to English inside JMod.Lang
local CAGM = JMod.CAGM

local Text = {
	-- hints
	["cagm hint module"] = {
		"Push the module against an EZ bomb while holding it to mount it. Hold a rocket motor near its tail to add thrust. ALT+E takes the module off.",
		"Прижмите модуль к любой EZ-бомбе, удерживая его в руках, и он закрепится. Поднесите ракетный мотор к хвосту модуля для ускорения. ALT+E снимает модуль."
	},
	["cagm hint armbomb"] = {"The bomb has to be armed, an unarmed bomb falls unguided.", "Бомба должна быть взведена: невзведённая падает без наведения."},
	["cagm hint gnss"] = {"Bring the module to an EZ GNSS Terminal to upload coordinates.", "Поднесите модуль к терминалу EZ GNSS для загрузки координат."},
	["cagm hint tvir"] = {"The seeker finds vehicles and NPCs in front of it after release. Flares can distract it.", "После сброса ГСН сама ищет технику и NPC перед собой. ЛТЦ могут её отвлечь."},
	["cagm hint sarh"] = {"Link the module at an EZ SARH Radar. The radar has to keep the target locked until impact.", "Привяжите модуль к радару EZ SARH. Радар должен удерживать захват цели до самого попадания."},
	["cagm hint terminal"] = {"E: map. Click a point, bring a CAGM GNSS close and press upload.", "E: карта. Выберите точку, поднесите CAGM GNSS и нажмите «Загрузить»."},
	["cagm hint radar"] = {"E: radar screen. ALT+E: power. Lock an air target, link a CAGM SARH and launch.", "E: экран радара. ALT+E: питание. Захватите воздушную цель, привяжите CAGM SARH и запускайте."},
	["cagm hint sticker"] = {"Hold it against a vehicle and release E to stick it there. ALT+E takes it off.", "Поднесите к технике и отпустите E, чтобы закрепить. ALT+E снимает."},
	["cagm hint launcher"] = {"E: test shot. Flares are reloaded with chemicals, chaff with aluminum. Remotely: jmod_ez_flare", "E: пробный отстрел. ЛТЦ заряжаются химикатами, дипольные отражатели алюминием. Дистанционно: jmod_ez_flare"},
	["cagm hint motor"] = {"High-Energy motors only fit the EZ CAGM SARH.", "Высокоэнергетический мотор подходит только к EZ CAGM SARH."},
	["cagm hint ramjet mount"] = {
		"Push the engine against an EZ bomb while holding it to mount it. Hold an EZ Fuel Can against it to refuel. ALT+E takes it off.",
		"Прижмите двигатель к любой EZ-бомбе, удерживая его в руках, и он закрепится. Заправка: поднесите канистру EZ Fuel Can. ALT+E снимает двигатель."
	},
	["cagm hint ramjet"] = {"It lights up by itself after the drop. The bomb has to be armed and the tank must not be empty.", "Запускается сам после сброса. Бомба должна быть взведена, а бак заправлен."},
	["cagm hint smoke"] = {"E or jmod_ez_smoke: fire all loaded smoke charges. Reload with chemicals.", "E или jmod_ez_smoke: отстрел всех дымовых зарядов. Перезарядка химикатами."},
	["cagm hint ircm"] = {"Works on its own. E switches it on and off.", "Работает сама. E включает и выключает."},
	["cagm hint rocket"] = {"E: pick up, ALT+E: arm. Link it at a terminal, lock an airborne vehicle and launch.", "E: взять, ALT+E: взвести. Привяжите к терминалу, захватите технику в воздухе и запускайте."},
	["cagm hint irterm"] = {"E: screen. ALT+E: power. Lock an air target, link an EZ HE Rocket IR and launch.", "E: экран. ALT+E: питание. Захватите воздушную цель, привяжите EZ HE Rocket IR и запускайте."},
	["cagm hint tvterm"] = {"E: screen. Link a CAGM TV-IR nearby, then click on the picture to change its target.", "E: экран. Привяжите CAGM TV-IR рядом, затем щёлкните по картинке, чтобы сменить цель."},
	-- menus
	["cagm ir title"] = {"IR SEARCH AND TRACK", "ТЕРМИНАЛ IR"},
	["cagm irhelp"] = {"RMB drag or WASD: turn   wheel: zoom   LMB on a frame: lock", "ПКМ или WASD: поворот   колесо: зум   ЛКМ по рамке: захват"},
	["cagm tv title"] = {"TV/IR WEAPON CONTROL", "ТЕРМИНАЛ TV/IR"},
	["cagm tvhelp"] = {"LMB: set target   RMB drag: look around   wheel: zoom", "ЛКМ: указать цель   ПКМ: осмотреться   колесо: масштаб"},
	["cagm novideo"] = {"NO VIDEO: link a CAGM TV-IR", "НЕТ ВИДЕО: привяжите CAGM TV-IR"},
	["cagm thermal"] = {"THERMAL", "ТЕПЛОВИЗОР"},
	["cagm auto"] = {"AUTO TARGETING", "АВТОПОИСК"},
	["cagm tracking"] = {"TRACKING", "СОПРОВОЖДЕНИЕ"},
	["cagm map title"] = {"GNSS MISSION TERMINAL", "ТЕРМИНАЛ GNSS"},
	["cagm sat"] = {"SATELLITE", "СПУТНИК"},
	["cagm topo"] = {"TERRAIN", "РЕЛЬЕФ"},
	["cagm target"] = {"TARGET COORDINATES", "КООРДИНАТЫ ЦЕЛИ"},
	["cagm set"] = {"SET COORDINATES", "ЗАДАТЬ КООРДИНАТЫ"},
	["cagm clear"] = {"CLEAR", "СБРОС"},
	["cagm center"] = {"CENTER ON TERMINAL", "К ТЕРМИНАЛУ"},
	["cagm modules"] = {"MODULES IN RANGE", "МОДУЛИ РЯДОМ"},
	["cagm nomodules"] = {"Bring a module close to the terminal", "Поднесите модуль к терминалу"},
	["cagm upload"] = {"UPLOAD COORDINATES", "ЗАГРУЗИТЬ КООРДИНАТЫ"},
	["cagm uploaded"] = {"loaded", "загружен"},
	["cagm empty"] = {"empty", "пусто"},
	["cagm maphelp"] = {"LMB: select point   RMB drag: pan   wheel: zoom", "ЛКМ: выбрать точку   ПКМ: двигать   колесо: масштаб"},
	["cagm m"] = {"m", "м"},
	["cagm kmh"] = {"km/h", "км/ч"},
	["cagm notarget"] = {"NO TARGET", "НЕТ ЦЕЛИ"},
	["cagm radar title"] = {"SARH FIRE CONTROL RADAR", "РАДАР ПОДСВЕТА SARH"},
	["cagm contacts"] = {"AIR CONTACTS", "ВОЗДУШНЫЕ ЦЕЛИ"},
	["cagm nocontacts"] = {"No air contacts", "Воздушных целей нет"},
	["cagm lock"] = {"LOCK", "ЗАХВАТ"},
	["cagm unlock"] = {"DROP LOCK", "СНЯТЬ ЗАХВАТ"},
	["cagm link"] = {"LINK", "ПРИВЯЗАТЬ"},
	["cagm launch"] = {"LAUNCH", "ПУСК"},
	["cagm linked"] = {"linked", "привязан"},
	["cagm unlinked"] = {"not linked", "не привязан"},
	["cagm nomotor"] = {"no motor", "нет мотора"},
	["cagm nobomb"] = {"no bomb", "нет бомбы"},
	["cagm ready"] = {"ready", "готов"},
	["cagm inflight"] = {"in flight", "в полёте"},
	["cagm power on"] = {"RADAR ON", "ВКЛЮЧИТЬ"},
	["cagm power off"] = {"RADAR OFF", "ВЫКЛЮЧИТЬ"},
	["cagm standby"] = {"STANDBY", "ОЖИДАНИЕ"},
	["cagm radarhelp"] = {"LMB on a contact: lock   wheel: scale", "ЛКМ по цели: захват   колесо: масштаб"},
	-- RWR
	["cagm rwr clear"] = {"CLEAR", "ЧИСТО"},
	["cagm rwr search"] = {"SEARCH", "ОБЗОР"},
	["cagm rwr lock"] = {"LOCK", "ЗАХВАТ"},
	["cagm rwr launch"] = {"MISSILE", "ПУСК РАКЕТЫ"},
	["cagm fuel"] = {"FUEL", "ТОПЛИВО"},
	["cagm flares"] = {"FLARE", "ЛТЦ"},
	["cagm chaff"] = {"CHAFF", "ДО"}
}

JMod.Locales = JMod.Locales or {}
JMod.Hints = JMod.Hints or {}

local function Register()
	for i, lang in ipairs({"en", "ru"}) do
		JMod.Locales[lang] = JMod.Locales[lang] or {}
		for key, str in pairs(Text) do JMod.Locales[lang][key] = str[i] end
	end

	local H = JMod.Hints
	for key in pairs(Text) do
		if string.StartWith(key, "cagm hint ") then H[key] = {LangKey = key, RepeatCount = 2} end
	end

	-- the workbench shows a hint named after the crafted class
	H["ent_jack_gmod_ezcagm_gnss"] = {LangKey = "cagm hint module", Followup = "cagm hint gnss"}
	H["ent_jack_gmod_ezcagm_tvir"] = {LangKey = "cagm hint module", Followup = "cagm hint tvir"}
	H["ent_jack_gmod_ezcagm_sarh"] = {LangKey = "cagm hint module", Followup = "cagm hint sarh"}
	H["ent_jack_gmod_ezrocketmotor_he"] = {LangKey = "cagm hint motor"}
	H["ent_jack_gmod_ezramjet"] = {LangKey = "cagm hint ramjet mount", Followup = "cagm hint ramjet"}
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
		return JMod.Lang and JMod.Lang(key) or Text[key] and Text[key][1] or key
	end

	function CAGM.DistText(units)
		return math.Round(CAGM.Meters(units)) .. " " .. CAGM.L("cagm m")
	end

	function CAGM.SpeedText(unitsPerSecond)
		return math.Round(CAGM.Kmh(unitsPerSecond)) .. " " .. CAGM.L("cagm kmh")
	end
end
