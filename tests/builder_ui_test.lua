-- luajit tests/builder_ui_test.lua  (from the repo root): the builder window with a faked client. Frames are mocks (every widget
-- method exists and does nothing much), the game calls the capture buttons read are small fakes; the test drives the builder
-- through its /og build commands and through the buttons' own click handlers, and looks at the draft and the library.
OpenGuideDB = nil
local now = 100
GetTime = function() return now end
InCombatLockdown = function() return false end
UnitName = function(unit) if unit == "player" then return "Tester" end; local u = _G.UNITS[unit]; return u and u.name end
GetRealmName = function() return "Test" end
UNITS = {}
UnitExists = function(unit) return UNITS[unit] ~= nil end
UnitGUID = function(unit) local u = UNITS[unit]; return u and ("Creature-0-70-0-0-" .. u.id .. "-0000") end
UnitReaction = function(unit) local u = UNITS[unit]; return u and (u.hostile and 2 or 5) end
UnitCanAttack = function(_, unit) local u = UNITS[unit]; return u and u.hostile or false end
UnitLevel = function() return 30 end
GetSubZoneText = function() return "Saldean's Farm" end
GetZoneText = function() return "Westfall" end
GetBindLocation = function() return "Goldshire" end
local here = { map = 1436, x = .5594, y = .3106 }
C_Map = { GetBestMapForUnit = function() return here.map end,
  GetPlayerMapPosition = function() return { GetXY = function() return here.x, here.y end } end,
  GetMapInfo = function(m) return { name = m == 1436 and "Westfall" or m == 1429 and "Elwynn Forest" or m == 1415 and "Eastern Kingdoms" or "Somewhere",
    mapType = m == 1415 and 2 or 3, parentMapID = (m == 1436 or m == 1429) and 1415 or 0 } end,
  GetMapInfoAtPosition = function(m, x, y) if m == 1415 then return { mapID = (x < .45 and y > .6) and 1436 or 1429, name = (x < .45 and y > .6) and "Westfall" or "Elwynn Forest" } end end }
local quests = { { id = 783, title = "A Threat Within", complete = true, objectives = {} }, { id = 7, title = "Kobold Camp Cleanup", objectives = { "0/10 Kobold Vermin slain" } } }
C_QuestLog = { GetNumQuestLogEntries = function() return #quests + 1 end,
  GetInfo = function(i) if i == 1 then return { isHeader = true, questID = 0, title = "Zone" } end; local q = quests[i - 1]; return q and { questID = q.id, title = q.title } end,
  IsComplete = function(id) for _, q in ipairs(quests) do if q.id == id then return q.complete end end end,
  GetQuestObjectives = function(id) for _, q in ipairs(quests) do if q.id == id then local o = {}; for k, t in ipairs(q.objectives) do o[k] = { text = t } end; return o end end end,
  GetTitleForQuestID = function(id) for _, q in ipairs(quests) do if q.id == id then return q.title end end; return id == 3861 and "CLUCK!" or nil end,
  GetLogIndexForQuestID = function() return 0 end, IsQuestFlaggedCompleted = function() return false end }
local bags = { { id = 11109, name = "Special Chicken Feed", n = 1 }, { id = 6948, name = "Hearthstone", n = 1 } }
C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and #bags or 0 end,
  GetContainerItemInfo = function(_, slot) local b = bags[slot]; return b and { itemID = b.id, itemName = b.name, stackCount = b.n, iconFileID = 1 } end }
C_Item = { GetItemNameByID = function(id) for _, b in ipairs(bags) do if b.id == id then return b.name end end; return id == 750 and "Tough Wolf Meat" or nil end,
  GetItemInfoInstant = function(id) return id, "x", "y", "", 1, id == 750 and 12 or 0, 0 end, GetItemCount = function() return 0 end, GetItemIconByID = function() return 1 end,
  GetItemSpell = function(id) if id == 6948 then return "Hearthstone", 8690 end end }
GetCursorInfo = function() return nil end
ClearCursor = function() end
C_Timer = { After = function(_, fn) fn() end, NewTicker = function() end }
strsplit = function(sep, s) local t = {}; for p in (s .. sep):gmatch("(.-)" .. sep) do t[#t + 1] = p end; return unpack(t) end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
strmatch = string.match; SlashCmdList = {}; tinsert = table.insert; UISpecialFrames = {}
debugstack = function() return debug.traceback() end

-- mock widgets: Upper-case names are methods; a few keep state so the code under test behaves (text, shown, scripts)
local function Widget(kind, name)
  local w = { _kind = kind, _shown = true, _scripts = {}, _text = nil }
  setmetatable(w, { __index = function(t, k)
    if type(k) ~= "string" or not k:match("^%u") then return nil end
    if k == "SetText" then return function(self, v)
        self._text = v ~= nil and tostring(v) or nil
        self._cursor = nil
        if self._kind == "EditBox" and self._scripts.OnTextChanged then self._scripts.OnTextChanged(self, false) end
      end end
    if k == "GetText" then return function(self) if self._kind == "EditBox" then return self._text or "" end; return self._text end end
    if k == "Show" then return function(self) local was = self._shown; self._shown = true; if not was and self._scripts.OnShow then self._scripts.OnShow(self) end end end
    if k == "Hide" then return function(self)
        local was = self._shown
        self._shown = false
        -- as in the game: an edit box that is hidden (itself or through a parent) loses the keyboard
        local w = FOCUS
        while w do if w == self then FOCUS:ClearFocus(); break end; w = w._parent end
        if was and self._scripts.OnHide then self._scripts.OnHide(self) end
      end end
    if k == "SetShown" then return function(self, v) if v then self:Show() else self:Hide() end end end
    if k == "IsShown" or k == "IsVisible" then return function(self) return self._shown end end
    if k == "SetScript" then return function(self, ev, fn) self._scripts[ev] = fn end end
    if k == "HookScript" then return function(self, ev, fn) local old = self._scripts[ev]; self._scripts[ev] = function(...) if old then old(...) end; fn(...) end end end
    if k == "GetScript" then return function(self, ev) return self._scripts[ev] end end
    if k == "Click" then return function(self) if self._enabled ~= false and self._scripts.OnClick then self._scripts.OnClick(self, "LeftButton") end end end
    if k == "SetEnabled" then return function(self, v) self._enabled = v and true or false end end
    if k == "IsEnabled" then return function(self) return self._enabled ~= false end end
    if k == "SetFocus" then return function(self) if FOCUS and FOCUS ~= self then FOCUS:ClearFocus() end; FOCUS = self end end
    if k == "ClearFocus" then return function(self) if FOCUS == self then FOCUS = nil; if self._scripts.OnEditFocusLost then self._scripts.OnEditFocusLost(self) end end end end
    if k == "HasFocus" then return function(self) return FOCUS == self end end
    if k == "IsMouseOver" then return function() return false end end
    if k == "GetCursorPosition" then return function(self) return self._cursor or #(self._text or "") end end
    if k == "SetCursorPosition" then return function(self, v) self._cursor = v end end
    if k == "GetStringHeight" then return function() return 12 end end
    if k == "GetFrameLevel" or k == "GetEffectiveScale" then return function() return 1 end end
    if k == "SetHeight" then return function(self, v) self._h = v end end
    if k == "SetWidth" then return function(self, v) self._w = v end end
    if k == "SetSize" then return function(self, a, b) self._w, self._h = a, b end end
    if k == "GetHeight" then return function(self) return self._h or 20 end end
    if k == "GetWidth" or k == "GetStringWidth" then return function(self) return self._w or 40 end end
    if k:match("^Get") and (k:match("Scroll") or k:match("Scale") or k:match("Left") or k:match("Top")) then return function() return 0 end end
    if k:match("^Create") then return function(self, n2) return Widget(k:sub(7), n2) end end
    if k == "SetFontString" then return function() end end
    return function() end
  end })
  if name then assert(_G[name] == nil, "two widgets named " .. name); _G[name] = w end
  return w
end
CreateFrame = function(kind, name, parent) local w = Widget(kind, name); w._parent = parent; return w end
UIParent = Widget("Frame"); GameTooltip = Widget("GameTooltip")
GetCursorPosition = function() return 0, 0 end
C_AddOns = { LoadAddOn = function(name) LOADED = name; for _, file in ipairs({ "quest", "item", "creature", "object", "zone", "spell" }) do dofile(name .. "/" .. file .. ".lua") end end }
StaticPopupDialogs = {}
-- the world map: a zone map (1436 Westfall, parent 1415) and a continent (1415, Westfall at 0.4, 0.7)
Enum = { UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3 } }
WorldMapFrame = CreateFrame("Frame", "WorldMapFrame"); WorldMapFrame:Hide()
WorldMapFrame.ScrollContainer = CreateFrame("Frame", nil, WorldMapFrame)
WorldMapFrame.ScrollContainer.IsMouseOver = function() return true end
WorldMapFrame.SetMapID = function(self, m) self.mapID = m end
WorldMapFrame.GetMapID = function(self) return self.mapID end
WorldMapFrame.GetNormalizedCursorPosition = function() return MAPCURSOR[1], MAPCURSOR[2] end
local canvas = CreateFrame("Frame"); WorldMapFrame.GetCanvas = function() return canvas end
MAPCURSOR = { .5, .5 }
ShowUIPanel = function(fr) fr:Show() end; HideUIPanel = function(fr) fr:Hide() end
local popup
StaticPopup_Show = function(which) popup = StaticPopupDialogs[which] end

