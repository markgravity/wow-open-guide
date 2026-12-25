-- Open Guide: the main window = choose a guide. Import / export share codes here.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local P = {}
GF.Picker = P

local W, H = 560, 610
local HEAD, FOOT, COLS, GAP = 104, 176, 3, 10 -- the picture on top, the sheet and the buttons at the bottom, posters in a row
local LIST_W = W - 16 - 32
local PW, ART = math.floor((LIST_W - (COLS - 1) * GAP) / COLS), 100
local PH = 4 + ART + 96 + 4
local S = GF.Tracker.Style
local f, rows, sel, box

local function Header(fr, name, title, sub)
  fr.icon = fr:CreateTexture(nil, "ARTWORK")
  fr.icon:SetSize(30, 30); fr.icon:SetPoint("TOPLEFT", 12, -11)
  S.Art(fr.icon, S.ART.guide)
  fr.title = fr:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  S.Font(fr.title, "title", 19, S.CREAM)
  fr.title:SetPoint("TOPLEFT", 50, -10); fr.title:SetText(title)
  fr.help = fr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  S.Font(fr.help, "label", 11, S.CREAM); fr.help:SetPoint("TOPLEFT", 50, -32); fr.help:SetPoint("RIGHT", -40, 0); fr.help:SetJustifyH("LEFT"); fr.help:SetText(sub or "")
  fr.close = S.IconButton(fr, name .. "Close", S.ART.close, 16, "Close")
  fr.close:SetPoint("TOPRIGHT", -9, -10)
  fr.close:SetScript("OnClick", function() fr:Hide() end)
end

local function Window(name, w, h, strata, kind)
  local fr = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
  fr:SetSize(w, h); fr:SetPoint("CENTER"); fr:SetFrameStrata(strata); fr:SetToplevel(true)
  fr:EnableMouse(true); fr:SetMovable(true); fr:RegisterForDrag("LeftButton"); fr:SetClampedToScreen(true)
  fr:SetScript("OnDragStart", fr.StartMoving); fr:SetScript("OnDragStop", fr.StopMovingOrSizing)
  S.Panel(fr, kind or "panel", 16)
  tinsert(UISpecialFrames, name)
  return fr
end

-- one box for both: export shows the code, import takes a pasted one
local function Box()
  if box then return box end
  box = Window("OpenGuideCodeBox", 480, 290, "DIALOG")
  box.banner = S.Banner(box, 4, 46, .72); box.banner.Set(S.MEDIA .. "world", 472, .7)
  Header(box, "OpenGuideCodeBox", "", "")
  box.well = CreateFrame("Frame", nil, box, "BackdropTemplate")
  box.well:SetPoint("TOPLEFT", 12, -54); box.well:SetPoint("BOTTOMRIGHT", -12, 66)
  S.Panel(box.well, "field", 12)
  local sf = CreateFrame("ScrollFrame", "OpenGuideCodeScroll", box.well, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 8, -8); sf:SetPoint("BOTTOMRIGHT", -28, 8)
  box.edit = CreateFrame("EditBox", nil, sf)
  box.edit:SetMultiLine(true); box.edit:SetAutoFocus(false); box.edit:SetFontObject("OpenGuideSmall"); box.edit:SetWidth(410)
  box.edit:SetMaxLetters(100000)
  box.edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  sf:SetScrollChild(box.edit)
  -- a click anywhere in the well puts the cursor in the box
  box.well:EnableMouse(true)
  box.well:SetScript("OnMouseDown", function() box.edit:SetFocus() end)
  box.msg = box:CreateFontString(nil, "OVERLAY", "OpenGuideSmall")
  box.msg:SetPoint("BOTTOMLEFT", 14, 44); box.msg:SetPoint("RIGHT", -14, 0); box.msg:SetJustifyH("LEFT")
  box.cancel = S.Button(box, "Close", 100, 24, "OpenGuideCodeBoxCancel"); box.cancel:SetPoint("BOTTOMRIGHT", -12, 12)
  box.cancel:SetScript("OnClick", function() box:Hide() end)
  box.ok = S.Button(box, "Import", 120, 24, "OpenGuideCodeBoxOk", nil, "primary"); box.ok:SetPoint("RIGHT", box.cancel, "LEFT", -8, 0)
  box:Hide()
  return box
end

