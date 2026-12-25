#!/usr/bin/env python3
"""python3 tests/code_test.py  (from the repo root; needs luajit): tools/og_code.py against the addon's own Share.lua.
1. every built-in guide: the addon's code decodes in Python to the same data the addon decodes;
2. the other way: a code made in Python imports in the addon (Share.Decode + the validator) as the same guide."""
import json
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
import og_code  # noqa: E402

LUA = r'''
OpenGuideDB = nil
UnitName = function() return "Tester" end; GetRealmName = function() return "Test" end
local noop = function() end
CreateFrame = function() return setmetatable({}, { __index = function() return noop end }) end
strsplit = function(sep, s) local t = {}; for p in (s .. sep):gmatch("(.-)" .. sep) do t[#t + 1] = p end; return unpack(t) end
SlashCmdList = {}
for _, f in ipairs({ "Libs/LibStub.lua", "Libs/LibDeflate.lua", "Libs/LibSerialize.lua", "Game.lua", "Core.lua", "Guide.lua", "Library.lua", "Share.lua", "Runner.lua" }) do dofile("OpenGuide/" .. f) end
local GF = OpenGuide
-- plain data -> JSON (arrays are tables whose keys are 1..n)
local function json(v)
  local t = type(v)
  if t == "table" then
    local n = 0; for _ in pairs(v) do n = n + 1 end
    local out = {}
    if n > 0 and #v == n then
      for i = 1, n do out[i] = json(v[i]) end
      return "[" .. table.concat(out, ",") .. "]"
    end
    local keys = {}; for k in pairs(v) do keys[#keys + 1] = k end; table.sort(keys)
    for i, k in ipairs(keys) do out[i] = json(tostring(k)) .. ":" .. json(v[k]) end
    return "{" .. table.concat(out, ",") .. "}"
  elseif t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(c) return ("\\u%04x"):format(c:byte()) end) .. '"'
  elseif t == "number" then
    return v == math.floor(v) and ("%d"):format(v) or ("%.17g"):format(v)
  end
  return tostring(v)
end
local mode = arg[1]
if mode == "encode" then
  for _, file in ipairs({ "Demo.lua", "Northshire.lua", "Chicken.lua" }) do dofile("OpenGuide/Games/Forever/Guides/" .. file) end
  for _, id in ipairs(GF.Library.order) do
    local g = GF.Library.builtin[id]
    print(GF.Share.Encode(g)); print(json(g))
  end
elseif mode == "code" then
  local link = io.read("*a"):match('"(.*)"')
  print(GF.Share.Encode({ v = 1, id = "film", title = "Film", video = link, steps = { { text = link } } }))
else
  local g, err = GF.Share.Decode(io.read("*a"))
  if not g then print("ERROR " .. tostring(err)) else print(json(g)) end
end
'''


def lua(mode, stdin=None):
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as f:
        f.write(LUA)
    try:
        return subprocess.run(["luajit", f.name, mode], input=stdin, capture_output=True, text=True, check=True).stdout
    finally:
        os.unlink(f.name)


def main():
    fails = checks = 0

    def check(ok, msg):
        nonlocal fails, checks
        checks += 1
        if not ok:
            fails += 1
            print("FAIL:", msg)

    lines = lua("encode").strip().split("\n")
    check(len(lines) == 6, "three built-in guides encoded")
    for code, want in zip(lines[0::2], lines[1::2]):
        want = json.loads(want)
        got = og_code.decode(code)
        check(got == want, f"{want['id']}: the addon's code decodes in Python to the same guide")
        # and back: Python's code imports in the addon as the same guide
        back = lua("decode", og_code.encode(got)).strip()
        check(not back.startswith("ERROR") and json.loads(back) == want, f"{want['id']}: Python's code imports in the addon ({back[:60]})")
    # odd values
    odd = {"v": 1, "id": "odd-1", "title": "Ünïcode ✓ title", "minLevel": 60, "tags": ["a", "b"], "steps": [
        {"text": "x" * 300, "at": {"map": 1436, "x": 55.9, "y": 0.123456789, "r": 4}, "done": {"type": "kill", "npc": 100000, "count": 5000}},
        {"text": "go", "at": {"map": 70000, "x": 100, "y": 0}, "done": {"type": "arrive"}}]}
    check(og_code.decode(og_code.encode(odd)) == odd, "Python round trip of odd values")
    back = lua("decode", og_code.encode(odd)).strip()
    check(not back.startswith("ERROR") and json.loads(back) == odd, f"odd values import in the addon ({back[:80]})")
    link = "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
    film = dict(odd, video=link, steps=[{"text": link}])
    check(og_code.decode(og_code.encode(film)) == film, "Python round trip of a video")
    back = lua("decode", og_code.encode(film)).strip()
    check(not back.startswith("ERROR") and json.loads(back) == film, f"a video imports in the addon ({back[:80]})")
    code = lua("code", json.dumps(link)).strip()
    check(og_code.decode(code) == {"v": 1, "id": "film", "title": "Film", "video": link, "steps": [{"text": link}]}, "the addon's code with a video decodes in Python")
    bad = dict(odd, steps=[{"text": "x", "macro": "/run print(1)"}])
    check(lua("decode", og_code.encode(bad)).startswith("ERROR"), "the addon still refuses an unsafe guide whoever made the code")
    # the test vector of docs/format.md
    vec = "!OG1!"
    doc = open(os.path.join(os.path.dirname(__file__), "..", "docs", "format.md"), encoding="utf-8").read() if os.path.exists("docs/format.md") else ""
    for line in doc.split("\n"):
        if line.startswith("!OG1!"):
            g = og_code.decode(line.strip())
            check(g["id"] == "hello-guide" and len(g["steps"]) == 2, "the example code of docs/format.md decodes")
            vec = line
    check(vec != "!OG1!" or not doc, "docs/format.md has its example code")
    print(f"{checks} checks, {fails} failed")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
