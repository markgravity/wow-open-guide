-- Open Guide: the world arrow. A small movable frame near the top of the screen with an arrowhead that lies flat in
-- the world and is seen from low behind, in perspective: it turns as the player does and points at the current step's spot (`at`).
-- The arrow of the logo, coloured by how far off that way the player is headed (green on it, gold, orange, red turned away; blue when
-- there is no direction to tell), a sign "Step N  17 yd  0:03" under it (the time while the player comes closer) and what to do there
-- ("Turn in A Threat Within"); on the spot a ring takes the arrow's place and the sign says "Arrived"; the zone's name when
-- the spot is on another continent; hidden when the step has no spot. Also drops the client's own map pin (user waypoint) on
-- the spot when the player has none of his own. Only reads the player's position and facing: no protected calls.
-- The perspective drawing (plain textures whose corners are moved with SetVertexOffset, lines for the edges, the projection,
-- the lighting, the course colours, the bob) follows the quest arrow of Improved Forever (same author).
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local A = {}
GF.Arrow = A

local S = GF.Tracker.Style
local f
local WHITE = "Interface\\Buttons\\WHITE8x8"
-- by how far off the way the player is headed: on it .. turned away
-- each a pair: the half in the light, the half in the shade (red, green, blue, red, green, blue)
local WAY_COLORS = { { .56, .82, .48, .25, .56, .27 }, { 1, .85, .48, .79, .54, .13 }, { 1, .69, .40, .81, .42, .14 }, { .94, .45, .36, .66, .17, .10 } }
local BLUE = { .56, .78, .90, .20, .44, .62 }
local ARRIVED = 8               -- yards: there
local TURN = 10                 -- how fast it turns to a new angle
-- the arrow of the logo, flat on its belly (x right, y up, z ahead, from its middle): its point, a wing, the corner between wing and
-- shaft, the end of the shaft, and on the raised spine the middle and the end
local TIP, WING, INNER, TAIL, MID, END = { 0, 0, 32 }, { 22, 0, -8 }, { 8.5, 0, -5 }, { 12, 0, -26 }, { 0, 6, -3 }, { 0, 6, -22 }
local HOVER, BOB = 12, 1.5      -- how high it floats over its shadow, how far it bobs (on the screen)
-- seen from behind and above: the view's tilt down and its distance (less = stronger perspective)
local TILT, VIEW = math.rad(40), 120
local EDGE = 6.5                -- the dark outline
local ORBIT = 38                -- the game's look: how far the pointer is from the mark

local function UI() return GF.DB().ui end
function A.On() return not UI().arrowOff end
function A.PinOn() return not UI().pinOff end

-- values the client hides from addons (in some fights) cannot be compared or added: treated as unknown
local function Secret(v) return type(issecretvalue) == "function" and issecretvalue(v) end
local function Number(v) return type(v) == "number" and not Secret(v) end

local function Place()
  f:ClearAllPoints()
  local p = UI().arrowPos
  if p and p[1] and p[2] then f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", p[1], p[2])
  else f:SetPoint("TOP", UIParent, "TOP", 0, -130) end
end

-- ---------------------------------------------------------------------------------------------------------------------------
-- The drawing
local VERTEX = Enum and Enum.VertexIndex or {}
local UL, LL, UR, LR = VERTEX.UpperLeft or 1, VERTEX.LowerLeft or 2, VERTEX.UpperRight or 3, VERTEX.LowerRight or 4
local SIN_T, COS_T = math.sin(TILT), math.cos(TILT)

-- a point about the arrowhead on the screen, from its middle
local function Project(x, y, z)
  local depth = VIEW + z * COS_T - y * SIN_T
  local k = VIEW / math.max(depth, 1)
  return x * k, (y * COS_T + z * SIN_T) * k
end

-- its points before turning: down the right side and up the left one, then the spine
local function Left(q) return { -q[1], q[2], q[3] } end
local SHAPE = { TIP, WING, INNER, TAIL, { 0, 0, -22 }, Left(TAIL), Left(INNER), Left(WING), MID, END }
local RIM = 8 -- the first eight go round it
-- its faces: four corners each, all in the same turn (the client drops a face seen "from behind")
local RIGHT_FACES, LEFT_FACES = { { 1, 2, 3, 9 }, { 9, 3, 4, 10 } }, { { 1, 9, 7, 8 }, { 9, 10, 6, 7 } }
local FLOOR = { { 1, 2, 3, 9 }, { 9, 3, 4, 10 }, { 1, 9, 7, 8 }, { 9, 10, 6, 7 } }
local screen, ground = {}, {}
for i = 1, #SHAPE do screen[i], ground[i] = {}, {} end

