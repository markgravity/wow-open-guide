-- Open Guide: the guide builder. One column, like the tracker: the sections of the guide are tabs, the tab's content is
-- its steps as rows (drag to move, right click for more) and a "+ Add step" row under them; a step is edited in place: the row
-- becomes a form (the action icon with its list on the left, the text with !tags on the right, "More" for the advanced data).
-- The guide's own fields (title, author, faction, level, tags, description) and Test / Save / Export / New are at the bottom.
-- The window edits a draft (Draft.lua); tags are Tags.lua. Every button is one B.<Action>() function, and `/og build <action>`
-- runs the same function (see B.Command at the end).
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local B = {}
GF.Builder = B
local D, G, S, T = GF.Draft, GF.Guide, GF.Tracker.Style, GF.Tags

local W, H, PAD = 470, 666, 10
local CW = W - 2 * PAD              -- width inside the window
local LIST_W = CW - 26              -- a step row (the scroll bar is on its right)
local TABS_Y, LIST_Y, FOOT_H = 46, 78, 154
local f, menu
local TEST = GF.Library.TEST_ID
local rec = {}                      -- the recorder's memory (not saved): see OnGame

-- ---------------------------------------------------------------------------------------------------------------------------
-- state: the draft lives in the saved variables, so a /reload or a crash never loses it
local function State()
  local d = GF.DB()
  d.builder = d.builder or {}
  return d.builder
end
local function Draft() return State().draft end
local function Me() return UnitName and UnitName("player") or nil end
local function Row() local s = State(); return s.draft and s.sel and s.draft.rows[s.sel] or nil, s.sel end
local function StepRow() local row, i = Row(); if row and row.kind == "step" then return row, i end end

local function Msg(text, bad)
  local s = State()
  s.msg, s.bad = text, bad or nil
  if not (f and f:IsShown()) and text then GF.Print((bad and "|cffff5555" or "") .. text) end
end
local function Changed(keepMsg)
  local s = State()
  s.dirty = true
  if not keepMsg then s.msg, s.bad = nil, nil end
  B.Refresh()
end
-- a problem found by Save / Export / Test: say it, and select the row it is about
local function Fail(err, row)
  local s = State()
  local bad = row and row > 0 and s.draft and s.draft.rows[row]
  if bad then
    s.tab = D.TabOf(s.draft, row)
    s.sel, s.goal = bad.kind == "step" and row or nil, 1
    B.scrollTo = true
  end
  Msg(err, true)
  B.Refresh()
  return false, err
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- reading the game (all plain data out; nothing here changes the game)
local Env = GF.Run.Env
local function Try(fn, ...) local ok, a, b, c = pcall(fn, ...); if ok then return a, b, c end end
local function Text(v) return type(v) == "string" and not (issecretvalue and issecretvalue(v)) and v ~= "" and v or nil end

-- the player's spot { map, x, y } and the name of the place
local function Where()
  local map, x, y = Try(Env.pos)
  local place = Text(Try(GetSubZoneText)) or Text(Try(GetZoneText))
  if not (map and x and y) then return nil, place end
  return { map = map, x = x, y = y }, place
end
local function MapName(map) return Try(function() local info = C_Map.GetMapInfo(map); return info and Text(info.name) end) end

-- a unit as { id, name, hostile } (nil for players and nothing)
local function Unit(unit)
  local id = Env.unitNpc(unit)
  if not id then return nil end
  local name = Text(Try(UnitName, unit))
  local hostile = Try(function()
    local r = UnitReaction(unit, "player")
    if type(r) == "number" and r >= 5 then return false end
    return UnitCanAttack("player", unit) and true or false
  end)
  return { id = id, name = name, hostile = hostile or false }
end

-- the NPC whose window is open, or was a moment ago (quest giver, vendor, innkeeper, flight master)
local function Npc()
  local u = Unit("npc")
  if u then u.hostile = false; return u end
  local last = rec.npc
  if last and GetTime() - last.t < 10 then return { id = last.id, name = last.name } end
end
-- who a captured quest / buy step is about: the friendly target, else the NPC of the open window
local function Giver()
  local u = Unit("target")
  if u and not u.hostile then return u end
  return Npc()
end

local function ObjectiveText(text)
  text = Text(text)
  if not text then return nil end
  return (text:gsub("^%d+/%d+%s*", ""):gsub("%s*:%s*%d+/%d+$", ""))
