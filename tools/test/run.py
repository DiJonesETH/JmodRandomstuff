#!/usr/bin/env python3
"""Loads the add-on together with JMod's real bombs and rocket motor into a mock engine and flies them.

usage: python3 tools/test/run.py /path/to/Jackarunda-gmod     (needs `lupa`)
"""
import glob, os, re, sys
from lupa.luajit21 import LuaRuntime

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
JMOD = sys.argv[1]
read = lambda p: open(p, encoding="utf-8-sig").read()

# 1. every file has to compile
probe = LuaRuntime()
load = probe.eval("function(s, n) local f, e = loadstring(s, n) return e end")
files = glob.glob(os.path.join(ROOT, "lua", "**", "*.lua"), recursive=True)
errors = [e for e in (load(read(f), "@" + os.path.relpath(f, ROOT)) for f in files) if e]
assert not errors, "\n".join(errors)
print(f"{len(files)} Lua files compile")


def world():
    lua = LuaRuntime(unpack_returned_tuples=True)
    run = lambda src, name: lua.eval("function(s, n) local f = assert(loadstring(s, n)) return f() end")(src, "@" + name)
    run(read(os.path.join(ROOT, "tools/test/engine.lua")), "engine.lua")
    run(read(os.path.join(ROOT, "tools/test/jmod_stub.lua")), "jmod_stub.lua")

    def entity(path):
        cls = os.path.basename(path)[:-4]
        lua.execute("ENT = {}")
        # JMod uses GLua's C style comments, plain Lua does not know them
        run(re.sub(r"(?m)^(\s*)//", r"\1--", read(path)), cls + ".lua")
        lua.eval("function(c) ENT.ClassName = c RegisterClass(c, ENT) ENT = nil end")(cls)

    for c in ("ezbomb", "ezbigbomb", "ezsmallbomb", "ezhebomb", "ezmoab", "eznuke", "ezthermobaricbomb", "ezclusterbuster", "ezrocketmotor", "ezbombbay", "ezherocket"):
        entity(os.path.join(JMOD, "lua/entities", f"ent_jack_gmod_{c}.lua"))
    for f in ("sh_core", "sh_lang", "sv_targets", "sv_guidance", "sv_net"):
        run(read(os.path.join(ROOT, "lua/jmod_cagm", f + ".lua")), f + ".lua")
    for f in glob.glob(os.path.join(ROOT, "lua/entities/*.lua")):
        entity(f)
    for f in glob.glob(os.path.join(ROOT, "lua/weapons/*.lua")):
        cls = os.path.basename(f)[:-4]
        lua.execute("SWEP = {Primary = {}, Secondary = {}}")
        run(read(f), cls + ".lua")
        lua.eval("function(c) SWEP.ClassName = c RegisterClass(c, SWEP) SWEP = nil end")(cls)
    lua.execute('hook.Run("Initialize")')
    run(read(os.path.join(ROOT, "tools/test/scenarios.lua")), "scenarios.lua")
    return lua


failed = 0
names = list(world().eval("ScenarioNames()").values())
for n in names:
    lua = world()
    ok, msg = lua.eval("RunScenario")(n)
    failed += not ok
    print("ok  " if ok else "FAIL", n, "-", msg)
sys.exit(1 if failed else 0)
