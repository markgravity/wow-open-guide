-- luajit tests/game_test.lua  (from the repo root): the same files in the clients of other versions of the game. What belongs to WoW
-- Forever stays out there, nothing breaks, and guides of another version are refused.
local fails, n = 0, 0
local function check(cond, msg) n = n + 1; if not cond then fails = fails + 1; print("FAIL: " .. msg) end end
local noop = function() end
local text = io.open("OpenGuide/OpenGuide.toc"):read("*a")
local UI = { ["Tracker.lua"] = 1, ["Arrow.lua"] = 1, ["Native.lua"] = 1, ["Highlight.lua"] = 1, ["Picker.lua"] = 1, ["Minimap.lua"] = 1, ["MapPick.lua"] = 1, ["Builder.lua"] = 1 } -- windows: builder_ui_test
local printed
local function Client(interface)
  OpenGuide, OpenGuideDB, printed = nil, nil, {}
  local login = {}
  GetBuildInfo = interface and function() return "x", "1", "d", interface end or nil
  UnitName = function() return "Tester" end; GetRealmName = function() return "Test" end; SlashCmdList = {}
  strmatch = string.match; strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
  CreateFrame = function() local ev; return setmetatable({}, { __index = function(_, k)
    if k == "SetScript" then return function(_, _, fn) login[#login + 1] = fn end end
    return noop end }) end
  local real = print; print = function(s) printed[#printed + 1] = s end
  for file in text:gmatch("\n([%w_\\]+%.lua)") do
    if not UI[file] then dofile("OpenGuide/" .. file:gsub("\\", "/")) end
  end
  if not OpenGuide.Game.ready then for _, fn in ipairs(login) do pcall(fn, nil, "PLAYER_LOGIN") end end
  print = real
  return OpenGuide
end
local function guide(game) return { v = 1, id = "g", title = "G", game = game, steps = { { text = "go" } } } end

local F = Client(16001)
check(F.Game.key == "forever" and F.Game.ready and #F.Library.List() == 3 + 12, "Forever: its guides are there (" .. #F.Library.List() .. ")")
check(next(F.Data.recipes) and F.Scenes.ZONES[1436] == "westfall" and #printed == 0, "Forever: its data, and nothing to say")
check(F.Guide.Validate(guide()) and F.Guide.Validate(guide("forever")) and not F.Guide.Validate(guide("era")), "Forever takes its own guides")
check(F.Draft.Compile(F.Draft.New("me", "x")).game == nil, "a guide made in Forever does not name it (older addons)")
for key, interface in pairs({ era = 11509, tbc = 20506, mop = 50504, retail = 120107 }) do
  local O = Client(interface)
  check(O.Game.key == key and not O.Game.ready, key .. " is recognised")
  check(#O.Library.List() == 0 and next(O.Data.recipes) == nil and next(O.Scenes.ZONES) == nil, key .. ": nothing of Forever")
  local ok, err = O.Guide.Validate(guide()); check(not ok and err:find("for WoW Forever, you play " .. O.Game.name, 1, true), key .. ": " .. tostring(err))
  check(O.Guide.Validate(guide(key)), key .. ": its own guide is fine")
  check(O.Draft.Compile(O.Draft.New("me", "x")).game == key, key .. ": the builder writes the version")
  check(table.concat(printed):find("works in WoW Forever for now, not in " .. O.Game.name, 1, true), key .. ": the player is told: " .. table.concat(printed))
end
local X = Client(38001)
check(X.Game.key == "other" and not X.Guide.Validate(guide()) and #X.Library.List() == 0, "an unknown version")
check(Client(nil).Game.key == "forever", "no client (tests)")
print(("%d checks, %d failed"):format(n, fails))
os.exit(fails == 0 and 0 or 1)
