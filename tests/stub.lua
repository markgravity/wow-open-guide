-- minimal WoW stubs so the pure files load under luajit
OpenGuide = {}
UnitName = function() return "Tester" end
GetRealmName = function() return "Test" end
local noop = function() end
local frame = setmetatable({}, { __index = function() return noop end })
CreateFrame = function() return frame end
C_AuctionHouse = nil
time = os.time
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
print_ = print
for _, f in ipairs({ "Game", "Games/Forever/Data", "Planner", "Skinning", "Route" }) do dofile("OpenGuide/" .. f .. ".lua") end
return OpenGuide
