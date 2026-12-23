-- The model behind the window: one SECTION of a profession (1-75, 75-150, ...), one PATH through it
-- (cheapest / fastest / no trainer recipes), and for a player at skill `cur`:
--   steps    what is still to craft (finished steps are dropped), with "about N (up to M)" counts that follow the live skill
--   shopping what those crafts need, what the player has, what is left to buy and where
-- Pure Lua (no WoW API): tests/route_test.lua runs it with luajit.
local GF = OpenGuide
local R = {}
GF.Route = R

R.SECTIONS = { { 1, 75, "Apprentice" }, { 75, 150, "Journeyman" }, { 150, 225, "Expert" }, { 225, 300, "Artisan" } }
R.MODES = { { nil, "Cheapest" }, { "fast", "Fastest" }, { "nolearn", "No trainer recipes" } }
-- real recipe difficulty of the client (C_TradeSkillUI recipeInfo.relativeDifficulty): 0 orange, 1 yellow, 2 green, 3 grey
R.REAL = { [0] = "orange", [1] = "yellow", [2] = "green", [3] = "grey" }
-- leather and hides a skinner gets himself (shown as "Auction House or Skinning")
local SKINNED = { [2934] = 1, [2318] = 1, [2319] = 1, [4234] = 1, [4304] = 1, [8170] = 1, [783] = 1, [4232] = 1, [4235] = 1, [8169] = 1, [8171] = 1 }
local CAPITALS = { ["Stormwind City"] = 1, ["Ironforge"] = 1, ["Darnassus"] = 1, ["Orgrimmar"] = 1, ["Thunder Bluff"] = 1, ["Undercity"] = 1 }

-- the section a player at `skill` works in (at exactly 75 the next one starts)
function R.SectionFor(skill)
  for i, s in ipairs(R.SECTIONS) do if (skill or 0) < s[2] then return i end end
  return #R.SECTIONS
end

function R.RankFor(skill)
  local s = R.SECTIONS[R.SectionFor(skill)]
  return s[3], s[2]
end

local function skinChance(level, skill)
  local over = skill - GF.Skinning.Required(level)
  return over < 25 and 1 or over < 50 and 0.75 or over < 100 and 0.25 or 0
end

-- chance of a skill point at skill `s`; the client's own difficulty wins at the player's current skill
local function chanceAt(step, s, o)
  if step.kind == "skin" then
    local ch = skinChance(GF.Skinning.BestLevel(s), s)
    return ch > 0 and ch or 0.25, nil
  end
  local color = GF.Planner.Color(step.recipe, s)
  if o and o.real and s == o.cur then
    local d = o.real(step.spell)
    if d and R.REAL[d] then color = R.REAL[d] end
  end
  local ch = GF.Planner.CHANCE[color]
  return ch > 0 and ch or 0.25, color
end

-- crafts still needed from skill `cur` to the end of the step: about (mean), upTo (about 9 in 10 players need no more)
function R.Left(step, cur, o)
  if cur >= step.to then return 0, 0 end
  local mean, var = 0, 0
  for s = math.max(cur, step.from), step.to - 1 do
    local p = chanceAt(step, s, o)
    mean = mean + 1 / p
    var = var + (1 - p) / (p * p)
  end
  local about = math.ceil(mean - 1e-9)
  return about, math.max(about, math.ceil(mean + 1.28 * math.sqrt(var) - 1e-9))
end

-- the recipe of a profession that makes an item (a reagent the player could craft instead of buying)
local madeBy
function R.Craftable(itemID, line)
  if not madeBy then
    madeBy = {}
    for spell, r in pairs(GF.Data.recipes) do madeBy[r[1] .. ":" .. r[3]] = r end
  end
  return madeBy[line .. ":" .. itemID]
end

-- Where to get an item. who = { faction = "A" | "H" | nil, zone = current zone name | nil }
-- returns kind ("vendor" | "ah"), text, vendor row { name, zone, faction, x, y } or nil, number of vendors
function R.Where(id, line, who)
  local it = GF.Data.items[id]
  local ids = GF.Data.soldBy and GF.Data.soldBy[id]
  if it and it[4] == 1 and ids then
    local best, bestScore, n = nil, -1, 0
    for _, npc in ipairs(ids) do
      local v = GF.Data.vendors[npc]
      if v then
        local friendly = not (who and who.faction) or v[3] == "" or v[3]:find(who.faction, 1, true)
        if friendly then
          n = n + 1
          local score = (who and who.zone and v[2] == who.zone) and 3 or CAPITALS[v[2]] and 2 or 1
          if score > bestScore then best, bestScore = v, score end
        end
      end
    end
    if best then return "vendor", ("%s, %s"):format(best[1], best[2]), best, n end
    -- only the other side sells it
  end
  if SKINNED[id] then return "ah", "Auction House or Skinning" end
  if line and R.Craftable(id, line) then return "ah", "Auction House (or craft it)" end
  return "ah", "Auction House"
end

