-- Open Guide: the runner. Knows the guide being followed and the current step, finishes steps by itself
-- (arrive, kill, quest, item, skill, talk, emote, loot, buy, cast, ... : every type of Guide.DONE but "manual") and waits for the
-- player's tap on "manual" ones. Progress is per character.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local R = { listeners = {} }
GF.Run = R

-- the game, behind one table so tests can fake it
local Env = {}
R.Env = Env
function Env.questLogged(id) return C_QuestLog and C_QuestLog.GetLogIndexForQuestID and (C_QuestLog.GetLogIndexForQuestID(id) or 0) > 0 or false end
function Env.questDone(id) return C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id) or false end
function Env.questComplete(id) return C_QuestLog and C_QuestLog.IsComplete and C_QuestLog.IsComplete(id) or false end
function Env.friendlyNow(npc) -- the unit in the target frame is this npc and is friendly (green)
  local ok, res = pcall(function()
    if not UnitExists("target") then return false end
    local guid = UnitGUID("target")
    if type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then return false end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if tonumber(id) ~= npc then return false end
    local r = UnitReaction("target", "player")
    return type(r) == "number" and r >= 5
  end)
  return ok and res or false
end
function Env.items(id) return GF.Have and GF.Have(id) or 0 end
-- a value the client lets addons read (see Plain below for numbers)
local function Open_(v) return v ~= nil and not (type(issecretvalue) == "function" and issecretvalue(v)) end
local function Try(fn, ...) local ok, a, b, c = pcall(fn, ...); if ok then return a, b, c end end
-- the npc id of a unit ("target", "npc"); nil for players, objects, nothing
function Env.unitNpc(unit)
  return Try(function()
    if not UnitExists(unit) then return end
    local guid = UnitGUID(unit)
    if type(guid) ~= "string" or not Open_(guid) then return end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
  end)
end
local levelSeen = 0 -- PLAYER_LEVEL_UP names the new level before UnitLevel does
function Env.level()
  local l = Try(function() local v = UnitLevel("player"); return type(v) == "number" and Open_(v) and v or 0 end) or 0
  return math.max(l, levelSeen)
end
function Env.knows(spell)
  return Try(function()
    if IsPlayerSpell and IsPlayerSpell(spell) then return true end
    if IsSpellKnown and IsSpellKnown(spell) then return true end
    local c = GF.Char and GF.Char()
    return c and c.known and c.known[spell] and true or false
  end) or false
end
function Env.equipped(item)
  return Try(function() return C_Item and C_Item.IsEquippedItem and C_Item.IsEquippedItem(item) and true or false end) or false
end
function Env.aura(spell)
  return Try(function()
    local a = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and C_UnitAuras.GetPlayerAuraBySpellID(spell)
    return a ~= nil and Open_(a)
  end) or false
end
function Env.onTaxi() return Try(function() return UnitOnTaxi and UnitOnTaxi("player") and true or false end) or false end
function Env.merchant() -- a vendor window is open (or was a moment ago: the bags can change just after it closes)
  return Try(function()
    if MerchantFrame and MerchantFrame:IsShown() then return true end
    return GF.merchantAt ~= nil and GetTime() - GF.merchantAt < 2
  end) or false
end
-- the name of an area (AreaTable id): the client's own, so it matches the zone texts in every language
function Env.areaName(zone) return Try(function() local n = C_Map.GetAreaInfo(zone); return type(n) == "string" and n ~= "" and n or nil end) end
function Env.zoneNames() -- the texts the client shows for where the player is
  local out = {}
  for _, fn in ipairs({ GetSubZoneText, GetZoneText, GetRealZoneText, GetMinimapZoneText }) do
    local n = fn and Try(fn)
    if type(n) == "string" and Open_(n) and n ~= "" then out[n] = true end
  end
  return out
end
function Env.maps() -- the player's map and the maps it lies in: { [ui map id] = true }
  local out = {}
  Try(function()
    local m = C_Map.GetBestMapForUnit("player")
    for _ = 1, 8 do
      if type(m) ~= "number" or not Open_(m) or m == 0 or out[m] then break end
      out[m] = true
      local info = C_Map.GetMapInfo(m)
      m = info and info.parentMapID
    end
  end)
  return out
