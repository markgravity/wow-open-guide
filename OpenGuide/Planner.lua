-- Pure route planner: no WoW API in here, so tests/planner_test.lua runs it with luajit.
local GF = OpenGuide
local P = {}
GF.Planner = P

-- Skill-up chance by colour (classic model; checked in game, see docs/verify.md)
P.CHANCE = { orange = 1.0, yellow = 0.75, green = 0.25, grey = 0 }

-- recipe row indexes (see Data.lua header)
local LINE, NAME, ITEM, COUNT, ORANGE, YELLOW, GREY, SOURCE, TSKILL, TLEVEL, TAUGHT, REAG =
  1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12

function P.Color(r, skill)
  if skill < r[YELLOW] then return "orange" end
  local green = math.floor((r[YELLOW] + r[GREY]) / 2)
  if skill < green then return "yellow" end
  if skill < r[GREY] then return "green" end
  return "grey"
end

function P.Chance(r, skill) return P.CHANCE[P.Color(r, skill)] end

-- Item price in copper: { value, kind } kind = "ah" | "vendor" | "estimate" | nil
function P.ItemPrice(id, prices)
  local ah = prices and prices[id]
  local it = GF.Data.items[id]
  -- a vendor sells it: never pay more than his price
  if it and it[4] == 1 and it[2] > 0 and not (ah and ah > 0 and ah < it[2]) then return it[2], "vendor" end
  if ah and ah > 0 then return ah, "ah" end
  if it and (it[5] or 0) > 0 then return it[5], "estimate" end -- no scan: from what vendors pay for it and how common it is
  return nil, nil
end

-- cost of one craft (copper), and whether any reagent price is only an estimate / missing
-- gross = materials only; else what the craft sells for at a vendor is taken off
function P.CraftCost(r, prices, gross)
  local cost, est = 0, false
  local reag = r[REAG]
  for i = 1, #reag, 2 do
    local v, kind = P.ItemPrice(reag[i], prices)
    if not v then est = true; v = 0 elseif kind == "estimate" then est = true end
    cost = cost + v * reag[i + 1]
  end
  local made = GF.Data.items[r[ITEM]]
  local back = made and made[3] * r[COUNT] or 0 -- vendor sell price of what the craft makes
  return gross and cost or (cost - back), est
end

-- What it takes to have a recipe: the skill it is learned at and what that costs, nil = no way to plan with it.
-- opts.known = { [spell]=true } (read from the profession window); opts.avail(spell, recipe) -> skill, copper (the caller knows
-- the trainers and shops); without it: trainer recipes at their skill, recipe items only when known.
function P.Learn(r, spell, opts)
  if opts.known and opts.known[spell] then return 0, 0 end
  if opts.onlyKnown then return nil end
  if r[SOURCE] == 0 then return 0, 0 end
  if opts.avail then return opts.avail(spell, r) end
  if r[SOURCE] == 1 then return r[TSKILL] or 0, r.cost or 0 end
end

function P.Usable(r, spell, skill, opts)
  if r[LINE] ~= opts.line or skill < r[ORANGE] or P.Chance(r, skill) == 0 then return false end
  local at = P.Learn(r, spell, opts)
  return at ~= nil and skill >= at
end

