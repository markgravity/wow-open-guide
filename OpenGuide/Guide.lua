-- Open Guide: the guide format (data only) and its validator.
-- A guide is plain data (numbers, strings, booleans, tables), never code: imports are checked here before anything uses them.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local G = {}
GF.Guide = G

G.VERSION = 1
G.MAX_STEPS, G.MAX_TEXT, G.MAX_TITLE, G.MAX_ACT = 500, 400, 80, 60

-- what finishes a step: type -> allowed extra fields (all numbers unless noted)
G.DONE = {
  arrive = {}, -- reach step.at
  kill = { npc = true, count = true },
  talk = { npc = true },
  quest = { id = true, state = "string" },   -- state: accept | turnin | complete
  item = { id = true, count = true },        -- have this many in the bags
  skill = { line = true, level = true },     -- profession skill line id + level
  train = { line = true, cap = true },       -- the trainer raised the profession's skill cap to `cap` (Journeyman 150 ...)
  use = { item = true },
  friendly = { npc = true },                 -- the targeted unit with this npc id turned friendly (the chicken: /chicken)
  -- finished by what the client reports (no combat log, nothing protected):
  emote = { emote = "token", npc = true },   -- the player's own emote landed: token ("CHEER", "CHICKEN", "WAVE": the client's EMOTEn_TOKEN), optionally at this npc
  target = { npc = true },                   -- this npc is the player's target
  loot = { id = true, count = true },        -- got this many of the item since the step became current, not from a vendor (loot, gather, craft, quest)
  buy = { id = true, count = true },         -- ... bought from a vendor (bags grew while the vendor window was open)
  equip = { item = true },                   -- wearing the item
  learn = { spell = true },                  -- knows the spell / recipe
  cast = { spell = true, count = true },     -- cast this spell (count times): hearthstone, a craft, skinning, fishing ...
  aura = { spell = true },                   -- has this buff / debuff
  level = { level = true },                  -- character level reached
  area = { map = true, zone = true },        -- is in a map (UiMap id, or one inside it) and / or an area (AreaTable id: zone or sub-zone)
  flight = { node = true },                  -- is on a flight path (node = the taxi node id flown to, optional)
  home = { zone = true },                    -- set the hearthstone at an innkeeper (zone = AreaTable id of the new home, optional)
  objective = { quest = true, index = true, npc = true }, -- an objective of a quest in the log (index: 1 = first; none = all of them), with its
                                             -- counter; npc = the mob to kill for it (its nameplate gets the "Kill 3/10" card)
  interact = { object = true },              -- opened a world object with this id (book, mailbox, chest, herb: its window or its loot)
  manual = {},                               -- the player taps Next
}
G.QUEST_STATES = { accept = true, turnin = true, complete = true }
-- fields a type cannot go without
G.NEEDS = { emote = { "emote" }, target = { "npc" }, loot = { "id" }, buy = { "id" }, equip = { "item" }, learn = { "spell" }, cast = { "spell" },
  aura = { "spell" }, level = { "level" }, train = { "line", "cap" }, objective = { "quest" }, interact = { "object" } }
