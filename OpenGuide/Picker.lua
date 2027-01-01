-- Open Guide: the main window: the guides as posters, sorted on shelves (Category.lua), and a page for each guide with all about it and
-- its buttons. The corner at the bottom right changes its size. Import / export share codes here.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local P = {}
GF.Picker = P

local W, H = 740, 610                   -- the size it has first; the player's own is kept (ui.pickerSize)
local MIN_W, MIN_H, MAX_W, MAX_H = 560, 430, 1240, 920
local HEAD, FOOT, RAIL, GAP = 84, 54, 164, 10 -- the picture on top, the buttons at the bottom, the shelves on the left, between posters
local POSTER, ART = 162, 100            -- a poster is at least this wide; the height of its picture
local PH = 4 + ART + 96 + 4
local PAGE_HEAD = 132                   -- the picture of a guide's page
local S = GF.Tracker.Style
local f, rows, box, page
local open                              -- the guide whose page is shown; nil: the posters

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
-- a text to copy: the game cannot open a browser or send anything
function P.ShowText(title, help, note, text)
  local b = Box()
  b.title:SetText(title); b.help:SetText(help)
  b.ok:Hide(); b.msg:SetText(note)
  b.edit:SetText(text); b:Show(); b.edit:SetFocus(); b.edit:HighlightText()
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
    b:Hide(); open = g.id; P.Show(); P.Refresh()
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
  r:SetHeight(PH)
  r.frame = r:CreateTexture(nil, "BACKGROUND"); r.frame:SetAllPoints()
  r.art = r:CreateTexture(nil, "BORDER"); r.art:SetPoint("TOPLEFT", 4, -4); r.art:SetPoint("TOPRIGHT", -4, -4); r.art:SetHeight(ART)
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
  r:SetScript("OnClick", function(self) P.Open(self.id) end)
  return r
end

-- a shelf of the list on the left
local function Shelf(i)
  local r = CreateFrame("Button", "OpenGuidePickerShelf" .. i, f.rail)
  r:SetSize(RAIL, 27); r:SetPoint("TOPLEFT", 0, -(i - 1) * 29)
  r.on = r:CreateTexture(nil, "BACKGROUND"); r.on:SetAllPoints(); S.Fill(r.on, S.PICKED)
  r.edge = r:CreateTexture(nil, "BORDER"); r.edge:SetPoint("TOPLEFT"); r.edge:SetPoint("BOTTOMLEFT"); r.edge:SetWidth(3); S.Fill(r.edge, S.FLAG)
  local over = r:CreateTexture(nil, "HIGHLIGHT"); over:SetAllPoints(); S.Fill(over, S.HOVER)
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(15, 15); r.icon:SetPoint("LEFT", 9, 0); S.Dye(r.icon, S.INK)
  r.count = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "label", 12, S.SOFT, true); r.count:SetPoint("RIGHT", -8, 0)
  r.name = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "label", 13, S.INK, true)
  r.name:SetPoint("LEFT", 30, 0); r.name:SetPoint("RIGHT", r.count, "LEFT", -4, 0); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
  r:SetScript("OnClick", function(self) GF.DB().ui.shelf = self.key ~= "all" and self.key or nil; f.scroll:SetVerticalScroll(0); P.Refresh() end)
  return r
end

function P.Start(id)
  local fresh = GF.Run.Place(id) == nil
  local from = fresh and GF.ProfGuides and GF.ProfGuides.StartStep(GF.Library.Get(id)) or nil
  if GF.Run.Start(id, from) then
    if f then f:Hide() end
    if fresh then GF.Tracker.ShowParts() end -- pick where to begin
  end
end
-- one guide's page / back to the posters
function P.Open(id) open = GF.Library.Get(id) and id or nil; if page then page.scroll:SetVerticalScroll(0) end; P.Refresh() end

-- a button that asks once more before it does something that cannot be undone
local function Sure(b, text, fn)
  b.label = text
  b:SetScript("OnClick", function(self)
    if self.asked and GetTime() - self.asked < 4 then self.asked = nil; self:SetText(self.label); fn() return end
    local at = GetTime()
    self.asked = at; self:SetText("Sure?")
    C_Timer.After(4, function() if self.asked == at then self.asked = nil; self:SetText(self.label) end end)
  end)
end