end
function Env.inArea(d)
  if d.map and not Env.maps()[d.map] then return false end
  if d.zone then
    local name = Env.areaName(d.zone)
    if not name or not Env.zoneNames()[name] then return false end
  end
  return (d.map or d.zone) and true or false
end
function Env.homeIs(zone)
  local name = Env.areaName(zone)
  return name ~= nil and Try(function() return GetBindLocation() == name end) or false
end
-- a quest objective: have, need, finished (index nil = all objectives added up); nil when the quest is not in the log
function Env.objective(quest, index)
  return Try(function()
    local list = C_QuestLog.GetQuestObjectives(quest)
    if type(list) ~= "table" or #list == 0 then return end
    local have, need, fin = 0, 0, true
    for k, o in ipairs(list) do
      if not index or index == k then
        local h, n = o.numFulfilled, o.numRequired
        if type(h) ~= "number" or not Open_(h) then h = o.finished and 1 or 0 end
        if type(n) ~= "number" or not Open_(n) or n < 1 then n = 1 end
        have, need, fin = have + math.min(h, n), need + n, fin and (o.finished and true or false)
      end
    end
    if need == 0 then return end
    return have, need, fin
  end)
end
function Env.skill(line) return GF.Skill and select(1, GF.Skill(line)) or 0 end
function Env.skillCap(line) return GF.Skill and select(2, GF.Skill(line)) or 0 end
-- a number the client lets addons work with (it hides some values in fights: a "secret" value cannot be compared or added)
local function Plain(v) return type(v) == "number" and not (type(issecretvalue) == "function" and issecretvalue(v)) end
function Env.pos()
  if not (C_Map and C_Map.GetBestMapForUnit) then return end
  local map = C_Map.GetBestMapForUnit("player")
  if not Plain(map) then return end
  local p = map and C_Map.GetPlayerMapPosition(map, "player")
  if p then
    local x, y = p:GetXY()
    if Plain(x) and Plain(y) then return map, x * 100, y * 100 end
  end
end
-- the player in world yards: x (north), y (west), continent / instance id
function Env.me()
  if UnitPosition then
    local x, y, _, inst = UnitPosition("player")
    if Plain(x) and Plain(y) then return x, y, inst end
  end
  -- no world position (inside an instance): through the map
  local map, mx, my = Env.pos()
  if not map then return end
  local c, w = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(mx / 100, my / 100))
  if w then return w.x, w.y, c end
end
-- a guide spot in world yards: x, y, continent (worked out once per spot)
local spots = setmetatable({}, { __mode = "k" })
function Env.spot(at)
  local s = spots[at]
  if not s then
    local c, w = C_Map.GetWorldPosFromMapPos(at.map, CreateVector2D(at.x / 100, at.y / 100))
    if not w then return end
    s = { w.x, w.y, c }
    spots[at] = s
  end
  return s[1], s[2], s[3]