end
-- quests of the log: { { id, title, complete, objectives = { "Kobold Vermin slain", .. } }, .. }
local function Quests()
  local out = {}
  Try(function()
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
      local info = C_QuestLog.GetInfo(i)
      if info and not info.isHeader and not info.isHidden and type(info.questID) == "number" and info.questID > 0 then
        local q = { id = info.questID, title = Text(info.title), complete = C_QuestLog.IsComplete(info.questID) and true or false, objectives = {} }
        for k, o in ipairs(C_QuestLog.GetQuestObjectives(info.questID) or {}) do q.objectives[k] = ObjectiveText(o.text) or ("objective " .. k) end
        out[#out + 1] = q
      end
    end
  end)
  return out
end
local function QuestInfo(id)
  for _, q in ipairs(Quests()) do if q.id == id then q.logged = true; return q end end
  local title = Try(function() return Text(C_QuestLog.GetTitleForQuestID(id)) end) or (rec.titles and rec.titles[id])
  return { id = id, title = title, objectives = {} }
end

local function ItemName(id) return Try(function() return Text(C_Item.GetItemNameByID(id)) end) end
local function IsQuestItem(id) return Try(function() return select(6, C_Item.GetItemInfoInstant(id)) == 12 end) or false end
-- what is in the bags: counts by item id, and a list { { id, name, count, icon }, .. } by name
local function Bags()
  local counts, list = {}, {}
  Try(function()
    for bag = 0, 4 do
      for slot = 1, C_Container.GetContainerNumSlots(bag) do
        local info = C_Container.GetContainerItemInfo(bag, slot)
        local id = info and info.itemID
        if type(id) == "number" then
          if not counts[id] then list[#list + 1] = { id = id, name = Text(info.itemName) or ItemName(id), icon = info.iconFileID } end
          counts[id] = (counts[id] or 0) + (info.stackCount or 1)
        end
      end
    end
  end)
  for _, it in ipairs(list) do it.count = counts[it.id] end
  table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
  return counts, list
end
local function CursorItem()
  return Try(function()
    local kind, id = GetCursorInfo()
    if kind == "item" and type(id) == "number" then return id end
  end)
end

-- the names the tags offer live in their own load-on-demand addon: loaded when the builder first opens, never for players
-- who only follow guides. Without it the tags still offer the quest log, the bags and the target.
local function LoadData()
  if B.dataTried then return end
  B.dataTried = true
  local names = GF.Game.names
  if not names then return end
  Try(function()
    if C_AddOns and C_AddOns.LoadAddOn then C_AddOns.LoadAddOn(names) elseif LoadAddOn then LoadAddOn(names) end
  end)
end
function B.HasData() return T.HasData("item") end

-- ---------------------------------------------------------------------------------------------------------------------------
-- the draft: new, edit, save, export
local function Open(draft, fresh)
  local s = State()
  s.draft, s.sel, s.tab, s.goal, s.dirty, s.fresh, s.msg, s.bad = draft, nil, 1, 1, nil, fresh or nil, nil, nil
  s.adv = nil
  B.Show()
end
-- replacing a draft that has unsaved work asks first
local function Guard(fn, force)
  local s = State()
  if force or not (s.draft and s.dirty and #s.draft.rows > 0) then return fn() end
  if not StaticPopupDialogs then return fn() end
  StaticPopupDialogs["OPENGUIDE_DISCARD"] = StaticPopupDialogs["OPENGUIDE_DISCARD"] or {
    text = "Open Guide: the guide in the builder has changes that are not saved. Drop them?",
    button1 = "Drop them", button2 = "Keep", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function() if B.pending then local go = B.pending; B.pending = nil; GF.Safe(go) end end,
  }
  B.pending = fn
  StaticPopup_Show("OPENGUIDE_DISCARD")
end

function B.New(title, force)
  Guard(function()
    local d = D.New(Me(), D.NewId(title or "guide", GF.Library.Has))
    d.title = title or ""
    Open(d, true)
  end, force)
end

-- edit the player's own guide in place; any other (built-in, or imported from someone) is copied first: it gets a new id and the
-- player as its author
function B.Edit(id, force)
  local g = GF.Library.Get(id)
  if not g then return Msg("no such guide: " .. tostring(id), true) end
  local s = State()
  if s.draft and s.draft.id == id then return B.Show() end
  Guard(function()
    local d = D.FromGuide(g)
    if GF.Library.Own(id) then return Open(d) end
    d.id = D.NewId(g.title, GF.Library.Has)
    d.author = Me()
    if #d.title <= G.MAX_TITLE - 7 then d.title = d.title .. " (copy)" end
    Open(d)
    State().dirty = true
    B.Refresh()
  end, force)
end

-- the draft as a guide, when nothing is wrong with it: true, guide | false, message, row. A tag that was typed but never picked
-- from the list is wrong too: it would be saved as plain text.
local function Checked(d)
  for i, row in ipairs(d.rows) do
    if row.kind == "step" and row.open then
      local nums = D.Numbers(d)
      return false, ("step %d: pick a suggestion for !%s (or remove the tag)"):format(nums[i] or 0, row.open), i
    end
  end
  return D.Check(d)
end

function B.Save()
  local s = State()
  local d = s.draft
  if not d then return end
  local ok, g, row = Checked(d)
  if not ok then return Fail(g, row) end
  if s.fresh then -- the id is made once, at the first save, from the title the guide has by then
    d.id = D.NewId(d.title, GF.Library.Has)
    s.fresh = nil
    g = D.Compile(d)
  end
  local saved, err = GF.Library.Save(g)
  if not saved then return Fail(err, 0) end
  s.dirty = nil
  Msg(("saved (%d steps)"):format(#g.steps))
  local run = GF.Char().run
  if run and run.id == g.id then GF.Run.Evaluate(); GF.Run.Fire() end
  if GF.Picker and GF.Picker.Refresh then GF.Picker.Refresh() end
  B.Refresh()
  return true
end

function B.Export()
  local d = Draft()
  if not d then return end
  local ok, g, row = Checked(d)
  if not ok then return Fail(g, row) end
  GF.Picker.ShowCode(g)
  return true
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- test run: the draft as it is now, in the tracker, from step n. The guide the player was following comes back when it ends.
function B.Testing() local run = GF.Char().run; return run and run.id == TEST or false end

function B.Test(n)
  local s = State()
  local d = s.draft
  if not d then return end
  local ok, g, row = Checked(d)
  if not ok then return Fail(g, row) end
  local _, stepOf = D.Compile(d)
  local first = D.Tabs(d)[s.tab or 1]
  n = math.max(1, math.min(#g.steps, tonumber(n) or (s.sel and stepOf[s.sel]) or (first and first.steps[1] and stepOf[first.steps[1]]) or 1))
  local c = GF.Char()
  if not B.Testing() and c.runSaved == nil then c.runSaved = (c.run and c.run.id) and D.Copy(c.run) or false end
  g.id, g.title = TEST, ("Test: " .. g.title):sub(1, G.MAX_TITLE)
  local set, err = GF.Library.SetTest(g)
  if not set then return Fail(err, 0) end
  B.switching = true
  GF.Run.Stop()
  B.switching = false
  GF.Run.Start(TEST, n)
  Msg(("testing from step %d: follow the tracker"):format(n))
  B.Refresh()
  return true
end

function B.StopTest()
  if B.Testing() then GF.Run.Stop() end
end

-- the test ended (Stop test, the tracker's own X, or another guide was started): give the player his guide back
GF.Run.Subscribe(function()
  if B.switching then return end
  local c = GF.Char()
  local run = c.run
  if c.runSaved ~= nil and not (run and run.id == TEST) then
    local saved = c.runSaved
    c.runSaved = nil
    GF.Library.SetTest(nil)
    local s = State()
    s.msg, s.bad = "test ended", nil
    if saved and not (run and run.id) and GF.Library.Get(saved.id) then
      c.run = saved
      GF.Run.Evaluate(); GF.Run.Fire()
      return
    end
  end
  if f and f:IsShown() then B.Refresh() end
end)

-- ---------------------------------------------------------------------------------------------------------------------------
-- list edits
local function NeedDraft()
  local s = State()
  if not s.draft then s.draft = D.New(Me(), D.NewId("guide", GF.Library.Has)); s.fresh = true end
  return s.draft
end
-- the tab on screen (always a real one) and all tabs
local function TabNow()
  local s = State()
  local tabs = D.Tabs(NeedDraft())
  s.tab = math.max(1, math.min(#tabs, s.tab or 1))
  return s.tab, tabs
end
-- a new step: after the step being edited, else at the end of the tab on screen. It opens in the form.
local function Add(row)
  local s = State()
  local d = NeedDraft()
  if row.kind == "section" then
    local cur, tabs = TabNow()
    s.tab, s.sel = D.AddSection(d, row.name, tabs[cur].part), nil
  else
    row.fill = true -- made here: its tags may fill in what finishes it
    local cur, tabs = TabNow()
    local inTab = false
    for _, i in ipairs(tabs[cur].steps) do inTab = inTab or i == s.sel end
    if inTab then s.sel = D.Insert(d, row, s.sel) else s.sel = D.AddStep(d, cur, row) end
  end
  s.goal = 1
  B.scrollTo = true
  Changed()
  return row
end

-- open a step in the form (a section row: show its tab)
function B.Select(i)
  local s = State()
  local d = s.draft
  if not d then return end
  i = tonumber(i)
  local row = i and d.rows[i]
  if row and (s.sel ~= i or row.kind == "section") then
    if f then f.Unfocus() end
    s.tab = D.TabOf(d, i)
    s.sel, s.goal = row.kind == "step" and i or nil, 1
    if row.kind == "step" then T.TryFill(row) end
    B.scrollTo = true
  end
  B.Refresh()
end
-- by step number (what the list shows)
function B.SelectStep(n)
  local d = Draft()
  if not d then return end
  local _, _, rowOf = D.Compile(d)
  if rowOf[tonumber(n) or 0] then B.Select(rowOf[tonumber(n)]) end
end
-- close the form
function B.Done()
  local s = State()
  if f then f.Unfocus() end
  s.sel = nil
  B.Refresh()
end
function B.Move(delta)
  local s = State()
  if not (s.draft and s.sel) then return end
  local to = D.Move(s.draft, s.sel, delta)
  if to ~= s.sel then s.sel = to; B.scrollTo = true; Changed() end
end
function B.Delete()
  local s = State()
  if not (s.draft and s.sel) then return end
  if f then f.Unfocus() end
  D.Remove(s.draft, s.sel)
  s.sel, s.goal = nil, 1
  Changed()
end
function B.Duplicate()
  local s = State()
  if not (s.draft and s.sel) then return end
  s.sel = D.Duplicate(s.draft, s.sel)
  B.scrollTo = true
  Changed()
end

-- the placeholder under the last step: a new empty step, open in the form
function B.AddStep()
  local s = State()
  local d = NeedDraft()
  local cur = TabNow()
  if f then f.Unfocus() end
  s.sel, s.goal = D.AddStep(d, cur, { kind = "step", text = "", auto = true, fill = true, goals = { { type = "manual" } } }), 1
  B.scrollTo = true
  Changed()
  if f and f:IsShown() then f.eText.edit:SetFocus() end
end
-- drag: step row `from` lands before the tab's step number `pos` (as the list shows it, the dragged row still in it)
function B.MoveTo(from, pos)
  local s = State()
  local d = s.draft
  from, pos = tonumber(from), tonumber(pos)
  if not (d and from and pos and d.rows[from] and d.rows[from].kind == "step") then return end
  local cur, tabs = D.TabOf(d, from)
  for k, i in ipairs(tabs[cur].steps) do if i == from and pos > k then pos = pos - 1; break end end
  local to = D.MoveStep(d, from, cur, pos)
  if to ~= from then s.sel = nil; Changed() else B.Refresh() end
end
function B.MoveToSection(tab, from)
  local s = State()
  local d = s.draft
  tab, from = tonumber(tab), tonumber(from) or s.sel
  if not (d and tab and from and d.rows[from] and D.Tabs(d)[tab]) or D.TabOf(d, from) == tab then return end
  if f then f.Unfocus() end
  D.MoveStep(d, from, tab)
  s.sel = nil
  Changed()
end

-- sections (the tabs)
function B.Tab(n)
  local s = State()
  local cur, tabs = TabNow()
  n = tonumber(n)
  if n and tabs[n] and (n ~= cur or s.sel) then
    if f then f.Unfocus() end
    s.tab, s.sel = n, nil
  end
  B.Refresh()
end
function B.AddSection(name)
  local s = State()
  if f then f.Unfocus() end
  local given = name and name ~= ""
  local cur, tabs = TabNow()
  s.tab, s.sel = D.AddSection(NeedDraft(), given and name or nil, tabs[cur].part), nil
  Changed()
  if not given and f and f:IsShown() then B.RenameStart() end
end
function B.RenameSection(name, tab)
  local s = State()
  local cur = TabNow()
  D.RenameSection(NeedDraft(), tonumber(tab) or cur, name)
  s.sel = nil
  Changed()
end
-- moveTo: a tab number (its steps go there), "delete" (they go too); none: asks when the section has steps
function B.DeleteSection(tab, moveTo)
  local s = State()
  local d = NeedDraft()
  local cur, tabs = TabNow()
  tab = tonumber(tab) or cur
  local t = tabs[tab]
  if not t then return end
  if #t.steps > 0 and (moveTo == nil or moveTo == "") then return B.AskDeleteSection(tab) end
  if tonumber(moveTo) and not tabs[tonumber(moveTo)] then return end
  if f then f.Unfocus() end
  s.sel = nil
  s.tab = D.RemoveSection(d, tab, tonumber(moveTo))
  Changed()
end

-- parts: small guides inside the guide, one on screen at a time. The number of the one on screen, and all of them
local function PartNow()
  local cur, tabs = TabNow()
  return tabs[cur].part, D.Parts(NeedDraft())
end
function B.Part(k)
  local _, list = PartNow()
  k = tonumber(k)
  if k and list[k] then B.Tab(list[k].first) end
end
function B.AddPart(name)
  local s = State()
  if f then f.Unfocus() end
  local given = name and name ~= ""
  s.tab, s.sel = D.AddPart(NeedDraft(), given and name or nil), nil
  Changed()
  if not given and f and f:IsShown() then B.RenameStart(nil, true) end
end
function B.RenamePart(name)
  local k = PartNow()
  if not k then return end
  D.RenamePart(NeedDraft(), k, name)
  State().sel = nil
  Changed()
end
function B.MovePart(dir)
  local s, k = State(), PartNow()
  if not k then return end
  if f then f.Unfocus() end
  s.tab, s.sel = D.MovePart(NeedDraft(), k, dir), nil
  Changed()
end
function B.DeletePart(sure)
  local s = State()
  local k, list = PartNow()
  if not k then return end
  local p = list[k]
  if p.steps > 0 and not sure then
    return B.Menu(f and f.partBtn, ("Delete part \"%s\"?"):format(p.name), {
      { text = (S.Hex.RED .. "Delete it and its %d step%s|r"):format(p.steps, p.steps == 1 and "" or "s"), value = true }, { text = "Cancel", value = false },
    }, function(v) if v then B.DeletePart(true) end end, 1, 280)
  end
  if f then f.Unfocus() end
  s.tab, s.sel = D.RemovePart(NeedDraft(), k), nil
  Changed()
end
function B.PartMenu(anchor)
  local k, list = PartNow()
  if not k then return B.AddPart() end
  local items = {}
  for i, p in ipairs(list) do items[i] = { text = ("%d. %s  (%d)"):format(i, p.name, p.steps), value = i, gold = i == k } end
  items[#items + 1] = { text = "New part", value = "new" }
  items[#items + 1] = { text = "Rename this part", value = "name" }
  if k > 1 then items[#items + 1] = { text = "Move this part up", value = "up" } end
  if k < #list then items[#items + 1] = { text = "Move this part down", value = "down" } end
  items[#items + 1] = { text = S.Hex.RED .. "Delete this part|r", value = "delete" }
  B.Menu(anchor, "Parts of the guide", items, function(v)
    if type(v) == "number" then B.Part(v) elseif v == "new" then B.AddPart() elseif v == "name" then B.RenameStart(nil, true)
    elseif v == "up" then B.MovePart(-1) elseif v == "down" then B.MovePart(1) elseif v == "delete" then B.DeletePart() end
  end, 1, 260)
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- capture: one new step from what the game shows right now (after the selected row)
function B.Here()
  local pos, place = Where()
  if not pos then return Msg("No map position here.", true) end
  return Add(D.Make.here({ pos = pos, place = place }))
end

function B.Target()
  local u = Unit("target")
  if not u then return Msg("Target an NPC or a mob first.", true) end
  return Add(D.Make.target({ unit = u, pos = (Where()) }))
end

-- state: accept | objective | complete | turnin (none: what fits the quest now); index = one objective of it
function B.Quest(id, state, index)
  id = tonumber(id)
  if not id then return Msg("Which quest? Pick one from the list.", true) end
  local q = QuestInfo(id)
  index = tonumber(index)
  if not state or state == "" then state = q.complete and "turnin" or (q.logged and "objective" or "accept") end
  if not (state == "objective" or D.STATE_LABEL[state]) then return Msg("quest step: accept, objective, complete or turnin", true) end
  local npc = (state == "accept" or state == "turnin") and Giver() or nil
  return Add(D.Make.quest({ quest = q, state = state, index = index, objective = index and q.objectives[index], npc = npc, pos = (Where()) }))
end

-- mode: item (have it) | loot | buy | use | equip
function B.Item(id, mode, count)
  id = tonumber(id) or CursorItem()
  if not id then return Msg("Which item? Pick one from the list, or hold one on the cursor.", true) end
  mode = (mode and mode ~= "") and mode or "item"
  local npc = mode == "buy" and Giver() or nil
  return Add(D.Make.item({ item = { id = id, name = ItemName(id) }, mode = mode, count = tonumber(count), npc = npc, pos = (Where()) }))
end

function B.Emote(token)
  token = (token and token ~= "") and token or (rec.emote or "CHEER")
  return Add(D.Make.emote({ token = token, unit = Unit("target"), pos = (Where()) }))
end

function B.Note(text) return Add(D.Make.note({ text = text })) end
function B.Section(name) return B.AddSection(name) end

-- ---------------------------------------------------------------------------------------------------------------------------
-- the guide's own fields
function B.Head(key, value)
  local d = NeedDraft()
  value = tostring(value or "")
  if key == "tags" then D.SetTags(d, value)
  elseif key == "minLevel" then d.minLevel = D.Num(value)
  elseif key == "faction" then
    for _, name in ipairs(D.FACTIONS) do if name:lower() == value:lower() then d.faction = name end end
  elseif key == "video" then -- a link that is not one stays as typed, so that the builder can say so
    value = strtrim(value)
    d.video = value ~= "" and (G.VideoUrl(value) or value) or nil
  elseif key == "title" or key == "desc" or key == "author" then d[key] = value:gsub("[\r\n]", " ")
  else return end
  Changed()
end
function B.NextFaction()
  local d = NeedDraft()
  local k = 1
  for i, name in ipairs(D.FACTIONS) do if name == (d.faction or "both") then k = i end end
  d.faction = D.FACTIONS[k % #D.FACTIONS + 1]
  Changed()
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- the selected row's fields
local ROW_KEYS = { text = true, note = true, icon = true, btn = true, macro = true }
-- the step's text as the form shows it: tags become markup, and (on a step made here) fill in what finishes it
function B.TagText(edit)
  local row = StepRow()
  if not row then return end
  local open = T.SetEdit(row, tostring(edit or ""))
  row.open = open[1]
  Changed()
end
-- the action icon: what kind of step it is
function B.Action(key)
  local row = StepRow()
  if not row or not T.ACTION[key] then return end
  T.SetAction(row, key)
  if key == "go" and not row.at then row.at = D.At((Where())) end
  local refs = T.RowRefs(row)
  local _, used = T.FromEdit(T.ToEdit(row.text, refs), refs)
  T.Apply(row, used, true)
  State().goal = 1
  Changed()
  if f and f:IsShown() then
    f.eText.edit:SetFocus()
    if f.eText.edit.SetCursorPosition then f.eText.edit:SetCursorPosition(#(f.eText.edit:GetText() or "")) end
  end
end
function B.Advanced(on)
  local s = State()
  if on == nil then on = not s.adv end
  s.adv = on and true or nil
  B.scrollTo = true
  B.Refresh()
end

function B.Set(key, value)
  local row = StepRow()
  if not row then return end
  value = tostring(value or "")
  if key == "text" then return B.TagText(value)
  elseif key == "r" then
    if row.at then row.at.r = D.Num(value) end
  elseif ROW_KEYS[key] then
    if key == "macro" then value = value:gsub("\\n", "\n"):gsub("\r", "") else value = value:gsub("[\r\n]", " ") end
    if key == "icon" and (value == "auto" or not G.ICONS[value]) then value = "" end
    row[key] = value ~= "" and value or nil
  else return end
  Changed()
end

-- the selected step's spot = where the player stands / no spot
function B.SetAt()
  local row = StepRow()
  if not row then return end
  local pos = Where()
  if not pos then return Msg("No map position here.", true) end
  row.at = D.At(pos, row.at and row.at.r)
  Changed()
end
-- the selected step's spot = one picked on the world map (MapPick.lua); the builder comes back when the map closes
function B.MapSpot()
  local row, i = StepRow()
  if not row then return end
  local _, stepOf = D.Compile(Draft())
  local n = stepOf[i]
  local shown = f and f:IsShown()
  local ok, err = GF.MapPick.Start({ at = row.at, title = n and ("Spot of step " .. n) or "Spot",
    onPick = function(map, x, y)
      if Draft() and Draft().rows[i] == row then
        row.at = D.At({ map = map, x = x, y = y }, row.at and row.at.r)
        Changed()
      end
    end,
    onDone = function() if shown and f then f:Show() end end })
  if not ok then return Msg(err, true) end
end
function B.ClearAt()
  local row = StepRow()
  if not row then return end
  row.at = nil
  Changed()
end

-- the goal being edited (goals are numbered 1-8; a step with none is a "Next button" step)
local function Goal(create)
  local row = StepRow()
  if not row then return end
  local s = State()
  row.goals = row.goals or {}
  local k = math.max(1, math.min(s.goal or 1, math.max(1, #row.goals)))
  s.goal = k
  if not row.goals[k] and create then row.goals[k] = { type = "manual" } end
  return row.goals[k], row, k
end
-- a goal that just got its type takes the ids the step already knows (its npc / mob / item / object)
local function FillGoal(goal, row)
  local who = (row.mob and row.mob.id) or (row.npc and row.npc.id)
  local fill = { npc = who, id = row.item and row.item.id, item = row.item and row.item.id, object = row.object and row.object.id }
  if goal.type == "talk" or goal.type == "friendly" then fill.npc = (row.npc and row.npc.id) or who end
  for _, fd in ipairs(D.FIELDS[goal.type] or {}) do
    local key = fd[1]
    if goal[key] == nil and fill[key] and not (goal.type == "quest" or (goal.type == "objective" and key == "npc")) then goal[key] = fill[key] end
  end
end
function B.Type(t)
  local goal, row = Goal(true)
  if not goal or not D.FIELDS[t] then return end
  D.SetType(goal, t)
  FillGoal(goal, row)
  row.fill = false -- set by hand: tags no longer change what finishes the step
  Changed()
end
function B.Field(key, value)
  local goal, row = Goal(true)
  if not goal then return end
  if key == "state" and not G.QUEST_STATES[value or ""] then return end
  if D.SetField(goal, key, value) then
    if key ~= "name" and key ~= "act" then row.fill = false end
    Changed()
  end
end
function B.NextState()
  local goal = Goal()
  if not (goal and goal.type == "quest") then return end
  local k = 1
  for i, name in ipairs(D.STATES) do if name == goal.state then k = i end end
  goal.state = D.STATES[k % #D.STATES + 1]
  Changed()
end
function B.GoalAdd(t)
  local row = StepRow()
  if not row then return end
  t = D.FIELDS[t] and t or "kill"
  local goal = { type = t }
  if t == "quest" then goal.state = "accept" end
  local k = D.AddGoal(row, goal)
  if not k then return Msg("A step has " .. G.MAX_GOALS .. " goals at most.", true) end
  FillGoal(goal, row)
  row.fill = false
  State().goal = k
  Changed()
end
function B.GoalDelete()
  local goal, row, k = Goal()
  if not goal then return end
  State().goal = D.RemoveGoal(row, k)
  Changed()
end
function B.GoalSelect(k)
  local row = StepRow()
  k = tonumber(k)
  if not (row and k and row.goals and row.goals[k]) then return end
  if f then f.Unfocus() end
  State().goal = k
  B.Refresh()
end

-- a target of the step: kind = npc | mob | object | item, key = id | name | act
function B.SetTarget(kind, key, value)
  local row = StepRow()
  if not row then return end
  local ok = false
  for _, k in ipairs(G.TARGETS) do ok = ok or k == kind end
  if not ok or not (key == "id" or key == "name" or key == "act") then return end
  D.SetTarget(row, kind, key, value)
  Changed()
end
-- the current target becomes the step's npc (friendly) or mob (hostile), and fills the goal's empty npc box
function B.TargetFromUnit()
  local row = StepRow()
  if not row then return end
  local u = Unit("target")
  if not u then return Msg("Target an NPC or a mob first.", true) end
  row[u.hostile and "mob" or "npc"] = { id = u.id, name = u.name and D.Clean(u.name) or nil, act = (row[u.hostile and "mob" or "npc"] or {}).act }
  local goal = Goal()
  if goal and G.DONE[goal.type] and G.DONE[goal.type].npc and goal.npc == nil and goal.type ~= "objective" then goal.npc = u.id end
  Changed()
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- record mode: steps add themselves from what the player does (the rules are Draft.Record's)
function B.Recording() return State().record and true or false end

local function Snapshot()
  rec.bags = (Bags())
  rec.complete, rec.titles = {}, rec.titles or {}
  for _, q in ipairs(Quests()) do rec.complete[q.id] = q.complete; rec.titles[q.id] = q.title end
end

function B.Record(on)
  local s = State()
  if on == nil then on = not s.record end
  s.record = on and true or nil
  if on then
    NeedDraft()
    rec.st = { map = Try(function() return (Env.pos()) end) }
    Snapshot()
    Msg("recording: quests, buys, quest loot, emotes at an NPC, flights and new zones become steps")
  else
    Msg("recording stopped")
  end
  B.Refresh()
end

local function Fact(fact)
  local s = State()
  local d = s.draft
  if not (d and s.record) or B.Testing() then return end
  local pos, place = Where()
  fact.t, fact.pos, fact.place = GetTime(), fact.pos or pos, fact.place or place
  rec.st = rec.st or {}
  -- a guide with parts: into the part on screen, so the rows after it step aside for a moment
  local k, list = PartNow()
  local after = {}
  if k then while #d.rows > list[k].last do table.insert(after, 1, table.remove(d.rows)) end end
  local i, what = D.Record(d, fact, rec.st)
  local tab = #D.Tabs(d)
  for _, row in ipairs(after) do d.rows[#d.rows + 1] = row end
  if not i then return end
  s.dirty = true
  d.rows[i].fill = true
  -- the list follows the recording (the last section, its end), unless the player is editing a step right now
  if not s.sel then s.tab = tab; B.scrollEnd = true end
  if what == "added" then
    local nums = D.Numbers(d)
    GF.Print(("recorded step %d: %s"):format(nums[i] or 0, G.Plain(d.rows[i].text or "")))
  end
  B.Refresh()
end

local NPC_WINDOW = { GOSSIP_SHOW = true, QUEST_DETAIL = true, QUEST_PROGRESS = true, QUEST_COMPLETE = true, QUEST_GREETING = true, MERCHANT_SHOW = true,
  TRAINER_SHOW = true, TAXIMAP_OPENED = true, BANKFRAME_OPENED = true, MAIL_SHOW = true, AUCTION_HOUSE_SHOW = true, PET_STABLE_SHOW = true, CONFIRM_BINDER = true }

local function OnGame(event, a, b, c)
  if NPC_WINDOW[event] then
    local u = Unit("npc")
    if u then rec.npc = { id = u.id, name = u.name, t = GetTime() } end
    return
  elseif event == "OG_EMOTE" then
    if type(a) == "string" then rec.emote = a:upper() end
  end
  if not State().record then return end
  if event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN" then
    if type(a) ~= "number" then return end
    local q = QuestInfo(a)
    rec.titles = rec.titles or {}
    rec.titles[a] = q.title or rec.titles[a]
    if event == "QUEST_ACCEPTED" then rec.complete = rec.complete or {}; rec.complete[a] = q.complete or false end
    Fact({ kind = event == "QUEST_ACCEPTED" and "accept" or "turnin", quest = { id = a, title = q.title or rec.titles[a] }, npc = Npc() })
  elseif event == "QUEST_LOG_UPDATE" or event == "UNIT_QUEST_LOG_CHANGED" then
    -- a quest whose objectives just became full
    rec.complete = rec.complete or {}
    for _, q in ipairs(Quests()) do
      local was = rec.complete[q.id]
      rec.complete[q.id] = q.complete
      rec.titles = rec.titles or {}; rec.titles[q.id] = q.title
      if q.complete and was == false and #q.objectives > 0 then Fact({ kind = "complete", quest = { id = q.id, title = q.title } }) end
    end
  elseif event == "LOOT_OPENED" then
    -- what the loot comes from: a world object (chest, egg, herb) is worth a step, a corpse only for quest items
    rec.object = Try(function()
      for slot = 1, GetNumLootItems() do
        local guid = GetLootSourceInfo(slot)
        if type(guid) == "string" and not (issecretvalue and issecretvalue(guid)) then
          local kind, _, _, _, _, id = strsplit("-", guid)
          if kind == "GameObject" then return { id = tonumber(id), t = GetTime() } end
        end
      end
    end)
  elseif event == "BAG_UPDATE_DELAYED" then
    local now = (Bags())
    local before = rec.bags
    rec.bags = now
    if not before or (rec.quiet and GetTime() < rec.quiet) then return end -- the bags fill in after a login: not loot
    local shop = Env.merchant()
    for id, n in pairs(now) do
      local gain = n - (before[id] or 0)
      if gain > 0 then
        local item = { id = id, name = ItemName(id) }
        if shop then Fact({ kind = "buy", item = item, count = gain, npc = Npc() })
        else
          local obj = rec.object and GetTime() - rec.object.t < 8 and { id = rec.object.id } or nil
          Fact({ kind = "loot", item = item, count = gain, questItem = IsQuestItem(id), object = obj })
        end
      end
    end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    -- using a quest item or the hearthstone
    if a ~= "player" or type(c) ~= "number" or (issecretvalue and issecretvalue(c)) then return end
    for id in pairs(rec.bags or {}) do
      if id == 6948 or IsQuestItem(id) then
        local _, spell = Try(C_Item.GetItemSpell, id)
        if spell == c then Fact({ kind = "use", item = { id = id, name = ItemName(id) } }) end
      end
    end
  elseif event == "OG_EMOTE" then
    local u = Unit("target")
    if u and u.id == b then Fact({ kind = "emote", token = a, npc = u }) end
  elseif event == "OG_TAXI" then
    Fact({ kind = "flight", node = { id = a, name = Text(b) }, npc = Npc() })
  elseif event == "HEARTHSTONE_BOUND" then
    Fact({ kind = "home", npc = Npc(), place = Text(Try(GetBindLocation)) })
  elseif event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then
    if C_Timer and C_Timer.After then
      C_Timer.After(1.5, function()
        local pos = Where()
        if pos then Fact({ kind = "area", pos = pos, place = MapName(pos.map), taxi = Env.onTaxi() }) end
      end)
    end
  end
end
local HEARD = { QUEST_ACCEPTED = true, QUEST_TURNED_IN = true, QUEST_LOG_UPDATE = true, UNIT_QUEST_LOG_CHANGED = true, LOOT_OPENED = true, BAG_UPDATE_DELAYED = true,
  UNIT_SPELLCAST_SUCCEEDED = true, OG_EMOTE = true, OG_TAXI = true, HEARTHSTONE_BOUND = true, ZONE_CHANGED_NEW_AREA = true, PLAYER_ENTERING_WORLD = true }
GF.Run.Watch(function(event, ...) if HEARD[event] or NPC_WINDOW[event] then GF.Safe(OnGame, event, ...) end end)

-- ---------------------------------------------------------------------------------------------------------------------------
-- the window
local function Btn(parent, key, text, w, fn, tip, sub)
  local b = S.Button(parent, text, w, 22, "OpenGuideBuilder" .. key, nil, key == "Save" and "primary" or nil)
  if tip then S.Tip(b, tip, sub) end
  b:SetScript("OnClick", function(self) GF.Safe(fn, self) end)
  return b
end

local function Label(parent, text, x, y, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "OpenGuideLabel")
  fs:SetPoint("TOPLEFT", x, y); fs:SetJustifyH("LEFT"); fs:SetText(text)
  return fs
end

-- an edit box in a rounded card. :Set(text) fills it (never while the player types in it); onChange(text) gets what he types.
local edits = {}
local function Edit(parent, key, w, h, max, onChange, multi)
  local fr = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  fr:SetSize(w, h)
  S.Panel(fr, "field", 10)
  local e = CreateFrame("EditBox", "OpenGuideBuilder" .. key, fr)
  e:SetPoint("TOPLEFT", 7, -5); e:SetPoint("BOTTOMRIGHT", -7, 4)
  e:SetFontObject("OpenGuideSmall")
  e:SetAutoFocus(false); e:SetMaxLetters(max); e:SetMultiLine(multi and true or false)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  if multi ~= "lines" then e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end) end
  e:SetScript("OnEditFocusGained", function() fr:SetBackdropBorderColor(S.FLAG[1], S.FLAG[2], S.FLAG[3], 1) end)
  e:SetScript("OnEditFocusLost", function() S.Tint(fr, "field") end)
  e:SetScript("OnTextChanged", function(self)
    local text = self:GetText() or ""
    if text == fr.last then return end
    fr.last = text
    if onChange then GF.Safe(onChange, text) end
  end)
  fr:EnableMouse(true)
  fr:SetScript("OnMouseDown", function() e:SetFocus() end)
  function fr:Set(text)
    text = tostring(text or "")
    if e:HasFocus() or (fr.last == text and e:GetText() == text) then return end
    fr.last = text
    e:SetText(text)
    if e.SetCursorPosition then e:SetCursorPosition(0) end
  end
  fr.edit = e
  edits[#edits + 1] = e
  return fr
end

-- a pop-up list: items = { { text =, value =, icon =, tip = }, .. }, onPick(value, item). `cols` columns, the wheel scrolls a long one.
local MENU_ROW, MENU_MAX = 20, 16
local function MenuRow(i)
  local r = CreateFrame("Button", "OpenGuideBuilderMenuRow" .. i, menu)
  r:SetHeight(MENU_ROW)
  r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); S.Fill(r.hl, S.PICKED)
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(15, 15); r.icon:SetPoint("LEFT", 5, 0)
  r.text = r:CreateFontString(nil, "OVERLAY", "OpenGuideSmall")
  r.text:SetPoint("LEFT", 24, 0); r.text:SetPoint("RIGHT", -5, 0); r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
  r:SetScript("OnClick", function(self) GF.Safe(B.Pick, self.n) end)
  r:SetScript("OnEnter", function(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(self.tip, 1, 1, 1, 1, true); GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return r
end
local function FillMenu()
  local items, cols = menu.items, menu.cols
  local perCol = math.min(MENU_MAX, math.ceil(#items / cols))
  local lines = math.ceil(#items / cols)
  menu.off = math.max(0, math.min(menu.off or 0, lines - perCol))
  for _, r in ipairs(menu.rows) do r:Hide() end
  local colW = (menu.width - 12) / cols
  local used = 0
  for line = 1, perCol do
    for col = 1, cols do
      -- column by column for a list that fits (reads top to bottom), line by line for one that scrolls
      local n = lines > perCol and ((line - 1 + menu.off) * cols + col) or ((col - 1) * perCol + line)
      local it = items[n]
      if it then
        used = used + 1
        menu.rows[used] = menu.rows[used] or MenuRow(used)
        local r = menu.rows[used]
        r.n, r.tip = n, it.tip
        r:SetWidth(colW)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 6 + (col - 1) * colW, -(menu.title:GetText() and 24 or 6) - (line - 1) * MENU_ROW)
        if it.art then S.Art(r.icon, it.art); r.icon:Show(); r.text:SetPoint("LEFT", 24, 0)
        elseif it.icon then r.icon:SetTexture(it.icon); r.icon:SetTexCoord(.08, .92, .08, .92); r.icon:Show(); r.text:SetPoint("LEFT", 24, 0)
        else r.icon:Hide(); r.text:SetPoint("LEFT", 7, 0) end
        r.text:SetText(it.text)
        local c = it.gold and S.QUEST or S.INK
        r.text:SetTextColor(c[1], c[2], c[3])
        r:Show()
      end
    end
  end
  local more = lines > perCol
  menu.more:SetShown(more)
  menu:SetHeight((menu.title:GetText() and 24 or 6) + perCol * MENU_ROW + (more and 20 or 6))
end
local function Menu(anchor, title, items, onPick, cols, width)
  if not menu then
    menu = CreateFrame("Frame", "OpenGuideBuilderMenu", UIParent, "BackdropTemplate")
    S.Panel(menu, "card", 12)
    menu:SetFrameStrata("FULLSCREEN_DIALOG"); menu:SetClampedToScreen(true); menu:EnableMouse(true); menu:EnableMouseWheel(true)
    menu.rows = {}
    menu.title = menu:CreateFontString(nil, "OVERLAY", "OpenGuideLabel"); menu.title:SetPoint("TOPLEFT", 10, -8)
    menu.more = menu:CreateFontString(nil, "OVERLAY", "OpenGuideFaint"); menu.more:SetPoint("BOTTOM", 0, 6); menu.more:SetText("scroll for more")
    menu:SetScript("OnMouseWheel", function(self, d) self.off = (self.off or 0) - d; FillMenu() end)
    -- closes when the mouse has been on it and left, on a click elsewhere, on Escape
    menu:SetScript("OnUpdate", function(self, dt)
      if self:IsMouseOver(12, -12, -12, 12) then self.seen, self.out = true, 0
      elseif self.seen then self.out = (self.out or 0) + dt; if self.out > .8 then self:Hide() end end
    end)
    pcall(menu.RegisterEvent, menu, "GLOBAL_MOUSE_DOWN")
    menu:SetScript("OnEvent", function(self)
      if self:IsShown() and not self:IsMouseOver() and not (self.anchor and self.anchor:IsMouseOver()) then self:Hide() end
    end)
    tinsert(UISpecialFrames, "OpenGuideBuilderMenu")
  end
  if menu:IsShown() and menu.anchor == anchor and menu.title:GetText() == title then menu:Hide(); return end
  if #items == 0 then return end
  menu.items, menu.onPick, menu.cols, menu.width, menu.anchor, menu.off, menu.seen, menu.out = items, onPick, cols or 1, width or 200, anchor, 0, false, 0
  menu.title:SetText(title)
  menu:SetWidth(menu.width)
  menu:ClearAllPoints()
  if anchor then menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  else -- at the mouse (a right click)
    local x, y = GetCursorPosition()
    local sc = UIParent:GetEffectiveScale() or 1
    menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (x or 0) / sc - 8, (y or 0) / sc + 8)
  end
  FillMenu()
  menu:Show()
end
B.Menu = Menu -- for what stands above it
-- pick item n of the open list (a click on it)
function B.Pick(n)
  n = tonumber(n)
  if not (menu and menu:IsShown() and n and menu.items[n]) then return end
  local it, onPick = menu.items[n], menu.onPick
  menu:Hide()
  onPick(it.value, it)
end
function B.CloseMenu() if menu then menu:Hide() end end

-- the capture lists
function B.QuestMenu(anchor)
  local items = {}
  for _, q in ipairs(Quests()) do
    items[#items + 1] = { text = (q.title or ("quest " .. q.id)) .. (q.complete and "  " .. S.Hex.LEAF .. "(ready)|r" or ""), value = q }
  end
  if #items == 0 then return Msg("The quest log is empty. A quest you take while recording is added by itself.", true) end
  Menu(anchor, "Step for which quest?", items, function(q)
    local kinds = { { text = "Accept it", value = { "accept" }, gold = not q.complete }, { text = "Do all its objectives", value = { "objective" } } }
    for k, text in ipairs(q.objectives) do kinds[#kinds + 1] = { text = "Objective " .. k .. ": " .. text, value = { "objective", k } } end
    kinds[#kinds + 1] = { text = "Turn it in", value = { "turnin" }, gold = q.complete }
    Menu(anchor, q.title or "Quest", kinds, function(v) B.Quest(q.id, v[1], v[2]) end, 1, 260)
  end, 1, 260)
end

function B.ItemMenu(anchor)
  local function Modes(id, name, have)
    Menu(anchor, name or ("item " .. id), {
      { text = "Have it in the bags", value = "item" }, { text = "Loot it", value = "loot" }, { text = "Buy it", value = "buy" },
      { text = "Use it", value = "use" }, { text = "Equip it", value = "equip" } }, function(mode) B.Item(id, mode, mode == "item" and have or 1) end, 1, 200)
  end
  local held = CursorItem()
  if held then Try(ClearCursor); return Modes(held, ItemName(held), 1) end
  local _, list = Bags()
  local items = {}
  for _, it in ipairs(list) do
    items[#items + 1] = { text = (it.name or ("item " .. it.id)) .. (it.count > 1 and ("  " .. S.Hex.FAINT .. "x" .. it.count .. "|r") or ""), icon = it.icon, value = it }
  end
  if #items == 0 then return Msg("The bags are empty.", true) end
  Menu(anchor, "Step for which item?", items, function(it) Modes(it.id, it.name, 1) end, 2, 420)
end

function B.EmoteMenu(anchor)
  local items = {}
  if rec.emote then items[1] = { text = "/" .. rec.emote:lower() .. "  " .. S.Hex.FAINT .. "(your last one)|r", value = rec.emote, gold = true } end
  for _, e in ipairs(D.EMOTES) do items[#items + 1] = { text = "/" .. e, value = e } end
  Menu(anchor, Unit("target") and ("Emote at " .. (Unit("target").name or "the target")) or "Emote (no NPC targeted)", items, function(v) B.Emote(v) end, 2, 240)
end

local function TypeItems(goals)
  local items = {}
  for _, t in ipairs(D.TYPES) do
    if not (goals and G.NO_GOAL[t]) then items[#items + 1] = { text = D.LABEL[t], value = t, tip = D.HINT[t] } end
  end
  return items
end
function B.TypeMenu(anchor)
  -- one of several goals cannot be "Next button" / "Go to spot"
  local row = StepRow()
  Menu(anchor, "The step is done when...", TypeItems(row and row.goals and #row.goals > 1), function(t) B.Type(t) end, 2, 280)
end
function B.GoalMenu(anchor) Menu(anchor, "One more goal", TypeItems(true), function(t) B.GoalAdd(t) end, 2, 280) end
function B.IconMenu(anchor)
  local items = { { text = "auto", value = "auto", gold = true } }
  for _, name in ipairs(G.ICON_NAMES) do
    local art = S.ART[name]
    items[#items + 1] = { text = name, value = name, art = art }
  end
  Menu(anchor, "Icon", items, function(v) B.Set("icon", v) end, 2, 220)
end
function B.ActionMenu(anchor)
  local items = {}
  for _, a in ipairs(T.ACTIONS) do items[#items + 1] = { text = a.label, value = a.key, art = S.ART[a.icon] } end
  Menu(anchor, "What kind of step?", items, function(key) B.Action(key) end, 2, 330)
end

local function SpotText(at, plain)
  if not at then return plain and "Spot" or S.Hex.FAINT .. "none|r" end
  local t = ("%s %.1f, %.1f"):format(MapName(at.map) or ("map " .. tostring(at.map)), at.x or 0, at.y or 0)
  return plain and t or ((GF.MapPick and GF.MapPick.Icon(12) or "") .. " " .. t)
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- suggestions for the tag being typed in the step's text box
local sug
-- what the game itself can name right now: the quest log, the bags, the target, where the player stands
local function Mine(kind)
  local out = {}
  if kind == "quest" then
    for _, q in ipairs(Quests()) do out[#out + 1] = { id = q.id, name = q.title, hint = "in your log" } end
  elseif kind == "item" then
    local _, list = Bags()
    for _, it in ipairs(list) do out[#out + 1] = { id = it.id, name = it.name, hint = "in your bags" } end
  elseif kind == "npc" or kind == "mob" then
    for _, unit in ipairs({ "target", "npc" }) do
      local u = Unit(unit)
      if u and u.name then out[#out + 1] = { id = u.id, name = D.Clean(u.name), hint = unit == "target" and "your target" or "the open window" } end
    end
  elseif kind == "zone" then
    for _, name in ipairs({ Text(Try(GetSubZoneText)), Text(Try(GetZoneText)) }) do
      local e = T.Find("zone", name)
      if e then out[#out + 1] = { id = e.id, name = e.name, hint = "you are here" } end
    end
  end
  return out
end

local function SugRow(i)
  local r = CreateFrame("Button", "OpenGuideBuilderSuggest" .. i, sug)
  r:SetHeight(18)
  r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); S.Fill(r.hl, S.PICKED)
  r.pick = r:CreateTexture(nil, "BACKGROUND"); r.pick:SetAllPoints(); S.Fill(r.pick, S.PICKED)
  r.hint = r:CreateFontString(nil, "OVERLAY", "OpenGuideFaint"); r.hint:SetPoint("RIGHT", -6, 0); r.hint:SetJustifyH("RIGHT")
  r.text = r:CreateFontString(nil, "OVERLAY", "OpenGuideSmall")
  r.text:SetPoint("LEFT", 6, 0); r.text:SetPoint("RIGHT", r.hint, "LEFT", -6, 0); r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
  r:SetScript("OnClick", function(self) GF.Safe(B.Accept, self.n) end)
  return r
end

local function HideSuggest() if sug then sug:Hide(); sug.items = nil end end

-- look at the text left of the cursor and show what can complete it
function B.Suggest()
  if not (f and f:IsShown() and f.form:IsShown()) then return HideSuggest() end
  local e = f.eText.edit
  local text, cursor = e:GetText() or "", e:GetCursorPosition()
  local q = T.Query(text, cursor)
  local row = StepRow()
  local items = {}
  if q and not q.kind then
    for _, kind in ipairs(T.KindsFor(q.word)) do items[#items + 1] = { name = "!" .. kind, hint = T.INFO[kind].hint, kind = kind } end
  elseif q and row then
    -- a name that is already a tag of this step needs no list
    for _, r in ipairs(T.RowRefs(row)) do
      if r.kind == q.kind and r.name:lower() == q.query:lower() then q = nil; break end
    end
    if q then
      for _, it in ipairs(T.Search(q.kind, q.query, 8, Mine(q.kind))) do
        items[#items + 1] = { name = it.name, id = it.id, hint = (it.hint and (it.hint .. "  ") or "") .. "#" .. it.id, mine = it.mine }
      end
    end
  end
  if not q or #items == 0 then return HideSuggest() end
  if not sug then
    sug = CreateFrame("Frame", "OpenGuideBuilderSuggest", UIParent, "BackdropTemplate")
    S.Panel(sug, "card", 10)
    sug:SetFrameStrata("FULLSCREEN_DIALOG"); sug:SetClampedToScreen(true); sug:EnableMouse(true)
    sug:SetWidth(300)
    sug.rows = {}
    sug.foot = sug:CreateFontString(nil, "OVERLAY", "OpenGuideFaint"); sug.foot:SetPoint("BOTTOMLEFT", 8, 6)
    sug.foot:SetText("Up / Down, Enter or a click")
  end
  sug.items, sug.q, sug.cursor = items, q, cursor
  sug.sel = math.max(1, math.min(#items, (sug.sel and sug.key == (q.kind or "") .. ":" .. (q.query or q.word or "")) and sug.sel or 1))
  sug.key = (q.kind or "") .. ":" .. (q.query or q.word or "")
  for _, r in ipairs(sug.rows) do r:Hide() end
  for i, it in ipairs(items) do
    sug.rows[i] = sug.rows[i] or SugRow(i)
    local r = sug.rows[i]
    r.n = i
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 18); r:SetPoint("RIGHT", -4, 0)
    r.text:SetText((it.mine and S.Hex.LEAF or "") .. it.name)
    r.hint:SetText(it.hint or "")
    r.pick:SetShown(i == sug.sel)
    r:Show()
  end
  sug:SetHeight(8 + #items * 18 + 16)
  local c = f.cursor or { 0, 0, 0, 14 }
  sug:ClearAllPoints()
  sug:SetPoint("TOPLEFT", e, "TOPLEFT", math.min(c[1] or 0, 120), (c[2] or 0) - (c[4] or 14) - 4)
  sug:Show()
end
function B.Suggestions() return sug and sug:IsShown() and sug.items or nil end
function B.SuggestMove(delta)
  if not B.Suggestions() then return end
  sug.sel = (sug.sel - 1 + delta) % #sug.items + 1
  for i, r in ipairs(sug.rows) do r.pick:SetShown(i == sug.sel) end
end
-- take suggestion n (none: the marked one): a kind becomes "!kind: ", a name becomes the tag, with its id remembered on the step
function B.Accept(n)
  local items = B.Suggestions()
  local it = items and items[tonumber(n) or sug.sel]
  local row = StepRow()
  if not (it and row) then return end
  local e = f.eText.edit
  local text, cursor
  if it.kind then
    text, cursor = T.CompleteKind(e:GetText() or "", sug.cursor, sug.q, it.kind)
  else
    T.AddRef(row, sug.q.kind, it.id, it.name)
    text, cursor = T.Complete(e:GetText() or "", sug.cursor, sug.q, it.name)
  end
  HideSuggest()
  f.eText:Put(text, cursor)
  B.Suggest()
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- tabs, rows, the inline form
local function TabButton(k)
  local b = CreateFrame("Button", "OpenGuideBuilderTab" .. k, f.tabbar, "BackdropTemplate")
  b:SetHeight(22)
  S.Panel(b, "card", 10)
  b.t = b:CreateFontString(nil, "OVERLAY", "OpenGuideSmall")
  b.t:SetPoint("LEFT", 8, 0); b.t:SetJustifyH("LEFT"); b.t:SetWordWrap(false)
  b.x = S.IconButton(b, "OpenGuideBuilderTab" .. k .. "X", S.ART.close, 9, "Delete this section", "You choose what happens to its steps.")
  b.x:SetPoint("RIGHT", -2, 0)
  b.x:SetScript("OnClick", function() GF.Safe(B.DeleteSection, b.tab) end)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(self, button)
    if button == "RightButton" or self.tab == State().tab then GF.Safe(B.RenameStart, self.tab) else GF.Safe(B.Tab, self.tab) end
  end)
  S.Tip(b, function() return b.full or "" end, "Click: show its steps. Click again or right click: rename. Drop a step here to move it.")
  return b
end

-- drag a step row: a line shows where it will land; dropped on a tab it moves to that section
local function DragTarget()
  local _, y = GetCursorPosition()
  y = y / (f:GetEffectiveScale() or 1)
  for _, b in ipairs(f.tabs) do
    if b:IsShown() and b:IsMouseOver() then return nil, b.tab end
  end
  local mids = {}
  for k = 1, f.shown do
    local r = f.rows[k]
    mids[k] = ((r:GetTop() or 0) + (r:GetBottom() or 0)) / 2
  end
  return D.DropIndex(mids, y)
end
local function DragStart(r)
  if State().sel or not r.idx then return end
  f.drag = r.idx
  r:SetAlpha(.45)
  f.dragLine:Show()
  f:SetScript("OnUpdate", function()
    local pos = DragTarget()
    if not pos then f.dragLine:Hide(); return end
    local at = f.rows[math.min(pos, f.shown)]
    f.dragLine:ClearAllPoints()
    if pos <= f.shown then f.dragLine:SetPoint("BOTTOMLEFT", at, "TOPLEFT", 0, 0); f.dragLine:SetPoint("BOTTOMRIGHT", at, "TOPRIGHT", 0, 0)
    else f.dragLine:SetPoint("TOPLEFT", at, "BOTTOMLEFT", 0, 0); f.dragLine:SetPoint("TOPRIGHT", at, "BOTTOMRIGHT", 0, 0) end
    f.dragLine:Show()
  end)
end
local function DragStop(r)
  if not f.drag then return end
  local from = f.drag
  f.drag = nil
  f:SetScript("OnUpdate", nil)
  f.dragLine:Hide()
  r:SetAlpha(1)
  local pos, tab = DragTarget()
  if tab then B.MoveToSection(tab, from) elseif pos then B.MoveTo(from, pos) end
end

local TEXT_X = 76
local function RowFrame(k)
  local r = CreateFrame("Button", "OpenGuideBuilderRow" .. k, f.content)
  r:SetWidth(LIST_W)
  r.hl = r:CreateTexture(nil, "HIGHLIGHT")
  r.hl:SetPoint("TOPLEFT", 34, 3); r.hl:SetPoint("BOTTOMRIGHT", 0, 1); S.Fill(r.hl, S.HOVER)
  S.Marks(r)
  r.text = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "body", 14, S.INK, true)
  r.text:SetPoint("TOPLEFT", TEXT_X, -6); r.text:SetWidth(LIST_W - TEXT_X - 10)
  r.text:SetWordWrap(true); r.text:SetJustifyH("LEFT"); r.text:SetJustifyV("TOP"); r.text:SetSpacing(2)
  r.sub = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "note", 12, S.SOFT, true)
  r.sub:SetWidth(LIST_W - TEXT_X - 10); r.sub:SetWordWrap(true); r.sub:SetJustifyH("LEFT")
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r:SetScript("OnClick", function(self, button)
    if not self.idx then return end
    if button == "RightButton" then GF.Safe(B.RowMenu, self.idx) else GF.Safe(B.Select, self.idx) end
  end)
  r:RegisterForDrag("LeftButton")
  r:SetScript("OnDragStart", function(self) GF.Safe(DragStart, self) end)
  r:SetScript("OnDragStop", function(self) GF.Safe(DragStop, self) end)
  S.Tip(r, "Step", "Click: edit. Drag: move. Right click: more.")
  return r
end

-- right click on a step
function B.RowMenu(i)
  local s = State()
  local d = s.draft
  if not (d and d.rows[i]) then return end
  local _, stepOf = D.Compile(d)
  local items = { { text = "Edit", value = "edit", gold = true }, { text = "Duplicate", value = "copy" } }
  local cur, tabs = D.TabOf(d, i)
  local steps = tabs[cur].steps
  if steps[1] ~= i then items[#items + 1] = { text = "Move up", value = "up" } end
  if steps[#steps] ~= i then items[#items + 1] = { text = "Move down", value = "down" } end
  for k, t in ipairs(tabs) do
    local other = t.part ~= tabs[cur].part and D.Parts(d)[t.part]
    if k ~= cur then items[#items + 1] = { text = "Move to: " .. (other and other.name .. (t.name and ", " or "") or "") .. (t.name or other and "" or "Start"), value = { "tab", k } } end
  end
  items[#items + 1] = { text = "Test from here", value = "test" }
  items[#items + 1] = { text = S.Hex.RED .. "Delete|r", value = "delete" }
  Menu(nil, "Step " .. tostring(D.StepNo(d, i) or ""), items, function(v)
    if type(v) == "table" then return B.MoveToSection(v[2], i) end
    if v == "test" then return B.Test(stepOf[i]) end
    if v == "edit" then return B.Select(i) end
    s.sel = i
    if v == "copy" then B.Duplicate() elseif v == "up" then B.Move(-1); State().sel = nil; B.Refresh() elseif v == "down" then B.Move(1); State().sel = nil; B.Refresh() elseif v == "delete" then B.Delete() end
  end, 1, 200)
end

-- deleting a section that has steps asks what to do with them
function B.AskDeleteSection(tab)
  local d = NeedDraft()
  local tabs = D.Tabs(d)
  local t = tabs[tab]
  if not t then return end
  local n = #t.steps
  local items = {}
  for k, o in ipairs(tabs) do
    if k ~= tab and o.part == t.part then items[#items + 1] = { text = ("Move its %d step%s to: %s"):format(n, n == 1 and "" or "s", o.name or "Start"), value = k } end
  end
  items[#items + 1] = { text = (S.Hex.RED .. "Delete its %d step%s too|r"):format(n, n == 1 and "" or "s"), value = "delete" }
  items[#items + 1] = { text = "Cancel", value = false }
  local anchor
  for _, b in ipairs(f and f.tabs or {}) do if b:IsShown() and b.tab == tab then anchor = b end end
  Menu(anchor, ("Delete section \"%s\"?"):format(t.name or "Start"), items, function(v) if v then B.DeleteSection(tab, v) end end, 1, 300)
end

-- rename a section: a box over its tab. part: the part on screen instead, the box lies over its button
function B.RenameStart(tab, part)
  local s = State()
  if tab and tab ~= s.tab then B.Tab(tab) end
  if not (f and f:IsShown()) then return end
  local _, tabs = TabNow()
  local k, list = PartNow()
  if part and not k then return end
  f.eTab.part = part
  f.eTab:Show()
  f.eTab.last = nil
  f.eTab:Set(part and list[k].name or tabs[s.tab].name or "")
  if part then f.eTab:ClearAllPoints(); f.eTab:SetPoint("LEFT", f.tabbar, "LEFT", 3, 0) end
  f.eTab.edit:SetFocus()
  f.eTab.edit:HighlightText()
end

local ADV_H, FORM_H = 324, 108
local AW = LIST_W - 16

-- the theme changed
function B.Repaint()
  if not f then return end
  B.CloseMenu(); HideSuggest()
  if f:IsShown() then B.Refresh() end
end

function B.Create()
  if f then return f end
  f = CreateFrame("Frame", "OpenGuideBuilder", UIParent, "BackdropTemplate")
  f:SetSize(W, H); f:SetPoint("CENTER"); f:SetFrameStrata("MEDIUM"); f:SetToplevel(true)
  f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
  f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
  S.Panel(f, "panel", 14)
  tinsert(UISpecialFrames, "OpenGuideBuilder")
  function f.Unfocus() for _, e in ipairs(edits) do if e:HasFocus() then e:ClearFocus() end end end
  function f.Typing() for _, e in ipairs(edits) do if e:HasFocus() then return true end end return false end
  f:SetScript("OnHide", function() f.Unfocus(); B.CloseMenu(); HideSuggest() end)

  -- header
  f.banner = S.Banner(f, 4, TABS_Y - 8, .6); f.banner.Set(S.MEDIA .. "world", W - 8, .7)
  f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(30, 30); f.icon:SetPoint("TOPLEFT", 11, -9); S.Art(f.icon, S.ART.guide)
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); S.Font(f.title, "title", 17, S.CREAM); f.title:SetPoint("TOPLEFT", 48, -9); f.title:SetText("Guide builder")
  f.help = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.help:SetPoint("TOPLEFT", 48, -28); f.help:SetPoint("RIGHT", -246, 0); f.help:SetJustifyH("LEFT"); f.help:SetWordWrap(false)
  f.close = S.IconButton(f, "OpenGuideBuilderClose", S.ART.close, 14, "Close", "The draft is kept.")
  f.close:SetPoint("TOPRIGHT", -7, -8)
  f.close:SetScript("OnClick", function() f:Hide() end)

  -- toolbar: a step from what the game shows, and record
  f.caps = {}
  local caps = {
    { "Emote", S.ART.emote, function(self) B.EmoteMenu(self) end, "Emote step", "Done when the player does the emote (at your target). Adds a button that does it." },
    { "Item", S.ART.item, function(self) B.ItemMenu(self) end, "Step from your bags", "Have, loot, buy, use or equip an item. Or hold an item on the cursor and click." },
    { "Quest", S.ART.accept, function(self) B.QuestMenu(self) end, "Step from your quest log", "Accept it, do its objectives, or turn it in." },
    { "Target", S.ART.target, B.Target, "Step from your target", "A friendly NPC: talk to it. A mob: kill it." },
    { "Here", S.ART.go, B.Here, "Go here", "A step that is done when the player stands where you stand now." },
  }
  f.caps.Record = Btn(f, "Record", "Record", 74, function() B.Record() end, "Record while you play",
    "Quests you take and turn in, things you buy, quest loot, emotes at an NPC, flights and new zones add steps by themselves.")
  f.caps.Record:SetPoint("TOPRIGHT", -32, -22); f.caps.Record:SetHeight(20)
  local x = -112
  for _, c in ipairs(caps) do
    local b = S.IconButton(f, "OpenGuideBuilder" .. c[1], c[2], 16, c[4], c[5])
    b:SetPoint("TOPRIGHT", x, -21)
    b:SetScript("OnClick", function(self) GF.Safe(c[3], self) end)
    f.caps[c[1]] = b
    x = x - 24
  end
  f.capLabel = f:CreateFontString(nil, "OVERLAY", "OpenGuideFaint")
  S.Font(f.capLabel, "label", 10, S.CREAM)
  f.capLabel:SetPoint("TOPRIGHT", -112, -8); f.capLabel:SetText("add from the game")

  -- the sections, as tabs
  f.tabbar = CreateFrame("Frame", "OpenGuideBuilderTabs", f, "BackdropTemplate")
  f.tabbar:SetPoint("TOPLEFT", PAD, -TABS_Y); f.tabbar:SetPoint("TOPRIGHT", -PAD, -TABS_Y); f.tabbar:SetHeight(28)
  S.Panel(f.tabbar, "plain", 12)
  f.tabbar:EnableMouseWheel(true)
  f.tabbar:SetScript("OnMouseWheel", function(_, d) f.tabOff = math.max(0, (f.tabOff or 0) - d); B.Refresh() end)
  f.tabs = {}
  f.addTab = Btn(f.tabbar, "AddSection", "+", 24, function() B.AddSection() end, "New section", "A section is a chapter of the guide: the tracker shows one at a time.")
  f.addTab:SetPoint("RIGHT", -55, 0)
  f.addPart = Btn(f.tabbar, "AddPart", "+ Part", 50, function() B.AddPart() end, "New part", "For a guide that holds several small ones, like \"Top 15 pets\". Players do parts in any order, each has its own steps and progress.")
  f.addPart:SetPoint("RIGHT", -3, 0)
  f.partBtn = Btn(f.tabbar, "Part", "", 100, function(self) B.PartMenu(f.partBtn) end, "Parts", "Change to another part, add, rename, move or delete one.")
  f.partBtn:SetPoint("LEFT", 3, 0)
  f.tabNext = S.IconButton(f.tabbar, "OpenGuideBuilderTabNext", S.ART.next, 12, "More sections")
  f.tabNext:SetPoint("RIGHT", f.addTab, "LEFT", -1, 0)
  f.tabNext:SetScript("OnClick", function() f.tabOff = (f.tabOff or 0) + 1; B.Refresh() end)
  f.tabPrev = S.IconButton(f.tabbar, "OpenGuideBuilderTabPrev", S.ART.prev, 12, "More sections")
  f.tabPrev:SetPoint("LEFT", 2, 0)
  f.tabPrev:SetScript("OnClick", function() f.tabOff = math.max(0, (f.tabOff or 0) - 1); B.Refresh() end)
  f.eTab = Edit(f.tabbar, "TabName", 170, 22, 60, function(t) if f.eTab.part then B.RenamePart(t) else B.RenameSection(t) end end)
  f.eTab:SetFrameLevel(f.tabbar:GetFrameLevel() + 10)
  f.eTab:Hide()
  f.eTab.edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  f.eTab.edit:HookScript("OnEditFocusLost", function() f.eTab:Hide(); B.Refresh() end)

  -- the steps of the section
  f.well = CreateFrame("Frame", nil, f, "BackdropTemplate")
  f.well:SetPoint("TOPLEFT", PAD, -LIST_Y); f.well:SetPoint("BOTTOMRIGHT", -PAD, FOOT_H + 4)
  f.scroll = CreateFrame("ScrollFrame", "OpenGuideBuilderScroll", f.well, "UIPanelScrollFrameTemplate")
  f.scroll:SetPoint("TOPLEFT", 0, -2); f.scroll:SetPoint("BOTTOMRIGHT", -24, 2)
  f.content = CreateFrame("Frame", nil, f.scroll); f.content:SetSize(LIST_W, 10); f.scroll:SetScrollChild(f.content)
  f.rows = {}
  f.shown = 0
  f.road = S.Road(f.content, 0)
  f.dragLine = f.content:CreateTexture(nil, "OVERLAY"); f.dragLine:SetHeight(2); f.dragLine:SetColorTexture(.776, .227, .133, 1); f.dragLine:Hide()
  -- the placeholder under the last step
  f.add = CreateFrame("Button", "OpenGuideBuilderAddStep", f.content, "BackdropTemplate")
  f.add:SetSize(LIST_W, 30)
  S.Panel(f.add, "done", 10)
  f.add.hl = f.add:CreateTexture(nil, "HIGHLIGHT"); f.add.hl:SetPoint("TOPLEFT", 3, -3); f.add.hl:SetPoint("BOTTOMRIGHT", -3, 3); S.Fill(f.add.hl, S.PICKED)
  f.add.t = f.add:CreateFontString(nil, "OVERLAY", "OpenGuideHead"); f.add.t:SetPoint("CENTER"); f.add.t:SetText("+  Add step")
  f.add:SetScript("OnClick", function() GF.Safe(B.AddStep) end)
  f.tips = f.content:CreateFontString(nil, "OVERLAY", "OpenGuideFaint")
  f.tips:SetWidth(LIST_W - 20); f.tips:SetJustifyH("LEFT"); f.tips:SetSpacing(3)
  S.Painted(f.tips, function() f.tips:SetText("Click a step to edit it, drag it to move it, right click it for more.\nIn a step's text, type " .. S.Hex.QUEST .. "!|r to name a quest, an item, an NPC ... : pick it from the list and the step fills itself in.\nThe icons on top add a step from your target, quest log or bags. Record adds steps while you play.") end)

  -- the form: the step row in edit mode
  local form = CreateFrame("Frame", "OpenGuideBuilderForm", f.content, "BackdropTemplate")
  f.form = form
  form:SetWidth(LIST_W)
  S.Panel(form, "current", 10)
  form:EnableMouse(true)
  form.no = form:CreateFontString(nil, "OVERLAY", "OpenGuideSmall"); form.no:SetPoint("TOPLEFT", 9, -48); form.no:SetWidth(42); form.no:SetJustifyH("CENTER")
  f.actBtn = CreateFrame("Button", "OpenGuideBuilderAction", form, "BackdropTemplate")
  f.actBtn:SetSize(36, 36); f.actBtn:SetPoint("TOPLEFT", 12, -8)
  S.Panel(f.actBtn, "button", 10)
  f.actBtn.icon = f.actBtn:CreateTexture(nil, "ARTWORK"); f.actBtn.icon:SetSize(20, 20); f.actBtn.icon:SetPoint("CENTER", 0, 1)
  f.actBtn.arrow = f.actBtn:CreateTexture(nil, "OVERLAY"); f.actBtn.arrow:SetSize(10, 10); f.actBtn.arrow:SetPoint("BOTTOMRIGHT", -2, 1); S.Art(f.actBtn.arrow, S.ART.down)
  f.actBtn:SetScript("OnClick", function(self) GF.Safe(B.ActionMenu, self) end)
  S.Tip(f.actBtn, function() return "Kind of step: " .. (f.actBtn.label or "") end, "Click to change it: buy, kill, talk, accept, turn in, loot, use, emote, go ...")
  f.eText = Edit(form, "Text", LIST_W - TEXT_X - 8, 50, G.MAX_TEXT, function(t) B.TagText(t) end, true)
  f.eText:SetPoint("TOPLEFT", TEXT_X, -8)
  -- put a text in the box and the cursor at `cursor`, also while the player types in it (a picked suggestion)
  function f.eText:Put(text, cursor)
    self.last = nil
    self.edit:SetText(text)
    if self.edit.SetCursorPosition then self.edit:SetCursorPosition(cursor or #text) end
  end
  local te = f.eText.edit
  -- Up / Down choose in the list; in a text of several lines they would also move the caret away from the tag: it is put back
  te:SetScript("OnKeyDown", function(self, key)
    f.pin = nil
    if not B.Suggestions() then return end
    if key == "DOWN" or key == "UP" then
      f.pin = self:GetCursorPosition()
      B.SuggestMove(key == "DOWN" and 1 or -1)
    end
  end)
  te:SetScript("OnEnterPressed", function(self) if B.Suggestions() then GF.Safe(B.Accept) else self:ClearFocus(); GF.Safe(B.Done) end end)
  te:SetScript("OnTabPressed", function() if B.Suggestions() then GF.Safe(B.Accept) end end)
  te:SetScript("OnEscapePressed", function(self) if B.Suggestions() then HideSuggest() else self:ClearFocus() end end)
  te:SetScript("OnCursorChanged", function(self, x, y, w, h)
    if f.pin then
      if self:GetCursorPosition() ~= f.pin and self.SetCursorPosition then self:SetCursorPosition(f.pin) end
      return
    end
    f.cursor = { x, y, w, h }
    if te:HasFocus() then GF.Safe(B.Suggest) end
  end)
  te:HookScript("OnTextChanged", function() if te:HasFocus() then GF.Safe(B.Suggest) end end)
  te:HookScript("OnEditFocusLost", function() if not (sug and sug:IsShown() and sug:IsMouseOver()) then HideSuggest() end end)
  f.formHint = Label(form, "", TEXT_X + 2, -62, "OpenGuideFaint"); f.formHint:SetWidth(LIST_W - TEXT_X - 10); f.formHint:SetWordWrap(false)
  f.advBtn = Btn(form, "Advanced", "More", 58, function() B.Advanced() end, "Advanced", "Spot, what finishes the step, its button, note, who it is about, icon.")
  f.advBtn:SetPoint("TOPLEFT", TEXT_X, -80); f.advBtn:SetHeight(20)
  f.spotBtn = Btn(form, "SpotHere", "Spot", 78, B.MapSpot, "Spot on the map", "Opens the world map: click where the arrow should point the player. \"My spot\" on the map = where you stand.")
  f.spotBtn:SetPoint("LEFT", f.advBtn, "RIGHT", 4, 0); f.spotBtn:SetHeight(20)
  f.spotBtn.t:SetWordWrap(false)
  f.spotMaxW = LIST_W - TEXT_X - 58 - 4 - 8 - 54 - 4 - 54 - 10   -- up to the Delete button
  f.doneBtn = Btn(form, "Done", "Done", 54, function() B.Done() end, "Done", "Closes the form (Enter in the text does the same).")
  f.doneBtn:SetPoint("TOPRIGHT", -8, -80); f.doneBtn:SetHeight(20)
  f.delBtn = Btn(form, "Delete", "Delete", 54, B.Delete, "Delete this step")
  f.delBtn:SetPoint("RIGHT", f.doneBtn, "LEFT", -4, 0); f.delBtn:SetHeight(20)

  -- advanced
  local e = CreateFrame("Frame", nil, form)
  f.adv = e
  e:SetPoint("TOPLEFT", 8, -FORM_H); e:SetSize(AW, ADV_H)
  local X = 44
  Label(e, "Note", 0, -6)
  f.eNote = Edit(e, "NoteBox", AW - X, 22, G.MAX_TEXT, function(t) B.Set("note", t) end); f.eNote:SetPoint("TOPLEFT", X, 0)
  S.Tip(f.eNote, "Note", "A small grey line under the step: a tip or a warning.")
  Label(e, "Spot", 0, -32)
  f.spot = Label(e, "", X + 2, -32, "OpenGuideSmall"); f.spot:SetWidth(144); f.spot:SetWordWrap(false)
  f.atMap = Btn(e, "AtMap", "Map", 40, B.MapSpot, "Spot on the map", "Opens the world map: click the spot."); f.atMap:SetPoint("TOPLEFT", X + 150, -26)
  f.atHere = Btn(e, "AtHere", "Here", 40, B.SetAt, "Set the spot", "Where you stand now. The arrow points the player there."); f.atHere:SetPoint("LEFT", f.atMap, "RIGHT", 4, 0)
  f.atClear = Btn(e, "AtClear", "None", 40, B.ClearAt, "No spot"); f.atClear:SetPoint("LEFT", f.atHere, "RIGHT", 4, 0)
  f.rLabel = Label(e, "Size", X + 284, -32)
  f.eR = Edit(e, "Radius", 40, 22, 6, function(t) B.Set("r", t) end); f.eR:SetPoint("TOPLEFT", X + 310, -26)
  S.Tip(f.eR, "Size of the spot", "How close counts as there, in map percent (empty = 1.2). Only for Go to a spot steps.")
  Label(e, "Icon", 0, -58)
  f.iconBtn = Btn(e, "Icon", "auto", 70, function(self) B.IconMenu(self) end, "Icon", "auto picks one from what finishes the step."); f.iconBtn:SetPoint("TOPLEFT", X, -52)
  Label(e, "Button", 126, -58)
  f.eBtn = Edit(e, "Btn", 84, 22, 14, function(t) B.Set("btn", t) end); f.eBtn:SetPoint("TOPLEFT", 170, -52)
  S.Tip(f.eBtn, "Button label", "The word on the step's button (\"Cheer\"). Needs a macro.")
  f.eMacro = Edit(e, "Macro", AW - 260, 36, 200, function(t) B.Set("macro", t) end, "lines"); f.eMacro:SetPoint("TOPLEFT", 260, -52)
  S.Tip(f.eMacro, "Macro", "What the button runs, one command a line, 4 at most. Only /target, /targetexact and emotes:\n/cheer /chicken /wave /hello /bow /salute /thank /point /dance /cry /laugh /kneel /sit /stand")
  Label(e, "label + macro", 170, -78, "OpenGuideFaint")

  f.goalBar = CreateFrame("Frame", nil, e, "BackdropTemplate")
  f.goalBar:SetPoint("TOPLEFT", 0, -96); f.goalBar:SetSize(AW, 102)
  S.Panel(f.goalBar, "card", 12)
  local gb = f.goalBar
  Label(gb, "Done when", 8, -10)
  f.goalTabs = {}
  for k = 1, G.MAX_GOALS do
    local b = Btn(gb, "Goal" .. k, tostring(k), 22, function() B.GoalSelect(k) end)
    b:SetPoint("TOPLEFT", 74 + (k - 1) * 23, -5)
    f.goalTabs[k] = b
  end
  f.goalAdd = Btn(gb, "GoalAdd", "+ goal", 48, function(self) B.GoalMenu(self) end, "One more goal", "A step can have up to 8; it is done when all of them are.")
  f.goalDel = Btn(gb, "GoalDelete", "- goal", 48, B.GoalDelete, "Remove this goal")
  f.goalDel:SetPoint("TOPRIGHT", -6, -5); f.goalAdd:SetPoint("RIGHT", f.goalDel, "LEFT", -3, 0)
  f.typeBtn = Btn(gb, "Type", "", 100, function(self) B.TypeMenu(self) end, "What finishes the step")
  f.typeBtn:SetPoint("TOPLEFT", 6, -31)
  f.fields = {}
  for k = 1, 3 do
    local fd = { label = Label(gb, "", 0, 0) }
    fd.box = Edit(gb, "Field" .. k, 46, 22, 24, function(t) if fd.key then B.Field(fd.key, t) end end)
    f.fields[k] = fd
  end
  f.stateBtn = Btn(gb, "State", "Accept", 70, B.NextState, "Which moment of the quest")
  f.hint = Label(gb, "", 8, -58, "OpenGuideFaint"); f.hint:SetWidth(AW - 16); f.hint:SetWordWrap(false)
  f.gNameLabel = Label(gb, "Name", 8, -79)
  f.eGoalName = Edit(gb, "GoalName", 130, 22, 80, function(t) B.Field("name", t) end); f.eGoalName:SetPoint("TOPLEFT", 44, -73)
  S.Tip(f.eGoalName, "Name of the goal", "What its line on the step card says (\"Kobold Vermin\"). Empty: the game's own name.")
  f.gActLabel = Label(gb, "Marker", 182, -79)
  f.eGoalAct = Edit(gb, "GoalAct", AW - 228 - 6, 22, G.MAX_ACT, function(t) B.Field("act", t) end); f.eGoalAct:SetPoint("TOPLEFT", 228, -73)
  S.Tip(f.eGoalAct, "Marker text", "The line over the NPC's nameplate for this goal (\"Kill for {q:Echo Ridge}\"). Empty: made from the goal.")

  Label(e, "About", 0, -208)
  Label(e, "id", X + 4, -208, "OpenGuideFaint"); Label(e, "name", X + 66, -208, "OpenGuideFaint"); Label(e, "marker text", X + 212, -208, "OpenGuideFaint")
  f.fromTarget = Btn(e, "FromTarget", "Target", 52, B.TargetFromUnit, "From your target", "Your target becomes the step's NPC (friendly) or mob (hostile).")
  f.fromTarget:SetPoint("TOPRIGHT", 0, -200); f.fromTarget:SetHeight(18)
  f.targets = {}
  local names = { npc = "NPC", mob = "Mob", object = "Object", item = "Item" }
  for i, kind in ipairs(G.TARGETS) do
    local y = -224 - (i - 1) * 24
    local t = {}
    Label(e, names[kind], 0, y - 6, "OpenGuideSmall")
    t.id = Edit(e, "T" .. kind .. "Id", 58, 22, 9, function(v) B.SetTarget(kind, "id", v) end); t.id:SetPoint("TOPLEFT", X, y)
    t.name = Edit(e, "T" .. kind .. "Name", 142, 22, 80, function(v) B.SetTarget(kind, "name", v) end); t.name:SetPoint("TOPLEFT", X + 62, y)
    t.act = Edit(e, "T" .. kind .. "Act", AW - X - 208, 22, G.MAX_ACT, function(v) B.SetTarget(kind, "act", v) end); t.act:SetPoint("TOPLEFT", X + 208, y)
    f.targets[kind] = t
  end

  -- bottom: the guide itself, and what to do with it
  f.foot = CreateFrame("Frame", nil, f, "BackdropTemplate")
  f.foot:SetPoint("BOTTOMLEFT", PAD, PAD); f.foot:SetPoint("BOTTOMRIGHT", -PAD, PAD); f.foot:SetHeight(FOOT_H - PAD)
  S.Panel(f.foot, "done", 12)
  local ft, FW = f.foot, CW
  Label(ft, "Title", 8, -11)
  f.eTitle = Edit(ft, "Title", 222, 22, G.MAX_TITLE, function(t) B.Head("title", t) end); f.eTitle:SetPoint("TOPLEFT", 44, -6)
  Label(ft, "For", 272, -11)
  f.faction = Btn(ft, "Faction", "Both", 66, B.NextFaction, "Who can follow it", "Both factions, Alliance only or Horde only."); f.faction:SetPoint("TOPLEFT", 294, -6)
  Label(ft, "Level", 366, -11)
  f.eLevel = Edit(ft, "Level", FW - 400 - 8, 22, 3, function(t) B.Head("minLevel", t) end); f.eLevel:SetPoint("TOPLEFT", 400, -6)
  Label(ft, "By", 8, -37)
  f.eAuthor = Edit(ft, "Author", 120, 22, 60, function(t) B.Head("author", t) end); f.eAuthor:SetPoint("TOPLEFT", 44, -32)
  Label(ft, "Tags", 170, -37)
  f.eTags = Edit(ft, "Tags", FW - 200 - 8, 22, 260, function(t) B.Head("tags", t) end); f.eTags:SetPoint("TOPLEFT", 200, -32)
  S.Tip(f.eTags, "Tags", "Words to find the guide by, with commas: pet, alliance, westfall")
  Label(ft, "About", 8, -63)
  f.eDesc = Edit(ft, "Desc", FW - 44 - 8, 22, 600, function(t) B.Head("desc", t) end); f.eDesc:SetPoint("TOPLEFT", 44, -58)
  Label(ft, "Video", 8, -89)
  f.eVideo = Edit(ft, "Video", FW - 44 - 8, 22, 300, function(t) B.Head("video", t) end); f.eVideo:SetPoint("TOPLEFT", 44, -84)
  S.Tip(f.eVideo, "Video", "A YouTube or Facebook Reel link that shows the guide. Paste it with Ctrl+V. Players copy it from the guide list.")
  f.test = Btn(ft, "Test", "Test", 56, function() B.Test() end, "Test", "Runs the guide as it is now in the tracker, from the step being edited (else the section's first). Your own guide comes back when the test ends.")
  f.test:SetPoint("BOTTOMLEFT", 8, 8)
  f.stop = Btn(ft, "StopTest", "Stop test", 66, B.StopTest, "Stop the test"); f.stop:SetPoint("LEFT", f.test, "RIGHT", 4, 0)
  f.new = Btn(ft, "New", "New", 46, function() B.New() end, "New guide", "Starts an empty guide."); f.new:SetPoint("BOTTOMRIGHT", -8, 8)
  f.export = Btn(ft, "Export", "Export", 58, B.Export, "Export", "The guide as a share code to copy."); f.export:SetPoint("RIGHT", f.new, "LEFT", -4, 0)
  f.save = Btn(ft, "Save", "Save", 62, B.Save, "Save", "Keeps the guide in your list (/og), where you can start, edit or export it."); f.save:SetPoint("RIGHT", f.export, "LEFT", -4, 0)
  S.Font(f.save.t, "label", 13, { 1, 1, 1 })
  f.status = ft:CreateFontString(nil, "OVERLAY", "OpenGuideSmall")
  f.status:SetPoint("LEFT", f.stop, "RIGHT", 8, 0); f.status:SetPoint("RIGHT", f.save, "LEFT", -8, 0); f.status:SetJustifyH("LEFT"); f.status:SetWordWrap(false)

  f:SetScript("OnShow", function() B.Refresh() end)
  f:Hide()
  return f
end

-- a step that is still being written: what it waits for, in the builder's words (the validator's "buy needs id" is still the
-- reason Save refuses it)
local WANTS = { quest = "!quest:", objective = "!quest:", kill = "!mob:", talk = "!npc:", target = "!npc:", friendly = "!mob:", item = "!item:", loot = "!item:", buy = "!item:",
  use = "!item:", equip = "!item:", interact = "!object:", learn = "!spell:", cast = "!spell:", aura = "!spell:" }
local function Wording(row, err)
  local goal = row.goals and row.goals[1]
  if err and row.fill and goal and WANTS[goal.type] and err:find("needs") then
    return S.Hex.WARN .. "type " .. WANTS[goal.type] .. " and pick from the list to say which|r"
  elseif err and err:find("text missing") then return S.Hex.WARN .. "write what the player has to do|r" end
  return err and (S.Hex.RED .. "! " .. err .. "|r") or nil
end

-- the small grey line of a row: what finishes it and where
local function SubLine(row, err, open)
  if err then return Wording(row, err) end
  if open then return S.Hex.WARN .. "pick a suggestion for !" .. open .. " (or remove the tag)|r" end
  local parts = {}
  for k, goal in ipairs(row.goals or {}) do if k <= 3 then parts[#parts + 1] = D.GoalText(goal) end end
  if row.goals and #row.goals > 3 then parts[#parts + 1] = "+" .. (#row.goals - 3) end
  if row.at then parts[#parts + 1] = SpotText(row.at) end
  local line = table.concat(parts, "  -  ")
  if row.note and row.note ~= "" then line = G.Render((row.note:gsub("|", "")), S.light) .. (line ~= "" and "\n" or "") .. line end
  return line
end

function B.Refresh(keepScroll)
  if not f or not f:IsShown() then return end
  local s = State()
  local d = s.draft
  if not d then d = NeedDraft() end
  if s.sel and not (d.rows[s.sel] and d.rows[s.sel].kind == "step") then s.sel = nil end
  local errs, nErr = D.Errors(d)
  local g, stepOf = D.Compile(d)
  local testing = B.Testing()
  local cur, tabs = TabNow()
  if s.sel then cur = D.TabOf(d, s.sel); s.tab = cur end
  local tab = tabs[cur]
  -- a box the player is typing in is never refilled; so when the boxes come to show something else (another guide, row, goal or
  -- kind of goal), typing ends first: the box would otherwise keep the old text and write it into the new place
  do
    local row = s.sel and d.rows[s.sel]
    local goal = row and row.goals and row.goals[s.goal or 1]
    local key = table.concat({ tostring(d.id), tostring(s.sel), tostring(row), tostring(s.goal), goal and goal.type or "", tostring(cur) }, ":")
    if f.shows ~= key then
      f.shows = key
      -- (naming a section is typing too, and it moves rows: that box keeps its focus)
      if not (f.eTab.edit:HasFocus() and not s.sel) then f.Unfocus() end
      HideSuggest()
    end
  end

  -- header
  local saved = GF.Library.Saved(d.id)
  f.title:SetText("Guide builder" .. (s.dirty and "  |cff9d9d9d(not saved)|r" or (saved and "  |cff5fd35f(saved)|r" or "")))
  f.help:SetText((s.record and "|cffff5555Recording|r  " or "") .. ((d.title and d.title ~= "") and d.title or "|cff9d9d9dno title yet (set it at the bottom)|r"))
  local rb = f.caps.Record
  rb:SetText(s.record and "Recording" or "Record")
  if s.record then rb:SetBackdropColor(.35, .06, .06, .95); rb.t:SetTextColor(1, .4, .4) else S.Tint(rb, "button"); rb.t:SetTextColor(S.GOLD[1], S.GOLD[2], S.GOLD[3]) end

  -- tabs: as many as fit, the current one always among them
  -- of a guide with parts only the tabs of the part on screen, after a button with its name
  local pk, plist = PartNow()
  local all, partW = tabs, 0
  tabs = {}
  for k, t in ipairs(all) do if t.part == pk then t.n = k; tabs[#tabs + 1] = t; if k == cur then cur = #tabs end end end
  f.partBtn:SetShown(pk ~= nil)
  if pk then
    local p, bad = plist[pk], false
    for _, q in ipairs(plist) do bad = bad or errs[q.row] ~= nil end
    f.tabMeasure = f.tabMeasure or f.tabbar:CreateFontString(nil, "OVERLAY", "OpenGuideSmall")
    local label = (bad and S.Hex.RED .. "! |r" or "") .. ("%d/%d  %s"):format(pk, #plist, p.name)
    f.tabMeasure:SetText(label); f.tabMeasure:Hide()
    partW = math.max(70, math.min(180, (f.tabMeasure:GetStringWidth() or 40) + 26))
    f.partBtn:SetWidth(partW)
    f.partBtn.t:SetWidth(partW - 16); f.partBtn.t:SetWordWrap(false)
    f.partBtn:SetText(label)
    partW = partW + 4
  end
  local room = CW - 30 - 6 - 52 - partW
  local widths, need = {}, 0
  for k, t in ipairs(tabs) do
    f.tabMeasure = f.tabMeasure or f.tabbar:CreateFontString(nil, "OVERLAY", "OpenGuideSmall")
    f.tabMeasure:SetText(t.name or "Start"); f.tabMeasure:Hide()
    widths[k] = math.max(50, math.min(150, (f.tabMeasure:GetStringWidth() or 40) + 30))
    need = need + widths[k] + 2
  end
  local over = need > room
  if over then room = room - 36 end
  local off = over and math.max(0, math.min(#tabs - 1, f.tabOff or 0)) or 0
  if over then
    if cur <= off then off = cur - 1 end
    while true do -- move right until the current tab fits
      local used, last = 0, off
      for k = off + 1, #tabs do if used + widths[k] + 2 > room then break end; used = used + widths[k] + 2; last = k end
      if cur <= last or off >= cur - 1 then break end
      off = off + 1
    end
  end
  f.tabOff = off
  for _, b in ipairs(f.tabs) do b:Hide() end
  local left = partW + (over and 20 or 3)
  f.tabPrev:ClearAllPoints(); f.tabPrev:SetPoint("LEFT", partW + 2, 0)
  local x, n, lastShown = left, 0, off
  for k = off + 1, #tabs do
    if x + widths[k] > room + left and n > 0 then break end
    n = n + 1
    f.tabs[n] = f.tabs[n] or TabButton(n)
    local b, t = f.tabs[n], tabs[k]
    b.tab, b.full = t.n, (t.name or "Start") .. ("  (%d step%s)"):format(#t.steps, #t.steps == 1 and "" or "s")
    b:SetWidth(widths[k])
    b:ClearAllPoints(); b:SetPoint("LEFT", x, 0)
    b.t:SetWidth(widths[k] - 26)
    local bad = false
    for _, i in ipairs(t.steps) do bad = bad or errs[i] ~= nil end
    if t.row > 0 and errs[t.row] then bad = true end
    b.t:SetText((bad and S.Hex.RED .. "! |r" or "") .. ((t.name and t.name ~= "") and t.name or (k == cur and "|cffcfd8cf" or S.Hex.FAINT) .. "Start|r")) -- the current tab is dark in both themes
    S.Tint(b, k == cur and "bar" or "card")
    if k == cur then b.t:SetTextColor(S.CREAM[1], S.CREAM[2], S.CREAM[3]) else b.t:SetTextColor(S.INK[1], S.INK[2], S.INK[3]) end
    b.x:SetShown(#tabs > 1 or not pk and (#t.steps > 0 or t.row > 0))
    b:Show()
    if k == cur and f.eTab:IsShown() and not f.eTab.part then f.eTab:ClearAllPoints(); f.eTab:SetPoint("LEFT", f.tabbar, "LEFT", math.min(x, CW - 210), 0) end
    x = x + widths[k] + 2
    lastShown = k
  end
  f.tabPrev:SetShown(over); f.tabNext:SetShown(over)
  f.tabPrev:SetEnabled(off > 0); f.tabNext:SetEnabled(lastShown < #tabs)

  -- the rows of the section, the form in place of the step being edited, the placeholder
  -- (the form is never hidden while it stays in use: hiding an edit box takes the keyboard away from it)
  for _, r in ipairs(f.rows) do r:Hide() end
  if not s.sel then f.form:Hide() end
  local y, shown, selTop, selBottom = 0, 0, nil, nil
  for _, i in ipairs(tab.steps) do
    local row = d.rows[i]
    if s.sel == i then
      local h = FORM_H + (s.adv and ADV_H + 8 or 0)
      f.form:ClearAllPoints(); f.form:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, y)
      f.form:SetHeight(h)
      f.form:Show()
      selTop, selBottom = -y, -y + h
      y = y - h - S.STEP_GAP
    else
      shown = shown + 1
      f.rows[shown] = f.rows[shown] or RowFrame(shown)
      local r = f.rows[shown]
      r.idx = i
      r:SetAlpha(1)
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, y)
      S.Mark(r, D.StepNo(d, i), g.steps[stepOf[i]], false, false)
      if errs[i] then r.disc:SetVertexColor(1, .45, .38) end -- this step has a mistake
      S.SetText(r.text, (row.text and row.text ~= "") and G.Render((row.text:gsub("|", "")), S.light) or S.Hex.FAINT .. "(no text)|r")
      local sub = SubLine(row, errs[i], row.open)
      S.SetText(r.sub, sub)
      local th = r.text:GetStringHeight() or 12
      local h = 7 + th + 8
      if sub ~= "" then
        r.sub:ClearAllPoints(); r.sub:SetPoint("TOPLEFT", TEXT_X, -7 - th - 3)
        r.sub:Show()
        h = h + 3 + (r.sub:GetStringHeight() or 10)
      else r.sub:Hide() end
      r:SetHeight(math.max(32, h - 4))
      r:Show()
      y = y - r:GetHeight() - S.STEP_GAP
    end
  end
  f.shown = shown
  f.road.Set(0, -y)
  f.add:ClearAllPoints(); f.add:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, y)
  local addTop = -y
  y = y - 32
  f.tips:SetShown(#tab.steps < 3)
  if #tab.steps < 3 then
    f.tips:ClearAllPoints(); f.tips:SetPoint("TOPLEFT", f.content, "TOPLEFT", 10, y - 8)
    y = y - 8 - (f.tips:GetStringHeight() or 40) - 4
  end
  f.content:SetHeight(math.max(10, -y))
  local view = f.scroll:GetHeight() or 300
  local sb = _G["OpenGuideBuilderScrollScrollBar"]
  if sb then sb:SetShown(-y > view + 1) end
  if not keepScroll then
    local now = f.scroll:GetVerticalScroll() or 0
    local max = math.max(0, -y - view)
    if B.scrollEnd then f.scroll:SetVerticalScroll(max)
    elseif B.scrollTo and selTop then
      if selTop < now then f.scroll:SetVerticalScroll(math.max(0, selTop - 4))
      elseif selBottom > now + view then f.scroll:SetVerticalScroll(math.min(max, math.max(0, math.min(selTop - 4, selBottom - view + 4)))) end
    elseif now > max then f.scroll:SetVerticalScroll(max) end
  end
  B.scrollTo, B.scrollEnd = nil, nil

  -- the form
  local row = s.sel and d.rows[s.sel]
  if row then
    local refs = T.RowRefs(row)
    f.form.no:SetText(D.StepNo(d, s.sel))
    local action = T.ACTION[T.ActionOf(row)]
    f.actBtn.label = action.label
    S.Glyph(f.actBtn.icon, row.icon or action.icon or G.Icon(g.steps[stepOf[s.sel]]))
    f.eText:Set(T.ToEdit(row.text, refs))
    local hint
    if errs[s.sel] then hint = Wording(row, errs[s.sel])
    elseif row.open then hint = S.Hex.WARN .. "pick a suggestion for !" .. row.open .. " (or remove the tag)|r"
    else hint = action.label .. ".  Type " .. S.Hex.QUEST .. "!|r for a tag: !quest !item !npc !mob !object !zone !spell" end
    f.formHint:SetText(hint)
    f.advBtn:SetText(s.adv and "Less" or "More")
    -- the Spot button says where the spot is: the pin + "Westfall 42.3, 66.1"
    f.spotBtn:SetText((GF.MapPick and GF.MapPick.Icon(14) or "") .. " " .. SpotText(row.at, true))
    f.spotBtn.t:SetWidth(0)
    local w = math.floor((f.spotBtn.t:GetStringWidth() or 60) + 22)
    w = math.max(78, math.min(f.spotMaxW, w))
    f.spotBtn:SetWidth(w); f.spotBtn.t:SetWidth(w - 12)
    f.adv:SetShown(s.adv and true or false)
    f.eNote:Set(row.note); f.eBtn:Set(row.btn); f.eMacro:Set(row.macro)
    f.spot:SetText(SpotText(row.at))
    f.atClear:SetEnabled(row.at and true or false)
    f.eR:Set(row.at and row.at.r); f.eR:SetShown(row.at and true or false); f.rLabel:SetShown(row.at and true or false)
    f.iconBtn:SetText(row.icon or "auto")
    for _, kind in ipairs(G.TARGETS) do
      local t, box = row[kind] or {}, f.targets[kind]
      box.id:Set(t.id); box.name:Set(t.name); box.act:Set(t.act)
    end
    local goals = row.goals or {}
    local k = math.max(1, math.min(s.goal or 1, math.max(1, #goals)))
    s.goal = k
    local goal = goals[k]
    for i, b in ipairs(f.goalTabs) do
      b:SetShown(i <= #goals and #goals > 1)
      if i == k then b:SetBackdropColor(.776, .227, .133, 1); b.t:SetTextColor(1, 1, 1) else S.Tint(b, "button"); b.t:SetTextColor(S.GOLD[1], S.GOLD[2], S.GOLD[3]) end
    end
    f.goalDel:SetShown(#goals > 0)
    f.goalAdd:SetEnabled(#goals < G.MAX_GOALS)
    local t = goal and goal.type or "manual"
    f.typeBtn:SetText(D.LABEL[t] or t)
    f.hint:SetText(D.HINT[t] or "")
    local fx, fn = 112, 0
    f.stateBtn:Hide()
    for _, def in ipairs(D.FIELDS[t] or {}) do
      if def[3] == "state" then
        f.stateBtn:ClearAllPoints(); f.stateBtn:SetPoint("TOPLEFT", fx, -31); f.stateBtn:Show()
        f.stateBtn:SetText(D.STATE_LABEL[goal.state] or "?")
        fx = fx + 76
      else
        fn = fn + 1
        local fd = f.fields[fn]
        fd.key = def[1]
        fd.label:ClearAllPoints(); fd.label:SetPoint("TOPLEFT", fx, -37)
        fd.label:SetText((def.need and "" or S.Hex.FAINT) .. def[2])
        local lw = (fd.label:GetStringWidth() or 40) + 4
        local bw = def[3] == "token" and 70 or 46
        fd.box:ClearAllPoints(); fd.box:SetPoint("TOPLEFT", fx + lw, -31)
        fd.box:SetWidth(bw)
        fd.box:Set(goal and goal[def[1]])
        fd.label:Show(); fd.box:Show()
        fx = fx + lw + bw + 6
      end
    end
    -- (boxes in use are never hidden and shown again: that would end the typing in them)
    for k = fn + 1, #f.fields do local fd = f.fields[k]; fd.box:Hide(); fd.label:Hide(); fd.key = nil end
    local named = goal and not G.NO_GOAL[t]
    f.eGoalName:SetShown(named); f.eGoalAct:SetShown(named); f.gNameLabel:SetShown(named); f.gActLabel:SetShown(named)
    if named then f.eGoalName:Set(goal.name); f.eGoalAct:Set(goal.act) end
  end

  -- bottom
  f.eTitle:Set(d.title); f.eDesc:Set(d.desc); f.eVideo:Set(d.video); f.eTags:Set(D.TagText(d)); f.eLevel:Set(d.minLevel); f.eAuthor:Set(d.author)
  f.faction:SetText(d.faction == "Alliance" and "Alliance" or d.faction == "Horde" and "Horde" or "Both")
  f.stop:SetShown(testing)
  f.test:SetText(testing and "Retest" or "Test")
  local status
  if s.msg then status = (s.bad and S.Hex.RED or S.Hex.LEAF) .. s.msg .. "|r"
  elseif nErr > 0 then
    local _, err = D.Check(d)
    status = S.Hex.WARN .. nErr .. " to fix:|r " .. tostring(err)
  else
    local _, steps = D.Numbers(d)
    status = (S.Hex.FAINT .. "%d steps%s|r"):format(steps, testing and ", test running" or "")
  end
  f.status:SetText(status)
end

function B.Show()
  B.Create()
  NeedDraft()
  LoadData()
  if f:IsShown() then B.Refresh() else f:Show() end
end
function B.Toggle() B.Create(); if f:IsShown() then f:Hide() else B.Show() end end

-- at login: a reminder that record is still on
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  if State().record then
    rec.st = { map = Try(function() return (Env.pos()) end) }
    Snapshot()
    rec.bags, rec.quiet = nil, GetTime() + 6
    GF.Print("the guide builder is still recording (/og build record off)")
  end
end)

-- ---------------------------------------------------------------------------------------------------------------------------
-- /og build ...  : every button as a typed command
B.HELP = { "/og build  -  open the guide builder", "new [title] | edit <guide id> | save | export | test [step] | stop",
  "parts: part [name] | gopart <n> | partname <name> | partup | partdown | delpart",
  "sections: tab <n> | section [name] | rename <name> | delsection [n] [<move to n> | delete]",
  "steps: add | step <n> (open it) | done | up | down | copy | delete | move <step> <position> | tosection <n>",
  "from the game: here | target | quest <id> [accept|objective|complete|turnin] [n] | item <id> [item|loot|buy|use|equip] [count] | emote <name> | note <text> | record [on|off]",
  "the open step: action <kind> | text <text with !tags> | accept [n] (a suggestion) | more | note= | icon | btn | macro | r <value> | spot | map (pick it on the world map) | mapclick <x> <y> | mapclick right | nospot",
  "its advanced data: type <done type> | field <name> <value> | goal add <type> | goal del | goal <n> | npc|mob|object|item= id|name|act <value>",
  "the guide: title | author | about | video <link> | tags | faction | level <value>" }

function B.Command(raw)
  raw = strtrim(raw or "")
  local cmd, rest = raw:match("^(%S*)%s*(.*)$")
  cmd = (cmd or ""):lower()
  local force = cmd:sub(-1) == "!"
  if force then cmd = cmd:sub(1, -2) end
  local a, more = rest:match("^(%S*)%s*(.*)$")
  if cmd == "" then return B.Toggle()
  elseif cmd == "help" then for _, line in ipairs(B.HELP) do GF.Print(line) end
  elseif cmd == "new" then B.New(rest ~= "" and rest or nil, force)
  elseif cmd == "edit" then B.Edit(rest, force)
  elseif cmd == "save" then B.Save()
  elseif cmd == "export" then B.Export()
  elseif cmd == "test" then B.Test(tonumber(rest))
  elseif cmd == "stop" or cmd == "stoptest" then B.StopTest()
  elseif cmd == "close" then if f then f:Hide() end
  elseif cmd == "here" then B.Here()
  elseif cmd == "target" then B.Target()
  elseif cmd == "quest" then
    if a == "" then B.Show(); return B.QuestMenu(f.caps.Quest) end
    local state, index = more:match("^(%S*)%s*(%d*)$")
    B.Quest(a, state, index)
  elseif cmd == "item" then
    if a == "" and not CursorItem() then B.Show(); return B.ItemMenu(f.caps.Item) end
    local mode, count = more:match("^(%S*)%s*(%d*)$")
    B.Item(a, mode, count)
  elseif cmd == "emote" then
    if a == "" then B.Show(); return B.EmoteMenu(f.caps.Emote) end
    B.Emote(a)
  elseif cmd == "note" then B.Note(rest ~= "" and rest or nil)
  elseif cmd == "section" or cmd == "addsection" then B.AddSection(rest)
  elseif cmd == "tab" then B.Tab(a)
  elseif cmd == "part" then B.AddPart(rest)
  elseif cmd == "gopart" then B.Part(a)
  elseif cmd == "partname" then B.RenamePart(rest)
  elseif cmd == "partup" then B.MovePart(-1)
  elseif cmd == "partdown" then B.MovePart(1)
  elseif cmd == "delpart" then B.DeletePart()
  elseif cmd == "rename" then B.RenameSection(rest)
  elseif cmd == "delsection" then
    local n, to = rest:match("^(%d*)%s*(%S*)$")
    B.DeleteSection(tonumber(n), to ~= "" and to or nil)
  elseif cmd == "add" then B.AddStep()
  elseif cmd == "done" then B.Done()
  elseif cmd == "move" then
    local d = Draft()
    local _, _, rowOf = D.Compile(d or D.New())
    B.MoveTo(rowOf[tonumber(a) or 0], more)
  elseif cmd == "tosection" then B.MoveToSection(a)
  elseif cmd == "action" then B.Action(a:lower())
  elseif cmd == "more" or cmd == "adv" then if a == "on" then B.Advanced(true) elseif a == "off" then B.Advanced(false) else B.Advanced() end
  elseif cmd == "accept" then B.Accept(tonumber(a))
  elseif cmd == "author" then B.Head("author", rest)
  elseif cmd == "record" then if a == "on" then B.Record(true) elseif a == "off" then B.Record(false) else B.Record() end
  elseif cmd == "step" then B.SelectStep(a)
  elseif cmd == "row" then B.Select(a)
  elseif cmd == "up" then B.Move(-1)
  elseif cmd == "down" then B.Move(1)
  elseif cmd == "copy" or cmd == "dup" then B.Duplicate()
  elseif cmd == "delete" or cmd == "del" then B.Delete()
  elseif cmd == "title" then B.Head("title", rest)
  elseif cmd == "about" or cmd == "desc" then B.Head("desc", rest)
  elseif cmd == "video" then B.Head("video", rest)
  elseif cmd == "tags" then B.Head("tags", rest)
  elseif cmd == "faction" then B.Head("faction", rest)
  elseif cmd == "level" then B.Head("minLevel", rest)
  elseif cmd == "text" or cmd == "icon" or cmd == "btn" or cmd == "macro" or cmd == "r" or cmd == "name" then B.Set(cmd, rest)
  elseif cmd == "note=" then B.Set("note", rest)
  elseif cmd == "spot" then B.SetAt()
  elseif cmd == "nospot" then B.ClearAt()
  elseif cmd == "map" or cmd == "mapspot" then B.MapSpot()
  elseif cmd == "mapclick" then
    if a == "right" then GF.MapPick.Click("RightButton") else GF.MapPick.Click("LeftButton", tonumber(a) and tonumber(a) / 100, tonumber(more) and tonumber(more) / 100) end
  elseif cmd == "type" then B.Type(a:lower())
  elseif cmd == "field" then B.Field(a, more)
  elseif cmd == "state" then B.Field("state", a)
  elseif cmd == "goal" then
    if a == "add" then B.GoalAdd(more:lower()) elseif a == "del" or a == "delete" then B.GoalDelete() else B.GoalSelect(a) end
  elseif cmd == "npc=" or cmd == "mob=" or cmd == "object=" or cmd == "item=" then
    B.SetTarget(cmd:sub(1, -2), a, more)
  elseif cmd == "fromtarget" then B.TargetFromUnit()
  elseif cmd == "pick" then B.Pick(a)
  else GF.Print("unknown builder command \"" .. cmd .. "\" (/og build help)") end
end
