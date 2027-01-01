-- the parts of JMod that the tested entities call
JMod = {CAGM = {}, Config = {Craftables = {}, General = {}, Machines = {}, ResourceEconomy = {ForceLoadAllResources = true}}, EZ_STATE_ON = 1, EZ_STATE_OFF = 0, EZ_STATE_BROKEN = -1, EZ_GRADE_BASIC = 1, EZ_GRADE_BUFFS = {1}, Wind = Vector()}
JMod.EZ_RESOURCE_TYPES = setmetatable({}, {__index = function(_, k) return k:lower() end})
function JMod.SetEZowner(e, o) if IsValid(e) then e.EZowner = o end end
function JMod.GetEZowner(e) return IsValid(e) and e.EZowner or NULL end
function JMod.Hint() end
function JMod.DamageSpark() end
function JMod.LinCh(n, a, b) return n >= a + (b - a) * math.random() end
function JMod.IsAltUsing() return false end
function JMod.ShouldAllowControl() return true end
function JMod.IsEntContained() return false end
function JMod.AeroDrag() end
function JMod.RemoveFromInventory(ply, ent) ent._parent = nil end

-- the machine base is replaced by its minimum
local M = {}
function M:SetupDataTables()
	self:NetworkVar("Int", 0, "State")
	self:NetworkVar("Int", 1, "Grade")
	self:NetworkVar("Float", 0, "Electricity")
	if self.CustomSetupDataTables then self:CustomSetupDataTables() end
end
function M:Initialize()
	self:PhysicsInit()
	self._static = true
	self:SetState(0)
	self._mins, self._maxs = Vector(-18, -18, -18), Vector(18, 18, 18)
	if self.CustomInit then self:CustomInit() end
	self:SetElectricity(100)
end
function M:ConsumeElectricity(a) self:SetElectricity(math.max(self:GetElectricity() - a, 0)) end
RegisterClass("ent_jack_gmod_ezmachine_base", M)