-- `region` (a plain texture) pulled onto four points, given from the drawing's middle, y up
local function Corners(region, origin, ulx, uly, urx, ury, lrx, lry, llx, lly)
  local l, r = math.min(ulx, urx, lrx, llx), math.max(ulx, urx, lrx, llx)
  local b, t = math.min(uly, ury, lry, lly), math.max(uly, ury, lry, lly)
  local w, h = math.max(r - l, 1), math.max(t - b, 1)
  local mx, my = (l + r) / 2, (b + t) / 2
  region:ClearAllPoints()
  region:SetPoint("CENTER", origin, "CENTER", mx, my)
  region:SetSize(w, h)
  region:SetVertexOffset(UL, ulx - (mx - w / 2), uly - (my + h / 2))
  region:SetVertexOffset(UR, urx - (mx + w / 2), ury - (my + h / 2))
  region:SetVertexOffset(LR, lrx - (mx + w / 2), lry - (my - h / 2))
  region:SetVertexOffset(LL, llx - (mx - w / 2), lly - (my - h / 2))
end

local function Face(region, origin, pts, q)
  local a, b, c, d = pts[q[1]], pts[q[2]], pts[q[3]], pts[q[4]]
  Corners(region, origin, a[1], a[2], b[1], b[2], c[1], c[2], d[1], d[2])
end

-- the arrow turned `angle` (clockwise from straight ahead), `bob` up, in `color` (a pair, see WAY_COLORS)
local function Draw(angle, bob, color)
  local d = f.draw
  local c, s = math.cos(angle), math.sin(angle)
  for i, p in ipairs(SHAPE) do
    local x, z = p[1] * c + p[3] * s, -p[1] * s + p[3] * c
    screen[i][1], screen[i][2] = Project(x, p[2], z)
    screen[i][2] = screen[i][2] + bob
    ground[i][1], ground[i][2] = Project(x * 1.06, -HOVER, z * 1.06)
  end
  -- the light comes from the left of the screen: the half that looks there is the bright one
  local right = c < -.05 and 0 or 3
  for i = 1, 2 do
    Face(d.right[i], d, screen, RIGHT_FACES[i]); d.right[i]:SetVertexColor(color[right + 1], color[right + 2], color[right + 3], 1)
    Face(d.left[i], d, screen, LEFT_FACES[i]); d.left[i]:SetVertexColor(color[4 - right], color[5 - right], color[6 - right], 1)
  end
  local dim = .38 * (1 - (bob + BOB) / (4 * BOB))
  for i, q in ipairs(FLOOR) do Face(d.shadow[i], d, ground, q); d.shadow[i]:SetAlpha(dim) end
  -- the outline: a line per side, a dot on every corner to round it
  for i = 1, RIM do
    local a, b = screen[i], screen[i % RIM + 1]
    d.edges[i]:SetStartPoint("CENTER", d, a[1], a[2]); d.edges[i]:SetEndPoint("CENTER", d, b[1], b[2])
    d.dots[i]:ClearAllPoints(); d.dots[i]:SetPoint("CENTER", d, "CENTER", a[1], a[2])
  end
end

-- the colour `off` radians off the way (0 .. pi), between the course colours
local wayColor = {}
local function WayColor(off)
  local n = #WAY_COLORS
  local at = math.min(1, off / math.pi) * (n - 1)
  local i = math.min(n - 1, math.floor(at) + 1)
  local k = at - (i - 1)
  local a, b = WAY_COLORS[i], WAY_COLORS[i + 1]
  for j = 1, 6 do wayColor[j] = a[j] + (b[j] - a[j]) * k end
  return wayColor
end

-- a to b the short way round
local function Turn(a, b, k)
  local d = (b - a + math.pi) % (2 * math.pi) - math.pi
  return a + d * k
end

-- the map pin: the client's user waypoint, only ever ours (a waypoint the player set himself is left alone)
-- { map, x, y } of the waypoint this addon set: kept per character, as the client keeps the waypoint itself over a reload
local function Pin() return GF.Char().pin end
local function SamePin(p, map, x, y)
  return p and p.uiMapID == map and p.position and math.abs(p.position.x - x) < .0005 and math.abs(p.position.y - y) < .0005
end
local function PinIsOurs()
  local pin = Pin()
  if not pin then return false end
  local ok, p = pcall(C_Map.GetUserWaypoint)
  return ok and SamePin(p, pin[1], pin[2], pin[3]) or false