-- opts.mode: nil = cheapest, "fast" = fewest crafts, "nolearn" = no trainer recipes unless already known
-- opts = { line, from, to, prices = {itemID=copper}, known = {spell=true}, onlyKnown = bool, data = recipes, avail }
-- The cheapest way through the skills: at each skill either go on with a recipe or change to another one. A change costs what the new
-- recipe costs to learn plus some trouble (as much as 3 points at that skill), so the route does not hop for a few copper.
function P.Plan(opts)
  local list = {}
  for spell, r in pairs(opts.data or GF.Data.recipes) do
    if r[LINE] == opts.line and r[GREY] > opts.from and r[ORANGE] < opts.to and not r.cd and not r.far then
      local at, money = P.Learn(r, spell, opts)
      if at and not (opts.mode == "nolearn" and r[SOURCE] ~= 0 and not (opts.known and opts.known[spell])) then
        local cost, est, ok = 0, false, true
        for i = 1, #r[REAG], 2 do if not P.ItemPrice(r[REAG][i], opts.prices) then ok = false end end
        cost, est = P.CraftCost(r, opts.prices, opts.gross)
        if ok or (opts.known and opts.known[spell]) then
          list[#list + 1] = { spell = spell, r = r, at = math.max(at, r[ORANGE]), money = money or 0, cost = cost, est = est }
        end
      end
    end
  end
  table.sort(list, function(a, b) return a.spell < b.spell end)
  local best, stuck = { [opts.from] = { v = 0 } }, nil
  for skill = opts.from, opts.to - 1 do
    local low
    for _, x in ipairs(list) do
      local ch = skill >= x.at and P.Chance(x.r, skill) or 0
      x.score = ch > 0 and (opts.mode == "fast" and 1 / ch + x.cost * 1e-9 or x.cost / ch) or nil
      if x.score and (not low or x.score < low) then low = x.score end
    end
    if not low then stuck = skill; break end
    local here, nxt = best[skill], nil
    for _, x in ipairs(list) do
      if x.score then
        local enter = here.v + (opts.mode == "fast" and 1 or x.money + math.max(0, low) * 3)
        if x.v and x.v <= enter then x.v = x.v + x.score else x.v, x.from = enter + x.score, skill end
        if not nxt or x.v < nxt.v then nxt = { v = x.v, x = x, from = x.from } end
      else
        x.v = nil
      end
    end
    best[skill + 1] = nxt
  end
  -- back from the end: each part is one recipe
  local steps, at = {}, stuck or opts.to
  while at > opts.from do
    local b = best[at]
    local crafts = 0
    for k = b.from, at - 1 do crafts = crafts + 1 / P.Chance(b.x.r, k) end
    table.insert(steps, 1, { spell = b.x.spell, recipe = b.x.r, from = b.from, to = at, crafts = crafts, est = b.x.est,
      learn = (b.x.r[SOURCE] == 1 and not (opts.known and opts.known[b.x.spell])) })
    at = b.from
  end
  local shopping, total, anyEst = {}, 0, false
  for _, s in ipairs(steps) do
    s.crafts = math.ceil(s.crafts - 1e-9)
    s.cost = P.CraftCost(s.recipe, opts.prices, opts.gross) * s.crafts
    total, anyEst = total + s.cost, anyEst or s.est
    local reag = s.recipe[REAG]
    for i = 1, #reag, 2 do shopping[reag[i]] = (shopping[reag[i]] or 0) + reag[i + 1] * s.crafts end
  end
  return { steps = steps, cost = total, estimate = anyEst, shopping = shopping, stuckAt = stuck }
end

-- Milestone tree. Anchors (75/150/...) cut the range; inside each anchor segment the alternative routes are compared
-- and cut again at every skill where ALL routes change recipe, so each part = one milestone to the next with the crafts between.
-- returns { { from, to, branches = { { label, steps, cost, crafts, shopping, estimate } } } }
P.MILESTONES = { 75, 150, 225, 300 }
local MODES = { { nil, "Cheapest" }, { "fast", "Fewest crafts" }, { "nolearn", "No trainer recipes" } }

local function branchOf(label, steps)
  local b = { label = label, steps = steps, cost = 0, crafts = 0, shopping = {} }
  for _, st in ipairs(steps) do
    b.cost = b.cost + st.cost; b.crafts = b.crafts + st.crafts
    b.estimate = b.estimate or st.est
    local reag = st.recipe[REAG]
    for i = 1, #reag, 2 do b.shopping[reag[i]] = (b.shopping[reag[i]] or 0) + reag[i + 1] * st.crafts end
  end
  return b
end

function P.Tree(opts)
  local marks = { opts.from }
  for _, m in ipairs(P.MILESTONES) do if m > opts.from and m < opts.to then marks[#marks + 1] = m end end
  marks[#marks + 1] = opts.to
  local parts = {}
  for i = 1, #marks - 1 do
    local plans, seenSig = {}, {}
    for _, m in ipairs(MODES) do
      local o = {}
      for k, v in pairs(opts) do o[k] = v end
      o.from, o.to, o.mode = marks[i], marks[i + 1], m[1]
      local plan = P.Plan(o)
      if not plan.stuckAt then
        local sig = {}
        for _, st in ipairs(plan.steps) do sig[#sig + 1] = st.spell .. ":" .. st.from .. ":" .. st.crafts end
        sig = table.concat(sig, ",")
        if not seenSig[sig] then seenSig[sig] = true; plans[#plans + 1] = { label = m[2], plan = plan } end
      end
    end
    -- common cut points: skills where every route starts a step
    local cut = {}
    for _, pl in ipairs(plans) do
      local set = {}
      for _, st in ipairs(pl.plan.steps) do set[st.from] = true end
      for k in pairs(cut) do if not set[k] then cut[k] = nil end end
      if _ == 1 then for k in pairs(set) do cut[k] = true end end
    end
    local list = { marks[i] }
    for k = marks[i] + 1, marks[i + 1] - 1 do if cut[k] then list[#list + 1] = k end end
    list[#list + 1] = marks[i + 1]
    for j = 1, #list - 1 do
      local a, z = list[j], list[j + 1]
      local part, seen = { from = a, to = z, branches = {} }, {}
      for _, pl in ipairs(plans) do
        local steps, sig = {}, {}
        for _, st in ipairs(pl.plan.steps) do
          if st.from >= a and st.to <= z then steps[#steps + 1] = st; sig[#sig + 1] = st.spell .. ":" .. st.crafts end
        end
        sig = table.concat(sig, ",")
        if #steps > 0 and not seen[sig] then seen[sig] = true; part.branches[#part.branches + 1] = branchOf(pl.label, steps) end
      end
      parts[#parts + 1] = part
    end
  end
  return parts
end

-- money text: 1g 20s 5c
function P.Money(c)
  c = math.floor(c + 0.5)
  local neg = c < 0; if neg then c = -c end
  local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local t = (g > 0 and g .. "g " or "") .. ((g > 0 or s > 0) and s .. "s " or "") .. cc .. "c"
  return (neg and "-" or "") .. t
end

return P
