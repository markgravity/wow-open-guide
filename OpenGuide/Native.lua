-- Open Guide: the tracker in the look of the game's own quest tracker (/og wow): its header strips and buttons, the round quest marks
-- with the step's number, gold titles, "- 0/8 Gnoll Paw" lines, its fonts and its progress bar; no ground and no border.
-- Only the drawing is here. Tracker.lua decides what is shown: it uses this frame in place of its own one.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local N = {}
GF.Native = N
local T = GF.Tracker
local S = T.Style

-- the same fields as the SIZES of Tracker.lua. The game's tracker is 260 wide; its quest marks hang over the left edge by half
N.SIZES = {
  normal = { w = 280, max = 430, scale = 1, text = 20, head = 32, under = 0, bar = 26, barGap = 8, gap = 10, row = 20, foot = 50 },
  compact = { w = 280, max = 340, scale = .85, text = 20, head = 32, under = 0, bar = 26, barGap = 6, gap = 7, row = 20, foot = 50 },
}
local PAD = 10
local WIDE = 260
local GOLD, WHITE = { 1, .82, 0 }, { 1, 1, 1 }

local function Colour(name, r, g, b)
  local c = OBJECTIVE_TRACKER_COLOR and OBJECTIVE_TRACKER_COLOR[name]
  if c then return { c.r, c.g, c.b } end
  return { r, g, b }
end
local HEADER, LINE, DONE = Colour("Header", .75, .61, 0), Colour("Normal", .8, .8, .8), Colour("Complete", .6, .6, .6)

local function Text(fr, font, fallback)
  return fr:CreateFontString(nil, "ARTWORK", _G[font] and font or fallback)
end
local function Line(fr) local t = Text(fr, "ObjectiveTrackerLineFont", "GameFontHighlight"); t:SetJustifyH("LEFT"); t:SetJustifyV("TOP"); return t end
local function Head(fr) local t = Text(fr, "ObjectiveTrackerHeaderFont", "GameFontNormal"); t:SetJustifyH("LEFT"); t:SetWordWrap(false); return t end

local function Atlas(tex, name, own) if S.HasAtlas(name) then tex:SetAtlas(name, own) return true end end

-- a button of the game's tracker: an atlas for each state, or a file for a client without it
local function HeadButton(parent, name, atlas, file, tip, sub)
  local b = CreateFrame("Button", name, parent)
  b:SetSize(18, 19)
  b.up = b:CreateTexture(nil, "ARTWORK"); b.up:SetAllPoints()
  function b.Look(a, f)
    if not Atlas(b.up, a) then b.up:SetTexture(f) end
  end
  b.Look(atlas, file)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetBlendMode("ADD")
  if not Atlas(b.hl, "ui-questtrackerbutton-red-highlight") then b.hl:SetColorTexture(1, 1, 1, .15) end
  b:SetScript("OnMouseDown", function(self) self.up:SetAlpha(.7) end)
  b:SetScript("OnMouseUp", function(self) self.up:SetAlpha(1) end)
  S.Tip(b, tip, sub)
  return b
end

-- a strip with a name: the guide ("primary"), a part or a section ("secondary")
local function Strip(b, atlas)
  b.ground = b:CreateTexture(nil, "BACKGROUND"); b.ground:SetPoint("CENTER")
  if not Atlas(b.ground, atlas, true) then b.ground:SetAllPoints(); b.ground:SetColorTexture(.12, .08, .04, .8) end
end

