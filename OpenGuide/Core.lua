-- Open Guide: namespace, saved variables, profession helpers.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
-- professions of this version of the game: Games/<version>/Data.lua fills it
GF.Data = GF.Data or { recipes = {}, items = {}, vendors = {}, trainers = {}, learn = {}, soldBy = {}, limited = {}, ranks = {}, skills = {}, nodes = {}, fishing = {}, start = {} }

GF.LINES = { [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [182] = "Herbalism", [185] = "Cooking",
  [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting", [356] = "Fishing", [393] = "Skinning" }
GF.ORDER = { 171, 164, 333, 202, 182, 165, 186, 393, 197, 185, 129, 356 }

function GF.Print(msg) print("|cffffd100Open Guide:|r " .. tostring(msg)) end

function GF.DB()
  OpenGuideDB = OpenGuideDB or {}
  local d = OpenGuideDB
  d.prices = d.prices or {}
  d.chars = d.chars or {}     -- per character: see GF.Char
  d.known, d.crafted, d.scanned = nil, nil, nil -- 1.0 kept these for the whole account
  d.ui = d.ui or {}
  return d
end

-- What belongs to this character (the saved variables are shared by the account):
--   known = { [spell] = true } recipes the profession window listed as learned, scanned = { [line] = true } professions it showed,
--   crafted = { [spell] = n } crafts counted by the addon, track = step progress of the window
function GF.Char()
  local d = GF.DB()
  local key = (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
  local c = d.chars[key]
  if not c then c = {}; d.chars[key] = c end
  c.known, c.scanned, c.crafted, c.track = c.known or {}, c.scanned or {}, c.crafted or {}, c.track or {}
  return c
end

-- current, max skill of a line (nil when the profession is not learned)
function GF.Skill(line)
  local fake = GF.fakeSkill and GF.fakeSkill[line]
  if fake == false then return nil elseif fake then return fake, 300 end
  if C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
    local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, line)
    if ok and info and (info.maxSkillLevel or 0) > 0 then return info.skillLevel or 0, info.maxSkillLevel end
  end
  if GetProfessions and GetProfessionInfo then
    local list = { GetProfessions() }
    for i = 1, 6 do
      local idx = list[i]
      if idx then
        local ok, _, _, level, max, _, _, skillLine = pcall(GetProfessionInfo, idx)
        if ok and skillLine == line then return level, max end
      end
    end
  end
end

-- run fn, keep the traceback of a failure in the saved variables (OpenGuideDB.errors)
function GF.Safe(fn, ...)
  local ok, err = xpcall(fn, function(e) return tostring(e) .. "\n" .. (debugstack and debugstack(2, 12, 0) or "") end, ...)
  if not ok then
    local d = GF.DB(); d.errors = d.errors or {}
    if #d.errors < 30 then d.errors[#d.errors + 1] = err end
    GF.Print("|cffff5555error|r " .. tostring(err):sub(1, 200))
  end
  return ok
end

-- changes whenever something a cached plan depends on changes (prices, known recipes)
GF.stamp = 1
function GF.Touch() GF.stamp = GF.stamp + 1 end

local function TradeSkillLine()
  if not (C_TradeSkillUI and C_TradeSkillUI.IsTradeSkillReady and C_TradeSkillUI.IsTradeSkillReady()) then return nil end
  local ok, info = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
  return ok and info and info.professionID or nil
end
GF.TradeSkillLine = TradeSkillLine

-- recipes the open profession window lists as learned: remembered per character in the saved variables
function GF.ScanKnown()
  local line = TradeSkillLine()
  if not line or not C_TradeSkillUI.GetAllRecipeIDs then return 0 end
  local d = GF.Char()
  local known, n, changed = d.known, 0, false
  local listed = {}
  for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
    local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, id)
    if ok and info and info.learned then listed[id] = true end
  end
  if not next(listed) then return 0 end
  -- every recipe of this profession: known when the window lists it as learned, forgotten when it does not (any more)
  for id, r in pairs(GF.Data.recipes) do
    if r[1] == line then
      local has = listed[id] or nil
      if known[id] ~= has then known[id] = has; changed = true end
      if has then n = n + 1 end
    end
  end
  if n > 0 and not d.scanned[line] then d.scanned[line] = true; changed = true end
  if changed then GF.Touch() end
  return n
end

-- the client's own difficulty of a recipe right now (0 orange .. 3 grey); only readable while the profession is open
function GF.Real(spell)
  local r = GF.Data.recipes[spell]
  if not r or TradeSkillLine() ~= r[1] then return nil end
  local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, spell)
  if ok and info and info.learned and type(info.relativeDifficulty) == "number" then return info.relativeDifficulty end
end

-- items in the bags (and the bank when the player ticked it)
function GF.Have(id)
  local ok, n = pcall(C_Item.GetItemCount, id, GF.DB().ui.bank and true or false)
  return ok and n or 0
end

-- Open the profession window on a recipe. Checked in the Forever client (2026-12-15): C_TradeSkillUI.OpenRecipe opens the
-- window with the recipe selected when it was closed; when it is open, CraftingPage:SelectRecipe does it. An unlearned
-- recipe is not in the window's list, so only the window opens.
function GF.OpenRecipe(spell)
  local r = GF.Data.recipes[spell]
  if not r or not C_TradeSkillUI then return false end
  if TradeSkillLine() == r[1] and ProfessionsFrame and ProfessionsFrame:IsShown() then
    local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, spell)
    if ok and info and info.learned and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SelectRecipe then
      if pcall(ProfessionsFrame.CraftingPage.SelectRecipe, ProfessionsFrame.CraftingPage, info) then return true end
    end
    pcall(C_TradeSkillUI.CloseTradeSkill)
  end
  if C_TradeSkillUI.OpenRecipe then
    local ok = pcall(C_TradeSkillUI.OpenRecipe, spell)
    if ok and TradeSkillLine() == r[1] then return true end
  end
  return pcall(C_TradeSkillUI.OpenTradeSkill, r[1])