-- the page of a guide
local function Page()
  if page then return page end
  page = CreateFrame("Frame", "OpenGuidePickerPage", f, "BackdropTemplate")
  page:SetAllPoints(); page:SetFrameLevel(f:GetFrameLevel() + 20); page:EnableMouse(true)
  page:RegisterForDrag("LeftButton")
  page:SetScript("OnDragStart", function() f:StartMoving() end); page:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
  S.Panel(page, "panel", 16)
  page.banner = S.Banner(page, 4, PAGE_HEAD, .38)
  page.back = S.Button(page, "Guides", 78, 24, "OpenGuidePickerBack"); page.back:SetPoint("TOPLEFT", 14, -14)
  page.back.t:SetPoint("CENTER", 6, 0)
  local way = page.back:CreateTexture(nil, "OVERLAY"); way:SetSize(13, 13); way:SetPoint("LEFT", 9, 0); S.Glyph(way, "left"); way:SetVertexColor(S.CREAM[1], S.CREAM[2], S.CREAM[3])
  page.back:SetScript("OnClick", function() P.Open(nil) end)
  page.close = S.IconButton(page, "OpenGuidePickerPageClose", S.ART.close, 16, "Close"); page.close:SetPoint("TOPRIGHT", -9, -10)
  page.close:SetScript("OnClick", function() f:Hide() end)
  page.title = S.Font(page:CreateFontString(nil, "OVERLAY", "GameFontNormal"), "title", 26, S.CREAM)
  page.title:SetPoint("BOTTOMLEFT", page, "TOPLEFT", 18, -PAGE_HEAD + 24); page.title:SetPoint("BOTTOMRIGHT", page, "TOPRIGHT", -18, -PAGE_HEAD + 24); page.title:SetJustifyH("LEFT")
  page.title:SetWordWrap(true); if page.title.SetMaxLines then page.title:SetMaxLines(2) end
  page.where = S.Font(page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), "label", 13, S.GOLD)
  page.where:SetPoint("BOTTOMLEFT", page, "TOPLEFT", 18, -PAGE_HEAD + 6); page.where:SetPoint("BOTTOMRIGHT", page, "TOPRIGHT", -18, -PAGE_HEAD + 6); page.where:SetJustifyH("LEFT"); page.where:SetWordWrap(false)
  page.head = CreateFrame("Frame", nil, page) -- how far the player is
  page.head:SetPoint("TOPLEFT", 18, -PAGE_HEAD - 12); page.head:SetPoint("TOPRIGHT", -18, -PAGE_HEAD - 12); page.head:SetHeight(26)
  page.at = S.Font(page.head:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "label", 13, S.INK, true); page.at:SetPoint("TOPLEFT")
  page.pct = S.Font(page.head:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "label", 13, S.INK, true); page.pct:SetPoint("TOPRIGHT")
  page.prog = S.Progress(page.head, 4, true); page.prog:SetPoint("BOTTOMLEFT"); page.prog:SetPoint("BOTTOMRIGHT")

  page.scroll = CreateFrame("ScrollFrame", "OpenGuidePickerPageScroll", page, "UIPanelScrollFrameTemplate")
  page.scroll:SetPoint("BOTTOMRIGHT", -36, FOOT)
  page.body = CreateFrame("Frame", nil, page.scroll); page.body:SetSize(100, 10); page.scroll:SetScrollChild(page.body)
  page.desc = S.Font(page.body:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "body", 14, S.INK, true)
  page.desc:SetPoint("TOPLEFT", 0, 0); page.desc:SetJustifyH("LEFT"); page.desc:SetWordWrap(true); page.desc:SetSpacing(3)
  page.facts, page.lines = {}, {}
  page.listHead = S.Font(page.body:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "title", 17, S.INK, true)

  page.start = S.Button(page, "Start", 128, 28, "OpenGuidePickerStart", nil, "primary"); page.start:SetPoint("BOTTOMLEFT", 14, 14)
  S.Font(page.start.t, "label", 14, { 1, 1, 1 })
  page.start:SetScript("OnClick", function() if open then P.Start(open) end end)
  page.again = S.Button(page, "Start over", 78, 26, "OpenGuidePickerAgain")
  Sure(page.again, "Start over", function() if open then GF.Run.Forget(open); P.Start(open) end end)
  S.Tip(page.again, "Start over", "Forgets your place in this guide and starts it from the beginning.")
  page.video = S.Button(page, "Video", 56, 26, "OpenGuidePickerVideo")
  page.video:SetScript("OnClick", function() if open then P.ShowVideo(open) end end)
  S.Tip(page.video, "Video", "Shows the link of this guide's video, to copy into your browser.")
  page.export = S.Button(page, "Export", 62, 26, "OpenGuidePickerExport")
  page.export:SetScript("OnClick", function() if open then P.Export(open) end end)
  S.Tip(page.export, "Export", "Shows this guide as a share code to copy.")
  page.edit = S.Button(page, "Edit", 56, 26, "OpenGuidePickerEdit")
  page.edit:SetScript("OnClick", function() if open and GF.Builder then f:Hide(); GF.Builder.Edit(open) end end)
  S.Tip(page.edit, function() return open and GF.Library.Own(open) and "Edit" or "Copy and edit" end, "Opens the guide in the builder. A guide you did not make is copied first: the copy is yours.")
  page.del = S.Button(page, "Delete", 62, 26, "OpenGuidePickerDelete"); page.del:SetPoint("BOTTOMRIGHT", -30, 14)
  Sure(page.del, "Delete", function()
    local id = open
    if not (id and GF.Library.Remove(id)) then return end
    if GF.Char().run.id == id then GF.Run.Stop() end
    P.Open(nil)
  end)
  page:Hide()
  return page
