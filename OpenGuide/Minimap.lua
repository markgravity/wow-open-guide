-- Open Guide: the button on the minimap. A click opens and closes the guide list; dragging moves it round the edge, and its place is
-- kept. /og minimap hides it and brings it back.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local M = {}
GF.Minimap = M

local S = GF.Tracker.Style
local b
local START = 168 -- degrees, counter-clockwise from the right: the left side, a little up (Spoken and others start a little down)
local function UI() return GF.DB().ui end
function M.On() return not UI().minimapOff end

-- pure: where the button's middle goes, from the middle of a map of this width and height. On a square map it follows the sides.
function M.Spot(degrees, w, h, square)
  local a = math.rad(degrees)
  local x, y = math.cos(a), math.sin(a)
  if square then
    local k = 1 / math.max(math.abs(x), math.abs(y))
    x, y = x * k, y * k
  end
  return x * (w / 2 + 6), y * (h / 2 + 6)
end

local function Place()
  local square = GetMinimapShape and GetMinimapShape() == "SQUARE" -- what addons that change the map's shape tell the others
  b:ClearAllPoints()
  b:SetPoint("CENTER", Minimap, "CENTER", M.Spot(UI().minimapAngle or START, Minimap:GetWidth(), Minimap:GetHeight(), square))
end

local function Follow()
  local k = Minimap:GetEffectiveScale()
  local x, y = GetCursorPosition()
  local mx, my = Minimap:GetCenter()
  UI().minimapAngle = math.floor(math.deg(math.atan2(y / k - my, x / k - mx)) % 360 + .5)
  Place()
end

function M.Refresh()
  if not Minimap then return end
  if not M.On() then if b then b:Hide() end return end
  if not b then
    b = CreateFrame("Button", "OpenGuideMinimapButton", Minimap)
    b:SetSize(31, 31); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp"); b:RegisterForDrag("LeftButton")
    local ground = b:CreateTexture(nil, "BACKGROUND"); ground:SetSize(24, 24); ground:SetPoint("CENTER")
    ground:SetTexture(S.MEDIA .. "circle"); ground:SetVertexColor(S.NIGHT[1], S.NIGHT[2], S.NIGHT[3], 1)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(26, 26); b.icon:SetPoint("CENTER"); b.icon:SetTexture(S.MEDIA .. "logo")
    local over = b:CreateTexture(nil, "HIGHLIGHT"); over:SetSize(24, 24); over:SetPoint("CENTER")
    over:SetTexture(S.MEDIA .. "circle"); over:SetVertexColor(1, 1, 1, .22)
    b:SetScript("OnMouseDown", function(self) self.icon:SetSize(23, 23) end)
    b:SetScript("OnMouseUp", function(self) self.icon:SetSize(26, 26) end)
    b:SetScript("OnClick", function() GF.Picker.Toggle() end)
    b:SetScript("OnDragStart", function(self) GameTooltip:Hide(); self:SetScript("OnUpdate", Follow) end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil); self.icon:SetSize(26, 26) end)
    S.Tip(b, "Open Guide", "Click: the guide list. Drag: move this button. /og minimap hides it.")
  end
  Place(); b:Show()
end

function M.Toggle()
  UI().minimapOff = not UI().minimapOff or nil
  GF.Print("minimap button " .. (M.On() and "on" or "off (/og minimap brings it back)"))
  M.Refresh()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD") -- the saved variables are there, and so are the addons that change the minimap
ev:SetScript("OnEvent", M.Refresh)