-- an emote token: letters, digits, '_' (the client's tokens are upper case; any case is accepted)
function G.ValidToken(v) return type(v) == "string" and #v >= 1 and #v <= 24 and v:match("^%a[%w_]*$") ~= nil end
-- target kinds a step can show: highlighted and listed in the step row
G.TARGETS = { "npc", "mob", "object", "item" }

local function num(v) return type(v) == "number" and v == v and v > -1e9 and v < 1e9 end
local function str(v, max) return type(v) == "string" and #v <= max end

-- `act`: what to do with this target, shown over its nameplate ("Buy Special Chicken Feed"). Optional, on a target and on a goal;
-- a short line (the step text's {q:..} / {i:..} markup works in it), never a '|'.
local function ValidAct(v) return str(v, G.MAX_ACT) and v ~= "" and not v:find("|", 1, true) end

local function ValidTarget(t)
  if type(t) ~= "table" then return false end
  for k, v in pairs(t) do
    if k == "id" or k == "count" then if not num(v) then return false end
    elseif k == "name" then if not str(v, 80) then return false end
    elseif k == "act" then if not ValidAct(v) then return false end
    else return false end
  end
  return true
end

local function ValidAt(a)
  if type(a) ~= "table" then return false end
  for k, v in pairs(a) do
    if k ~= "map" and k ~= "x" and k ~= "y" and k ~= "r" then return false end
    if not num(v) then return false end
  end
  return num(a.map) and num(a.x) and num(a.y) and a.x >= 0 and a.x <= 100 and a.y >= 0 and a.y <= 100
end

local STEP_KEYS = { macro = true, btn = true, part = true, section = true, text = true, at = true, npc = true, mob = true, object = true, item = true, done = true, goals = true, note = true, icon = true }

-- `icon`: the picture of a step (its card in the tracker, the label over its NPC), one name of this set. Optional: without it
-- G.Icon picks one from what finishes the step and, for a step the player ticks off, from the words of its text.
G.ICON_NAMES = { "emote", "target", "buy", "loot", "item", "use", "equip", "open", "buff", "note", "talk", "go", "read", "craft", "wait",
  "fight", "skill" }
G.ICONS = {}
for _, name in ipairs(G.ICON_NAMES) do G.ICONS[name] = true end

-- a multi-objective step: `goals` = a list of 1-8 objectives at the same place, each shaped like `done` plus an optional `name`
-- (shown on its row of the step card) and an optional `act` (its line over the nameplate, see ValidAct). The step is done when ALL goals are done. A step has `done` or `goals`, never both.
-- `manual` and `arrive` cannot be goals: a goal has to stay done once it is, and the step has to be able to finish by itself.
G.MAX_GOALS = 8
G.NO_GOAL = { manual = true, arrive = true }

-- one `done` table (or one goal: `goal` = true allows `name` and `act`, and refuses the types above)
local function ValidDone(d, s, where, goal)
  if type(d) ~= "table" or not G.DONE[d.type] then return false, where .. ": unknown " .. (goal and "goal" or "done") .. " type" end
  if goal and G.NO_GOAL[d.type] then return false, where .. ": " .. d.type .. " cannot be a goal" end
  local allowed = G.DONE[d.type]
  for k, v in pairs(d) do
    if k == "name" and goal then
      if not str(v, 80) or v == "" or v:find("|", 1, true) then return false, where .. ": bad name" end
    elseif k == "act" and goal then
      if not ValidAct(v) then return false, where .. ": bad act" end
    elseif k ~= "type" then
      local a = allowed[k]
      if not a then return false, where .. "." .. tostring(k) .. " not allowed for " .. d.type end
      if a == "string" then if type(v) ~= "string" then return false, where .. "." .. k end
      elseif a == "token" then if not G.ValidToken(v) then return false, where .. "." .. k .. " must be an emote token" end
      elseif not num(v) then return false, where .. "." .. k .. " must be a number" end
    end
  end
  if d.type == "quest" and (not num(d.id) or not G.QUEST_STATES[d.state or ""]) then return false, where .. ": quest needs id + state" end
  if d.type == "arrive" and not s.at then return false, where .. ": arrive needs a position" end
  if d.type == "friendly" and not num(d.npc) then return false, where .. ": friendly needs npc" end
  if d.type == "kill" and not num(d.npc) then return false, where .. ": kill needs npc" end
  if d.type == "talk" and not num(d.npc) then return false, where .. ": talk needs npc" end
  if d.type == "item" and not num(d.id) then return false, where .. ": item needs id" end
  if d.type == "skill" and not (num(d.line) and num(d.level)) then return false, where .. ": skill needs line + level" end
  if d.type == "use" and not num(d.item) then return false, where .. ": use needs item" end
  for _, k in ipairs(G.NEEDS[d.type] or {}) do
    if d[k] == nil then return false, where .. ": " .. d.type .. " needs " .. k end
  end
  if d.type == "area" and d.map == nil and d.zone == nil then return false, where .. ": area needs map or zone" end
  return true
end

-- A step's `macro` runs from a secure button the player clicks: only these slash commands, only plain words, never a script.
G.MACRO_CMDS = { target = true, targetexact = true, cheer = true, chicken = true, wave = true, hello = true, bow = true, salute = true,
  thank = true, point = true, dance = true, cry = true, laugh = true, kneel = true, sit = true, stand = true }
G.PLAIN = "^[%w '%-,.]*$" -- what may stand behind a command: nothing that starts another one, a condition or a new line
function G.ValidMacro(text)
  if type(text) ~= "string" or text == "" or #text > 200 then return false end
  local n = 0
  for line in (text .. "\n"):gmatch("(.-)\n") do
    n = n + 1
    local cmd, rest = line:match("^/(%a+)%s*(.*)$")
    if n > 4 or not cmd or not G.MACRO_CMDS[cmd:lower()] then return false end
    if not rest:match(G.PLAIN) then return false end
  end
  return n >= 1
end

-- the macro of the addon's own Target button. The name comes out of a guide, so it has to pass the same check as a macro of a guide:
-- nil when it does not. mark = the client's own command for a target marker ("/tm").
-- /cleartarget first: with nobody of that name around, the mark would land on whoever was targeted before
function G.TargetMacro(name, mark)
  if type(name) ~= "string" or #name > 60 or not name:match("%w") or not name:match(G.PLAIN) then return nil end
  local macro = "/cleartarget\n/targetexact " .. name
  if type(mark) == "string" and mark:match("^/[^%s|;%[%]]+$") then macro = macro .. "\n" .. mark .. " !8" end
  return macro
end

-- `video`: one link to a video of the guide, on YouTube or Facebook. The game cannot open it: the guide list shows it to copy. Only
-- these spellings are kept, so nothing but a video's own address can be in a guide (the website has the same list, video.js).
G.VIDEO = {
  { "^https://www%.youtube%.com/watch%?v=([%w_%-]+)$", 11, 11 },
  { "^https://www%.youtube%.com/shorts/([%w_%-]+)$", 11, 11 },
  { "^https://www%.facebook%.com/reel/(%d+)$", 8, 20 },
  { "^https://www%.facebook%.com/share/r/([%w_%-]+)/$", 6, 20 },
  { "^https://fb%.watch/([%w_%-]+)/$", 4, 20 },
}
function G.ValidVideo(v)
  if type(v) ~= "string" then return false end
  for _, p in ipairs(G.VIDEO) do
    local id = v:match(p[1])
    if id and #id >= p[2] and #id <= p[3] then return true end
  end
  return false
end
-- a link as people copy it (youtu.be, m., tracking parameters ...) -> the spelling above, or nil
function G.VideoUrl(link)
  local host, path = tostring(link or ""):gsub("%s", ""):gsub("^[hH][tT][tT][pP][sS]?://", ""):match("^([%w%.%-]+)/(.*)$")
  if not host then return nil end
  host = host:lower():gsub("^www%.", ""):gsub("^m%.", "")
  local url
  if host == "youtube.com" then
    local id = path:match("^watch/?%?v=([%w_%-]+)") or path:match("^watch/?%?[^#]*&v=([%w_%-]+)")
    local short = path:match("^shorts/([%w_%-]+)")
    id = id or path:match("^live/([%w_%-]+)") or path:match("^embed/([%w_%-]+)")
    url = short and ("https://www.youtube.com/shorts/" .. short) or id and ("https://www.youtube.com/watch?v=" .. id)
  elseif host == "youtu.be" then
    local id = path:match("^([%w_%-]+)")
    url = id and ("https://www.youtube.com/watch?v=" .. id)
  elseif host == "facebook.com" then
    local id = path:match("^reel/(%d+)")
    local share = path:match("^share/r/([%w_%-]+)") -- the Share button of the phone app
    url = id and ("https://www.facebook.com/reel/" .. id) or share and ("https://www.facebook.com/share/r/" .. share .. "/")
  elseif host == "fb.watch" then
    local id = path:match("^([%w_%-]+)")
    url = id and ("https://fb.watch/" .. id .. "/")
  end
  return url and G.ValidVideo(url) and url or nil
end

function G.ValidPart(name) return str(name, 60) and name ~= "" and not name:find("|", 1, true) end
function G.ValidateStep(s, i)
  if type(s) ~= "table" then return false, "step " .. i .. ": not a table" end
  for k in pairs(s) do
    if not STEP_KEYS[k] then return false, "step " .. i .. ": unknown field " .. tostring(k) end
  end
  if not str(s.text, G.MAX_TEXT) or s.text == "" then return false, "step " .. i .. ": text missing or too long" end
  if s.note ~= nil and not str(s.note, G.MAX_TEXT) then return false, "step " .. i .. ": note too long" end
  if s.text:find("|", 1, true) or (s.note and s.note:find("|", 1, true)) then return false, "step " .. i .. ": '|' is not allowed in text" end
  if s.macro ~= nil and not G.ValidMacro(s.macro) then return false, "step " .. i .. ": macro not allowed (only a few safe commands)" end
  if s.btn ~= nil and (not str(s.btn, 14) or s.btn == "" or s.btn:find("|", 1, true)) then return false, "step " .. i .. ": bad button label" end
  if s.section ~= nil and (not str(s.section, 60) or s.section == "" or s.section:find("|", 1, true)) then return false, "step " .. i .. ": bad section name" end
  if s.part ~= nil and not G.ValidPart(s.part) then return false, "step " .. i .. ": bad part name" end
  if s.at ~= nil and not ValidAt(s.at) then return false, "step " .. i .. ": bad position" end
  if s.icon ~= nil and not (type(s.icon) == "string" and G.ICONS[s.icon]) then return false, "step " .. i .. ": unknown icon" end
  for _, k in ipairs(G.TARGETS) do
    if s[k] ~= nil and not ValidTarget(s[k]) then return false, "step " .. i .. ": bad " .. k end
  end
  if s.done ~= nil then
    if s.goals ~= nil then return false, "step " .. i .. ": done and goals together" end
    local ok, err = ValidDone(s.done, s, "step " .. i .. ": done")
    if not ok then return false, err end
  end
  if s.goals ~= nil then
    local gs = s.goals
    if type(gs) ~= "table" or #gs == 0 or #gs > G.MAX_GOALS then return false, "step " .. i .. ": needs 1-" .. G.MAX_GOALS .. " goals" end
    local n = 0
    for k in pairs(gs) do n = n + 1; if not num(k) then return false, "step " .. i .. ": goals must be a list" end end
    if n ~= #gs then return false, "step " .. i .. ": goals must be a list" end
    for k, d in ipairs(gs) do
      local ok, err = ValidDone(d, s, "step " .. i .. ": goal " .. k, true)
      if not ok then return false, err end
    end
  end
  return true
end

-- what finishes a step, as a list: its goals, or its single `done` (no list = a step the player ticks off)
function G.Goals(s)
  if s.goals then return s.goals end
  if s.done then return { s.done } end
  return {}
end

-- ok, err. Rejects anything that is not exactly the format above.
function G.Validate(g)
  if type(g) ~= "table" then return false, "not a guide" end
  if g.v ~= G.VERSION then return false, (type(g.v) == "number" and g.v > G.VERSION) and "made by a newer version of the addon" or "unknown guide version" end
  local keys = { v = 1, id = 1, title = 1, author = 1, faction = 1, minLevel = 1, tags = 1, steps = 1, desc = 1, icon = 1, game = 1, video = 1 }
  for k in pairs(g) do if not keys[k] then return false, "unknown field " .. tostring(k) end end
  if not (type(g.id) == "string" and g.id:match("^[%w%-_]+$") and #g.id <= 60) then return false, "bad id" end
  if not str(g.title, G.MAX_TITLE) or g.title == "" then return false, "title missing or too long" end
  -- `game`: the version of WoW a guide is for (a key of Game.lua), absent = WoW Forever. Quests, NPCs and places have other ids in another one
  local game = g.game == nil and "forever" or g.game
  if game ~= GF.Game.key then
    local known = type(game) == "string" and GF.Games[game]
    return false, known and ("this guide is for " .. known.name .. ", you play " .. GF.Game.name) or "made for a version of the game this addon does not know"
  end
  if g.author ~= nil and not str(g.author, 60) then return false, "author too long" end
  if g.desc ~= nil and not str(g.desc, 600) then return false, "description too long" end
  if g.video ~= nil and not G.ValidVideo(g.video) then return false, "the video has to be a YouTube or Facebook Reel link" end
  if g.faction ~= nil and g.faction ~= "both" and g.faction ~= "Alliance" and g.faction ~= "Horde" then return false, "bad faction" end
  if g.minLevel ~= nil and not num(g.minLevel) then return false, "bad minLevel" end
  if g.icon ~= nil and not num(g.icon) then return false, "bad icon" end
  if g.tags ~= nil then
    if type(g.tags) ~= "table" or #g.tags > 8 then return false, "bad tags" end
    for k, t in pairs(g.tags) do if not (num(k) and str(t, 30)) then return false, "bad tags" end end
  end
  if type(g.steps) ~= "table" or #g.steps == 0 or #g.steps > G.MAX_STEPS then return false, "needs 1-" .. G.MAX_STEPS .. " steps" end
  local n = 0
  for k in pairs(g.steps) do n = n + 1; if not num(k) then return false, "steps must be a list" end end
  if n ~= #g.steps then return false, "steps must be a list" end
  for i, s in ipairs(g.steps) do
    local ok, err = G.ValidateStep(s, i)
    if not ok then return false, err end
  end
  -- parts: every step is in one, and each has its own name (the player's place in a part is kept under it)
  local seen = {}
  for i, s in ipairs(g.steps) do
    if s.part then
      if not g.steps[1].part then return false, "step 1 needs a part name too" end
      if seen[s.part] then return false, "step " .. i .. ": two parts have the same name" end
      seen[s.part] = true
    end
  end
  return true
end

-- how a step is listed: icon kind (a step with goals takes the kind of its first goal)
function G.Kind(s)
  local first = s.done or (s.goals and s.goals[1])
  local d = first and first.type
  if d == "quest" then return first.state == "accept" and "accept" or "turnin" end
  if d == "kill" then return "kill" end
  if d == "talk" then return "talk" end
  if d == "item" or d == "use" or d == "loot" or d == "buy" or d == "equip" then return "item" end
  if d == "skill" then return "skill" end
  if s.at and not d then return "go" end
  return d or "manual"
end

-- the picture of a step: an icon name and whether the guide chose it. Names: the set above, plus "accept" / "turnin" (quest
-- steps) and "step" (footprints: nothing better is known); never an empty box.
-- Words that pick the icon of a step the player ticks off, first match wins (whole words of the plain text, lower case).
local WORDS = {
  { "emote", "type /", "/%a+", "emote", "wave", "cheer", "dance", "bow", "salute" },
  { "target", "target", "select", "find" },
  { "buy", "buy", "purchase", "vendor" },
  { "open", "open" },
  { "loot", "loot", "pick up", "gather", "collect" },
  { "equip", "equip", "wear" },
  { "use", "use", "click", "drink", "eat" },
  { "talk", "talk", "speak", "ask", "tell" },
  { "read", "read" },
  { "craft", "craft", "make", "cook", "forge", "sew" },
  { "wait", "wait", "until" },
  { "fight", "kill", "fight", "attack", "slay", "defeat" },
  { "skill", "train", "learn" },
  { "go", "go", "walk", "run", "ride", "fly", "travel", "swim", "jump", "enter", "follow", "head" },
}
-- the picture of the new self-finishing types; a quest objective / a world object takes the words of the text first (below)
local TYPE_ICON = { emote = "emote", friendly = "emote", target = "target", learn = "skill", level = "skill", train = "skill", cast = "use", aura = "buff",
  area = "go", flight = "go", home = "talk" }
local TYPE_FALLBACK = { objective = "fight", interact = "open", manual = "note" }
local function HasWord(text, w)
  if w:find("/", 1, true) then return text:find(w) ~= nil end
  return text:find("%f[%a]" .. w .. "%f[%A]") ~= nil
end
function G.Icon(s)
  if s.icon and G.ICONS[s.icon] then return s.icon, true end
  local kind = G.Kind(s)
  local first = s.done or (s.goals and s.goals[1])
  local text = G.Plain(s.text or ""):lower()
  if kind == "accept" or kind == "turnin" or kind == "talk" or kind == "skill" then return kind, false end
  if kind == "kill" then return "fight", false end
  if kind == "go" or kind == "arrive" then return "go", false end
  if kind == "item" then
    if first.type == "use" or first.type == "equip" or first.type == "buy" or first.type == "loot" then return first.type, false end
    if HasWord(text, "buy") or HasWord(text, "purchase") then return "buy", false end
    return (HasWord(text, "loot") or (s.mob and not s.npc)) and "loot" or "item", false
  end
  if TYPE_ICON[kind] then return TYPE_ICON[kind], false end
  for _, row in ipairs(WORDS) do
    for k = 2, #row do
      if HasWord(text, row[k]) then return row[1], false end
    end
  end
  return TYPE_FALLBACK[kind] or "step", false
end

-- what finishes a step or a goal, in a few words ("Done when ..."), as the website says it
local function times(d, one) return (d.count or 1) > 1 and (" " .. d.count) or one or "" end
local FINISH = {
  arrive = "you reach the spot", manual = "you press Next", talk = "you talk to them", objective = "the quest objective is done",
  use = "you use the item", equip = "you equip the item", target = "you target them", friendly = "it turns friendly", interact = "you open it",
  area = "you are in the area", flight = "you take the flight", home = "your hearthstone is set", learn = "you know the spell", aura = "you have the buff",
  quest = function(d) return ({ accept = "the quest is accepted", complete = "the quest is complete", turnin = "the quest is turned in" })[d.state] end,
  kill = function(d) return "you kill" .. times(d, " it") end, item = function(d) return "you have" .. times(d, " it") end,
  loot = function(d) return "you loot" .. times(d, " it") end, buy = function(d) return "you buy" .. times(d, " it") end,
  emote = function(d) return "you /" .. d.emote:lower() end, level = function(d) return "you reach level " .. d.level end,
  skill = function(d) return "your skill reaches " .. d.level end, train = function(d) return "your skill cap is " .. d.cap end,
  cast = function(d) return "you cast it" .. ((d.count or 1) > 1 and (" " .. d.count .. " times") or "") end,
}
function G.Finish(d)
  local f = FINISH[d and d.type or "manual"]
  return type(f) == "function" and f(d) or f or ""
end

-- step text markup -> colored text: {q:Quest name} gold, {n:Npc or place} green, {d:details} grey, {i:Item} white-blue
-- light = for a light window: the same colours, dark enough to read there
local COLORS = { q = "ffd100", n = "5fd35f", d = "9d9d9d", i = "6fb6ff" }
local ON_LIGHT = { q = "714900", n = "175824", d = "4f6664", i = "0f4b8d" }
-- tip(letter, name) -> "quest:7": the name becomes a link with that address, for its tooltip (Tracker.lua S.Links)
function G.Render(text, light, tip)
  local colors = light and ON_LIGHT or COLORS
  return (text:gsub("{(%a):([^{}]*)}", function(k, v)
    if not colors[k] then return nil end
    local address = tip and k ~= "d" and tip(k, v)
    local colored = "|cff" .. colors[k] .. v .. "|r"
    return address and ("|Hog:" .. address .. "|h" .. colored .. "|h") or colored
  end))
end

-- what a name in a step's text is: the step says so itself, else the one thing of that kind its objectives count.
-- The website does the same and also knows names that only one thing of the game has.
local COUNTS = { quest = { "quest", "id" }, objective = { "quest", "quest" }, item = { "item", "id" }, loot = { "item", "id" }, buy = { "item", "id" },
  use = { "item", "item" }, equip = { "item", "item" }, kill = { "npc", "npc" }, talk = { "npc", "npc" }, target = { "npc", "npc" }, friendly = { "npc", "npc" },
  emote = { "npc", "npc" }, interact = { "object", "object" }, learn = { "spell", "spell" }, cast = { "spell", "spell" }, aura = { "spell", "spell" } }
function G.GoalTip(d)
  local c = COUNTS[d.type]
  return c and d[c[2]] and (c[1] .. ":" .. d[c[2]]) or nil
end
-- zone(name) -> the UiMap id of a zone (the caller asks the client)
function G.TipOf(s, zone)
  local own, all = {}, s.goals or (s.done and { s.done }) or {}
  for _, d in ipairs(all) do if d.name then own[d.name] = G.GoalTip(d) end end
  for _, k in ipairs({ "item", "object", "npc", "mob" }) do
    local t = s[k]
    if t and t.id and t.name then own[t.name] = (k == "mob" and "npc" or k) .. ":" .. t.id end
  end
  local function Only(letter, kind)
    local tip, name
    for _, d in ipairs(all) do
      local t = G.GoalTip(d)
      if t and t:match("^%a+") == kind then
        if tip and tip ~= t then return nil end
        tip = t
      end
    end
    for v in s.text:gmatch("{" .. letter .. ":([^{}]*)}") do
      if name and name ~= v then return nil end
      name = v
    end
    return tip
  end
  return function(letter, name)
    if name:sub(1, 1) == "/" then return nil end -- a command to type
    if own[name] then return own[name] end
    if letter == "q" then return Only("q", "spell") or Only("q", "quest") end
    if letter == "n" then local id = zone and zone(name); return id and ("zone:" .. id) or nil end
    if letter == "i" then return Only("i", "item") end
  end
end
function G.Plain(text) return (text:gsub("{%a:([^{}]*)}", "%1")) end

-- Sections: a step with a `section` field starts a new section (named by it) that runs until the next one; steps before the first
-- named step form an unnamed section 1 (named after the guide). Returns { {name=, from=, to=}, ... } and a step -> section index map.
function G.Sections(g)
  local list, of = {}, {}
  for i, s in ipairs(g.steps) do
    if s.section or s.part or #list == 0 then
      list[#list + 1] = { name = s.section or s.part or g.title, from = i, to = i }
    end
    local sec = list[#list]
    sec.to = i
    of[i] = #list
  end
  return list, of
end

-- Parts: a guide can hold several small guides ("Top 15 pets": one part for each pet). A step with a `part` field starts one. The
-- player does them in any order; each has its own step numbers and its own progress. Returns { {name=, from=, to=}, ... }, empty
-- for a guide without parts.
function G.Parts(g)
  local list = {}
  for i, s in ipairs(g.steps) do
    if s.part then list[#list + 1] = { name = s.part, from = i, to = i }
    elseif list[1] then list[#list].to = i end
  end
  return list
end
-- one part as a guide of its own (same id; `whole` = the guide it is from, `part` = its number): what the runner and the tracker work with
local last, views
function G.Part(g, k)
  if last ~= g then last, views = g, {} end
  if views[k] then return views[k] end
  local list = G.Parts(g)
  local p = list[k]
  if not p then return end
  local v = { v = g.v, id = g.id, title = p.name, author = g.author, faction = g.faction, minLevel = g.minLevel, tags = g.tags, steps = {}, whole = g, part = k, parts = list }
  for i = p.from, p.to do v.steps[#v.steps + 1] = g.steps[i] end
  views[k] = v
  return v
end
