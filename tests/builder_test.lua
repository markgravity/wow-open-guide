-- luajit tests/builder_test.lua  (from the repo root): the builder's pure part (Draft.lua): factories, list edits, compile, record
local function dofileAddon(f) dofile("OpenGuide/" .. f) end
OpenGuideDB = nil
UnitName = function() return "Tester" end
GetRealmName = function() return "Test" end
local noop = function() end
local frame = setmetatable({}, { __index = function() return noop end })
CreateFrame = function() return frame end
strsplit = function(sep, s) local t = {}; for p in (s .. sep):gmatch("(.-)" .. sep) do t[#t + 1] = p end; return unpack(t) end
strmatch = string.match; SlashCmdList = {}
for _, f in ipairs({ "Libs/LibStub.lua", "Libs/LibDeflate.lua", "Libs/LibSerialize.lua", "Game.lua", "Core.lua", "Guide.lua", "Library.lua", "Share.lua", "Runner.lua", "Draft.lua", "Tags.lua" }) do dofileAddon(f) end
local GF = OpenGuide
local D, G = GF.Draft, GF.Guide

local fails, n = 0, 0
local function check(cond, msg) n = n + 1; if not cond then fails = fails + 1; print("FAIL: " .. msg) end end
local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local function validRow(row, why)
  local s = D.CompileStep(row)
  local ok, err = G.ValidateStep(s, 1)
  check(ok, why .. ": " .. tostring(err))
  return s
end

-- the editor's table of done types is the validator's: same types, no field the validator does not know
do
  local seen = {}
  for _, t in ipairs(D.TYPES) do
    check(G.DONE[t] ~= nil, "type " .. t .. " exists in Guide.DONE")
    check(not seen[t], "type " .. t .. " listed once"); seen[t] = true
    check(D.LABEL[t] and D.HINT[t] and D.FIELDS[t], "type " .. t .. " has label, hint, fields")
    local keys = {}
    for _, f in ipairs(D.FIELDS[t] or {}) do
      keys[f[1]] = true
      check(G.DONE[t][f[1]] ~= nil, t .. "." .. f[1] .. " is a field of the validator")
      local kind = G.DONE[t][f[1]]
      check((kind == true and f[3] == "n") or (kind == "token" and f[3] == "token") or (kind == "string" and f[3] == "state"), t .. "." .. f[1] .. " has the validator's kind")
    end
    for k in pairs(G.DONE[t]) do check(keys[k], t .. "." .. k .. " can be edited") end
  end
  for t in pairs(G.DONE) do check(seen[t], "Guide.DONE." .. t .. " is in the editor's list") end
  for _, e in ipairs(D.EMOTES) do check(G.MACRO_CMDS[e], "emote " .. e .. " is a macro command") end
  -- a goal with every needed field filled with a sample value passes the validator, one without them does not
  for _, t in ipairs(D.TYPES) do
    local goal, needs = { type = t }, 0
    for _, f in ipairs(D.FIELDS[t]) do
      if f.need then needs = needs + 1; D.SetField(goal, f[1], f[3] == "n" and "12" or f[3] == "token" and "cheer" or "accept") end
    end
    if t == "area" then goal.map = 1436 end
    local row = { kind = "step", text = "x", goals = { goal }, at = { map = 1, x = 1, y = 1 } }
    validRow(row, "sample " .. t .. " goal")
    if needs > 0 then
      local ok = G.ValidateStep(D.CompileStep({ kind = "step", text = "x", goals = { { type = t } } }), 1)
      check(not ok, t .. " without its needed fields is refused")
    end
  end
end

-- ids
do
  check(D.Slug("Westfall: Chicken pet!") == "westfall-chicken-pet", "slug")
  check(D.Slug("") == "guide" and D.Slug("???") == "guide", "empty slug")
  check(#D.Slug(string.rep("ab ", 40)) <= 40, "slug length")
  local k = 0
  local id = D.NewId("My Guide", nil, function(a) k = k + 1; return ((k - 1) % 36) + 1 end)
  check(id == "my-guide-abcd", "new id " .. id)
  check(id:match("^[%w%-_]+$"), "id is valid")
  local tries = 0
  local id2 = D.NewId("x", function(v) tries = tries + 1; return tries < 3 end)
  check(tries == 3 and id2:match("^x%-%w%w%w%w$"), "id avoids taken ones")
end

-- factories: every one compiles to a valid step
local POS = { map = 1436, x = 55.94, y = 31.06 }
do
  local s = validRow(D.Make.here({ pos = POS, place = "Saldean's Farm" }), "here")
  check(s.text == "Go to {n:Saldean's Farm}" and s.done.type == "arrive" and s.at.x == 55.9 and s.at.y == 31.1 and s.at.map == 1436, "here step")
  s = validRow(D.Make.here({ pos = POS }), "here without a place name"); check(s.text == "Go to 55.9, 31.1", "here text from coords")
  check(not G.ValidateStep(D.CompileStep(D.Make.here({})), 1), "here without a position is refused (arrive needs a spot)")

  s = validRow(D.Make.target({ unit = { id = 6, name = "Kobold Vermin", hostile = true }, pos = POS }), "hostile target")
  check(s.done.type == "kill" and s.done.npc == 6 and s.done.count == 1 and s.mob.id == 6 and s.mob.name == "Kobold Vermin" and s.text == "Kill {n:Kobold Vermin}" and s.at, "hostile target = kill step")
  s = validRow(D.Make.target({ unit = { id = 233, name = "Farmer Saldean" }, pos = POS }), "friendly target")
  check(s.done.type == "talk" and s.done.npc == 233 and s.npc.name == "Farmer Saldean" and not s.mob and s.text == "Talk to {n:Farmer Saldean}", "friendly target = talk step")
  s = validRow(D.Make.target({ unit = { id = 1, name = "Bad|c{name}" } }), "odd name"); check(s.text == "Talk to {n:Badcname}" and s.npc.name == "Badcname", "names are cleaned")

  local q = { id = 3861, title = "CLUCK!" }
  s = validRow(D.Make.quest({ quest = q, state = "accept", npc = { id = 620, name = "Chicken" }, pos = POS }), "accept")
  check(s.text == "Accept {q:CLUCK!} from {n:Chicken}" and s.done.type == "quest" and s.done.id == 3861 and s.done.state == "accept" and s.npc.id == 620, "accept step")
  s = validRow(D.Make.quest({ quest = q, state = "turnin", npc = { id = 620, name = "Chicken" } }), "turnin")
  check(s.text == "Turn in {q:CLUCK!} to {n:Chicken}" and s.done.state == "turnin" and not s.at, "turnin step")
  s = validRow(D.Make.quest({ quest = q, state = "turnin" }), "turnin without npc"); check(s.text == "Turn in {q:CLUCK!}" and not s.npc, "turnin without npc")
  s = validRow(D.Make.quest({ quest = q, state = "complete" }), "complete"); check(s.done.type == "quest" and s.done.state == "complete", "complete step")
  s = validRow(D.Make.quest({ quest = { id = 7, title = "Kobold Camp Cleanup" }, state = "objective" }), "objective")
  check(s.done.type == "objective" and s.done.quest == 7 and s.done.index == nil and s.text == "Complete {q:Kobold Camp Cleanup}", "objective step (all)")
  s = validRow(D.Make.quest({ quest = { id = 7, title = "Kobold Camp Cleanup" }, state = "objective", index = 1, objective = "Kobold Vermin slain" }), "objective 1")
  check(s.done.index == 1 and s.text == "{q:Kobold Camp Cleanup}: Kobold Vermin slain", "objective step (one)")
  s = validRow(D.Make.quest({ quest = { id = 9 } }), "quest without title"); check(s.text == "Accept {q:quest 9}", "quest without a title")

  local feed = { id = 11109, name = "Special Chicken Feed" }
  s = validRow(D.Make.item({ item = feed, mode = "buy", count = 2, npc = { id = 233, name = "Farmer Saldean" }, pos = POS }), "buy")
  check(s.text == "Buy 2 {i:Special Chicken Feed} from {n:Farmer Saldean}" and s.done.type == "buy" and s.done.id == 11109 and s.done.count == 2 and s.npc.id == 233 and s.item.id == 11109, "buy step")
  s = validRow(D.Make.item({ item = feed }), "have"); check(s.text == "Get {i:Special Chicken Feed}" and s.done.type == "item" and s.done.count == 1, "have step")
  s = validRow(D.Make.item({ item = feed, mode = "loot", object = { id = 161513, name = "Farm Chicken Egg" } }), "loot")
  check(s.done.type == "loot" and s.object.id == 161513 and s.text == "Loot {i:Special Chicken Feed} from {n:Farm Chicken Egg}", "loot step")
  s = validRow(D.Make.item({ item = feed, mode = "use" }), "use"); check(s.done.type == "use" and s.done.item == 11109 and s.done.count == nil and s.text == "Use {i:Special Chicken Feed}", "use step")
  s = validRow(D.Make.item({ item = feed, mode = "equip" }), "equip"); check(s.done.type == "equip" and s.done.item == 11109, "equip step")

  s = validRow(D.Make.emote({ token = "CHEER", unit = { id = 620, name = "Chicken", hostile = true }, pos = POS }), "emote")
  check(s.done.type == "emote" and s.done.emote == "CHEER" and s.done.npc == 620 and s.macro == "/targetexact Chicken\n/cheer" and s.btn == "Cheer" and s.mob.id == 620 and s.icon == "emote"
    and s.text == "Type {q:/cheer} at {n:Chicken}", "emote step with its macro button")
  s = validRow(D.Make.emote({ token = "/dance" }), "emote alone"); check(s.macro == "/dance" and s.done.npc == nil and s.text == "Type {q:/dance}", "emote without a target")
  s = validRow(D.Make.emote({ token = "ROAR", unit = { id = 5, name = "Bear" } }), "emote not in the macro list"); check(s.macro == nil and s.btn == nil and s.done.emote == "ROAR", "no macro for a command that is not allowed")
  s = validRow(D.Make.emote({ token = "wave", unit = { id = 5, name = "Mr. O'Neil (x)" } }), "emote at an odd name"); check(s.macro == "/wave", "no /targetexact for a name a macro cannot carry")

  s = validRow(D.Make.note({ text = "Wait for the boat" }), "note"); check(s.done.type == "manual" and s.text == "Wait for the boat", "note step")
  validRow(D.Make.note(), "empty note")
  s = validRow(D.Make.flight({ node = { id = 2, name = "Stormwind, Elwynn" } }), "flight"); check(s.done.type == "flight" and s.done.node == 2 and s.text == "Fly to {n:Stormwind, Elwynn}", "flight step")
  validRow(D.Make.flight({}), "flight without node")
  s = validRow(D.Make.home({ npc = { id = 295, name = "Innkeeper Farley" } }), "home"); check(s.done.type == "home" and s.text == "Set your hearthstone at {n:Innkeeper Farley}", "home step")
  s = validRow(D.Make.area({ pos = { map = 1429, x = 1, y = 1 }, place = "Elwynn Forest" }), "area"); check(s.done.type == "area" and s.done.map == 1429 and not s.at and s.text == "Go to {n:Elwynn Forest}", "area step")
  check(D.Make.section({ name = "Buy the feed" }).kind == "section", "section row")
end

-- guide -> draft -> guide: the built-in guides come back the same
do
  for _, file in ipairs({ "Chicken.lua", "Northshire.lua", "Demo.lua" }) do
    local before = #GF.Library.order
    dofile("OpenGuide/Games/Forever/Guides/" .. file)
    local g = GF.Library.builtin[GF.Library.order[before + 1]]
    local d = D.FromGuide(g)
    local back = D.Compile(d)
    check(G.Validate(back), file .. " compiles to a valid guide")
    check(#back.steps == #g.steps, file .. " keeps its steps")
    -- a guide without a faction means both; a one-goal list without name / act is the same as a single done
    local want = D.Copy(g)
    if want.faction == "both" then want.faction = nil end
    for _, s in ipairs(want.steps) do
      if s.goals and #s.goals == 1 and not s.goals[1].name and not s.goals[1].act then s.done, s.goals = s.goals[1], nil end
    end
    check(same(back, want), file .. " round trip is the same guide")
    -- the draft shares nothing with the guide (Chicken.lua uses one table for every spot)
    for _, row in ipairs(d.rows) do if row.at then row.at.x = 1 end end
    check(g.steps[1].at == nil or g.steps[1].at.x ~= 1, file .. ": editing the draft leaves the guide alone")
    local secs = G.Sections(g)
    local bars = 0
    for _, row in ipairs(d.rows) do if row.kind == "section" then bars = bars + 1 end end
    check(bars == (g.steps[1].section and #secs or #secs - 1), file .. ": one bar per named section")
  end
  GF.Library.builtin, GF.Library.order = {}, {}
end

-- compile: sections, goals, empty fields
do
  local d = D.New("me", "t-1")
  d.title = "T"
  d.rows = {
    { kind = "step", text = "a", goals = {} },
    { kind = "section", name = "Two" },
    { kind = "section", name = "Three" },
    { kind = "step", text = "b", note = "", btn = "", macro = "", npc = { name = "" }, goals = { { type = "kill", npc = 6, count = 3 } } },
    { kind = "step", text = "c", goals = { { type = "kill", npc = 6, count = 3, name = "Kobold" } } },
    { kind = "step", text = "d", goals = { { type = "kill", npc = 6 }, { type = "item", id = 5, count = 2, act = "Get it" } } },
    { kind = "section", name = "Empty" },
  }
  local g, stepOf, rowOf = D.Compile(d)
  do local ok, err = G.Validate(g); check(ok, "compiled guide valid: " .. tostring(err)) end
  check(#g.steps == 4 and g.steps[1].section == nil and g.steps[2].section == "Three" and g.steps[3].section == nil, "a bar names the next step; the last of two bars wins; a bar with no step is dropped")
  check(g.steps[1].done == nil and g.steps[1].goals == nil, "no goal = no done")
  check(g.steps[2].done and g.steps[2].done.count == 3 and g.steps[2].note == nil and g.steps[2].btn == nil and g.steps[2].macro == nil and g.steps[2].npc == nil, "empty strings are left out")
  check(g.steps[3].goals and #g.steps[3].goals == 1 and g.steps[3].goals[1].name == "Kobold" and g.steps[3].done == nil, "one goal with a name stays a goal list")
  check(#g.steps[4].goals == 2 and g.steps[4].goals[2].act == "Get it", "two goals")
  check(stepOf[1] == 1 and stepOf[4] == 2 and stepOf[2] == nil and rowOf[4] == 6, "row <-> step numbers")
  check(g.faction == nil and g.author == "me" and g.v == 1 and g.id == "t-1", "guide header")
  local nums, count = D.Numbers(d); check(count == 4 and nums[6] == 4 and nums[3] == nil, "step numbers")
  local code = GF.Share.Encode(g)
  local back = code and GF.Share.Decode(code)
  check(back and same(back, g), "share code round trip of a compiled draft")
  -- fields of another type do not leak into the guide
  local s = D.CompileStep({ kind = "step", text = "x", goals = { { type = "talk", npc = 5, count = 9, bogus = 1 } } })
  check(s.done.count == nil and s.done.bogus == nil and G.ValidateStep(s, 1), "only the type's own fields are written")
end

-- errors: listed per row, the first one named with its step number
do
  local d = D.New("me", "e-1")
  local errs, count = D.Errors(d)
  check(count == 1 and errs[0] == "give the guide a title", "empty draft: title first")
  d.title = "E"
  errs, count = D.Errors(d); check(count == 1 and errs[0] == "add a step first", "no steps")
  d.rows = {
    { kind = "section", name = "" },
    { kind = "step", text = "ok", goals = { { type = "manual" } } },
    { kind = "step", text = "", goals = {} },
    { kind = "step", text = "kill", goals = { { type = "kill" } } },
    { kind = "step", text = "macro", macro = "/run x()", goals = {} },
    { kind = "step", text = "two", goals = { { type = "manual" }, { type = "talk", npc = 1 } } },
    { kind = "step", text = "pipe |cffff0000", goals = {} },
  }
  errs, count = D.Errors(d)
  check(count == 6 and errs[1] == "section needs a name" and errs[2] == nil and errs[3]:find("text missing") and errs[4]:find("kill needs npc") and errs[5]:find("macro not allowed")
    and errs[6]:find("manual cannot be a goal") and errs[7]:find("'|' is not allowed") and errs[0] == nil, "one message per bad row")
  local ok, err, row = D.Check(d)
  check(not ok and row == 1 and err == "section needs a name", "check: first problem")
  d.rows[1].name = "S"
  ok, err, row = D.Check(d); check(not ok and row == 3 and err:find("^step 2: text missing"), "check names the step: " .. tostring(err))
  d.rows = { { kind = "step", text = "ok", goals = { { type = "manual" } } } }
  local g; ok, g = D.Check(d); check(ok and G.Validate(g) and g.steps[1].done.type == "manual", "a clean draft checks out")
  d.title = string.rep("x", 100); ok, err, row = D.Check(d); check(not ok and row == 0 and err:find("title"), "guide-level problem: " .. tostring(err))
  d.title = "E"; d.faction = "Pirates"; ok, err, row = D.Check(d); check(not ok and row == 0 and err == "bad faction", "bad faction")
  d.faction = "Horde"; ok, g = D.Check(d); check(ok and g.faction == "Horde", "faction kept")
  d.rows[1].fn = function() end; ok, g = D.Check(d); check(ok and g.steps[1].fn == nil, "nothing but the known fields reaches the guide")
end

-- list edits
do
  local d = D.New("me", "l-1")
  local function names() local t = {}; for i, r in ipairs(d.rows) do t[i] = r.text or ("#" .. r.name) end; return table.concat(t, " ") end
  check(D.Insert(d, { kind = "step", text = "a" }) == 1, "insert into an empty list")
  check(D.Insert(d, { kind = "step", text = "c" }, 1) == 2 and D.Insert(d, { kind = "step", text = "b" }, 1) == 2 and names() == "a b c", "insert after the selection")
  check(D.Insert(d, { kind = "section", name = "S" }, 0) == 1 and names() == "#S a b c", "insert at the top")
  check(D.Insert(d, { kind = "step", text = "z" }, 99) == 5 and names() == "#S a b c z", "insert past the end = at the end")
  check(D.Move(d, 2, 1) == 3 and names() == "#S b a c z", "move down")
  check(D.Move(d, 3, -1) == 2 and names() == "#S a b c z", "move up")
  check(D.Move(d, 1, -1) == 1 and D.Move(d, 5, 1) == 5 and names() == "#S a b c z", "moves stop at the ends")
  check(D.Move(d, 2, -1) == 1 and names() == "a #S b c z", "a step moves over a section bar")
  d.rows[3].goals = { { type = "kill", npc = 6 } }
  check(D.Duplicate(d, 3) == 4 and names() == "a #S b b c z", "duplicate")
  d.rows[4].goals[1].npc = 7; check(d.rows[3].goals[1].npc == 6, "the copy is its own table")
  check(D.Remove(d, 4) == 4 and names() == "a #S b c z", "remove selects the next row")
  check(D.Remove(d, 5) == 4 and names() == "a #S b c", "remove the last row selects the one before")
  check(D.Remove(d, 9) == 9 and #d.rows == 4, "remove nothing")
  D.Remove(d, 1); D.Remove(d, 1); D.Remove(d, 1); check(D.Remove(d, 1) == nil and #d.rows == 0, "remove the only row")
end

-- field edits
do
  local goal = { type = "kill" }
  D.SetField(goal, "npc", " 620 "); D.SetField(goal, "count", "10"); check(goal.npc == 620 and goal.count == 10, "numbers from text")
  D.SetField(goal, "count", "abc"); check(goal.count == nil, "not a number = empty")
  D.SetField(goal, "count", ""); check(goal.count == nil, "empty = nil")
  check(not D.SetField(goal, "spell", "5") and goal.spell == nil, "a field of another type is refused")
  D.SetField(goal, "name", "Chicken"); D.SetField(goal, "act", ""); check(goal.name == "Chicken" and goal.act == nil, "name / act")
  D.SetType(goal, "talk"); check(goal.type == "talk" and goal.npc == 620 and goal.count == nil and goal.name == "Chicken", "type change keeps shared fields and the name")
  D.SetType(goal, "quest"); check(goal.state == "accept" and goal.npc == nil, "quest starts as accept")
  D.SetField(goal, "state", "turnin"); check(goal.state == "turnin", "quest state")
  D.SetType(goal, "emote"); D.SetField(goal, "emote", " /cheer "); check(goal.emote == "CHEER", "emote token from a typed command")
  D.SetType(goal, "item"); D.SetField(goal, "id", 5); D.SetType(goal, "buy"); check(goal.id == 5, "item -> buy keeps the id")
  D.SetType(goal, "nonsense"); check(goal.type == "buy", "unknown type ignored")

  local row = { kind = "step", text = "x", goals = { { type = "manual" } } }
  check(D.AddGoal(row, { type = "kill", npc = 1 }) == 1 and #row.goals == 1 and row.goals[1].type == "kill", "a lone Next button is replaced by the first real goal")
  for k = 2, 8 do check(D.AddGoal(row, { type = "kill", npc = k }) == k, "goal " .. k) end
  check(D.AddGoal(row, { type = "kill", npc = 9 }) == nil and #row.goals == 8, "8 goals at most")
  check(G.ValidateStep(D.CompileStep(row), 1), "8 goals valid")
  check(D.RemoveGoal(row, 8) == 7 and #row.goals == 7 and D.RemoveGoal(row, 1) == 1 and row.goals[1].npc == 2, "remove goals")

  D.SetTarget(row, "npc", "id", "233"); D.SetTarget(row, "npc", "name", "Farmer Saldean"); D.SetTarget(row, "npc", "act", "Buy {i:Feed}")
  check(row.npc.id == 233 and row.npc.name == "Farmer Saldean" and row.npc.act == "Buy {i:Feed}", "target fields")
  D.SetTarget(row, "npc", "id", ""); D.SetTarget(row, "npc", "name", ""); D.SetTarget(row, "npc", "act", ""); check(row.npc == nil, "an empty target is no target")

  local d = D.New("me", "f-1")
  D.SetTags(d, " pet, alliance ,, a|b "); check(#d.tags == 3 and d.tags[1] == "pet" and d.tags[2] == "alliance" and d.tags[3] == "ab" and D.TagText(d) == "pet, alliance, ab", "tags from text")
  D.SetTags(d, "1,2,3,4,5,6,7,8,9,10"); check(#d.tags == 8, "8 tags at most")
  D.SetTags(d, ""); check(d.tags == nil and D.TagText(d) == "", "no tags")
  check(D.GoalText({ type = "kill", npc = 6, count = 10 }) == "Kill 6 x10" and D.GoalText({ type = "quest", id = 783, state = "turnin" }) == "Quest 783 Turn in", "goal text")
end

-- record: a play session becomes a short list of steps
do
  local d = D.New("me", "rec-1"); d.title = "Recorded"
  local st = {}
  local saldean, chicken = { id = 233, name = "Farmer Saldean" }, { id = 620, name = "Chicken", hostile = true }
  local feed, egg = { id = 11109, name = "Special Chicken Feed" }, { id = 11110, name = "Chicken Egg" }
  local function rec(f) f.pos = f.pos or POS; return D.Record(d, f, st) end
  check(rec({ kind = "area", pos = { map = 1436, x = 50, y = 50 }, place = "Westfall" }) == nil and #d.rows == 0, "the zone the recording starts in is no step")
  local i, what = rec({ kind = "buy", item = feed, count = 1, npc = saldean, t = 10 })
  check(i == 1 and what == "added" and d.rows[1].goals[1].type == "buy" and d.rows[1].text == "Buy {i:Special Chicken Feed} from {n:Farmer Saldean}", "buy recorded")
  i, what = rec({ kind = "buy", item = feed, count = 2, npc = saldean, t = 11 })
  check(i == 1 and what == "count" and #d.rows == 1 and d.rows[1].goals[1].count == 3 and d.rows[1].text == "Buy 3 {i:Special Chicken Feed} from {n:Farmer Saldean}", "buying more of it grows the count")
  for _ = 1, 10 do rec({ kind = "emote", token = "CHICKEN", npc = chicken, t = 20 }) end
  check(#d.rows == 2 and d.rows[2].goals[1].emote == "CHICKEN" and d.rows[2].macro == "/targetexact Chicken\n/chicken", "ten /chicken = one step")
  check(rec({ kind = "emote", token = "DANCE", t = 21 }) == nil, "an emote at nobody is not recorded")
  rec({ kind = "accept", quest = { id = 3861, title = "CLUCK!" }, npc = chicken, t = 30 })
  check(#d.rows == 3 and d.rows[3].text == "Accept {q:CLUCK!} from {n:Chicken}", "accept recorded")
  check(rec({ kind = "accept", quest = { id = 3861, title = "CLUCK!" }, npc = chicken, t = 31 }) == nil and #d.rows == 3, "the same accept is not recorded twice")
  rec({ kind = "emote", token = "CHEER", npc = chicken, t = 40 })
  rec({ kind = "emote", token = "CHICKEN", npc = chicken, t = 41 })
  check(#d.rows == 5, "another emote, then the first again = two steps")
  check(rec({ kind = "loot", item = { id = 4604, name = "Forest Mushroom Cap" }, count = 1, t = 45 }) == nil, "plain loot is noise")
  rec({ kind = "turnin", quest = { id = 3861, title = "CLUCK!" }, npc = chicken, t = 50 })
  check(#d.rows == 6 and d.rows[6].goals[1].state == "turnin", "turn-in recorded")
  check(rec({ kind = "loot", item = { id = 1, name = "Reward" }, questItem = true, count = 1, t = 51 }) == nil, "the quest's reward is not loot")
  check(rec({ kind = "complete", quest = { id = 3861, title = "CLUCK!" }, t = 52 }) == nil, "no objective step after the turn-in")
  rec({ kind = "loot", item = egg, count = 1, object = { id = 161513, name = "Farm Chicken Egg" }, t = 60 })
  check(#d.rows == 7 and d.rows[7].goals[1].type == "loot" and d.rows[7].object.id == 161513 and d.rows[7].text == "Loot {i:Chicken Egg} from {n:Farm Chicken Egg}", "loot from a world object recorded")
  rec({ kind = "use", item = egg, t = 70 }); rec({ kind = "use", item = egg, t = 71 })
  check(#d.rows == 8 and d.rows[8].goals[1].type == "use", "use recorded once")
  -- kills for a quest: the objective, once, when the quest becomes complete; quest items count up
  rec({ kind = "accept", quest = { id = 7, title = "Kobold Camp Cleanup" }, npc = { id = 197, name = "Marshal McBride" }, t = 80 })
  check(rec({ kind = "loot", item = { id = 2, name = "Letter" }, questItem = true, count = 1, t = 81 }) == nil, "an item the quest giver hands over is not loot")
  rec({ kind = "loot", item = { id = 750, name = "Tough Wolf Meat" }, questItem = true, count = 1, t = 85 })
  rec({ kind = "loot", item = { id = 750, name = "Tough Wolf Meat" }, questItem = true, count = 2, t = 86 })
  check(#d.rows == 10 and d.rows[10].goals[1].count == 3 and d.rows[10].text == "Loot 3 {i:Tough Wolf Meat}", "quest items add up")
  d.rows[10].text = "Get the meat"; d.rows[10].auto = nil
  rec({ kind = "loot", item = { id = 750, name = "Tough Wolf Meat" }, questItem = true, count = 1, t = 87 })
  check(d.rows[10].goals[1].count == 4 and d.rows[10].text == "Get the meat", "a text the author wrote is not rewritten")
  rec({ kind = "complete", quest = { id = 7, title = "Kobold Camp Cleanup" }, t = 90 })
  rec({ kind = "complete", quest = { id = 7, title = "Kobold Camp Cleanup" }, t = 91 })
  check(#d.rows == 11 and d.rows[11].goals[1].type == "objective" and d.rows[11].goals[1].quest == 7 and d.rows[11].text == "Complete {q:Kobold Camp Cleanup}", "quest complete = one objective step")
  -- the last item fills the quest: the client says "complete" just before the bags change, the loot step still goes first
  rec({ kind = "accept", quest = { id = 33, title = "Wolves Across the Border" }, t = 92 })
  rec({ kind = "complete", quest = { id = 33, title = "Wolves Across the Border" }, t = 95 })
  local at = rec({ kind = "loot", item = { id = 751, name = "Wolf Pelt" }, questItem = true, count = 8, t = 95.2 })
  check(#d.rows == 14 and at == 13 and d.rows[13].goals[1].type == "loot" and d.rows[14].goals[1].type == "objective", "loot that completes a quest is listed before the objective step")
  table.remove(d.rows); table.remove(d.rows); table.remove(d.rows)
  -- ... and when some of it was looted before, the last pickup joins that step (loot 3, then 5 more fill the quest)
  rec({ kind = "accept", quest = { id = 34, title = "Pelts" }, t = 200 })
  rec({ kind = "loot", item = { id = 751, name = "Wolf Pelt" }, questItem = true, count = 3, t = 205 })
  rec({ kind = "complete", quest = { id = 34, title = "Pelts" }, t = 210 })
  at, what = rec({ kind = "loot", item = { id = 751, name = "Wolf Pelt" }, questItem = true, count = 5, t = 210.3 })
  check(#d.rows == 14 and at == 13 and what == "count" and d.rows[13].goals[1].count == 8 and d.rows[13].text == "Loot 8 {i:Wolf Pelt}" and d.rows[14].goals[1].type == "objective",
    "the pickup that completes a quest joins the earlier loot step: one Loot 8 before the objective")
  rec({ kind = "loot", item = { id = 751, name = "Wolf Pelt" }, questItem = true, count = 1, t = 230 })
  check(#d.rows == 15 and d.rows[15].goals[1].type == "loot", "later loot of it is a step of its own")
  for _ = 1, 4 do table.remove(d.rows) end
  -- travel
  rec({ kind = "flight", node = { id = 2, name = "Stormwind" }, npc = { id = 523, name = "Thor" }, t = 100 })
  check(rec({ kind = "area", pos = { map = 1429, x = 1, y = 1 }, place = "Elwynn Forest", taxi = true, t = 101 }) == nil, "zones under a flight are not steps")
  check(rec({ kind = "area", pos = { map = 1453, x = 1, y = 1 }, place = "Stormwind City", taxi = true, t = 102 }) == nil and #d.rows == 12, "still flying")
  check(rec({ kind = "area", pos = { map = 1453, x = 2, y = 2 }, place = "Stormwind City", t = 103 }) == nil, "landing in the zone the flight ended in is no step")
  rec({ kind = "area", pos = { map = 1429, x = 1, y = 1 }, place = "Elwynn Forest", t = 110 })
  check(#d.rows == 13 and d.rows[13].goals[1].type == "area" and d.rows[13].goals[1].map == 1429 and d.rows[13].at == nil, "walking into a zone recorded")
  rec({ kind = "area", pos = { map = 1436, x = 1, y = 1 }, place = "Westfall", t = 120 })
  check(#d.rows == 13 and d.rows[13].goals[1].map == 1436 and d.rows[13].text == "Go to {n:Westfall}", "passing through: the last zone step is replaced")
  rec({ kind = "home", npc = { id = 295, name = "Innkeeper Farley" }, t = 130 }); rec({ kind = "home", t = 131 })
  check(#d.rows == 14 and d.rows[14].goals[1].type == "home", "hearth recorded once")
  check(rec({ kind = "nonsense" }) == nil and rec({ kind = "loot" }) == nil and rec({ kind = "accept" }) == nil, "unknown / empty facts ignored")
  -- the whole recording is a valid guide and survives the share code
  local ok, g = D.Check(d)
  check(ok, "recorded draft is valid: " .. tostring(g))
  local code = ok and GF.Share.Encode(g)
  local back = code and GF.Share.Decode(code)
  check(back and same(back, g) and #back.steps == 14, "recorded guide survives export + import")
  for _, row in ipairs(d.rows) do check(row.at == nil or (row.at.map and row.at.x == 55.9), "recorded steps carry the spot") end
end

-- sections as tabs
do
  local function mk(spec) -- "a b #S c d #T" -> rows
    local d = D.New("me", "tab-1"); d.title = "T"
    for w in spec:gmatch("%S+") do
      if w:sub(1, 1) == "#" then d.rows[#d.rows + 1] = { kind = "section", name = w:sub(2) } else d.rows[#d.rows + 1] = { kind = "step", text = w, goals = {} } end
    end
    return d
  end
  local function show(d) local t = {}; for i, r in ipairs(d.rows) do t[i] = r.text or ("#" .. r.name) end; return table.concat(t, " ") end
  local d = mk("a b #S c d #T")
  local tabs = D.Tabs(d)
  check(#tabs == 3 and tabs[1].row == 0 and #tabs[1].steps == 2 and tabs[2].name == "S" and tabs[2].steps[2] == 5 and tabs[3].name == "T" and #tabs[3].steps == 0 and tabs[3].last == 6, "tabs: the unnamed first one, S, the empty T")
  check(#D.Tabs(mk("")) == 1 and D.Tabs(mk(""))[1].row == 0 and D.Tabs(mk(""))[1].last == 0, "an empty draft has one tab")
  check(#D.Tabs(mk("#S a")) == 1 and D.Tabs(mk("#S a"))[1].name == "S", "a draft that starts with a section has no unnamed tab")
  check(D.TabOf(d, 1) == 1 and D.TabOf(d, 3) == 2 and D.TabOf(d, 5) == 2 and D.TabOf(d, 6) == 3, "the tab of a row")
  check(D.AddStep(d, 1, { kind = "step", text = "x" }) == 3 and show(d) == "a b x #S c d #T", "a new step goes to the end of its tab")
  check(D.AddStep(d, 3, { kind = "step", text = "y" }) == 8 and show(d) == "a b x #S c d #T y", "... of an empty tab too")
  check(D.AddSection(d, "U") == 4 and show(d) == "a b x #S c d #T y #U", "a new section is the last tab")
  -- reorder inside a tab, move to another
  check(D.MoveStep(d, 1, 1, 3) == 3 and show(d) == "b x a #S c d #T y #U", "drag the first step to the end of its tab")
  check(D.MoveStep(d, 3, 1, 1) == 1 and show(d) == "a b x #S c d #T y #U", "drag it back to the top")
  check(D.MoveStep(d, 2, 1, 2) == 2 and show(d) == "a b x #S c d #T y #U", "dropping a step where it is changes nothing")
  check(D.MoveStep(d, 2, 2) == 6 and show(d) == "a x #S c d b #T y #U", "move to another section = its last step")
  check(D.MoveStep(d, 6, 4) == 9 and show(d) == "a x #S c d #T y #U b", "move into an empty section")
  check(D.MoveStep(d, 3, 1) == 3 and show(d) == "a x #S c d #T y #U b", "a section row is not a step: nothing moves")
  check(D.MoveStep(d, 4, 2, 2) == 5 and show(d) == "a x #S d c #T y #U b", "swap two steps of a tab")
  -- rename
  D.RenameSection(d, 2, "Two"); check(d.rows[3].name == "Two", "rename a section")
  local e = mk("a b #S c"); D.RenameSection(e, 1, "Start"); check(show(e) == "#Start a b #S c", "naming the unnamed tab makes it a section")
  -- delete a section
  e = mk("a b #S c d #T e"); check(D.RemoveSection(e, 2) == 2 and show(e) == "a b #T e", "delete a section with its steps")
  e = mk("a b #S c d #T e"); check(D.RemoveSection(e, 2, 3) == 2 and show(e) == "a b #T e c d", "delete a section, its steps go to the end of the next one")
  e = mk("a b #S c d #T e"); check(D.RemoveSection(e, 2, 1) == 1 and show(e) == "a b c d #T e", "... or of the one before")
  e = mk("a b #S c d #T e"); check(D.RemoveSection(e, 3, 2) == 2 and show(e) == "a b #S c d e", "delete the last section, steps to the one before")
  e = mk("a b #S c"); check(D.RemoveSection(e, 1, 2) == 1 and show(e) == "#S c a b", "delete the unnamed tab, steps to the section")
  e = mk("a b #S c"); check(D.RemoveSection(e, 1) == 1 and show(e) == "#S c", "delete the unnamed tab and its steps")
  e = mk("#S a #T"); check(D.RemoveSection(e, 2, 1) == 1 and show(e) == "#S a", "delete an empty section")
  e = mk("#S a"); check(D.RemoveSection(e, 1) == 1 and show(e) == "" and #D.Tabs(e) == 1, "delete the only section: an empty guide is left")
  e = mk("#S a"); check(D.RemoveSection(e, 1, 1) == 1 and show(e) == "", "moving to itself is deleting")
  e = mk("#S a"); check(D.RemoveSection(e, 5) == 1 and show(e) == "#S a", "no such tab")
  -- drop position from the cursor (screen y grows upwards)
  local mids = { 500, 460, 420 }
  check(D.DropIndex(mids, 600) == 1 and D.DropIndex(mids, 480) == 2 and D.DropIndex(mids, 430) == 3 and D.DropIndex(mids, 100) == 4 and D.DropIndex({}, 5) == 1, "drop index")
end

-- tags: typing, suggestions, markup, and what they fill in
do
  local T = GF.Tags
  T.AddData("item", "Turtle Scale\t8167\nTurtle Scale Breastplate\t8189\nThick Leather\t4304\nSpecial Chicken Feed\t11109\nBig Turtle Egg\t99\nSturdy Wand\t98")
  T.AddData("creature", "Chicken\t620\t40\nFarmer Saldean\t233\t40\nKobold Vermin\t6\t12")
  T.AddData("quest", "A Threat Within\t783\t12\nCLUCK!\t3861\t40\nThe People's Militia\t12\t40\nThe People's Militia\t13\t40")
  T.AddData("zone", "Elwynn Forest\t12\nWestfall\t40\nSaldean's Farm\t916")
  T.AddData("spell", "Guardian Pants\t7147")
  -- the query under the cursor
  local q = T.Query("Buy 240 !", 9); check(q and q.from == 9 and q.kind == nil and q.word == "", "a bare ! asks for the kind")
  q = T.Query("Buy 240 !it"); check(q and q.word == "it" and #T.KindsFor(q.word) == 1 and T.KindsFor(q.word)[1] == "item", "!it -> item")
  check(#T.KindsFor("") == #T.KINDS and #T.KindsFor("x") == 0 and T.Query("Buy !xyz") == nil, "kinds for a prefix")
  q = T.Query("Buy 240 !item: Tur"); check(q and q.kind == "item" and q.query == "Tur" and q.from == 9, "!item: Tur")
  q = T.Query("Buy 240 !item:"); check(q and q.kind == "item" and q.query == "", "right after the colon")
  q = T.Query("Buy 240 !item tur"); check(q and q.kind == "item" and q.query == "tur", "a space instead of the colon")
  q = T.Query("Buy !item: Turtle Scale from !npc: Far"); check(q and q.kind == "npc" and q.query == "Far", "the tag the cursor is in")
  q = T.Query("Buy !item: Turtle Scale from !npc: Far", 12); check(q and q.kind == "item" and q.query == "T", "... by cursor position")
  check(T.Query("Wow! that") == nil and T.Query("no tag here") == nil and T.Query("a!item: x") == nil and T.Query("!item: " .. string.rep("x", 60)) == nil, "not a tag")
  -- suggestions
  local r = T.Search("item", "tur", 8)
  check(#r == 4 and r[1].name == "Turtle Scale" and r[1].id == 8167 and r[2].name == "Turtle Scale Breastplate" and r[3].name == "Big Turtle Egg" and r[4].name == "Sturdy Wand", "starts with, then a word starts with, then contains")
  check(#T.Search("item", "TURTLE SCALE B") == 1 and #T.Search("item", "zzz") == 0 and #T.Search("item", "") == 0 and #T.Search("nonsense", "a") == 0, "case, no match, empty query, unknown kind")
  check(#T.Search("item", "t", 2) == 2, "the limit")
  check(#T.Search("item", "8167") == 0 and #T.Search("item", "\t") == 0, "ids are not searched")
  r = T.Search("npc", "chi"); check(#r == 1 and r[1].id == 620 and r[1].hint == "Westfall", "npcs and mobs come from the creatures, with their zone")
  check(T.Search("mob", "kob")[1].id == 6 and T.Search("mob", "kob")[1].hint == "Elwynn Forest", "mob")
  r = T.Search("quest", "people"); check(#r == 2 and r[1].id == 12 and r[2].id == 13, "two quests of one name are both offered")
  r = T.Search("quest", "", 8, { { id = 7, name = "Kobold Camp Cleanup", hint = "in your log" } })
  check(#r == 1 and r[1].mine and r[1].hint == "in your log", "what the game offers shows without typing")
  r = T.Search("quest", "c", 8, { { id = 3861, name = "CLUCK!", hint = "in your log" }, { id = 7, name = "Kobold Camp Cleanup" } })
  check(r[1].id == 3861 and r[1].mine and r[2].id == 7 and #r == 2, "the game's own first, and not twice: " .. #r)
  check(T.Find("item", "Turtle Scale").id == 8167 and T.Find("item", "Turtle") == nil and T.Find("zone", "Saldean's Farm").id == 916 and T.ZoneName(40) == "Westfall", "exact name -> id")
  -- completing
  local text, cur = T.CompleteKind("Buy 240 !it", 11, T.Query("Buy 240 !it"), "item"); check(text == "Buy 240 !item: " and cur == 15, "pick the kind")
  text, cur = T.Complete("Buy 240 !item: Tur", 18, T.Query("Buy 240 !item: Tur"), "Turtle Scale"); check(text == "Buy 240 !item: Turtle Scale" and cur == #text, "pick the name")
  text, cur = T.Complete("Buy !item: Tur from here", 14, T.Query("Buy !item: Tur from here", 14), "Turtle Scale"); check(text == "Buy !item: Turtle Scale from here" and cur == 23, "pick in the middle of a text: " .. text)
  -- tags <-> markup
  local refs = { { kind = "item", id = 8167, name = "Turtle Scale" }, { kind = "item", id = 8189, name = "Turtle Scale Breastplate" }, { kind = "npc", id = 233, name = "Farmer Saldean" }, { kind = "quest", id = 3861, name = "CLUCK!" } }
  local used, open
  text, used, open = T.FromEdit("Buy 240 !item: Turtle Scale from !npc: Farmer Saldean", refs)
  check(text == "Buy 240 {i:Turtle Scale} from {n:Farmer Saldean}" and #used == 2 and used[1].id == 8167 and used[1].count == 240 and used[2].id == 233 and used[2].count == nil and #open == 0, "tags -> markup: " .. text)
  text, used = T.FromEdit("Make a !item: Turtle Scale Breastplate now", refs); check(text == "Make a {i:Turtle Scale Breastplate} now" and used[1].id == 8189, "the longest known name wins")
  text, used, open = T.FromEdit("Buy !item: Something Else", refs); check(text == "Buy !item: Something Else" and #used == 0 and #open == 1 and open[1] == "item", "a tag that names nothing known stays and is reported")
  text, used = T.FromEdit("Turn in !quest:CLUCK!, then !ITEM: turtle scale", refs); check(text == "Turn in {q:CLUCK!}, then {i:Turtle Scale}" and #used == 2, "no space, other case: " .. text)
  text = T.FromEdit("Type {q:/chicken} | now", refs); check(text == "Type {q:/chicken}  now", "markup typed by hand passes, a | does not")
  check(T.ToEdit("Buy 240 {i:Turtle Scale} from {n:Farmer Saldean}", refs) == "Buy 240 !item: Turtle Scale from !npc: Farmer Saldean", "markup -> tags")
  check(T.ToEdit("Type {q:/chicken} at a {n:Chicken}", refs) == "Type {q:/chicken} at a {n:Chicken}", "markup that names nothing known stays markup")
  for _, s in ipairs({ "Buy 240 {i:Turtle Scale} from {n:Farmer Saldean}", "Accept {q:CLUCK!}", "plain", "{q:/cheer} {d:detail}" }) do
    check(T.FromEdit(T.ToEdit(s, refs), refs) == s, "round trip: " .. s)
  end
  -- refs of a loaded step
  local row = D.FromGuide({ steps = { { text = "Accept {q:CLUCK!} from the friendly {n:Chicken}", npc = { id = 620, name = "Chicken" }, done = { type = "quest", id = 3861, state = "accept" } } } }).rows[1]
  local rr = T.RowRefs(row)
  check(#rr == 2 and T.ToEdit(row.text, rr) == "Accept !quest: CLUCK! from the friendly !npc: Chicken", "a loaded step shows its tags: " .. T.ToEdit(row.text, rr))
  check(T.FromEdit(T.ToEdit(row.text, rr), rr) == row.text, "... and compiles back to the same text")
  -- actions
  for _, a in ipairs(T.ACTIONS) do
    check(G.DONE[a.type] and (a.state == nil or G.QUEST_STATES[a.state]) and GF.Tracker == nil, "action " .. a.key .. " is a done type")
    local r2 = { kind = "step", text = "", goals = {} }
    check(T.SetAction(r2, a.key) and T.ActionOf(r2) == a.key and r2.text == a.verb, "set / read action " .. a.key)
  end
  for _, t in ipairs(D.TYPES) do
    local found = false
    for _, a in ipairs(T.ACTIONS) do found = found or a.type == t end
    check(found, "done type " .. t .. " has an action")
  end
  check(T.ActionOf({ goals = {} }) == "note" and T.ActionOf({ goals = { { type = "quest", id = 1, state = "complete" } } }) == "quest", "action of a step without a goal / a quest to complete")
  row = { kind = "step", text = "", goals = {}, fill = true }
  T.SetAction(row, "kill"); check(row.text == "Kill ", "the opening words")
  T.SetAction(row, "buy"); check(row.text == "Buy " and row.goals[1].type == "buy", "... follow the action while nothing else is written")
  row.text = "Buy things"; T.SetAction(row, "loot"); check(row.text == "Buy things" and row.goals[1].type == "loot", "a written text is left alone")
  -- the owner's examples: action + tags = the whole step
  local function step(action, edit, picks)
    local r2 = { kind = "step", text = "", goals = {}, fill = true }
    T.SetAction(r2, action)
    for _, p in ipairs(picks) do T.AddRef(r2, p[1], p[2], p[3]) end
    local left = T.SetEdit(r2, edit)
    local s = D.CompileStep(r2)
    local ok, err = G.ValidateStep(s, 1)
    check(ok, edit .. ": valid step (" .. tostring(err) .. ")")
    return s, left, r2
  end
  local s = step("buy", "Buy 240 !item: Turtle Scale", { { "item", 8167, "Turtle Scale" } })
  check(s.text == "Buy 240 {i:Turtle Scale}" and s.done.type == "buy" and s.done.id == 8167 and s.done.count == 240 and s.item.id == 8167 and s.item.name == "Turtle Scale", "Buy 240 !item: Turtle Scale")
  s = step("buy", "Buy !item: Special Chicken Feed from !npc: Farmer Saldean", { { "item", 11109, "Special Chicken Feed" }, { "npc", 233, "Farmer Saldean" } })
  check(s.done.id == 11109 and s.done.count == 1 and s.npc.id == 233 and s.text == "Buy {i:Special Chicken Feed} from {n:Farmer Saldean}", "buy from an NPC")
  s = step("learn", "Learn !spell: Guardian Pants", { { "spell", 7147, "Guardian Pants" } })
  check(s.done.type == "learn" and s.done.spell == 7147 and s.text == "Learn {i:Guardian Pants}", "Learn !spell: Guardian Pants")
  s = step("craft", "Craft 12 !spell: Guardian Pants", { { "spell", 7147, "Guardian Pants" } }); check(s.done.type == "cast" and s.done.spell == 7147 and s.done.count == 12, "craft 12")
  s = step("turnin", "Turn in !quest: CLUCK! to the !npc: Chicken", { { "quest", 3861, "CLUCK!" }, { "npc", 620, "Chicken" } })
  check(s.done.type == "quest" and s.done.state == "turnin" and s.done.id == 3861 and s.npc.id == 620, "turn in")
  s = step("accept", "Accept !quest: CLUCK!", { { "quest", 3861, "CLUCK!" } }); check(s.done.state == "accept" and s.done.id == 3861, "accept")
  s = step("quest", "Do !quest: A Threat Within: kill !mob: Kobold Vermin", { { "quest", 783, "A Threat Within" }, { "mob", 6, "Kobold Vermin" } })
  check(s.done.type == "objective" and s.done.quest == 783 and s.done.npc == 6 and s.mob.id == 6, "a quest's objective with its mob")
  s = step("kill", "Kill 10 !mob: Kobold Vermin", { { "mob", 6, "Kobold Vermin" } }); check(s.done.type == "kill" and s.done.npc == 6 and s.done.count == 10 and s.mob.name == "Kobold Vermin", "kill 10")
  s = step("talk", "Talk to !npc: Farmer Saldean", { { "npc", 233, "Farmer Saldean" } }); check(s.done.type == "talk" and s.done.npc == 233, "talk")
  s = step("emote", "Type /cheer at the !mob: Chicken", { { "mob", 620, "Chicken" } })
  check(s.done.type == "emote" and s.done.emote == "CHEER" and s.done.npc == 620 and s.macro == "/cheer" and s.btn == "Cheer", "emote: the command of the text, with its button")
  s = step("use", "Use the !item: Special Chicken Feed", { { "item", 11109, "Special Chicken Feed" } }); check(s.done.type == "use" and s.done.item == 11109, "use")
  s = step("open", "Open the !object: Farm Chicken Egg", { { "object", 161513, "Farm Chicken Egg" } }); check(s.done.type == "interact" and s.done.object == 161513 and s.object.id == 161513, "open an object")
  s = step("zone", "Go to !zone: Westfall", { { "zone", 40, "Westfall" } }); check(s.done.type == "area" and s.done.zone == 40 and s.text == "Go to {n:Westfall}", "enter a zone")
  s = step("note", "Wait for the boat", {}); check(s.done.type == "manual", "a note")
  local left
  s, left = step("note", "Buy !item: Unknown Thing", {}); check(#left == 1 and left[1] == "item" and s.text == "Buy !item: Unknown Thing", "a tag still to be picked is reported")
  -- a second tag of a kind is only a colour; a step whose goal was set by hand keeps it
  s = step("buy", "Buy !item: Turtle Scale and !item: Thick Leather", { { "item", 8167, "Turtle Scale" }, { "item", 4304, "Thick Leather" } })
  check(s.done.id == 8167 and s.item.id == 8167 and s.text == "Buy {i:Turtle Scale} and {i:Thick Leather}", "the first tag of a kind is the step's")
  local locked = D.FromGuide({ steps = { { text = "Buy {i:Special Chicken Feed}", item = { id = 11109, name = "Special Chicken Feed" }, done = { type = "item", id = 11109, count = 1 } } } }).rows[1]
  T.AddRef(locked, "item", 8167, "Turtle Scale"); T.RowRefs(locked)
  T.SetEdit(locked, "Buy 5 !item: Turtle Scale")
  check(locked.goals[1].type == "item" and locked.goals[1].id == 11109 and locked.goals[1].count == 1 and locked.text == "Buy 5 {i:Turtle Scale}", "a loaded step: the text changes, what finishes it does not")
end

-- the shipped tag database (OpenGuide_BuilderData, made by tools/make_tagdb.py) loads and finds the test guides' things
do
  local T = GF.Tags
  local toc = io.open("OpenGuide_BuilderData/OpenGuide_BuilderData.toc")
  check(toc ~= nil, "the builder data addon exists")
  if toc then
    local text = toc:read("*a"); toc:close()
    check(text:find("## LoadOnDemand: 1", 1, true) and text:find("## Dependencies: OpenGuide", 1, true), "it is load-on-demand and depends on the addon")
    for file in text:gmatch("\n([%w_]+%.lua)") do dofile("OpenGuide_BuilderData/" .. file) end
    for _, set in ipairs({ "quest", "item", "creature", "object", "zone", "spell" }) do check(T.HasData(set), "data set " .. set) end
    local function has(kind, query, id) for _, e in ipairs(T.Search(kind, query, 8)) do if e.id == id then return e end end end
    check(has("quest", "cluck", 3861) and has("quest", "a threat w", 783) and has("item", "special chicken", 11109) and has("item", "turtle scale", 8167), "quests and items")
    check(has("npc", "farmer sal", 233) and has("mob", "chicken", 620) and has("object", "farm chicken", 161513) and has("spell", "guardian pants", 7147), "npcs, mobs, objects, spells")
    local e = has("quest", "kobold camp", 7); check(e and e.hint == "Northshire Valley", "a quest's hint is its zone: " .. tostring(e and e.hint))
    e = T.Search("zone", "saldean")[1]; check(e and e.name == "Saldean's Farm", "zones")
    e = T.Search("npc", "innkeeper far")[1]; check(e and e.hint == "Innkeeper", "an NPC's hint is its title: " .. tostring(e and e.hint))
    local t0 = os.clock()
    for _ = 1, 50 do T.Search("item", "of the", 8); T.Search("item", "zzzz", 8); T.Search("npc", "gu", 8) end
    check(os.clock() - t0 < 2, "150 searches take " .. (os.clock() - t0) .. " s")
  end
end

print(("%d checks, %d failed"):format(n, fails))
os.exit(fails == 0 and 0 or 1)
