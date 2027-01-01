#!/usr/bin/env python3
"""Smoke test of the client side: draws every entity and opens both menus against stubbed drawing functions.

usage: python3 tools/test/client.py
"""
import glob, os
from lupa.luajit21 import LuaRuntime

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
read = lambda p: open(p, encoding="utf-8-sig").read()
lua = LuaRuntime(unpack_returned_tuples=True)
run = lambda src, name: lua.eval("function(s, n) return assert(loadstring(s, n))() end")(src, "@" + name)
for f in ("engine.lua", "jmod_stub.lua", "client_stub.lua"):
    run(read(os.path.join(ROOT, "tools/test", f)), f)
for f in ("sh_core", "sh_lang", "cl_models", "cl_manpad", "cl_ui_gnss", "cl_ui_radar", "cl_ui_tv", "cl_ui_ir", "cl_ui_phased", "cl_hud"):
    run(read(os.path.join(ROOT, "lua/jmod_cagm", f + ".lua")), f + ".lua")
lua.execute('RegisterClass("ent_jack_gmod_ezrocketmotor", {}) RegisterClass("ent_jack_gmod_ezherocket", {})')
for f in glob.glob(os.path.join(ROOT, "lua/entities/*.lua")):
    lua.execute("ENT = {}")
    run(read(f), os.path.basename(f))
    lua.eval("function(c) RegisterClass(c, ENT) end")(os.path.basename(f)[:-4])
for f in glob.glob(os.path.join(ROOT, "lua/weapons/*.lua")):
    lua.execute("SWEP = {Primary = {}, Secondary = {}}")
    run(read(f), os.path.basename(f))
    lua.eval("function(c) RegisterClass(c, SWEP) end")(os.path.basename(f)[:-4])
print(run(read(os.path.join(ROOT, "tools/test/client_smoke.lua")), "client_smoke.lua"))
