-- Open Guide: which version of World of Warcraft this is. The rest of the addon asks here and nowhere else.
-- Everything that is true in one version only (quests, NPCs, places, recipes) lives in Games/<folder>/ and starts with
--   if OpenGuide.Game.key ~= "forever" then return end
-- To support another version: ready = true here, a folder with its Maps.lua (and Data.lua, Guides/ when there are some), its files in
-- the TOC, its interface number in the TOC, its own names addon for the builder, and its entry in the website's public/js/games.js.
OpenGuide = OpenGuide or {}
local GF = OpenGuide

local GAMES = {
  forever = { name = "WoW Forever", from = 16000, to = 16999, ready = true, names = "OpenGuide_BuilderData" },
  era = { name = "Classic Era", from = 11300, to = 15999 },
  tbc = { name = "TBC Anniversary", from = 20000, to = 29999 },
  mop = { name = "MoP Classic", from = 50000, to = 59999 },
  retail = { name = "Retail", from = 100000, to = 999999 },
}
GF.Games = GAMES

-- the version a client with this interface number plays; nil: none we know
function GF.GameOf(interface)
  for key, v in pairs(GAMES) do if interface >= v.from and interface <= v.to then return key end end
end

local interface = GetBuildInfo and select(4, GetBuildInfo())
local key = type(interface) == "number" and GF.GameOf(interface) or not interface and "forever" or "other"
GF.Game = { key = key, name = GAMES[key] and GAMES[key].name or "this version of WoW", ready = GAMES[key] and GAMES[key].ready or false,
  names = GAMES[key] and GAMES[key].names }

function GF.ReadyGames()
  local out = {}
  for _, v in pairs(GAMES) do if v.ready then out[#out + 1] = v.name end end
  table.sort(out)
  return table.concat(out, ", ")
end
