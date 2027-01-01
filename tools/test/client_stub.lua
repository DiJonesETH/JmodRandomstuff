SERVER, CLIENT = false, true
Drawn = {tris = 0, texts = 0, meshes = 0, missing = {}}
local function stub(extra)
	return setmetatable(extra or {}, {__index = function(t, k) local f = function() end rawset(t, k, f) return f end})
end
function Color(r, g, b, a) return {r = r, g = g, b = b, a = a or 255} end
color_white, color_black = Color(255, 255, 255), Color(0, 0, 0)
-- strict: unknown members are errors, a typo in an API name has to show up
local function only(list, extra)
	local t = extra or {}
	for n in list:gmatch("%S+") do t[n] = t[n] or function() end end
	return setmetatable(t, {__index = function(_, k) error("unknown API member " .. tostring(k), 2) end})
end
local function num(...) for i = 1, select("#", ...) do local v = select(i, ...) assert(type(v) == "number" and v == v, "number expected, argument " .. i) end end
surface = only("CreateFont PlaySound SetMaterial DrawTexturedRect", {
	SetDrawColor = function(r, g, b, a) if type(r) ~= "table" then num(r, g, b) end end,
	DrawRect = num, DrawLine = num, DrawCircle = num, DrawOutlinedRect = num
})
local function text(t, f, x, y, c) assert(t ~= nil and f and type(x) == "number" and type(y) == "number" and (c == nil or type(c) == "table"), "bad text call") Drawn.texts = Drawn.texts + 1 end
draw = only("RoundedBox", {SimpleText = text, SimpleTextOutlined = text, DrawText = text})
render = only("SetModelLighting SetBlend SetMaterial DrawSprite PushRenderTarget PopRenderTarget Clear FogMode", {ComputeLighting =  function() return Vector(.5, .5, .5) end, GetViewSetup = function() return {fov = 106, origin = Vector(100, 0, 0)} end, SuppressEngineLighting = function() end, MaterialOverride = function() end,
	RenderView = function(v) if v.ortho then Drawn.view = v Drawn.shots = (Drawn.shots or 0) + 1 else assert(v.fov) Drawn.tv = v for _, h in pairs(hook._h.PreDrawOpaqueRenderables) do h() end for _, h in pairs(hook._h.PostDrawOpaqueRenderables) do h() end end end})
cam = only("Start3D2D End3D2D", {PushModelMatrix = function(m) assert(m and m.t) Drawn.pushed = (Drawn.pushed or 0) + 1 end, PopModelMatrix = function() Drawn.pushed = Drawn.pushed - 1 end})
vgui = {}
function Material(n) return {name = n} end
function CreateMaterial() return stub() end
function GetRenderTargetEx() return {GetName = function() return "rt" end} end
function DynamicLight() return {} end
function LocalPlayer() return Me end
function EyePos() return Vector(100, 0, 0) end
function EyeAngles() return Angle(0, 30, 0) end
function ScrW() return 1920 end
function ScrH() return 1080 end
function SysTime() return CurTime() end
RealTime = SysTime
function HSV() end
MATERIAL_FOG_NONE, MATERIAL_RT_DEPTH_SEPARATE, IMAGE_FORMAT_RGBA8888 = 0, 1, 0
TOP, LEFT, RIGHT, FILL, BOTTOM, MOUSE_LEFT, MOUSE_RIGHT = 1, 2, 3, 4, 5, 107, 108
TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP, TEXT_ALIGN_BOTTOM = 0, 1, 2, 3, 4
function math.Approach(a, b, d) return a < b and math.min(a + d, b) or math.max(a - d, b) end
math.ApproachAngle = math.Approach
function math.NormalizeAngle(a) return (a + 180) % 360 - 180 end
function LerpAngle(f, a, b) return Angle(a.p + (b.p - a.p) * f, a.y + (b.y - a.y) * f, 0) end
getmetatable(Angle()).Normalize = function() end
Mouse = {x = 300, y = 300, down = false}
input = {IsKeyDown = function() return false end, IsMouseDown = function(b) return Mouse.down == b end, GetCursorPos = function() return Mouse.x, Mouse.y end}
KEY_A, KEY_D, KEY_S, KEY_W = 1, 2, 3, 4
function Entity() return NULL end