end

-- the panel of the page lets a little through: what belongs to the list is hidden while a page is open
local function ShowList(on)
  for _, r in ipairs({ f.rail, f.scroll, f.new, f.imp, f.auto, f.compact, f.native, f.theme, f.close, f.icon, f.title, f.help }) do r:SetShown(on) end
  if not on then f.none:Hide() end
end

-- a line "Zones   Westfall, Elwynn Forest"
local function Fact(k)
  local r = page.facts[k]
  if not r then
    r = { name = S.Font(page.body:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "label", 13, S.META, true),
      value = S.Font(page.body:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "body", 13, S.INK, true) }
    r.value:SetJustifyH("LEFT"); r.value:SetWordWrap(true)
    page.facts[k] = r
  end
  return r
end
-- a part (a click goes to it) or a section, with how much of it is done
local function Line(k)
  local r = page.lines[k]
  if r then return r end
  r = CreateFrame("Button", "OpenGuidePickerPart" .. k, page.body)
  r:SetHeight(24)
  local over = r:CreateTexture(nil, "HIGHLIGHT"); over:SetAllPoints(); S.Fill(over, S.HOVER)
  local rule = r:CreateTexture(nil, "BACKGROUND"); rule:SetPoint("BOTTOMLEFT"); rule:SetPoint("BOTTOMRIGHT"); rule:SetHeight(1); S.Fill(rule, S.GROOVE)
  r.no = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "title", 14, S.META, true); r.no:SetPoint("LEFT", 2, 0); r.no:SetWidth(22); r.no:SetJustifyH("RIGHT")
  r.count = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "label", 12, S.SOFT, true); r.count:SetPoint("RIGHT", -4, 0)
  r.check = r:CreateTexture(nil, "ARTWORK"); r.check:SetSize(14, 14); r.check:SetPoint("RIGHT", -4, 0); S.Glyph(r.check, "check"); S.Dye(r.check, S.LEAF)
  r.name = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "body", 13, S.INK, true)
  r.name:SetPoint("LEFT", 32, 0); r.name:SetPoint("RIGHT", -70, 0); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
  r:SetScript("OnClick", function(self) if self.part and open and GF.Run.Start(open) then GF.Run.GoPart(self.part); f:Hide() end end)
  page.lines[k] = r
  return r
end