end
function A.ClearPin()
  if not Pin() then return end
  if PinIsOurs() then pcall(C_Map.ClearUserWaypoint) end
  GF.Char().pin = nil
end
local function SetPin(at)
  if not (C_Map and C_Map.SetUserWaypoint and C_Map.GetUserWaypoint and C_Map.HasUserWaypoint and UiMapPoint) then return end
  local x, y = at.x / 100, at.y / 100
  local pin = Pin()
  if pin and pin[1] == at.map and pin[2] == x and pin[3] == y then return end -- already there (or the player removed it: leave it so)
  if pin and not PinIsOurs() then GF.Char().pin = nil; pin = nil end          -- the player moved or removed ours: it is his now
  if not pin and C_Map.HasUserWaypoint() then return end                      -- the player's own waypoint stays
  pcall(function()
    if not C_Map.CanSetUserWaypointOnMap(at.map) then return end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(at.map, x, y))
    GF.Char().pin = { at.map, x, y }
  end)
end

local function ZoneName(map)
  local ok, info = pcall(C_Map.GetMapInfo, map)
  return ok and info and info.name or nil
end

-- what to do at the spot, in one line: the first objective that is still open, as the markers say it, else the step's own text
local function Cut(text, max)
  if #text <= max then return text end
  local cut = text:sub(1, max):gsub("%s+%S*$", "")
  while cut:byte(-1) and cut:byte(-1) >= 128 do cut = cut:sub(1, -2) end -- not in the middle of a letter
  return cut .. "..."
end
function A.Job(s, idx)
  local H, G = GF.Highlight, GF.Guide
  for _, g in ipairs(GF.Run.Goals(s, idx)) do
    local d = g.goal
    if not g.done and d.type ~= "arrive" and d.type ~= "manual" and d.type ~= "area" then
      local text = d.act or d.npc and s.npc and s.npc.id == d.npc and s.npc.act or d.npc and s.mob and s.mob.id == d.npc and s.mob.act
      if not text then
        text = H and H.Phrase(s, d, s.mob ~= nil and s.npc == nil, H.Names)
        local who = d.npc and (s.mob and s.mob.id == d.npc and s.mob.name or s.npc and s.npc.id == d.npc and s.npc.name)
        if text and who and (d.type == "kill" or d.type == "talk" or d.type == "objective") then text = (d.type == "talk" and "Talk to " or "Kill ") .. who end
      end
      if text then
        if (d.type == "kill" or d.type == "loot" or d.type == "buy" or d.type == "item" or d.type == "objective") and (g.need or 1) > 1 then text = ("%s %d/%d"):format(text, g.have, g.need) end
        return Cut(G.Plain(text), 44)
      end
    end
  end
  return Cut(G.Plain(s.text), 44)
end

-- pure: the seconds left at the speed the player comes closer (yards read one after the other; `t` keeps the speed). nil while he does not
function A.Eta(t, yd, now)
  local dt = t.at and now - t.at
  if dt and dt > 0 then
    local v = (t.yd - yd) / dt
    if dt > 2 or math.abs(v) > 200 then t.v = nil -- a teleport, a loading screen
    else t.v = t.v and t.v + (v - t.v) * math.min(1, dt * 2) or v end
  end
  t.at, t.yd = now, yd
  if t.v and t.v > 2 and yd / t.v < 3600 then return yd / t.v end
end
function A.Clock(sec) return ("%d:%02d"):format(math.floor(sec / 60), math.floor(sec % 60)) end

-- the sign under it: "Step 4", how far or where; what to do there; the zone when the spot is in another one
local function Label(text, zone, here)
  f.there = here or nil
  f.goalRing:SetShown(here and true or false)
  if f.native then
    local p = f.pointer
    p.far:SetText(text); p.zone:SetText(zone or ""); p.what:SetText(f.job or "")
    p.icon:SetShown(not here); p.arrow:SetShown(not here and not f.plain)
    return
  end
  local n = f.sign
  n.step:SetText(("Step %d"):format(f.idx or 0))
  S.SetText(n.far, text)
  local c = here and WAY_COLORS[1] or S.GOLD
  n.far:SetTextColor(c[1], c[2], c[3])
  n:SetWidth(n.step:GetStringWidth() + n.far:GetStringWidth() + 30)
  S.SetText(n.what, f.job or "")
  S.SetText(n.zone, zone or "")
end

