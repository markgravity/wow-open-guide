-- luajit tests/route_test.lua  (run from the repo root)
local GF = dofile("tests/stub.lua")
local P, R = GF.Planner, GF.Route
local fails = 0
local function ok(c, msg) if not c then fails = fails + 1; print("FAIL " .. msg) end end

-- planner basics
local plan = P.Plan({ line = 165, from = 1, to = 150 })
ok(not plan.stuckAt, "plan 1-150 reaches the target")
ok(plan.steps[1].from == 1 and plan.steps[#plan.steps].to == 150, "plan covers 1..150")
for i = 2, #plan.steps do ok(plan.steps[i].from == plan.steps[i - 1].to, "steps are contiguous") end
ok(P.Money(12345) == "1g 23s 45c", "money text")
-- a vendor item never costs more than the vendor asks, whatever the auction house says
local thread = P.ItemPrice(2320, nil)
ok(select(2, P.ItemPrice(2320, { [2320] = thread * 5 })) == "vendor", "vendor price beats a dearer auction")
ok(select(2, P.ItemPrice(2320, { [2320] = 1 })) == "ah", "a cheaper auction beats the vendor")

-- sections
ok(R.SectionFor(1) == 1 and R.SectionFor(74) == 1 and R.SectionFor(75) == 2 and R.SectionFor(300) == 4, "section of a skill")

-- a section at skill 60: only what is left
local m = R.Build({ line = 165, cur = 60, max = 75 })
ok(m.sectionIndex == 1 and m.section[2] == 75, "default section holds the skill")
ok(#m.paths >= 1, "paths")
ok(m.paths[1].label == "Cheapest", "cheapest first")
ok(#m.steps >= 1 and m.current == m.steps[1], "current step first")
for _, s in ipairs(m.steps) do ok(s.to > 60, "no finished step in the list") end
ok(m.current.from <= 60 and m.current.status == "current", "current step holds skill 60")
ok(not m.complete and not m.capped and not m.ahead, "plain state")
local fast = R.Build({ line = 165, cur = 75, max = 150, mode = "Fastest" })
local cheap = R.Build({ line = 165, cur = 75, max = 150 })
ok(#cheap.paths == 1 or (fast.path.label == "Fastest" and fast.path.crafts < cheap.path.crafts), "fastest path has fewer crafts")
ok(cheap.path.buy <= fast.path.buy, "cheapest path costs no more")

-- in every section the path called Cheapest is the cheapest to buy, and Fastest is only offered when it saves crafts
for i, sec in ipairs(R.SECTIONS) do
  local mm = R.Build({ line = 165, cur = sec[1], max = 300 })
  ok(mm.paths[1].label == "Cheapest", "section " .. i .. ": cheapest first")
  for j = 2, #mm.paths do
    local pth = mm.paths[j]
    ok(pth.buy >= mm.paths[1].buy, ("section %d: %s (%d) is not cheaper than Cheapest (%d)"):format(i, pth.label, pth.buy, mm.paths[1].buy))
    if pth.label == "Fastest" then ok(pth.crafts < mm.paths[1].crafts, "section " .. i .. ": Fastest saves crafts") end
  end
end

-- counts follow the live skill; random recipes give a range
local a60 = m.current.left
local m61 = R.Build({ line = 165, cur = 61, max = 75 })
ok(m61.current.spell ~= m.current.spell or m61.current.left <= a60, "one point later, no more crafts left")
local step = { kind = "craft", spell = 2152, recipe = GF.Data.recipes[2152], from = 1, to = 55 }   -- Light Armor Kit: orange 1, yellow 30, grey 60
local about, upTo = R.Left(step, 1)
ok(about > 0 and upTo >= about, "about <= up to")
local sure = { kind = "craft", spell = 2152, recipe = GF.Data.recipes[2152], from = 1, to = 30 }
local a2, u2 = R.Left(sure, 1)
ok(a2 == 29 and u2 == 29, "orange only: exact count")
local green = { kind = "craft", spell = 2152, recipe = GF.Data.recipes[2152], from = 50, to = 55 }
local a3, u3 = R.Left(green, 50)
ok(a3 == 20 and u3 > a3, "green: 4 crafts a point on average, more when unlucky")
ok(select(1, R.Left(green, 53)) == 8, "two points left: 8 crafts")
ok(select(1, R.Left(green, 55)) == 0, "skill reached: nothing left, even if crafts were planned")
-- the client's real difficulty wins at the current skill
local real = function() return 0 end   -- the client says orange
local a4 = R.Left(green, 50, { cur = 50, real = real })
ok(a4 == 17, "real difficulty used for the current point (1 + 4 x 4)")
local pr = R.Progress({ left = 8, upTo = 14 }, 13, 12)
ok(pr.state == "unlucky" and pr.total == 21, "more crafted than planned and still short: keep crafting")
ok(R.Progress({ left = 5, upTo = 5 }, 0).state == "sure", "orange step is sure")

-- a recipe the client reports grey is planned around
local firstSpell = m.current.spell
local g = R.Build({ line = 165, cur = 60, max = 75, real = function(spell) return spell == firstSpell and 3 or nil end })
ok(g.current and g.current.spell ~= firstSpell and g.greyed, "grey recipe replaced")

-- shopping: need / have / buy, netting of what the path makes itself
local have = { }
local s1 = R.Build({ line = 165, cur = 60, max = 75, have = function(id) return have[id] or 0 end })
ok(#s1.shopping > 0, "shopping rows")
local row = s1.shopping[1]
ok(row.need > 0 and row.have == 0 and row.buy == row.need and row.where, "nothing in the bags: buy all")
have[row.id] = row.need - 1
local s2 = R.Build({ line = 165, cur = 60, max = 75, have = function(id) return have[id] or 0 end })
local r2
for _, r in ipairs(s2.shopping) do if r.id == row.id then r2 = r end end
ok(r2.have == row.need - 1 and r2.buy == 1, "one short")
ok(s2.path.buy < s1.path.buy, "less to pay with mats in the bags")
have[row.id] = row.need + 5
local s3 = R.Build({ line = 165, cur = 60, max = 75, have = function(id) return have[id] or 0 end })
for _, r in ipairs(s3.shopping) do if r.id == row.id then ok(r.buy == 0, "enough: nothing to buy") end end
ok(s3.shopping[#s3.shopping].buy == 0, "satisfied rows sink to the bottom")
-- netting: Dark Leather Belt (3766) needs a Fine Leather Belt (item 4246); when an earlier step of the path crafts
-- those (3763), only the missing ones are bought
local rec = GF.Data.recipes
local function raw(spell, from, to) return { spell = spell, recipe = rec[spell], from = from, to = to, crafts = to - from } end
local net = R.BuildPath({ line = 165, cur = 80 }, { 75, 150 }, "test", { raw(3763, 80, 85), raw(3766, 85, 92) })
local belts
for _, r in ipairs(net.shopping) do if r.id == 4246 then belts = r.need end end
local madeBelts, usedBelts = net.steps[1].left, net.steps[2].left
ok(madeBelts > 0 and usedBelts > madeBelts, "test setup: fewer belts made than used")
ok(belts == usedBelts - madeBelts, "belts the path makes itself are netted out")
ok(net.steps[2].usesOwn, "the step knows it uses the path's own crafts")
local net2 = R.BuildPath({ line = 165, cur = 80 }, { 75, 150 }, "test", { raw(3766, 80, 87), raw(3763, 87, 90) })
for _, r in ipairs(net2.shopping) do if r.id == 4246 then ok(r.need == net2.steps[1].left, "belts crafted later do not count") end end

-- where to buy
local kind, text, v, n = R.Where(2320, 165, { faction = "A" })
ok(kind == "vendor" and v and n > 3, "thread comes from vendors")
local _, _, v2 = R.Where(2320, 165, { faction = "A", zone = "Elwynn Forest" })
ok(v2 and v2[2] == "Elwynn Forest", "the vendor in my zone first")
local _, _, v3 = R.Where(2320, 165, { faction = "H" })
ok(v3 and v3[3]:find("H"), "horde gets a horde vendor")
ok(R.Where(2318, 165, {}) == "ah", "leather: auction house")
ok(#(R.Vendors(2320, { faction = "A" }, 5)) == 5, "vendor list for the tooltip")

-- states
local done = R.Build({ line = 165, cur = 75, max = 150, section = 1 })
ok(done.complete and #done.steps == 0, "finished section")
local cap = R.Build({ line = 165, cur = 75, max = 75 })
ok(cap.sectionIndex == 2 and cap.capped, "at the cap: the trainer comes first")
local ahead = R.Build({ line = 165, cur = 60, max = 75, section = 2 })
ok(ahead.ahead and ahead.steps[1].from == 75, "a later section can be looked at")

-- skinning
local s = R.Build({ line = 393, cur = 80, max = 150 })
ok(#s.steps >= 2 and s.steps[#s.steps].to == 150 and s.current.kind == "skin", "skinning bands to 150")
ok(#s.shopping == 0 and s.path.buy == 0, "skinning needs nothing")
ok(s.current.left > 0 and s.current.upTo >= s.current.left, "skinning counts")
for i = 2, #s.steps do ok(s.steps[i].from == s.steps[i - 1].to, "skinning bands are contiguous") end
local beasts = R.Beasts(17, 19, 6)
ok(#beasts > 0 and beasts[1][3] >= 17 and beasts[1][2] <= 19, "beasts for a level band")
local n0 = R.Build({ line = 393, cur = nil })
ok(not n0.learned and n0.current == n0.steps[1], "unlearned: first step is the one to do")

print(fails == 0 and "route_test: all ok" or ("route_test: " .. fails .. " failed"))
if arg and arg[1] == "-v" then
  for _, st in ipairs(m.steps) do print(st.status, st.from, st.to, st.recipe[2], st.left, st.upTo, st.color) end
  for _, r in ipairs(cheap.shopping) do print(r.need, r.name, r.where, r.unit, r.kind) end
  for _, st in ipairs(s.steps) do print(st.status, st.from, st.to, st.levelLo, st.levelHi, st.left, st.upTo) end
  for _, b in ipairs(beasts) do print(unpack(b)) end
  for _, p in ipairs(cheap.paths) do print(p.label, p.crafts, p.upTo, P.Money(p.buy)) end
end
os.exit(fails == 0 and 0 or 1)