end

-- Craft `count` of a recipe. Must run inside the player's own click (a hardware event): checked in the Forever client,
-- C_TradeSkillUI.CraftRecipe works from a click or key press with the profession open (opening it in the same click is
-- enough) and is blocked (ADDON_ACTION_BLOCKED) from a timer. Returns false + reason when it cannot start.
function GF.Craft(spell, count)
  local r = GF.Data.recipes[spell]
  if not r or not (C_TradeSkillUI and C_TradeSkillUI.CraftRecipe) then return false, "This client has no crafting call." end
  GF.OpenRecipe(spell) -- opens the profession when needed and shows the recipe being crafted
  if TradeSkillLine() ~= r[1] then return false, "Open " .. GF.LINES[r[1]] .. " first." end
  local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, spell)
  if not (ok and info and info.learned) then return false, "You have not learned " .. r[2] .. " yet." end
  local can = C_TradeSkillUI.GetCraftableCount and select(2, pcall(C_TradeSkillUI.GetCraftableCount, spell)) or nil
  if type(can) == "number" then
    if can <= 0 then return false, "Materials are missing." end
    count = math.min(count or 1, can)
  end
  local done, err = pcall(C_TradeSkillUI.CraftRecipe, spell, math.max(1, count or 1))
  if not done then return false, tostring(err) end
  return true
end

local pending
local function Refresh()
  if pending then return end
  pending = true
  C_Timer.After(0.15, function()
    pending = false
    if GF.UI and GF.UI.Refresh then GF.UI.Refresh(true) end
  end)