-- affine matrix
local MM = {} MM.__index = MM
function Matrix() return setmetatable({m = Angle():Basis(), t = Vector()}, MM) end
local function rv(m, v) return m[1] * v.x + m[2] * v.y + m[3] * v.z end
function MM:Set(o) self.m, self.t = {o.m[1], o.m[2], o.m[3]}, o.t end
function MM:Translate(v) self.t = self.t + rv(self.m, v) end
function MM:Rotate(a) local b, n = a:Basis(), {} for i = 1, 3 do n[i] = rv(self.m, b[i]) end self.m = n end
function MM:Scale(v) self.m = {self.m[1] * v.x, self.m[2] * v.y, self.m[3] * v.z} end
function MM:GetTranslation() return self.t end
function Mesh(mat) assert(mat) return {Draw = function() Drawn.direct = (Drawn.direct or 0) + 1 end, BuildFromTriangles = function(_, t) assert(#t % 3 == 0 and #t > 0) Drawn.meshes = Drawn.meshes + 1 Drawn.tris = Drawn.tris + #t / 3 end} end

-- entities get the client side methods on top of the engine stub
local probe = ents.Create("probe")
local EM = EntityMethods
probe:Remove()
function EM:DrawModel() local r = self.GetRenderMesh and self:GetRenderMesh() assert(r and r.Mesh and r.Material and r.Matrix, "DrawModel without a mesh") end
function EM:SetRenderBounds() end
function EM:SetNoDraw(b) self._GetNoDraw = b end
function EM:IsDormant() return false end
function ParticleEmitter() return stub({Add = function() return stub() end}) end
function EM:WorldToLocalAngles(a) return a end
EM.LocalToWorldAngles = EM.WorldToLocalAngles
function EM:GetPlayerColor() return Vector() end

-- panels: remember children, let the test call their methods
Panels = {}
local PM = {} 
-- fields that the menus keep on panels are nil until they are set, everything else is a method
local State = {} for w in ("removed closed on val Size OX OY X Y Half Mode Dirty Shot Grid Drag Range Mods Sel Label Col NextList NextBeat OnThink DoClick First ViewX ViewY DragFrom NextGrid OnViewChanged"):gmatch("%S+") do State[w] = true end
PM.__index = function(t, k) if State[k] then return nil end return PM["_" .. k] or function() end end
function PM._IsValid(s) return not s.removed end
function PM._GetWide(s) return s.w end
function PM._GetTall(s) return s.h end
function PM._SetWide(s, w) s.w = w end
function PM._SetTall(s, h) s.h = h end
function PM._SetSize(s, w, h) s.w, s.h = w, h end
function PM._CursorPos() return 200, 220 end
function PM._IsHovered() return true end
function PM._IsDown() return false end
function PM._SetEnabled(s, b) assert(type(b) == "boolean", "SetEnabled wants a boolean, got " .. type(b)) s.on = b end
function PM._IsEnabled(s) return s.on ~= false end
function PM._SetValue(s, v) s.val = tostring(v) end
function PM._GetValue(s) return s.val or "" end
function PM._Remove(s) s.removed = true if rawget(s, "OnRemove") then s:OnRemove() end end
function PM._Close(s) s.closed = true end
vgui.Create = function(c) assert(c) local p = setmetatable({w = 700, h = 700, class = c}, PM) Panels[#Panels + 1] = p return p end

-- net: queue of values
Net = {queue = {}, handlers = {}, sent = {}}
local function rd() assert(#Net.queue > 0, "net underflow") return table.remove(Net.queue, 1) end
net = {Receive = function(n, f) Net.handlers[n] = f end, Start = function(n) Net.cur = {n} end, SendToServer = function() Net.sent[#Net.sent + 1] = Net.cur end}
for _, n in ipairs({"Entity", "UInt", "String", "Bool", "Float"}) do
	net["Read" .. n] = rd
	net["Write" .. n] = function(v) assert(v ~= nil) table.insert(Net.cur, v) end
end

-- weapons
-- like the engine: nothing is created while a frame is drawn
Rendering, NoEntities = false, false
function ents.CreateClientside(c) if Rendering or NoEntities then return nil end return ents.Create(c) end
function EM:SetRenderOrigin() end
function EM:SetRenderAngles() end
function EM:SetupBones() end
function EM:LookupBone() return 1 end
function EM:GetBoneMatrix() local m = Matrix() m.GetAngles = function() return Angle() end return m end
function EM:GetFOV() return 90 end
function EM:OnGround() return true end
getmetatable(Vector()).ToScreen = function() return {x = 900, y = 500, visible = true} end
function LocalToWorld(p, a, o, b)
	local m, n = b:Basis(), a:Basis()
	local e = ents.Create("x") e:SetBasis({rv(m, n[1]), rv(m, n[2]), rv(m, n[3])})
	return o + rv(m, p), e:GetAngles()
end
