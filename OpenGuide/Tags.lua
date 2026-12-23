-- Open Guide: tags for the builder's step text (pure, no frames). While editing, a step's text carries tags:
--   "Buy 240 !item: Turtle Scale from !npc: Farmer Saldean"
-- A tag is "!kind: Name"; the name comes from a suggestion (the tag database, the quest log, the bags, the target), which also
-- gives its id. The draft keeps the text in the guide's own markup ("Buy 240 {i:Turtle Scale} from {n:Farmer Saldean}") plus
-- row.refs = { { kind =, id =, name = }, .. }: the format of a guide does not change, tags only exist in the builder.
-- Tags.Apply turns the step's action + its tags into what finishes the step and who it is about.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local T = {}
GF.Tags = T
local G, D = GF.Guide, GF.Draft

-- kind -> the markup letter it compiles to, the data set that names it, a word for the list
T.KINDS = { "quest", "item", "npc", "mob", "object", "zone", "spell" }
T.INFO = {
  quest = { letter = "q", data = "quest", hint = "a quest" },
  item = { letter = "i", data = "item", hint = "an item" },
  npc = { letter = "n", data = "creature", hint = "someone to talk to" },
  mob = { letter = "n", data = "creature", hint = "something to kill" },
  object = { letter = "n", data = "object", hint = "a chest, a book, a herb ..." },
  zone = { letter = "n", data = "zone", hint = "a zone or a place in it" },
  spell = { letter = "i", data = "spell", hint = "a spell or a recipe" },
}

-- ---------------------------------------------------------------------------------------------------------------------------
-- the tag database: one text per data set, lines "\nName\tid\tzone id", sorted by name. Kept as text (a table of 20,000 names
-- costs several times the memory); the lower-case copy for searching is made when a set is first searched.
T.data, T.lower = {}, {}
function T.AddData(set, blob)
  if type(blob) ~= "string" then return end
  if blob:sub(1, 1) ~= "\n" then blob = "\n" .. blob end
  if blob:sub(-1) ~= "\n" then blob = blob .. "\n" end
  T.data[set], T.lower[set] = blob, nil
end
function T.HasData(set) return T.data[set] ~= nil end

