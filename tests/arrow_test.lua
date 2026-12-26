-- luajit tests/arrow_test.lua  (from the repo root): the drawing of the world arrow, with textures that remember their corners
local fails, n = 0, 0
local function check(ok, msg) n = n + 1; if not ok then fails = fails + 1; print("FAIL: " .. msg) end end
local texts = {}
local function Obj()
  local o = { v = {} }
  return setmetatable(o, { __index = function(_, k)
    if not k:match("^%u") then return nil end
    if k:match("^Create") then return function() return Obj() end end
    if k == "SetVertexOffset" then return function(s, i, x, y) s.v[i] = { x, y } end end
    if k == "SetPoint" then return function(s, a, b, c, x, y) s.at = { x, y } end end
    if k == "SetSize" then return function(s, w, h) s.size = { w, h } end end
    if k == "SetVertexColor" then return function(s, ...) s.color = { ... } end end
    if k == "SetStartPoint" then return function(s, _, _, x, y) s.a = { x, y } end end
    if k == "SetEndPoint" then return function(s, _, _, x, y) s.b = { x, y } end end
    if k == "SetText" then return function(s, t) s.text = t end end
    if k == "GetStringWidth" then return function(s) return #(s.text or "") * 7 end end
    if k == "SetScript" then return function(s, e, fn) s[e] = fn end end
    if k == "Show" then return function(s) s.shown = true end end
    if k == "Hide" then return function(s) s.shown = false end end
    if k == "SetShown" then return function(s, v) s.shown = v and true or false end end
    return function() end
  end })
end
UIParent = Obj(); GetTime = function() return 0 end
CreateFrame = function(_, name) local o = Obj(); if name then _G[name] = o end; return o end
C_Map = { GetMapInfo = function(m) return { name = "Zone " .. m } end }
local yards, bearing, map = 56, 0, 1
local step = { text = "Go to {n:Goldshire}", at = { map = 1, x = 1, y = 1 } }
local goals = {}
local S = { GOLD = { 1, .8, .5 }, CREAM = { 1, 1, .9 }, NIGHT = { .07, .2, .2 }, ART = {} }
S.Font = function(fs) return fs end; S.SetText = function(fs, t) fs:SetText(t) end; S.Panel = function() end; S.Tip = function() end; S.Art = function() end
OpenGuide = { Tracker = { Style = S }, DB = function() return { ui = { pinOff = true } } end, Char = function() return {} end, Print = print,
  Run = { Guide = function() return {} end, Step = function() return step, 4 end, Arrived = function() return true end, Subscribe = function() end, Goals = function() return goals end,
    Env = { yards = function() return yards end, bearing = function() return bearing end, pos = function() return map end } } }
OpenGuide.Game = { key = "forever" }; OpenGuide.LINES = {}
OpenGuide.Run.Has = function() end
dofile("OpenGuide/Guide.lua"); dofile("OpenGuide/Highlight.lua")
dofile("OpenGuide/Arrow.lua")
local A = OpenGuide.Arrow
local function At(b, y, m) bearing, yards, map = b, y or 56, m or 1; A.Refresh(); OpenGuideArrow.angle = nil; OpenGuideArrow.slow = 1; OpenGuideArrow.OnUpdate(OpenGuideArrow, 1); return OpenGuideArrow end
-- the four corners of a face on the screen, in turn, and which way they turn
local function Quad(t)
  local x, y, w, h, v = t.at[1], t.at[2], t.size[1] / 2, t.size[2] / 2, t.v
  return { { x - w + v[1][1], y + h + v[1][2] }, { x + w + v[3][1], y + h + v[3][2] }, { x + w + v[4][1], y - h + v[4][2] }, { x - w + v[2][1], y - h + v[2][2] } }
end
local function Area(q) local a = 0; for i = 1, 4 do local p, o = q[i], q[i % 4 + 1]; a = a + p[1] * o[2] - o[1] * p[2] end; return a / 2 end
for k = 0, 15 do
  local f = At(k * math.pi / 8)
  local faces = { f.draw.right[1], f.draw.right[2], f.draw.left[1], f.draw.left[2], f.draw.shadow[1], f.draw.shadow[2], f.draw.shadow[3], f.draw.shadow[4] }
  for i, t in ipairs(faces) do check(Area(Quad(t)) < 1, ("face %d turns the right way at %d/16"):format(i, k)) end
  for i = 1, 8 do local e, o = f.draw.edges[i], f.draw.edges[i % 8 + 1]; check(math.abs(e.b[1] - o.a[1]) < .01 and math.abs(e.b[2] - o.a[2]) < .01, "the outline is closed") end