-- five times a second: where the player is (yards, the angle to turn to); every frame: the arrowhead eased to that angle
local function Read(self)
  local at = self.at
  local yd = GF.Run.Env.yards(at)
  if not Number(yd) then
    -- another continent / an instance: no direction, the zone's name, the arrowhead straight and blue
    self.goal, self.plain, self.eta = 0, true, {}
    self.draw:SetShown(not self.native)
    Label(self.zone and ("in " .. self.zone) or "another zone")
    return
  end
  if yd < ARRIVED then -- not the spot's own radius: that can be a whole farm
    -- there: nothing more to point at
    self.goal, self.angle = nil, nil
    self.draw:Hide()
    self.eta = {}
    Label("Arrived", nil, true)
    return
  end
  local a = GF.Run.Env.bearing(at)
  self.plain = not Number(a)
  self.goal = self.plain and 0 or -a -- the bearing turns counter-clockwise, the drawing clockwise
  self.draw:SetShown(not self.native)
  -- in another zone of the continent: its name under the yards
  local map = GF.Run.Env.pos()
  local left = A.Eta(self.eta, yd, GetTime())
  Label(("%d yd"):format(yd) .. (left and "   " .. A.Clock(left) or ""), map ~= at.map and self.zone or nil)
end

local function Tick(self, dt)
  if not self.at then return end
  self.slow = (self.slow or 0) + dt
  if self.slow >= .2 then
    self.slow = 0
    if not self.broken then
      -- one error is said once, then the arrow stops: an error on every tick would flood the error handler
      local ok, err = pcall(Read, self)
      if not ok then
        self.broken, self.goal = true, nil
        self.draw:Hide()
        GF.Print("the world arrow stopped after an error: " .. tostring(err))
      end
    end
  end
  if self.there then -- the ring breathes
    local size = 46 + 4 * math.sin(GetTime() * 3)
    self.goalRing:SetSize(size, size)
  end
  if not self.goal then return end
  self.angle = self.angle and Turn(self.angle, self.goal, math.min(1, dt * TURN)) or self.goal
  if self.native then
    -- the pointer goes round the mark, as the game's does
    local p = self.pointer
    p.arrow:SetRotation(-self.angle)
    p.arrow:ClearAllPoints(); p.arrow:SetPoint("CENTER", p.icon, "CENTER", math.sin(self.angle) * ORBIT, math.cos(self.angle) * ORBIT)
  elseif self.bend then
    local off = math.abs((self.angle + math.pi) % (2 * math.pi) - math.pi)
    Draw(self.angle, BOB * math.sin(GetTime() * 2.5), self.plain and BLUE or WayColor(off))
  else
    -- a client that cannot move a texture's corners: the flat arrow, turned
    local off = math.abs((self.angle + math.pi) % (2 * math.pi) - math.pi)
    local c = self.plain and BLUE or WayColor(off)
    self.flat:SetRotation(-self.angle)
    self.flat:SetVertexColor(c[1], c[2], c[3])
  end
end