local function FillPage(g)
  Page()
  ShowList(false)
  local id = g.id
  page.id = id
  local wide = f:GetWidth()
  local scene = GF.Scenes.Of(g)
  page.banner.Set(GF.Scenes.Wide(scene), wide - 8)
  S.SetText(page.title, g.title); S.SetText(page.where, Where(g))
  -- his place in it
  local p = GF.Run.Progressed(id)
  page.head:SetShown(p ~= nil)
  if p then
    local over = p.done >= p.total
    page.at:SetText(over and "Finished" or p.parts and ("Part %d of %d, %d of %d steps done"):format(p.part or 1, p.parts, p.done, p.total) or ("Step %d of %d"):format(p.step, p.total))
    page.pct:SetText(("%d %%"):format(math.floor(p.done / p.total * 100 + .5))); page.prog:SetValue(p.done / p.total)
  end
  page.scroll:SetPoint("TOPLEFT", 18, -PAGE_HEAD - (p and 50 or 14))
  local w = wide - 18 - 40
  page.body:SetWidth(w)
  page.desc:SetWidth(w); S.SetText(page.desc, g.desc or "No description.")
  local y = page.desc:GetStringHeight() + 14
  -- the facts
  local parts, secs = GF.Guide.Parts(g), GF.Guide.Sections(g)
  local kind
  for _, c in ipairs(GF.Category.LIST) do if c.key == GF.Category.Of(g) then kind = c.name end end
  local facts = { { "Author", (g.author or "not given") .. (GF.Library.Mine(id) and " (yours)" or "") }, { "Kind", kind },
    { "Level", g.minLevel and g.minLevel > 1 and (g.minLevel .. " and up") or "any" }, { "Faction", g.faction and g.faction ~= "both" and g.faction or "both" },
    { "Steps", tostring(#g.steps) } }
  local n = 0
  for _, fact in ipairs(facts) do
    n = n + 1
    local r = Fact(n)
    r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", 0, -y); r.name:SetText(fact[1]); r.name:Show()
    r.value:ClearAllPoints(); r.value:SetPoint("TOPLEFT", 84, -y); r.value:SetWidth(w - 84); S.SetText(r.value, fact[2]); r.value:Show()
    y = y + math.max(18, r.value:GetStringHeight() + 5)
  end
  for i = n + 1, #page.facts do page.facts[i].name:Hide(); page.facts[i].value:Hide() end
  -- what is in it: the parts, else the sections
  local list = {}
  if parts[1] then
    for k, e in ipairs(GF.Run.PartList(id)) do list[k] = { name = e.name, done = e.done, total = e.total, part = k } end
  elseif #secs > 1 then
    for k, sec in ipairs(secs) do local total = sec.to - sec.from + 1; list[k] = { name = sec.name, total = total, done = math.max(0, math.min(total, (p and p.done or 0) - sec.from + 1)) } end
  end
  page.listHead:SetShown(list[1] ~= nil)
  if list[1] then
    y = y + 10
    page.listHead:ClearAllPoints(); page.listHead:SetPoint("TOPLEFT", 0, -y)
    page.listHead:SetText(parts[1] and ("%d parts, in any order"):format(#list) or ("%d sections"):format(#list))
    y = y + 24
  end
  for k, e in ipairs(list) do
    local r = Line(k)
    r.part = e.part; r:EnableMouse(e.part ~= nil)
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetWidth(w)
    r.no:SetText(k); S.SetText(r.name, e.name)
    local over = e.done >= e.total
    r.check:SetShown(over); r.count:SetText(over and "" or e.done > 0 and ("%d/%d"):format(e.done, e.total) or ("%d step%s"):format(e.total, e.total == 1 and "" or "s"))
    r:Show(); y = y + 24
  end
  for k = #list + 1, #page.lines do page.lines[k]:Hide() end
  page.body:SetHeight(y + 6)
  local sb = _G["OpenGuidePickerPageScrollScrollBar"]
  if sb then sb:SetShown(y + 6 > page.scroll:GetHeight() + 1) end
  -- the buttons, one after the other
  local begun = p ~= nil and (p.done > 0 or GF.Char().run.id == id)
  page.start:SetText(begun and p.done < p.total and "Continue" or begun and "Open" or "Start")
  page.edit:SetText(GF.Library.Own(id) and "Edit" or "Copy")
  page.again:SetShown(p ~= nil and p.done > 0); page.video:SetShown(g.video ~= nil)
  page.del:SetShown(GF.Library.Saved(id))
  local last = page.start
  for _, b in ipairs({ page.again, page.video, page.export, page.edit }) do
    if b:IsShown() then b:ClearAllPoints(); b:SetPoint("LEFT", last, "RIGHT", 6, 0); last = b end
  end
  page:Show()
end

function P.Create()
  if f then return f end
  f = Window("OpenGuidePicker", W, H, "MEDIUM")
  local size = GF.DB().ui.pickerSize
  local function Fit(v, low, high, room) return math.max(low, math.min(high, type(room) == "number" and room > low and room - 20 or high, v)) end
  f:SetSize(Fit(size and size[1] or W, MIN_W, MAX_W, UIParent:GetWidth()), Fit(size and size[2] or H, MIN_H, MAX_H, UIParent:GetHeight()))
  f:SetResizable(true)
  if f.SetResizeBounds then f:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H) end
  f.banner = S.Banner(f, 4, HEAD, .3)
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
  f.auto = S.IconButton(f, "OpenGuidePickerAuto", { file = S.MEDIA .. "glyphs\\accept" }, 16, function() return GF.Auto.On() and "Quests of the step: automatic" or "Quests of the step: by hand" end,
    "Automatic takes and hands in the quests of the current step when you talk to their NPC. You still choose the rewards, and Shift leaves it to you (/og auto).", S.CREAM)
  f.auto:SetPoint("RIGHT", f.compact, "LEFT", -4, 0)
  f.auto:SetScript("OnClick", function() GF.Auto.Toggle() end)

  f.rail = CreateFrame("Frame", nil, f); f.rail:SetPoint("TOPLEFT", 12, -(HEAD + 14)); f.rail:SetPoint("BOTTOMLEFT", 12, FOOT); f.rail:SetWidth(RAIL)
  f.shelves = {}
  f.scroll = CreateFrame("ScrollFrame", "OpenGuidePickerScroll", f, "UIPanelScrollFrameTemplate")
  f.scroll:SetPoint("TOPLEFT", 12 + RAIL + 12, -(HEAD + 14)); f.scroll:SetPoint("BOTTOMRIGHT", -36, FOOT)
  f.content = CreateFrame("Frame", nil, f.scroll); f.content:SetSize(10, 10); f.scroll:SetScrollChild(f.content)
  f.none = S.Font(f:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "body", 14, S.INK, true)
  f.none:SetPoint("TOPLEFT", f.scroll, "TOPLEFT", 6, -10); f.none:SetText("No guide yet. Import a share code to add one, or make your own with New.")

  f.imp = S.Button(f, "Import", 72, 26, "OpenGuidePickerImport"); f.imp:SetPoint("BOTTOMRIGHT", -30, 14)
  f.imp:SetScript("OnClick", function() P.ImportBox() end)
  S.Tip(f.imp, "Import", "Add a guide from a share code.")
  f.new = S.Button(f, "New", 60, 26, "OpenGuidePickerNew"); f.new:SetPoint("RIGHT", f.imp, "LEFT", -6, 0)
  f.new:SetScript("OnClick", function() if GF.Builder then f:Hide(); GF.Builder.New() end end)
  S.Tip(f.new, "New guide", "Opens the guide builder: make your own guide in the game, then share it.")

  -- the corner that changes the size
  f.grip = CreateFrame("Button", "OpenGuidePickerGrip", f)
  f.grip:SetSize(16, 16); f.grip:SetPoint("BOTTOMRIGHT", -5, 5); f.grip:SetFrameLevel(f:GetFrameLevel() + 40)
  f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up"); f.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  f.grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  f.grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
  f.grip:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    GF.DB().ui.pickerSize = { math.floor(f:GetWidth() + .5), math.floor(f:GetHeight() + .5) }
    P.Refresh()
  end)
  S.Tip(f.grip, "Drag to change the size")
  f:SetScript("OnSizeChanged", function() -- once a frame at most: a drag tells it many times
    if f.late then return end
    f.late = true
    C_Timer.After(0, function() f.late = nil; P.Refresh() end)
  end)
  f:SetScript("OnShow", function() GF.Tracker.CloseMenu(); P.Refresh() end)
  f:Hide()
  rows = {}
  return f
end

function P.Refresh()
  if not f or not f:IsShown() then return end
  local g = open and GF.Library.Get(open)
  if g then return FillPage(g) end
  open = nil
  if page then page:Hide() end
  ShowList(true)
  local wide = f:GetWidth()
  f.banner.Set(S.MEDIA .. "world", wide - 8, .55)
  f.theme.icon:SetTexture(S.MEDIA .. (S.light and "moon" or "sun"))
  S.Glyph(f.compact.icon, S.Compact() and "expand" or "up")
  f.auto.icon:SetAlpha(GF.Auto.On() and 1 or .45)

  -- the shelves
  local all = GF.Library.List()
  local shelves, key = GF.Category.Shelves(all), GF.DB().ui.shelf or "all"
  local known = false
  for _, c in ipairs(shelves) do known = known or c.key == key end
  if not known then key = "all" end -- its last guide is gone
  for i, c in ipairs(shelves) do
    f.shelves[i] = f.shelves[i] or Shelf(i)
    local r = f.shelves[i]
    r.key = c.key
    S.Glyph(r.icon, c.glyph); r.name:SetText(c.name); r.count:SetText(c.count)
    r.on:SetShown(c.key == key); r.edge:SetShown(c.key == key); r:Show()
  end
  for i = #shelves + 1, #f.shelves do f.shelves[i]:Hide() end
  local list = {}
  for _, e in ipairs(all) do if GF.Category.Has(key, e) then list[#list + 1] = e end end
  f.none:SetShown(#list == 0)

  -- as many posters in a row as there is room for, all of one width
  local room = wide - (12 + RAIL + 12) - 36
  local cols = math.max(1, math.floor((room + GAP) / (POSTER + GAP)))
  local pw = math.floor((room - (cols - 1) * GAP) / cols)
  f.content:SetWidth(room)
  local cur = GF.Char().run and GF.Char().run.id
  for _, r in ipairs(rows) do r:Hide() end
  for i, e in ipairs(list) do
    local g = e.guide
    local n = #g.steps
    rows[i] = rows[i] or Row(i)
    local r = rows[i]
    r.id = g.id
    r:SetWidth(pw)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", f.content, "TOPLEFT", ((i - 1) % cols) * (pw + GAP), -math.floor((i - 1) / cols) * (PH + GAP))
    local scene = GF.Scenes.Of(g)
    r.art:SetTexture(GF.Scenes.Poster(scene)); r.art:SetTexCoord(0, 1, .86 - ART / (pw - 8), .86)
    local band = GF.Scenes.BAND[scene]
    r.band:SetColorTexture(band[1], band[2], band[3], 1)
    local side = SIDE[g.faction or ""]
    r.flag:SetShown(side ~= nil); r.side:SetText(side and g.faction or "")
    if side then r.flag:SetVertexColor(side[1], side[2], side[3]) end
    S.SetText(r.title, g.title)
    S.SetText(r.sub, Where(g))
    local p, parts = GF.Run.Progressed(g.id), GF.Guide.Parts(g)
    r.level.Set(not p and g.minLevel and g.minLevel > 1 and ("Level " .. g.minLevel .. "+") or nil)
    if p then
      r.steps.Set(p.done >= n and "Finished" or p.parts and ("Part %d of %d"):format(p.part or 1, p.parts) or ("Step %d of %d"):format(p.step, n))
      r.prog:SetValue(p.done / n)
    else
      r.steps.Set(parts[1] and ("%d parts"):format(#parts) or ("%d steps"):format(n))
    end
    r.prog:SetShown(p ~= nil)
    r.level:ClearAllPoints(); r.level:SetPoint("BOTTOMLEFT", r.band, "BOTTOMLEFT", 9, 8)
    r.steps:ClearAllPoints()
    if r.level:IsShown() then r.steps:SetPoint("LEFT", r.level, "RIGHT", 5, 0) else r.steps:SetPoint("BOTTOMLEFT", r.band, "BOTTOMLEFT", 9, 8) end
    local edge = cur == g.id and S.FLAG or S.FRAME -- red: the one in the tracker
    r.frame:SetColorTexture(edge[1], edge[2], edge[3], 1)
    r:Show()
  end
  local high = math.ceil(#list / cols) * (PH + GAP)
  f.content:SetHeight(math.max(10, high))
  local sb = _G["OpenGuidePickerScrollScrollBar"]
  if sb then sb:SetShown(high > f.scroll:GetHeight() + 1) end
end

function P.Show() P.Create(); f:Show() end
function P.Toggle() P.Create(); if f:IsShown() then f:Hide() else f:Show() end end
-- the page follows the guide while both are on the screen
GF.Run.Subscribe(function() if open and f and f:IsShown() then P.Refresh() end end)