local function Line(blob, from)
  local to = blob:find("\n", from, true) or (#blob + 1)
  local name, id, hint = blob:sub(from, to - 1):match("^([^\t]*)\t(%d+)\t?(.*)$")
  -- the hint: a zone id (quests), or words (an NPC's title)
  if name then return { name = name, id = tonumber(id), zone = tonumber(hint), hint = (hint ~= "" and not tonumber(hint)) and hint or nil } end
end

-- the name of a zone id (for the hint of a suggestion): looked up in the zone set
local zoneNames
function T.ZoneName(id)
  if not id or id == 0 then return nil end
  if not zoneNames or zoneNames.blob ~= T.data.zone then
    zoneNames = { blob = T.data.zone }
    for name, zid in (T.data.zone or ""):gmatch("\n([^\t\n]*)\t(%d+)") do zoneNames[tonumber(zid)] = name end
  end
  return zoneNames[id]
end

-- suggestions for a kind: { { id =, name =, hint =, mine = true|nil }, .. }, at most `limit`.
-- `mine` = what the game itself offers right now (quest log, bags, target: { { id, name, hint }, .. }); they come first.
-- Then the database: names that start with the query, names with a word that starts with it, names that contain it.
function T.Search(kind, query, limit, mine)
  local info = T.INFO[kind]
  if not info then return {} end
  limit = limit or 8
  local q = tostring(query or ""):lower():gsub("^%s+", "")
  local out, seen = {}, {}
  local function Add(e, own)
    if #out >= limit or not e or not e.id or seen[e.id] then return end
    seen[e.id] = true
    out[#out + 1] = { id = e.id, name = e.name, hint = e.hint or T.ZoneName(e.zone), mine = own or nil }
  end
  for _, e in ipairs(mine or {}) do
    if e.name and (q == "" or e.name:lower():find(q, 1, true)) then Add(e, true) end
  end
  local blob = T.data[info.data]
  if not blob or q == "" or #out >= limit then return out end
  local low = T.lower[info.data]
  if not low then low = blob:lower(); T.lower[info.data] = low end
  for pass = 1, 3 do
    local needle = pass == 1 and ("\n" .. q) or pass == 2 and (" " .. q) or q
    local pos = 1
    while #out < limit do
      local a, b = low:find(needle, pos, true)
      if not a then break end
      pos = b + 1
      -- the start of the line the match is in; a match counts only inside the name (before the first tab)
      local from = a
      if pass == 1 then from = a + 1 else
        while from > 1 and low:byte(from - 1) ~= 10 do from = from - 1 end
      end
      local tab = low:find("\t", from, true)
      if tab and a < tab then Add(Line(blob, from)) end
      pos = math.max(pos, (low:find("\n", a + 1, true) or #low))
    end
    if #out >= limit then break end
  end
  return out
end

-- the exact name -> an entry (the first one of that name), for texts that already name something
function T.Find(kind, name)
  local info = T.INFO[kind]
  local blob = info and T.data[info.data]
  if not blob or not name or name == "" then return nil end
  local a = blob:find("\n" .. name .. "\t", 1, true)
  return a and Line(blob, a + 1) or nil
end

-- is `id` one of the entries called `name`? (several things can share a name)
function T.NameHasId(kind, name, id)
  local info = T.INFO[kind]
  local blob = info and T.data[info.data]
  if not blob or not name or name == "" or not id then return false end
  return blob:find("\n" .. name .. "\t" .. id .. "\t", 1, true) ~= nil or blob:find("\n" .. name .. "\t" .. id .. "\n", 1, true) ~= nil
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- typing a tag. Query(text, cursor) looks at the text left of the cursor: nil, or
--   { from = position of the "!", kind = nil, word = "it" }                  still typing the kind: suggest kinds
--   { from =, kind = "item", query = "turtle sc" }                           typing the name: suggest names
function T.Query(text, cursor)
  text = tostring(text or "")
  local left = text:sub(1, cursor or #text)
  local from
  for pos in left:gmatch("()!") do
    if pos == 1 or left:sub(pos - 1, pos - 1):match("[%s%(]") then from = pos end
  end
  if not from then return nil end
  local rest = left:sub(from + 1)
  if rest:find("[!\n{}]") or #rest > 48 then return nil end
  local word, colon, query = rest:match("^(%a*)(:?)%s*(.*)$")
  word = word:lower()
  if colon == "" then
    if query ~= "" then
      -- "!item tur": a space works like the colon once the kind is whole
      if not T.INFO[word] then return nil end
      return { from = from, kind = word, query = query }
    end
    for _, kind in ipairs(T.KINDS) do
      if kind:sub(1, #word) == word then return { from = from, word = word } end
    end
    return nil
  end
  if not T.INFO[word] then return nil end
  return { from = from, kind = word, query = query }
end
-- the kinds a half-typed "!it" can become
function T.KindsFor(word)
  local out = {}
  for _, kind in ipairs(T.KINDS) do if kind:sub(1, #(word or "")) == (word or "") then out[#out + 1] = kind end end
  return out
end
-- put a picked kind / a picked name where the query is: new text, new cursor position
function T.CompleteKind(text, cursor, q, kind)
  local head, tail = text:sub(1, q.from - 1), text:sub((cursor or #text) + 1)
  local mid = "!" .. kind .. ": "
  return head .. mid .. tail, #head + #mid
end
function T.Complete(text, cursor, q, name)
  local head, tail = text:sub(1, q.from - 1), text:sub((cursor or #text) + 1)
  local mid = "!" .. q.kind .. ": " .. name
  if tail:sub(1, 1) ~= " " and tail ~= "" then mid = mid .. " " end
  return head .. mid .. tail, #head + #mid
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- markup <-> tags
local function SameRef(a, kind, name) return a.kind == kind and a.name == name end

-- the refs of a row made outside the tag box (a loaded guide, a capture button): from who the step is about and what
-- finishes it, for the names its text marks up
function T.RowRefs(row)
  if row.refs then return row.refs end
  local refs = {}
  local function Add(kind, id, name)
    if not (id and name and name ~= "") then return end
    for _, r in ipairs(refs) do if SameRef(r, kind, name) then return end end
    refs[#refs + 1] = { kind = kind, id = id, name = name }
  end
  for _, kind in ipairs({ "npc", "mob", "object", "item" }) do
    local t = row[kind]
    if t then Add(kind, t.id, t.name) end
  end
  -- a quest goal names the one quest the text marks up
  local quests, n = nil, 0
  for name in tostring(row.text or ""):gmatch("{q:([^{}]*)}") do n = n + 1; quests = name end
  for _, goal in ipairs(row.goals or {}) do
    local id = (goal.type == "quest" and goal.id) or (goal.type == "objective" and goal.quest)
    if id and n == 1 then Add("quest", id, quests); break end
  end
  -- what the text marks up and a goal names by id, when the step has no target for it (the database knows which name an id has)
  for _, goal in ipairs(row.goals or {}) do
    for letter, name in tostring(row.text or ""):gmatch("{(%a):([^{}]*)}") do
      local item, who = goal.id or goal.item, goal.npc
      if letter == "i" and goal.spell and T.NameHasId("spell", name, goal.spell) then Add("spell", goal.spell, name)
      elseif letter == "i" and item and goal.type ~= "quest" and T.NameHasId("item", name, item) then Add("item", item, name)
      elseif letter == "n" and goal.zone and T.NameHasId("zone", name, goal.zone) then Add("zone", goal.zone, name)
      elseif letter == "n" and who and T.NameHasId("npc", name, who) then Add(goal.type == "talk" and "npc" or "mob", who, name)
      elseif letter == "n" and goal.object and T.NameHasId("object", name, goal.object) then Add("object", goal.object, name)
      end
    end
  end
  row.refs = refs
  return refs
end

-- remember that `name` of `kind` is `id` on this row (a picked suggestion)
function T.AddRef(row, kind, id, name)
  T.RowRefs(row)
  for _, r in ipairs(row.refs) do
    if SameRef(r, kind, name) then r.id = id; return r end
  end
  row.refs[#row.refs + 1] = { kind = kind, id = id, name = name }
  return row.refs[#row.refs]
end

-- markup text -> the text of the tag box. Markup that names a known ref becomes its tag; the rest stays as it is
-- ("{q:/chicken}" is a colour, not a quest).
function T.ToEdit(text, refs)
  return (tostring(text or ""):gsub("{(%a):([^{}]*)}", function(letter, name)
    for _, r in ipairs(refs or {}) do
      if r.name == name and T.INFO[r.kind] and T.INFO[r.kind].letter == letter then return "!" .. r.kind .. ": " .. name end
    end
  end))
end

-- the text of the tag box -> markup text, the tags found { { kind, id, name, pos, count }, .. } (count = the number written
-- just before the tag: "Buy 240 !item: ..."), and the kinds of tags that name nothing known (still to be picked)
function T.FromEdit(edit, refs)
  edit = tostring(edit or ""):gsub("|", "")
  local out, used, open, pos = {}, {}, {}, 1
  while true do
    local a, b, kind = edit:find("!(%a+):%s*", pos)
    if not a then break end
    kind = kind:lower()
    local best
    if T.INFO[kind] and (a == 1 or edit:sub(a - 1, a - 1):match("[%s%(]")) then
      for _, r in ipairs(refs or {}) do
        if r.kind == kind and r.name ~= "" and edit:sub(b + 1, b + #r.name):lower() == r.name:lower() and (not best or #r.name > #best.name) then best = r end
      end
    end
    out[#out + 1] = edit:sub(pos, a - 1)
    if best then
      out[#out + 1] = "{" .. T.INFO[kind].letter .. ":" .. best.name .. "}"
      local count = tonumber(edit:sub(1, a - 1):match("(%d+)%s*$"))
      used[#used + 1] = { kind = kind, id = best.id, name = best.name, pos = a, count = count }
      pos = b + #best.name + 1
    else
      if T.INFO[kind] then open[#open + 1] = kind end
      out[#out + 1] = edit:sub(a, b)
      pos = b + 1
    end
  end
  out[#out + 1] = edit:sub(pos)
  return table.concat(out), used, open
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- actions: what the step's icon button offers. An action is a done type (and a quest state) under a plain name, with the
-- words a new step starts with. The action of a step is read from what finishes it: nothing new is stored in a guide.
T.ACTIONS = {
  { key = "go", label = "Go to a spot", type = "arrive", icon = "go", verb = "Go to " },
  { key = "talk", label = "Talk to", type = "talk", icon = "talk", verb = "Talk to " },
  { key = "accept", label = "Accept a quest", type = "quest", state = "accept", icon = "accept", verb = "Accept " },
  { key = "quest", label = "Do a quest", type = "objective", icon = "fight", verb = "Complete " },
  { key = "turnin", label = "Turn in a quest", type = "quest", state = "turnin", icon = "turnin", verb = "Turn in " },
  { key = "kill", label = "Kill", type = "kill", icon = "fight", verb = "Kill " },
  { key = "loot", label = "Loot", type = "loot", icon = "loot", verb = "Loot " },
  { key = "buy", label = "Buy", type = "buy", icon = "buy", verb = "Buy " },
  { key = "get", label = "Have an item", type = "item", icon = "item", verb = "Get " },
  { key = "use", label = "Use an item", type = "use", icon = "use", verb = "Use " },
  { key = "equip", label = "Equip", type = "equip", icon = "equip", verb = "Equip " },
  { key = "emote", label = "Emote", type = "emote", icon = "emote", verb = "Type /" },
  { key = "target", label = "Target", type = "target", icon = "target", verb = "Target " },
  { key = "befriend", label = "Befriend", type = "friendly", icon = "emote", verb = "Befriend " },
  { key = "open", label = "Open an object", type = "interact", icon = "open", verb = "Open " },
  { key = "learn", label = "Learn", type = "learn", icon = "skill", verb = "Learn " },
  { key = "craft", label = "Craft / cast", type = "cast", icon = "craft", verb = "Craft " },
  { key = "skill", label = "Reach a skill", type = "skill", icon = "skill", verb = "Reach skill " },
  { key = "train", label = "Train a rank", type = "train", icon = "skill", verb = "Train " },
  { key = "level", label = "Reach a level", type = "level", icon = "skill", verb = "Reach level " },
  { key = "zone", label = "Enter a zone", type = "area", icon = "go", verb = "Go to " },
  { key = "fly", label = "Take a flight", type = "flight", icon = "go", verb = "Fly to " },
  { key = "hearth", label = "Set the hearthstone", type = "home", icon = "talk", verb = "Set your hearthstone at " },
  { key = "buff", label = "Have a buff", type = "aura", icon = "buff", verb = "Get " },
  { key = "note", label = "Note (Next button)", type = "manual", icon = "note", verb = "" },
}
T.ACTION = {}
for _, a in ipairs(T.ACTIONS) do T.ACTION[a.key] = a end

-- the action of a step (of its first goal)
function T.ActionOf(row)
  local goal = row.goals and row.goals[1]
  if not goal then return "note" end
  if goal.type == "quest" then return goal.state == "accept" and "accept" or goal.state == "turnin" and "turnin" or "quest" end
  for _, a in ipairs(T.ACTIONS) do if a.type == goal.type then return a.key end end
  return "note"
end

local function Verb(key) return T.ACTION[key] and T.ACTION[key].verb or "" end
-- choose an action: the first goal becomes its done type; a text that is still only the old action's opening words gets the new ones
function T.SetAction(row, key)
  local a = T.ACTION[key]
  if not a then return false end
  local old = T.ActionOf(row)
  row.goals = row.goals or {}
  local goal = row.goals[1]
  if not goal then goal = { type = "manual" }; row.goals[1] = goal end
  D.SetType(goal, a.type)
  if a.state then goal.state = a.state end
  local text = row.text or ""
  if text == "" or text == Verb(old) or text == "New step" then row.text = a.verb; row.auto = true end
  return true
end

-- fill what finishes the step and who it is about from its tags (`used` of FromEdit). Only the first tag of each kind
-- counts: a step has one npc, one mob, one item, one object. `force` = also on a row whose goal was set by hand.
local function First(used, ...)
  for _, kind in ipairs({ ... }) do
    for _, u in ipairs(used) do if u.kind == kind and u.id then return u end end
  end
end
function T.Apply(row, used, force)
  if not (row.fill or force) then return false end
  used = used or {}
  for _, kind in ipairs({ "npc", "mob", "object", "item" }) do
    local u = First(used, kind)
    if u then
      local old = row[kind]
      row[kind] = { id = u.id, name = u.name, act = old and old.act or nil }
    end
  end
  local goal = row.goals and row.goals[1]
  if not goal then return true end
  local t = goal.type
  local quest, item, spell, zone, object = First(used, "quest"), First(used, "item"), First(used, "spell"), First(used, "zone"), First(used, "object")
  local who = (t == "talk") and First(used, "npc", "mob") or First(used, "mob", "npc")
  if t == "quest" then if quest then goal.id = quest.id end
  elseif t == "objective" then
    if quest then goal.quest = quest.id end
    local mob = First(used, "mob")
    if mob then goal.npc = mob.id end
  elseif t == "kill" then if who then goal.npc = who.id; goal.count = who.count or goal.count or 1 end
  elseif t == "talk" or t == "target" or t == "friendly" or t == "emote" then if who then goal.npc = who.id end
  elseif t == "item" or t == "loot" or t == "buy" then if item then goal.id = item.id; goal.count = item.count or 1 end
  elseif t == "use" or t == "equip" then if item then goal.item = item.id end
  elseif t == "interact" then if object then goal.object = object.id end
  elseif t == "learn" or t == "aura" then if spell then goal.spell = spell.id end
  elseif t == "cast" then if spell then goal.spell = spell.id; goal.count = spell.count or goal.count end
  elseif t == "area" or t == "home" then if zone then goal.zone = zone.id end
  end
  if t == "emote" then
    local cmd = tostring(row.text or ""):match("/(%a+)")
    if cmd then
      goal.emote = cmd:upper()
      if G.MACRO_CMDS[cmd:lower()] and (row.macro == nil or row.autoMacro) then
        row.macro, row.btn, row.autoMacro = "/" .. cmd:lower(), cmd:sub(1, 1):upper() .. cmd:sub(2):lower(), true
      end
    end
  end
  return true
end

-- a step that was not made in this builder session (a saved guide opened again): its tags may fill it in when they already say
-- exactly what the step is, i.e. when filling it from them changes nothing. Decided once per row (row.fill = true / false).
local function Same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not Same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local function Plain(step) -- a count that is not written is 1
  for _, goal in ipairs(G.Goals(step)) do
    if G.DONE[goal.type] and G.DONE[goal.type].count and goal.count == nil then goal.count = 1 end
  end
  return step
end
function T.TryFill(row)
  if row.fill ~= nil then return row.fill end
  local refs = T.RowRefs(row)
  local copy = D.Copy(row)
  copy.fill = true
  local _, used = T.FromEdit(T.ToEdit(copy.text, refs), refs)
  T.Apply(copy, used)
  -- (only what finishes the step is compared: a tag may add the target the step did not have)
  local a, b = Plain(D.CompileStep(copy)), Plain(D.CompileStep(row))
  row.fill = (#used > 0 and Same(G.Goals(a), G.Goals(b))) or false
  return row.fill
end

-- the whole step from its tag box: text (markup), refs kept, goal and targets filled. Returns the kinds still to be picked.
function T.SetEdit(row, edit)
  local refs = T.RowRefs(row)
  local text, used, open = T.FromEdit(edit, refs)
  row.text = (text:gsub("[\r\n]+", " "))
  row.auto = nil
  T.Apply(row, used)
  return open, used
end
