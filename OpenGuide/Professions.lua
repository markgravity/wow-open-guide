-- Open Guide: the profession routes as ordinary guides (owner 2026-12-19: no planner window, the route is a guide in the list
-- and its steps run in the tracker). One guide per profession of Data.lua, 1-300, one section per rank:
--   train the rank (skill cap) -> buy what the section's crafts need -> learn each trainer recipe -> craft it until skill N.
-- Built from the pure planner (Planner / Route / Skinning) with the auction house prices of the saved variables, so the cheapest
-- route follows the last /og scan; the guide is rebuilt at each login / reload (Library.Lazy).
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local PG = {}
GF.ProfGuides = PG

-- UiMap ids of the zones vendors stand in (classic map ids). A vendor's spot is only used when the client names the map the same.
PG.ZONE_MAP = {
  ["Durotar"] = 1411, ["Mulgore"] = 1412, ["The Barrens"] = 1413, ["Alterac Mountains"] = 1416, ["Arathi Highlands"] = 1417,
  ["Badlands"] = 1418, ["Blasted Lands"] = 1419, ["Tirisfal Glades"] = 1420, ["Silverpine Forest"] = 1421,
  ["Western Plaguelands"] = 1422, ["Eastern Plaguelands"] = 1423, ["Hillsbrad Foothills"] = 1424, ["The Hinterlands"] = 1425,
  ["Dun Morogh"] = 1426, ["Searing Gorge"] = 1427, ["Burning Steppes"] = 1428, ["Elwynn Forest"] = 1429, ["Deadwind Pass"] = 1430,
  ["Duskwood"] = 1431, ["Loch Modan"] = 1432, ["Redridge Mountains"] = 1433, ["Stranglethorn Vale"] = 1434,
  ["Swamp of Sorrows"] = 1435, ["Westfall"] = 1436, ["Wetlands"] = 1437, ["Teldrassil"] = 1438, ["Darkshore"] = 1439,
  ["Ashenvale"] = 1440, ["Thousand Needles"] = 1441, ["Stonetalon Mountains"] = 1442, ["Desolace"] = 1443, ["Feralas"] = 1444,
  ["Dustwallow Marsh"] = 1445, ["Tanaris"] = 1446, ["Azshara"] = 1447, ["Felwood"] = 1448, ["Un'Goro Crater"] = 1449,
  ["Moonglade"] = 1450, ["Silithus"] = 1451, ["Winterspring"] = 1452, ["Stormwind City"] = 1453, ["Orgrimmar"] = 1454,
  ["Ironforge"] = 1455, ["Thunder Bluff"] = 1456, ["Darnassus"] = 1457, ["Undercity"] = 1458,
  ["Mount Hyjal"] = 2482, ["Zephras Isle"] = 2521, ["Darkspear Islands"] = 2524, ["Riverglades"] = 2548, ["Shen'dralas"] = 2652,
}

local function MapOf(zone)
  local id = PG.ZONE_MAP[zone]
  if not id then return nil end
  if C_Map and C_Map.GetMapInfo then
    local ok, info = pcall(C_Map.GetMapInfo, id)
    if not (ok and info and info.name == zone) then return nil end
  end
  return id
end

-- names in step texts: no '|', no braces (they would break the markup)
local function Clean(s) return (tostring(s or ""):gsub("[|{}]", "")) end
-- an item's name: the data file, the client's cache, the recipe that makes it, else its id
local function ItemName(id, line)
  local it = GF.Data.items[id]
  if it then return Clean(it[1]) end
  if C_Item and C_Item.GetItemNameByID then
    local ok, n = pcall(C_Item.GetItemNameByID, id)
    if ok and type(n) == "string" and n ~= "" then return Clean(n) end
  end
  for _, r in pairs(GF.Data.recipes) do if r[3] == id then return Clean(r[2]) end end
  return "item " .. id
end