-- the part or the section: a click opens the list, the arrows go to the ones before and after
local function Bar(f, name, what, go, open)
  local b = CreateFrame("Frame", nil, f)
  b:SetSize(WIDE, 26)
  Strip(b, "UI-QuestTracker-Secondary-Objective-Header")
  local function Way(way, glyph, tip)
    return S.IconButton(b, "OpenGuideNative" .. name .. way, { file = S.MEDIA .. "glyphs\\" .. glyph }, 13, tip, nil, GOLD)
  end
  local nxt = Way("Next", "right", "Next " .. what); nxt:SetPoint("RIGHT", -2, 0)
  nxt:SetScript("OnClick", function() go(1) end)
  local no = Line(b); no:SetPoint("RIGHT", nxt, "LEFT", 0, 0); no:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  local prev = Way("Prev", "left", "Previous " .. what); prev:SetPoint("RIGHT", no, "LEFT", 0, 0)
  prev:SetScript("OnClick", function() go(-1) end)
  local sec = CreateFrame("Button", "OpenGuideNative" .. name, b)
  sec:SetPoint("TOPLEFT"); sec:SetPoint("BOTTOMLEFT")
  sec:SetScript("OnClick", function(self) if self.many then open() end end)
  local label = Head(sec); label:SetPoint("LEFT", 7, 0)
  sec:SetScript("OnEnter", function(self) if self.many then label:SetTextColor(1, 1, 1) end end)
  sec:SetScript("OnLeave", function() label:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end)
  local down = sec:CreateTexture(nil, "ARTWORK")
  down:SetSize(11, 11); down:SetPoint("LEFT", label, "RIGHT", 4, 0); S.Glyph(down, "down"); down:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
  function b.Set(y, text, k, n)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", PAD, -y); b:Show()
    local many = n > 1
    sec.many = many
    prev:SetShown(many); nxt:SetShown(many); down:SetShown(many)
    prev:SetEnabled(k > 1); nxt:SetEnabled(k < n)
    no:SetText(many and ("%d/%d"):format(k, n) or "")
    label:SetWidth(0); label:SetText(text)
    local room = WIDE - 14 - (many and 90 or 0)
    if label:GetStringWidth() > room then label:SetWidth(room) end
    sec:SetWidth(7 + math.min(room, label:GetStringWidth()) + (many and 18 or 0))
  end
  return b
end