function A.Create()
  if f then return f end
  f = CreateFrame("Button", "OpenGuideArrow", UIParent)
  f:SetSize(130, 116)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    UI().arrowPos = { x, y }
    Place()
  end)
  -- the drawing's middle: the arrowhead is drawn about this point
  local d = CreateFrame("Frame", nil, f)
  d:SetSize(2, 2); d:SetPoint("TOP", f, "TOP", 0, -40)
  f.draw = d
  local function Plane(layer, sub)
    local t = d:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(WHITE)
    return t
  end
  d.shadow, d.left, d.right = {}, {}, {}
  for i = 1, 4 do d.shadow[i] = Plane("BACKGROUND", 0); d.shadow[i]:SetVertexColor(0, 0, 0, 1) end
  for i = 1, 2 do d.left[i], d.right[i] = Plane("ARTWORK", 1), Plane("ARTWORK", 1) end
  f.bend = d.shadow[1].SetVertexOffset ~= nil and d.CreateLine ~= nil
  if f.bend then
    d.edges, d.dots = {}, {}
    local ink = S.NIGHT
    for i = 1, RIM do
      local l = d:CreateLine(nil, "BORDER", nil, 1)
      l:SetThickness(EDGE); l:SetTexture(WHITE); l:SetVertexColor(ink[1], ink[2], ink[3], 1)
      local t = d:CreateTexture(nil, "BORDER", nil, 1)
      t:SetTexture("Interface\\AddOns\\OpenGuide\\Media\\circle"); t:SetSize(EDGE * .92, EDGE * .92); t:SetVertexColor(ink[1], ink[2], ink[3], 1)
      d.edges[i], d.dots[i] = l, t
    end
  else
    for _, set in ipairs({ d.shadow, d.left, d.right }) do for _, t in ipairs(set) do t:Hide() end end
    f.flat = d:CreateTexture(nil, "ARTWORK")
    f.flat:SetSize(48, 48); f.flat:SetPoint("CENTER")
    f.flat:SetTexture("Interface\\AddOns\\OpenGuide\\Media\\needle")
  end
  local n = CreateFrame("Frame", nil, f, "BackdropTemplate")
  n:SetSize(100, 23); n:SetPoint("TOP", f, "TOP", 0, -80)
  S.Panel(n, "dark", 8)
  n.step = S.Font(n:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), "title", 15, S.CREAM); n.step:SetPoint("LEFT", 10, 0)
  n.far = S.Font(n:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), "label", 12, S.GOLD); n.far:SetPoint("RIGHT", -10, 0)
  n.what = S.Font(n:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), "label", 13, S.CREAM); n.what:SetPoint("TOP", n, "BOTTOM", 0, -3)
  n.zone = S.Font(n:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), "label", 11, S.GOLD); n.zone:SetPoint("TOP", n.what, "BOTTOM", 0, -2)
  f.sign = n
  -- in the look of the game's own navigation (/og wow): its mark, its pointer, the yards in its font
  local p = CreateFrame("Frame", nil, f)
  p:SetAllPoints()
  p.icon = p:CreateTexture(nil, "BACKGROUND"); p.icon:SetSize(26, 40); p.icon:SetPoint("TOP", 0, -28)
  S.Art(p.icon, { atlas = "Navigation-Tracked-Icon", file = "Interface\\Minimap\\ObjectIconsAtlas" })
  p.arrow = p:CreateTexture(nil, "ARTWORK"); p.arrow:SetSize(27, 22)
  S.Art(p.arrow, { atlas = "Navigation-Tracked-Arrow", file = "Interface\\Minimap\\MiniMap-QuestArrow" })
  p.far = p:CreateFontString(nil, "ARTWORK", "GameFontNormal"); p.far:SetPoint("TOP", p.icon, "BOTTOM", 0, -22)
  p.zone = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall"); p.what = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight"); p.what:SetPoint("TOP", p.far, "BOTTOM", 0, -2)
  p.zone:SetPoint("TOP", p.what, "BOTTOM", 0, -2)
  f.pointer = p
  -- on the spot, in both looks: a green ring
  f.goalRing = f:CreateTexture(nil, "ARTWORK"); f.goalRing:SetSize(46, 46); f.goalRing:SetPoint("CENTER", f, "TOP", 0, -44)
  f.goalRing:SetTexture("Interface\\AddOns\\OpenGuide\\Media\\goal"); f.goalRing:SetVertexColor(WAY_COLORS[1][1], WAY_COLORS[1][2], WAY_COLORS[1][3])
  f.goalRing:Hide()
  f.eta = {}
  f:SetScript("OnUpdate", Tick)
  S.Tip(f, "Open Guide: where the step is", "Drag to move it. /og arrow hides it, /og pin turns the map pin off.")
  Place()
  f:Hide()
  return f
end

function A.Refresh()
  local s, idx
  if GF.Run.Guide() then s, idx = GF.Run.Step() end
  local at = s and s.at
  if at and A.PinOn() then SetPin(at) else A.ClearPin() end
  if not (at and A.On()) then
    if f then f:Hide(); f.at = nil end
    return
  end
  A.Create()
  if f.at ~= at or f.idx ~= idx then
    f.at, f.idx, f.zone = at, idx, ZoneName(at.map)
    f.eta = {}
    f.slow = 1 -- the next tick reads the place and fills the label
    f.broken = nil
  end
  f.job = A.Job(s, idx)
  local native = S.Native and S.Native() or false
  if f.native ~= native then
    f.native, f.slow = native, 1
    f.pointer:SetShown(native); f.sign:SetShown(not native); f.draw:SetShown(not native)
  end
  f:Show()
end
function A.Toggle()
  UI().arrowOff = not UI().arrowOff or nil
  GF.Print("world arrow " .. (A.On() and "on" or "off"))
  A.Refresh()
  if GF.Tracker.Refresh then GF.Tracker.Refresh() end
end

function A.TogglePin()
  UI().pinOff = not UI().pinOff or nil
  GF.Print("map pin on the step's spot " .. (A.PinOn() and "on" or "off"))
  A.Refresh()
end

function A.Reset() UI().arrowPos = nil; if f then Place() end end

GF.Run.Subscribe(A.Refresh)
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function() A.Refresh() end)
