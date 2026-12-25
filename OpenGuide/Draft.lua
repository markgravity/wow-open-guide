-- Open Guide: the builder's draft (pure data, no frames). A draft is what the builder edits; Compile turns it into a guide
-- of the format in Guide.lua (docs/format.md), which is what gets validated, saved, exported and test-run.
--   draft = { id, title, author, desc, video, faction, minLevel, tags = { .. }, icon, rows = { row, .. } }
--   row   = { kind = "section", name = ".." }                       a section bar: names the steps below it
--           with part = "..": a new part of the guide starts here too (its name may be empty then)
--         | { kind = "step", text, note, icon, at, npc, mob, object, item, macro, btn, goals = { goal, .. }, auto = true }
--   goal  = { type = <a key of Guide.DONE>, <its fields>, name, act }   (no goal = a step the player ticks off)
-- `auto` = the text is still the one the builder wrote (a recorded "Buy 2 x" may be rewritten when the count grows).
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local D = {}
GF.Draft = D
local G = GF.Guide

-- ---------------------------------------------------------------------------------------------------------------------------
-- done types for the editor: order of the list, a short label, and their fields (key, label, kind: "n" number | "token" |
-- "state"; need = cannot go without). The validator in Guide.lua stays the judge; this only draws the right boxes.
D.TYPES = { "manual", "arrive", "quest", "objective", "kill", "talk", "item", "loot", "buy", "use", "equip", "emote", "target", "friendly",
  "interact", "area", "flight", "home", "level", "skill", "train", "learn", "cast", "aura" }
D.LABEL = { manual = "Next button", arrive = "Go to spot", quest = "Quest", objective = "Quest objective", kill = "Kill", talk = "Talk to",
  item = "Have item", loot = "Loot item", buy = "Buy item", use = "Use item", equip = "Equip item", emote = "Emote", target = "Target",
  friendly = "Befriend", interact = "Open object", area = "Enter area", flight = "Take flight", home = "Set hearth", level = "Reach level",
  skill = "Skill level", train = "Train rank", learn = "Learn spell", cast = "Cast spell", aura = "Have buff" }
D.HINT = { manual = "The player taps Next.", arrive = "Done on the step's spot (set it with Here).", quest = "Accepted, complete or turned in.",
  objective = "A quest's counter is full (no index = all of them).", kill = "Mobs seen dead or looted. For quest kills use Quest objective.",
  talk = "A window of that NPC opens.", item = "That many are in the bags.", loot = "That many looted since the step began.",
  buy = "That many bought from a vendor.", use = "The item was used.", equip = "The item is worn.", emote = "Your emote went out (at that NPC).",
  target = "That NPC is your target.", friendly = "The targeted NPC turned friendly.", interact = "A world object's window or loot opens.",
  area = "You are in that map / area.", flight = "You are on a flight (to that node).", home = "You set your hearthstone.",
  level = "Character level reached.", skill = "Profession skill reached.", train = "Profession rank trained (skill cap).",
  learn = "You know the spell / recipe.", cast = "You cast the spell.", aura = "The buff is on you." }
local N = "n"
D.FIELDS = {
  manual = {}, arrive = {},
  quest = { { "id", "Quest id", N, need = true }, { "state", "State", "state", need = true } },
  objective = { { "quest", "Quest id", N, need = true }, { "index", "Objective #", N }, { "npc", "Mob id", N } },
  kill = { { "npc", "Mob id", N, need = true }, { "count", "Count", N } },
  talk = { { "npc", "NPC id", N, need = true } },
  item = { { "id", "Item id", N, need = true }, { "count", "Count", N } },
  loot = { { "id", "Item id", N, need = true }, { "count", "Count", N } },
  buy = { { "id", "Item id", N, need = true }, { "count", "Count", N } },
  use = { { "item", "Item id", N, need = true } },
  equip = { { "item", "Item id", N, need = true } },
  emote = { { "emote", "Emote", "token", need = true }, { "npc", "NPC id", N } },
  target = { { "npc", "NPC id", N, need = true } },
  friendly = { { "npc", "NPC id", N, need = true } },
  interact = { { "object", "Object id", N, need = true } },
  area = { { "map", "Map id", N }, { "zone", "Area id", N } },
  flight = { { "node", "Taxi node", N } },
  home = { { "zone", "Area id", N } },
  level = { { "level", "Level", N, need = true } },
  skill = { { "line", "Skill line", N, need = true }, { "level", "Level", N, need = true } },
  train = { { "line", "Skill line", N, need = true }, { "cap", "Cap", N, need = true } },
  learn = { { "spell", "Spell id", N, need = true } },
  cast = { { "spell", "Spell id", N, need = true }, { "count", "Count", N } },
  aura = { { "spell", "Spell id", N, need = true } },
}
D.STATES = { "accept", "complete", "turnin" }
D.STATE_LABEL = { accept = "Accept", complete = "Complete", turnin = "Turn in" }
D.FACTIONS = { "both", "Alliance", "Horde" }
-- emotes the macro button may run (the slash commands of Guide.MACRO_CMDS that are emotes) -> the client's token
D.EMOTES = { "cheer", "chicken", "wave", "hello", "bow", "salute", "thank", "point", "dance", "cry", "laugh", "kneel", "sit", "stand" }

