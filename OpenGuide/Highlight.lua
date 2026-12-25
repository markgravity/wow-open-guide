-- Open Guide: highlight the NPCs and mobs the current step is about, and say what to do with each. Over the nameplate
-- of every unit whose npc id the step names (its `npc` / `mob`, and the npc of its kill / talk objectives that are still open):
-- a small rounded card with a glowing icon (the kind of job: ! ? sword, speech bubble, bag ...), one short line per job
-- ("Turn in A Threat Within", "Kill 3/10") and "Step N"; the same lines in the unit's tooltip. The lines come from the step
-- (H.Acts below) or from the guide's own `act` strings. Driven by events only (a nameplate appears / goes, the runner reports
-- a change): nothing runs per frame; the card fades in and its glow breathes with the client's own animations. Nameplates have to be on for the marker; the addon changes no setting by itself
-- (`/og highlight plates` turns the nameplates of enemies and friendly NPCs on, and back to what they were).
-- No raid target icon: SetRaidTarget is closed to addons in Forever (tried: "blocked from an action only available to the
-- Blizzard UI"). The addon never targets anything.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local H = {}
GF.Highlight = H

local wanted, wantKey, wantStep = {}, nil, nil  -- npc id -> "kill" | "talk" for the current step
local acts, actKey = {}, nil                    -- npc id -> { kind =, lines = } (H.Acts); what the labels show now
local marks, pool = {}, {}                      -- unit token -> marker frame; spare markers
local GOLD = { 1, .82, 0 }

local function UI() return GF.DB().ui end
function H.On() return not UI().highlightOff end
-- the info card over the unit: off = only the bobbing arrow (owner 2026-12-18); `/og highlight card` turns the card on
function H.CardOn() return UI().highlightCard and true or false end

local function Secret(v) return type(issecretvalue) == "function" and issecretvalue(v) end

-- npc id of a unit (nil for players, pets, hidden values)
local function UnitNpc(unit)
  local ok, id = pcall(function()
    local guid = UnitGUID(unit)
    if type(guid) ~= "string" or Secret(guid) then return end
    return GF.Run.NpcId(guid)
  end)
  return ok and id or nil
end

-- objective types that sit on their own npc (`npc` field), when they name one
H.ON_NPC = { kill = true, talk = true, emote = true, target = true, friendly = true, objective = true }
-- which npc ids the step wants: pure, the tests use it. `states` = GF.Run.Goals(step, index).
function H.Wanted(s, states)
  local out = {}
  if not s then return out end
  if s.npc and s.npc.id then out[s.npc.id] = "talk" end
  if s.mob and s.mob.id then out[s.mob.id] = "kill" end
  local open = {}
  for _, g in ipairs(states or {}) do
    local d = g.goal
    if d.npc and H.ON_NPC[d.type] then
      if not g.done then open[d.npc] = (d.type == "kill" or d.type == "objective") and "kill" or "talk" elseif open[d.npc] == nil then open[d.npc] = false end
    end
  end
  -- an objective that is done takes its npc off the list (10/10 kobolds: no more markers on kobolds)
  for id, kind in pairs(open) do out[id] = kind or nil end
  return out
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- what to do with each unit: pure, the tests use it.
-- H.Acts(step, states, names) -> { [npc id] = { kind = "accept", lines = { { kind =, text =, have =, need = }, ... } } }
--   states = GF.Run.Goals(step, index); names = { quest = fn(id), item = fn(id), skill = fn(line) } (client look-ups, optional).
--   kind: the icon, a name of Guide.Icon (accept | turnin | fight | talk | loot | buy | use | skill | emote ...): of the
--   objective, or of the step (its `icon`, or what Guide.Icon picks) for a line that is the target's `act` or a single `done`. text carries the step markup ({q:Quest} gold, {i:Item}).
--   have / need are set only on a line that counts to more than one ("Kill 3/10").
-- Which objective lands on which unit: a kill / talk objective on its own npc; one without an npc (quest, item, use, skill) on
-- the step's `npc`, else on its `mob`. Finished objectives give no line. The words: an objective's `act`, else a phrase made
-- here. A target's `act` (npc = { id =, act = "Buy Special Chicken Feed" }) is the one line for everything on that unit that
-- has no `act` of its own, and keeps the counter when exactly one of those counts.
local QUEST_VERB = { accept = "Accept", turnin = "Turn in", complete = "Complete" }
-- one word for a unit of a step that has nothing to count on it, by the step's icon
local WORD = { emote = "Emote", target = "Target", buy = "Buy", loot = "Loot", use = "Use", talk = "Talk", go = "Go here", read = "Read",
  craft = "Craft", wait = "Wait here", fight = "Kill", skill = "Train", item = "Get", equip = "Equip", open = "Open", buff = "Get" }
H.MAX_LINES = 3

local function Clean(v) return type(v) == "string" and v ~= "" and (v:gsub("[{}|]", "")) or nil end
local function Lookup(names, what, id)
  local fn = names and names[what]
  if not fn then return end
  local ok, v = pcall(fn, id)
  return ok and Clean(v) or nil
end
-- the one {q:..} / {i:..} name of a step text (nil when it has none or several)
local function OneMark(text, k)
  local found, n = nil, 0
  for v in text:gmatch("{" .. k .. ":([^{}]*)}") do found, n = v, n + 1 end
  return n == 1 and Clean(found) or nil
end
local function CountType(s, t1, t2)
  local n = 0
  for _, d in ipairs(GF.Guide.Goals(s)) do if d.type == t1 or d.type == t2 then n = n + 1 end end
  return n
end

-- the phrase for one objective `d` of step `s`; onMob = it sits on the step's mob (an item is looted, not fetched)
function H.Phrase(s, d, onMob, names)
  local t = d.type
  if t == "kill" then return "Kill", "fight" end
  if t == "talk" then return "Talk", "talk" end
  if t == "quest" then
    local title = Clean(d.name) or (CountType(s, "quest") == 1 and OneMark(s.text, "q")) or Lookup(names, "quest", d.id)
    return QUEST_VERB[d.state] .. (title and (" {q:" .. title .. "}") or " the quest"), d.state == "accept" and "accept" or "turnin"
  end
  if t == "item" or t == "use" or t == "loot" or t == "buy" or t == "equip" then
    local id = d.id or d.item
    local n = 0
    for _, o in ipairs(GF.Guide.Goals(s)) do if o.id or o.item then n = n + 1 end end
    local name = Clean(d.name) or (s.item and s.item.id == id and Clean(s.item.name))
      or (n == 1 and OneMark(s.text, "i")) or Lookup(names, "item", id)
    local verb = t == "use" and "Use" or t == "buy" and "Buy" or t == "equip" and "Equip" or (onMob or t == "loot") and "Loot" or "Get"
    return verb .. (name and (" {i:" .. name .. "}") or " the item"), t == "use" and "use" or t == "equip" and "equip" or t == "buy" and "buy" or (onMob or t == "loot") and "loot" or "item"
  end
  if t == "emote" then return "{q:/" .. d.emote:lower() .. "}", "emote" end
  if t == "friendly" then return "Befriend", "emote" end
  if t == "target" then return "Target", "target" end
  if t == "learn" or t == "cast" or t == "aura" then
    local name = Clean(d.name) or Lookup(names, "spell", d.spell)
    local verb = t == "learn" and "Learn" or t == "cast" and "Cast" or "Get"
    return verb .. (name and (" {q:" .. name .. "}") or (t == "aura" and " the buff" or " the spell")), t == "learn" and "skill" or t == "aura" and "buff" or "use"
  end
  if t == "level" then return "Reach level " .. tostring(d.level), "skill" end
  if t == "train" then return "Train to " .. tostring(d.cap), "skill" end
  if t == "area" then return "Go to the area", "go" end
  if t == "flight" then return "Take the flight", "go" end
  if t == "home" then return "Make this inn your home", "talk" end
  if t == "interact" then return "Open it", "open" end
  if t == "objective" then
    if d.npc then return "Kill", "fight" end
    local name = Clean(d.name) or Lookup(names, "objective", d)
    return name or "Quest objective", "fight"
  end
  if t == "skill" then
    local name = Clean(d.name) or Lookup(names, "skill", d.line)
    return "Train" .. (name and (" {q:" .. name .. "}") or "") .. " to " .. tostring(d.level), "skill"
  end
end

H.COUNTS = { kill = true, item = true, loot = true, buy = true, cast = true, objective = true }
local function Counted(line, g)
  if g and H.COUNTS[g.goal.type] and (g.need or 1) > 1 then line.have, line.need = g.have or 0, g.need end
  return line
end

function H.Acts(s, states, names)
  local out = {}
  local want = H.Wanted(s, states)
  if not next(want) then return out end
  local npc, mob = s.npc and s.npc.id, s.mob and s.mob.id
  local home = npc or mob -- where an objective without an npc goes
  local stepKind, chosen = GF.Guide.Icon(s)
  if stepKind == "note" and not chosen then stepKind = "step" end -- a step to tick off says nothing about its unit
  local single = s.done ~= nil or chosen and #GF.Guide.Goals(s) == 0 -- a step that is one job: its icon, wherever it shows
  for id, wantKind in pairs(want) do
    local target = (npc == id and s.npc) or (mob == id and s.mob) or nil
    local onMob = id == mob and id ~= npc
    local own, rest = {}, {} -- open objectives of this unit: with their own `act`, without
    for _, g in ipairs(states or {}) do
      local d = g.goal
      local here
      if H.ON_NPC[d.type] and d.npc then here = d.npc == id else here = home == id end
      if here and not g.done then
        if d.act then
          local _, kind = H.Phrase(s, d, onMob, names)
          if kind then own[#own + 1] = Counted({ kind = kind, text = d.act }, g) end
        else
          local text, kind = H.Phrase(s, d, onMob, names)
          if text then rest[#rest + 1] = Counted({ kind = kind, text = text }, g) end
        end
      end
    end
    local lines = {}
    if target and target.act then
      local line = { kind = (#rest == 1 and #own == 0 or #rest == 0) and stepKind or rest[1].kind, text = target.act }
      local counter
      for _, l in ipairs(rest) do
        if l.need then counter = counter == nil and l or false end
      end
      if counter then line.have, line.need = counter.have, counter.need end
      lines[1] = line
    else
      lines = rest
    end
    for _, l in ipairs(own) do lines[#lines + 1] = l end
    if #lines == 0 then
      -- nothing to count on it: a short step text says it best, else one word
      local plain = GF.Guide.Plain(s.text)
      if #GF.Guide.Goals(s) == 0 and #plain <= 40 then lines[1] = { kind = stepKind, text = s.text }
      elseif WORD[stepKind] and (single or #GF.Guide.Goals(s) == 0) then lines[1] = { kind = stepKind, text = WORD[stepKind] }
      else lines[1] = { kind = wantKind == "kill" and "fight" or "talk", text = wantKind == "kill" and "Kill" or "Talk" } end
    end
    if single and stepKind ~= "step" then lines[1].kind = stepKind end
    out[id] = { kind = lines[1].kind, lines = lines }
  end
  return out
end

-- a line as the client draws it: markup coloured, the live counter white behind it
function H.LineText(l)
  local text = GF.Guide.Render(l.text)
  if l.need then text = text .. (" |cffffffff%d/%d|r"):format(l.have or 0, l.need) end
  return text
end

-- the lines of one unit, cut to H.MAX_LINES (the last one then says how many more)
function H.Shown(act)
  local out = {}
  for k, l in ipairs(act.lines) do
    if k == H.MAX_LINES and #act.lines > H.MAX_LINES then
      out[k] = ("|cff9d9d9d+%d more|r"):format(#act.lines - k + 1)
      break
    end
    out[k] = H.LineText(l)
  end
  return out
end

local function Key(set, idx)
  local ids = {}
  for id, kind in pairs(set) do ids[#ids + 1] = id .. kind end
  table.sort(ids)
  return tostring(idx) .. ":" .. table.concat(ids, ",")
end

local function ActKey(set)
  local ids = {}
  for id, act in pairs(set) do ids[#ids + 1] = id .. act.kind .. "=" .. table.concat(H.Shown(act), "\n") end
  table.sort(ids)
  return table.concat(ids, "\n\n")
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- markers: one frame per marked nameplate, a child of the plate (it moves, hides, fades and scales with it)
local GLOW = { accept = { 1, .82, 0 }, turnin = { 1, .82, 0 }, fight = { 1, .3, .2 }, target = { 1, .45, .3 }, skill = { .6, .9, .5 },
  talk = { .55, .85, 1 }, emote = { .55, .85, 1 } }
local GLOW_OTHER = { .5, .78, 1 }
local PAD, ICON_W, GAP, LINE_H, MAX_W = 7, 22, 7, 13, 230

local function NewMark()
  local S = GF.Tracker.Style
  local m = CreateFrame("Frame", nil, nil, "BackdropTemplate")
  m:SetSize(120, 34)
  S.Panel(m, "over", 10)
  m:SetBackdropColor(.03, .035, .05, .88)
  m.glow = m:CreateTexture(nil, "BORDER")
  m.glow:SetSize(52, 52)
  m.glow:SetTexture("Interface\\Cooldown\\star4"); m.glow:SetBlendMode("ADD")
  m.icon = m:CreateTexture(nil, "ARTWORK")
  m.icon:SetSize(ICON_W, ICON_W); m.icon:SetPoint("LEFT", PAD, 0)
  m.glow:SetPoint("CENTER", m.icon, "CENTER")
  m.step = m:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  local file, _, flags = m.step:GetFont()
  if file then m.step:SetFont(file, 8, flags) end
  m.step:SetTextColor(.62, .62, .66)
  m.lines = {}
  -- a gold arrow above the card points down at the unit and bobs: "here it is"
  m.pointer = CreateFrame("Frame", nil, m)
  m.pointer:SetSize(40, 36)
  m.pointer:SetPoint("BOTTOM", m, "TOP", 0, 1)
  m.arrow = m.pointer:CreateTexture(nil, "OVERLAY")
  m.arrow:SetSize(22, 22)
  m.arrow:SetPoint("BOTTOM", m.pointer, "BOTTOM", 0, 0)
  local atlas
  for _, a in ipairs({ "poi-door-arrow-down", "Navigation-Tracked-Arrow", "common-icon-down" }) do
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(a) then atlas = a; break end
  end
  if atlas then m.arrow:SetAtlas(atlas, false)
  else m.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up"); m.arrow:SetTexCoord(0.15, 0.85, 0.15, 0.85) end
  m.arrow:SetVertexColor(1, .82, .1)
  m.bob = m.pointer:CreateAnimationGroup()
  m.bob:SetLooping("BOUNCE")
  local t = m.bob:CreateAnimation("Translation")
  t:SetOffset(0, -7); t:SetDuration(.45); t:SetSmoothing("IN_OUT")
  -- the glow breathes and turns slowly, the card fades in (the client's own animations: no script runs)
  m.anim = m.glow:CreateAnimationGroup()
  m.anim:SetLooping("BOUNCE")
  local a = m.anim:CreateAnimation("Alpha")
  a:SetFromAlpha(.3); a:SetToAlpha(.95); a:SetDuration(.8); a:SetSmoothing("IN_OUT")
  m.spin = m.glow:CreateAnimationGroup()
  m.spin:SetLooping("REPEAT")
  local r = m.spin:CreateAnimation("Rotation")
  r:SetDegrees(-360); r:SetDuration(7)
  m.fade = m:CreateAnimationGroup()
  local f = m.fade:CreateAnimation("Alpha")
  f:SetFromAlpha(0); f:SetToAlpha(1); f:SetDuration(.3); f:SetSmoothing("OUT")
  -- a line that changed (3/10 -> 4/10) flashes once
  m.flash = m:CreateTexture(nil, "BACKGROUND", nil, 1)
  m.flash:SetPoint("TOPLEFT", 3, -3); m.flash:SetPoint("BOTTOMRIGHT", -3, 3)
  m.flash:SetColorTexture(1, .82, 0, .35); m.flash:SetAlpha(0)
  m.pulse = m.flash:CreateAnimationGroup()
  local p = m.pulse:CreateAnimation("Alpha")
  p:SetFromAlpha(1); p:SetToAlpha(0); p:SetDuration(.6); p:SetSmoothing("OUT")
  return m
end

local function Line(m, k)
  local fs = m.lines[k]
  if not fs then
    fs = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
    m.lines[k] = fs
  end
  return fs
end

-- the card's text, icon and size from the unit's lines
local function Fill(m, act)
  local S = GF.Tracker.Style
  if not H.CardOn() then
    -- arrow only: the card's parts are hidden, a thin invisible box keeps the arrow over the nameplate
    m.glow:Hide(); m.icon:Hide(); m.step:Hide(); m.flash:Hide()
    for _, fs in ipairs(m.lines) do fs:Hide() end
    m:SetBackdropColor(0, 0, 0, 0); m:SetBackdropBorderColor(0, 0, 0, 0)
    m:SetSize(22, 2)
    m.key = ""
    return
  end
  m.glow:Show(); m.icon:Show(); m.step:Show(); m.flash:Show()
  local glow = GLOW[act.kind] or GLOW_OTHER
  S.Art(m.icon, S.ART[act.kind] or S.ART.step)
  m.glow:SetVertexColor(glow[1], glow[2], glow[3])
  m:SetBackdropBorderColor(glow[1] * .8, glow[2] * .8, glow[3] * .8, .9)
  local shown = H.Shown(act)
  local x = PAD + ICON_W + GAP
  local w = 0
  for k, text in ipairs(shown) do
    local fs = Line(m, k)
    fs:SetWidth(0); fs:SetText(text)
    local tw = math.min(MAX_W, fs:GetStringWidth() or 0)
    fs:SetWidth(tw + 1)
    fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", m, "TOPLEFT", x, -(PAD + (k - 1) * LINE_H))
    fs:Show()
    if tw > w then w = tw end
  end
  for k = #shown + 1, #m.lines do m.lines[k]:Hide() end
  m.step:SetText(("STEP %d"):format(wantStep or 0))
  m.step:ClearAllPoints(); m.step:SetPoint("TOPLEFT", m, "TOPLEFT", x, -(PAD + #shown * LINE_H + 1))
  w = math.max(w, m.step:GetStringWidth() or 0)
  m:SetSize(x + w + PAD + 2, PAD * 2 + #shown * LINE_H + 10)
  m.key = table.concat(shown, "\n")
end

local function Drop(unit)
  local m = marks[unit]
  if not m then return end
  marks[unit] = nil
  m.anim:Stop(); m.spin:Stop(); m.fade:Stop(); m.pulse:Stop(); m.bob:Stop()
  m:SetAlpha(1); m.flash:SetAlpha(0)
  m:Hide(); m:ClearAllPoints(); m:SetParent(nil)
  m.npc, m.key = nil, nil
  pool[#pool + 1] = m
end

-- what the card sits on: the plate's name text when the client shows one (the plate itself is a wide click box), else the plate
local function Seat(plate)
  local ok, name = pcall(function()
    local uf = plate.UnitFrame
    local n = uf and uf.name
    if n and not (n.IsForbidden and n:IsForbidden()) and n:IsShown() then return n end
  end)
  return ok and name or plate
end

-- the bobbing arrow shows only once the player has come to the step's place (within ARRIVE_YD of its spot; a step without a
-- spot: always). Far away the card alone is shown.
local ARRIVE_YD = 45
local function ArrowOn()
  local s = GF.Run.Guide() and GF.Run.Step()
  if not s or not s.at then return true end
  local d = GF.Run.Env.yards(s.at)
  return d == nil or d <= ARRIVE_YD
end
local function SyncArrows()
  local on = ArrowOn()
  for _, m in pairs(marks) do
    if m.pointer:IsShown() ~= on then
      m.pointer:SetShown(on)
      if on then m.bob:Play() else m.bob:Stop() end
    end
  end
end
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.5, function() if next(marks) then SyncArrows() end end) end

local function Mark(unit)
  local id = H.On() and UnitNpc(unit)
  local act = id and wanted[id] and acts[id]
  if not act then Drop(unit) return end
  local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
  if not ok or (plate and plate.IsForbidden and plate:IsForbidden()) then plate = nil end
  -- only on a nameplate (owner 2026-12-18): a unit the client gives none (a critter like the chicken) gets no marker, not even on the
  -- target frame. The plate's own unit token carries it, so "target" itself is skipped.
  if unit == "target" or not plate then Drop(unit) return end
  local m = marks[unit]
  local fresh = not m
  if fresh then
    m = table.remove(pool) or NewMark()
    marks[unit] = m
  end
  m.npc = id
  m:SetParent(plate or UIParent)
  m:ClearAllPoints()
  if plate then m:SetPoint("BOTTOM", Seat(plate), "TOP", 0, 6) end
  m:SetFrameStrata(plate and "LOW" or "MEDIUM")
  Fill(m, act)
  m:Show()
  m.anim:Play(); m.spin:Play()
  m.pointer:SetShown(ArrowOn()); if m.pointer:IsShown() then m.bob:Play() end
  if fresh then m.fade:Play() end
end

local function Rescan()
  for unit in pairs(marks) do Drop(unit) end
  if not (H.On() and next(wanted) and C_NamePlate and C_NamePlate.GetNamePlates) then return end
  local ok, plates = pcall(C_NamePlate.GetNamePlates)
  if ok and type(plates) == "table" then
    for _, plate in ipairs(plates) do
      local unit = plate.namePlateUnitToken
      if type(unit) == "string" then pcall(Mark, unit) end
    end
  end
  pcall(Mark, "target")
end

-- the same units, other words (a counter moved): the cards that changed are written again in place and flash once
local function Reword()
  for _, m in pairs(marks) do
    local act = m.npc and acts[m.npc]
    if act and table.concat(H.Shown(act), "\n") ~= m.key then
      pcall(Fill, m, act)
      m.pulse:Stop(); m.pulse:Play()
    end
  end
end

-- nameplates off = no markers: said once a session, nothing is changed
local hinted
local function Hint()
  if hinted or not (GetCVar and next(wanted)) then return end
  local ok, off = pcall(function() return GetCVar("nameplateShowEnemies") == "0" and GetCVar("nameplateShowFriendlyNPCs") == "0" end)
  if ok and off then
    hinted = true
    GF.Print("the markers over a step's NPCs and mobs need nameplates: press V, or type /og highlight plates")
  end
end

-- names the guide does not give: asked from the client (a quest title is known only once the client has seen the quest)
H.Names = {
  quest = function(id) return C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id) end,
  item = function(id) return C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id) end,
  skill = function(line) return GF.LINES and GF.LINES[line] end,
  spell = function(id) return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) end,
  objective = function(d)
    local o = d.index and C_QuestLog.GetQuestObjectives(d.quest)[d.index]
    return o and type(o.text) == "string" and (o.text:gsub("^%d+/%d+%s*", "")) or nil
  end,
}

-- the step (or one of its objectives) changed: work the list and the words out again. Another list of units = the nameplates
-- are looked at again; the same units with other words = only their cards are rewritten
function H.Refresh()
  local s, idx
  if GF.Run.Guide() then s, idx = GF.Run.Step() end
  local states = s and GF.Run.Goals(s, idx)
  local set = s and H.On() and H.Wanted(s, states) or {}
  local key = Key(set, idx)
  local same = key == wantKey
  acts = next(set) and H.Acts(s, states, H.Names) or {}
  local akey = ActKey(acts)
  if same and akey == actKey then return end
  wanted, wantKey, wantStep, actKey = set, key, idx, akey
  if same then Reword() return end
  Rescan()
  Hint()
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- settings
function H.Toggle()
  UI().highlightOff = not UI().highlightOff or nil
  GF.Print("NPC / mob highlight " .. (H.On() and "on" or "off"))
  wantKey = nil
  H.Refresh()
  if GF.Tracker.Refresh then GF.Tracker.Refresh() end
end

-- the nameplates the markers need, on; again = back to what they were. Only on the player's own command, never in a fight.
local PLATE_CVARS = { "nameplateShowAll", "nameplateShowEnemies", "nameplateShowFriendlyNPCs" }
function H.Plates()
  if InCombatLockdown and InCombatLockdown() then GF.Print("not in a fight: try again after it") return end
  local ui = UI()
  if ui.plateCVars then
    for name, old in pairs(ui.plateCVars) do pcall(SetCVar, name, old) end
    ui.plateCVars = nil
    GF.Print("nameplate settings are back to what they were")
  else
    local saved, changed = {}, {}
    for _, name in ipairs(PLATE_CVARS) do
      local ok, v = pcall(GetCVar, name)
      if ok and v ~= nil and v ~= "1" then
        saved[name] = v
        if pcall(SetCVar, name, "1") then changed[#changed + 1] = name end
      end
    end
    if #changed == 0 then GF.Print("nameplates of enemies and friendly NPCs are already on") return end
    ui.plateCVars = saved
    GF.Print("turned on: " .. table.concat(changed, ", ") .. " (/og highlight plates again puts them back)")
  end
  wantKey = nil
  H.Refresh()
end

function H.Command(rest)
  rest = (rest or ""):lower()
  if rest == "plates" then return H.Plates() end
  if rest == "card" then
    UI().highlightCard = not UI().highlightCard or nil
    GF.Print("highlight card " .. (UI().highlightCard and "on" or "off (arrow only)"))
    Rescan(); Hint(); return
  end
  H.Toggle()
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- events
GF.Run.Subscribe(H.Refresh)
local ev = CreateFrame("Frame")
for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, unit)
  if event == "NAME_PLATE_UNIT_ADDED" then
    if next(wanted) and type(unit) == "string" then pcall(Mark, unit); pcall(Mark, "target") end
  elseif event == "NAME_PLATE_UNIT_REMOVED" then
    if type(unit) == "string" then Drop(unit); if next(wanted) then pcall(Mark, "target") end end
  elseif event == "PLAYER_TARGET_CHANGED" then
    if next(wanted) or marks.target then
      if not pcall(Mark, "target") then Drop("target") end
    end
  else
    wantKey = nil
    H.Refresh()
  end
end)

-- tooltip of a unit the step wants: one gold line, then what to do with it
local function TipLine(tip, data)
  if tip ~= GameTooltip or not H.On() or not next(wanted) then return end
  local ok, id = pcall(function()
    local guid = data and data.guid
    if type(guid) ~= "string" or Secret(guid) then
      local _, unit = tip:GetUnit()
      guid = unit and UnitGUID(unit)
    end
    if type(guid) ~= "string" or Secret(guid) then return end
    return GF.Run.NpcId(guid)
  end)
  if ok and id and wanted[id] then
    tip:AddLine(("Open Guide: step %d"):format(wantStep or 0), GOLD[1], GOLD[2], GOLD[3])
    local act = acts[id]
    if act then for _, text in ipairs(H.Shown(act)) do tip:AddLine(text, 1, 1, 1) end end
  end
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
  pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, TipLine)
elseif GameTooltip and GameTooltip.HookScript then
  pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tip) TipLine(tip) end)
end