-- the npc id of a vendor row R.Where picked
local function VendorId(item, row)
  for _, npc in ipairs(GF.Data.soldBy and GF.Data.soldBy[item] or {}) do
    if GF.Data.vendors[npc] == row then return npc end
  end
end

local BuyFrom -- the shops, for a guide of both sides: set below, where From is
local function BuyStep(row, line, o)
  local name = ItemName(row.id)
  local count = row.needMax or row.need
  local more = (row.needMax and row.needMax > row.need) and ("About " .. row.need .. " if the skill-ups go well.") or ""
  local st = { icon = "buy", item = { id = row.id, name = name }, done = { type = "item", id = row.id, count = count } }
  if row.whereKind == "vendor" and row.vendor then
    local v = row.vendor
    local npc = VendorId(row.id, v)
    st.text = ("Buy %d {i:%s} from {n:%s} (%s)"):format(count, name, Clean(v[1]), Clean(v[2]))
    if not o.side then
      st.text = ("Buy %d {i:%s}"):format(count, name) .. BuyFrom(st, row.id, o)
    elseif npc then st.npc = { id = npc, name = Clean(v[1]), act = "Buy " .. count .. " {i:" .. name .. "}" } end
    local map = MapOf(v[2])
    if o.side and map and v[4] and v[5] then st.at = { map = map, x = v[4], y = v[5], r = 4 } end
    local parts = {}
    if (row.vendors or 0) > 1 then parts[#parts + 1] = "Sold by " .. row.vendors .. " vendors." end
    if more ~= "" then parts[#parts + 1] = more end
    st.note = table.concat(parts, " ")
  else
    st.text = ("Buy %d {i:%s} at the Auction House"):format(count, name)
    st.note = Clean(row.where) .. "." .. (more ~= "" and (" " .. more) or "")
  end
  if st.note == "" then st.note = nil end
  return st
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- People. side = "A", "H" or nil (a guide for both: the text names one of each side, there is no marker and no arrow)
local CAPITAL = { ["Stormwind City"] = 1, ["Ironforge"] = 1, ["Darnassus"] = 1, ["Orgrimmar"] = 1, ["Thunder Bluff"] = 1, ["Undercity"] = 1 }
-- how easily a player gets there: a capital, the open world, the islands, a dungeon
local FAR = { ["Zephras Isle"] = -1, ["Darkspear Islands"] = -1, ["Shen'dralas"] = -1 }
local function Reach(zone) return CAPITAL[zone] and 2 or FAR[zone] or (PG.ZONE_MAP[zone] and 0 or -4) end
local function Friend(npc, side) local v = GF.Data.vendors[npc]; return v and v[3]:find(side, 1, true) and v or nil end

-- the trainer of `side` for a spell. at = the skill the player has then; last = who he went to before; also = other spells he would teach
local function Teacher(spells, side, at, last, also)
  local best, score, skill, level
  for _, spell in ipairs(spells) do
    local l = GF.Data.learn[spell]
    for i = 1, l and #l or 0, 3 do
      if l[i + 1] <= at then
        local more = 0
        for other in pairs(also or {}) do
          local o = GF.Data.learn[other]
          for k = 1, o and #o or 0, 3 do if o[k] == l[i] then more = more + 1 break end end
        end
        for _, npc in ipairs(GF.Data.trainers[l[i]]) do
          local v = Friend(npc, side)
          if v then
            local n = (npc == last and 2.5 or 0) + Reach(v[2]) + more
            if not score or n > score or (n == score and npc < best) then best, score, skill, level = npc, n, l[i + 1], l[i + 2] end
          end
        end
      end
    end
  end
  return best, skill, level
end
-- the skill at which `side` learns it from the trainers that are easiest to get to
local function TaughtAt(spell, side)
  local l, low, reach = GF.Data.learn[spell], nil, nil
  for i = 1, l and #l or 0, 3 do
    for _, npc in ipairs(GF.Data.trainers[l[i]]) do
      local v = Friend(npc, side)
      local far = v and Reach(v[2])
      if v and (not reach or far > reach or (far == reach and l[i + 1] < low)) then low, reach = l[i + 1], far end
    end
  end
  return low
end
local function Seller(item, side)
  local best
  for _, npc in ipairs(GF.Data.soldBy[item] or {}) do
    local v = Friend(npc, side)
    if v and (not best or Reach(v[2]) > Reach(GF.Data.vendors[best][2])) then best = npc end
  end
  return best
end

local function Sides(o) return o.side and { o.side } or { "A", "H" } end
-- " from {n:Name} (Zone)" of one side, or of both; sets the step's npc and spot when there is one side
local function From(st, word, o, find, act)
  local parts = {}
  local found = {}
  for _, side in ipairs(Sides(o)) do
    local npc = find(side)
    if npc then found[#found + 1] = { npc, side } end
  end
  if #found == 2 and found[1][1] == found[2][1] then found[2] = nil end
  for _, f in ipairs(found) do
    local v = GF.Data.vendors[f[1]]
    parts[#parts + 1] = ("{n:%s} (%s%s)"):format(Clean(v[1]), Clean(v[2]), #found == 2 and (f[2] == "A" and ", Alliance" or ", Horde") or "")
  end
  if #parts == 0 then return "" end
  if #found == 1 then
    local npc, v = found[1][1], GF.Data.vendors[found[1][1]]
    st.npc = { id = npc, name = Clean(v[1]), act = act }
    local map = MapOf(v[2])
    if map then st.at = { map = map, x = v[4], y = v[5], r = 1.5 } end
  end
  return " " .. word .. " " .. table.concat(parts, " or ")
end

BuyFrom = function(st, item, o) return From(st, "from", o, function(side) return Seller(item, side) end) end

local AT = { Anvil = "At an anvil.", Forge = "At a forge.", ["Cooking Fire"] = "At a cooking fire." }
local ROMAN = { [150] = "Journeyman", [225] = "Expert", [300] = "Artisan" }
local function Points(left, upTo, one, many)
  if left == upTo then return left == 1 and ("1 %s."):format(one) or ("%d %s, a point each."):format(left, many) end
  return ("About %d %s, up to %d."):format(left, many, upTo)
end
local function ReagentList(r)
  local out = {}
  for i = 1, #r[12], 2 do out[#out + 1] = r[12][i + 1] .. " " .. ItemName(r[12][i]) end
  return table.concat(out, ", ")
end

-- how the profession reaches the cap `cap`
local function RankStep(line, prof, cap, o, last)
  local rank, title = GF.Data.ranks[line] or {}, ROMAN[cap] .. " " .. prof
  local done = { type = "train", line = line, cap = cap }
  local st = { icon = "skill", done = done }
  if rank[cap] then
    local skill, level
    local who = From(st, "with", o, function(side) local npc, s, l = Teacher(rank[cap], side, 300, last); skill, level = skill or s, math.max(level or 0, l or 0); return npc end)
    st.text = ("Train {q:%s}"):format(title) .. who
    if skill then st.note = "Needs skill " .. skill .. ((level or 0) > 0 and (" and level " .. level) or "") .. "." end
  elseif cap == 225 and rank.book then
    local name = ItemName(rank.book)
    st.icon, st.item = "read", { id = rank.book, name = name }
    st.text = ("Buy {i:%s}"):format(name) .. From(st, "from", o, function(side) return Seller(rank.book, side) end) .. " and read it"
    st.note = "It teaches " .. title .. ". Needs skill 125."
  elseif cap == 300 and (rank.questA or rank.questH) then
    local a, h = rank.questA, rank.questH
    local q = o.side == "H" and h or a
    st.icon = "talk"
    local who = From(st, "from", o, function(side) return (side == "A" and a or h)[3] end)
    st.text = ("Do {q:%s}"):format(Clean(q[2])) .. who
    st.note = "It teaches " .. title .. ". Needs skill 225." .. (q[4] ~= "" and (" Bring " .. q[4] .. ".") or "")
  else
    return nil
  end
  return st, st.npc and st.npc.id
end

-- "Buy the tool" before the first craft that needs it; a tool the profession makes itself is crafted
local function ToolSteps(Add, item, line, o, have)
  if have[item] then return end
  have[item] = true
  local name = ItemName(item)
  local st = { icon = "buy", item = { id = item, name = name }, done = { type = "item", id = item, count = 1 } }
  if (function() for _, side in ipairs(Sides(o)) do if not Seller(item, side) then return false end end return true end)() then
    st.text = ("Have a {i:%s}: buy one"):format(name) .. From(st, "from", o, function(side) return Seller(item, side) end)
    st.note = "A tool: it stays in your bags."
    return Add(st)
  end
  for spell, r in pairs(GF.Data.recipes) do
    if r[1] == line and r[3] == item and r[8] <= 1 then
      if r[8] == 1 then
        local learn = { icon = "skill", done = { type = "learn", spell = spell } }
        learn.text = ("Learn {q:%s}"):format(Clean(r[2])) .. From(learn, "from", o, function(side) return (Teacher({ spell }, side, 300)) end)
        Add(learn)
      end
      st.icon, st.text = "craft", ("Craft one {i:%s}"):format(name)
      st.note = "A tool: it stays in your bags. Takes " .. ReagentList(r) .. "."
      for _, t in ipairs(r.tools or {}) do if t ~= item then ToolSteps(Add, t, line, o, have) end end
      return Add(st)
    end
  end
  st.text, st.note = ("Have a {i:%s}: look at the Auction House"):format(name), "A tool: it stays in your bags."
  Add(st)
end

-- patterns that go on from a skill where the plan has nothing left
local function Patterns(line, skill)
  local list = {}
  for _, r in pairs(GF.Data.recipes) do
    if r[1] == line and r[8] == 2 and r[9] > 0 and r[9] <= skill and r[7] >= skill + 10 and not r.far and not r.cd then list[#list + 1] = r end
  end
  table.sort(list, function(a, b) if a[7] ~= b[7] then return a[7] > b[7] end return a[2] < b[2] end)
  local names = {}
  for i = 1, math.min(4, #list) do names[i] = list[i][2] end
  return #names > 0 and ("Look at the Auction House for its recipe, for example: " .. table.concat(names, ", ") .. ".") or nil
end

-- a crafting profession, one section
local function CraftSection(Add, line, sec, o, state)
  local R, P = GF.Route, GF.Planner
  -- where a recipe comes from: trainers of the player's side, a recipe item in a shop, or one on the auction house of the last scan
  local function Avail(spell, r)
    local need, money = 0, 0
    for _, side in ipairs(Sides(o)) do
      if r[8] == 1 then
        local at = TaughtAt(spell, side)
        if not at then return nil end
        need, money = math.max(need, at), r.cost or 0
      elseif r[8] == 2 and r[9] > 0 then
        local v, _ = GF.Data.items[r[11]], nil
        if Seller(r[11], side) then money = math.max(money, v[2] * (GF.Data.limited[r[11]] and 3 or 1) + 200)
        elseif o.prices and o.prices[r[11]] then money = math.max(money, o.prices[r[11]])
        else return nil end
        need = r[9]
      else
        return nil
      end
    end
    return need, money
  end
  local plan = P.Plan({ line = line, from = sec[1], to = sec[2], prices = o.prices, gross = true, avail = Avail })
  local path = R.BuildPath({ line = line, cur = sec[1], prices = o.prices, who = { faction = o.side } }, sec, "Cheapest", plan.steps)
  local todo = {}
  for _, st in ipairs(path.steps) do if st.recipe[8] == 1 and not state.learned[st.spell] then todo[st.spell] = true end end
  local function Learn(st)
    local r, spell = st.recipe, st.spell
    if state.learned[spell] or r[8] == 0 then return end
    state.learned[spell] = true
    local step = { icon = "skill", done = { type = "learn", spell = spell } }
    if r[8] == 1 then
      step.text = ("Learn {q:%s}"):format(Clean(r[2])) .. From(step, "from", o, function(side)
        local npc = Teacher({ spell }, side, math.max(st.from, sec[1]), state["last" .. side], todo)
        state["last" .. side] = npc
        return npc
      end)
      local at = Avail(spell, r) or 0
      if at > sec[1] then step.note = "Taught from skill " .. at .. "." end
      todo[spell] = nil
    else
      local name = ItemName(r[11])
      step.item = { id = r[11], name = name }
      local shop = From(step, "from", o, function(side) return Seller(r[11], side) end)
      step.text = ("Buy {i:%s}"):format(name) .. (shop ~= "" and shop or " at the Auction House") .. " and learn it"
      step.note = (GF.Data.limited[r[11]] and "He has only a few: come back later when it is sold out, or look at the Auction House. " or "") .. "Needs skill " .. r[9] .. "."
    end
    Add(step)
  end
  for _, st in ipairs(path.steps) do if (Avail(st.spell, st.recipe) or 0) <= sec[1] then Learn(st) end end
  for _, row in ipairs(path.shopping) do Add(BuyStep(row, line, o)) end
  local dear = {} -- recipes that eat a mountain of one thing
  for _, st in ipairs(path.steps) do
    for i = 1, #st.recipe[12], 2 do if st.recipe[12][i + 1] * st.left > 800 then dear[st] = ItemName(st.recipe[12][i]) end end
  end
  for _, st in ipairs(path.steps) do
    local r = st.recipe
    Learn(st)
    for _, t in ipairs(r.tools or {}) do ToolSteps(Add, t, line, o, state.have) end
    local step = { icon = "craft", done = { type = "skill", line = line, level = st.to } }
    local where = r.at and AT[r.at] and (" " .. AT[r.at]) or ""
    if r[3] > 0 then
      local made = ItemName(r[3])
      step.text, step.item = ("Craft {i:%s} until skill %d"):format(made, st.to), { id = r[3], name = made }
      step.note = Points(st.left, st.upTo, "craft", "crafts") .. where
      if dear[st] then step.note = step.note .. " Takes a lot of " .. dear[st] .. ", but trainers and shops have nothing better here. " .. (Patterns(line, st.from) or "") end
      state.have[r[3]] = true
    else
      step.text = ("Cast {q:%s} until skill %d"):format(Clean(r[2]), st.to)
      step.note = Points(st.left, st.upTo, "cast", "casts") .. " Again and again on the same item of yours is fine."
    end
    Add(step)
  end
  if plan.stuckAt then
    Add({ text = ("From skill %d no trainer or shop has a recipe that still gives points: find another one"):format(plan.stuckAt), icon = "skill",
          note = Patterns(line, plan.stuckAt), done = { type = "skill", line = line, level = sec[2] } })
  end
  return plan.stuckAt
end

-- herbs and ore: from skill to skill, what can be picked and the zones with the most of it
local HOME = { A = { ["Durotar"] = 1, ["Mulgore"] = 1, ["Tirisfal Glades"] = 1 }, H = { ["Elwynn Forest"] = 1, ["Dun Morogh"] = 1, ["Teldrassil"] = 1 } }
local function GatherSection(Add, line, sec, o)
  local nodes = GF.Data.nodes[line]
  local chance = function(need, skill) local d = skill - need; return d < 0 and 0 or d < 25 and 1 or d < 50 and .75 or d < 100 and .25 or 0 end
  -- how hard a zone is: the skill below which three quarters of its nodes are
  local level = {}
  do
    local all = {}
    for _, n in ipairs(nodes) do for z = 1, #n[3], 2 do local t = all[n[3][z]] or { n = 0 }; all[n[3][z]] = t; t[#t + 1] = { n[2], n[3][z + 1] }; t.n = t.n + n[3][z + 1] end end
    for z, t in pairs(all) do
      local seen = 0
      for _, x in ipairs(t) do seen = seen + x[2]; if seen >= t.n * .75 then level[z] = x[1]; break end end
    end
  end
  local s = sec[1]
  while s < sec[2] do
    local to = sec[2]
    for _, n in ipairs(nodes) do if n[2] >= s + 20 and n[2] < to and sec[2] - n[2] >= 15 then to = n[2] end end
    local mean, zones, names = 0, {}, {}
    for k = s, to - 1 do
      local best = 0
      for _, n in ipairs(nodes) do best = math.max(best, chance(n[2], k)) end
      if best == 0 then best = .25 end
      mean = mean + 1 / best
    end
    for i = #nodes, 1, -1 do
      local n = nodes[i]
      local c = chance(n[2], s)
      if c > 0 then
        local all = 0
        for z = 1, #n[3], 2 do all = all + n[3][z + 1] end
        names[#names + 1] = { n[1], all * c * c }
        for z = 1, #n[3], 2 do if not (o.side and HOME[o.side][n[3][z]]) and level[n[3][z]] <= to + 25 then zones[n[3][z]] = (zones[n[3][z]] or 0) + n[3][z + 1] * c end end
      end
    end
    table.sort(names, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    for i = 1, #names do names[i] = i <= 4 and names[i][1] or nil end
    local list = {}
    for z, v in pairs(zones) do list[#list + 1] = { z, v } end
    table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    for i = 1, #list do list[i] = i <= 4 and ("{n:%s}"):format(Clean(list[i][1])) or nil end
    local about = math.ceil(mean - 1e-9)
    Add({ text = ("%s until skill %d, in %s"):format(line == 186 and "Mine ore" or "Pick herbs", to, table.concat(list, ", ")), icon = "loot",
          note = table.concat(names, ", ") .. ". " .. ("About %d of the hardest ones you can %s."):format(about, line == 186 and "mine" or "pick"),
          done = { type = "skill", line = line, level = to } })
    s = to
  end
end

-- fishing: any water gives points; these are the zones where nothing gets away at the skill the section starts with
local function FishSection(Add, line, sec, o)
  local best, names = nil, {}
  for _, z in ipairs(GF.Data.fishing) do if z[2] <= math.max(sec[1], 25) and (not best or z[2] > best) then best = z[2] end end
  for _, z in ipairs(GF.Data.fishing) do
    if z[2] == best and #names < 5 and not (o.side and HOME[o.side][z[1]]) then names[#names + 1] = "{n:" .. Clean(z[1]) .. "}" end
  end
  Add({ text = ("Fish until skill %d, for example in %s"):format(sec[2], table.concat(names, ", ")), icon = "loot",
        note = "Any water gives points. In these zones nothing gets away from skill " .. best .. "; a lure helps in harder ones.",
        done = { type = "skill", line = line, level = sec[2] } })
end

local function SkinSection(Add, line, sec)
  local R = GF.Route
  local out, band = {}, nil
  for _, s in ipairs(GF.Skinning.Plan(sec[1], sec[2])) do
    if band and (s.to - band.from) <= 25 then band.to, band.levelHi = s.to, s.level
    else band = { kind = "skin", from = s.from, to = s.to, levelLo = s.level, levelHi = s.level }; out[#out + 1] = band end
  end
  for _, st in ipairs(R.BuildPath({ line = line, cur = sec[1] }, sec, "Skinning", out).steps) do
    local names = {}
    for _, b in ipairs(R.Beasts(st.levelLo, st.levelHi, 4)) do names[#names + 1] = Clean(b[1]) .. " (" .. Clean(b[4]) .. ")" end
    local lv = st.levelLo == st.levelHi and ("level " .. st.levelLo) or ("level " .. st.levelLo .. "-" .. st.levelHi)
    Add({ text = ("Skin beasts of %s until skill %d"):format(lv, st.to), icon = "loot",
          note = Points(st.left, st.upTo, "skin", "skins") .. (#names > 0 and (" " .. table.concat(names, ", ") .. ".") or ""),
          done = { type = "skill", line = line, level = st.to } })
  end
end

local ABOUT = {
  [393] = "which beasts to skin at each skill, rank by rank.", [182] = "which herbs to pick at each skill and the zones with the most of them.",
  [186] = "which veins to mine at each skill and the zones with the most of them.", [356] = "where to fish at each skill, the book and the quest for the last two ranks.",
}
-- the guide of one profession line. o = { prices = {itemID=copper}, faction = "Alliance" | "Horde" | nil (for both), id, web = true: the text for the website }
function PG.Build(line, o)
  o = o or {}
  o.side = o.faction == "Alliance" and "A" or o.faction == "Horde" and "H" or nil
  local prof = Clean(GF.Data.skills[line] or ("Profession " .. line))
  local steps, state, stuck, last = {}, { learned = {}, have = {} }, nil, nil
  local tool = GF.Data.ranks[line] and GF.Data.ranks[line].tool
  for si, sec in ipairs(GF.Route.SECTIONS) do
    if stuck then break end
    local head = true
    local function Add(st)
      if head then st.section = sec[3] .. " " .. sec[1] .. "-" .. sec[2]; head = false end
      steps[#steps + 1] = st
    end
    if si == 1 then
      local st = { icon = "skill", done = { type = "skill", line = line, level = 1 } }
      st.text = ("Learn {q:%s}"):format(prof) .. From(st, "from", o, function(side) last = Teacher(GF.Data.start[line], side, 0); state["last" .. side] = last; return last end)
      Add(st)
      if tool then ToolSteps(Add, tool, line, o, state.have) end
    else
      local st = RankStep(line, prof, sec[2], o, o.side and state["last" .. o.side])
      if st then Add(st) end
    end
    if line == 393 then SkinSection(Add, line, sec)
    elseif line == 182 or line == 186 then GatherSection(Add, line, sec, o)
    elseif line == 356 then FishSection(Add, line, sec, o)
    else stuck = CraftSection(Add, line, sec, o, state) end
  end
  return {
    v = 1, id = o.id or ("profession-" .. prof:lower():gsub("%W", "")), title = prof .. " 1-" .. (stuck or 300), author = "Open Guide",
    faction = o.faction, minLevel = 5, tags = { "profession" }, steps = steps,
    desc = prof .. " from 1 to " .. (stuck or 300) .. ": " .. (ABOUT[line] or ("what to buy, which recipe to learn from whom, and what to craft until which skill. "
      .. (o.web and "Prices differ on every ruleset: the addon makes this guide again with yours after an auction house scan (/og scan)."
        or "Scan the auction house with /og scan, the route follows the new prices after a /reload."))),
  }
end

-- where a new run of a profession guide starts: the section of the player's skill (a skinner at 160 starts at Expert)
function PG.StartStep(g)
  if not (g and g.id:find("^profession%-")) then return nil end
  local line = g.steps[1] and g.steps[1].done and g.steps[1].done.line
  local cur = line and GF.Skill and GF.Skill(line)
  if not cur then return nil end
  local want, n = GF.Route.SectionFor(cur), 0
  for i, st in ipairs(g.steps) do
    if st.section then n = n + 1; if n == want then return i > 1 and i or nil end end
  end
end

-- register every profession of Data.lua; built on first use (the saved prices are loaded by then)
GF.Library.Lazy(function()
  if not next(GF.Data.skills) then return end -- no profession data for this version of the game
  local d = OpenGuideDB
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  if faction ~= "Alliance" and faction ~= "Horde" then faction = nil end
  local lines = {}
  for line in pairs(GF.Data.skills) do lines[#lines + 1] = line end
  table.sort(lines, function(a, b) return GF.Data.skills[a] < GF.Data.skills[b] end)
  for _, line in ipairs(lines) do
    GF.Library.Add(PG.Build(line, { prices = d and d.prices, faction = faction }))
  end
end)

return PG
