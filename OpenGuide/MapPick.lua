-- Open Guide: pick a spot on the world map (the builder's "Spot" button).
-- MP.Start(o) opens the world map on o.map (else the player's map) and lays a click catcher over the map's canvas:
--   left click on a zone map        = that spot: o.onPick(map, x, y) with x, y in map percent (0-100), then the map closes
--   left click on a continent/world = opens the zone under the cursor (a spot is always on a zone or city map)
--   right click                     = one map up (as the map itself does)
--   Esc / closing the map / Cancel  = nothing picked (o.onCancel)
-- A red map pin shows the spot the step has now (o.at) with its numbers when its map is shown;
-- the bar over the map says what is under the cursor.
-- Uses only the map's own frame (WorldMapFrame: ScrollContainer, GetNormalizedCursorPosition, SetMapID, GetCanvas).
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local MP = {}
GF.MapPick = MP

local catcher, bar, pin
local cur                           -- the open pick: the options of MP.Start

local function Try(fn, ...) local ok, a, b, c = pcall(fn, ...); if ok then return a, b, c end end
local function Info(map) return map and Try(C_Map.GetMapInfo, map) or nil end
local function Name(map) local i = Info(map); return i and i.name or ("map " .. tostring(map)) end
local PIN = "Interface\\AddOns\\OpenGuide\\Media\\pin"   -- a red map pin, its tip at the bottom (tools/make_pin.py)

-- the pin as text, for buttons and labels
function MP.Icon(size)
  size = size or 14
  return ("|T%s:%d:%d|t"):format(PIN, size, size)
end

local function MapID() return WorldMapFrame and (WorldMapFrame.GetMapID and WorldMapFrame:GetMapID() or WorldMapFrame.mapID) end

-- a map a spot can be on: a zone, a city, a dungeon map (not the world or a continent)
function MP.Pickable(map)
  local i = Info(map)
  if not i then return false end
  local cont = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
  return (i.mapType or 3) > cont
end

-- the cursor on the shown map, 0-1, or nil when it is off the map
local function Cursor()
  local sc = WorldMapFrame and WorldMapFrame.ScrollContainer
  if not (sc and sc:IsMouseOver()) then return end
  local x, y = WorldMapFrame:GetNormalizedCursorPosition()
  if not (x and y) or x < 0 or x > 1 or y < 0 or y > 1 then return end
  return x, y
end

local function Pin()
  local at = cur and cur.at
  local canvas = WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas()
  if not (pin and canvas) then return end
  if not (at and at.map == MapID()) then pin:Hide(); return end
  if pin:GetParent() ~= canvas then pin:SetParent(canvas) end
  -- over the map's own pins (the player's arrow sits on a spot taken where the author stood)
  pin:SetFrameStrata(catcher:GetFrameStrata()); pin:SetFrameLevel(catcher:GetFrameLevel() + 5)
  -- the canvas is scaled when the map zooms: keep the pin the same size on screen
  local s = canvas:GetEffectiveScale() / UIParent:GetEffectiveScale()
  pin:SetScale(1 / (s > 0 and s or 1))
  local scale = pin:GetScale()
  pin:ClearAllPoints()
  -- the pin's tip (its bottom) on the spot
  pin:SetPoint("BOTTOM", canvas, "TOPLEFT", canvas:GetWidth() * at.x / 100 / scale, -canvas:GetHeight() * at.y / 100 / scale)
  pin.text:SetText(("%.1f, %.1f"):format(at.x or 0, at.y or 0))
  pin:Show()
end

local function Bar()
  if not (bar and cur) then return end
  local map = MapID()
  local x, y = Cursor()
  local line
  if not MP.Pickable(map) then
    local child = x and Try(C_Map.GetMapInfoAtPosition, map, x, y)
    line = child and ("Click to open |cffffffff" .. child.name .. "|r") or "Click a zone to open it"
  elseif x then
    line = ("Click: |cffffffff%s %.1f, %.1f|r"):format(Name(map), x * 100, y * 100)
  else
    line = "Click the spot on |cffffffff" .. Name(map) .. "|r"
  end
  bar.text:SetText((cur.title and (cur.title .. ":  ") or "") .. line)
  bar.hint:SetText("Right click: map up   Esc: cancel")
end

local function Close(picked)
  local o = cur
  cur = nil
  if catcher then catcher:Hide() end
  if bar then bar:Hide() end
  if pin then pin:Hide() end
  if o and not picked and o.onCancel then GF.Safe(o.onCancel) end
  if WorldMapFrame and WorldMapFrame:IsShown() then
    if HideUIPanel then HideUIPanel(WorldMapFrame) else WorldMapFrame:Hide() end
  end
  if o and o.onDone then GF.Safe(o.onDone, picked) end
end
MP.Cancel = function() Close(false) end

-- what a click on the map does (also used by /og build mappick <x> <y>: x, y in percent)
function MP.Click(button, x, y)
  if not cur then return end
  local map = MapID()
  if button == "RightButton" then
    local i = Info(map)
    if i and i.parentMapID and i.parentMapID > 0 then WorldMapFrame:SetMapID(i.parentMapID) end
    return
  end
  if not (x and y) then return end
  if not MP.Pickable(map) then
    local child = Try(C_Map.GetMapInfoAtPosition, map, x, y)
    if child and child.mapID and child.mapID ~= map then WorldMapFrame:SetMapID(child.mapID) end
    return
  end
  local o = cur
  local px, py = math.floor(x * 1000 + .5) / 10, math.floor(y * 1000 + .5) / 10
  Close(true)
  if o.onPick then GF.Safe(o.onPick, map, px, py) end
end

local function Make()
  local sc = WorldMapFrame.ScrollContainer
  catcher = CreateFrame("Frame", "OpenGuideMapPick", sc)
  catcher:SetAllPoints(sc)
  catcher:SetFrameLevel(sc:GetFrameLevel() + 3000)
  catcher:EnableMouse(true)
  catcher:SetScript("OnMouseUp", function(_, button)
    local x, y = Cursor()
    GF.Safe(MP.Click, button, x, y)
  end)
  local t = 0
  catcher:SetScript("OnUpdate", function(_, e)
    t = t + e
    if t < .05 then return end
    t = 0
    GF.Safe(Bar); GF.Safe(Pin)
  end)
  catcher:Hide()

  bar = CreateFrame("Frame", "OpenGuideMapPickBar", WorldMapFrame, "BackdropTemplate")
  bar:SetSize(520, 46)
  bar:SetPoint("TOP", sc, "TOP", 0, -6)
  bar:SetFrameLevel(catcher:GetFrameLevel() + 10)
  if GF.Tracker and GF.Tracker.Style then GF.Tracker.Style.Panel(bar, "panel", 12) end
  bar:EnableMouse(true)
  bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  bar.text:SetPoint("TOPLEFT", 12, -8); bar.text:SetPoint("RIGHT", -150, 0); bar.text:SetJustifyH("LEFT"); bar.text:SetWordWrap(false)
  bar.hint = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  bar.hint:SetPoint("TOPLEFT", 12, -27); bar.hint:SetJustifyH("LEFT")
  local S = GF.Tracker and GF.Tracker.Style
  local function Button(text, w, fn, name)
    local b = S and S.Button(bar, text, w, 22, name) or CreateFrame("Button", name, bar, "UIPanelButtonTemplate")
    if not S then b:SetSize(w, 22); b:SetText(text) end
    b:SetScript("OnClick", function() GF.Safe(fn) end)
    return b
  end
  bar.cancel = Button("Cancel", 60, MP.Cancel, "OpenGuideMapPickCancel")
  bar.cancel:SetPoint("RIGHT", -10, 0)
  bar.here = Button("My spot", 70, function()
    local o = cur
    local map, x, y = GF.Run.Env.pos()
    if not map then return end
    Close(true)
    if o and o.onPick then GF.Safe(o.onPick, map, x, y) end
  end, "OpenGuideMapPickHere")
  bar.here:SetPoint("RIGHT", bar.cancel, "LEFT", -6, 0)
  bar:Hide()

  pin = CreateFrame("Frame", "OpenGuideMapPickPin", WorldMapFrame:GetCanvas())
  pin.tex = pin:CreateTexture(nil, "OVERLAY")
  pin.tex:SetAllPoints()
  pin.tex:SetTexture(PIN)
  pin:SetSize(32, 32)
  -- the spot's numbers under the pin, on a dark plate so they read on any map
  pin.text = pin:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pin.text:SetPoint("TOP", pin, "BOTTOM", 0, -3)
  pin.plate = pin:CreateTexture(nil, "ARTWORK")
  pin.plate:SetColorTexture(0, 0, 0, .65)
  pin.plate:SetPoint("TOPLEFT", pin.text, "TOPLEFT", -4, 2); pin.plate:SetPoint("BOTTOMRIGHT", pin.text, "BOTTOMRIGHT", 4, -2)
  pin:Hide()

  -- the map closed (Esc, M, its X): the pick ends with nothing
  WorldMapFrame:HookScript("OnHide", function() if cur then Close(false) end end)
end

-- o = { map, at = { map, x, y } | nil, title, onPick(map, x, y), onCancel(), onDone(picked) }
function MP.Start(o)
  if not (WorldMapFrame and WorldMapFrame.ScrollContainer and WorldMapFrame.GetNormalizedCursorPosition) then
    return false, "This client's world map cannot be used to pick a spot."
  end
  if cur then Close(false) end
  if not catcher then Make() end
  cur = o or {}
  local map = cur.map or (cur.at and cur.at.map) or (GF.Run.Env.pos())
  if not WorldMapFrame:IsShown() then
    if ShowUIPanel then ShowUIPanel(WorldMapFrame) else WorldMapFrame:Show() end
  end
  if map then WorldMapFrame:SetMapID(map) end
  catcher:Show(); bar:Show()
  Bar(); Pin()
  return true
end

function MP.Active() return cur ~= nil end

return MP
