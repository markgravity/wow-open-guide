-- luajit tests/guide_test.lua  (from the repo root)
local function dofileAddon(f) dofile("OpenGuide/" .. f) end
OpenGuideDB = nil
UnitName = function() return "Tester" end
GetRealmName = function() return "Test" end
local noop = function() end
local frame = setmetatable({}, { __index = function() return noop end })
CreateFrame = function() return frame end
strsplit = function(sep, s) local t = {}; for p in (s .. sep):gmatch("(.-)" .. sep) do t[#t + 1] = p end; return unpack(t) end
strmatch = string.match; SlashCmdList = {}
for _, f in ipairs({ "Libs/LibStub.lua", "Libs/LibDeflate.lua", "Libs/LibSerialize.lua", "Game.lua", "Core.lua", "Guide.lua", "Library.lua", "Share.lua", "Runner.lua", "Games/Forever/Encounters.lua", "Highlight.lua", "Auto.lua" }) do dofileAddon(f) end
local GF = OpenGuide

local fails, n = 0, 0
local function Builtin(file) -- a built-in guide file must register (the library rejects an invalid one)
  local before = #GF.Library.order
  dofile("OpenGuide/Games/Forever/Guides/" .. file)
  return #GF.Library.order == before + 1
end
local function check(cond, msg) n = n + 1; if not cond then fails = fails + 1; print("FAIL: " .. msg) end end

local guide = { v = 1, id = "demo", title = "Demo", author = "me", steps = {
  { text = "Talk to Marshal McBride", npc = { id = 197, name = "Marshal McBride" }, at = { map = 37, x = 42.1, y = 65.9 }, done = { type = "quest", id = 783, state = "accept" } },
  { text = "Kill 3 kobolds", mob = { id = 6, name = "Kobold Vermin" }, done = { type = "kill", npc = 6, count = 3 } },
  { text = "Read the sign", done = { type = "manual" } },
  { text = "Skill up", done = { type = "skill", line = 165, level = 5 } },
  { text = "Go there", at = { map = 37, x = 10, y = 10, r = 2 }, done = { type = "arrive" } },
} }
check(GF.Guide.Validate(guide), "demo guide valid")

-- share code round trip
local code = GF.Share.Encode(guide)
check(code and code:sub(1, 5) == "!OG1!", "code prefix")
local back, err = GF.Share.Decode(code)
check(back and back.title == "Demo" and #back.steps == 5 and back.steps[2].done.count == 3, "round trip " .. tostring(err))
check(GF.Share.Decode("  " .. code:sub(1, 20) .. "\n" .. code:sub(21) .. " "), "whitespace ignored")
check(GF.Share.Decode("!GPF1!" .. code:sub(6)), "a code from the old name (!GPF1!) still reads")
check(not GF.Share.Decode(code:sub(1, #code - 6)), "truncated code rejected")

-- the video of a guide: one clean link, kept in the code after the guide
do
  local YT, REEL = "https://www.youtube.com/watch?v=dQw4w9WgX_-", "https://www.facebook.com/reel/1234567890123456"
  for from, to in pairs({
    [YT] = YT, [REEL] = REEL, ["https://youtu.be/dQw4w9WgX_-?si=abc&t=30"] = YT, ["http://m.youtube.com/watch?app=desktop&v=dQw4w9WgX_-&list=PL1"] = YT,
    ["youtube.com/watch?v=dQw4w9WgX_-#t=3"] = YT, [" HTTPS://WWW.YouTube.com/live/dQw4w9WgX_-?feature=share\n"] = YT,
    ["https://youtube.com/shorts/dQw4w9WgX_-?feature=share"] = "https://www.youtube.com/shorts/dQw4w9WgX_-",
    ["https://m.facebook.com/reel/1234567890123456/?mibextid=x"] = REEL, ["https://www.facebook.com/share/r/1AbCdEf9Gh/?mibextid=wwXIfr"] = "https://www.facebook.com/share/r/1AbCdEf9Gh/",
    ["facebook.com/share/r/1AbCdEf9Gh"] = "https://www.facebook.com/share/r/1AbCdEf9Gh/", ["https://fb.watch/aB3-_xyz/?x=1"] = "https://fb.watch/aB3-_xyz/" }) do
    check(GF.Guide.VideoUrl(from) == to, "video link " .. from .. " -> " .. tostring(GF.Guide.VideoUrl(from)))
  end
  for _, bad in ipairs({ "", "x", "javascript:alert(1)", "https://evil.com/watch?v=dQw4w9WgX_-", "https://youtube.com.evil.com/watch?v=dQw4w9WgX_-", "https://evil.com/https://youtu.be/dQw4w9WgX_-",
    "https://user@youtube.com/watch?v=dQw4w9WgX_-", "https://www.youtube.com/watch?v=short", "https://www.youtube.com/watch?v=dQw4w9WgX_-long", "https://www.youtube.com/@channel",
    "https://www.facebook.com/somebody", "https://www.facebook.com/reel/abc", "https://www.facebook.com/share/r/", "https://www.facebook.com/share/p/1AbCdEf9Gh/", "https://fb.watch/" }) do
    check(GF.Guide.VideoUrl(bad) == nil and not GF.Guide.ValidVideo(bad), "no video link: " .. bad)
  end
  check(not GF.Guide.ValidVideo(YT .. "\n") and not GF.Guide.ValidVideo("x" .. YT) and not GF.Guide.ValidVideo(5) and not GF.Guide.ValidVideo({}), "only the exact spelling is valid")

  -- the link is also in a step, so the code refers back from the extras into the guide
  local g = { v = 1, id = "vid", title = "Video", video = YT, steps = { { text = YT } } }
  local c = GF.Share.Encode(g)
  local b, e = GF.Share.Decode(c)
  check(b and b.video == YT and b.steps[1].text == YT, "a video comes back from the code: " .. tostring(e))
  check(g.video == YT, "encoding leaves the guide as it was")
  g.video = "https://evil.com/"; check(not GF.Share.Encode(g), "a guide with another link has no code")

  local ls, ld = LibStub("LibSerialize"), LibStub("LibDeflate")
  local function Read() return ls:Deserialize((ld:DecompressDeflate(ld:DecodeForPrint(c:sub(6))))) end
  local ok, first, second = Read()
  check(ok and first.video == nil and GF.Guide.Validate(first) and second.video == YT, "in the code the video is outside the guide: addons before 1.2 import it")
  local function Code(...) return "!OG1!" .. ld:EncodeForPrint(ld:CompressDeflate(ls:Serialize(...))) end
  first.steps[1].text = "x"
  for _, extra in ipairs({ { video = "https://evil.com/" }, { video = 5 }, { later = { 1 } }, "text", 7 }) do
    local got = GF.Share.Decode(Code(first, extra))
    check(got and got.video == nil and got.title == "Video", "an extra that is not known is left out")
  end
end
check(not GF.Share.Decode("hello"), "garbage rejected")
check(not GF.Share.Decode("!OG2!abc") and not GF.Share.Decode("!GPF2!abc"), "newer version rejected")
check(not GF.Share.Decode(nil), "nil rejected")

-- validator
local function bad(mut, why)
  local g = GF.Share.Decode(code); mut(g)
  check(not GF.Guide.Validate(g), "rejects " .. why)
end
bad(function(g) g.extra = 1 end, "unknown field")
bad(function(g) g.steps[1].fn = function() end end, "function field")
bad(function(g) g.steps[1].done.type = "os" end, "unknown done type")
bad(function(g) g.steps[1].at.x = 500 end, "coords out of range")
bad(function(g) g.steps = {} end, "no steps")
bad(function(g) g.id = "a b" end, "bad id")
bad(function(g) g.steps[1].text = string.rep("x", 1000) end, "long text")
bad(function(g) g.steps[2].done.npc = nil end, "kill without npc")
bad(function(g) g.steps[5].at = nil end, "arrive without position")
bad(function(g) g.steps[1].done.state = "x" end, "bad quest state")

check(Builtin("Northshire.lua"), "Northshire guide is valid")
check(Builtin("Chicken.lua"), "Chicken guide is valid")
GF.Library.builtin, GF.Library.order = {}, {}
-- macro buttons + friendly
do
  local V = GF.Guide.ValidMacro
  check(V("/chicken") and V("/targetexact Chicken\n/chicken") and V("/cheer"), "safe macros accepted")
  check(not V("/run print(1)") and not V("/script x") and not V("/logout") and not V("/cast Fireball") and not V("/use 1"), "unsafe commands rejected")
  check(not V("/chicken; /run x") and not V("/target [mod:ctrl] x") and not V("") and not V("/chicken\n/chicken\n/chicken\n/chicken\n/chicken"), "chaining / conditionals / too long rejected")
  local g = { v = 1, id = "m", title = "M", steps = { { text = "a", macro = "/chicken", btn = "/chicken", done = { type = "friendly", npc = 620 } } } }
  check(GF.Guide.Validate(g), "macro + friendly step valid")
  g.steps[1].macro = "/run x"; check(not GF.Guide.Validate(g), "step with an unsafe macro rejected")
  g.steps[1].macro = "/chicken"; g.steps[1].done = { type = "friendly" }; check(not GF.Guide.Validate(g), "friendly needs npc")
  g.steps[1].done = { type = "friendly", npc = 620 }
  GF.Library.Import(g); GF.Run.Start("m")
  local before = GF.Run.Env.friendlyNow
  GF.Run.Env.friendlyNow = function() return false end; GF.Run.Evaluate(); check(GF.Run.Index() == 1, "not friendly: waits")
  GF.Run.Env.friendlyNow = function() return true end; GF.Run.Evaluate(); check(GF.Run.Index() == 2, "friendly: step done")
  GF.Run.Env.friendlyNow = before; GF.Run.Stop(); GF.Library.Remove("m")
end
-- sections
do
  local g = { v = 1, id = "sec", title = "S", steps = { { text = "a" }, { text = "b", section = "Two" }, { text = "c" }, { text = "d", section = "Three" } } }
  check(GF.Guide.Validate(g), "sections valid")
  local list, of = GF.Guide.Sections(g)
  check(#list == 3 and list[1].name == "S" and list[1].to == 1 and list[2].name == "Two" and list[2].from == 2 and list[2].to == 3 and list[3].from == 4, "section ranges")
  check(of[3] == 2 and of[4] == 3, "step -> section map")
  g.steps[2].section = "x|y"; check(not GF.Guide.Validate(g), "bad section name rejected")
  local rt = GF.Share.Decode(GF.Share.Encode({ v = 1, id = "sec", title = "S", steps = { { text = "a", section = "One" } } }))
  check(rt and rt.steps[1].section == "One", "section survives share code")
end

-- library + runner with a fake game
local game = { logged = {}, done = {}, complete = {}, items = {}, skill = 1, map = 37, x = 0, y = 0 }
local E = GF.Run.Env
E.questLogged = function(id) return game.logged[id] or false end
E.questDone = function(id) return game.done[id] or false end
E.questComplete = function(id) return game.complete[id] or false end
E.items = function(id) return game.items[id] or 0 end
E.skill = function() return game.skill end
E.pos = function() return game.map, game.x, game.y end

check(GF.Library.Import(back), "import")
local list = GF.Library.List()
check(#list == 1 and list[1].imported and list[1].guide.id == "demo", "library lists the import")
check(GF.Run.Start("demo"), "start")
check(GF.Run.Index() == 1, "at step 1")
game.logged[783] = true; GF.Run.Evaluate()
check(GF.Run.Index() == 2, "quest accepted -> step 2, got " .. GF.Run.Index())
GF.Run.OnKill("Creature-0-1-0-0-6-0000000000"); GF.Run.OnKill("Creature-0-1-0-0-99-0000000000"); GF.Run.OnKill("Creature-0-1-0-0-6-0000000001")
check(GF.Run.Index() == 2 and GF.Run.Progress(2) == 2, "2/3 kills, other mobs ignored")
GF.Run.OnKill("Creature-0-1-0-0-6-0000000002")
check(GF.Run.Index() == 3, "3 kills -> manual step")
GF.Run.Evaluate(); check(GF.Run.Index() == 3, "manual step waits")
GF.Run.Next(); check(GF.Run.Index() == 4, "Next")
game.skill = 5; GF.Run.Evaluate(); check(GF.Run.Index() == 5, "skill reached -> step 5")
game.x, game.y = 10.5, 10.5; GF.Run.Evaluate(); check(GF.Run.Index() == 6 and GF.Char().run.finished, "arrived -> guide finished")
GF.Run.Prev(); check(GF.Run.Index() == 6 and GF.Run.View() == 5 and GF.Char().run.finished, "Prev only changes the view, the reached step stays")
-- going back only moves the view; Next walks the view forward and then on
GF.Run.Goto(2); GF.Run.Evaluate(); check(GF.Run.View() == 2 and GF.Run.Index() == 6, "back to a done step: view 2, reached step stays 6")
GF.Run.Next(); check(GF.Run.View() == 3 and GF.Run.Index() == 6, "Next walks the view")
GF.Run.Goto(6); check(GF.Run.View() == 6 and GF.Char().run.view == nil, "view back on the reached step")
GF.Run.RestartFrom(2); check(GF.Run.Index() == 2 and not GF.Char().run.finished and GF.Char().run.view == nil, "restart from step 2")
check(GF.Run.Progress(2) == 0, "progress of step 2 forgotten")
-- a restarted step does not finish at once from a state that is still true (skill 5 is still reached at step 4)
GF.Run.RestartFrom(4); check(GF.Run.Index() == 4 and GF.Run.Armed(), "restart at a step whose condition still holds: waits")
GF.Run.Evaluate(); check(GF.Run.Index() == 4, "and keeps waiting")
game.skill = 1; GF.Run.Evaluate(); check(GF.Run.Index() == 4 and not GF.Run.Armed(), "condition seen false: disarmed")
game.skill = 5; GF.Run.Evaluate(); check(GF.Run.Index() >= 5, "true again: step done")
GF.Run.Stop(); check(GF.Run.Guide() == nil, "stop")
check(GF.Library.Remove("demo") and #GF.Library.List() == 0, "remove")

-- multi-objective steps: goals
do
  local function mk()
    return { v = 1, id = "multi", title = "Multi", steps = {
      { text = "Together: {n:Kobold Vermin}, {n:Young Wolf}", at = { map = 1429, x = 48, y = 40 }, mob = { id = 6, name = "Kobold Vermin" }, goals = {
        { type = "kill", npc = 6, count = 2, name = "Kobold Vermin" },
        { type = "item", id = 750, count = 3, name = "Tough Wolf Meat" },
        { type = "kill", npc = 299, count = 1 },
        { type = "quest", id = 7, state = "complete" },
        { type = "talk", npc = 197, name = "Marshal McBride" },
      } },
      { text = "Kill 2 more kobolds", done = { type = "kill", npc = 6, count = 2 } },
      { text = "End", done = { type = "manual" } },
    } }
  end
  local g = mk()
  do local ok, err = GF.Guide.Validate(g); check(ok, "goals guide valid: " .. tostring(err)) end
  check(#GF.Guide.Goals(g.steps[1]) == 5 and #GF.Guide.Goals(g.steps[2]) == 1 and #GF.Guide.Goals({ text = "x" }) == 0, "Goals accessor")
  check(GF.Guide.Kind(g.steps[1]) == "kill", "kind of a goals step = its first goal")
  local function badg(mut, why) local x = mk(); mut(x.steps[1]); local ok = GF.Guide.Validate(x); check(not ok, "goals: rejects " .. why) end
  badg(function(s) s.goals = {} end, "empty goals")
  badg(function(s) for k = 6, 9 do s.goals[k] = { type = "kill", npc = k } end end, "9 goals")
  badg(function(s) s.goals[1].extra = 1 end, "unknown goal field")
  badg(function(s) s.goals[1].name = "a|b" end, "'|' in a goal name")
  badg(function(s) s.goals[1].name = 5 end, "goal name not a string")
  badg(function(s) s.goals[1].name = string.rep("x", 81) end, "long goal name")
  badg(function(s) s.goals[2].count = "3" end, "goal count not a number")
  badg(function(s) s.goals[1].type = "os" end, "unknown goal type")
  badg(function(s) s.goals[1] = { type = "manual" } end, "manual goal")
  badg(function(s) s.goals[1] = { type = "arrive" } end, "arrive goal")
  badg(function(s) s.goals[1].npc = nil end, "kill goal without npc")
  badg(function(s) s.goals[4].state = "x" end, "bad quest state in a goal")
  badg(function(s) s.goals.x = { type = "kill", npc = 1 } end, "goals not a list")
  badg(function(s) s.goals[7] = { type = "kill", npc = 1 } end, "goals with a hole")
  badg(function(s) s.goals = "kill" end, "goals not a table")
  badg(function(s) s.goals[1] = 5 end, "goal not a table")
  badg(function(s) s.done = { type = "manual" } end, "done and goals together")
  badg(function(s) s.goals[1].fn = function() end end, "function in a goal")
  do local x = mk(); x.steps[2].done.name = "x"; check(not GF.Guide.Validate(x), "name stays out of a single done") end
  do local x = mk(); x.steps[2].note = 5; local ok, r = pcall(GF.Guide.Validate, x); check(ok and not r, "non-string note rejected without an error") end
  for k = 6, 8 do g.steps[1].goals[k] = { type = "use", item = 100 + k } end
  check(GF.Guide.Validate(g), "8 goals allowed")
  g = mk()

  -- share code round trip
  local c2 = GF.Share.Encode(g)
  local b2, e2 = GF.Share.Decode(c2)
  check(b2 and #b2.steps[1].goals == 5 and b2.steps[1].goals[2].name == "Tough Wolf Meat" and b2.steps[1].goals[2].count == 3
    and b2.steps[1].goals[4].state == "complete" and b2.steps[2].done.count == 2, "goals survive the share code " .. tostring(e2))

  -- runner
  game.logged, game.done, game.complete, game.items = {}, {}, {}, {}
  check(GF.Library.Import(b2) and GF.Run.Start("multi"), "start multi")
  local R = GF.Run
  local function kill(npc, n) R.OnKill(("Creature-0-1-0-0-%d-%010d"):format(npc, n)) end
  local function st() local o = R.Goals(R.Guide().steps[1], 1); return o end
  local d, have, need = R.Check(R.Guide().steps[1], 1)
  check(not d and have == 0 and need == 5 and #st() == 5, "0 of 5 goals")
  kill(6, 1); kill(99, 2)
  check(st()[1].have == 1 and st()[1].need == 2 and st()[3].have == 0, "kill counted on its own goal only")
  kill(299, 3)
  check(st()[3].done and st()[1].have == 1 and R.Index() == 1, "other mob counted apart")
  kill(299, 4); check(st()[3].have == 1, "a finished kill goal stops counting")
  kill(6, 5); kill(6, 6)
  check(st()[1].done and st()[1].have == 2 and R.Index() == 1, "kill goal full, step waits for the others")
  game.items[750] = 2; R.Evaluate(); check(st()[2].have == 2 and not st()[2].done, "item goal 2/3")
  game.items[750] = 3; game.complete[7] = true; R.Evaluate()
  d, have, need = R.Check(R.Guide().steps[1], 1)
  check(R.Index() == 1 and have == 4 and need == 5 and not st()[5].done, "4 of 5 goals: still on the step")
  R.OnNpc("Creature-0-1-0-0-198-0000000001"); check(R.Index() == 1, "wrong npc is not the talk goal")
  -- progress is in the character's saved table
  local saved = GF.Char().run
  check(saved.gprog and saved.gprog[1][1] == 2 and saved.gprog[1][3] == 1 and (saved.prog[1] or 0) == 0, "per-goal kills saved per character")
  R.OnNpc("Creature-0-1-0-0-197-0000000001")
  check(R.Index() == 2 and saved.gseen[1][5], "all goals done -> next step")
  kill(6, 7); check(R.Progress(2) == 1 and saved.prog[2] == 1, "single done keeps its own counter")
  R.OnDead("Creature-0-1-0-0-6-00000000AA"); R.OnDead("Creature-0-1-0-0-6-00000000AA")
  check(R.Index() == 3, "corpse counted once, then step done")
  -- going back: a goals step keeps what it counted; a restart forgets it
  R.Goto(1); check(st()[1].have == 2, "goal counters kept")
  R.Restart(); check(R.Index() == 1 and st()[1].have == 0 and not st()[5].done and GF.Char().run.gprog == nil, "restart clears goal progress")
  R.Stop(); check(GF.Char().run.gprog == nil and GF.Char().run.gseen == nil, "stop clears goal progress")
  GF.Library.Remove("multi")
end

-- direction maths: world x runs north, y runs west; the angle turns an up-pointing arrow counter-clockwise
do
  local R = GF.Run
  local function near(a, b) local d = (a - b) % (2 * math.pi); return d < 1e-6 or d > 2 * math.pi - 1e-6 end
  check(near(R.Bearing(0, 0, 100, 0, 0), 0), "north of a player facing north: straight up")
  check(near(R.Bearing(0, 0, 0, 100, 0), math.pi / 2), "west, facing north: left")
  check(near(R.Bearing(0, 0, 0, -100, 0), -math.pi / 2), "east, facing north: right")
  check(near(R.Bearing(0, 0, -100, 0, 0), math.pi), "south, facing north: down")
  check(near(R.Bearing(0, 0, 0, 100, math.pi / 2), 0), "west, facing west: straight up")
  check(near(R.Bearing(0, 0, 100, 0, math.pi / 2), -math.pi / 2), "north, facing west: right")
  check(R.Yards(0, 0, 30, 40) == 50, "yards")
  -- Env.yards / bearing from a faked world: other continent = unknown
  E.me = function() return 0, 0, 0 end
  E.facing = function() return 0 end
  E.spot = function(at) return at.wx, at.wy, at.c end
  check(E.yards({ wx = 30, wy = 40, c = 0 }) == 50 and near(E.bearing({ wx = 0, wy = 10, c = 0 }), math.pi / 2), "yards + bearing on the same continent")
  check(E.yards({ wx = 30, wy = 40, c = 1 }) == nil and E.bearing({ wx = 30, wy = 40, c = 1 }) == nil, "another continent: unknown")
  game.map, game.x, game.y = 37, 10, 10
  check(R.Arrived({ at = { map = 37, x = 10.5, y = 10, r = 1 } }) and not R.Arrived({ at = { map = 37, x = 20, y = 10, r = 1 } }) and not R.Arrived({ at = { map = 38, x = 10, y = 10 } }) and not R.Arrived({}), "arrived")
end

-- highlight: which npc ids a step wants marked
do
  local W = GF.Highlight.Wanted
  local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
  check(count(W(nil)) == 0 and count(W({ text = "x" }, {})) == 0, "no step / no targets: nothing")
  local s = { text = "x", npc = { id = 197 }, mob = { id = 6 }, goals = {
    { type = "kill", npc = 6, count = 2 }, { type = "kill", npc = 299 }, { type = "talk", npc = 240 }, { type = "item", id = 750 } } }
  local function states(d1, d2, d3) return { { goal = s.goals[1], done = d1 }, { goal = s.goals[2], done = d2 }, { goal = s.goals[3], done = d3 }, { goal = s.goals[4], done = false } } end
  local w = W(s, states(false, false, false))
  check(w[197] == "talk" and w[6] == "kill" and w[299] == "kill" and w[240] == "talk" and count(w) == 4, "npc, mob and the npcs of open goals")
  w = W(s, states(true, false, true))
  check(w[6] == nil and w[240] == nil and w[299] == "kill" and w[197] == "talk", "a finished goal takes its npc off the list")
  local one = { text = "x", mob = { id = 6, name = "Kobold" }, done = { type = "kill", npc = 6, count = 3 } }
  check(W(one, { { goal = one.done, done = false } })[6] == "kill", "single done kill")
  local two = { text = "x", goals = { { type = "kill", npc = 6, count = 1 }, { type = "kill", npc = 6, count = 5 } } }
  check(W(two, { { goal = two.goals[1], done = true }, { goal = two.goals[2], done = false } })[6] == "kill", "two goals on one npc: wanted while one is open")
  check(W(two, { { goal = two.goals[2], done = false }, { goal = two.goals[1], done = true } })[6] == "kill", "... in either order")
end

-- `act`: the guide's own words for what to do with a target (shown over its nameplate)
do
  local function mk()
    return { v = 1, id = "act", title = "Act", steps = {
      { text = "Buy {i:Special Chicken Feed} from {n:Farmer Saldean}", npc = { id = 233, name = "Farmer Saldean", act = "Buy {i:Special Chicken Feed}" },
        mob = { id = 6, act = "Pull one" }, object = { id = 1, act = "Open it" }, item = { id = 11109, act = "Keep it" }, done = { type = "item", id = 11109, count = 1 } },
      { text = "Kobolds", goals = { { type = "kill", npc = 6, count = 10, act = "Kill for the quest" }, { type = "quest", id = 7, state = "turnin", act = "Hand in" } } },
    } }
  end
  do local ok, err = GF.Guide.Validate(mk()); check(ok, "act on npc / mob / object / item targets and on goals: " .. tostring(err)) end
  local function bada(mut, why) local x = mk(); mut(x.steps); check(not GF.Guide.Validate(x), "act: rejects " .. why) end
  bada(function(s) s[1].npc.act = 5 end, "a number")
  bada(function(s) s[1].npc.act = "" end, "an empty string")
  bada(function(s) s[1].npc.act = string.rep("x", 61) end, "61 chars")
  bada(function(s) s[1].mob.act = "a|cffff0000b" end, "'|' on a target")
  bada(function(s) s[1].object.act = {} end, "a table")
  bada(function(s) s[1].item.act = function() end end, "a function")
  bada(function(s) s[2].goals[1].act = "a|b" end, "'|' on a goal")
  bada(function(s) s[2].goals[1].act = string.rep("x", 61) end, "61 chars on a goal")
  bada(function(s) s[2].goals[2].act = true end, "a boolean on a goal")
  bada(function(s) s[1].done.act = "x" end, "act on a single done")
  bada(function(s) s[1].act = "x" end, "act on the step itself")
  bada(function(s) s[1].npc.action = "x" end, "another unknown target field")
  do local x = mk(); x.steps[1].npc.act = string.rep("x", 60); check(GF.Guide.Validate(x), "60 chars allowed") end
  local rt, e = GF.Share.Decode(GF.Share.Encode(mk()))
  check(rt and rt.steps[1].npc.act == "Buy {i:Special Chicken Feed}" and rt.steps[2].goals[1].act == "Kill for the quest", "act survives the share code " .. tostring(e))
  check(GF.Share.Decode(code) and GF.Guide.Validate(guide), "a guide without act is unchanged")
end

-- highlight: the words over each unit (H.Acts), from the step or from `act`
do
  local H = GF.Highlight
  local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
  local function st(s, ...) -- states: have numbers per goal (need from count), true = done
    local out, v = {}, { ... }
    for k, d in ipairs(GF.Guide.Goals(s)) do
      local need = d.count or 1
      local have = v[k] == true and need or v[k] or 0
      out[k] = { goal = d, k = s.goals and k or nil, done = have >= need, have = have, need = need }
    end
    return out
  end
  local function one(s, id, ...) local a = H.Acts(s, st(s, ...)); return a[id], a end
  local function txt(a, k) return a and a.lines[k or 1] and a.lines[k or 1].text end

  -- quests: the name from the step text, the goal's name, the client, or none
  local s = { text = "Accept {q:CLUCK!} from the friendly {n:Chicken}", npc = { id = 620 }, done = { type = "quest", id = 3861, state = "accept" } }
  local a = one(s, 620)
  check(a and a.kind == "accept" and #a.lines == 1 and txt(a) == "Accept {q:CLUCK!}" and a.lines[1].need == nil, "accept: quest name from the step text")
  s = { text = "Turn in {q:A Threat Within} to {n:Marshal McBride}", npc = { id = 197 }, done = { type = "quest", id = 783, state = "turnin" } }
  a = one(s, 197); check(a.kind == "turnin" and txt(a) == "Turn in {q:A Threat Within}", "turn in")
  s = { text = "Finish it", npc = { id = 197 }, done = { type = "quest", id = 783, state = "complete" } }
  a = one(s, 197); check(a.kind == "turnin" and txt(a) == "Complete the quest", "no name anywhere")
  a = H.Acts(s, st(s), { quest = function(id) return id == 783 and "A {Threat}| Within" end })[197]
  check(txt(a) == "Complete {q:A Threat Within}", "name from the client, cleaned")
  a = H.Acts(s, st(s), { quest = function() error("x") end })[197]; check(txt(a) == "Complete the quest", "a failing look-up is no name")

  -- two turn-ins at one npc: one label, two lines; a finished one drops out
  s = { text = "Turn in {q:Kobold Camp Cleanup} and {q:Investigate Echo Ridge}", npc = { id = 197 },
    goals = { { type = "quest", id = 7, state = "turnin", name = "Kobold Camp Cleanup" }, { type = "quest", id = 15, state = "turnin", name = "Investigate Echo Ridge" } } }
  local all
  a, all = one(s, 197)
  check(count(all) == 1 and #a.lines == 2 and txt(a, 1) == "Turn in {q:Kobold Camp Cleanup}" and txt(a, 2) == "Turn in {q:Investigate Echo Ridge}", "two goals for one npc: stacked lines")
  a = one(s, 197, true); check(#a.lines == 1 and txt(a) == "Turn in {q:Investigate Echo Ridge}", "a finished goal gives no line")
  s.goals[1].name, s.goals[2].name = nil, nil
  a = one(s, 197); check(txt(a, 1) == "Turn in the quest", "two quests in the text: no guess")

  -- kills: live counter, one label per npc
  s = { text = "Kill {n:Kobold Vermin} and {n:Kobold Worker}", goals = { { type = "kill", npc = 6, count = 10, name = "Kobold Vermin" }, { type = "kill", npc = 257, count = 10 } } }
  a, all = one(s, 6, 3, 0)
  check(count(all) == 2 and a.kind == "fight" and txt(a) == "Kill" and a.lines[1].have == 3 and a.lines[1].need == 10 and all[257].lines[1].have == 0, "kill 3/10 on its own mob")
  check(H.LineText(a.lines[1]) == "Kill |cffffffff3/10|r", "the counter is drawn behind the words")
  a, all = one(s, 6, true, 4); check(a == nil and all[257].lines[1].have == 4, "a finished kill goal: no label on that mob")
  s = { text = "x", mob = { id = 6 }, done = { type = "kill", npc = 6 } }
  a = one(s, 6); check(txt(a) == "Kill" and a.lines[1].need == nil, "one kill: no counter")
  s = { text = "x", goals = { { type = "kill", npc = 6, count = 2 }, { type = "kill", npc = 6, count = 5, act = "Kill for {q:Echo Ridge}" } } }
  a = one(s, 6, 1, 2)
  check(#a.lines == 2 and txt(a, 1) == "Kill" and a.lines[1].need == 2 and txt(a, 2) == "Kill for {q:Echo Ridge}" and a.lines[2].have == 2 and a.lines[2].need == 5, "two kill goals on one npc, one with its own act")

  -- items, talk, use, skill
  s = { text = "Buy {i:Special Chicken Feed} from {n:Farmer Saldean}", npc = { id = 233 }, done = { type = "item", id = 11109, count = 1 } }
  a = one(s, 233); check(a.kind == "buy" and txt(a) == "Get {i:Special Chicken Feed}" and a.lines[1].need == nil, "item at an npc: Get, name from the text")
  s.npc.act = "Buy {i:Special Chicken Feed}"
  a = one(s, 233); check(a.kind == "buy" and #a.lines == 1 and txt(a) == "Buy {i:Special Chicken Feed}", "the target's act wins, the icon stays the step's")
  s = { text = "Wolves", mob = { id = 299 }, item = { id = 750, name = "Tough Wolf Meat" }, done = { type = "item", id = 750, count = 8 } }
  a = one(s, 299, 5); check(txt(a) == "Loot {i:Tough Wolf Meat}" and a.lines[1].have == 5 and a.lines[1].need == 8 and a.kind == "loot", "item on a mob: Loot 5/8, name from the item target")
  s.mob.act = "Skin them"
  a = one(s, 299, 5); check(txt(a) == "Skin them" and a.lines[1].have == 5 and a.lines[1].need == 8, "a target's act keeps the one counter")
  s = { text = "Talk to {n:Grelin}", npc = { id = 786 }, done = { type = "talk", npc = 786 } }
  a = one(s, 786); check(a.kind == "talk" and txt(a) == "Talk", "talk")
  s = { text = "Use it", npc = { id = 786 }, item = { id = 5, name = "Old Horn" }, done = { type = "use", item = 5 } }
  a = one(s, 786); check(a.kind == "use" and txt(a) == "Use {i:Old Horn}", "use")
  s = { text = "Train", npc = { id = 786 }, done = { type = "skill", line = 165, level = 50 } }
  a = H.Acts(s, st(s), { skill = function(l) return l == 165 and "Leatherworking" end })[786]
  check(a.kind == "skill" and txt(a) == "Train {q:Leatherworking} to 50" and a.lines[1].need == nil, "skill")

  -- steps the player ticks off: the act, a short text, or one word
  s = { text = "Target a {n:Chicken} and type {q:/chicken} again and again until it turns friendly", mob = { id = 620, act = "{q:/chicken} until friendly" }, done = { type = "manual" } }
  a = one(s, 620); check(a.kind == "emote" and txt(a) == "{q:/chicken} until friendly", "manual step on a mob with an act: no skull")
  s.mob.act = nil
  a = one(s, 620); check(a.kind == "emote" and txt(a) == "Emote", "a mob of a step to tick off: a word for the step's icon")
  s.text = "Something about {n:Chickens} that is long enough not to fit on a label"
  a = one(s, 620); check(a.kind == "fight" and txt(a) == "Kill", "a mob without anything else: Kill")
  s.icon = "target"; a = one(s, 620); check(a.kind == "target" and txt(a) == "Target", "the step's own icon names the word")
  s = { text = "Wave at {n:Grelin}", npc = { id = 786 } }
  a = one(s, 786); check(txt(a) == "Wave at {n:Grelin}", "no goals, short text: the text itself")
  s = { text = "Stand near {n:Grelin} " .. string.rep("and again ", 5), npc = { id = 786 } }
  a = one(s, 786); check(txt(a) == "Talk" and a.kind == "talk", "long text: one word")

  -- mixed: npc + mob + goals; objectives without an npc go to the step's npc
  s = { text = "x", npc = { id = 197 }, mob = { id = 6 }, goals = {
    { type = "kill", npc = 6, count = 2 }, { type = "talk", npc = 240, act = "Ask about the mine" }, { type = "item", id = 750, count = 3, name = "Meat" }, { type = "quest", id = 7, state = "accept", name = "Cleanup" } } }
  a, all = one(s, 197, 0, 0, 1, 0)
  check(count(all) == 3 and #a.lines == 2 and txt(a, 1) == "Get {i:Meat}" and a.lines[1].have == 1 and txt(a, 2) == "Accept {q:Cleanup}" and a.kind == "item", "unbound goals on the npc")
  check(txt(all[240]) == "Ask about the mine" and all[240].kind == "talk" and txt(all[6]) == "Kill" and #all[6].lines == 1, "bound goals on their own npcs, a goal's act on its line")
  s.npc.act = "Report in"
  a = one(s, 197, 0, 0, 1, 0); check(#a.lines == 1 and txt(a) == "Report in" and a.lines[1].have == 1 and a.lines[1].need == 3, "target act replaces both lines")
  -- more lines than fit
  s = { text = "x", npc = { id = 1 }, goals = {} }
  for k = 1, 5 do s.goals[k] = { type = "quest", id = k, state = "accept", name = "Q" .. k } end
  a = one(s, 1)
  local shown = H.Shown(a)
  check(#a.lines == 5 and #shown == 3 and shown[1] == "Accept |cffffd100Q1|r" and shown[3]:find("+3 more", 1, true), "five lines: two and '+3 more'")
  check(count(H.Acts(nil)) == 0 and count(H.Acts({ text = "x" }, {})) == 0, "no step / no targets: nothing")
  -- the built-in guides: every step with a unit gives lines without an error
  dofile("OpenGuide/Games/Forever/Guides/Northshire.lua"); dofile("OpenGuide/Games/Forever/Guides/Chicken.lua")
  local want = {
    ["westfall-chicken-pet"] = { "Buy {i:Special Chicken Feed}", "{q:/chicken} until friendly", "Accept {q:CLUCK!}", "{q:/cheer} at it", "Turn in {q:CLUCK!}" },
    ["northshire-kobold-camp"] = { "Accept {q:A Threat Within}", "Turn in {q:A Threat Within}", "Accept {q:Kobold Camp Cleanup}", "Kill", "Turn in {q:Kobold Camp Cleanup}", "Kill", "Turn in {q:Investigate Echo Ridge}" },
  }
  for id, list in pairs(want) do
    local g = GF.Library.Get(id)
    for i, text in ipairs(list) do
      local step = g.steps[i]
      local _, acts = one(step, 0)
      local first; for _, v in pairs(acts) do first = first or v end
      check(first and first.lines[1].text == text, id .. " step " .. i .. ": " .. tostring(first and first.lines[1].text))
    end
  end
  GF.Library.builtin, GF.Library.order = {}, {}
end

-- step icons: the optional `icon` field and what Guide.Icon picks without it
do
  local G = GF.Guide
  local function mk(icon) return { v = 1, id = "ico", title = "I", steps = { { text = "Type {q:/cheer} at the chicken", icon = icon, done = { type = "manual" } } } } end
  for _, name in ipairs(G.ICON_NAMES) do check(G.Validate(mk(name)), "icon " .. name .. " allowed") end
  check(#G.ICON_NAMES == 17, "seventeen icon names")
  for _, v in ipairs({ "checkbox", "", "Emote", "accept", "step", "Interface\\Icons\\x", 5, true, {} }) do check(not G.Validate(mk(v)), "icon " .. tostring(v) .. " rejected") end
  local rt = GF.Share.Decode(GF.Share.Encode(mk("emote")))
  check(rt and rt.steps[1].icon == "emote" and G.Validate(rt), "icon survives the share code")
  local function ic(text, done, extra) local s = extra or {}; s.text = text; s.done = done; local n, chosen = G.Icon(s); return n, chosen end
  local n, chosen = G.Icon(mk("wait").steps[1]); check(n == "wait" and chosen == true, "the guide's icon wins")
  n, chosen = ic("Type {q:/cheer} at the chicken", { type = "manual" }); check(n == "emote" and chosen == false, "/cheer -> emote")
  check(ic("Target a {n:Chicken} near the farm and type {q:/chicken} again and again", { type = "manual" }) == "emote", "an emote command beats 'target'")
  check(ic("Target the {n:Chicken}", { type = "manual" }) == "target", "target")
  check(ic("Buy a {i:Pickaxe} from the smith", { type = "manual" }) == "buy", "buy")
  check(ic("Loot the chest", { type = "manual" }) == "loot" and ic("Pick up the egg") == "loot", "loot")
  check(ic("Use the hearthstone", { type = "manual" }) == "use", "use")
  check(ic("Speak with the innkeeper", { type = "manual" }) == "talk", "talk")
  check(ic("Walk up the hill", { type = "manual" }) == "go" and ic("Go to {n:Kharanos}", nil, { at = { map = 1, x = 1, y = 1 } }) == "go", "go")
  check(ic("Read the sign", { type = "manual" }) == "read" and ic("Wait for the boat") == "wait" and ic("Cook the meat") == "craft", "read, wait, craft")
  check(ic("Because: the target", { type = "manual" }) == "target" and ic("Retarget fused", { type = "manual" }) == "note", "whole words only")
  check(ic("This is a guide.", { type = "manual" }) == "note" and ic("Hello") == "note", "nothing known: a note, never a box")
  check(ic("x", { type = "quest", id = 1, state = "accept" }) == "accept" and ic("x", { type = "quest", id = 1, state = "turnin" }) == "turnin"
    and ic("x", { type = "quest", id = 1, state = "complete" }) == "turnin", "quest steps keep ! and ?")
  check(ic("x", { type = "kill", npc = 6 }) == "fight" and ic("x", { type = "talk", npc = 6 }) == "talk" and ic("x", { type = "skill", line = 1, level = 2 }) == "skill", "kill, talk, skill")
  check(ic("Buy {i:Feed}", { type = "item", id = 1 }) == "buy" and ic("Get {i:Feed}", { type = "item", id = 1 }) == "item"
    and ic("Wolves", { type = "item", id = 1 }, { mob = { id = 2 } }) == "loot" and ic("x", { type = "use", item = 1 }) == "use", "item steps: buy / have / loot / use")
  check(ic("x", { type = "arrive" }, { at = { map = 1, x = 1, y = 1 } }) == "go", "arrive")
  check(G.Icon({ text = "Kill and loot", goals = { { type = "kill", npc = 6 }, { type = "item", id = 1 } } }) == "fight", "goals: the first goal")
  -- every step of the built-in guides has a picture
  for _, file in ipairs({ "Demo.lua", "Northshire.lua", "Chicken.lua" }) do dofile("OpenGuide/Games/Forever/Guides/" .. file) end
  local seen = {}
  for _, id in ipairs(GF.Library.order) do
    for i, s in ipairs(GF.Library.Get(id).steps) do
      local name = G.Icon(s); seen[name] = true
      check(G.ICONS[name] or name == "accept" or name == "turnin" or name == "step", id .. " step " .. i .. " icon " .. tostring(name))
    end
  end
  local chicken = {}
  for i, s in ipairs(GF.Library.Get("westfall-chicken-pet").steps) do chicken[i] = G.Icon(s) end
  check(table.concat(chicken, " ") == "buy emote accept emote turnin loot use", "chicken guide icons: " .. table.concat(chicken, " "))
  GF.Library.builtin, GF.Library.order = {}, {}
end


-- the self-finishing types added 2026-12-19: emote, target, loot, buy, equip, learn, cast, aura, level, area, flight, home, objective, interact
do
  local G, R = GF.Guide, GF.Run
  local function one(done, extra) local s = extra or {}; s.text = s.text or "x"; s.done = done; return { v = 1, id = "auto", title = "Auto", steps = { s, { text = "end", done = { type = "manual" } } } } end
  local good = {
    { type = "emote", emote = "CHEER" }, { type = "emote", emote = "cheer", npc = 620 }, { type = "target", npc = 620 },
    { type = "loot", id = 2589 }, { type = "loot", id = 2589, count = 6 }, { type = "buy", id = 11109, count = 2 }, { type = "equip", item = 25 },
    { type = "learn", spell = 2550 }, { type = "cast", spell = 8690 }, { type = "cast", spell = 2538, count = 5 }, { type = "aura", spell = 1126 },
    { type = "level", level = 10 }, { type = "area", map = 1436 }, { type = "area", zone = 108 }, { type = "area", map = 1436, zone = 108 },
    { type = "flight" }, { type = "flight", node = 4 }, { type = "home" }, { type = "home", zone = 108 },
    { type = "objective", quest = 7 }, { type = "objective", quest = 7, index = 1 }, { type = "objective", quest = 7, index = 1, npc = 6 }, { type = "interact", object = 161513 },
  }
  for _, d in ipairs(good) do
    local g = one(d)
    local ok, err = G.Validate(g); check(ok, "valid " .. d.type .. ": " .. tostring(err))
    local rt = GF.Share.Decode(GF.Share.Encode(g))
    local same = rt ~= nil
    if rt then for k, v in pairs(d) do same = same and rt.steps[1].done[k] == v end; for k in pairs(rt.steps[1].done) do same = same and d[k] ~= nil end end
    check(same, d.type .. " survives the share code")
    local x = { text = "x", goals = { d, { type = "kill", npc = 6, name = "K" } } }
    check(G.ValidateStep(x, 1), d.type .. " as a goal")
    local n = G.Icon(g.steps[1]); check(G.ICONS[n], d.type .. " has a picture: " .. tostring(n))
  end
  local bad = {
    { { type = "emote" }, "emote without a token" }, { { type = "emote", emote = 21 }, "emote token a number" }, { { type = "emote", emote = "" }, "empty token" },
    { { type = "emote", emote = "CHEER; /run x" }, "token with other characters" }, { { type = "emote", emote = "a|b" }, "token with '|'" },
    { { type = "emote", emote = string.rep("A", 25) }, "long token" }, { { type = "emote", emote = "CHEER", npc = "620" }, "emote npc a string" },
    { { type = "emote", emote = "CHEER", text = "You cheer" }, "unknown emote field" }, { { type = "emote", emote = function() end }, "token a function" },
    { { type = "target" }, "target without npc" }, { { type = "loot" }, "loot without id" }, { { type = "loot", id = "2589" }, "loot id a string" },
    { { type = "buy", count = 2 }, "buy without id" }, { { type = "buy", id = 1, npc = 233 }, "buy with npc" }, { { type = "equip" }, "equip without item" },
    { { type = "equip", id = 25 }, "equip with id" }, { { type = "learn" }, "learn without spell" }, { { type = "learn", spell = "Cooking" }, "learn by name" },
    { { type = "cast" }, "cast without spell" }, { { type = "cast", spell = 1, count = "2" }, "cast count a string" }, { { type = "aura" }, "aura without spell" },
    { { type = "level" }, "level without level" }, { { type = "level", level = {} }, "level a table" }, { { type = "area" }, "area without map or zone" },
    { { type = "area", zone = "Sentinel Hill" }, "area by name" }, { { type = "area", map = 1, name = "x" }, "name on a single done" }, { { type = "flight", node = "Sentinel Hill" }, "flight node a string" },
    { { type = "home", zone = true }, "home zone a boolean" }, { { type = "objective" }, "objective without quest" }, { { type = "objective", quest = 7, index = "1" }, "objective index a string" }, { { type = "objective", quest = 7, npc = "Kobold" }, "objective npc a name" },
    { { type = "interact" }, "interact without object" }, { { type = "interact", object = 1, fn = function() end }, "function in interact" }, { { type = "interact", object = 0 / 0 }, "NaN id" },
  }
  for _, b in ipairs(bad) do
    local ok, r = pcall(G.Validate, one(b[1])); check(ok and not r, "rejects " .. b[2])
  end
  check(G.Icon(one({ type = "emote", emote = "CHEER" }).steps[1]) == "emote" and G.Icon(one({ type = "target", npc = 1 }).steps[1]) == "target"
    and G.Icon(one({ type = "buy", id = 1 }).steps[1]) == "buy" and G.Icon(one({ type = "loot", id = 1 }).steps[1]) == "loot"
    and G.Icon(one({ type = "equip", item = 1 }).steps[1]) == "equip" and G.Icon(one({ type = "aura", spell = 1 }).steps[1]) == "buff" and G.Icon(one({ type = "learn", spell = 1 }).steps[1]) == "skill"
    and G.Icon(one({ type = "area", map = 1 }).steps[1]) == "go" and G.Icon(one({ type = "flight" }).steps[1]) == "go"
    and G.Icon(one({ type = "objective", quest = 1 }).steps[1]) == "fight" and G.Icon(one({ type = "objective", quest = 1 }, { text = "Loot the crates" }).steps[1]) == "loot"
    and G.Icon(one({ type = "interact", object = 1 }, { text = "Read the plaque" }).steps[1]) == "read" and G.Icon(one({ type = "interact", object = 1 }).steps[1]) == "open", "pictures of the new types")
  check(G.Kind(one({ type = "loot", id = 1 }).steps[1]) == "item" and G.Kind(one({ type = "emote", emote = "X" }).steps[1]) == "emote", "kinds")

  -- the fake game
  local w = { target = nil, level = 5, known = {}, equipped = {}, auras = {}, taxi = false, shop = false, maps = {}, zones = {}, areas = { [108] = "Sentinel Hill", [40] = "Westfall" }, home = "Goldshire", obj = {} }
  E.unitNpc = function(u) return u == "target" and w.target or nil end
  E.level = function() return w.level end
  E.knows = function(id) return w.known[id] or false end
  E.equipped = function(id) return w.equipped[id] or false end
  E.aura = function(id) return w.auras[id] or false end
  E.onTaxi = function() return w.taxi end
  E.merchant = function() return w.shop end
  E.maps = function() return w.maps end
  E.zoneNames = function() return w.zones end
  E.areaName = function(id) return w.areas[id] end
  E.homeIs = function(id) return w.areas[id] ~= nil and w.areas[id] == w.home end
  E.objective = function(q, idx) local o = w.obj[q]; if not o then return end; if idx then o = { o[idx] } end
    local h, nn, fin = 0, 0, true; for _, v in ipairs(o) do h, nn, fin = h + v[1], nn + v[2], fin and v[1] >= v[2] end; if nn == 0 then return end; return h, nn, fin end
  game.logged, game.done, game.complete, game.items = {}, {}, {}, {}
  local function start(done, extra) GF.Library.Import(one(done, extra)); R.Stop(); R.Forget("auto"); R.Start("auto"); return R.Guide().steps[1] end
  local function at(i) return R.Index() == i end
  local function chk() return R.Check(R.Guide().steps[1], 1) end

  -- emote
  start({ type = "emote", emote = "CHEER", npc = 620 })
  check(at(1) and not chk(), "emote: waits")
  R.OnEmote("WAVE", 620); check(at(1), "another emote at the chicken: no")
  R.OnEmote("CHEER", nil); check(at(1), "the cheer with no target: no")
  R.OnEmote("CHEER", 233); check(at(1), "the cheer at another npc: no")
  R.OnEmote(nil, 620); R.OnEmote(5, 620); check(at(1), "no token: no")
  R.OnEmote("cheer", 620); check(at(2) and GF.Char().run.seen[1], "the cheer at the chicken: done, kept per character")
  start({ type = "emote", emote = "wave" }); R.OnEmote("WAVE", nil); check(at(2), "an emote without npc: any target, any case")
  start({ type = "emote", emote = "WAVE" }); R.OnEmote("WAVE", 620); check(at(2), "... also when something is targeted")

  -- target (a state: seen once is enough)
  start({ type = "target", npc = 620 })
  w.target = 233; R.Evaluate(); check(at(1), "target: another npc")
  w.target = 620; R.Evaluate(); check(at(2), "target: the npc")
  w.target = nil

  -- loot / buy: what the bags gain while the step is current
  game.items[2589] = 4
  start({ type = "loot", id = 2589, count = 3 })
  local d, have, need = chk(); check(at(1) and have == 0 and need == 3, "loot: what was in the bags before does not count")
  game.items[2589] = 6; R.OnBags(); R.Evaluate(); d, have = chk(); check(at(1) and have == 2, "loot 2/3")
  game.items[2589] = 1; R.OnBags(); d, have = chk(); check(have == 2, "using some up takes nothing back")
  w.shop = true; game.items[2589] = 5; R.OnBags(); R.Evaluate(); d, have = chk(); check(at(1) and have == 2, "bought at a vendor: not loot")
  w.shop = false; game.items[2589] = 6; R.OnBags(); R.Evaluate(); check(at(2) and GF.Char().run.prog[1] == 3, "loot 3/3: done, counter saved per character")
  game.items[11109] = 1
  start({ type = "buy", id = 11109, count = 2 })
  game.items[11109] = 2; R.OnBags(); R.Evaluate(); d, have = chk(); check(at(1) and have == 0, "buy: an item gained away from a vendor does not count")
  w.shop = true; game.items[11109] = 5; R.OnBags(); R.Evaluate(); check(at(2), "buy: gained with the vendor window open")
  w.shop = false
  -- the baseline moves with the step: a loot step reached later starts from the bags of that moment
  GF.Library.Import({ v = 1, id = "auto", title = "A", steps = { { text = "a", done = { type = "manual" } }, { text = "b", done = { type = "loot", id = 7 } }, { text = "c" } } })
  R.Stop(); R.Forget("auto"); R.Start("auto"); game.items[7] = 3; R.OnBags(); R.Next()
  check(at(2) and GF.Char().run.base and GF.Char().run.base.step == 2 and GF.Char().run.base.n[1] == 3, "baseline taken when the step becomes current")
  game.items[7] = 4; R.OnBags(); R.Evaluate(); check(at(3), "one more after that: done")
  R.RestartFrom(2); check(at(2) and R.Progress(2) == 0 and GF.Char().run.base.n[1] == 4, "restart: counter forgotten, new baseline")
  R.Stop(); check(GF.Char().run.base == nil, "stop clears the baseline")
  -- loot goals count apart
  GF.Library.Import({ v = 1, id = "auto", title = "A", steps = { { text = "a", goals = { { type = "loot", id = 7, count = 2 }, { type = "buy", id = 8 }, { type = "cast", spell = 5, count = 2 } } }, { text = "c" } } })
  game.items[7] = 5; game.items[8] = 0
  R.Stop(); R.Forget("auto"); R.Start("auto")
  R.OnBags(); game.items[7] = 6; R.OnBags(); R.OnCast(5); R.OnCast(6)
  local gs = R.Goals(R.Guide().steps[1], 1)
  check(gs[1].have == 1 and gs[1].need == 2 and gs[2].have == 0 and gs[3].have == 1 and GF.Char().run.gprog[1][1] == 1, "goals: loot, buy and cast counted apart")
  game.items[7] = 7; R.OnBags(); w.shop = true; game.items[8] = 1; R.OnBags(); w.shop = false; R.OnCast(5); R.Evaluate()
  check(at(2), "all three goals: done")

  -- cast
  start({ type = "cast", spell = 8690 }); R.OnCast(1); check(at(1), "cast: another spell"); R.OnCast(8690); check(at(2), "cast: the spell")
  start({ type = "cast", spell = 2538, count = 3 }); R.OnCast(2538); R.OnCast(2538); d, have, need = chk(); check(at(1) and have == 2 and need == 3, "cast 2/3")
  R.OnCast(2538); check(at(2), "cast 3/3")

  -- level, learn, equip, aura
  start({ type = "level", level = 6 }); d, have, need = chk(); check(at(1) and have == 5 and need == 6, "level 5/6")
  w.level = 7; R.Evaluate(); check(at(2), "level reached")
  start({ type = "learn", spell = 2550 }); check(at(1), "learn: not known"); R.OnLearn(2551); check(at(1), "another spell learned")
  R.OnLearn(2550); check(at(2), "learned (the client's event)")
  w.known[2550] = true; start({ type = "learn", spell = 2550 }); check(at(2), "already known: done at once")
  start({ type = "equip", item = 25 }); check(at(1), "equip: not worn"); w.equipped[25] = true; R.Evaluate(); check(at(2), "equip: worn")
  start({ type = "aura", spell = 1126 }, { text = "buff" }); w.equipped[25] = nil
  check(at(1), "aura: none"); w.auras[1126] = true; R.Evaluate(); check(at(2), "aura: on")
  w.auras[1126] = nil

  -- area
  start({ type = "area", map = 1436, zone = 108 })
  w.maps = { [1436] = true, [1415] = true }; w.zones = { ["Saldean's Farm"] = true, Westfall = true }
  R.Evaluate(); check(at(1), "area: right map, another sub-zone")
  w.zones = { ["Sentinel Hill"] = true, Westfall = true }; w.maps = { [1415] = true }; R.Evaluate(); check(at(1), "area: right sub-zone, another map")
  w.maps = { [1436] = true, [1415] = true }; R.Evaluate(); check(at(2), "area: map and sub-zone")
  start({ type = "area", map = 1415 }); check(at(2), "area: a map the player's map lies in")
  start({ type = "area", zone = 999 }); check(at(1), "area: an id the client does not know never matches")
  -- a goal that was true once keeps its tick when the player walks on
  GF.Library.Import({ v = 1, id = "auto", title = "A", steps = { { text = "a", goals = { { type = "area", zone = 108 }, { type = "target", npc = 620 } } }, { text = "c" } } })
  R.Stop(); R.Forget("auto"); R.Start("auto"); check(at(1) and R.Goals(R.Guide().steps[1], 1)[1].done, "area goal done")
  w.zones = {}; R.Evaluate(); check(R.Goals(R.Guide().steps[1], 1)[1].done and GF.Char().run.gseen[1][1], "... and stays done after leaving")
  w.target = 620; R.Evaluate(); check(at(2), "second goal: step done"); w.target = nil
  -- a restarted step whose state still holds waits until it was seen false (friendly, area, ...)
  w.zones = { ["Sentinel Hill"] = true }
  start({ type = "area", zone = 108 }); check(at(2), "in the area: done")
  R.RestartFrom(1); check(at(1) and R.Armed(), "restart inside the area: waits")
  R.Evaluate(); check(at(1) and R.Armed() and not GF.Char().run.seen[1], "... and does not latch while it waits")
  w.zones = {}; R.Evaluate(); check(at(1) and not R.Armed(), "left the area: armed off")
  w.zones = { ["Sentinel Hill"] = true }; R.Evaluate(); check(at(2), "back in: done")
  local fr = E.friendlyNow
  E.friendlyNow = function() return true end
  start({ type = "friendly", npc = 620 }); R.RestartFrom(1); R.Evaluate(); check(at(1) and R.Armed(), "friendly restarted while the chicken is still friendly: waits")
  E.friendlyNow = function() return false end; R.Evaluate(); E.friendlyNow = function() return true end; R.Evaluate(); check(at(2), "seen hostile, then friendly: done")
  E.friendlyNow = fr

  -- flight
  start({ type = "flight" }); check(at(1), "flight: on the ground"); w.taxi = true; R.Evaluate(); check(at(2), "flight: in the air")
  R.taxiNode = 2; start({ type = "flight", node = 4 }); check(at(1), "flight: to another node"); R.taxiNode = 4; R.Evaluate(); check(at(2), "flight: to the node")
  w.taxi = false; R.taxiNode = nil

  -- home
  start({ type = "home" }); check(at(1), "home: waits"); R.OnHome(); check(at(2), "home: bound")
  start({ type = "home", zone = 108 }); R.OnHome(); check(at(1), "home: bound somewhere else"); w.home = "Sentinel Hill"; R.OnHome(); check(at(2), "home: bound at the place")
  start({ type = "home", zone = 108 }); check(at(2), "home: already there")

  -- objective: the quest log's own counter
  start({ type = "objective", quest = 7, index = 2 })
  d, have, need = chk(); check(at(1) and not d and have == 0 and need == 1, "objective: quest not in the log")
  w.obj[7] = { { 10, 10 }, { 3, 8 } }; R.Evaluate(); d, have, need = chk(); check(at(1) and have == 3 and need == 8, "objective 3/8 (the other one is full)")
  w.obj[7][2][1] = 8; R.Evaluate(); check(at(2), "objective 8/8")
  w.obj[7] = { { 4, 10 }, { 3, 8 } }; start({ type = "objective", quest = 7 }); d, have, need = chk(); check(have == 7 and need == 18, "no index: all objectives added up")
  game.complete[7] = true; R.Evaluate(); check(at(2), "quest complete: every objective is done")
  game.complete[7] = nil; w.obj[7] = nil; game.done[7] = true; start({ type = "objective", quest = 7, index = 1 }); check(at(2), "quest handed in: done")
  game.done[7] = nil

  -- interact: a window / loot list opened from a world object; a looted corpse is a kill
  start({ type = "interact", object = 161513 })
  R.OnSource("GameObject-0-70-0-0-999-0000000001"); R.OnSource("Creature-0-70-0-0-161513-0000000001"); R.OnSource(nil); check(at(1), "interact: other object / a creature with that id")
  R.OnSource("GameObject-0-70-0-0-161513-0000000001"); check(at(2), "interact: the object")
  start({ type = "kill", npc = 6, count = 2 })
  R.OnSource("Creature-0-70-0-0-6-00000000C1"); check(R.Progress(1) == 0, "talking to a creature is not a kill")
  R.OnSource("Creature-0-70-0-0-6-00000000C1", true); R.OnSource("Creature-0-70-0-0-6-00000000C1", true); check(R.Progress(1) == 1, "a looted corpse counts once")
  R.OnDead("Creature-0-70-0-0-6-00000000C1"); check(R.Progress(1) == 1, "... also when it is seen dead afterwards")
  R.OnSource("Creature-0-70-0-0-6-00000000C2", true); check(at(2), "second corpse: done")

  -- highlight: the new types on their npc
  local H = GF.Highlight
  local s1 = { text = "Type {q:/cheer} at the chicken", npc = { id = 620 }, done = { type = "emote", emote = "CHEER", npc = 620 } }
  local a1 = H.Acts(s1, { { goal = s1.done, done = false, have = 0, need = 1 } })[620]
  check(a1 and a1.kind == "emote" and a1.lines[1].text == "{q:/cheer}", "emote on its npc: the command")
  local s2 = { text = "x", npc = { id = 233 }, goals = { { type = "buy", id = 11109, count = 3, name = "Feed" }, { type = "target", npc = 620 }, { type = "cast", spell = 5, count = 2, name = "Bandage" } } }
  local st2 = { { goal = s2.goals[1], k = 1, done = false, have = 1, need = 3 }, { goal = s2.goals[2], k = 2, done = false, have = 0, need = 1 }, { goal = s2.goals[3], k = 3, done = false, have = 0, need = 2 } }
  local all = H.Acts(s2, st2)
  check(all[233] and all[233].lines[1].text == "Buy {i:Feed}" and all[233].lines[1].have == 1 and all[233].lines[1].need == 3 and all[233].lines[2].text == "Cast {q:Bandage}"
    and all[620] and all[620].lines[1].text == "Target" and all[620].kind == "target", "buy / cast on the step's npc with counters, target on its own npc")
  st2[2].done = true; check(H.Wanted(s2, st2)[620] == nil, "a done target goal takes its npc off the list")

  -- a quest's kills as objectives with their mob: the card on the mob reads "Kill 3/10" from the quest log
  local s3 = { text = "Kill {n:Kobold Vermin} and {n:Kobold Worker}", goals = { { type = "objective", quest = 7, index = 1, npc = 6, name = "Kobold Vermin" }, { type = "objective", quest = 15, index = 1, npc = 257 } } }
  w.obj[7] = { { 3, 10 } }; w.obj[15] = { { 10, 10 } }
  GF.Library.Import({ v = 1, id = "auto", title = "A", steps = { s3, { text = "c" } } }); R.Stop(); R.Forget("auto"); R.Start("auto")
  local st3 = R.Goals(R.Guide().steps[1], 1)
  check(st3[1].have == 3 and st3[1].need == 10 and not st3[1].done and st3[2].done and at(1), "objective goals read the quest log")
  all = H.Acts(s3, st3)
  check(all[6] and all[6].kind == "fight" and all[6].lines[1].text == "Kill" and all[6].lines[1].have == 3 and all[6].lines[1].need == 10 and all[257] == nil, "objective with npc: Kill 3/10 on the mob, a full one gives no card")
  check(H.Wanted(s3, st3)[6] == "kill" and H.Wanted(s3, st3)[257] == nil, "... and only the open one is wanted")
  w.obj[7][1][1] = 10; R.Evaluate(); check(at(2), "both objectives full: step done")
  w.obj = {}
  local ns = (function() dofile("OpenGuide/Games/Forever/Guides/Northshire.lua"); local g = GF.Library.Get("northshire-kobold-camp"); GF.Library.builtin, GF.Library.order = {}, {}; return g.steps end)()
  check(ns[4].goals[1].quest == 7 and ns[4].goals[1].npc == 6 and ns[6].goals[1].quest == 15 and ns[6].goals[1].npc == 257, "Northshire: the kobold kills are quest objectives")
  check(ns[5].goals[1].state == "turnin" and ns[5].goals[2].id == 15, "Northshire: Echo Ridge is accepted after the first quest is turned in")

  -- the built-in guides wait for Next only on pages to read
  for _, file in ipairs({ "Demo.lua", "Northshire.lua", "Chicken.lua" }) do dofile("OpenGuide/Games/Forever/Guides/" .. file) end
  local manual = {}
  for _, id in ipairs(GF.Library.order) do
    for i, st in ipairs(GF.Library.Get(id).steps) do
      if not st.goals and (not st.done or st.done.type == "manual") then manual[#manual + 1] = id .. ":" .. i end
    end
  end
  check(table.concat(manual, " ") == "demo-how-it-works:1 demo-how-it-works:2 demo-how-it-works:3 demo-how-it-works:12", "manual steps left: " .. table.concat(manual, " "))
  local c4 = GF.Library.Get("westfall-chicken-pet").steps[4]
  check(c4.done.type == "emote" and c4.done.emote == "CHEER" and c4.done.npc == 620, "chicken step 4 is an emote")
  R.Stop(); R.Start("westfall-chicken-pet"); R.Goto(4)
  R.OnEmote("CHEER", 620); check(R.Index() == 5, "chicken guide: the cheer at a Chicken finishes step 4")
  R.Stop(); GF.Library.Remove("auto")
  GF.Library.builtin, GF.Library.order = {}, {}
end
-- a repeatable quest is never "flagged completed": the hand-in event is what finishes a turn-in step
do
  local g2 = { v = 1, id = "rep", title = "R", steps = { { text = "turn in", done = { type = "quest", id = 3861, state = "turnin" } }, { text = "end", done = { type = "manual" } } } }
  GF.Library.Import(g2); GF.Run.Start("rep")
  game.done[3861] = false; GF.Run.Evaluate(); check(GF.Run.Index() == 1, "repeatable turn-in: not done by the flag")
  GF.Run.OnEvent("QUEST_TURNED_IN", 3861); check(GF.Run.Index() == 2, "QUEST_TURNED_IN finishes the turn-in step")
  GF.Run.Stop(); GF.Library.Remove("rep")
end
-- the place in a guide is kept when the player leaves it (another guide, Stop)
do
  local R, L = GF.Run, GF.Library
  local function G2(id, n) local g = { v = 1, id = id, title = id, steps = {} }; for i = 1, n or 5 do g.steps[i] = { text = "s" .. i, done = { type = "kill", npc = i, count = 2 } } end; return g end
  local function kill(npc, n) R.OnKill(("Creature-0-1-0-0-%d-%010d"):format(npc, n)) end
  L.Import(G2("one")); L.Import(G2("two"))
  R.Start("one"); R.Goto(3); kill(3, 1)
  R.Start("two"); check(R.Index() == 1 and R.Progress(3) == 0, "another guide starts at its own step 1")
  local p = R.Progressed("one"); check(p and p.done == 2 and p.step == 3 and p.total == 5 and not p.parts, "the list knows the place in the guide that was left")
  check(R.Progressed("two") and R.Progressed("none") == nil, "a guide being followed has a place, an unknown one has none")
  R.Goto(2); R.Start("one"); check(R.Index() == 3 and R.Progress(3) == 1, "back in the first guide: its step and its count")
  check(GF.Char().run.saved.one == nil and GF.Char().run.saved.two.step == 2, "kept once, not twice")
  R.Stop(); check(R.Guide() == nil and GF.Char().run.gprog == nil and next(GF.Char().run.saved) ~= nil, "Stop keeps the place too")
  R.Start("one"); check(R.Index() == 3 and R.Progress(3) == 1, "... and Start goes on from it")
  R.Restart(); check(R.Index() == 1 and R.Progress(3) == 0, "Restart is step 1 with nothing counted")
  R.Start("two"); check(R.Progressed("one") == nil, "a guide nobody did a step of leaves nothing behind")
  R.Forget("two"); check(R.Index() == 1 and R.Guide().id == "two", "forgetting the guide being followed starts it over")
  R.Goto(4); L.Import(G2("two", 3)); R.Stop(); R.Start("two"); check(R.Index() == 4 and GF.Char().run.finished, "a new version with fewer steps: finished, not lost")
  R.Stop(); L.Import(G2("two", 5)); R.Start("two"); check(R.Index() == 4 and not GF.Char().run.finished, "a new version with more steps goes on")
  R.Stop(); L.Remove("two"); check(R.Progressed("two") == nil and GF.Char().run.saved.two == nil, "a deleted guide takes its place with it")
  L.SetTest({ v = 1, id = L.TEST_ID, title = "t", steps = { { text = "a" }, { text = "b" } } })
  R.Start(L.TEST_ID); R.Goto(2); R.Stop(); check(GF.Char().run.saved[L.TEST_ID] == nil, "the builder's test keeps nothing"); L.SetTest(nil)
  -- parts travel with it
  local g = G2("parts", 6); g.steps[1].part, g.steps[3].part, g.steps[5].part = "A", "B", "C"; L.Import(g)
  R.Start("parts"); R.Goto(2); R.GoPart(2); R.Goto(3); R.Start("one"); p = R.Progressed("parts")
  check(p.done == 3 and p.parts == 3 and p.part == 2, "progress over all parts: " .. p.done)
  R.Start("parts"); check(R.Guide().part == 2 and R.PartList()[1].done == 1 and R.PartList()[2].done == 2, "back in the same part, the others as they were")
  -- a profession guide is built anew: another number of steps = another guide
  L.Import(G2("profession-x", 9)); R.Start("profession-x"); R.Goto(8); R.Stop(); L.Import(G2("profession-x", 7)); R.Start("profession-x")
  check(R.Index() == 1, "a rebuilt profession guide starts from the skill, not from an old number")
  R.Stop(); L.Remove("profession-x")

  -- the nearest part
  for i, m in ipairs({ 1, 1, 1, 1, 2, 2 }) do g.steps[i].at = i ~= 3 and { map = m, x = i, y = i } or nil end
  local yd = { 50, 40, 0, 30, nil, nil }
  local old = R.Env.yards; R.Env.yards = function(at) return at.map == 1 and yd[at.x] or nil end
  L.Import(g); R.Forget("parts"); R.Start("parts"); R.Goto(2)
  local l = R.PartList(nil, true)
  check(l[1].yards == 40 and l[2].yards == 30 and l[2].near and not l[1].near, "the way to the next step of each part that has a spot, the nearest marked")
  check(l[3].yards == nil and not l[3].near and R.PartList()[1].yards == nil, "another continent: no way; and only when asked for")
  R.GoPart(2); R.Goto(3); l = R.PartList(nil, true); check(l[2].yards == nil and l[1].near, "a finished part is not the nearest")
  R.Env.yards = old
  R.Stop(); L.Remove("parts"); L.Remove("one"); check(R.Asked() == nil, "nothing asked")
end
-- the questions: go ahead to where the quest log says, back when a quest is given up
do
  local R, L = GF.Run, GF.Library
  local function q(id, state) return { text = state .. id, done = { type = "quest", id = id, state = state } } end
  local k = { text = "kill", done = { type = "kill", npc = 6 } }
  game.logged, game.done, game.complete = {}, {}, {}
  L.Import({ v = 1, id = "ask", title = "ask", steps = { k, q(1, "accept"), k, q(1, "turnin"), k, q(2, "accept"), k, q(2, "turnin"), { text = "end" } } })
  R.Start("ask"); check(R.Asked() == nil, "no quest done: nothing to ask"); R.Stop()
  game.done[1] = true; R.Start("ask"); local a = R.Asked()
  check(R.Index() == 1 and a and a.kind == "ahead" and a.to == 5, "quest 1 is done: asks for step 5, does not jump by itself")
  R.Answer(false); check(R.Index() == 1 and not R.Asked(), "no: stays"); R.Start("ask"); check(not R.Asked(), "... and is not asked again")
  game.done[2] = true; R.Start("ask"); a = R.Asked(); check(a and a.to == 9, "further than before: asks"); R.Answer(true); check(R.Index() == 9, "yes: there")
  R.Forget("ask"); game.done[1] = nil; R.Start("ask"); check(not R.Asked(), "a quest on the way that is not done: never skipped")
  game.done[1] = true; game.done[2] = nil; R.Forget("ask"); R.Start("ask"); R.Goto(6); check(R.Asked() == nil, "the player went there himself: the question is gone")
  -- given up
  game.done = {}; R.Forget("ask"); R.Start("ask"); R.Goto(2); game.logged[1] = true; R.Evaluate(); check(R.Index() == 3, "quest 1 taken")
  R.OnQuestGone(1); check(not R.Asked(), "still in the log: nothing")
  game.logged[1] = nil; R.OnQuestGone(7); check(not R.Asked(), "a quest the guide does not have")
  R.OnQuestGone(1); a = R.Asked(); check(a and a.kind == "back" and a.to == 2 and a.quest == 1 and R.Index() == 3, "given up: asks for the step that takes it")
  game.logged[1] = true; check(R.Asked() == nil, "taken again: the question is gone"); game.logged[1] = nil
  R.OnQuestGone(1); R.Answer(true); check(R.Index() == 2, "yes: back on it"); game.logged[1] = true; R.Evaluate(); check(R.Index() == 3, "and it goes on when the quest is taken")
  R.Goto(5); game.logged[1] = nil; R.OnQuestGone(1); check(not R.Asked(), "no step ahead needs it")
  -- handed in: the log loses it too
  local after = {}; local oldT, oldG = C_Timer, GetTime
  C_Timer, GetTime = { After = function(_, fn) after[#after + 1] = fn end }, function() return 10 end
  R.Forget("ask"); R.Start("ask"); R.Goto(4)
  R.OnEvent("QUEST_REMOVED", 1); R.OnEvent("QUEST_TURNED_IN", 1); for _, fn in ipairs(after) do fn() end
  check(not R.Asked() and R.Index() == 5, "a hand-in, also of a repeatable quest, is not giving up")
  after = {}; R.Forget("ask"); R.Start("ask"); R.Goto(7); R.OnEvent("QUEST_REMOVED", 2); for _, fn in ipairs(after) do fn() end
  check(R.Asked() and R.Asked().to == 6, "giving up is")
  C_Timer, GetTime = oldT, oldG
  R.Stop(); L.Remove("ask"); game.logged, game.done = {}, {}
end
-- the Target button: a name out of a guide can never bring a command of its own
do
  local G = GF.Guide
  check(G.TargetMacro("Kobold Vermin", "/tm") == "/cleartarget\n/targetexact Kobold Vermin\n/tm !8", "target and mark")
  check(G.TargetMacro("Weevil K. Neevil") == "/cleartarget\n/targetexact Weevil K. Neevil", "no marker command: only the target")
  for _, bad in ipairs({ "A\n/run x()", "A\r/run x()", "A;B", "[@player] A", "/run x()", "A/run", "A|cff", "A\0B", "", "  ", "...", ("a"):rep(61), "Ragn\195\164r", "A\n" }) do
    check(G.TargetMacro(bad, "/tm") == nil, ("no button for the name %q"):format(bad))
  end
  check(G.TargetMacro(nil) == nil and G.TargetMacro(5) == nil and G.TargetMacro({}) == nil, "no name, no button")
  for _, bad in ipairs({ "tm", "/tm\n/run", "/tm x", "/a;b", 5 }) do check(G.TargetMacro("A", bad) == "/cleartarget\n/targetexact A", "a marker command that looks odd is left out") end
  check(not G.ValidMacro("/tm 8") and not G.ValidMacro("/cleartarget"), "a guide still cannot write these commands")
  -- which unit
  local R, L = GF.Run, GF.Library
  local s = { text = "x", npc = { id = 1, name = "Giver" }, mob = { id = 2, name = "Mob" }, goals = { { type = "kill", npc = 2 }, { type = "talk", npc = 1 } } }
  L.Import({ v = 1, id = "unit", title = "u", steps = { s, { text = "y", npc = { id = 1 } }, { text = "z", npc = { id = 1, name = "Giver" }, done = { type = "quest", id = 5, state = "accept" } } } })
  R.Start("unit"); check(R.Unit(R.Guide().steps[1], 1) == "Mob", "the mob to kill"); R.OnKill("Creature-0-1-0-0-2-0000000001"); check(R.Unit(R.Guide().steps[1], 1) == "Giver", "then the one to talk to")
  check(R.Unit(R.Guide().steps[2], 2) == nil and R.Unit(R.Guide().steps[3], 3) == "Giver", "no name: none; the quest giver of a quest step")
  R.Stop(); L.Remove("unit")
end
-- quests of the step taken and handed in (/og auto)
do
  local R, L, A = GF.Run, GF.Library, GF.Auto
  local did, quest, shift, choices, money, able = {}, 5, false, 0, 0, true
  local function Did() local t = table.concat(did, " "); did = {}; return t end
  local function note(name) return function(v) did[#did + 1] = name .. (v ~= nil and tostring(v) or "") end end
  IsShiftKeyDown = function() return shift end; GetQuestID = function() return quest end; IsQuestCompletable = function() return able end
  AcceptQuest, CompleteQuest, GetQuestReward = note("accept"), note("complete"), note("reward")
  GetNumQuestChoices = function() return choices end; GetQuestMoneyToGet = function() return money end
  local act, avail = { { questID = 4, isComplete = true }, { questID = 6, isComplete = false } }, { { questID = 9 }, { questID = 5 } }
  C_GossipInfo = { GetActiveQuests = function() return act end, GetAvailableQuests = function() return avail end, SelectActiveQuest = note("active"), SelectAvailableQuest = note("available") }
  GetNumActiveQuests = function() return #act end; GetNumAvailableQuests = function() return #avail end
  GetActiveTitle = function(i) return "t", act[i].isComplete end; GetActiveQuestID = function(i) return act[i].questID end
  GetAvailableQuestInfo = function(i) return false, 1, false, false, avail[i].questID end
  SelectActiveQuest, SelectAvailableQuest = note("active#"), note("available#")
  game.logged, game.done, game.complete = {}, {}, {}
  L.Import({ v = 1, id = "aq", title = "a", steps = { { text = "x", goals = { { type = "quest", id = 4, state = "turnin" }, { type = "quest", id = 5, state = "accept" }, { type = "quest", id = 6, state = "turnin" } } }, { text = "y", done = { type = "quest", id = 9, state = "accept" } } } })
  R.Start("aq")
  local function fire(e) A.OnEvent(e); return Did() end
  check(not A.On() and fire("QUEST_DETAIL") == "" and fire("GOSSIP_SHOW") == "", "off by default")
  GF.DB().ui.autoQuest = true
  check(fire("GOSSIP_SHOW") == "active4", "the list: hand in first"); act[1].isComplete = false
  check(fire("GOSSIP_SHOW") == "available5" and fire("QUEST_GREETING") == "available#2", "then take the quest of the step, not the first in the list")
  check(fire("QUEST_DETAIL") == "accept", "takes it"); quest = 9; check(fire("QUEST_DETAIL") == "", "a quest of a later step is left alone"); quest = 77; check(fire("QUEST_DETAIL") == "", "... and one the guide does not know")
  quest = 4; check(fire("QUEST_PROGRESS") == "complete" and fire("QUEST_COMPLETE") == "reward0" and fire("QUEST_DETAIL") == "", "hands in")
  able = false; check(fire("QUEST_PROGRESS") == "", "not finished yet"); able = true
  choices = 1; check(fire("QUEST_COMPLETE") == "reward1", "one reward is no choice"); choices = 2; check(fire("QUEST_COMPLETE") == "", "two rewards: the player chooses"); choices = 0
  money = 100; check(fire("QUEST_COMPLETE") == "", "it costs money: the player decides"); money = 0
  shift = true; check(fire("QUEST_COMPLETE") == "" and fire("GOSSIP_SHOW") == "", "Shift: by hand"); shift = false
  game.done[4] = true; check(fire("QUEST_COMPLETE") == "", "already done")
  R.Stop(); check(fire("QUEST_DETAIL") == "", "no guide, nothing"); GF.DB().ui.autoQuest = nil; L.Remove("aq"); game.done = {}
end
-- profession routes are guides of the list (2026-12-19: no planner window)
do
  for _, f in ipairs({ "Games/Forever/Data.lua", "Planner.lua", "Skinning.lua", "Route.lua", "Professions.lua" }) do dofileAddon(f) end
  local lw = GF.ProfGuides.Build(165, { faction = "Alliance" })
  local ok, err = GF.Guide.Validate(lw)
  check(ok, "leatherworking guide valid: " .. tostring(err))
  local secs, crafts, buys, learns, trains = {}, 0, 0, 0, 0
  for _, st in ipairs(lw.steps) do
    if st.section then secs[#secs + 1] = st.section end
    if st.icon == "craft" then crafts = crafts + 1 end
    if st.done.type == "item" then buys = buys + 1 end
    if st.done.type == "learn" then learns = learns + 1 end
    if st.done.type == "train" then trains = trains + 1 end
  end
  check(table.concat(secs, ",") == "Apprentice 1-75,Journeyman 75-150,Expert 150-225,Artisan 225-300", "leatherworking: one section per rank " .. table.concat(secs, ","))
  check(crafts >= 8 and buys >= 4 and learns >= 2 and trains == 3, ("leatherworking: crafts %d buys %d learns %d trains %d"):format(crafts, buys, learns, trains))
  check(lw.steps[1].done.type == "skill" and lw.steps[1].done.level == 1, "leatherworking starts by learning the profession")
  local last = lw.steps[#lw.steps]
  check(last.done.type == "skill" and last.done.level > 260 and (last.done.level == 300 or (last.text:find("learn a pattern", 1, true) and last.note and last.note:find("Auction House", 1, true))),
    "leatherworking ends at 300, or says which patterns go on: " .. last.text .. " / " .. tostring(last.note))
  for id, r in pairs(GF.Data.recipes) do -- no season leftovers: everything a recipe needs and makes exists
    if r[3] ~= 0 then check(GF.Data.items[r[3]], "product of " .. id .. " exists") end
    for i = 1, #r[12], 2 do check(GF.Data.items[r[12][i]], "reagent " .. r[12][i] .. " of " .. id .. " exists") end
  end
  -- every profession, for each side and for both: valid, one way from 1 to the end, nothing asked for before it can be had
  for _, line in ipairs(GF.ORDER) do
    for _, side in ipairs({ "Alliance", "Horde", "both" }) do
      local p = GF.ProfGuides.Build(line, { faction = side ~= "both" and side or nil })
      local fine, why = GF.Guide.Validate(p)
      local what = GF.LINES[line] .. " " .. side .. ": "
      check(fine, what .. tostring(why))
      local at, cap = 1, 75
      for k, st in ipairs(p.steps) do
        if st.done.type == "train" then cap = st.done.cap end
        if st.done.type == "skill" and st.done.level > 1 and not st.text:find("find another", 1, true) then
          check(st.done.level > at and st.done.level <= cap, what .. "step " .. k .. " goes up and stays under the cap"); at = st.done.level
        end
        check(not st.text:find("item %d") and not st.text:find("nil", 1, true), what .. "names in step " .. k .. ": " .. st.text)
        if side ~= "both" and st.npc then check(GF.Data.vendors[st.npc.id][3]:find(side:sub(1, 1), 1, true), what .. st.npc.name .. " is of this side") end
      end
      check(at >= 270 and p.title:find("1%-" .. (at == 300 and 300 or at) .. "$"), what .. "ends at " .. at .. ", the title says so: " .. p.title)
    end
  end
  for spell, r in pairs(GF.Data.recipes) do if r[8] == 1 then check(GF.Data.learn[spell], "somebody teaches " .. r[2]) end end
  local sk = GF.ProfGuides.Build(393, {})
  check(GF.Guide.Validate(sk), "skinning guide valid")
  check(sk.steps[#sk.steps].done.level == 300 and sk.steps[2].text:find("Skinning Knife", 1, true) and sk.steps[3].text:find("Skin beasts", 1, true), "skinning: skin steps to 300")
  -- the library builds them on first use, the runner finishes a train step from the skill cap
  local list = GF.Library.List()
  local ids = {}
  for _, e in ipairs(list) do ids[#ids + 1] = e.guide.id end
  ids = table.concat(ids, " ")
  check(ids:find("profession-leatherworking", 1, true) and ids:find("profession-skinning", 1, true), "profession guides listed: " .. ids)
  local cap = 75
  local old = GF.Skill
  GF.Skill = function() return 75, cap end
  GF.Run.Start("profession-leatherworking")
  local ti
  for i, st in ipairs(lw.steps) do if st.done.type == "train" then ti = i break end end
  GF.Run.Goto(ti); GF.Run.Evaluate(); check(GF.Run.Index() == ti, "train step waits for the cap")
  cap = 150; GF.Run.Evaluate(); check(GF.Run.Index() > ti, "train step done at cap 150")
  GF.Run.Stop()
  GF.Skill = function() return 160, 225 end
  local from = GF.ProfGuides.StartStep(lw)
  check(from and lw.steps[from].section == "Expert 150-225", "a skinner of 160 starts at Expert")
  GF.Skill = function() return nil end
  check(GF.ProfGuides.StartStep(lw) == nil, "not learned: starts at step 1")
  GF.Skill = old
  GF.Library.builtin, GF.Library.order = {}, {}
end
-- names in the text as links (tooltips)
do
  local zone = function(n) return n == "Westfall" and 1436 or nil end
  local function R(s) return (GF.Guide.Render(s.text, false, GF.Guide.TipOf(s, zone)):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  check(R({ text = "Kill {n:Boar} in {n:Westfall}", mob = { id = 6, name = "Boar" } }) == "Kill |Hog:npc:6|hBoar|h in |Hog:zone:1436|hWestfall|h", "npc and zone link")
  check(R({ text = "Take {q:Twin} at {i:Chest} {d:Twin}", object = { id = 8, name = "Chest" }, done = { type = "quest", id = 12, state = "accept" } })
    == "Take |Hog:quest:12|hTwin|h at |Hog:object:8|hChest|h Twin", "quest from the objective, object from the step, no link on a detail")
  check(R({ text = "{q:One} and {q:Two}", done = { type = "quest", id = 12, state = "accept" } }) == "One and Two", "which of the two is not known")
  check(R({ text = "Learn {q:Pants}", done = { type = "learn", spell = 44 } }) == "Learn |Hog:spell:44|hPants|h", "spell link")
  check(R({ text = "Type {q:/chicken}", done = { type = "cast", spell = 44 } }) == "Type /chicken", "a command is no link")
  check(R({ text = "{i:Rope}", goals = { { type = "buy", id = 5, count = 1 }, { type = "buy", id = 6, count = 1, name = "Rope" } } }) == "|Hog:item:6|hRope|h", "a named goal")
end
-- dungeon bosses: the encounter event and the corpse are one death
do
  local Run, clock, serial = GF.Run, 0, 0
  local now = Run.Env.now
  Run.Env.now = function() return clock end
  local function Corpse(npc) serial = serial + 1; return "Creature-0-1-43-0-" .. npc .. "-B" .. serial end
  local ids = 0
  -- a guide of its own, far enough in time that nothing is left from the case before
  local function Begin(steps)
    clock, ids = clock + 10000, ids + 1
    GF.Library.Import({ v = 1, id = "boss" .. ids, title = "B", steps = steps })
    Run.Start("boss" .. ids)
  end
  local function Kill(npc, count) return { text = "Kill", done = { type = "kill", npc = npc, count = count } } end
  local function Have() return Run.Progress(Run.Index()) end

  Begin({ Kill(3669, 2), { text = "after" } })
  Run.OnEvent("BOSS_KILL", 586, "Lord Cobrahn")
  check(Have() == 1, "BOSS_KILL counts")
  local body = Corpse(3669)
  clock = clock + 120; Run.OnDead(body); Run.OnDead(body)
  check(Have() == 1, "then the corpse, looted twice: the same death")
  clock = clock + 120; Run.OnDead(Corpse(3669))
  check(Run.Index() == 2, "another corpse is another death")

  Begin({ Kill(3669, 2), { text = "after" } })
  Run.OnDead(Corpse(3669)); Run.OnEvent("BOSS_KILL", 586)
  check(Have() == 1, "corpse, then BOSS_KILL: the same death")
  clock = clock + 60; Run.OnEvent("BOSS_KILL", 586)
  check(Run.Index() == 2, "a later BOSS_KILL is another death")

  Begin({ Kill(3669, 2), { text = "after" } })
  Run.OnEvent("ENCOUNTER_END", 586, "Lord Cobrahn", 1, 5, 0)
  check(Have() == 0, "a wipe does not count")
  Run.OnEvent("ENCOUNTER_END", 586, "Lord Cobrahn", 1, 5, 1); Run.OnEvent("BOSS_KILL", 586)
  check(Have() == 1, "ENCOUNTER_END and BOSS_KILL of one kill count once")

  Begin({ Kill(3669, 1), Kill(3669, 1), { text = "after" } })
  Run.OnEvent("BOSS_KILL", 586); Run.OnEvent("ENCOUNTER_END", 586, "x", 1, 5, 1); Run.OnDead(Corpse(3669))
  check(Run.Index() == 2, "one death does not tick the next step that wants the same boss")

  Begin({ Kill(3669), { text = "after" } })
  Run.OnEvent("BOSS_KILL", 999); Run.OnEvent("BOSS_KILL", nil); Run.OnEvent("BOSS_KILL", "586"); Run.OnEvent("ENCOUNTER_END", 999, "x", 1, 5, 1)
  Run.OnEvent("BOSS_KILL", 585)
  check(Run.Index() == 1, "unknown encounters and another boss are ignored")
  Run.OnDead(Corpse(3669))
  check(Run.Index() == 2, "loot still ticks without any event")

  Begin({ { text = "read" }, Kill(3669), { text = "after" } })
  Run.OnEvent("BOSS_KILL", 586)
  check(Run.Index() == 1, "a boss killed early waits")
  clock = clock + 600; Run.Next()
  check(Run.Index() == 3, "and ticks its step when that is reached")

  Begin({ { text = "read" }, Kill(3669, 2), { text = "after" } })
  Run.OnEvent("BOSS_KILL", 586); Run.Next(); Run.OnDead(Corpse(3669))
  check(Run.Index() == 2 and Have() == 1, "a remembered kill and its corpse are one death")

  Begin({ { text = "read" }, Kill(3669), Kill(3669), { text = "after" } })
  Run.OnEvent("BOSS_KILL", 586); Run.Next()
  check(Run.Index() == 3, "a remembered kill is used once")

  -- run 1's boss must not tick anything in run 2
  Begin({ { text = "read" }, Kill(3669), { text = "after" } })
  Run.OnEvent("BOSS_KILL", 586); Run.OnEvent("PLAYER_ENTERING_WORLD"); Run.Next()
  check(Run.Index() == 2, "forgotten after a loading screen (instance left or entered)")
  Run.OnDead(Corpse(3669))
  check(Run.Index() == 3, "the corpse still ticks")

  Begin({ { text = "read" }, Kill(3669), { text = "after" } })
  Run.OnEvent("BOSS_KILL", 586); clock = clock + 3601; Run.Next()
  check(Run.Index() == 2, "forgotten after an hour")

  for _, again in ipairs({ function() Run.Restart() end, function() Run.RestartFrom(1) end }) do
    Begin({ { text = "read" }, Kill(3669), { text = "after" } })
    Run.OnEvent("BOSS_KILL", 586); again(); Run.Next()
    check(Run.Index() == 2, "forgotten on Start over")
  end

  Begin({ { text = "read" }, Kill(3669), { text = "after" } })
  Run.Stop(); clock = clock + 20; Run.OnEvent("BOSS_KILL", 586); Run.Start("boss" .. ids); Run.Next()
  check(Run.Index() == 3, "heard with no guide on, too")

  Begin({ Kill(3636, 3), { text = "after" } })
  for _ = 1, 3 do Run.OnDead(Corpse(3636)) end
  check(Run.Index() == 2, "three corpses of a common mob count three")

  Begin({ { text = "both", goals = { { type = "kill", npc = 3669 }, { type = "kill", npc = 3636, count = 2 } } }, { text = "after" } })
  Run.OnEvent("BOSS_KILL", 586); Run.OnDead(Corpse(3669)); Run.OnDead(Corpse(3636))
  check(Run.Index() == 1 and Run.Progress(1, 1) == 1 and Run.Progress(1, 2) == 1, "goals: boss once, 1 of 2 adds")
  Run.OnDead(Corpse(3636))
  check(Run.Index() == 2, "goals done")
  Run.Env.now = now; Run.Stop()
end
print(("%d checks, %d failed"):format(n, fails))
os.exit(fails == 0 and 0 or 1)