end
local f = At(0)
check(math.abs(f.draw.edges[1].a[1]) < .01 and f.draw.edges[1].a[2] > 10, "straight ahead: the point is up")
check(f.draw.left[1].color[2] > f.draw.right[1].color[2] and f.draw.left[1].color[2] > f.draw.left[1].color[1], "on the way: green, the left half bright")
check(f.sign.step.text == "Step 4" and f.sign.far.text == "56 yd" and f.sign.zone.text == "", "the sign")
f = At(math.pi / 2); check(f.draw.edges[1].a[1] < -10, "a spot to the left: the point is left")
f = At(math.pi); check(f.draw.right[1].color[1] > .9 and f.draw.right[1].color[2] < .6, "turned away: red, the half on the left of the screen bright")
f = At(0, 56, 2); check(f.sign.zone.text == "Zone 1", "another zone of the continent is named")
f = At(0, 9); check(f.sign.far.text == "9 yd" and f.draw.shown, "inside a wide spot it still points")
check(not f.goalRing.shown and f.sign.what.text == "Go to Goldshire", "no objective: the step's own words")
f = At(0, 3); check(f.sign.far.text == "Arrived" and f.draw.shown == false and f.goalRing.shown and f.sign.what.text == "Go to Goldshire", "on the spot: the ring, and what to do")
f = At(0, 9); check(not f.goalRing.shown and f.draw.shown, "off it again: the arrow")
-- what to do there
step.npc, step.mob = { id = 1, name = "Marshal McBride" }, { id = 6, name = "Kobold Vermin" }
goals = { { goal = { type = "quest", id = 5, state = "turnin", name = "A Threat Within" }, done = true }, { goal = { type = "quest", id = 7, state = "accept", name = "Kobold Camp Cleanup" } } }
check(A.Job(step, 4) == "Accept Kobold Camp Cleanup", "the first job that is open: " .. A.Job(step, 4))
goals = { { goal = { type = "kill", npc = 6, count = 10 }, have = 3, need = 10 } }; check(A.Job(step, 4) == "Kill Kobold Vermin 3/10", "a kill with its count: " .. A.Job(step, 4))
goals = { { goal = { type = "talk", npc = 1 } } }; check(A.Job(step, 4) == "Talk to Marshal McBride", "a talk")
goals = { { goal = { type = "talk", npc = 1, act = "Ask for {q:Help}" } } }; check(A.Job(step, 4) == "Ask for Help", "the guide's own words")
goals = {}; step.text = ("word "):rep(20); check(#A.Job(step, 4) <= 47 and A.Job(step, 4):find("word%.%.%.$"), "a long text is cut at a word"); step.text = "\195\169" .. ("\195\169"):rep(40)
check(not A.Job(step, 4):find("\195%."), "never inside a letter"); step.text = "x"
-- the time left
local t, left = {}, nil
for i = 0, 10 do left = A.Eta(t, 70 - 1.4 * i, i * .2) end -- 7 yards a second
check(left and math.abs(left - 8) < .1, "running at 7 yd/s with 56 yd to go: 8 s, got " .. tostring(left))
for i = 1, 20 do left = A.Eta(t, 56, 2 + i * .2) end; check(left == nil, "standing: no time")
for i = 1, 20 do left = A.Eta(t, 56 + i, 6 + i * .2) end; check(left == nil, "going away: no time")
check(A.Eta(t, 5000, 10.2) == nil and A.Eta(t, 20, 10.4) == nil, "a teleport is no speed")
check(A.Clock(3.7) == "0:03" and A.Clock(125) == "2:05", "0:03")
S.Native = function() return true end; f = At(math.pi / 2, 1187)
check(f.pointer.shown and f.sign.shown == false and f.draw.shown == false and f.pointer.far.text == "1187 yd", "the game's look: its pointer in place of ours")
check(f.pointer.arrow.at[1] < -30 and math.abs(f.pointer.arrow.at[2]) < .01, "... on the side of the spot")
f = At(0, 3); check(f.pointer.arrow.shown == false and f.pointer.far.text == "Arrived" and f.goalRing.shown and f.pointer.icon.shown == false, "... on the spot")
S.Native = function() return false end; f = At(0); check(f.sign.shown and f.draw.shown and f.pointer.shown == false, "and back to ours")
OpenGuide.Run.Env.yards = function() end; f = At(0); check(f.sign.far.text == "in Zone 1" and f.draw.shown and not f.broken, "another continent")
print(("%d checks, %d failed"):format(n, fails)); os.exit(fails == 0 and 0 or 1)
