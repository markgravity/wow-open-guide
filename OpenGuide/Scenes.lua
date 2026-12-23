-- which picture a guide gets. The same rule as the website's scene().
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local C = {}
GF.Scenes = C

-- UiMap id -> picture (Media/posters/<name>.blp, Media/wide/<name>.blp)
C.ZONES = {
  [947] = "road",
  [1411] = "durotar",
  [1412] = "mulgore",
  [1413] = "barrens",
  [1414] = "road",
  [1415] = "road",
  [1416] = "alterac",
  [1417] = "arathi",
  [1418] = "badlands",
  [1419] = "blasted-lands",
  [1420] = "tirisfal",
  [1421] = "silverpine",
  [1422] = "western-plaguelands",
  [1423] = "eastern-plaguelands",
  [1424] = "hillsbrad",
  [1425] = "hinterlands",
  [1426] = "dun-morogh",
  [1427] = "searing-gorge",
  [1428] = "burning-steppes",
  [1429] = "elwynn",
  [1430] = "deadwind",
  [1431] = "duskwood",
  [1432] = "loch-modan",
  [1433] = "redridge",
  [1434] = "stranglethorn",
  [1435] = "swamp-of-sorrows",
  [1436] = "westfall",
  [1437] = "wetlands",
  [1438] = "teldrassil",
  [1439] = "darkshore",
  [1440] = "ashenvale",
  [1441] = "thousand-needles",
  [1442] = "stonetalon",
  [1443] = "desolace",
  [1444] = "feralas",
  [1445] = "dustwallow",
  [1446] = "tanaris",
  [1447] = "azshara",
  [1448] = "felwood",
  [1449] = "ungoro",
  [1450] = "moonglade",
  [1451] = "silithus",
  [1452] = "winterspring",
  [1453] = "stormwind",
  [1454] = "orgrimmar",
  [1455] = "ironforge",
  [1456] = "thunder-bluff",
  [1457] = "darnassus",
  [1458] = "undercity",
  [1459] = "battleground",
  [1460] = "battleground",
  [1461] = "battleground",
  [1463] = "road",
  [1464] = "road",
  [2482] = "hyjal",
  [2521] = "zephras",
  [2524] = "darkspear",
  [2548] = "riverglades",
  [2652] = "shendralas",
  [2665] = "zephras",
}
-- a word of the title -> picture, for a guide that mostly happens nowhere in particular
C.WORDS = {
  { "skinning", "craft" },
  { "leatherworking", "craft" },
  { "mining", "mine" },
  { "blacksmithing", "forge" },
  { "engineering", "forge" },
  { "herbalism", "herbs" },
  { "alchemy", "alchemy" },
  { "fishing", "lake" },
  { "cooking", "cookpot" },
  { "tailoring", "loom" },
  { "enchanting", "alchemy" },
  { "first aid", "loom" },
}
C.DEFAULT = "road"
-- the band under each picture: { r, g, b }
C.BAND = {
  ["durotar"] = { 0.463, 0.137, 0.059 },
  ["mulgore"] = { 0.208, 0.365, 0.200 },
  ["barrens"] = { 0.435, 0.259, 0.071 },
  ["teldrassil"] = { 0.227, 0.145, 0.376 },
  ["darkshore"] = { 0.169, 0.255, 0.322 },
  ["ashenvale"] = { 0.137, 0.290, 0.314 },
  ["thousand-needles"] = { 0.478, 0.227, 0.141 },
  ["stonetalon"] = { 0.247, 0.322, 0.188 },
  ["desolace"] = { 0.322, 0.290, 0.275 },
  ["feralas"] = { 0.106, 0.353, 0.235 },
  ["dustwallow"] = { 0.200, 0.282, 0.227 },
  ["tanaris"] = { 0.502, 0.314, 0.110 },
  ["azshara"] = { 0.541, 0.227, 0.110 },
  ["felwood"] = { 0.204, 0.251, 0.110 },
  ["ungoro"] = { 0.078, 0.314, 0.251 },
  ["moonglade"] = { 0.094, 0.227, 0.353 },
  ["silithus"] = { 0.361, 0.188, 0.251 },
  ["winterspring"] = { 0.271, 0.263, 0.486 },
  ["hyjal"] = { 0.122, 0.322, 0.251 },
  ["zephras"] = { 0.114, 0.333, 0.478 },
  ["darkspear"] = { 0.478, 0.173, 0.235 },
  ["shendralas"] = { 0.416, 0.227, 0.251 },
  ["alterac"] = { 0.318, 0.271, 0.424 },
  ["arathi"] = { 0.353, 0.329, 0.125 },
  ["badlands"] = { 0.490, 0.247, 0.110 },
  ["blasted-lands"] = { 0.353, 0.110, 0.110 },
  ["tirisfal"] = { 0.149, 0.161, 0.263 },
  ["silverpine"] = { 0.173, 0.282, 0.282 },
  ["western-plaguelands"] = { 0.361, 0.251, 0.094 },
  ["eastern-plaguelands"] = { 0.400, 0.188, 0.110 },
  ["hillsbrad"] = { 0.208, 0.373, 0.180 },
  ["hinterlands"] = { 0.122, 0.341, 0.267 },
  ["dun-morogh"] = { 0.204, 0.314, 0.420 },
  ["searing-gorge"] = { 0.298, 0.180, 0.141 },
  ["burning-steppes"] = { 0.282, 0.094, 0.118 },
  ["elwynn"] = { 0.110, 0.290, 0.200 },
  ["deadwind"] = { 0.247, 0.231, 0.314 },
  ["duskwood"] = { 0.086, 0.137, 0.184 },
  ["loch-modan"] = { 0.133, 0.325, 0.416 },
  ["redridge"] = { 0.486, 0.188, 0.141 },
  ["stranglethorn"] = { 0.059, 0.290, 0.243 },
  ["swamp-of-sorrows"] = { 0.184, 0.271, 0.188 },
  ["westfall"] = { 0.420, 0.184, 0.106 },
  ["wetlands"] = { 0.227, 0.329, 0.188 },
  ["riverglades"] = { 0.165, 0.361, 0.353 },
  ["stormwind"] = { 0.059, 0.278, 0.325 },
  ["orgrimmar"] = { 0.416, 0.102, 0.078 },
  ["ironforge"] = { 0.220, 0.282, 0.353 },
  ["thunder-bluff"] = { 0.424, 0.227, 0.157 },
  ["darnassus"] = { 0.290, 0.188, 0.471 },
  ["undercity"] = { 0.125, 0.220, 0.173 },
  ["battleground"] = { 0.200, 0.286, 0.173 },
  ["road"] = { 0.122, 0.353, 0.314 },
  ["craft"] = { 0.063, 0.224, 0.227 },
  ["forge"] = { 0.290, 0.125, 0.157 },
  ["alchemy"] = { 0.133, 0.227, 0.314 },
  ["mine"] = { 0.227, 0.188, 0.251 },
  ["herbs"] = { 0.141, 0.341, 0.227 },
  ["lake"] = { 0.318, 0.188, 0.290 },
  ["cookpot"] = { 0.122, 0.208, 0.282 },
  ["loom"] = { 0.369, 0.173, 0.259 },
}

function C.Of(g)
  local count, order, placed = {}, {}, 0
  for _, s in ipairs(g.steps) do
    if s.at then
      if not count[s.at.map] then count[s.at.map] = 0; order[#order + 1] = s.at.map end
      count[s.at.map] = count[s.at.map] + 1
      placed = placed + 1
    end
  end
  local best
  for _, map in ipairs(order) do if not best or count[map] > count[best] then best = map end end
  local title, craft = g.title:lower(), nil
  for _, w in ipairs(C.WORDS) do if not craft and title:find(w[1], 1, true) then craft = w[2] end end
  local profession = false
  for _, t in ipairs(g.tags or {}) do profession = profession or t:lower() == "profession" end
  if craft and (profession or placed < #g.steps / 4) then return craft end
  return C.ZONES[best or 0] or craft or C.DEFAULT
end

local MEDIA = "Interface\\AddOns\\OpenGuide\\Media\\"
function C.Poster(name) return MEDIA .. "posters\\" .. name end
function C.Wide(name) return MEDIA .. "wide\\" .. name end