end
GF.RefreshSoon = Refresh

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_LIST_UPDATE", "SKILL_LINES_CHANGED", "CHAT_MSG_SKILL",
  "NEW_RECIPE_LEARNED", "BAG_UPDATE_DELAYED", "UNIT_SPELLCAST_SUCCEEDED", "ZONE_CHANGED_NEW_AREA", "ADDON_ACTION_BLOCKED", "UI_ERROR_MESSAGE" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, arg, arg2, spell)
  if event == "ADDON_LOADED" then
    if arg == "OpenGuide" then GF.DB() end
    return
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    -- one event a craft: the count of crafts the step card shows
    if arg ~= "player" or not GF.Data.recipes[spell] then return end
    local c = GF.Char().crafted
    c[spell] = (c[spell] or 0) + 1
  elseif event == "UI_ERROR_MESSAGE" then
    -- crafted gear does not stack: a queue stops when the bags are full, and the step card says why
    local text = arg2
    if not (GF.UI and GF.UI.Shown and GF.UI.Shown()) or text ~= (ERR_INV_FULL or "Inventory is full.") then return end
    GF.bagsFull = GetTime()
  elseif event == "ADDON_ACTION_BLOCKED" then
    if arg ~= "OpenGuide" then return end
    GF.blocked = (GF.blocked or 0) + 1
  elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" or event == "NEW_RECIPE_LEARNED" then
    pcall(GF.ScanKnown)
    if event == "TRADE_SKILL_SHOW" and GF.UI and GF.UI.Dock then GF.UI.Dock(true) end
  elseif event == "TRADE_SKILL_CLOSE" then
    if GF.UI and GF.UI.Dock then GF.UI.Dock(false) end
  end
  Refresh()
end)

-- key bindings (Bindings.xml): Options > Keybindings > Open Guide. No key is set by the addon
BINDING_NAME_OPENGUIDE_NEXT = "Next step"
BINDING_NAME_OPENGUIDE_PREV = "Previous step"
BINDING_NAME_OPENGUIDE_LIST = "Open or close the guide list"
BINDING_NAME_OPENGUIDE_ARROW = "Show or hide the world arrow"
GF.Keys = {
  Next = function() if GF.Run.Guide() then GF.Run.Next() end end,
  Prev = function() if GF.Run.Guide() then GF.Run.Prev() end end,
  List = function() GF.Picker.Toggle() end,
  Arrow = function() GF.Arrow.Toggle() end,
}

SLASH_OPENGUIDE1 = "/og"
SLASH_OPENGUIDE2 = "/openguide"
if not GF.Game.ready then
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_LOGIN")
  ev:SetScript("OnEvent", function() GF.Print(("works in %s for now, not in %s."):format(GF.ReadyGames(), GF.Game.name)) end)
end
SLASH_OPENGUIDE3 = "/gpf"          -- the addon's old name (Guide Path Forever)
SlashCmdList["OPENGUIDE"] = function(raw)
  raw = strtrim(raw or "")
  local cmd, rest = raw:match("^(%S*)%s*(.*)$")
  cmd = (cmd or ""):lower()
  if GF.Dev and GF.Dev[cmd] then return GF.Dev[cmd](rest) end
  if cmd == "scan" then if GF.Prices then GF.Prices.Scan() end return end
  if cmd == "dark" or cmd == "light" then return GF.Tracker.Style.SetTheme(cmd) end
  if cmd == "wow" then return GF.Tracker.Style.SetNative(not GF.Tracker.Style.Native()) end
  if cmd == "compact" then return GF.Tracker.Style.SetCompact(not GF.Tracker.Style.Compact()) end
  if cmd == "import" then return GF.Picker.ImportBox() end
  if cmd == "build" or cmd == "builder" then return GF.Builder.Command(rest) end
  if cmd == "stop" then return GF.Run.Stop() end
  if cmd == "report" then return GF.Report.Show() end
  if cmd == "arrow" then if rest == "reset" then return GF.Arrow.Reset() end return GF.Arrow.Toggle() end
  if cmd == "auto" then return GF.Auto.Toggle() end
  if cmd == "minimap" then return GF.Minimap.Toggle() end
  if cmd == "pin" then return GF.Arrow.TogglePin() end
  if cmd == "highlight" then return GF.Highlight.Command(rest) end
  GF.Picker.Toggle()
end
