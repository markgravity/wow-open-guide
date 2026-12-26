-- Open Guide: which shelf of the guide list a guide stands on. Worked out from what a guide has (its tags, then the words of its title),
-- so every guide already shared has one; the format knows nothing of it.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local C = {}
GF.Category = C

-- the shelves in the order of the list. all / started / mine say something about the player, the others about the guide
C.LIST = {
  { key = "all", name = "All guides", glyph = "guides" },
  { key = "started", name = "In progress", glyph = "step" },
  { key = "mine", name = "Made by me", glyph = "person" },
  { key = "leveling", name = "Leveling, quests", glyph = "accept" },
  { key = "dungeon", name = "Dungeons, raids", glyph = "fight" },
  { key = "profession", name = "Professions", glyph = "craft" },
  { key = "pet", name = "Pets, mounts", glyph = "paw" },
  { key = "item", name = "Items", glyph = "item" },
  { key = "other", name = "Other", glyph = "note" },
}
-- word -> shelf. SURE words win over WEAK ones, which many guides have beside a better one
local SURE = {
  profession = "profession", professions = "profession", alchemy = "profession", blacksmithing = "profession", enchanting = "profession", engineering = "profession",
  herbalism = "profession", leatherworking = "profession", mining = "profession", skinning = "profession", tailoring = "profession", cooking = "profession",
  ["first aid"] = "profession", fishing = "profession",
  pet = "pet", pets = "pet", companion = "pet", mount = "pet", mounts = "pet",
  bag = "item", bags = "item", toy = "item", toys = "item", item = "item", items = "item", gear = "item", weapon = "item", armor = "item",
  dungeon = "dungeon", dungeons = "dungeon", raid = "dungeon", raids = "dungeon", boss = "dungeon", attunement = "dungeon",
  leveling = "leveling", levelling = "leveling", experience = "leveling", xp = "leveling",
}
local WEAK = { quest = "leveling", quests = "leveling", ["quest chain"] = "leveling", questing = "leveling" }

local function InTitle(title, words)
  local first, shelf
  for w, key in pairs(words) do
    local at = title:find("%f[%w]" .. w .. "%f[%W]")
    if at and (not first or at < first) then first, shelf = at, key end
  end
  return shelf
end
-- the shelf of a guide: its tags in the order the author wrote them, then its title
function C.Of(g)
  for _, words in ipairs({ SURE, WEAK }) do
    for _, t in ipairs(g.tags or {}) do
      local key = words[strtrim(t:lower())]
      if key then return key end
    end
  end
  local title = g.title:lower()
  return InTitle(title, SURE) or InTitle(title, WEAK) or title:find("%d+%s?%-%s?%d+") and "leveling" or "other"
end

-- e = an entry of Library.List(): is it on this shelf?
function C.Has(key, e)
  if key == "all" then return true end
  if key == "started" then
    local p = GF.Run.Progressed(e.guide.id)
    return p ~= nil and p.done < p.total
  end
  if key == "mine" then return e.imported and GF.Library.Own(e.guide.id) end
  return C.Of(e.guide) == key
end
-- the shelves with something on them: { { key, name, glyph, count }, ... }
function C.Shelves(list)
  local out = {}
  for _, c in ipairs(C.LIST) do
    local n = 0
    for _, e in ipairs(list) do if C.Has(c.key, e) then n = n + 1 end end
    if n > 0 or c.key == "all" then out[#out + 1] = { key = c.key, name = c.name, glyph = c.glyph, count = n } end
  end
  return out
end