end
function Env.facing() local a = GetPlayerFacing and GetPlayerFacing(); return Plain(a) and a or nil end
-- the player on a map he is not "on" (the spot's zone map while he stands in a sub-zone or city map of the same continent)
function Env.posOn(map)
  local x, y, inst = Env.me()
  if not x or not C_Map.GetMapPosFromWorldPos then return end
  local _, p = C_Map.GetMapPosFromWorldPos(inst, CreateVector2D(x, y), map)
  if p and p.x >= 0 and p.x <= 1 and p.y >= 0 and p.y <= 1 then return p.x * 100, p.y * 100 end
end

function Env.distance(at) -- map percent units on the spot's map; nil when the player is not on it
  local map, x, y = Env.pos()
  if not map then return end
  if map ~= at.map then
    local ok, px, py = pcall(Env.posOn, at.map)
    if not (ok and px) then return end
    x, y = px, py
  end
  return math.sqrt((x - at.x) ^ 2 + (y - at.y) ^ 2)
end

-- pure: yards between two world points; the angle (radians, counter-clockwise) to turn an up-pointing arrow so it points from
-- p to t for a player facing `facing`. World x runs north, y runs west; facing 0 = north, growing counter-clockwise (pi/2 = west).
function R.Yards(px, py, tx, ty) return math.sqrt((tx - px) ^ 2 + (ty - py) ^ 2) end
function R.Bearing(px, py, tx, ty, facing) return math.atan2(ty - py, tx - px) - facing end

-- real yards to a spot (nil on another continent or when the client cannot tell)
function Env.yards(at)
  local ok, d = pcall(function()
    local px, py, inst = Env.me()
    local tx, ty, c = Env.spot(at)
    if not px or not tx or inst ~= c then return end
    return R.Yards(px, py, tx, ty)
  end)
  return ok and d or nil
end

-- angle to turn an up-pointing arrow so it points at a spot, seen from the way the player faces (nil when unknown)
function Env.bearing(at)
  local ok, a = pcall(function()
    local px, py, inst = Env.me()
    local tx, ty, c = Env.spot(at)
    local facing = Env.facing()
    if not px or not tx or inst ~= c or not facing then return end
    return R.Bearing(px, py, tx, ty, facing)
  end)
  return ok and a or nil
end

local DEFAULT_RADIUS = 1.2 -- map percent

local function State()
  local c = GF.Char()
  c.run = c.run or {}
  return c.run
end

-- the guide being followed. Of a guide with parts: the part the player is in, as a guide of its own (Guide.lua G.Part), so steps
-- are counted inside the part everywhere. R.Whole() = all of it.
function R.Whole() local st = State(); return st.id and GF.Library.Get(st.id) or nil end
local function PartNo(g, st) -- the number of the part the player is in; nil: the guide has none
  if not g.steps[1].part then return end
  if st.part then for k, p in ipairs(GF.Guide.Parts(g)) do if p.name == st.part then return k end end end
  return 1
end
function R.Guide()
  local g, st = R.Whole(), State()
  if not g or not g.steps[1].part then return g end
  if R.of ~= g or R.ofPart ~= (st.part or "") then R.of, R.ofPart, R.ofView = g, st.part or "", GF.Guide.Part(g, PartNo(g, st)) end
  return R.ofView
end
function R.Index() return State().step or 1 end
function R.Step() local g = R.Guide(); return g and g.steps[R.Index()], R.Index() end
-- kills counted for a step: of its single `done`, or of goal number `k` of a step with goals (kept apart: st.gprog[step][k])
function R.Progress(i, k)
  local st = State()
  i = i or R.Index()
  if k then local p = st.gprog and st.gprog[i]; return p and p[k] or 0 end
  return st.prog and st.prog[i] or 0
end
function R.Subscribe(fn) R.listeners[#R.listeners + 1] = fn end
local function Fire() for _, fn in ipairs(R.listeners) do pcall(fn) end end
R.Fire = Fire
-- the builder's recorder watches what the runner hears, guide or no guide: fn(event, ...) for every event of the frame below,
-- plus "OG_EMOTE" (token, npc id: the player's emote went out) and "OG_TAXI" (node id, node name: a flight was picked)
R.watchers = {}
function R.Watch(fn) R.watchers[#R.watchers + 1] = fn end
local function Notify(...) for _, fn in ipairs(R.watchers) do pcall(fn, ...) end end

-- what the guide itself remembers of an objective (step i, goal k or the single `done`): seen = it happened, prog = how many
local function GetSeen(st, i, k)
  if k then return st.gseen and st.gseen[i] and st.gseen[i][k] or false end
  return st.seen and st.seen[i] or false
end
local function SetSeen(st, i, k)
  if k then
    st.gseen = st.gseen or {}
    st.gseen[i] = st.gseen[i] or {}
    st.gseen[i][k] = true
  else
    st.seen = st.seen or {}
    st.seen[i] = true
  end
end
local function AddProg(st, i, k, n)
  if k then
    st.gprog = st.gprog or {}
    st.gprog[i] = st.gprog[i] or {}
    st.gprog[i][k] = (st.gprog[i][k] or 0) + n
  else
    st.prog = st.prog or {}
    st.prog[i] = (st.prog[i] or 0) + n
  end
end
-- a condition that can turn false again (in an area, a buff, the target): once seen true on the current step it stays done, so
-- a goal keeps its tick while the others are open. Not while the step waits after a restart: then it has to be seen false first.
local function Latch(i, k, live)
  local st = State()
  if GetSeen(st, i, k) then return true end
  if live and i == st.step and st.armed ~= i then SetSeen(st, i, k) end
  return live and true or false
end
local function B(v) return v and true or false, v and 1 or 0, 1 end

-- one objective `d` of step `s` (number `i`): done, have, need. `k` = its place in s.goals, nil for the step's single `done`.
local function CheckOne(s, i, d, k)
  local t = d.type
  if t == "manual" then return false, 0, 1 end
  if t == "quest" then
    -- a repeatable quest (CLUCK!) is never "flagged completed": the hand-in itself (QUEST_TURNED_IN) is remembered per step
    local done = Env.questDone(d.id) or GetSeen(State(), i, k)
    if d.state == "accept" then done = done or Env.questLogged(d.id)
    elseif d.state ~= "turnin" then done = done or Env.questComplete(d.id) end
    return done, done and 1 or 0, 1
  elseif t == "kill" then
    local need = d.count or 1
    local have = R.Progress(i, k)
    return have >= need, have, need
  elseif t == "item" then
    local need = d.count or 1
    local have = Env.items(d.id)
    return have >= need, have, need
  elseif t == "skill" then
    local have = Env.skill(d.line)
    return have >= d.level, have, d.level
  elseif t == "arrive" then
    local dist = Env.distance(s.at)
    return dist ~= nil and dist <= (s.at.r or DEFAULT_RADIUS), 0, 1
  elseif t == "friendly" then
    return B(Latch(i, k, Env.friendlyNow(d.npc)))
  elseif t == "talk" or t == "use" or t == "emote" or t == "interact" then
    return B(GetSeen(State(), i, k))
  elseif t == "cast" or t == "loot" or t == "buy" then
    local need = d.count or 1
    local have = math.min(R.Progress(i, k), need)
    return have >= need, have, need
  elseif t == "train" then
    return B(Env.skillCap(d.line) >= d.cap)
  elseif t == "level" then
    local have = math.min(Env.level(), d.level)
    return have >= d.level, have, d.level
  elseif t == "learn" then
    return B(GetSeen(State(), i, k) or Env.knows(d.spell))
  elseif t == "target" then
    return B(Latch(i, k, Env.unitNpc("target") == d.npc))
  elseif t == "equip" then
    return B(Latch(i, k, Env.equipped(d.item)))
  elseif t == "aura" then
    return B(Latch(i, k, Env.aura(d.spell)))
  elseif t == "area" then
    return B(Latch(i, k, Env.inArea(d)))
  elseif t == "flight" then
    return B(Latch(i, k, Env.onTaxi() and (d.node == nil or R.taxiNode == d.node)))
  elseif t == "home" then
    return B(GetSeen(State(), i, k) or (d.zone ~= nil and Latch(i, k, Env.homeIs(d.zone))))
  elseif t == "objective" then
    if Env.questDone(d.quest) then return true, 1, 1 end
    local have, need, fin = Env.objective(d.quest, d.index)
    if not have then return false, 0, 1 end
    if fin or Env.questComplete(d.quest) then return true, need, need end
    return false, have, need
  end
  return false, 0, 1
end

-- every objective of a step with its state: { { goal =, k =, done =, have =, need = }, ... } (one entry for a single `done`)
function R.Goals(s, i)
  local out = {}
  if s.goals then
    for k, d in ipairs(s.goals) do
      local done, have, need = CheckOne(s, i, d, k)
      out[k] = { goal = d, k = k, done = done, have = have, need = need }
    end
  elseif s.done then
    local done, have, need = CheckOne(s, i, s.done)
    out[1] = { goal = s.done, done = done, have = have, need = need }
  end
  return out
end

-- done, have, need. A step with goals is done when all of them are; have / need then count the goals.
function R.Check(s, i)
  if s.goals then
    local have = 0
    for k, d in ipairs(s.goals) do if CheckOne(s, i, d, k) then have = have + 1 end end
    return have >= #s.goals, have, #s.goals
  end
  if not s.done then return false, 0, 1 end
  return CheckOne(s, i, s.done)
end

-- standing on the step's spot (inside its radius)
function R.Arrived(s)
  if not s.at then return false end
  local dist = Env.distance(s.at)
  return dist ~= nil and dist <= (s.at.r or DEFAULT_RADIUS)
end

-- the objectives of the current step that are of one type and still open: calls fn(d, k) for each (k nil for a single `done`)
local function Open(t, fn)
  local s, i = R.Step()
  if not s then return end
  if s.goals then
    for k, d in ipairs(s.goals) do
      if d.type == t and not CheckOne(s, i, d, k) then fn(d, k, i) end
    end
  elseif s.done and s.done.type == t then
    fn(s.done, nil, i)
  end
end

-- npc ids the current step still wants dead
local function WantsKill(id)
  local yes = false
  if id then Open("kill", function(d) if d.npc == id then yes = true end end) end
  return yes
end
R.WantsKill = WantsKill

-- the current step's loot / buy objectives count what the bags gain while the step is current: the count each item had when
-- the step became current (st.base), brought up to date at every bag change
local function Baseline()
  local st = State()
  local s, i = R.Step()
  if not s then st.base = nil; return end
  if st.base and st.base.step == i then return st.base end
  local b = { step = i, n = {} }
  for k, d in ipairs(GF.Guide.Goals(s)) do
    if d.type == "loot" or d.type == "buy" then b.n[k] = Env.items(d.id) end
  end
  st.base = next(b.n) and b or nil
  return b
end

function R.OnBags()
  local st = State()
  local s, i = R.Step()
  if not s then return end
  local b = Baseline()
  local shop, hit = nil, false
  for k, d in ipairs(GF.Guide.Goals(s)) do
    if d.type == "loot" or d.type == "buy" then
      local now = Env.items(d.id)
      local last = b.n[k] or now
      if now > last then
        if shop == nil then shop = Env.merchant() end
        if (d.type == "buy") == shop then AddProg(st, i, s.goals and k or nil, now - last); hit = true end
      end
      b.n[k] = now
    end
  end
  return hit
end

-- finish every step that is done, from the current one on
function R.Evaluate()
  local g = R.Guide()
  if not g then return end
  local st, moved = State(), false
  while st.step <= #g.steps do
    local s = g.steps[st.step]
    -- a step restarted by hand waits until its condition has been seen false once (the chicken still friendly, the item still in the bags)
    if st.armed == st.step then
      if R.Check(s, st.step) then break end
      st.armed = nil
    end
    if not R.Check(s, st.step) then break end
    st.step = st.step + 1; moved = true
  end
  if st.step > #g.steps then st.finished = true end
  Baseline()
  if moved then st.view = nil; Fire() end
  return moved
end

-- what the runner remembers of the guide, or of the part it is in
local PLACE = { "step", "prog", "seen", "gprog", "gseen", "finished", "view", "armed", "base" }
local function Fresh(st) for _, k in ipairs(PLACE) do st[k] = nil end; st.step, st.prog, st.seen = 1, {}, {} end
-- go to part k: the place in the part being left is kept (st.parts, by the part's name), the one in part k comes back
local function Enter(st, list, k)
  local now = st.part or list[1].name
  if not list[k] or list[k].name == now then st.part = now; return end
  local keep, back = {}, st.parts and st.parts[list[k].name]
  for _, f in ipairs(PLACE) do keep[f] = st[f] end
  st.parts = st.parts or {}
  st.parts[now], st.parts[list[k].name] = keep, nil
  Fresh(st)
  if back then for _, f in ipairs(PLACE) do st[f] = back[f] end end
  st.part, st.base = list[k].name, nil
end
function R.GoPart(k)
  local g, st = R.Whole(), State()
  if not g then return end
  local list = GF.Guide.Parts(g)
  if not list[k] then return end
  Enter(st, list, k)
  R.Evaluate(); Fire()
end
-- how far the player is: a list { name, done, total, current }, one for each part
function R.PartList()
  local g, st, out = R.Whole(), State(), {}
  if not g then return out end
  local now = PartNo(g, st)
  for k, p in ipairs(GF.Guide.Parts(g)) do
    local place, total = k == now and st or st.parts and st.parts[p.name], p.to - p.from + 1
    out[k] = { name = p.name, total = total, done = place and math.min(total, (place.step or 1) - 1) or 0, current = k == now }
  end
  return out
end

-- from: a step number, counted through the whole guide
function R.Start(id, from)
  local g = GF.Library.Get(id)
  if not g then return false end
  local st = State()
  if st.id ~= id then st.id, st.part, st.parts = id, nil, nil; Fresh(st) end
  local list = GF.Guide.Parts(g)
  if from and list[1] then
    for k, p in ipairs(list) do if from >= p.from and from <= p.to then Enter(st, list, k); from = from - p.from + 1; break end end
  end
  if from then st.step = from end
  R.Evaluate(); Fire()
  return true
end

function R.Stop() local st = State(); for _, k in ipairs(PLACE) do st[k] = nil end; st.id, st.part, st.parts = nil, nil, nil; Fire() end
-- Start over from step i: what the guide counted for steps i and later is forgotten (kills, talks, "friendly"); what the game itself
-- knows (quests, bags, skill) still counts, so a step whose real condition holds finishes again at once.
function R.RestartFrom(i)
  local g, st = R.Guide(), State()
  if not g then return end
  i = math.max(1, math.min(#g.steps, i))
  for _, t in ipairs({ "prog", "seen", "gprog", "gseen" }) do
    local m = st[t]
    if m then for k in pairs(m) do if type(k) == "number" and k >= i then m[k] = nil end end end
  end
  st.step, st.finished, st.view, st.armed, st.base = i, nil, nil, i, nil
  Fire()
  R.Evaluate()
end
function R.Armed() local st = State(); return st.armed ~= nil and st.armed == st.step end
function R.Restart() local st = State(); local id = st.id; st.id = nil; R.Start(id) end

-- The step the player has reached (Index) only moves forward: by the guide itself, or by hand (Next on a manual step, a jump
-- ahead). Going back to read an earlier step only changes what is on screen (View); the reached step stays where it was.
function R.View() local st = State(); return st.view or st.step end
function R.Goto(i)
  local g, st = R.Guide(), State()
  if not g then return end
  i = math.max(1, math.min(#g.steps + 1, i))
  if i < st.step then st.view = i; Fire(); return end
  st.view, st.armed = nil, nil
  st.step = i; st.finished = st.step > #g.steps or nil
  Baseline()
  Fire()
end
function R.Next() local v, st = R.View(), State(); R.Goto(v < st.step and v + 1 or st.step + 1) end
function R.Prev() R.Goto(R.View() - 1) end

-- events -> progress
local function NpcId(guid)
  if type(guid) ~= "string" then return end
  local kind, _, _, _, _, id = strsplit("-", guid)
  if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end
R.NpcId = NpcId

-- a kill of this npc: one more for every open kill objective of the current step that wants it
function R.OnKill(guid)
  local id = NpcId(guid)
  if not id then return end
  local st, hit = State(), false
  Open("kill", function(d, k, i)
    if d.npc ~= id then return end
    hit = true
    AddProg(st, i, k, 1)
  end)
  if hit then R.Evaluate(); Fire() end
end

-- a dead unit by GUID: counted once, and only while the current step wants that mob
local dead = {}
function R.OnDead(guid)
  if type(guid) ~= "string" or dead[guid] or not WantsKill(NpcId(guid)) then return end
  dead[guid] = true
  R.OnKill(guid)
end

-- objectives that are an event (talk, use, emote, ...): remembered per step, or per goal of a step. `field` = `value` picks
-- the objectives it is for; `field` may be a function(d) instead.
local function Seen(t, field, value)
  local st, hit = State(), false
  Open(t, function(d, k, i)
    if type(field) == "function" then if not field(d) then return end
    elseif d[field] ~= value then return end
    hit = true
    SetSeen(st, i, k)
  end)
  if hit then R.Evaluate(); Fire() end
  return hit
end

function R.OnNpc(guid)
  local id = NpcId(guid)
  if id then Seen("talk", "npc", id) end
end

function R.OnUse(item) Seen("use", "item", item) end

-- the player's own emote went out: `token` as the client names it ("CHEER"), `npc` = the npc id it was aimed at (nil: no npc)
function R.OnEmote(token, npc)
  if type(token) ~= "string" then return end
  token = token:upper()
  return Seen("emote", function(d) return d.emote:upper() == token and (d.npc == nil or d.npc == npc) end)
end

-- a spell of the player went off: one more for every open cast objective of that spell
function R.OnCast(spell)
  local st, hit = State(), false
  Open("cast", function(d, k, i)
    if d.spell ~= spell then return end
    hit = true
    AddProg(st, i, k, 1)
  end)
  if hit then R.Evaluate(); Fire() end
  return hit
end

function R.OnLearn(spell) return Seen("learn", "spell", spell) end
function R.OnHome() return Seen("home", function(d) return d.zone == nil or Env.homeIs(d.zone) end) end

-- a window or a loot list opened from a world object / a creature: GUID "GameObject-0-..-<id>-.." finishes interact objectives;
-- a creature the player can loot is one he killed
function R.OnSource(guid, loot)
  if type(guid) ~= "string" then return end
  local kind, _, _, _, _, id = strsplit("-", guid)
  if kind == "GameObject" then return Seen("interact", "object", tonumber(id)) end
  if loot and (kind == "Creature" or kind == "Vehicle") then R.OnDead(guid) end
end

-- the current step has an open objective of this type
local function Has(t)
  local yes = false
  Open(t, function() yes = true end)
  return yes
end
R.Has = Has

-- emotes: the client's own emote call names the token ("CHEER") in every language; the emote counts when the server's line for it
-- ("You cheer at Chicken.", CHAT_MSG_TEXT_EMOTE from the player) arrives right after. Hooks only watch: nothing is called.
local pendingEmote
local function EmoteCalled(token)
  if type(token) ~= "string" or not Open_(token) then return end
  pendingEmote = { token = token, npc = Env.unitNpc("target"), at = GetTime and GetTime() or 0 }
end
if hooksecurefunc then
  if C_ChatInfo and C_ChatInfo.PerformEmote then pcall(hooksecurefunc, C_ChatInfo, "PerformEmote", EmoteCalled) end
  if DoEmote then pcall(hooksecurefunc, "DoEmote", EmoteCalled) end
  -- the flight the player picked: slot of the open flight map -> taxi node id
  if TakeTaxiNode then
    pcall(hooksecurefunc, "TakeTaxiNode", function(slot)
      local name
      R.taxiNode, name = Try(function()
        for _, n in ipairs(C_TaxiMap.GetAllTaxiNodes(GetTaxiMapID())) do
          if n.slotIndex == slot then return n.nodeID, n.name end
        end
      end)
      Notify("OG_TAXI", R.taxiNode, name)
    end)
  end
end

local function Sources() -- who the open loot list comes from
  Try(function()
    local seen = {}
    for slot = 1, GetNumLootItems() do
      local src = { GetLootSourceInfo(slot) }
      for n = 1, #src, 2 do
        local guid = src[n]
        if type(guid) == "string" and Open_(guid) and not seen[guid] then seen[guid] = true; R.OnSource(guid, true) end
      end
    end
  end)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "QUEST_REMOVED", "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED",
  "UNIT_DIED", "UNIT_HEALTH", "PLAYER_TARGET_CHANGED", "GOSSIP_SHOW", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_GREETING", "MERCHANT_SHOW", "TRAINER_SHOW",
  "UNIT_SPELLCAST_SUCCEEDED", "PLAYER_ENTERING_WORLD", "UNIT_FACTION", "CHAT_MSG_TEXT_EMOTE",
  -- all of these register in the Forever client (checked 2026-12-19, docs/verify.md)
  "TAXIMAP_OPENED", "BANKFRAME_OPENED", "MAIL_SHOW", "AUCTION_HOUSE_SHOW", "PET_STABLE_SHOW", "CONFIRM_BINDER", "ITEM_TEXT_BEGIN", "LOOT_OPENED", "MERCHANT_CLOSED",
  "UPDATE_MOUSEOVER_UNIT", "PLAYER_LEVEL_UP", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "PLAYER_EQUIPMENT_CHANGED", "UNIT_AURA",
  "NEW_RECIPE_LEARNED", "LEARNED_SPELL_IN_SKILL_LINE", "SPELLS_CHANGED", "HEARTHSTONE_BOUND", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "UNIT_QUEST_LOG_CHANGED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
local NPC_WINDOW = { GOSSIP_SHOW = true, QUEST_DETAIL = true, QUEST_PROGRESS = true, QUEST_COMPLETE = true, QUEST_GREETING = true, MERCHANT_SHOW = true,
  TRAINER_SHOW = true, TAXIMAP_OPENED = true, BANKFRAME_OPENED = true, MAIL_SHOW = true, AUCTION_HOUSE_SHOW = true, PET_STABLE_SHOW = true,
  CONFIRM_BINDER = true, ITEM_TEXT_BEGIN = true }
local function OnEvent(event, a, b, c)
  if event == "PLAYER_LEVEL_UP" and type(a) == "number" and Open_(a) then levelSeen = a end
  if event == "MERCHANT_CLOSED" then GF.merchantAt = GetTime and GetTime() or nil end
  if not R.Guide() then return end
  if event == "QUEST_TURNED_IN" and Open_(a) then
    Open("quest", function(d, k, i) if d.id == a and (d.state == "turnin" or d.state == "complete") then SetSeen(State(), i, k) end end)
  end
  -- kills: the combat log is closed to addons in Forever (registering COMBAT_LOG_EVENT_UNFILTERED raises "blocked from an action"),
  -- so a kill is a unit the player sees dead (target, nameplate, mouse-over) that others did not tap, or a corpse he loots;
  -- each corpse counts once. A kill that belongs to a quest is better counted by an `objective` (the quest log counts it).
  if event == "UNIT_DIED" then
    R.OnDead(a)
    return
  elseif event == "UNIT_HEALTH" or event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then
    local unit = event == "UNIT_HEALTH" and a or event == "UPDATE_MOUSEOVER_UNIT" and "mouseover" or "target"
    if type(unit) == "string" then
      local ok, guid = pcall(function()
        if UnitIsDead(unit) and not (UnitIsTapDenied and UnitIsTapDenied(unit)) then return UnitGUID(unit) end
      end)
      if ok and guid then R.OnDead(guid) end
    end
    if event ~= "PLAYER_TARGET_CHANGED" then return end
  elseif NPC_WINDOW[event] then
    local guid = UnitGUID and Try(UnitGUID, "npc")
    if Open_(guid) then R.OnNpc(guid); R.OnSource(guid) end
  elseif event == "LOOT_OPENED" then
    Sources()
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    if a ~= "player" or type(c) ~= "number" or not Open_(c) then return end
    R.OnCast(c)
    -- using an item: its spell is the item's on-use spell
    local ItemSpell = C_Item and C_Item.GetItemSpell or GetItemSpell
    if ItemSpell then
      local used = {}
      Open("use", function(d)
        local _, spell = ItemSpell(d.item)
        if spell and spell == c then used[#used + 1] = d.item end
      end)
      for _, item in ipairs(used) do R.OnUse(item) end
    end
    return
  elseif event == "BAG_UPDATE_DELAYED" then
    R.OnBags()
  elseif event == "NEW_RECIPE_LEARNED" or event == "LEARNED_SPELL_IN_SKILL_LINE" then
    if type(a) == "number" and Open_(a) then R.OnLearn(a) end
  elseif event == "HEARTHSTONE_BOUND" then
    R.OnHome()
  elseif event == "UNIT_AURA" then
    if a ~= "player" or not Has("aura") then return end
  end
  R.Evaluate(); Fire()
end
R.OnEvent = OnEvent -- the tests feed events straight in
ev:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_TEXT_EMOTE" then
    local p = pendingEmote
    if not p or GetTime() - p.at > 3 then return end
    local by = select(12, ...)
    local mine = Try(function() return type(by) ~= "string" or not Open_(by) or by == UnitGUID("player") end)
    if mine then
      pendingEmote = nil
      Notify("OG_EMOTE", p.token, p.npc)
      if R.Guide() then R.OnEmote(p.token, p.npc) end
    end
    return
  end
  if R.watchers[1] then Notify(event, ...) end
  local ok, err = pcall(OnEvent, event, ...)
  if not ok and GF.DB then local d = GF.DB(); d.errors = d.errors or {}; if #d.errors < 30 then d.errors[#d.errors + 1] = tostring(err) end end
end)

-- walking up to a spot, sitting on a flight, crossing into an area: checked twice a second, only while the current step wants it
if C_Timer and C_Timer.NewTicker then
  C_Timer.NewTicker(0.5, function()
    local s = R.Guide() and R.Step()
    if s and (s.at or Has("flight") or Has("area")) then R.Evaluate() end
  end)
end