-- the share code of a guide (any valid guide: a saved one, or the builder's draft)
function P.ShowCode(g)
  local code, err = GF.Share.Encode(g)
  local b = Box()
  b.title:SetText("Share code")
  b.help:SetText("Copy this code (Ctrl+C) and send it. Anyone can import it with Import.")
  b.ok:Hide(); b.msg:SetText(code and ("%s  -  %d steps"):format(g.title, #g.steps) or (S.Hex.RED .. tostring(err) .. "|r"))
  b.edit:SetText(code or ""); b:Show(); b.edit:SetFocus(); b.edit:HighlightText()
  return code
end
-- the link of a guide's video: the game cannot open a browser, so it is shown to copy
function P.ShowVideo(id)
  local g = GF.Library.Get(id)
  if not (g and g.video) then return end
  local b = Box()
  b.title:SetText("Video")
  b.help:SetText("Copy this link (Ctrl+C) and open it in your browser.")
  b.ok:Hide(); b.msg:SetText(g.title)
  b.edit:SetText(g.video); b:Show(); b.edit:SetFocus(); b.edit:HighlightText()
  return g.video
end
function P.Export(id)
  local g = GF.Library.Get(id)
  if g then return P.ShowCode(g) end
end

function P.ImportBox()
  local b = Box()
  b.title:SetText("Import a guide")
  b.help:SetText("Paste a share code (starts with !OG1!), then press Import.")
  b.ok:Show(); b.ok:SetText("Import"); b.msg:SetText("")
  b.edit:SetText(""); b:Show(); b.edit:SetFocus()
  b.ok:SetScript("OnClick", function()
    local g, err = GF.Share.Decode(b.edit:GetText())
    if not g then b.msg:SetText(S.Hex.RED .. tostring(err) .. "|r"); return end
    local ok, replaced = GF.Library.Import(g)
    if not ok then b.msg:SetText(S.Hex.RED .. tostring(replaced) .. "|r"); return end
    b:Hide(); sel = g.id; P.Refresh()
    GF.Print(("imported \"%s\" (%d steps)%s"):format(g.title, #g.steps, replaced and ", replaced the older copy" or ""))
  end)
end

-- a small label on a poster
local function Badge(r, bg, fg)
  local b = CreateFrame("Frame", nil, r)
  b:SetHeight(17)
  b.bg = b:CreateTexture(nil, "ARTWORK"); b.bg:SetAllPoints(); b.bg:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 1)
  b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); S.Font(b.t, "label", 11, fg, not bg[4]); b.t:SetPoint("CENTER", 0, 0)
  function b.Set(text) b:SetShown(text ~= nil); b.t:SetText(text or ""); b:SetWidth(b.t:GetStringWidth() + 12) end
  return b
end

local SIDE = { Alliance = { .08, .34, .62 }, Horde = { .66, .13, .08 } }
-- where a guide happens: its zones, else its first sections
local function Where(g)
  local seen, list = {}, {}
  for _, st in ipairs(g.steps) do
    if st.at and not seen[st.at.map] and #list < 3 then
      seen[st.at.map] = true
      local ok, info = pcall(function() return C_Map.GetMapInfo(st.at.map) end)
      if ok and info and info.name then list[#list + 1] = info.name end
    end
  end
  if #list == 0 then for i, sec in ipairs(GF.Guide.Sections(g)) do if i <= 3 then list[i] = sec.name end end end
  return table.concat(list, ", ")
end

-- a guide as a poster of its zone: picture, faction flag, title, place, level and steps
local function Row(i)
  local r = CreateFrame("Button", "OpenGuidePickerRow" .. i, f.content)
  r:SetSize(PW, PH)
  r.frame = r:CreateTexture(nil, "BACKGROUND"); r.frame:SetAllPoints()
  r.art = r:CreateTexture(nil, "BORDER"); r.art:SetPoint("TOPLEFT", 4, -4); r.art:SetPoint("TOPRIGHT", -4, -4); r.art:SetHeight(ART)
  local part = ART / (PW - 8)
  r.art.top = .86 - part
  r.band = r:CreateTexture(nil, "BORDER"); r.band:SetPoint("TOPLEFT", r.art, "BOTTOMLEFT"); r.band:SetPoint("BOTTOMRIGHT", -4, 4)
  r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetPoint("TOPLEFT", 4, -4); r.hl:SetPoint("BOTTOMRIGHT", -4, 4); r.hl:SetColorTexture(1, 1, 1, .08)
  r.flag = r:CreateTexture(nil, "ARTWORK"); r.flag:SetTexture(S.MEDIA .. "pennant"); r.flag:SetSize(74, 18); r.flag:SetPoint("TOPLEFT", 4, -12)
  r.side = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); S.Font(r.side, "label", 11, { 1, 1, 1 }, true); r.side:SetPoint("LEFT", r.flag, "LEFT", 7, 0)
  r.title = r:CreateFontString(nil, "OVERLAY", "GameFontNormal"); S.Font(r.title, "title", 15, S.CREAM)
  r.title:SetPoint("TOPLEFT", r.band, "TOPLEFT", 9, -7); r.title:SetPoint("RIGHT", -11, 0); r.title:SetJustifyH("LEFT"); r.title:SetJustifyV("TOP")
  r.title:SetWordWrap(true); if r.title.SetMaxLines then r.title:SetMaxLines(2) end
  r.sub = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); S.Font(r.sub, "label", 11, S.GOLD)
  r.sub:SetPoint("BOTTOMLEFT", r.band, "BOTTOMLEFT", 9, 30); r.sub:SetPoint("RIGHT", -11, 0); r.sub:SetJustifyH("LEFT"); r.sub:SetWordWrap(false)
  r.level = Badge(r, S.CREAM, S.NIGHT)
  r.steps = Badge(r, { 1, 1, 1, .16 }, S.CREAM)
  r.prog = S.Progress(r, 3)
  r.prog:SetPoint("BOTTOMLEFT", r.band, "BOTTOMLEFT", 0, 0); r.prog:SetPoint("BOTTOMRIGHT", r.band, "BOTTOMRIGHT", 0, 0)
  r:SetScript("OnClick", function(self) sel = self.id; P.Refresh() end)
  r:SetScript("OnDoubleClick", function(self) P.Start(self.id) end)
  return r
end

function P.Start(id)
  local run = GF.Char().run
  local from = not (run and run.id == id) and GF.ProfGuides and GF.ProfGuides.StartStep(GF.Library.Get(id)) or nil
  local new = not (run and run.id == id)
  if GF.Run.Start(id, from) then
    if f then f:Hide() end
    if new then GF.Tracker.ShowParts() end -- pick where to begin
  end
end

function P.Create()
  if f then return f end
  f = Window("OpenGuidePicker", W, H, "MEDIUM")
  f.banner = S.Banner(f, 4, HEAD, .3); f.banner.Set(S.MEDIA .. "world", W - 8, .55)
  Header(f, "OpenGuidePicker", "Open Guide", "Pick a guide. The tracker walks you through it step by step.")
  f.icon:SetSize(44, 44); f.icon:SetPoint("TOPLEFT", 14, -14)
  S.Font(f.title, "title", 28, S.CREAM); f.title:ClearAllPoints(); f.title:SetPoint("TOPLEFT", 68, -14)
  S.Font(f.help, "label", 12, S.CREAM); f.help:ClearAllPoints(); f.help:SetPoint("TOPLEFT", 68, -45)

  -- light or dark
  f.theme = S.IconButton(f, "OpenGuidePickerTheme", { file = S.MEDIA .. "moon" }, 18, function() return S.light and "Dark windows" or "Light windows" end, "Changes the tracker, this window and the builder (/og dark, /og light).", S.CREAM)
  f.theme:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
  f.theme:SetScript("OnClick", S.ToggleTheme)
  -- the tracker: its look and its size
  f.native = S.IconButton(f, "OpenGuidePickerNative", { file = S.MEDIA .. "glyphs\\way" }, 16, function() return S.Native() and "Tracker look: World of Warcraft" or "Tracker look: Zone Posters" end,
    "Click to change the look of the tracker and the arrow (/og wow).", S.CREAM)
  f.native:SetPoint("RIGHT", f.theme, "LEFT", -4, 0)
  f.native:SetScript("OnClick", function() S.SetNative(not S.Native()) end)
  f.compact = S.IconButton(f, "OpenGuidePickerCompact", { file = S.MEDIA .. "glyphs\\up" }, 16, function() return S.Compact() and "Tracker size: compact" or "Tracker size: normal" end,
    "Compact makes the tracker narrow and short (/og compact).", S.CREAM)
  f.compact:SetPoint("RIGHT", f.native, "LEFT", -4, 0)
  f.compact:SetScript("OnClick", function() S.SetCompact(not S.Compact()) end)

  f.scroll = CreateFrame("ScrollFrame", "OpenGuidePickerScroll", f, "UIPanelScrollFrameTemplate")
  f.scroll:SetPoint("TOPLEFT", 12, -(HEAD + 14)); f.scroll:SetPoint("BOTTOMRIGHT", -36, FOOT)
  f.content = CreateFrame("Frame", nil, f.scroll); f.content:SetSize(LIST_W, 10); f.scroll:SetScrollChild(f.content)

  -- what the selected guide is
  f.card = CreateFrame("Frame", nil, f, "BackdropTemplate")
  f.card:SetPoint("BOTTOMLEFT", 12, 50); f.card:SetPoint("BOTTOMRIGHT", -12, 50); f.card:SetHeight(FOOT - 60)
  S.Panel(f.card, "card", 12)
  f.name = f.card:CreateFontString(nil, "OVERLAY", "GameFontNormal"); S.Font(f.name, "title", 19, S.INK, true)
  f.name:SetPoint("TOPLEFT", 14, -10); f.name:SetPoint("RIGHT", -14, 0); f.name:SetJustifyH("LEFT"); f.name:SetWordWrap(false)
  f.video = S.Button(f.card, "Video", 56, 22, "OpenGuidePickerVideo"); f.video:SetPoint("TOPRIGHT", -10, -8)
  f.video:SetScript("OnClick", function() if sel then P.ShowVideo(sel) end end)
  S.Tip(f.video, "Video", "Shows the link of this guide's video, to copy into your browser.")
  f.meta = f.card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); S.Font(f.meta, "label", 11, S.META, true)
  f.meta:SetPoint("BOTTOMLEFT", 14, 10); f.meta:SetPoint("RIGHT", -14, 0); f.meta:SetJustifyH("LEFT"); f.meta:SetWordWrap(false)
  f.info = f.card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  S.Color(f.info, S.SOFT); f.info:SetShadowOffset(0, 0)
  f.info:SetPoint("TOPLEFT", 14, -34); f.info:SetPoint("BOTTOMRIGHT", -14, 27); f.info:SetJustifyH("LEFT"); f.info:SetJustifyV("TOP")
  f.info:SetSpacing(2)

  f.start = S.Button(f, "Start", 104, 28, "OpenGuidePickerStart", nil, "primary"); f.start:SetPoint("BOTTOMLEFT", 12, 14)
  S.Font(f.start.t, "label", 14, { 1, 1, 1 })
  f.start:SetScript("OnClick", function() if sel then P.Start(sel) end end)
  f.export = S.Button(f, "Export", 62, 26, "OpenGuidePickerExport"); f.export:SetPoint("LEFT", f.start, "RIGHT", 6, 0)
  f.export:SetScript("OnClick", function() if sel then P.Export(sel) end end)
  S.Tip(f.export, "Export", "Shows this guide as a share code to copy.")
  f.edit = S.Button(f, "Edit", 52, 26, "OpenGuidePickerEdit"); f.edit:SetPoint("LEFT", f.export, "RIGHT", 6, 0)
  f.edit:SetScript("OnClick", function() if sel and GF.Builder then f:Hide(); GF.Builder.Edit(sel) end end)
  S.Tip(f.edit, function() return sel and GF.Library.Own(sel) and "Edit" or "Copy and edit" end, "Opens the guide in the builder. A guide you did not make is copied first: the copy is yours.")
  f.del = S.Button(f, "Delete", 60, 26, "OpenGuidePickerDelete"); f.del:SetPoint("LEFT", f.edit, "RIGHT", 6, 0)
  f.del:SetScript("OnClick", function() if sel and GF.Library.Remove(sel) then if GF.Run.Guide() == nil or GF.Char().run.id == sel then GF.Run.Stop() end sel = nil; P.Refresh() end end)
  f.imp = S.Button(f, "Import", 62, 26, "OpenGuidePickerImport"); f.imp:SetPoint("BOTTOMRIGHT", -12, 14)
  f.imp:SetScript("OnClick", function() P.ImportBox() end)
  S.Tip(f.imp, "Import", "Add a guide from a share code.")
  f.new = S.Button(f, "New", 50, 26, "OpenGuidePickerNew"); f.new:SetPoint("RIGHT", f.imp, "LEFT", -6, 0)
  f.new:SetScript("OnClick", function() if GF.Builder then f:Hide(); GF.Builder.New() end end)
  S.Tip(f.new, "New guide", "Opens the guide builder: make your own guide in the game, then share it.")
  f:SetScript("OnShow", P.Refresh)
  f:Hide()
  rows = {}
  return f
end

function P.Refresh()
  if not f or not f:IsShown() then return end
  f.theme.icon:SetTexture(S.MEDIA .. (S.light and "moon" or "sun"))
  S.Glyph(f.compact.icon, S.Compact() and "expand" or "up")
  local list = GF.Library.List()
  if sel and not GF.Library.Get(sel) then sel = nil end
  local run = GF.Char().run
  local cur = run and run.id
  if not sel then sel = cur or (list[1] and list[1].guide.id) end
  for _, r in ipairs(rows) do r:Hide() end
  for i, e in ipairs(list) do
    local g = e.guide
    local n = #g.steps
    rows[i] = rows[i] or Row(i)
    local r = rows[i]
    r.id = g.id
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", f.content, "TOPLEFT", ((i - 1) % COLS) * (PW + GAP), -math.floor((i - 1) / COLS) * (PH + GAP))
    local scene = GF.Scenes.Of(g)
    r.art:SetTexture(GF.Scenes.Poster(scene)); r.art:SetTexCoord(0, 1, r.art.top, .86)
    local band = GF.Scenes.BAND[scene]
    r.band:SetColorTexture(band[1], band[2], band[3], 1)
    local side = SIDE[g.faction or ""]
    r.flag:SetShown(side ~= nil); r.side:SetText(side and g.faction or "")
    if side then r.flag:SetVertexColor(side[1], side[2], side[3]) end
    S.SetText(r.title, g.title)
    S.SetText(r.sub, Where(g))
    local following, step = cur == g.id, 0
    r.level.Set(not following and g.minLevel and g.minLevel > 1 and ("Level " .. g.minLevel .. "+") or nil)
    local parts = GF.Guide.Parts(g)
    if following and parts[1] then
      local done, k = 0, 1
      for i, p in ipairs(GF.Run.PartList()) do done = done + p.done; if p.current then k = i end end
      r.steps.Set(done >= n and "Finished" or ("Part %d of %d"):format(k, #parts))
      r.prog:SetValue(done / n)
    elseif following then
      step = math.min(run.step or 1, n + 1)
      r.steps.Set(step > n and "Finished" or ("Step %d of %d"):format(step, n))
      r.prog:SetValue((step - 1) / n)
    else
      r.steps.Set(parts[1] and ("%d parts"):format(#parts) or ("%d steps"):format(n))
    end
    r.prog:SetShown(following)
    r.level:ClearAllPoints(); r.level:SetPoint("BOTTOMLEFT", r.band, "BOTTOMLEFT", 9, 8)
    r.steps:ClearAllPoints()
    if r.level:IsShown() then r.steps:SetPoint("LEFT", r.level, "RIGHT", 5, 0) else r.steps:SetPoint("BOTTOMLEFT", r.band, "BOTTOMLEFT", 9, 8) end
    local edge = sel == g.id and S.FLAG or S.FRAME
    r.frame:SetColorTexture(edge[1], edge[2], edge[3], 1)
    r:Show()
  end
  local y = -math.ceil(#list / COLS) * (PH + GAP)
  f.content:SetHeight(math.max(10, -y))
  local sb = _G["OpenGuidePickerScrollScrollBar"]
  if sb then sb:SetShown(-y > f.scroll:GetHeight() + 1) end

  local g = sel and GF.Library.Get(sel)
  if g then
    local secs = GF.Guide.Sections(g)
    local meta = { "by " .. (g.author or "no author") .. (GF.Library.Mine(g.id) and " (yours)" or ""), ("%d steps"):format(#g.steps) }
    local parts = GF.Guide.Parts(g)
    if parts[1] then meta[#meta + 1] = ("%d parts, in any order"):format(#parts)
    elseif #secs > 1 then meta[#meta + 1] = ("%d sections"):format(#secs) end
    if g.minLevel and g.minLevel > 1 then meta[#meta + 1] = "level " .. g.minLevel .. "+" end
    if g.faction and g.faction ~= "both" then meta[#meta + 1] = g.faction .. " only" end
    f.video:SetShown(g.video ~= nil)
    f.name:SetPoint("RIGHT", g.video and -76 or -14, 0)
    S.SetText(f.name, g.title)
    f.info:SetText(g.desc or "No description.")
    S.SetText(f.meta, table.concat(meta, "  -  "))
    f.start:SetText(cur == g.id and "Continue" or "Start")
    f.start:Show(); f.export:Show(); f.edit:Show()
    f.edit:SetText(GF.Library.Own(g.id) and "Edit" or "Copy")
    f.del:SetShown(GF.DB().guides and GF.DB().guides[g.id] ~= nil)
  else
    f.name:SetText("No guide yet")
    f.info:SetText("Import a share code to add one, or make your own with New."); f.meta:SetText("")
    f.video:Hide(); f.start:Hide(); f.export:Hide(); f.del:Hide(); f.edit:Hide()
  end
end

function P.Show() P.Create(); f:Show() end
function P.Toggle() P.Create(); if f:IsShown() then f:Hide() else f:Show() end end