-- on = what Tracker.lua does: stop, min, guides, part(delta), section(delta), list(parts), drag, drop, wheel
function N.Create(on)
  local f = CreateFrame("Frame", "OpenGuideNative", UIParent)
  f:SetFrameStrata("MEDIUM"); f:SetWidth(280)
  f:SetClampedToScreen(true); f:SetMovable(true)
  f:EnableMouseWheel(true); f:SetScript("OnMouseWheel", function(_, d) on.wheel(d) end)

  -- only the header takes the mouse: the rest lies on the game world as the quest tracker does
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(WIDE, 32); h:SetPoint("TOPLEFT", PAD, 0)
  Strip(h, "ui-questtracker-primary-objective-header")
  h:EnableMouse(true); h:RegisterForDrag("LeftButton")
  h:SetScript("OnDragStart", function() on.drag(f) end); h:SetScript("OnDragStop", function() on.drop(f) end)
  f.title = Head(h); f.title:SetPoint("LEFT", 7, 0)
  f.close = HeadButton(h, "OpenGuideNativeClose", "RedButton-Exit", "Interface\\Buttons\\UI-Panel-MinimizeButton-Up", "Stop this guide", "Your place in it is kept.")
  f.close:SetPoint("RIGHT", -1, 0); f.close:SetScript("OnClick", on.stop)
  f.min = HeadButton(h, "OpenGuideNativeMin", "ui-questtrackerbutton-collapse-all", "Interface\\Buttons\\UI-Panel-CollapseButton-Up",
    function() return GF.DB().ui.trackerMin and "Show all steps" or "Show only the current step" end)
  f.min:SetPoint("RIGHT", f.close, "LEFT", -2, 0); f.min:SetScript("OnClick", on.min)
  f.menu = HeadButton(h, "OpenGuideNativeMenu", "ui-questtrackerbutton-filter", "Interface\\Buttons\\UI-GuildButton-PublicNote-Up", "Choose a guide",
    "Ctrl + mouse wheel on the tracker changes its size. /og arrow and /og highlight switch the world arrow and the marks.")
  f.menu:SetPoint("RIGHT", f.min, "LEFT", -2, 0); f.menu:SetScript("OnClick", on.guides)
  f.title:SetPoint("RIGHT", f.menu, "LEFT", -4, 0)

  f.parts = Bar(f, "Part", "part", on.part, function() on.list(true) end)
  f.bar = Bar(f, "Section", "section", on.section, function() on.list(false) end)

  -- the progress of the guide, as the game draws a quest's
  local p = CreateFrame("StatusBar", nil, f)
  p:SetSize(200, 15); p:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar"); p:SetStatusBarColor(.26, .42, 1); p:SetMinMaxValues(0, 1)
  local bg = p:CreateTexture(nil, "BACKGROUND", nil, -1); bg:SetAllPoints(); bg:SetColorTexture(.04, .07, .18, 1)
  local function Edge(l, r) local t = p:CreateTexture(nil, "ARTWORK"); t:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder"); t:SetTexCoord(l, r, .193548, .774193); return t end
  local left, right, mid = Edge(.007843, .043137), Edge(.043137, .007843), Edge(.113726, .1490196)
  left:SetSize(9, 22); left:SetPoint("LEFT", -3, 0); right:SetSize(9, 22); right:SetPoint("RIGHT", 3, 0)
  mid:SetPoint("TOPLEFT", left, "TOPRIGHT"); mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
  p.label = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); p.label:SetPoint("CENTER", 0, 0)
  f.prog = p
  f.foot = Line(f); f.foot:SetPoint("TOP", p, "BOTTOM", 0, -5); f.foot:SetTextColor(DONE[1], DONE[2], DONE[3])
  -- y = where the steps end (negative); returns where the frame ends
  function f.Foot(y, done, n, text)
    p:ClearAllPoints(); p:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 24, y - 2)
    p:SetValue(done / n); p.label:SetText(("%d / %d steps"):format(done, n))
    f.foot:SetText(text)
    return y - 2 - 15 - (text ~= "" and 20 or 4)
  end
  function f.Head(title, small)
    f.title:SetText(title)
    f.min.Look(small and "ui-questtrackerbutton-expand-all" or "ui-questtrackerbutton-collapse-all",
      small and "Interface\\Buttons\\UI-Panel-ExpandButton-Up" or "Interface\\Buttons\\UI-Panel-CollapseButton-Up")
  end
  f.rows = {}
  f:Hide()
  return f
end

function N.Row(f, i, onClick, onNext)
  local r = CreateFrame("Button", "OpenGuideNativeRow" .. i, f)
  r:SetWidth(WIDE)
  -- the quest mark is bigger than its button in the game too
  r.mark = r:CreateTexture(nil, "BORDER"); r.mark:SetSize(32, 32); r.mark:SetPoint("CENTER", r, "TOPLEFT", 1, -8)
  r.no = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); r.no:SetPoint("CENTER", r.mark, "CENTER", 0, 0)
  r.check = r:CreateTexture(nil, "OVERLAY"); r.check:SetSize(14, 14); r.check:SetPoint("CENTER", r.mark)
  if not Atlas(r.check, "ui-questtracker-tracker-check") then r.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready") end
  r.text = Line(r); r.text:SetPoint("TOPLEFT", 20, 0); r.text:SetWidth(WIDE - 20)
  r.art = r:CreateTexture(nil, "ARTWORK"); r.art:Hide() -- T.Objective() picks a picture for a goal: not drawn here
  r.lines = {}
  r.go = CreateFrame("Button", "OpenGuideNativeRow" .. i .. "Next", r, "UIPanelButtonTemplate")
  r.go:SetSize(62, 20); r.go:SetText("Next"); r.go:SetPoint("BOTTOMRIGHT", 0, 2) -- level with the macro button
  r.go:SetScript("OnClick", onNext)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  S.Links(r)
  r:SetScript("OnClick", onClick)
  r:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
  r:SetScript("OnLeave", function(self) local c = self.ink or GOLD; self.text:SetTextColor(c[1], c[2], c[3]) end)
  return r
