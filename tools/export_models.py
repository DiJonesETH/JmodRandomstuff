#!/usr/bin/env python3
"""Runs lua/jmod_cagm/cl_models.lua outside the game and dumps every mesh to JSON (needs `lupa`).

usage: python3 tools/export_models.py out.json
"""
import json, os, sys
from lupa.luajit21 import LuaRuntime

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute("JMod = {CAGM = {}}")
lua.execute(open(os.path.join(ROOT, "tools/test/engine.lua"), encoding="utf-8").read())  # Vector, Angle, math
for f in ("cl_models.lua", "cl_manpad.lua"):
    lua.execute(open(os.path.join(ROOT, "lua/jmod_cagm", f), encoding="utf-8").read())
CAGM = lua.globals().JMod.CAGM


def dump(mats):
    out = {}
    for mat, verts in mats.items():
        pos, nrm, uv = [], [], []
        for v in verts.values():
            pos += [round(v[1][i], 4) for i in (1, 2, 3)]
            nrm += [round(v[2][i], 4) for i in (1, 2, 3)]
            uv += [round(v[3][i], 5) for i in (1, 2)]
        out[mat] = {"pos": pos, "nrm": nrm, "uv": uv}
    return out


models = {name: dump(fn()) for name, fn in CAGM.Models.items()}
models["band"] = dump(CAGM.BandModel(8.3))
total = 0
for name, mats in models.items():
    tris = sum(len(m["pos"]) // 9 for m in mats.values())
    ext = [(min(min(m["pos"][i::3]) for m in mats.values()), max(max(m["pos"][i::3]) for m in mats.values())) for i in range(3)]
    print(f"{name:14s} {tris:5d} tris  {len(mats)} mats ", " ".join("%6.1f..%-6.1f" % e for e in ext))
    # winding check: stored clockwise, so the geometric normal has to oppose the stored one
    bad = 0
    for m in mats.values():
        p, n = m["pos"], m["nrm"]
        for t in range(0, len(p), 9):
            a, b, c = p[t:t + 3], p[t + 3:t + 6], p[t + 6:t + 9]
            u, w = [b[i] - a[i] for i in range(3)], [c[i] - a[i] for i in range(3)]
            g = (u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0])
            avg = [n[t + i] + n[t + 3 + i] + n[t + 6 + i] for i in range(3)]
            if sum(g[i] * avg[i] for i in range(3)) > 1e-4:
                bad += 1
            if any(x != x for x in p[t:t + 9] + n[t:t + 9]):
                raise SystemExit(f"NaN in {name}")
    if bad:
        print("   !! flipped triangles:", bad)
json.dump(models, open(sys.argv[1], "w"))