-- every friendly vendor of an item (for the tooltip), the ones in `zone` and the capitals first
function R.Vendors(id, who, max)
  local out = {}
  for _, npc in ipairs(GF.Data.soldBy and GF.Data.soldBy[id] or {}) do
    local v = GF.Data.vendors[npc]
    if v and (not (who and who.faction) or v[3] == "" or v[3]:find(who.faction, 1, true)) then
      out[#out + 1] = { v = v, score = (who and who.zone and v[2] == who.zone) and 3 or CAPITALS[v[2]] and 2 or 1 }
    end
  end
  table.sort(out, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.v[2] < b.v[2] end)
  local res = {}
  for i = 1, math.min(max or 5, #out) do res[i] = out[i].v end
  return res, #out
end

-- skinnable beasts for a level band, the most common first: { { name, min, max, zone, spawns } }
function R.Beasts(lo, hi, max)
  local out = {}
  for _, b in ipairs(GF.Data.beasts or {}) do
    if b[3] >= lo and b[2] <= hi then out[#out + 1] = b end
  end
  table.sort(out, function(a, b)
    -- beasts wholly inside the band first, then the busiest spawn
    local ia, ib = (a[2] >= lo and a[3] <= hi) and 1 or 0, (b[2] >= lo and b[3] <= hi) and 1 or 0
    if ia ~= ib then return ia > ib end
    if a[5] ~= b[5] then return a[5] > b[5] end
    return a[1] < b[1]
  end)
  local res = {}
  for i = 1, math.min(max or 6, #out) do res[i] = out[i] end
  return res
end

-- plans are cached: a plan only changes with prices, known recipes or an excluded (grey) recipe
local cache, cacheStamp = {}, nil
local function plan(o, sec, mode, exclude)
  if o.stamp ~= cacheStamp then cache, cacheStamp = {}, o.stamp end
  local ex = {}
  for spell in pairs(exclude or {}) do ex[#ex + 1] = spell end
  table.sort(ex)
  local key = table.concat({ o.line, sec[1], sec[2], tostring(mode), table.concat(ex, ",") }, ":")
  if o.stamp and cache[key] then return cache[key] end
  local data
  if #ex > 0 then
    data = {}
    for spell, r in pairs(GF.Data.recipes) do if not exclude[spell] then data[spell] = r end end
  end
  -- gross: the window shows what the materials cost, so "Cheapest" is the cheapest to buy (the crafts are not counted as sold)
  local p = GF.Planner.Plan({ line = o.line, from = sec[1], to = sec[2], mode = mode, prices = o.prices, known = o.known, data = data, gross = true, avail = o.avail })
  cache[key] = p
  return p
end

local function skinningSteps(sec)
  local steps, band = {}, nil
  for _, s in ipairs(GF.Skinning.Plan(sec[1], sec[2])) do
    if band and (s.to - band.from) <= 25 then
      band.to, band.levelHi, band.crafts = s.to, s.level, band.crafts + s.kills
    else
      band = { kind = "skin", from = s.from, to = s.to, levelLo = s.level, levelHi = s.level, crafts = s.kills }
      steps[#steps + 1] = band
    end
  end
  return steps
end

-- One path of a section for a player at `cur`: remaining steps + netted shopping list.
local function buildPath(o, sec, label, raw)
  local P = GF.Planner
  local cur = o.cur or 0
  local path = { label = label, steps = {}, shopping = {}, crafts = 0, upTo = 0, buy = 0, cost = 0, estimate = false }
  local need, needMax, stock, stockMax = {}, {}, {}, {}
  for _, src in ipairs(raw) do
    if src.to > cur then
      local st = {}
      for k, v in pairs(src) do st[k] = v end
      st.kind = st.kind or "craft"
      st.status = (cur >= st.from or #path.steps == 0) and "current" or "ahead"
      st.left, st.upTo = R.Left(st, cur, o)
      if st.kind == "craft" then
        st.color = select(2, chanceAt(st, math.max(cur, st.from), o))
        st.chance = P.CHANCE[st.color]
        st.knownRecipe = o.known and o.known[st.spell] or false
        -- reagents: what an earlier step of this path made is used first, the rest has to come from the bags or a shop
        local reag = st.recipe[12]
        for i = 1, #reag, 2 do
          local id, per = reag[i], reag[i + 1]
          local a, b = per * st.left, per * st.upTo
          local ua, ub = math.min(stock[id] or 0, a), math.min(stockMax[id] or 0, b)
          stock[id], stockMax[id] = (stock[id] or 0) - ua, (stockMax[id] or 0) - ub
          need[id], needMax[id] = (need[id] or 0) + a - ua, (needMax[id] or 0) + b - ub
          if ua > 0 then st.usesOwn = true end
        end
        local made = st.recipe[3]
        stock[made] = (stock[made] or 0) + st.recipe[4] * st.left
        stockMax[made] = (stockMax[made] or 0) + st.recipe[4] * st.left
      else
        st.color = skinChance(GF.Skinning.BestLevel(math.max(cur, st.from)), math.max(cur, st.from)) >= 1 and "orange" or "yellow"
      end
      st.index = #path.steps + 1
      path.steps[st.index] = st
      path.crafts, path.upTo = path.crafts + st.left, path.upTo + st.upTo
    end
  end
  for id, n in pairs(need) do
    if n > 0 then
      local unit, kind = P.ItemPrice(id, o.prices)
      local have = o.have and o.have(id) or 0
      local buy = math.max(0, n - have)
      local it = GF.Data.items[id]
      local row = { id = id, name = it and it[1] or ("item " .. id), need = n, needMax = needMax[id], have = have, buy = buy,
                    unit = unit, kind = kind, cost = unit and unit * buy or nil, total = unit and unit * n or nil }
      row.whereKind, row.where, row.vendor, row.vendors = R.Where(id, o.line, o.who)
      if kind ~= "ah" and kind ~= "vendor" then path.estimate = true end
      path.shopping[#path.shopping + 1] = row
      path.buy = path.buy + (row.cost or 0)
      path.cost = path.cost + (row.total or 0)
      if buy > 0 then path.toBuy = (path.toBuy or 0) + 1 end
    end
  end
  -- the trip order: auction house first, then vendors; what is already in the bags goes to the bottom
  table.sort(path.shopping, function(a, b)
    local da, db = a.buy > 0 and 0 or 1, b.buy > 0 and 0 or 1
    if da ~= db then return da < db end
    if a.whereKind ~= b.whereKind then return a.whereKind == "ah" end
    local ca, cb = a.cost or 0, b.cost or 0
    if ca ~= cb then return ca > cb end
    return a.id < b.id
  end)
  path.toBuy = path.toBuy or 0
  return path
end

R.BuildPath = buildPath

-- o = { line, section (index, nil = the one the skill is in), mode (path label), cur, max (skill cap), prices, known,
--       have = function(itemID) -> count, real = function(spell) -> 0..3 or nil, who = { faction, zone }, stamp }
function R.Build(o)
  local cur = o.cur or 0
  local si = o.section or R.SectionFor(cur)
  local sec = R.SECTIONS[si]
  local m = { line = o.line, cur = cur, max = o.max, learned = o.cur ~= nil, sectionIndex = si, section = sec, paths = {} }
  m.auto = R.SectionFor(cur)
  m.complete = cur >= sec[2]
  m.ahead = cur < sec[1] and sec[1] > 1                       -- looking at a later section
  m.capped = o.max ~= nil and cur >= o.max and o.max < sec[2] -- the trainer has to raise the cap first
  if o.line == 393 then
    m.paths[1] = buildPath(o, sec, "Skinning", skinningSteps(sec))
  else
    -- a recipe the client says is grey right now gives nothing: plan around it
    local exclude = {}
    local seen = {}
    for _, mode in ipairs(R.MODES) do
      local p
      for _ = 1, 4 do
        p = plan(o, sec, mode[1], exclude)
        local first
        for _, s in ipairs(p.steps) do if s.to > cur then first = s break end end
        if first and o.real and o.real(first.spell) == 3 and cur >= first.from then
          exclude[first.spell] = true
          m.greyed = first.recipe[2]
        else
          break
        end
      end
      local sig = {}
      for _, s in ipairs(p.steps) do if s.to > cur then sig[#sig + 1] = s.spell .. ":" .. s.from .. ":" .. s.to end end
      sig = table.concat(sig, ",")
      if not seen[sig] and (#p.steps > 0) then
        seen[sig] = true
        local path = buildPath(o, sec, mode[2], p.steps)
        path.stuckAt = p.stuckAt
        local first = m.paths[1]
        if mode[1] == "fast" and first then
          -- "Fastest" is only a choice when it really saves crafts; when it is also no dearer, it simply is the cheapest path
          if path.crafts < first.crafts then
            if path.buy <= first.buy and path.cost <= first.cost then path.label = first.label; m.paths[1] = path
            else m.paths[#m.paths + 1] = path end
          end
        else
          m.paths[#m.paths + 1] = path
        end
      end
    end
  end
  m.path = m.paths[1]
  for _, p in ipairs(m.paths) do if p.label == o.mode then m.path = p end end
  m.path = m.path or { label = "", steps = {}, shopping = {}, crafts = 0, upTo = 0, buy = 0, cost = 0, toBuy = 0 }
  m.steps, m.shopping = m.path.steps, m.path.shopping
  m.current = m.steps[1]
  return m
end

-- what the step card says about the crafts: crafted so far (counted by the addon), about N more, up to M
-- returns state: "sure" (every craft is a point), "random" (yellow / green), "unlucky" (more crafted than planned)
function R.Progress(step, crafted, planned)
  crafted = crafted or 0
  local state = (step.left == step.upTo) and "sure" or "random"
  if planned and crafted >= planned and step.left > 0 and state == "random" then state = "unlucky" end
  return { crafted = crafted, about = step.left, upTo = step.upTo, total = crafted + step.left, state = state }
end

return R