end

-- the links stay (their tooltips), their colours go: the game writes a quest in one colour
local function Bare(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- one step. go = it has the Next button, act = room for its macro button beside it
function N.Fill(r, idx, s, current, done, states, go)
  r.idx = idx
  r.ink = done and DONE or current and GOLD or HEADER
  if not Atlas(r.mark, current and not done and "UI-QuestPoi-QuestNumber-SuperTracked" or "UI-QuestPoi-QuestNumber") then
    r.mark:SetTexture(S.MEDIA .. "circle"); r.mark:SetSize(20, 20); r.mark:SetVertexColor(.3, .12, .08)
  end
  r.mark:SetAlpha(done and .6 or 1)
  r.check:SetShown(done); r.no:SetShown(not done); r.no:SetText(idx)
  local c = current and { .25, .1, .02 } or GOLD
  r.no:SetTextColor(c[1], c[2], c[3]); r.no:SetShadowOffset(current and 0 or 1, current and 0 or -1)
  r.text:SetText(done and GF.Guide.Plain(s.text) or Bare(GF.Guide.Render(s.text, false, GF.Guide.TipOf(s, S.ZoneId))))
  if not r:IsMouseOver() then r.text:SetTextColor(r.ink[1], r.ink[2], r.ink[3]) end
  local h, k, last = r.text:GetStringHeight() + 4, 0, 0
  local function Add(text, dash, colour)
    k = k + 1
    local l = r.lines[k]
    if not l then
      l = { dash = Line(r), text = Line(r) }
      l.dash:SetText(QUEST_DASH or "- ")
      l.text:SetWidth(WIDE - 30)
      r.lines[k] = l
    end
    l.dash:ClearAllPoints(); l.dash:SetPoint("TOPLEFT", r, "TOPLEFT", 20, -h); l.dash:SetShown(dash); l.dash:SetTextColor(colour[1], colour[2], colour[3])
    l.text:ClearAllPoints(); l.text:SetPoint("TOPLEFT", r, "TOPLEFT", 30, -h); l.text:Show(); l.text:SetTextColor(colour[1], colour[2], colour[3])
    l.text:SetText(text)
    h, last = h + l.text:GetStringHeight() + 4, 30 + l.text:GetStringWidth()
  end
  if current and s.note then Add(GF.Guide.Plain(s.note), false, LINE) end
  for _, g in ipairs(states) do
    local d = g.goal
    local name, tip = T.Objective(r.art, s, d), GF.Guide.GoalTip(d)
    if tip then name = "|Hog:" .. tip .. "|h" .. name .. "|h" end
    if T.COUNTED[d.type] and (g.need or 1) >= 1 then name = ("%d/%d %s"):format(g.have, g.need, name) else name = name .. ": " .. GF.Guide.Finish(d) end
    Add(name, not g.done, g.done and DONE or LINE)
  end
  if current and not done then
    if s.at then
      local far, near = T.Where(s)
      Add(("|Hog:zone:%d|h%s %.1f, %.1f|h%s"):format(s.at.map, T.MapName(s.at.map), s.at.x, s.at.y, near and "  (" .. far .. ")" or ""), true, LINE)
    end
    if s.done and s.done.type ~= "manual" and #states == 0 then Add("Done when " .. GF.Guide.Finish(s.done), false, DONE) end
  end
  for i = k + 1, #r.lines do r.lines[i].dash:Hide(); r.lines[i].text:Hide() end
  r.go:SetShown(go)
  local need = (go and 68 or 0) + (go and T.Macro(s, idx) and 102 or 0)
  if need > 0 then h = h + (last + need <= WIDE and k > 0 and 2 or 22) end
  r:SetHeight(math.max(20, h - 4))
end