-- ---------------------------------------------------------------------------------------------------------------------------
local function Copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = Copy(x) end
  return out
end
D.Copy = Copy

-- a name from the client, safe inside a step text: no '|', no braces
function D.Clean(s) return (tostring(s or ""):gsub("[|{}]", "")) end
local Clean = D.Clean
local function Blank(v) return v == nil or v == "" end
local function Round(v) return math.floor(v * 10 + .5) / 10 end

-- a spot from a position { map, x, y }: one decimal is what the map shows
function D.At(pos, r)
  if not (pos and pos.map and pos.x and pos.y) then return nil end
  return { map = pos.map, x = Round(pos.x), y = Round(pos.y), r = r }
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- ids. A guide keeps its id for life (an import with the same id replaces the older copy), so it is made once, from the title
-- plus a few random characters: two authors' "Westfall" guides do not collide.
function D.Slug(title)
  local s = tostring(title or ""):lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
  if #s > 40 then s = s:sub(1, 40):gsub("%-+$", "") end
  return s ~= "" and s or "guide"
end
local ALNUM = "abcdefghijklmnopqrstuvwxyz0123456789"
function D.NewId(title, taken, rand)
  rand = rand or math.random
  for _ = 1, 50 do
    local tail = ""
    for _ = 1, 4 do local k = rand(1, #ALNUM); tail = tail .. ALNUM:sub(k, k) end
    local id = D.Slug(title) .. "-" .. tail
    if not (taken and taken(id)) then return id end
  end
  return D.Slug(title) .. "-" .. tostring(rand(100000, 999999))
end

function D.New(author, id)
  return { id = id or D.NewId("guide"), title = "", author = author, faction = "both", rows = {} }
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- guide <-> draft
local HEAD = { "id", "title", "author", "desc", "faction", "minLevel", "icon", "video" }
local STEP = { "text", "note", "icon", "macro", "btn" }

function D.FromGuide(g)
  local d = { rows = {} }
  for _, k in ipairs(HEAD) do d[k] = g[k] end
  d.tags = g.tags and Copy(g.tags) or nil
  d.faction = d.faction or "both"
  for _, s in ipairs(g.steps or {}) do
    if s.section or s.part then d.rows[#d.rows + 1] = { kind = "section", name = s.section, part = s.part } end
    local row = { kind = "step", goals = {} }
    for _, k in ipairs(STEP) do row[k] = s[k] end
    row.at = Copy(s.at)
    for _, k in ipairs(G.TARGETS) do row[k] = Copy(s[k]) end
    if s.goals then for k, goal in ipairs(s.goals) do row.goals[k] = Copy(goal) end
    elseif s.done then row.goals[1] = Copy(s.done) end
    d.rows[#d.rows + 1] = row
  end
  return d
end

local function CompileGoal(goal)
  local out = { type = goal.type }
  local allowed = G.DONE[goal.type] or {}
  for k in pairs(allowed) do if goal[k] ~= nil and goal[k] ~= "" then out[k] = goal[k] end end
  return out
end

-- one step row -> a step of the format
function D.CompileStep(row, section, part)
  local s = { text = row.text or "" }
  if part then s.part = part end
  if not Blank(section) then s.section = section end
  for _, k in ipairs({ "note", "icon", "macro", "btn" }) do if not Blank(row[k]) then s[k] = row[k] end end
  if row.at then s.at = { map = row.at.map, x = row.at.x, y = row.at.y, r = row.at.r } end
  for _, k in ipairs(G.TARGETS) do
    local t = row[k]
    if t and (t.id or not Blank(t.name)) then
      s[k] = { id = t.id, name = not Blank(t.name) and t.name or nil, act = not Blank(t.act) and t.act or nil, count = t.count }
    end
  end
  local goals = row.goals or {}
  if #goals == 1 and Blank(goals[1].name) and Blank(goals[1].act) then
    s.done = CompileGoal(goals[1])
  elseif #goals >= 1 then
    s.goals = {}
    for k, goal in ipairs(goals) do
      local out = CompileGoal(goal)
      if not Blank(goal.name) then out.name = goal.name end
      if not Blank(goal.act) then out.act = goal.act end
      s.goals[k] = out
    end
  end
  return s
end

-- draft -> guide, plus stepOf[row index] = step number and rowOf[step number] = row index.
-- A section bar names the next step; one with no step under it is left out.
function D.Compile(d)
  local g = { v = G.VERSION, id = d.id, title = d.title or "", steps = {} }
  if GF.Game.key ~= "forever" and GF.Games[GF.Game.key] then g.game = GF.Game.key end -- absent = WoW Forever
  if not Blank(d.author) then g.author = d.author end
  if not Blank(d.desc) then g.desc = d.desc end
  if not Blank(d.video) then g.video = d.video end
  if d.faction and d.faction ~= "both" then g.faction = d.faction end
  if d.minLevel then g.minLevel = d.minLevel end
  if d.icon then g.icon = d.icon end
  if d.tags and #d.tags > 0 then g.tags = Copy(d.tags) end
  local stepOf, rowOf, section, part = {}, {}, nil, nil
  for i, row in ipairs(d.rows) do
    if row.kind == "section" then
      section, part = row.name, row.part or part
    else
      g.steps[#g.steps + 1] = D.CompileStep(row, section, part)
      section, part = nil, nil
      stepOf[i], rowOf[#g.steps] = #g.steps, i
    end
  end
  return g, stepOf, rowOf
end

-- every problem of a draft: { [row index] = message, [0] = message about the guide itself }, and how many
function D.Errors(d)
  local g, _, rowOf = D.Compile(d)
  local out, n = {}, 0
  local function Add(i, msg) if not out[i] then out[i] = msg; n = n + 1 end end
  local names = {}
  for i, row in ipairs(d.rows) do
    if row.kind == "section" then
      if row.part then
        if not G.ValidPart(row.part) or Blank(row.part) then Add(i, "the part needs a name")
        elseif names[row.part] then Add(i, "two parts have the same name") end
        names[row.part] = true
      end
      if Blank(row.name) then if not row.part then Add(i, "section needs a name") end
      elseif #row.name > 60 or row.name:find("|", 1, true) then Add(i, "bad section name") end
    end
  end
  for k, s in ipairs(g.steps) do
    local ok, err = G.ValidateStep(s, k)
    if not ok then Add(rowOf[k], (err:gsub("^step %d+: ", ""))) end
  end
  -- the guide's own fields: checked with a stand-in step, so a step's problem is not reported twice
  local probe = Copy(g); probe.steps = { { text = "x" } }
  local ok, err = G.Validate(probe)
  if not ok then Add(0, Blank(g.title) and "give the guide a title" or err)
  elseif #g.steps == 0 then Add(0, "add a step first")
  elseif #g.steps > G.MAX_STEPS then Add(0, "too many steps (" .. G.MAX_STEPS .. " at most)") end
  return out, n
end

-- ok, guide | nil, message, row index (0 = the guide itself). The first problem, top to bottom.
function D.Check(d)
  local errs, n = D.Errors(d)
  if n == 0 then return true, (D.Compile(d)) end
  for i = 1, #d.rows do
    if errs[i] then
      local _, stepOf = D.Compile(d)
      return false, (stepOf[i] and ("step " .. stepOf[i] .. ": ") or "") .. errs[i], i
    end
  end
  return false, errs[0], 0
end

-- row index -> step number (sections have none), and the number of steps
function D.Numbers(d)
  local out, n = {}, 0
  for i, row in ipairs(d.rows) do if row.kind ~= "section" then n = n + 1; out[i] = n end end
  return out, n
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- list edits. All return the row index to select afterwards (nil = nothing left).
function D.Insert(d, row, after)
  local n = #d.rows
  local at = (after and after >= 0 and after <= n) and after + 1 or n + 1
  table.insert(d.rows, at, row)
  return at
end
function D.Remove(d, i)
  if not d.rows[i] then return i end
  table.remove(d.rows, i)
  if #d.rows == 0 then return nil end
  return math.min(i, #d.rows)
end
function D.Move(d, i, delta)
  local j = i + delta
  if not d.rows[i] or not d.rows[j] then return i end
  d.rows[i], d.rows[j] = d.rows[j], d.rows[i]
  return j
end
function D.Duplicate(d, i)
  if not d.rows[i] then return i end
  table.insert(d.rows, i + 1, Copy(d.rows[i]))
  return i + 1
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- field edits (values come from edit boxes as strings)
function D.SetTags(d, text)
  local tags = {}
  for t in tostring(text or ""):gmatch("[^,]+") do
    t = t:gsub("^%s+", ""):gsub("%s+$", ""):gsub("|", "")
    if t ~= "" and #tags < 8 then tags[#tags + 1] = t:sub(1, 30) end
  end
  d.tags = #tags > 0 and tags or nil
end
function D.TagText(d) return table.concat(d.tags or {}, ", ") end

local function Num(v)
  if type(v) == "number" then return v end
  v = tostring(v or ""):gsub("^%s+", ""):gsub("%s+$", "")
  return tonumber(v)
end
D.Num = Num

local function FieldOf(t, key)
  for _, f in ipairs(D.FIELDS[t] or {}) do if f[1] == key then return f end end
end

-- one field of a goal: a number box gives a number (or nil when empty / not a number), an emote its upper-case token
function D.SetField(goal, key, value)
  if key == "name" or key == "act" then goal[key] = not Blank(value) and tostring(value) or nil; return true end
  local f = FieldOf(goal.type, key)
  if not f then return false end
  if f[3] == N then goal[key] = Num(value)
  elseif f[3] == "token" then value = tostring(value or ""):gsub("^[%s/]+", ""):gsub("%s+$", ""):upper(); goal[key] = value ~= "" and value or nil
  else goal[key] = not Blank(value) and tostring(value) or nil end
  return true
end

-- change what finishes a goal: fields the new type also has are kept (npc, count, id ...)
function D.SetType(goal, t)
  if not D.FIELDS[t] or goal.type == t then return goal end
  local keep = {}
  for _, f in ipairs(D.FIELDS[t]) do
    local old = FieldOf(goal.type, f[1])
    if old and old[3] == f[3] then keep[f[1]] = goal[f[1]] end
  end
  for k in pairs(goal) do if k ~= "name" and k ~= "act" then goal[k] = nil end end
  goal.type = t
  for k, v in pairs(keep) do goal[k] = v end
  if t == "quest" and not goal.state then goal.state = "accept" end
  return goal
end

-- one more goal on a step (8 at most). "Next button" and "Go to spot" cannot share a step: a lone one is replaced.
function D.AddGoal(row, goal)
  row.goals = row.goals or {}
  local gs = row.goals
  if #gs == 1 and G.NO_GOAL[gs[1].type] then gs[1] = goal; return 1 end
  if #gs >= G.MAX_GOALS then return nil end
  gs[#gs + 1] = goal
  return #gs
end
function D.RemoveGoal(row, k)
  if row.goals and row.goals[k] then table.remove(row.goals, k) end
  return row.goals and math.max(1, math.min(k, #row.goals)) or 1
end

-- a target of a step (npc / mob / object / item): id, name, act; all empty = no target
function D.SetTarget(row, kind, key, value)
  local t = row[kind] or {}
  if key == "id" then t.id = Num(value) else t[key] = not Blank(value) and tostring(value) or nil end
  row[kind] = (t.id or t.name or t.act) and t or nil
end

-- a short line for a goal: "Kill 6 x10", "Quest 783 accept"
function D.GoalText(goal)
  local parts = { D.LABEL[goal.type] or tostring(goal.type) }
  for _, f in ipairs(D.FIELDS[goal.type] or {}) do
    local v = goal[f[1]]
    if v ~= nil then
      if f[1] == "count" then parts[#parts + 1] = "x" .. tostring(v)
      elseif f[3] == "state" then parts[#parts + 1] = D.STATE_LABEL[v] or tostring(v)
      else parts[#parts + 1] = tostring(v) end
    end
  end
  if goal.name then parts[#parts + 1] = "(" .. goal.name .. ")" end
  return table.concat(parts, " ")
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- step factories: what the capture buttons and the recorder make. ctx is plain data read from the game by the caller:
--   pos = { map, x, y }, place = "Saldean's Farm", unit / npc = { id, name, hostile }, quest = { id, title }, state, index,
--   objective = "Kobold Vermin slain", item = { id, name }, mode, count, token, node = { id, name }, object = { id, name }
local Make = {}
D.Make = Make

local function StepRow(text, goal, ctx, more)
  local row = { kind = "step", text = text, auto = true, goals = goal and { goal } or {}, at = ctx and D.At(ctx.pos) or nil }
  for k, v in pairs(more or {}) do row[k] = v end
  return row
end
local function Who(u) return u and u.id and { id = u.id, name = not Blank(u.name) and Clean(u.name) or nil } or nil end
local function NameOf(u, fallback) return (u and not Blank(u.name)) and Clean(u.name) or fallback end

function Make.section(ctx) return { kind = "section", name = Clean(ctx and ctx.name or "New section"):sub(1, 60) } end

function Make.note(ctx)
  local given = not Blank(ctx and ctx.text)
  local row = StepRow(given and (tostring(ctx.text):gsub("|", "")) or "New step", { type = "manual" }, ctx)
  if given then row.auto = nil end
  return row
end

function Make.here(ctx)
  local at = D.At(ctx.pos, ctx.r)
  local name = not Blank(ctx.place) and ("{n:" .. Clean(ctx.place) .. "}") or (at and ("%.1f, %.1f"):format(at.x, at.y)) or "the spot"
  local row = StepRow("Go to " .. name, { type = "arrive" }, ctx)
  row.at = at
  return row
end

-- the current target: a mob to kill, or an NPC to talk to
function Make.target(ctx)
  local u = ctx.unit or {}
  local name = NameOf(u, "the target")
  if u.hostile then
    return StepRow("Kill {n:" .. name .. "}", { type = "kill", npc = u.id, count = 1 }, ctx, { mob = Who(u) })
  end
  return StepRow("Talk to {n:" .. name .. "}", { type = "talk", npc = u.id }, ctx, { npc = Who(u) })
end

function Make.quest(ctx)
  local q, state = ctx.quest or {}, ctx.state or "accept"
  local title = "{q:" .. NameOf({ name = q.title }, "quest " .. tostring(q.id)) .. "}"
  local npc = Who(ctx.npc)
  local who = npc and npc.name and ("{n:" .. npc.name .. "}")
  if state == "objective" then
    local text = "Complete " .. title
    if ctx.index and not Blank(ctx.objective) then text = title .. ": " .. Clean(ctx.objective) end
    return StepRow(text, { type = "objective", quest = q.id, index = ctx.index }, ctx)
  elseif state == "complete" then
    return StepRow("Complete " .. title, { type = "quest", id = q.id, state = "complete" }, ctx)
  elseif state == "turnin" then
    return StepRow("Turn in " .. title .. (who and (" to " .. who) or ""), { type = "quest", id = q.id, state = "turnin" }, ctx, { npc = npc })
  end
  return StepRow("Accept " .. title .. (who and (" from " .. who) or ""), { type = "quest", id = q.id, state = "accept" }, ctx, { npc = npc })
end

local ITEM_VERB = { item = "Get", loot = "Loot", buy = "Buy", use = "Use", equip = "Equip" }
function D.ItemText(mode, item, count, npc, object)
  local text = ITEM_VERB[mode] .. " " .. ((count or 1) > 1 and (count .. " ") or "") .. "{i:" .. NameOf(item, "item " .. tostring(item.id)) .. "}"
  if mode == "buy" and npc and npc.name then text = text .. " from {n:" .. Clean(npc.name) .. "}" end
  if mode == "loot" and object and object.name then text = text .. " from {n:" .. Clean(object.name) .. "}" end
  return text
end
function Make.item(ctx)
  local item, mode = ctx.item or {}, ITEM_VERB[ctx.mode] and ctx.mode or "item"
  local count = math.max(1, ctx.count or 1)
  local goal
  if mode == "use" or mode == "equip" then goal = { type = mode, item = item.id }
  else goal = { type = mode, id = item.id, count = count } end
  local more = { item = Who(item) }
  if mode == "buy" then more.npc = Who(ctx.npc) end
  if mode == "loot" then more.object = Who(ctx.object) end
  return StepRow(D.ItemText(mode, item, count, ctx.npc, ctx.object), goal, ctx, more)
end

-- only plain words may follow a macro command (Guide.ValidMacro)
local function MacroSafe(name) return type(name) == "string" and name ~= "" and name:match("^[%w '%-,.]*$") ~= nil end
function Make.emote(ctx)
  local token = tostring(ctx.token or "CHEER"):gsub("^/", ""):upper()
  local cmd = token:lower()
  local u = ctx.unit or ctx.npc
  local text = "Type {q:/" .. cmd .. "}" .. (u and u.id and (" at {n:" .. NameOf(u, "the target") .. "}") or "")
  local more = { icon = "emote" }
  if u and u.id then more[u.hostile and "mob" or "npc"] = Who(u) end
  if G.MACRO_CMDS[cmd] then
    more.macro = ((u and u.id and MacroSafe(u.name)) and ("/targetexact " .. u.name .. "\n") or "") .. "/" .. cmd
    more.btn = cmd:sub(1, 1):upper() .. cmd:sub(2)
  end
  return StepRow(text, { type = "emote", emote = token, npc = u and u.id or nil }, ctx, more)
end

function Make.flight(ctx)
  local node = ctx.node or {}
  return StepRow(node.name and ("Fly to {n:" .. Clean(node.name) .. "}") or "Take the flight", { type = "flight", node = node.id }, ctx, { npc = Who(ctx.npc) })
end
function Make.home(ctx)
  local npc = Who(ctx.npc)
  local text = "Set your hearthstone" .. ((npc and npc.name) and (" at {n:" .. npc.name .. "}") or (not Blank(ctx.place) and (" in {n:" .. Clean(ctx.place) .. "}") or ""))
  return StepRow(text, { type = "home" }, ctx, { npc = npc })
end
function Make.area(ctx)
  local row = StepRow("Go to {n:" .. (not Blank(ctx.place) and Clean(ctx.place) or ("map " .. tostring(ctx.pos and ctx.pos.map))) .. "}", { type = "area", map = ctx.pos and ctx.pos.map }, ctx)
  row.at = nil
  return row
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- record mode: one thing the player did (a fact) -> a new step at the end of the draft, or nothing when it would be noise.
--   fact = { kind = "accept" | "turnin" | "complete" | "loot" | "buy" | "use" | "emote" | "flight" | "home" | "area", t = seconds, pos, place,
--            quest, npc, item, count, questItem, object, token, node, taxi }
-- `st` is the recorder's own memory between facts. Returns the new row's index, or nil, plus what happened ("added", "count", "skip").
local function FirstGoal(row) return row and row.kind == "step" and row.goals and row.goals[1] or nil end

function D.HasQuest(d, id, state)
  for _, row in ipairs(d.rows) do
    for _, goal in ipairs(row.goals or {}) do
      if state == "complete" then
        if (goal.type == "objective" and goal.quest == id) or (goal.type == "quest" and goal.id == id and goal.state == "complete") then return true end
      elseif goal.type == "quest" and goal.id == id and goal.state == state then return true end
    end
  end
  return false
end

function D.Record(d, fact, st)
  st = st or {}
  local kind = fact.kind
  local last = d.rows[#d.rows]
  local goal = FirstGoal(last)
  local row
  if kind == "accept" or kind == "turnin" or kind == "complete" then
    if kind == "turnin" then st.turninAt = fact.t elseif kind == "accept" then st.acceptAt = fact.t end
    local id = fact.quest and fact.quest.id
    if not id or D.HasQuest(d, id, kind) then return nil, "skip" end
    if kind == "complete" then
      if D.HasQuest(d, id, "turnin") then return nil, "skip" end
      st.completeAt = fact.t
    end
    row = Make.quest({ quest = fact.quest, state = kind == "complete" and "objective" or kind, npc = kind ~= "complete" and fact.npc or nil, pos = fact.pos })
  elseif kind == "loot" or kind == "buy" then
    local item = fact.item
    if not (item and item.id) then return nil, "skip" end
    if kind == "loot" then
      -- what a quest hands over (its reward, the letter to deliver) is not loot; of what drops, only quest items and what a
      -- world object gives (a chest, an egg, a herb)
      if fact.t and ((st.turninAt and fact.t - st.turninAt < 3) or (st.acceptAt and fact.t - st.acceptAt < 3)) then return nil, "skip" end
      if not (fact.questItem or fact.object) then return nil, "skip" end
    end
    -- the item that filled a quest: the client reports the full quest a moment before the bags, so the step just added is
    -- the quest's objective step; the loot belongs before it
    local at = #d.rows
    if kind == "loot" and goal and goal.type == "objective" and fact.t and st.completeAt and fact.t - st.completeAt < 2 then
      at = at - 1
      last = d.rows[at]
      goal = FirstGoal(last)
    end
    if goal and goal.type == kind and goal.id == item.id then
      goal.count = (goal.count or 1) + (fact.count or 1)
      if last.auto then last.text = D.ItemText(kind, item, goal.count, last.npc, last.object) end
      return at, "count"
    end
    row = Make.item({ item = item, mode = kind, count = fact.count, npc = fact.npc, object = fact.object, pos = fact.pos })
    if at < #d.rows then
      table.insert(d.rows, at + 1, row)
      return at + 1, "added"
    end
  elseif kind == "use" then
    local item = fact.item
    if not (item and item.id) or (goal and goal.type == "use" and goal.item == item.id) then return nil, "skip" end
    row = Make.item({ item = item, mode = "use", pos = fact.pos })
  elseif kind == "emote" then
    local npc = fact.npc
    if not (npc and npc.id and fact.token) then return nil, "skip" end
    local token = tostring(fact.token):upper()
    if goal and goal.type == "emote" and goal.emote == token and goal.npc == npc.id then return nil, "skip" end
    row = Make.emote({ token = token, unit = npc, pos = fact.pos })
  elseif kind == "flight" then
    local node = fact.node or {}
    if goal and goal.type == "flight" and goal.node == node.id then return nil, "skip" end
    row = Make.flight({ node = node, npc = fact.npc, pos = fact.pos })
  elseif kind == "home" then
    if goal and goal.type == "home" then return nil, "skip" end
    row = Make.home({ npc = fact.npc, place = fact.place, pos = fact.pos })
  elseif kind == "area" then
    local map = fact.pos and fact.pos.map
    if not map or st.map == map then return nil, "skip" end
    local first = st.map == nil
    st.map = map
    -- the zone the recording starts in is not a step, nor are the zones a flight crosses
    if first or fact.taxi then return nil, "skip" end
    row = Make.area(fact)
    if goal and goal.type == "area" and last.auto then d.rows[#d.rows] = row; return #d.rows, "added" end
  else
    return nil, "skip"
  end
  d.rows[#d.rows + 1] = row
  return #d.rows, "added"
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- sections as tabs (the builder shows one section at a time). A tab = { name, row = index of its section row (0: the steps
-- before the first section row, which the guide names after itself), steps = { row index, .. }, part = number of its part (nil: the
-- guide has none) }. There is always one tab.
function D.Tabs(d)
  local tabs, cur, part = {}, nil, nil
  for i, row in ipairs(d.rows) do
    if row.kind == "section" then
      if row.part then part = (part or 0) + 1 end
      cur = { name = row.name, row = i, steps = {}, part = part }
      tabs[#tabs + 1] = cur
    else
      if not cur then cur = { row = 0, steps = {} }; tabs[1] = cur end
      cur.steps[#cur.steps + 1] = i
    end
  end
  if #tabs == 0 then tabs[1] = { row = 0, steps = {} } end
  for _, t in ipairs(tabs) do t.last = t.steps[#t.steps] or t.row end
  return tabs
end
-- the tab a row is in
function D.TabOf(d, i)
  local tabs = D.Tabs(d)
  for k, t in ipairs(tabs) do
    if t.row == i then return k, tabs end
    for _, s in ipairs(t.steps) do if s == i then return k, tabs end end
  end
  return 1, tabs
end
-- a new section at the end, or at the end of part `part`: returns its tab number
function D.AddSection(d, name, part)
  local at, tab = #d.rows, nil
  if part then for k, t in ipairs(D.Tabs(d)) do if t.part == part then at, tab = t.last, k end end end
  table.insert(d.rows, at + 1, { kind = "section", name = Clean(name or "New section"):sub(1, 60) })
  return tab and tab + 1 or #D.Tabs(d)
end

-- the number a player sees at step row i: counted inside its part
function D.StepNo(d, i)
  local n = 0
  for k = i, 1, -1 do
    local row = d.rows[k]
    if not row then return end
    if row.kind == "step" then n = n + 1 elseif row.part then break end
  end
  return n
end

-- parts: the section row that starts one carries its name. { name, row, first = its first tab, last = its last row, steps = how many }
function D.Parts(d)
  local list = {}
  for k, t in ipairs(D.Tabs(d)) do
    if t.part then
      list[t.part] = list[t.part] or { name = d.rows[t.row].part, row = t.row, first = k, steps = 0 }
      local p = list[t.part]
      p.last, p.steps = t.last, p.steps + #t.steps
    end
  end
  return list
end
local function PartName(d, name)
  local taken, base, n = {}, Clean(name):sub(1, 56), 1
  for _, p in ipairs(D.Parts(d)) do taken[p.name] = true end
  local out = base
  while taken[out] do n = n + 1; out = base .. " " .. n end
  return out
end
-- a new part at the end. What the guide had so far becomes its first part. Returns the tab of the new one
function D.AddPart(d, name)
  if #D.Parts(d) == 0 and #d.rows > 0 then
    if d.rows[1].kind == "section" then d.rows[1].part = "Part 1" else table.insert(d.rows, 1, { kind = "section", part = "Part 1" }) end
  end
  d.rows[#d.rows + 1] = { kind = "section", part = PartName(d, Blank(name) and ("Part " .. (#D.Parts(d) + 1)) or name) }
  return #D.Tabs(d)
end
function D.RenamePart(d, k, name)
  local p = D.Parts(d)[k]
  if p then d.rows[p.row].part = tostring(name or ""):gsub("[|\r\n]", "") end
end
-- delete a part with everything in it, or move it one place (dir -1 / 1). Both return the tab to show next
local function Cut(d, p)
  local out = {}
  for _ = p.row, p.last do out[#out + 1] = table.remove(d.rows, p.row) end
  return out
end
function D.RemovePart(d, k)
  local p = D.Parts(d)[k]
  if not p then return 1 end
  Cut(d, p)
  local list = D.Parts(d)
  return list[1] and list[math.min(k, #list)].first or 1
end
function D.MovePart(d, k, dir)
  local list = D.Parts(d)
  local p, o = list[k], list[k + dir]
  if not (p and o) then return p and p.first or 1 end
  local block = Cut(d, p)
  local at = dir < 0 and o.row or D.Parts(d)[k].last + 1
  for i, row in ipairs(block) do table.insert(d.rows, at + i - 1, row) end
  return D.Parts(d)[k + dir].first
end
function D.RenameSection(d, tab, name)
  local t = D.Tabs(d)[tab]
  if not t then return end
  name = tostring(name or ""):gsub("[|\r\n]", "")
  if t.row == 0 then table.insert(d.rows, 1, { kind = "section", name = name }) else d.rows[t.row].name = name end
end
-- a new step at the end of a tab: returns its row index
function D.AddStep(d, tab, row)
  local tabs = D.Tabs(d)
  local t = tabs[tab] or tabs[#tabs]
  table.insert(d.rows, t.last + 1, row)
  return t.last + 1
end
-- move step row `from` into tab `tab` as its step number `pos` (nil / past the end = last): returns its new row index
function D.MoveStep(d, from, tab, pos)
  local row = d.rows[from]
  if not row or row.kind ~= "step" then return from end
  table.remove(d.rows, from)
  local tabs = D.Tabs(d)
  local t = tabs[tab] or tabs[#tabs]
  local at = (pos and pos >= 1 and t.steps[pos]) or t.last + 1
  -- a draft whose only row was the step being moved has no section row left: the step goes back to the top
  at = math.max(1, math.min(#d.rows + 1, at))
  table.insert(d.rows, at, row)
  return at
end
-- delete a section: its steps go to the end of tab `moveTo`, or are deleted with it (moveTo nil). Returns the tab to show next.
function D.RemoveSection(d, tab, moveTo)
  local tabs = D.Tabs(d)
  local t = tabs[tab]
  if not t then return 1 end
  local dest = moveTo and moveTo ~= tab and tabs[moveTo] or nil
  local destRow = dest and (dest.row > 0 and d.rows[dest.row] or false) -- false: the unnamed first tab
  local gone, moved = {}, {}
  if t.row > 0 then
    gone[d.rows[t.row]] = true
    -- the section that starts a part: the next section of that part starts it now
    local nxt = tabs[tab + 1]
    if d.rows[t.row].part and nxt and nxt.part == t.part then d.rows[nxt.row].part = d.rows[t.row].part end
  end
  for _, i in ipairs(t.steps) do
    gone[d.rows[i]] = true
    if dest then moved[#moved + 1] = d.rows[i] end
  end
  local keep = {}
  for _, row in ipairs(d.rows) do if not gone[row] then keep[#keep + 1] = row end end
  d.rows = keep
  if not dest then return math.max(1, math.min(#D.Tabs(d), tab)) end
  local now, to = D.Tabs(d), 1
  for k, n in ipairs(now) do
    if (destRow and n.row > 0 and d.rows[n.row] == destRow) or (destRow == false and n.row == 0) then to = k end
  end
  local at = now[to].last
  for k, row in ipairs(moved) do table.insert(d.rows, at + k, row) end
  return to
end
-- where a dragged row lands: `mids` = the vertical middle of each row of the list, top to bottom (screen y: bigger is higher),
-- y = the cursor. Returns the position 1 .. #mids + 1 (before which row).
function D.DropIndex(mids, y)
  local pos = 1
  for k, mid in ipairs(mids) do if y < mid then pos = k + 1 end end
  return pos
end
