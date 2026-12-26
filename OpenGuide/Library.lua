-- Open Guide: the guides the player can pick: built-in ones (Games/<version>/Guides/*.lua register here) and imported ones (saved variables).
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local L = { builtin = {}, order = {} }
GF.Library = L

-- built-in guides register themselves: GF.Library.Add(guide)
function L.Add(g)
  local ok, err = GF.Guide.Validate(g)
  if not ok then
    if GF.Print then GF.Print("built-in guide " .. tostring(g and g.id) .. " rejected: " .. err) end
    return false
  end
  if not L.builtin[g.id] then L.order[#L.order + 1] = g.id end
  L.builtin[g.id] = g
  return true
end

local function Saved()
  local d = GF.DB()
  d.guides = d.guides or {}
  return d.guides
end

-- guides made at run time (the profession routes): fn() calls L.Add; run once, on the first List / Get (after login)
L.lazy = {}
function L.Lazy(fn) L.lazy[#L.lazy + 1] = fn end
local function Ensure()
  if #L.lazy == 0 then return end
  local list = L.lazy
  L.lazy = {}
  for _, fn in ipairs(list) do if GF.Safe then GF.Safe(fn) else fn() end end
end

-- list for the picker: { guide, imported = bool, mine = bool }, built-in first, then the saved ones by title
function L.List()
  Ensure()
  local out = {}
  for _, id in ipairs(L.order) do out[#out + 1] = { guide = L.builtin[id], imported = false } end
  local mine = {}
  for _, g in pairs(Saved()) do mine[#mine + 1] = g end
  table.sort(mine, function(a, b) return a.title:lower() < b.title:lower() end)
  for _, g in ipairs(mine) do out[#out + 1] = { guide = g, imported = true, mine = L.Mine(g.id) } end
  return out
end

-- the builder's test run: one guide under a reserved id that the runner can follow but the list does not show (saved, so a
-- /reload in the middle of a test keeps it)
L.TEST_ID = "builder-test"
function L.SetTest(g)
  local d = GF.DB()
  if g == nil then d.test = nil; return true end
  local ok, err = GF.Guide.Validate(g)
  if not ok or g.id ~= L.TEST_ID then return false, err or "bad test id" end
  d.test = g
  return true
end

function L.Get(id)
  Ensure()
  local g = Saved()[id] or L.builtin[id]
  if g or id ~= L.TEST_ID then return g end
  return GF.DB().test
end
-- a saved guide (imported or made here) / any guide with this id
function L.Saved(id) return Saved()[id] ~= nil end
function L.Has(id) Ensure(); return Saved()[id] ~= nil or L.builtin[id] ~= nil or id == L.TEST_ID end
-- made in the builder on this account
function L.Mine(id) local m = GF.DB().mine; return m and m[id] and true or false end
-- the player's own guide: made here, or imported back with this character as its author (a new computer). Only these are edited
-- in place; editing any other guide makes a copy with its own id, so it never passes for a new version of somebody else's guide.
function L.Own(id)
  local g = Saved()[id]
  if not g then return false end
  local me = UnitName and UnitName("player")
  return L.Mine(id) or (me ~= nil and g.author == me)
end

-- import a decoded guide; an imported guide with the same id is replaced (a newer version of the same guide)
function L.Import(g)
  local ok, err = GF.Guide.Validate(g)
  if not ok then return false, err end
  if L.builtin[g.id] then g.id = g.id .. "-imported" end
  local replaced = Saved()[g.id] ~= nil
  Saved()[g.id] = g
  return true, replaced
end

-- the builder saves the author's own guide: kept like an imported one, and marked as his
function L.Save(g)
  local ok, err = GF.Guide.Validate(g)
  if not ok then return false, err end
  Ensure()
  if L.builtin[g.id] or g.id == L.TEST_ID then return false, "that id belongs to a built-in guide" end
  local replaced = Saved()[g.id] ~= nil
  Saved()[g.id] = g
  local d = GF.DB()
  d.mine = d.mine or {}
  d.mine[g.id] = true
  return true, replaced
end

function L.Remove(id)
  if Saved()[id] then
    Saved()[id] = nil
    local m = GF.DB().mine
    if m then m[id] = nil end
    if GF.Run then GF.Run.Forget(id) end
    return true
  end
end