for _, file in ipairs({ "Libs/LibStub.lua", "Libs/LibDeflate.lua", "Libs/LibSerialize.lua", "Game.lua", "Core.lua", "Guide.lua", "Library.lua", "Share.lua", "Draft.lua", "Tags.lua", "Runner.lua",
  "Scenes.lua", "Games/Forever/Maps.lua", "Tracker.lua", "Native.lua", "Auto.lua", "Category.lua", "Picker.lua", "Report.lua", "Minimap.lua", "MapPick.lua", "Builder.lua", "Games/Forever/Guides/Chicken.lua" }) do dofile("OpenGuide/" .. file) end
local GF = OpenGuide
GF.Arrow = { On = function() return false end }; GF.Highlight = { On = function() return false end }
local B, D, G = GF.Builder, GF.Draft, GF.Guide
local slash = SlashCmdList["OPENGUIDE"]
local function build(cmd) slash("build " .. cmd) end
local function draft() return OpenGuideDB.builder.draft end
local function sel() local s = OpenGuideDB.builder; return s.draft.rows[s.sel], s.sel end
local function typed(name, text) local e = _G["OpenGuideBuilder" .. name]; e:SetText(text) end
local function click(name) _G["OpenGuideBuilder" .. name]:Click() end

local fails, n = 0, 0
local function check(cond, msg) n = n + 1; if not cond then fails = fails + 1; print("FAIL: " .. msg) end end
local function noErrors(where)
  local e = OpenGuideDB and OpenGuideDB.errors
  check(not e or #e == 0, where .. ": no Lua error" .. ((e and e[1]) and (": " .. e[1]) or ""))
  if e then OpenGuideDB.errors = nil end
end

-- open, header fields
build("new! Westfall test")
check(_G.OpenGuideBuilder and _G.OpenGuideBuilder:IsShown(), "the window opens")
check(draft().title == "Westfall test" and draft().author == "Tester" and #draft().rows == 0, "new draft")
build("about Buy the feed and befriend a chicken."); build("tags pet, alliance"); build("faction alliance"); build("level 5")
check(draft().desc == "Buy the feed and befriend a chicken." and draft().tags[2] == "alliance" and draft().faction == "Alliance" and draft().minLevel == 5, "header by command")
typed("Title", "Chicken run"); check(draft().title == "Chicken run", "typing in the title box changes the draft")
click("Faction"); check(draft().faction == "Horde", "faction button cycles"); click("Faction"); click("Faction"); check(draft().faction == "Alliance", "... and comes round")
noErrors("header")

-- capture
build("section Buy the feed")
UNITS.target = { id = 233, name = "Farmer Saldean" }
click("Target")
local row = sel()
check(row.goals[1].type == "talk" and row.npc.id == 233 and row.at.map == 1436 and row.at.x == 55.9 and row.at.y == 31.1, "Target on a friendly NPC = talk step with the spot")
UNITS.npc = UNITS.target
build("item 11109 buy 2")
row = sel(); check(row.goals[1].type == "buy" and row.goals[1].count == 2 and row.npc.id == 233 and row.text == "Buy 2 {i:Special Chicken Feed} from {n:Farmer Saldean}", "Item buy step: " .. tostring(row.text))
UNITS.npc = nil
UNITS.target = { id = 620, name = "Chicken", hostile = true }
click("Target")
row = sel(); check(row.goals[1].type == "kill" and row.mob.id == 620 and row.text == "Kill {n:Chicken}", "Target on a mob = kill step")
build("type friendly"); row = sel(); check(row.goals[1].type == "friendly" and row.goals[1].npc == 620 and row.goals[1].count == nil, "type change keeps the npc")
build("text Type /chicken at a {n:Chicken} until it is friendly"); check(sel().text:find("until it is friendly") and sel().auto == nil, "text by command")
build("macro /targetexact Chicken\\n/chicken"); build("btn Befriend"); check(sel().macro == "/targetexact Chicken\n/chicken" and sel().btn == "Befriend", "macro + label")
build("emote cheer"); row = sel(); check(row.goals[1].emote == "CHEER" and row.goals[1].npc == 620 and row.macro == "/targetexact Chicken\n/cheer", "Emote step at the target")
build("quest 3861 accept"); row = sel(); check(row.goals[1].id == 3861 and row.text == "Accept {q:CLUCK!}", "quest by id: " .. tostring(row.text))
build("quest 783"); row = sel(); check(row.goals[1].state == "turnin" and row.text == "Turn in {q:A Threat Within}", "a quest that is ready defaults to turn in")
build("quest 7"); row = sel(); check(row.goals[1].type == "objective" and row.goals[1].quest == 7, "a quest in progress defaults to its objectives")
build("quest 7 objective 1"); row = sel(); check(row.goals[1].index == 1 and row.text == "{q:Kobold Camp Cleanup}: Kobold Vermin slain", "one objective: " .. tostring(row.text))
click("Here"); row = sel(); check(row.goals[1].type == "arrive" and row.text == "Go to {n:Saldean's Farm}", "Here step")
build("note Wait for the egg"); check(sel().goals[1].type == "manual" and sel().text == "Wait for the egg", "Note step")
noErrors("capture")
check(#draft().rows == 11, "eleven rows so far: " .. #draft().rows)

-- the capture lists
click("Quest"); check(_G.OpenGuideBuilderMenu:IsShown(), "the quest list opens")
build("pick 2"); check(_G.OpenGuideBuilderMenu:IsShown(), "... then what to do with the quest")
build("pick 1"); row = sel(); check(row.goals[1].type == "quest" and row.goals[1].id == 7 and row.goals[1].state == "accept" and not _G.OpenGuideBuilderMenu:IsShown(), "picked: accept Kobold Camp Cleanup")
click("Item"); build("pick 2"); build("pick 4"); row = sel(); check(row.goals[1].type == "use" and row.goals[1].item == 11109, "item list: use the feed (" .. tostring(row.text) .. ")")
click("Emote"); _G.OpenGuideBuilderMenuRow5:Click(); row = sel(); check(row.goals[1].type == "emote" and row.goals[1].emote == "WAVE", "emote list by a click on its row: " .. tostring(row.goals[1].emote))
click("Type"); build("pick 1"); check(sel().goals[1].type == "manual", "type list")
click("Icon"); build("pick 4"); check(sel().icon == "buy", "icon list: " .. tostring(sel().icon)); click("Icon"); build("pick 1"); check(sel().icon == nil, "icon auto")
noErrors("lists")

-- list edits
local _, at = sel()
build("up"); local _, at2 = sel(); check(at2 == at - 1, "Up")
build("down"); build("copy"); check(#draft().rows == 15 and select(2, sel()) == at + 1, "Copy")
click("Delete"); check(#draft().rows == 14 and sel() == nil and not _G.OpenGuideBuilderForm:IsShown(), "the form's Delete removes the step and closes the form")
build("row 14"); click("Delete"); build("row 13"); click("Delete"); check(#draft().rows == 12, "Delete x3")
build("row 2"); check(select(2, sel()) == 2 and _G.OpenGuideBuilderForm:IsShown(), "opening a step shows the form")
click("Done"); check(sel() == nil and not _G.OpenGuideBuilderForm:IsShown(), "Done closes it")
_G.OpenGuideBuilderRow5:Click(); check(select(2, sel()) == 6, "a click on the fifth row of the list opens the fifth step (row 6: row 1 is the section)")
build("step 1"); check(select(2, sel()) == 2 and sel().kind == "step", "open by step number")
build("rename Get the feed"); check(draft().rows[1].name == "Get the feed" and sel() == nil, "rename the section by command")
typed("TabName", "Feed first"); check(draft().rows[1].name == "Feed first", "the tab's name box"); build("rename Get the feed")
noErrors("list edits")

-- the editor's boxes
build("step 2")
typed("Text", "Buy {i:Special Chicken Feed}"); typed("NoteBox", "It is cheap"); check(sel().text == "Buy {i:Special Chicken Feed}" and sel().note == "It is cheap", "text + note boxes")
typed("Field1", "11109"); typed("Field2", "3"); check(sel().goals[1].id == 11109 and sel().goals[1].count == 3, "the goal's field boxes")
typed("TnpcAct", "Buy {i:Special Chicken Feed}"); check(sel().npc.act == "Buy {i:Special Chicken Feed}", "marker text of the NPC")
typed("TitemId", "11109"); typed("TitemName", "Special Chicken Feed"); check(sel().item.id == 11109 and sel().item.name == "Special Chicken Feed", "item target boxes")
click("AtClear"); check(sel().at == nil, "no spot"); click("AtHere"); check(sel().at and sel().at.x == 55.9, "spot = here"); typed("Radius", "4"); check(sel().at.r == 4, "size of the spot")
-- the spot picked on the world map
click("SpotHere"); check(WorldMapFrame:IsShown() and WorldMapFrame.mapID == 1436 and GF.MapPick.Active(), "Spot opens the world map on the step's map")
local catch = _G.OpenGuideMapPick
catch:GetScript("OnUpdate")(catch, 1)
check(_G.OpenGuideMapPickBar.text:GetText():find("Westfall 50.0, 50.0", 1, true), "the bar shows the map and the spot under the cursor")
catch:GetScript("OnMouseUp")(catch, "RightButton"); check(WorldMapFrame.mapID == 1415, "right click = one map up")
MAPCURSOR = { .3, .8 }; catch:GetScript("OnMouseUp")(catch, "LeftButton")
check(WorldMapFrame.mapID == 1436 and GF.MapPick.Active() and sel().at.x == 55.9, "a click on a continent opens the zone under it, picks nothing")
MAPCURSOR = { .4213, .6655 }; catch:GetScript("OnMouseUp")(catch, "LeftButton")
check(sel().at.map == 1436 and sel().at.x == 42.1 and sel().at.y == 66.6 and sel().at.r == 4, "a click on the zone = the spot (keeps its size)")
check(not WorldMapFrame:IsShown() and not GF.MapPick.Active() and _G.OpenGuideBuilder:IsShown(), "the map closes, the builder stays open")
local spotTxt = _G.OpenGuideBuilderSpotHere:GetText() or ""
check(spotTxt:find("Westfall 42.1, 66.6", 1, true), "the Spot button shows the spot picked: " .. spotTxt)
build("map"); local mpin = _G.OpenGuideMapPickPin
check(mpin and mpin:IsShown() and mpin.text:GetText() == "42.1, 66.6", "the map pin shows the spot and its numbers"); GF.MapPick.Cancel()
build("map"); WorldMapFrame:Hide(); check(not GF.MapPick.Active() and sel().at.x == 42.1, "closing the map = nothing picked")
build("map"); build("mapclick 20 30"); check(sel().at.x == 20 and sel().at.y == 30, "/og build mapclick")
click("AtMap"); _G.OpenGuideMapPickCancel:Click(); check(not WorldMapFrame:IsShown() and sel().at.x == 20, "Map in More, Cancel")
click("AtHere"); MAPCURSOR = { .5, .5 }
noErrors("map pick")
click("GoalAdd"); build("pick 3"); check(#sel().goals == 2 and sel().goals[2].type == "kill", "second goal from the list: " .. tostring(sel().goals[2] and sel().goals[2].type))
typed("Field1", "6"); typed("GoalName", "Kobold"); check(sel().goals[2].npc == 6 and sel().goals[2].name == "Kobold" and sel().goals[1].id == 11109, "the second goal's boxes write to the second goal")
click("Goal1"); typed("Field2", "4"); check(sel().goals[1].count == 4 and sel().goals[2].count == nil, "goal tab 1")
click("Goal2"); click("GoalDelete"); check(#sel().goals == 1 and sel().goals[1].type == "buy", "remove a goal")
build("step 4"); check(sel().goals[1].type == "emote", "step 4 is the emote")
build("step 5"); click("State"); check(sel().goals[1].state == "complete", "quest state button: " .. tostring(sel().goals[1].state)); click("State"); click("State"); check(sel().goals[1].state == "accept", "... comes round")
UNITS.target = { id = 620, name = "Chicken" }; click("FromTarget"); check(sel().npc.id == 620 and sel().npc.name == "Chicken", "From target fills the NPC")
noErrors("editor")

-- a box the player is typing in: a click on a button does not take the focus away in the game, so the builder ends the typing
-- itself when the boxes come to show something else (the old text must never be written into the new row)
do
  local box = _G.OpenGuideBuilderText
  build("step 1"); local first = sel()
  box:SetFocus(); box:SetText("Talk to {n:Farmer Saldean} first")
  check(first.text == "Talk to {n:Farmer Saldean} first" and box:HasFocus(), "typing keeps the focus")
  build("note")
  local added = sel()
  check(added ~= first and not box:HasFocus() and box:GetText() == "New step", "a new step takes over the text box: " .. tostring(box:GetText()))
  box:SetFocus(); box:SetText("Second"); check(added.text == "Second" and first.text == "Talk to {n:Farmer Saldean} first", "typing now writes to the new step only")
  local field = _G.OpenGuideBuilderField1
  build("more on"); build("type kill"); field:SetFocus(); field:SetText("6"); check(added.goals[1].npc == 6 and field:HasFocus(), "typing in a goal box keeps the focus")
  build("type item"); check(not field:HasFocus() and field:GetText() == "" and added.goals[1].id == nil, "a new goal type refills its boxes")
  build("more off")
  local title = _G.OpenGuideBuilderTitle
  title:SetFocus()
  -- a step recorded while the player types elsewhere does not steal his row
  build("record on"); box:SetFocus(); local _, mine = sel()
  GF.Run.watchers[1]("OG_TAXI", 9, "Sentinel Hill")
  check(select(2, sel()) == mine and box:HasFocus() and draft().rows[#draft().rows].goals[1].type == "flight", "a recorded step is added without moving the row being typed in")
  build("record off"); box:ClearFocus()
  table.remove(draft().rows); build("row " .. mine); click("Delete")
  noErrors("focus")
end

-- validation: the bad step is named and selected
build("step 3"); typed("Macro", "/run print(1)")
check(not B.Save() and select(2, sel()) and OpenGuideDB.builder.bad and OpenGuideDB.builder.msg:find("step 3: macro not allowed"), "Save refuses an unsafe macro: " .. tostring(OpenGuideDB.builder.msg))
check(not GF.Library.Saved(draft().id), "nothing was saved")
check(not B.Export() and not B.Test(), "Export and Test refuse it too")
typed("Macro", "/targetexact Chicken\n/chicken")
build("step 1"); typed("Text", ""); click("Save"); check(OpenGuideDB.builder.msg:find("step 1: text missing") and select(2, sel()) == 2, "an empty text is named: " .. tostring(OpenGuideDB.builder.msg))
typed("Text", "Talk to {n:Farmer Saldean}")
noErrors("validation")

-- save, export, edit again
click("Save")
local id = draft().id
check(id:match("^chicken%-run%-%w%w%w%w$"), "the id comes from the title at the first save: " .. id)
local saved = GF.Library.Get(id)
check(saved and G.Validate(saved) and saved.title == "Chicken run" and GF.Library.Mine(id) and not OpenGuideDB.builder.dirty, "saved as the player's own guide")
check(saved.steps[1].section == "Get the feed" and saved.faction == "Alliance" and saved.tags[1] == "pet", "the saved guide has the section and the header")
local list, found = GF.Library.List(), false
for _, e in ipairs(list) do if e.guide.id == id then found = e.mine and e.imported end end
check(found, "it is in the picker's list, marked as yours")
click("Export")
local code = _G.OpenGuideCodeBox and _G.OpenGuideCodeBox.edit:GetText()
local back = code and GF.Share.Decode(code)
check(back and back.id == id and #back.steps == #saved.steps, "Export shows a code that decodes to the guide")
build("title Chicken run 2"); click("Save"); check(draft().id == id and GF.Library.Get(id).title == "Chicken run 2", "saving again keeps the id")
noErrors("save / export")

-- a new draft does not silently drop unsaved work
build("note One more"); check(OpenGuideDB.builder.dirty, "dirty after an edit")
popup = nil; click("New"); check(popup and draft().id == id, "New asks before dropping unsaved changes")
popup.OnAccept(); check(draft().id ~= id and #draft().rows == 0, "... and makes the new draft once confirmed")
B.Edit(id); check(draft().id == id and #draft().rows == #saved.steps + 1 and draft().rows[1].kind == "section", "Edit opens the saved guide (without the unsaved step)")
B.Edit("westfall-chicken-pet", true)
check(draft().id ~= "westfall-chicken-pet" and draft().title == "Westfall Chicken pet (copy)" and draft().author == "Tester" and #draft().rows == 10, "a built-in guide is copied: 7 steps + 3 sections")
check(B.Save() and GF.Library.Get("westfall-chicken-pet").author == "Open Guide", "the copy saves; the built-in guide is untouched")
GF.Library.Remove(draft().id)
-- somebody else's guide is copied too; the player's own one, imported on a new computer, is not
do
  local other = { v = 1, id = "other-guide", title = "Theirs", author = "Somebody", steps = { { text = "Go" } } }
  check(GF.Library.Import(other) and not GF.Library.Own("other-guide"), "an imported guide is not the player's own")
  B.Edit("other-guide", true)
  check(draft().id ~= "other-guide" and draft().title == "Theirs (copy)" and draft().author == "Tester", "editing it makes a copy with a new id")
  check(B.Save() and GF.Library.Own(draft().id) and GF.Library.Get("other-guide").title == "Theirs" and GF.Library.Get("other-guide").author == "Somebody", "the copy is the player's; the original is untouched")
  local copy = draft().id
  build("new! x"); B.Edit(copy, true); check(draft().id == copy and draft().title == "Theirs (copy)", "the copy is edited in place from then on")
  GF.Library.Import({ v = 1, id = "own-back", title = "Own", author = "Tester", steps = { { text = "Go" } } })
  B.Edit("own-back", true); check(draft().id == "own-back", "the player's own guide imported again keeps its id")
  for _, k in ipairs({ "other-guide", "own-back", copy }) do GF.Library.Remove(k) end
end
noErrors("new / edit")

-- test run, and the player's own guide comes back
GF.Run.Start("westfall-chicken-pet", 3)
B.Edit(id, true)
check(B.Test(2) and GF.Run.Guide().id == "builder-test" and GF.Run.Index() == 2 and B.Testing(), "Test runs the draft in the tracker from step 2")
check(GF.Run.Guide().title == "Test: Chicken run 2", "the tracker names it a test")
local shown = false
for _, e in ipairs(GF.Library.List()) do shown = shown or e.guide.id == "builder-test" end
check(not shown, "the test guide is not in the list")
check(B.Test(1) and GF.Run.Index() == 1, "Retest from step 1")
click("StopTest")
check(not B.Testing() and GF.Run.Guide().id == "westfall-chicken-pet" and GF.Run.Index() == 3, "after the test the player's guide is back on its step")
B.Test(1); GF.Run.Stop()
check(GF.Run.Guide() and GF.Run.Guide().id == "westfall-chicken-pet", "the tracker's own stop also ends the test and gives the guide back")
GF.Run.Stop(); check(GF.Run.Guide() == nil, "a second stop stops the player's guide")
B.Test(1); B.StopTest(); check(GF.Run.Guide() == nil and OpenGuideDB.test == nil, "no guide before the test = none after")
noErrors("test run")

-- record
build("new! Recorded")
build("record on")
check(B.Recording(), "record on")
local W = GF.Run.watchers[1]
UNITS.npc = { id = 233, name = "Farmer Saldean" }
W("MERCHANT_SHOW"); MerchantFrame = { IsShown = function() return true end }
bags[1].n = 3; W("BAG_UPDATE_DELAYED")
check(#draft().rows == 1 and draft().rows[1].goals[1].type == "buy" and draft().rows[1].goals[1].count == 2 and draft().rows[1].npc.id == 233, "buying two while recording = a buy step")
MerchantFrame = nil; GF.merchantAt = nil; UNITS.npc = nil
bags[#bags + 1] = { id = 4604, name = "Forest Mushroom Cap", n = 1 }; W("BAG_UPDATE_DELAYED"); check(#draft().rows == 1, "plain loot adds nothing")
now = now + 60
UNITS.target = { id = 620, name = "Chicken", hostile = true }
W("OG_EMOTE", "CHICKEN", 620); W("OG_EMOTE", "CHICKEN", 620)
check(#draft().rows == 2 and draft().rows[2].goals[1].emote == "CHICKEN" and draft().rows[2].mob.id == 620, "an emote at the target = one step")
UNITS.npc = { id = 620, name = "Chicken" }; W("QUEST_DETAIL"); UNITS.npc = nil
quests[#quests + 1] = { id = 3861, title = "CLUCK!", complete = false, objectives = { "Feed the chicken" } }
W("QUEST_ACCEPTED", 3861)
check(#draft().rows == 3 and draft().rows[3].text == "Accept {q:CLUCK!} from {n:Chicken}" and draft().rows[3].npc.id == 620, "accept, with the NPC whose window was open: " .. tostring(draft().rows[3] and draft().rows[3].text))
now = now + 10
bags[#bags + 1] = { id = 750, name = "Tough Wolf Meat", n = 2 }; W("BAG_UPDATE_DELAYED")
check(#draft().rows == 4 and draft().rows[4].goals[1].type == "loot" and draft().rows[4].goals[1].count == 2, "quest item loot")
quests[#quests].complete = true; W("QUEST_LOG_UPDATE"); W("QUEST_LOG_UPDATE")
check(#draft().rows == 5 and draft().rows[5].goals[1].type == "objective" and draft().rows[5].goals[1].quest == 3861, "the quest's objectives done = one objective step")
now = now + 60; table.remove(quests); W("QUEST_TURNED_IN", 3861)
check(#draft().rows == 6 and draft().rows[6].text == "Turn in {q:CLUCK!}", "turn-in: " .. tostring(draft().rows[6] and draft().rows[6].text))
W("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 8690); check(#draft().rows == 7 and draft().rows[7].goals[1].type == "use" and draft().rows[7].goals[1].item == 6948, "using the hearthstone")
W("OG_TAXI", 2, "Stormwind"); check(#draft().rows == 8 and draft().rows[8].goals[1].node == 2, "a flight")
here.map = 1429; W("ZONE_CHANGED_NEW_AREA"); check(#draft().rows == 9 and draft().rows[9].goals[1].map == 1429 and draft().rows[9].text == "Go to {n:Elwynn Forest}", "a new zone")
UNITS.npc = { id = 295, name = "Innkeeper Farley" }; W("GOSSIP_SHOW"); UNITS.npc = nil; now = now + 3
W("HEARTHSTONE_BOUND"); check(#draft().rows == 10 and draft().rows[10].text == "Set your hearthstone at {n:Innkeeper Farley}", "hearth set at the innkeeper whose window just closed")
W("UNIT_HEALTH", "target"); W("PLAYER_TARGET_CHANGED"); check(#draft().rows == 10, "targets and health are not steps")
B.Test(1); W("OG_TAXI", 3, "Ironforge"); check(#draft().rows == 10, "nothing is recorded during a test run"); B.StopTest()
build("record off"); W("OG_TAXI", 4, "Menethil"); W("QUEST_ACCEPTED", 7); check(#draft().rows == 10 and not B.Recording(), "record off: nothing more")
check(B.Save() and #GF.Library.Get(draft().id).steps == 10, "the recording saves as a guide")
GF.Library.Remove(draft().id)
noErrors("record")

-- the new layout: sections are tabs, a step is written in place with tags
do
  local T = GF.Tags
  local form, text, menu = _G.OpenGuideBuilderForm, _G.OpenGuideBuilderText, nil
  local function state() return OpenGuideDB.builder end
  local function show() local t = {}; for i, r in ipairs(draft().rows) do t[i] = r.kind == "section" and ("#" .. r.name) or (r.text ~= "" and r.text or "-") end; return table.concat(t, " | ") end
  local function key(k) text:GetScript("OnKeyDown")(text, k) end
  local function type_(str) text:SetFocus(); text:SetText(str); text:SetCursorPosition(#str); B.Suggest() end
  build("new! Tabs")
  check(LOADED == "OpenGuide_BuilderData" and B.HasData(), "opening the builder loads the tag database (its own load-on-demand addon)")
  check(#D.Tabs(draft()) == 1 and _G.OpenGuideBuilderTab1:IsShown() and _G.OpenGuideBuilderAddStep:IsShown(), "an empty guide: one tab, the Add step row")
  -- the placeholder row, the action icon, tags with suggestions
  click("AddStep")
  local row = sel()
  check(row and row.text == "" and form:IsShown() and text:HasFocus(), "+ Add step opens an empty step in the form, ready to type")
  click("Action"); menu = _G.OpenGuideBuilderMenu; check(menu:IsShown(), "the icon opens the list of step kinds")
  build("pick 8"); check(T.ActionOf(row) == "buy" and row.text == "Buy " and text:GetText() == "Buy " and text:HasFocus() and not menu:IsShown(), "picked Buy: the text starts with it and typing goes on")
  type_("Buy 240 !"); local items = B.Suggestions()
  check(items and #items == #T.KINDS and items[1].name == "!quest", "a ! lists the kinds of tags")
  type_("Buy 240 !it"); items = B.Suggestions(); check(items and #items == 1 and items[1].name == "!item", "!it -> !item")
  text:GetScript("OnEnterPressed")(text); check(text:GetText() == "Buy 240 !item: " and text:HasFocus() and sel() == row, "Enter takes the suggestion (and does not close the form)")
  items = B.Suggestions(); check(items and items[1].name == "Forest Mushroom Cap" and items[1].mine and items[1].hint:find("in your bags"), "with no letters yet: what is in the bags")
  type_("Buy 240 !item: turtle sc"); items = B.Suggestions()
  check(items and items[1].name == "Turtle Scale" and items[1].hint == "#8167" and items[2].name:find("^Turtle Scale "), "typing a name searches the database: " .. tostring(items and items[1].name))
  key("DOWN"); key("DOWN"); key("UP"); key("UP"); key("UP"); key("DOWN")
  text:GetScript("OnTabPressed")(text)
  check(text:GetText() == "Buy 240 !item: Turtle Scale" and row.text == "Buy 240 {i:Turtle Scale}", "Up / Down move the mark, Tab takes it: " .. text:GetText())
  check(row.goals[1].type == "buy" and row.goals[1].id == 8167 and row.goals[1].count == 240 and row.item.id == 8167 and B.Suggestions() == nil, "the tag filled the step: buy 240 of item 8167")
  UNITS.target = { id = 233, name = "Farmer Saldean" }
  type_("Buy 240 !item: Turtle Scale from !npc: "); items = B.Suggestions()
  check(items and items[1].name == "Farmer Saldean" and items[1].hint:find("your target"), "!npc: offers the target first")
  _G.OpenGuideBuilderSuggest1:Click()
  check(row.text == "Buy 240 {i:Turtle Scale} from {n:Farmer Saldean}" and row.npc.id == 233 and row.goals[1].count == 240, "a click on a suggestion takes it: " .. row.text)
  local s1 = D.CompileStep(row); check(G.ValidateStep(s1, 1) and s1.done.type == "buy" and s1.done.id == 8167 and s1.done.count == 240 and s1.npc.name == "Farmer Saldean", "the step compiles to the same v=1 format")
  type_("Buy 240 !item: Turtle Scale from !npc: Farmer Saldean and !quest: clu"); items = B.Suggestions()
  check(items and items[1].name == "CLUCK!" and items[1].hint:find("#3861"), "quests from the database, with their id")
  text:GetScript("OnEscapePressed")(text); check(B.Suggestions() == nil and text:HasFocus(), "Escape closes the list first")
  type_("Buy 240 !item: Turtle Scale from !npc: Farmer Saldean and !mob: Nobody Known")
  check(row.open == "mob" and row.text:find("!mob: Nobody Known", 1, true), "a tag that names nothing is kept as text and flagged")
  type_("Buy 240 !item: Turtle Scale from !npc: Farmer Saldean")
  check(row.open == nil, "... until it is gone")
  text:GetScript("OnEnterPressed")(text); check(sel() == nil and not form:IsShown(), "Enter with no list open closes the form")
  -- the other examples, by command
  build("add"); build("action learn"); type_("Learn !spell: guardian p"); build("accept 1")
  row = sel(); check(row.text == "Learn {i:Guardian Pants}" and row.goals[1].type == "learn" and row.goals[1].spell == 7147, "Learn !spell: Guardian Pants: " .. row.text)
  build("add"); build("action turnin"); text:SetFocus(); type_("Turn in !quest: a threat"); build("accept")
  row = sel(); check(row.text == "Turn in {q:A Threat Within}" and row.goals[1].state == "turnin" and row.goals[1].id == 783, "turn in + !quest: " .. row.text)
  build("add"); build("action go"); row = sel(); check(row.goals[1].type == "arrive" and row.at and row.at.x == 55.9 and row.text == "Go to ", "Go: the spot is where the author stands")
  type_("Go to !zone: "); items = B.Suggestions(); check(items and items[1].name == "Saldean's Farm" and items[1].hint:find("you are here"), "!zone: offers where you are")
  build("accept 1"); check(sel().text == "Go to {n:Saldean's Farm}", "zone tag")
  -- advanced: opened by its button, and a goal set by hand is no longer changed by tags
  check(not state().adv, "advanced is closed at first"); click("Advanced"); check(state().adv, "More opens it"); click("Advanced"); check(not state().adv, "... and closes it")
  build("step 1"); build("type item"); type_("Buy 5 !item: Turtle Scale"); check(sel().goals[1].type == "item" and sel().goals[1].count == 240, "a done type set by hand stays")
  build("action buy"); check(sel().goals[1].type == "buy" and sel().goals[1].count == 5, "choosing the action again applies the tags once")
  build("done")
  noErrors("tags")

  -- tabs
  click("AddSection"); check(#D.Tabs(draft()) == 2 and state().tab == 2 and _G.OpenGuideBuilderTabName:IsShown(), "+ adds a section and asks for its name")
  typed("TabName", "Second"); check(D.Tabs(draft())[2].name == "Second", "name it")
  build("section Third"); check(#D.Tabs(draft()) == 3 and state().tab == 3 and show():find("#Third$"), "section by command")
  build("note in third"); build("done"); build("add"); build("text also third"); build("done")
  check(#D.Tabs(draft())[3].steps == 2 and _G.OpenGuideBuilderRow2:IsShown() and not _G.OpenGuideBuilderRow3:IsShown(), "the tab shows its own steps only")
  _G.OpenGuideBuilderTab1:Click(); check(state().tab == 1 and _G.OpenGuideBuilderRow4:IsShown(), "a click on a tab shows that section")
  build("tab 1"); build("rename First"); check(draft().rows[1].kind == "section" and draft().rows[1].name == "First", "naming the first tab makes it a section")
  -- drag and the row menu
  local before = show()
  build("move 1 5"); check(show() == "#First | Learn {i:Guardian Pants} | Turn in {q:A Threat Within} | Go to {n:Saldean's Farm} | Buy 5 {i:Turtle Scale} | #Second | #Third | in third | also third", "drag step 1 under the last: " .. show())
  build("move 4 1"); check(show() == before, "drag it back")
  B.RowMenu(3); check(menu:IsShown() and #menu.items == 8, "right click on a step: " .. #menu.items .. " items")
  build("pick 2"); check(#D.Tabs(draft())[1].steps == 5 and select(2, sel()) == 4, "Duplicate"); click("Delete")
  B.RowMenu(3); build("pick 5"); check(#D.Tabs(draft())[1].steps == 3 and #D.Tabs(draft())[2].steps == 1 and D.Tabs(draft())[2].name == "Second", "Move to: Second")
  B.RowMenu(2); check(#menu.items == 7 and menu.items[3].text == "Move down", "the first step of a section cannot move up (it would leave the section)")
  build("pick 7"); check(#D.Tabs(draft())[1].steps == 2, "Delete from the menu")
  build("tab 1"); build("step 1"); build("tosection 3"); check(#D.Tabs(draft())[1].steps == 1 and #D.Tabs(draft())[3].steps == 3 and sel() == nil, "move the open step to a section")
  -- delete a section: asks when it has steps
  build("tab 3"); _G.OpenGuideBuilderTab3X:Click()
  check(menu:IsShown() and #menu.items == 4 and menu.items[1].text == "Move its 3 steps to: First" and menu.items[3].text:find("Delete its 3 steps too") and #D.Tabs(draft()) == 3, "x on a tab with steps asks: move them or delete them")
  build("pick 4"); check(#D.Tabs(draft()) == 3, "Cancel keeps it")
  _G.OpenGuideBuilderTab3X:Click(); build("pick 2")
  check(#D.Tabs(draft()) == 2 and #D.Tabs(draft())[2].steps == 4 and state().tab == 2, "its steps moved to Second, the section is gone")
  build("delsection 2 delete"); check(#D.Tabs(draft()) == 1 and #D.Tabs(draft())[1].steps == 1, "delete a section with its steps (by command)")
  build("section Empty"); _G.OpenGuideBuilderTab2X:Click(); check(#D.Tabs(draft()) == 1 and not menu:IsShown(), "an empty section goes without a question")
  -- many sections: the tab row keeps the current one in view
  for k = 1, 14 do build("section Chapter " .. k) end
  local seen = false
  for k = 1, 16 do local b = _G["OpenGuideBuilderTab" .. k]; if b and b:IsShown() and b.tab == 15 then seen = true end end
  check(seen and state().tab == 15 and _G.OpenGuideBuilderTabPrev:IsShown(), "15 sections: the row scrolls, the current tab is on it")
  build("tab 1"); seen = false
  for k = 1, 16 do local b = _G["OpenGuideBuilderTab" .. k]; if b and b:IsShown() and b.tab == 1 then seen = true end end
  check(seen, "... and back to the first")
  -- a tag that was typed but not picked does not get saved as plain text
  build("tab 1"); build("add"); type_("Ask !npc: somebody")
  check(not B.Save() and state().msg:find("pick a suggestion for !npc") and sel() and sel().open == "npc", "Save refuses a tag that names nothing: " .. tostring(state().msg))
  check(not B.Export() and not B.Test(), "... Export and Test too")
  type_("Ask somebody"); check(sel().open == nil, "the tag removed"); click("Delete")
  -- a saved guide opened again: its tags still fill the step in (the count follows the number)
  build("new! Refill"); build("add"); build("action buy"); type_("Buy 240 !item: turtle scale"); build("accept 1"); build("done")
  build("add"); build("action learn"); type_("Learn !spell: guardian pants"); build("accept 1"); build("done")
  build("add"); build("action kill"); type_("Kill !mob: chicken"); build("accept 1"); build("done")
  check(B.Save(), "saved: " .. tostring(state().msg))
  local id2 = draft().id
  build("new! Other"); B.Edit(id2, true)
  check(draft().id == id2 and draft().rows[1].fill == nil and draft().rows[1].refs == nil, "opened again from the saved guide (nothing of the builder is in the format)")
  build("step 1"); check(text:GetText() == "Buy 240 !item: Turtle Scale" and sel().fill == true, "its text shows the tag again: " .. text:GetText())
  type_("Buy 5 !item: Turtle Scale"); check(sel().goals[1].count == 5 and sel().goals[1].id == 8167, "changing the number changes the count")
  build("step 2"); check(text:GetText() == "Learn !spell: Guardian Pants" and sel().fill == true, "a spell tag comes back too: " .. text:GetText())
  build("step 3"); check(text:GetText() == "Kill !mob: Chicken" and sel().fill == true, "a mob tag: " .. text:GetText())
  build("done"); B.Edit("westfall-chicken-pet", true); build("step 1")
  check(sel().fill == true and text:GetText() == "Buy !item: Special Chicken Feed from !npc: Farmer Saldean at Saldean's Farm", "a built-in step whose tags agree with it: " .. text:GetText())
  type_("Buy 3 !item: Special Chicken Feed"); check(sel().goals[1].type == "item" and sel().goals[1].count == 3 and sel().npc.id == 233, "... keeps its kind (have the item), the count follows")
  build("step 2"); type_("Target a !mob: Chicken and wave"); check(sel().goals[1].type == "friendly" and sel().goals[1].npc == 620 and sel().macro == "/targetexact Chicken\n/chicken", "the befriend step keeps its goal and its macro when its text is rewritten")
  build("step 4"); check(sel().goals[1].type == "emote" and sel().fill == false, "a step its tags cannot rebuild (the emote's NPC is not tagged in the text) is left alone: " .. tostring(text:GetText()))
  GF.Library.Remove(id2); build("new! Tabs2"); build("add"); build("text one"); build("done")
  -- Up / Down in a long text: the caret stays in the tag
  build("add"); type_(string.rep("word ", 20) .. "!item: tur")
  local at = text:GetCursorPosition()
  key("UP"); text:SetCursorPosition(10); text:GetScript("OnCursorChanged")(text, 0, 0, 1, 12)
  check(text:GetCursorPosition() == at and B.Suggestions() ~= nil, "Up with the list open does not move the caret out of the tag")
  key("DOWN"); build("accept"); check(sel().text:find("word {i:Tur", 1, true) and not sel().text:find("!item", 1, true), "... and the pick still lands in the tag: " .. sel().text)
  click("Delete")
  -- the guide's fields at the bottom
  typed("Author", "Mark"); typed("Desc", "About it"); check(draft().author == "Mark" and draft().desc == "About it", "author and description boxes")
  typed("Video", "https://youtu.be/dQw4w9WgXcQ?si=x"); check(draft().video == "https://www.youtube.com/watch?v=dQw4w9WgXcQ", "the video box cleans the link")
  typed("Video", "https://example.com/"); check(not D.Check(draft()) and not B.Export(), "another link stops the export")
  typed("Video", ""); check(draft().video == nil and D.Check(draft()), "no video again")
  typed("Video", "https://www.facebook.com/reel/1234567890123456"); check(B.Save(), "saved with a video: " .. tostring(state().msg))
  do
    local id = draft().id
    check(GF.Library.Get(id).video == draft().video and GF.Picker.ShowVideo(id) == draft().video, "the guide list has its link")
    GF.Picker.Show(); GF.Picker.Refresh(); GF.Library.Get(id).video = nil; GF.Picker.Refresh()
    check(GF.Picker.ShowVideo(id) == nil, "a guide without a video shows none")
    GF.Library.Remove(id)
  end
  local ok, g = D.Check(draft()); check(ok and g.v == 1 and GF.Share.Decode(GF.Share.Encode(g)), "the guide made this way is a valid v=1 guide with a share code")
  noErrors("tabs")
end

-- unknown commands and empty states do not break
build("nonsense"); build("help"); build("up"); build("delete"); build("goal 9"); build("field bogus 1"); build("type bogus"); build("pick 3"); build("quest abc"); build("item"); build("emote")
build("tab 9"); build("rename x"); build("delsection 7"); build("move 9 9"); build("tosection 4"); build("action nonsense"); build("accept 3"); build("more"); build("done"); build("add"); build("done")
build("new! "); build("delete"); build("up"); build("copy"); build("text x"); build("type kill"); build("spot"); build("test"); build("save"); build("export"); build("close"); build("")
noErrors("odd commands")

-- light and dark: every colour is in both themes, text reads on its ground in both, and the choice is kept
do
  local S = GF.Tracker.Style
  local L, D = S.THEMES.light, S.THEMES.dark
  for k in pairs(L) do check(D[k] ~= nil, "dark has " .. k) end
  for k in pairs(D) do check(L[k] ~= nil, "light has " .. k) end
  local function lum(c)
    local function f(v) return v <= .03928 and v / 12.92 or ((v + .055) / 1.055) ^ 2.4 end
    return .2126 * f(c[1]) + .7152 * f(c[2]) + .0722 * f(c[3])
  end
  local function contrast(a, b) local x, y = lum(a), lum(b); return (math.max(x, y) + .05) / (math.min(x, y) + .05) end
  for name, t in pairs(S.THEMES) do
    for _, ink in ipairs({ "INK", "SOFT", "FAINT", "QUEST", "LEAF", "RED", "WARN", "META" }) do
      for _, ground in ipairs({ "panel", "card", "current", "done" }) do
        local c = contrast(t[ink], t[ground].bg)
        check(c >= 4.5, ("%s: %s on %s is %.1f"):format(name, ink, ground, c))
      end
    end
    check(contrast(t.INK, t.field.bg) >= 7 and contrast(t.INK, t.STONE) >= 7, name .. ": typing and step numbers")
    check(contrast(S.CREAM, t.button.bg) >= 4.5 and contrast(S.CREAM, t.bar.bg) >= 4.5, name .. ": buttons and the open tab")
  end
  local ink = S.INK
  SlashCmdList["OPENGUIDE"]("dark")
  check(OpenGuideDB.ui.theme == "dark" and not S.light and S.INK == ink and S.INK[1] == D.INK[1], "/og dark changes the colours in place and is kept")
  -- the game's look: another tracker in the same place; the windows stay as they are
  local slash = SlashCmdList["OPENGUIDE"]
  GF.Picker.Show(); GF.Builder.Show(); GF.Run.Forget("westfall-chicken-pet"); GF.Run.Start("westfall-chicken-pet"); GF.Tracker.Refresh()
  check(OpenGuideTracker:IsShown() and OpenGuideNative == nil, "one tracker at a time")
  local band = S.COLORS.card.bg[1]
  slash("wow")
  check(OpenGuideDB.ui.native and OpenGuideNative:IsShown() and not OpenGuideTracker:IsShown(), "/og wow: the tracker in the game's look")
  check(OpenGuideDB.ui.theme == "dark" and S.COLORS.card.bg[1] == band, "... the windows keep theirs")
  check(OpenGuideNative.title:GetText() == "Westfall Chicken pet" and OpenGuideNative.prog.label:GetText() == "0 / 7 steps", "... guide and progress")
  local r = OpenGuideNativeRow1
  check(r.text:GetText():find("Special Chicken Feed", 1, true) and not r.text:GetText():find("|c", 1, true) and r.text:GetText():find("|Hog:", 1, true), "a step: links, no colours of ours")
  check(r.lines[1].text:GetText():find("^0/1 ") and r.lines[1].dash:IsShown(), "an objective as the game writes it: " .. tostring(r.lines[1].text:GetText()))
  check(r.lines[2].text:GetText():find("Westfall 55.9, 31.1", 1, true) and r.go:IsShown(), "the place, the Next button")
  local at = GF.Run.Index(); r.go:Click(); check(GF.Run.Index() == at + 1, "Next goes on")
  r._scripts.OnClick(r, "RightButton"); check(OpenGuideRowMenuNative:IsShown(), "the menu of a step")
  GF.Run.Goto(at)
  OpenGuideNativeMin:Click(); check(OpenGuideDB.ui.trackerMin and not (OpenGuideNativeRow2 and OpenGuideNativeRow2:IsShown()), "only the current step"); OpenGuideNativeMin:Click()
  OpenGuideNativeSection:Click(); check(OpenGuideSectionMenu:IsShown(), "the list of sections")
  OpenGuideNativeSectionNext:Click(); GF.Run.Goto(at)
  slash("compact"); check(S.Compact() and OpenGuideNative:IsShown(), "compact in the game's look")
  OpenGuidePickerNative:Click(); check(OpenGuideTracker:IsShown() and not OpenGuideNative:IsShown() and OpenGuideDB.ui.native == nil and OpenGuideTracker:GetWidth() == 290, "back to ours, still compact")
  check(not OpenGuideTrackerArrowToggle:IsShown() and OpenGuideTrackerMin:IsShown(), "... with fewer buttons")
  OpenGuidePickerCompact:Click(); check(not S.Compact() and OpenGuideDB.ui.compact == nil and OpenGuideTracker:GetWidth() == 372, "and back")
  S.ToggleTheme()
  GF.Run.Stop()
  check(OpenGuideDB.ui.theme == nil and S.light and S.INK[1] == L.INK[1] and S.Hex.LEAF == "|cff175824", "the button goes back to light")
  noErrors("themes")
end

-- parts: small guides inside a guide, done in any order
do
  local G, R, D, B, L = GF.Guide, GF.Run, GF.Draft, GF.Builder, GF.Library
  local function M(text, part, section) return { text = text, part = part, section = section } end
  local g = { v = 1, id = "top-pets", title = "Top pets", steps = { M("a1", "Cat"), M("a2"), M("b1", "Bear", "Find it"), M("b2"), M("b3", nil, "Tame it"), M("c1", "Owl") } }
  check(G.Validate(g), "a guide with parts is valid")
  local function bad(change, why) local c = D.Copy(g); change(c); local ok, err = G.Validate(c); check(not ok and err:find(why, 1, true), why .. ": " .. tostring(err)) end
  bad(function(c) c.steps[1].part = nil end, "step 1 needs a part")
  bad(function(c) c.steps[6].part = "Cat" end, "same name")
  bad(function(c) c.steps[1].part = "a|b" end, "bad part name")
  bad(function(c) c.steps[1].part = "" end, "bad part name")
  local other = D.Copy(g); other.game = "forever"; check(G.Validate(other), "a guide for this version of the game")
  bad(function(c) c.game = "era" end, "for Classic Era, you play WoW Forever")
  bad(function(c) c.game = "xyz" end, "does not know"); bad(function(c) c.game = 5 end, "does not know"); bad(function(c) c.game = {} end, "does not know")
  local list = G.Parts(g)
  check(#list == 3 and list[2].name == "Bear" and list[2].from == 3 and list[2].to == 5, "three parts")
  check(#G.Parts({ steps = { M("x") } }) == 0, "no parts in an ordinary guide")
  check(#G.Sections(g) == 4, "a part starts a section")
  local code = GF.Share.Encode(g); local back = GF.Share.Decode(code)
  check(back and back.steps[3].part == "Bear" and back.steps[3].section == "Find it", "a share code keeps the parts")

  R.Stop(); L.Import(D.Copy(g))
  R.Start("top-pets")
  check(R.Guide().title == "Cat" and #R.Guide().steps == 2 and R.Guide().whole.title == "Top pets" and R.Index() == 1, "it starts in the first part, steps from 1")
  R.Next()
  check(R.Step().text == "a2" and R.Index() == 2, "step 2 of the cat")
  R.GoPart(2)
  check(R.Guide().title == "Bear" and R.Index() == 1 and R.Step().text == "b1", "the bear starts at its own step 1")
  R.Next(); R.Next()
  check(R.Step().text == "b3" and R.Index() == 3, "step 3 of the bear")
  R.GoPart(1)
  check(R.Step().text == "a2", "back to the cat: its place is kept")
  local pl = R.PartList()
  check(pl[1].done == 1 and pl[1].current and pl[2].done == 2 and pl[2].total == 3 and pl[3].done == 0, "how far each part is")
  R.Next()
  check(R.Index() == 3 and R.Step() == nil and R.PartList()[1].done == 2, "a finished part does not run into the next one")
  R.GoPart(9); R.GoPart(0)
  check(R.Guide().title == "Cat", "no such part: nothing happens")
  -- a new version with the parts in another order: every place stays with its part
  local n2 = D.Copy(g); n2.steps = { M("c1", "Owl"), M("b1", "Bear", "Find it"), M("b2"), M("b3", nil, "Tame it"), M("a1", "Cat"), M("a2") }
  L.Import(n2)
  check(R.Guide().title == "Cat" and R.PartList()[3].done == 2 and R.PartList()[2].done == 2, "a new version keeps the places")
  L.Import(D.Copy(g))
  R.Start("top-pets", 4)
  check(R.Guide().title == "Bear" and R.Step().text == "b2", "start from a step of the whole guide")
  -- kills counted in one part are not those of another
  local k = { v = 1, id = "kill-parts", title = "K", steps = { { text = "x", part = "P1", done = { type = "kill", npc = 5, count = 3 } }, { text = "y", part = "P2", done = { type = "kill", npc = 5, count = 3 } } } }
  L.Import(k); R.Start("kill-parts")
  R.OnKill("Creature-0-1-2-3-5-1"); R.OnKill("Creature-0-1-2-3-5-2"); R.GoPart(2); R.OnKill("Creature-0-1-2-3-5-3")
  check(R.Progress(1) == 1, "one kill in P2"); R.GoPart(1); check(R.Progress(1) == 2, "two kills in P1")
  R.Start("top-pets"); check(R.Guide().title == "Bear", "back in the part the player left"); R.GoPart(1)
  GF.Tracker.Refresh()
  check(OpenGuideTrackerPart._parent._shown and OpenGuideTracker._shown, "the tracker shows the part bar")
  OpenGuideTrackerPartNext:Click()
  check(R.Guide().title == "Bear", "the arrow goes to the next part")
  OpenGuideTrackerPart:Click()
  check(OpenGuideSectionMenu._shown, "a click on the name lists the parts")
  OpenGuideSectionMenuRow3:Click()
  check(R.Guide().title == "Owl" and not OpenGuideSectionMenu._shown, "and a click there changes the part")
  -- the same in the game's look
  R.Forget("top-pets"); R.Start("top-pets"); SlashCmdList["OPENGUIDE"]("wow"); GF.Tracker.Refresh()
  check(OpenGuideNative._shown and OpenGuideNativePart._parent._shown and OpenGuideNative.title:GetText() == "Top pets", "the game's look shows the part bar")
  OpenGuideNativePartNext:Click(); GF.Tracker.Refresh()
  check(R.Guide().title == "Bear" and OpenGuideNativeRow1.text:GetText() == "b1", "... its arrow goes to the next part")
  GF.Tracker.ShowParts(); check(OpenGuideSectionMenu._shown and OpenGuideSectionMenu.parts, "... the list of parts opens")
  if OpenGuidePicker then OpenGuidePicker:Hide() end; GF.Picker.Show(); check(not OpenGuideSectionMenu._shown, "... and closes when the guide list comes up"); OpenGuidePicker:Hide(); GF.Tracker.ShowParts()
  OpenGuideSectionMenuRow3:Click(); GF.Tracker.Refresh(); check(R.Guide().title == "Owl", "... and a click there changes the part")
  R.Next(); GF.Tracker.Refresh(); check(OpenGuideNative.foot:GetText() == "Part finished: choose another part", "... a finished part says so")
  SlashCmdList["OPENGUIDE"]("wow")
  R.Start("westfall-chicken-pet"); GF.Tracker.Refresh()
  check(not OpenGuideTrackerPart._parent._shown, "no part bar for an ordinary guide")
  R.Stop()
  noErrors("parts in the tracker")

  -- the draft: there and back
  local d = D.FromGuide(g)
  local out = D.Compile(d)
  for i, st in ipairs(g.steps) do check(out.steps[i].part == st.part and out.steps[i].section == st.section, "draft keeps step " .. i) end
  check(select(2, D.Errors(d)) == 0, "no errors in it")
  local parts = D.Parts(d)
  check(#parts == 3 and parts[2].steps == 3 and parts[2].name == "Bear", "parts of the draft")
  D.MovePart(d, 1, 1); parts = D.Parts(d)
  check(parts[1].name == "Bear" and parts[2].name == "Cat" and parts[3].name == "Owl", "move down")
  D.MovePart(d, 3, -1); parts = D.Parts(d)
  check(parts[2].name == "Owl" and parts[3].name == "Cat" and #D.Compile(d).steps == 6, "move up")
  D.RemoveSection(d, 1) -- the bear's first section: the second one starts the part now
  parts = D.Parts(d)
  check(#parts == 3 and parts[1].name == "Bear" and parts[1].steps == 1, "a part outlives its first section")
  D.RemovePart(d, 1); check(#D.Parts(d) == 2 and G.Validate(D.Compile(d)), "delete a part")

  d = D.FromGuide(g)
  local nos = {}
  for i, row in ipairs(d.rows) do if row.kind == "step" then nos[#nos + 1] = D.StepNo(d, i) end end
  check(table.concat(nos, " ") == "1 2 1 2 3 1", "steps are numbered inside their part: " .. table.concat(nos, " "))

  -- the builder
  local cmd = function(t) SlashCmdList["OPENGUIDE"]("build " .. t) end
  cmd("new! Pets by zone"); cmd("note first"); cmd("part Westfall cat")
  local dr = B.Draft and B.Draft() or GF.DB().builder.draft
  check(#D.Parts(dr) == 2 and D.Parts(dr)[1].name == "Part 1" and D.Parts(dr)[1].steps == 1, "the first new part wraps what was there")
  cmd("note second"); cmd("section Tame"); cmd("note third")
  check(D.Parts(dr)[2].steps == 2, "steps and sections go into the part on screen")
  cmd("gopart 1"); cmd("section More"); cmd("note fourth"); cmd("partname Elwynn boar")
  local c = D.Compile(dr)
  check(c.steps[1].part == "Elwynn boar" and c.steps[2].section == "More" and c.steps[3].part == "Westfall cat" and #c.steps == 4, "a section goes to the end of its part")
  check(OpenGuideBuilderPart._shown and OpenGuideBuilderPart._text:find("1/2  Elwynn boar", 1, true), "the button names the part")
  cmd("part Westfall cat"); check(D.Parts(dr)[3].name == "Westfall cat 2", "names stay apart")
  cmd("delpart"); check(#D.Parts(dr) == 2, "an empty part goes at once")
  cmd("test 3"); check(R.Guide().title == "Westfall cat" and R.Index() == 1, "a test starts in the right part"); cmd("stop")
  noErrors("parts in the builder")
end

-- the guide list: shelves, a page for each guide, its size
do
  local R, L, P, C = GF.Run, GF.Library, GF.Picker, GF.Category
  local function G2(id, title, tags) return { v = 1, id = id, title = title, tags = tags, steps = { { text = "a", section = "One" }, { text = "b" }, { text = "c", section = "Two" } } } end
  for _, c in ipairs({ { "pet", { "pet", "secret" } }, { "item", { "toy", "secret", "dungeon" } }, { "dungeon", { "dungeon", "quests", "travel" } }, { "dungeon", { "raid", "attunement", "quest chain" } },
    { "item", { "bag", "quest chain" } }, { "leveling", { "warlock", "quest chain" } }, { "leveling", { "experience", "secret" } }, { "profession", { "enchanting", "merchants favor" } },
    { "other", { "secret", "mage", "collection" } }, { "pet", { " Pets " } }, { "other", {} } }) do
    check(C.Of(G2("x", "Something", c[2])) == c[1], table.concat(c[2], ",") .. " -> " .. C.Of(G2("x", "Something", c[2])))
  end
  check(C.Of(G2("x", "Mining 1-300")) == "profession" and C.Of(G2("x", "Westfall 10-15")) == "leveling" and C.Of(G2("x", "The best pet")) == "pet" and C.Of(G2("x", "The carpet")) == "other", "no tags: the words of the title")
  for _, id in ipairs({ "s-a", "s-b" }) do R.Forget(id) end
  L.Import(G2("s-a", "Alpha", { "toy" })); L.Import(G2("s-b", "Beta", { "dungeon" }))
  R.Stop(); OpenGuideDB.ui.shelf = nil
  P.Open(nil); P.Show(); P.Refresh()
  local function shelf(key) for i = 1, 9 do local r = _G["OpenGuidePickerShelf" .. i]; if r and r._shown and r.key == key then return r end end end
  local function shown() local k = 0; for i = 1, 200 do local r = _G["OpenGuidePickerRow" .. i]; if r and r._shown then k = k + 1 end end; return k end
  check(shown() == #L.List() and shelf("all").count:GetText() == tostring(#L.List()), "all guides")
  check(shelf("item") and shelf("dungeon") and not shelf("profession"), "only shelves with a guide on them")
  shelf("item"):Click(); check(shown() == 1 and OpenGuidePickerRow1.id == "s-a" and OpenGuideDB.ui.shelf == "item", "a shelf, kept for the next time")
  OpenGuidePickerRow1:Click(); local pg = OpenGuidePickerPage
  check(pg._shown and pg.title:GetText() == "Alpha" and pg.start:GetText() == "Start" and not pg.again._shown and not pg.head._shown and not pg.video._shown and pg.del._shown, "a click opens its page")
  check(OpenGuidePickerPart1.name:GetText() == "One" and OpenGuidePickerPart1.count:GetText() == "2 steps" and OpenGuidePickerPart2.count:GetText() == "1 step", "its sections")
  OpenGuidePickerStart:Click(); check(R.Guide().id == "s-a" and not OpenGuidePicker._shown, "Start closes the window")
  R.Next(); R.Next(); P.Show(); P.Refresh()
  check(pg.at:GetText() == "Step 3 of 3" and pg.pct:GetText() == "67 %" and pg.start:GetText() == "Continue" and pg.again._shown and OpenGuidePickerPart1.check._shown, "the page knows how far it is")
  R.Start("s-b"); P.Refresh(); check(pg.at:GetText() == "Step 3 of 3" and pg.start:GetText() == "Continue", "... also when another guide is followed")
  OpenGuidePickerBack:Click(); check(not pg._shown and tonumber(shelf("started").count:GetText()) >= 2 and shelf("started").count:GetText() == tostring(#(function() local o = {}; for _, e in ipairs(L.List()) do if C.Has("started", e) then o[#o + 1] = e end end; return o end)()), "back; both are in progress")
  local later = C_Timer.After; C_Timer.After = function(s, fn) if s < 1 then fn() end end -- the "Sure?" stays
  P.Open("s-a"); OpenGuidePickerAgain:Click(); check(OpenGuidePickerAgain:GetText() == "Sure?" and R.Guide().id == "s-b", "Start over asks first")
  OpenGuidePickerAgain:Click(); check(R.Guide().id == "s-a" and R.Index() == 1, "Start over: step 1")
  P.Show(); OpenGuidePickerDelete:Click(); check(L.Get("s-a"), "Delete asks first"); OpenGuidePickerDelete:Click()
  check(not L.Get("s-a") and R.Guide() == nil and not pg._shown and OpenGuidePicker._shown, "then deletes, stops it and goes back to the list")
  C_Timer.After = later
  check(shown() == #L.List(), "an empty shelf: all guides again")
  -- the size
  OpenGuidePicker:SetSize(1100, 800); OpenGuidePickerGrip._scripts.OnMouseUp(OpenGuidePickerGrip)
  check(OpenGuideDB.ui.pickerSize[1] == 1100 and OpenGuideDB.ui.pickerSize[2] == 800, "the size is kept")
  local wide = OpenGuidePickerRow1._w; OpenGuidePicker:SetSize(560, 430); P.Refresh(); check(OpenGuidePickerRow1._w >= 162 and wide >= 162 and wide < 200, "posters fill the row: " .. wide)
  R.Stop(); L.Remove("s-b"); OpenGuidePicker:Hide()

  -- the minimap button
  local M = GF.Minimap
  local x, y = M.Spot(0, 140, 140); check(x == 76 and math.abs(y) < 1e-9, "round: on the edge")
  x, y = M.Spot(45, 140, 140, true); check(math.abs(x - 76) < 1e-9 and math.abs(y - 76) < 1e-9, "square: in the corner")
  Minimap = CreateFrame("Frame", "Minimap"); Minimap:SetSize(140, 140); M.Refresh()
  check(OpenGuideMinimapButton._shown, "there"); OpenGuideMinimapButton:Click(); check(OpenGuidePicker._shown, "a click opens the list"); OpenGuideMinimapButton:Click(); check(not OpenGuidePicker._shown, "and closes it")
  SlashCmdList["OPENGUIDE"]("minimap"); check(not OpenGuideMinimapButton._shown and OpenGuideDB.ui.minimapOff, "/og minimap hides it"); SlashCmdList["OPENGUIDE"]("minimap"); check(OpenGuideMinimapButton._shown and not OpenGuideDB.ui.minimapOff, "and brings it back")

  -- beside the game's quest tracker
  local B = GF.Tracker.Beside
  local q = { left = 1000, right = 1260, top = 700, bottom = 300 }
  local l, t = B({ left = 950, right = 1230, top = 720, bottom = 400 }, q, 16); check(l == 704 and t == 720, "in the way: to its left")
  check(B({ left = 600, right = 880, top = 720, bottom = 400 }, q, 16) == nil and B({ left = 1000, right = 1280, top = 290, bottom = 0 }, q, 16) == nil and B({ left = 1, right = 2, top = 2, bottom = 1 }, nil, 16) == nil, "not in the way: stays")
  l, t = B({ left = 10, right = 290, top = 500, bottom = 100 }, { left = 0, right = 260, top = 600, bottom = 300 }, 16); check(l == 10 and t == 284, "no room on the left: under it")

  -- the question under the tracker
  L.Import({ v = 1, id = "q", title = "Q", steps = { { text = "t", done = { type = "quest", id = 501, state = "turnin" } }, { text = "u", mob = { id = 3, name = "Boar" } }, { text = "v" } } })
  R.Start("q"); R.ask = { kind = "ahead", to = 2, id = "q" }; R.Fire()
  check(OpenGuideAsk._shown and OpenGuideAskYes:GetText() == "Go to step 2", "the question"); OpenGuideAskYes:Click()
  check(not OpenGuideAsk._shown and R.Index() == 2, "yes")
  SLASH_TARGET_MARKER1 = "/tm"
  local macro, label = GF.Tracker.Macro(R.Step(), 2); check(label == "Target" and macro:find("/targetexact Boar", 1, true), "the Target button")
  macro, label = GF.Tracker.Macro({ macro = "/wave", mob = { name = "Boar" } }, 1); check(macro == "/wave" and label == "/wave", "a guide's own macro comes first")
  R.Stop(); L.Remove("q")
  GF.Keys.List(); check(OpenGuidePicker._shown, "the key for the list"); GF.Keys.List(); GF.Keys.Next(); GF.Keys.Prev()
  noErrors("the guide list")
end

-- "Report a problem": the right click menu, /og report, the box to copy from
do
  local R = GF.Run
  GetBuildInfo = function() return "1.60.1", "60000", "Dec 1 2026", 16001 end
  UnitClass = function() return "Mage", "MAGE" end; UnitFactionGroup = function() return "Alliance" end
  C_AddOns.GetAddOnMetadata = function() return "9.9.9" end
  if GF.Tracker.Style.Native() then slash("wow") end
  R.Start("westfall-chicken-pet", 2); GF.Tracker.Refresh()
  local r = OpenGuideTrackerRow1
  r._scripts.OnClick(r, "RightButton")
  OpenGuideRowMenu.report:Click()
  local text = OpenGuideCodeBox.edit:GetText()
  check(OpenGuideCodeBox:IsShown() and not OpenGuideRowMenu:IsShown(), "the report box opens from the menu of a step")
  check(text:find("\nStep: " .. r.idx .. " of ", 1, true) and text:find("Guide: westfall-chicken-pet", 1, true), "... about that step")
  check(text:find("\nAddon: 9%.9%.9\nGame: 1%.60%.1%.60000 %(16001%)\nCharacter: Alliance MAGE, level 30\nPosition: map %d+ at 55%.9, 31%.1\n"), "... with what the game tells")
  check(not text:find("Tester", 1, true), "... and no character name")
  slash("report"); check(OpenGuideCodeBox.edit:GetText():find("\nStep: " .. R.View() .. " of ", 1, true), "/og report: the step on the screen")
  R.Stop(); OpenGuideCodeBox:Hide(); slash("report"); check(not OpenGuideCodeBox:IsShown(), "/og report without a guide says so")
  noErrors("report")
end

print(("%d checks, %d failed"):format(n, fails))
os.exit(fails == 0 and 0 or 1)
