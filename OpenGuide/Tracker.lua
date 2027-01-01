-- Open Guide: the tracker, a small panel that lists the steps of the guide being followed (Rested-style):
-- header (round arrow to the current step, guide, distance; guides / minimise / stop), a section bar (< section name v done/total >),
-- the steps of the current section as numbered cards (current one gold with its objective, done ones dimmed with a check),
-- and a footer with the progress of the guide. A guide with parts shows one part at a time, with a bar of its own to change it.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local T = {}
GF.Tracker = T

local PAD, MENU_ROWS = 10, 16
local KEEP_BELOW = 96 -- what the panel leaves free at the bottom of the screen for the action bars
-- The two sizes of the panel (/og compact). text = where a step's text starts, head = height of the picture, stone = its number,
-- tile = the picture beside the number, scale = on top of the size the player chose with Ctrl + wheel, max = the largest height,
-- under / barGap = the space under the head and under a bar, foot = the footer. The look of the game's own tracker: Native.lua
local SIZES = {
  normal = { w = 372, max = 430, scale = 1, text = 76, head = 50, dir = 40, title = 17, stone = 30, no = 15, tile = true, bar = 28, label = 17, gap = 8, row = 32, under = 10, barGap = 8, foot = 36 },
  compact = { w = 290, max = 340, scale = .9, text = 32, head = 38, dir = 28, title = 14, stone = 22, no = 12, tile = false, bar = 22, label = 14, gap = 4, row = 24, under = 10, barGap = 8, foot = 36 },
}
local Z = SIZES.normal
local native -- the tracker on the screen is the one in the game's look
local function RowW() return Z.w - 2 * PAD end
local WHITE = "Interface\\Buttons\\WHITE8x8"
local f, rows, menu

-- ---------------------------------------------------------------------------------------------------------------------------
-- Shared look (the picker and the builder use it too), the same as the website's: the poster of the guide's zone on top, a sage
-- ground, cream cards with dark text, red buttons, its two fonts. Rounded edges from the client's tooltip border.
local S = {}
T.Style = S

local MEDIA = "Interface\\AddOns\\OpenGuide\\Media\\"
S.MEDIA = MEDIA
-- the same in both themes: what lies on a picture, a coloured band or a button
S.GOLD, S.CREAM, S.FLAG, S.NIGHT, S.WHITE = { 1, .82, .48 }, { 1, .965, .863 }, { .776, .227, .133 }, { .07, .21, .23 }, { 1, 1, 1 }

-- Light and dark. S.INK, S.COLORS.card ... are tables that keep their identity: S.SetTheme writes the values of a theme into them and
-- paints again everything that was coloured through S.Font, S.Color, S.Fill, S.Tint ... (S.Painted), so a change shows at once.
local THEMES = {
  light = {
    INK = { .07, .21, .23 }, SOFT = { .25, .36, .36 }, FAINT = { .28, .39, .39 }, DONE = { .37, .455, .447 },
    QUEST = { .44, .285, 0 }, LEAF = { .09, .345, .14 }, RED = { .64, .15, .08 }, WARN = { .60, .27, 0 }, META = { .54, .23, .05 },
    STONE = { 1, .965, .863 }, FRAME = { .984, .973, .918 }, ROAD = { 1, 1, 1 },
    HOVER = { .984, .973, .918, .45 }, PICKED = { .776, .227, .133, .14 }, GROOVE = { .07, .21, .23, .18 },
    panel = { bg = { .812, .863, .788, .98 }, edge = { .07, .21, .23, 1 } },   -- the ground of a window
    card = { bg = { .984, .973, .918, 1 }, edge = { .66, .74, .65, 1 } },
    current = { bg = { 1, .945, .78, 1 }, edge = { .776, .227, .133, 1 } },
    done = { bg = { .875, .90, .835, 1 }, edge = { .74, .80, .72, 1 } },
    bar = { bg = { .07, .25, .30, 1 }, edge = { .07, .21, .23, 1 } },          -- cream text on it
    field = { bg = { 1, 1, 1, 1 }, edge = { .35, .50, .50, 1 } },              -- something to type in
    button = { bg = { .035, .115, .14, 1 }, edge = { .45, .62, .62, 1 } },
  },
  dark = {
    INK = { .925, .906, .839 }, SOFT = { .663, .749, .741 }, FAINT = { .60, .69, .68 }, DONE = { .52, .61, .605 },
    QUEST = { .941, .784, .376 }, LEAF = { .525, .839, .557 }, RED = { 1, .604, .525 }, WARN = { 1, .70, .36 }, META = { 1, .82, .48 },
    STONE = { .09, .196, .228 }, FRAME = { .17, .30, .335 }, ROAD = { .66, .62, .52 },
    HOVER = { 1, 1, 1, .06 }, PICKED = { .776, .227, .133, .38 }, GROOVE = { 1, 1, 1, .12 },
    panel = { bg = { .051, .122, .141, .98 }, edge = { .17, .32, .36, 1 } },
    card = { bg = { .09, .196, .228, 1 }, edge = { .17, .32, .36, 1 } },
    current = { bg = { .125, .235, .265, 1 }, edge = { .776, .227, .133, 1 } },
    done = { bg = { .071, .157, .184, 1 }, edge = { .13, .25, .285, 1 } },
    bar = { bg = { .17, .36, .41, 1 }, edge = { .30, .50, .54, 1 } },
    field = { bg = { .031, .078, .094, 1 }, edge = { .28, .45, .48, 1 } },
    button = { bg = { .15, .30, .34, 1 }, edge = { .33, .52, .55, 1 } },
  },
}
S.COLORS = {
  plain = { bg = { 0, 0, 0, 0 }, edge = { 0, 0, 0, 0 } },                    -- nothing drawn
  dark = { bg = { .045, .15, .18, .96 }, edge = { .13, .36, .42, 1 } },      -- over the game world (nameplates), in both themes
  primary = { bg = { .776, .227, .133, 1 }, edge = { .93, .42, .30, 1 } },
  button = { text = S.CREAM },
}
S.COLORS.primary.text = S.WHITE
S.Hex = {} -- S.Hex.LEAF = "|cff175824": the same colours inside a text
S.THEMES = THEMES
local painted = setmetatable({}, { __mode = "k" }) -- object -> function that colours it
function S.Painted(obj, fn) painted[obj] = fn; fn(); return obj end
function S.Color(fs, c, a) return S.Painted(fs, function() fs:SetTextColor(c[1], c[2], c[3], a or 1) end) end
function S.Fill(tex, c) return S.Painted(tex, function() tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end) end
function S.Dye(tex, c) return S.Painted(tex, function() tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end) end

local function Copy(to, from)
  for k, v in pairs(from) do
    if type(v) == "table" then to[k] = to[k] or {}; Copy(to[k], v) else to[k] = v end
  end
end
local function Load(name)
  for k, v in pairs(THEMES[name]) do
    local to = v.bg and S.COLORS or S
    to[k] = to[k] or {}
    Copy(to[k], v)
    if not v.bg then S.Hex[k] = ("|cff%02x%02x%02x"):format(v[1] * 255 + .5, v[2] * 255 + .5, v[3] * 255 + .5) end
  end
  S.theme, S.light = name, name == "light"
end
Load("light") -- the player's choice is known at login: T's PLAYER_LOGIN

function S.SetTheme(name)
  if not THEMES[name] then return end
  GF.DB().ui.theme = name ~= "light" and name or nil
  if S.theme == name then return end
  Load(name)
  for _, fn in pairs(painted) do fn() end
  -- what is coloured by its state
  T.Refresh()
  if GF.Picker then GF.Picker.Refresh() end
  if GF.Builder and GF.Builder.Repaint then GF.Builder.Repaint() end
end
function S.ToggleTheme() S.SetTheme(S.light and "dark" or "light") end

-- the small size of the tracker (SIZES)
function S.Compact() return GF.DB().ui.compact and true or false end
-- the tracker and the world arrow in the look of the game's own (Native.lua); the windows keep theirs
function S.Native() return GF.DB().ui.native and GF.Native and true or false end
function S.SetNative(on)
  GF.DB().ui.native = on and true or nil
  T.Resize()
  if GF.Arrow and GF.Arrow.Refresh then GF.Arrow.Refresh() end
  if GF.Picker then GF.Picker.Refresh() end
end
function S.SetCompact(on)
  GF.DB().ui.compact = on and true or nil
  T.Resize()
  if GF.Picker then GF.Picker.Refresh() end
end

-- The website's fonts have Latin letters only. A text with any other letter (a guide in French, Russian, Chinese ...) is set in the
-- game's own font of this client. face: "title" (Germania One); "label", "body", "note" (National Park, heavy to regular).
local FACE = { title = MEDIA .. "fonts\\GermaniaOne.ttf", label = MEDIA .. "fonts\\NationalPark.ttf", body = MEDIA .. "fonts\\NationalPark-SemiBold.ttf",
  note = MEDIA .. "fonts\\NationalPark-Regular.ttf" }
local function OwnFont() return GameFontNormal and GameFontNormal.GetFont and GameFontNormal:GetFont() or nil end
-- foreign = its text has letters our fonts lack
local function SetFace(fs)
  local own = fs.foreign and OwnFont()
  if own then fs:SetFont(own, fs.size * (fs.face == "title" and .85 or .95), "") else fs:SetFont(FACE[fs.face], fs.size, "") end
end
function S.Size(fs, size) if fs.size ~= size then fs.size = size; SetFace(fs) end end
function S.Font(fs, face, size, color, light)
  fs.face, fs.size = face, size
  SetFace(fs)
  if color then S.Color(fs, color) end
  if light then fs:SetShadowOffset(0, 0) else fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, .7) end
  return fs
end
function S.SetText(fs, text)
  text = text or ""
  fs.foreign = text:find("[\128-\255]") ~= nil
  SetFace(fs)
  fs:SetText(text)
end

-- a picture strip along the top of a window, darkened so that text reads on it. The files are 4:1; the strip shows their middle.
function S.Banner(fr, inset, h, shade)
  local b = { h = h }
  b.tex = fr:CreateTexture(nil, "BORDER")
  b.tex:SetPoint("TOPLEFT", inset, -inset); b.tex:SetPoint("TOPRIGHT", -inset, -inset); b.tex:SetHeight(h)
  b.shade = fr:CreateTexture(nil, "BORDER", nil, 1)
  b.shade:SetAllPoints(b.tex); b.shade:SetColorTexture(.03, .11, .14, shade or .5)
  function b.Set(file, w, mid)
    b.tex:SetTexture(file); b.tex:SetHeight(b.h)
    local part = math.min(1, 4 * b.h / w)
    local top = math.max(0, math.min(1 - part, (mid or .6) - part / 2))
    b.tex:SetTexCoord(0, 1, top, top + part)
  end
  return b
end

-- the game's own fonts in the colours of the theme (they follow the client's language): text, small, faint (hints), label, head
local function Own(name, from, c)
  local font = CreateFont and CreateFont(name)
  if not font then return end
  font:CopyFontObject(_G[from]); font:SetShadowOffset(0, 0)
  S.Color(font, c)
end
Own("OpenGuideText", "GameFontHighlight", S.INK)
Own("OpenGuideSmall", "GameFontHighlightSmall", S.INK)
Own("OpenGuideFaint", "GameFontDisableSmall", S.FAINT)
Own("OpenGuideLabel", "GameFontNormalSmall", S.QUEST)
Own("OpenGuideHead", "GameFontNormal", S.QUEST)

function S.HasAtlas(name)
  return name and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil or false
end

-- art = { atlas = "name" | { names }, file = "Interface\\...", coords = { l, r, t, b } }: the first atlas this client has, else the file
function S.Art(tex, art)
  local a = art.atlas
  if a then
    if type(a) == "string" then a = { a } end
    for _, name in ipairs(a) do
      if S.HasAtlas(name) then tex:SetAtlas(name); return true end
    end
  end
  tex:SetTexture(art.file)
  if art.coords then tex:SetTexCoord(art.coords[1], art.coords[2], art.coords[3], art.coords[4]) else tex:SetTexCoord(0, 1, 0, 1) end
  return art.file ~= nil
end

function S.Panel(fr, kind, edge)
  if not fr.SetBackdrop then return end
  edge = edge or 12
  local inset = edge >= 14 and 4 or 3
  fr:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = edge,
    insets = { left = inset, right = inset, top = inset, bottom = inset } })
  S.Tint(fr, kind)
end

function S.Tint(fr, kind)
  fr.kind = kind or "panel"
  if not painted[fr] then painted[fr] = function() S.Tint(fr, fr.kind) end end
  local c = S.COLORS[fr.kind]
  fr:SetBackdropColor(c.bg[1], c.bg[2], c.bg[3], c.bg[4])
  fr:SetBackdropBorderColor(c.edge[1], c.edge[2], c.edge[3], c.edge[4])
end

local function Tip(b, text, sub)
  b:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(type(text) == "function" and text() or text)
    if sub then GameTooltip:AddLine(sub, .8, .8, .8, true) end
    GameTooltip:Show()
  end)
  b:HookScript("OnLeave", function() GameTooltip:Hide() end)
end
S.Tip = Tip

-- the names in a step (links made by Guide.Render): the game's own tooltip where it has one, else what we know
local zones
local function ZoneId(name)
  if not zones then
    zones = {}
    pcall(function() for _, m in ipairs(C_Map.GetMapChildrenInfo(947, Enum.UIMapType.Zone, true)) do zones[m.name] = zones[m.name] or m.mapID end end)
  end
  return zones[name]
end
S.ZoneId = ZoneId
local function LinkName(kind, id)
  local ok, n = pcall(function()
    if kind == "quest" then return C_QuestLog.GetTitleForQuestID(id) end
    if kind == "zone" then return C_Map.GetMapInfo(id).name end
  end)
  return ok and type(n) == "string" and n ~= "" and n or nil
end
local KIND_LINE = { quest = "Quest", npc = "NPC", object = "Object: click it in the world", zone = "Zone" }
local HYPERLINK = { item = "item:%d", spell = "spell:%d", quest = "quest:%d", npc = "unit:Creature-0-0-0-0-%d-0000000000" }
function S.ShowLink(owner, link, text)
  local kind, id = link:match("^og:(%a+):(%d+)$")
  if not kind then return end
  id = tonumber(id)
  GameTooltip:SetOwner(owner, "ANCHOR_CURSOR_RIGHT", 12, 8)
  if HYPERLINK[kind] then pcall(GameTooltip.SetHyperlink, GameTooltip, HYPERLINK[kind]:format(id)) end
  if (GameTooltip:NumLines() or 0) == 0 then -- nothing in the client for it, or not loaded yet
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR_RIGHT", 12, 8) -- an empty tooltip has let go of its owner
    local name = (text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
    GameTooltip:SetText(LinkName(kind, id) or name, 1, .82, 0)
    if KIND_LINE[kind] then GameTooltip:AddLine(KIND_LINE[kind], .8, .8, .8) end
  end
  GameTooltip:Show()
end
-- a frame whose texts have links; a click on one is a click on the frame
function S.Links(fr)
  fr:SetHyperlinksEnabled(true)
  fr:SetScript("OnHyperlinkEnter", function(self, link, text) S.ShowLink(self, link, text) end)
  fr:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
  fr:SetScript("OnHyperlinkClick", function(self, _, _, button) local click = self:GetScript("OnClick"); if click then click(self, button) end end)
end

-- a square icon from an icon file (trims the icon's own border)
S.ICON_CROP = { .08, .92, .08, .92 }

S.ART = {
  accept = { file = "Interface\\GossipFrame\\AvailableQuestIcon" },
  turnin = { file = "Interface\\GossipFrame\\ActiveQuestIcon" },
  kill = { file = "Interface\\CURSOR\\Attack" },
  talk = { file = "Interface\\GossipFrame\\GossipGossipIcon" },
  skill = { file = "Interface\\GossipFrame\\TrainerGossipIcon" },
  go = { file = "Interface\\GossipFrame\\TaxiGossipIcon" },
  arrive = { file = "Interface\\GossipFrame\\TaxiGossipIcon" },
  manual = { file = "Interface\\Buttons\\UI-CheckBox-Up", coords = { .12, .88, .12, .88 } },
  check = { atlas = "common-icon-checkmark", file = "Interface\\RaidFrame\\ReadyCheck-Ready" },
  guide = { file = "Interface\\AddOns\\OpenGuide\\Media\\logo" },
  close = { atlas = { "common-icon-redx" }, file = "Interface\\Buttons\\UI-StopButton" },
  minus = { file = "Interface\\Buttons\\Arrow-Up-Up" },
  plus = { file = "Interface\\Buttons\\Arrow-Down-Up" },
  list = { file = "Interface\\Buttons\\UI-GuildButton-PublicNote-Up" },
  prev = { atlas = { "common-icon-backarrow" }, file = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up", coords = { .2, .8, .2, .8 } },
  next = { atlas = { "common-icon-forwardarrow" }, file = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up", coords = { .2, .8, .2, .8 } },
  down = { file = "Interface\\Buttons\\Arrow-Down-Up" },
  arrow = { file = "Interface\\Minimap\\MiniMap-QuestArrow" },
  skull = { file = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" },
  -- step pictures (Guide.Icon): all files of the client, checked there with GetFileIDFromPath
  emote = { file = "Interface\\GossipFrame\\ChatBubbleGossipIcon" },
  read = { file = "Interface\\ICONS\\INV_Misc_Book_09", coords = S.ICON_CROP },
  craft = { file = "Interface\\ICONS\\Trade_BlackSmithing", coords = S.ICON_CROP },
  wait = { file = "Interface\\ICONS\\INV_Misc_PocketWatch_01", coords = S.ICON_CROP },
  fight = { file = "Interface\\CURSOR\\Attack" },
  step = { file = "Interface\\ICONS\\Ability_Tracking", coords = S.ICON_CROP },
}
-- step pictures drawn for the addon (tools/make_icons.py): Media/icons/<name>.tga
for _, name in ipairs({ "loot", "buy", "item", "use", "equip", "target", "open", "buff", "note" }) do
  S.ART[name] = { file = "Interface\\AddOns\\OpenGuide\\Media\\icons\\" .. name }
end

-- icon button: art only, brighter on hover, grey when disabled
-- color: for a white glyph on a light ground (default: the art as it is)
function S.IconButton(parent, name, art, size, tip, sub, color)
  local c = color or { .9, .9, .9 }
  local over = color and S.FLAG or { 1, 1, 1 }
  local b = CreateFrame("Button", name, parent)
  b:SetSize(size + 6, size + 6)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(size, size); b.icon:SetPoint("CENTER")
  S.Art(b.icon, art)
  S.Dye(b.icon, c)
  b:SetScript("OnEnter", function(self) if self:IsEnabled() then self.icon:SetVertexColor(over[1], over[2], over[3]); self.icon:SetAlpha(1) end end)
  b:SetScript("OnLeave", function(self) if self:IsEnabled() then self.icon:SetVertexColor(c[1], c[2], c[3]) end end)
  b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self.icon:SetPoint("CENTER", 1, -1) end end)
  b:SetScript("OnMouseUp", function(self) self.icon:SetPoint("CENTER") end)
  b:SetScript("OnDisable", function(self) self.icon:SetDesaturated(true); self.icon:SetAlpha(.35) end)
  b:SetScript("OnEnable", function(self) self.icon:SetDesaturated(false); self.icon:SetAlpha(1) end)
  if tip then Tip(b, tip, sub) end
  return b
end

-- a round button for a picture strip: a light glyph on a dark disc, the disc turns red under the mouse. SetOn(false) = switched off.
function S.RoundButton(parent, name, glyph, tip, sub)
  local b = CreateFrame("Button", name, parent)
  b:SetSize(20, 20)
  b.disc = b:CreateTexture(nil, "BACKGROUND"); b.disc:SetAllPoints(); b.disc:SetTexture(MEDIA .. "circle")
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(12, 12); b.icon:SetPoint("CENTER"); S.Glyph(b.icon, glyph)
  local function Paint(self)
    local c = self.over and S.FLAG or S.NIGHT
    self.disc:SetVertexColor(c[1], c[2], c[3], self.over and 1 or .82)
    self.icon:SetVertexColor(S.CREAM[1], S.CREAM[2], S.CREAM[3], (self.off and not self.over) and .4 or 1)
  end
  function b.SetOn(self, on) self.off = not on; Paint(self) end
  b:SetScript("OnEnter", function(self) self.over = true; Paint(self) end)
  b:SetScript("OnLeave", function(self) self.over = nil; Paint(self) end)
  b:SetScript("OnMouseDown", function(self) self.icon:SetPoint("CENTER", 1, -1) end)
  b:SetScript("OnMouseUp", function(self) self.icon:SetPoint("CENTER") end)
  if tip then Tip(b, tip, sub) end
  Paint(b)
  return b
end

-- rounded text button: dark, or red for the one thing to do (kind = "primary")
function S.Button(parent, text, w, h, name, template, kind)
  kind = kind or "button"
  local b = CreateFrame("Button", name, parent, template or "BackdropTemplate")
  b:SetSize(w, h)
  S.Panel(b, kind, 10)
  local look = S.COLORS[kind]
  b.t = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  S.Font(b.t, "label", 12, look.text)
  b.t:SetPoint("CENTER", 0, 0)
  b:SetFontString(b.t)
  b:SetText(text)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetPoint("TOPLEFT", 3, -3); b.hl:SetPoint("BOTTOMRIGHT", -3, 3)
  b.hl:SetColorTexture(1, 1, 1, .10)
  b:SetScript("OnEnter", function(self) if self:IsEnabled() then self:SetBackdropBorderColor(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1) end end)
  b:SetScript("OnLeave", function(self) local e = look.edge; if self:IsEnabled() then self:SetBackdropBorderColor(e[1], e[2], e[3], e[4]) end end)
  b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self.t:SetPoint("CENTER", 1, -1) end end)
  b:SetScript("OnMouseUp", function(self) self.t:SetPoint("CENTER", 0, 0) end)
  local function Off(self) self.t:SetTextColor(.55, .55, .55); self:SetBackdropBorderColor(.35, .35, .35, 1) end
  b:SetScript("OnDisable", Off)
  b:SetScript("OnEnable", function(self) self.t:SetTextColor(look.text[1], look.text[2], look.text[3]); S.Tint(self, kind) end)
  painted[b.t] = nil -- its text is coloured with it
  painted[b] = function()
    S.Tint(b, b.kind)
    if b:IsEnabled() then b.t:SetTextColor(look.text[1], look.text[2], look.text[3]) else Off(b) end
  end
  return b
end

-- the colour under a step's picture, by what kind of step it is (as on the website)
local KIND = { skill = "learn", read = "learn", buy = "trade", loot = "trade", item = "trade", open = "trade", craft = "craft", fight = "craft",
  target = "craft", accept = "talk", turnin = "talk", talk = "talk", emote = "talk", note = "talk" }
local TILE = { learn = { .42, .25, .48 }, trade = { .54, .35, 0 }, craft = { .66, .23, .12 }, talk = { .08, .34, .62 }, go = { .12, .39, .31 } }

-- A step as the website draws it, in the tracker and in the builder: on the road its number on a round stone, a white picture on a
-- coloured tile, the text. No box around it.
S.STEP_GAP = 8
function S.Glyph(tex, name) tex:SetTexture(MEDIA .. "glyphs\\" .. name); tex:SetTexCoord(0, 1, 0, 1) end
function S.Marks(r)
  r.ring = r:CreateTexture(nil, "BORDER")
  r.ring:SetTexture(MEDIA .. "circle"); r.ring:SetSize(30, 30); r.ring:SetPoint("TOPLEFT", 1, 0)
  r.disc = r:CreateTexture(nil, "ARTWORK")
  r.disc:SetTexture(MEDIA .. "circle"); r.disc:SetSize(25, 25); r.disc:SetPoint("CENTER", r.ring)
  r.no = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  S.Font(r.no, "title", 15, S.INK, true); r.no:SetPoint("CENTER", r.disc, "CENTER", 0, 0)
  r.tile = r:CreateTexture(nil, "ARTWORK")
  r.tile:SetTexture(MEDIA .. "tile"); r.tile:SetSize(30, 30); r.tile:SetPoint("TOPLEFT", 38, 0)
  r.icon = r:CreateTexture(nil, "OVERLAY")
  r.icon:SetSize(18, 18); r.icon:SetPoint("CENTER", r.tile, "CENTER")
end
function S.Mark(r, idx, s, current, done)
  local no = r.noSize or 15
  S.Size(r.no, idx > 99 and no * .73 or no)
  r.no:SetText(idx)
  local disc, ink = current and S.FLAG or S.STONE, current and S.WHITE or S.INK
  r.disc:SetVertexColor(disc[1], disc[2], disc[3])
  r.ring:SetVertexColor(S.INK[1], S.INK[2], S.INK[3], done and .45 or 1)
  r.no:SetTextColor(ink[1], ink[2], ink[3], done and .5 or 1)
  local name = GF.Guide.Icon(s)
  local tile = TILE[KIND[name] or "go"]
  r.tile:SetVertexColor(tile[1], tile[2], tile[3], done and .4 or 1)
  r.tile:SetShown(not r.noTile); r.icon:SetShown(not r.noTile)
  S.Glyph(r.icon, done and "check" or name)
end

-- the road under the stones: one winding strip behind all steps. Set(from, to): distances from the top of `parent`
function S.Road(parent, x)
  local t = parent:CreateTexture(nil, "BACKGROUND", nil, 2)
  t:SetTexture(MEDIA .. "road", "CLAMP", "REPEAT"); t:SetWidth(27)
  S.Dye(t, S.ROAD)
  return { tex = t, Set = function(from, to)
    local h = to - from
    t:SetShown(h > 4)
    if h <= 4 then return end
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 16 - 13.5, -from); t:SetHeight(h)
    t:SetTexCoord(0, 1, 0, h / 81)
  end }
end

-- a sign with the name of a section: { rect, tip }, Set(width, color)
function S.Sign(parent)
  local g = {}
  g.rect = parent:CreateTexture(nil, "BORDER"); g.rect:SetPoint("TOPLEFT"); g.rect:SetPoint("BOTTOMLEFT")
  g.tip = parent:CreateTexture(nil, "BORDER"); g.tip:SetTexture(MEDIA .. "tip"); g.tip:SetWidth(13)
  g.tip:SetPoint("TOPLEFT", g.rect, "TOPRIGHT"); g.tip:SetPoint("BOTTOMLEFT", g.rect, "BOTTOMRIGHT")
  function g.Set(w, c) g.rect:SetWidth(w); g.rect:SetColorTexture(c[1], c[2], c[3], 1); g.tip:SetVertexColor(c[1], c[2], c[3], 1) end
  return g
end

-- thin progress bar
function S.Progress(parent, h, light)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetHeight(h or 3)
  bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  local c = light and S.FLAG or S.GOLD
  bar:SetStatusBarColor(c[1], c[2], c[3])
  bar:SetMinMaxValues(0, 1)
  bar.bg = bar:CreateTexture(nil, "BACKGROUND")
  bar.bg:SetAllPoints()
  S.Fill(bar.bg, light and S.GROOVE or { 1, 1, 1, .08 })
  return bar
end

-- kept for older callers
function T.Backdrop(fr) S.Panel(fr, "panel") end
function T.Button(parent, text, w, h) return S.Button(parent, text, w, h) end

-- ---------------------------------------------------------------------------------------------------------------------------
local function UI() return GF.DB().ui end

local function SavePos()
  UI().trackerPos = { f:GetLeft(), f:GetTop() }
end

-- The game's look has no ground: over the game's own quest tracker the two texts would run into each other. So it stands beside it.
-- pure: a box = { left, right, top, bottom } in screen units; returns where our left edge and top go, nil when nothing is in the way
function T.Beside(ours, theirs, gap)
  if not theirs or ours.right <= theirs.left or ours.left >= theirs.right or ours.top <= theirs.bottom or ours.bottom >= theirs.top then return end
  local w = ours.right - ours.left
  if theirs.left - gap - w >= 0 then return theirs.left - gap - w, ours.top end
  return ours.left, theirs.bottom - gap -- no room on its left: under it
end
-- where the quest tracker is drawn: the one of Improved Forever when it stands in for the game's. Only read, never touched: a change to
-- a frame of the game from here would block its buttons
local function QuestTracker()
  for _, name in ipairs({ "IFObjectiveTrackerFrame", "ObjectiveTrackerFrame" }) do
    local q = _G[name]
    if type(q) == "table" and q.IsVisible and q:IsVisible() then
      local box = q.NineSlice and q.NineSlice:IsVisible() and q.NineSlice or q
      local k = box:GetEffectiveScale()
      local l, r, t, b = box:GetLeft(), box:GetRight(), box:GetTop(), box:GetBottom()
      if l and r and t and b and r > l and t > b then return { left = l * k, right = r * k, top = t * k, bottom = b * k } end
    end
  end
end

-- anchored by its top left corner, so the panel grows downwards when the list gets longer
local dragging
local function Place()
  if dragging then return end
  local p = UI().trackerPos
  local x, y = p and p[1], p and p[2]
  local side
  if native then
    local ok, nx, ny = pcall(function()
      local k, ui = f:GetEffectiveScale(), UIParent:GetEffectiveScale()
      local w, h = f:GetWidth() * k, Z.max * k -- its full height: it must not jump aside each time a step is longer
      local left = x and x * k or (UIParent:GetRight() * ui - 320 * k - w)
      local top = y and y * k or (UIParent:GetTop() * ui - 200 * k)
      local a, b = T.Beside({ left = left, right = left + w, top = top, bottom = top - h }, QuestTracker(), 16 * ui)
      if a then return a / k, b / k end
    end)
    if ok and nx then x, y, side = nx, ny, true end
  end
  if f.atX == x and f.atY == y and f.placed then return end
  f.atX, f.atY, f.placed, f.aside = x, y, true, side
  f:ClearAllPoints()
  if x and y then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
  else f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -320, -200) end
end

-- right click on a step: a small menu: start over from that step, or report it as wrong
local rowMenus = {}
-- a button in the look of the tracker
local function Push(parent, text, w, h, name, template)
  if not native then return S.Button(parent, text, w, h, name, template) end
  local b = CreateFrame("Button", name and name .. "Native", parent, "UIPanelButtonTemplate" .. (template and "," .. template or ""))
  b:SetSize(w, h); b:SetText(text)
  return b
end
-- a small window of the tracker in the look of the game's: dark, a thin grey edge
local function Dark(fr) fr:SetBackdropColor(.05, .04, .03, .95); fr:SetBackdropBorderColor(.5, .45, .35, 1) end
function T.RowMenu(row)
  local rowMenu = rowMenus[native]
  if not rowMenu then
    local name = native and "OpenGuideRowMenuNative" or "OpenGuideRowMenu"
    rowMenu = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    rowMenus[native] = rowMenu
    S.Panel(rowMenu, "panel", 10)
    rowMenu:SetFrameStrata("FULLSCREEN_DIALOG"); rowMenu:SetSize(140, 55); rowMenu:SetClampedToScreen(true)
    rowMenu.item = Push(rowMenu, "Restart here", 128, 22)
    rowMenu.item:SetPoint("TOP", 0, -4)
    rowMenu.report = Push(rowMenu, "Report a problem", 128, 22)
    rowMenu.report:SetPoint("BOTTOM", 0, 4)
    rowMenu.report:SetScript("OnClick", function() rowMenu:Hide(); if rowMenu.idx then GF.Report.Show(rowMenu.idx) end end)
    rowMenu.item:SetScript("OnClick", function() rowMenu:Hide(); if rowMenu.idx then GF.Run.RestartFrom(rowMenu.idx) end end)
    -- closes on a click anywhere else or when the mouse leaves for a moment
    rowMenu:SetScript("OnUpdate", function(self, dt)
      if self:IsMouseOver(8, -8, -8, 8) then self.out = 0 else self.out = (self.out or 0) + dt; if self.out > 1.2 then self:Hide() end end
    end)
    rowMenu:EnableMouse(true)
    tinsert(UISpecialFrames, name)
    rowMenu:Hide()
  end
  if native then Dark(rowMenu) end
  rowMenu.idx, rowMenu.out = row.idx, 0
  local x, y = GetCursorPosition()
  local sc = UIParent:GetEffectiveScale()
  rowMenu:ClearAllPoints(); rowMenu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / sc - 10, y / sc + 10)
  rowMenu:Show()
end

-- the macro button of the current step: a secure button, so its slash commands (target the chicken, /chicken, /cheer) run on the click.
-- In a fight the game forbids moving or hiding a secure button and every frame it hangs on. So it is no part of the panel: it lies
-- over its place on the current card, and in a fight it is only made invisible when the card has moved away under it.
-- Its macro is the guide's own, or, on a step about an NPC or a mob, one of the addon's that targets and marks it (Guide.TargetMacro).
function T.Macro(s, idx)
  if s.macro then return s.macro, s.btn or (s.macro:match("^(/%S+)") or "Do it") end
  local macro = GF.Guide.TargetMacro(GF.Run.Unit(s, idx), SLASH_TARGET_MARKER1)
  if macro then return macro, "Target" end
end
local act -- the one of the look on the screen
local acts = {}
local function Act()
  if acts[native] then act = acts[native] return act end
  act = Push(UIParent, "", 96, 20, "OpenGuideTrackerAct", (native and "" or "BackdropTemplate,") .. "SecureActionButtonTemplate")
  acts[native] = act
  act:SetFrameStrata("MEDIUM"); act:SetFrameLevel(50)
  act:SetClampedToScreen(false)
  act:RegisterForClicks("AnyUp", "AnyDown")
  act:SetAttribute("type", "macro")
  act:HookScript("OnEnter", function(self)
    if self:GetAlpha() == 0 then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(self:GetText() or "Do it", 1, .82, 0)
    GameTooltip:AddLine("Runs:", .7, .7, .7)
    for line in ((self:GetAttribute("macrotext") or "") .. "\n"):gmatch("(.-)\n") do GameTooltip:AddLine(line, 1, 1, 1) end
    GameTooltip:Show()
  end)
  act:HookScript("OnLeave", function() GameTooltip:Hide() end)
  act:Hide()
  return act
end
local function PlaceAct()
  local g, step, row = GF.Run.Guide(), nil, nil
  if g and f and f:IsShown() then
    step = g.steps[GF.Run.Index()]
    for _, r in ipairs(rows) do if r:IsShown() and r.idx == GF.Run.Index() then row = r end end
  end
  local macro, label
  if row and step then macro, label = T.Macro(step, GF.Run.Index()) end
  if not macro and not act then return end
  local x, y
  if macro then
    x, y = row:GetRight(), row:GetBottom()
    if x and y then x, y = x - (row.go:IsShown() and 66 or 0), y + 2 else macro = nil end
  end
  if InCombatLockdown() then
    for look, b in pairs(acts) do if look ~= native then b:SetAlpha(0) end end
    if act and act == acts[native] then
      local there = macro and act:IsShown() and act:GetAttribute("macrotext") == macro and math.abs(act.x - x) < 2 and math.abs(act.y - y) < 2 and act.scale == f:GetScale()
      act:SetAlpha(there and 1 or 0)
    end
    return
  end
  for look, b in pairs(acts) do if look ~= native then b:Hide() end end
  local b = Act()
  if not macro then b:Hide() return end
  b.x, b.y, b.scale = x, y, f:GetScale()
  b:SetAttribute("macrotext", macro)
  b:SetText(label)
  b:SetScale(b.scale)
  b:ClearAllPoints(); b:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", x, y)
  b:SetAlpha(1); b:Show()
end

-- a step in the size of the panel
local function SizeRow(r)
  r:SetWidth(RowW())
  r.ring:SetSize(Z.stone, Z.stone); r.disc:SetSize(Z.stone - 5, Z.stone - 5); r.noSize, r.noTile = Z.no, not Z.tile
  r.hl:SetPoint("TOPLEFT", Z.stone + 4, 3)
  r.text:ClearAllPoints(); r.text:SetPoint("TOPLEFT", Z.text, Z.tile and -6 or -3)
end

local function RowClick(self, button)
  if not self.idx then return end
  if button == "RightButton" then T.RowMenu(self) else GF.Run.Goto(self.idx) end
end
local function Row(i)
  if native then return GF.Native.Row(f, i, RowClick, function() GF.Run.Next() end) end
  local r = CreateFrame("Button", "OpenGuideTrackerRow" .. i, f)
  r.hl = r:CreateTexture(nil, "HIGHLIGHT")
  r.hl:SetPoint("BOTTOMRIGHT", 4, 1); S.Fill(r.hl, S.HOVER)
  S.Marks(r)
  r.text = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "body", 14, S.INK, true)
  r.text:SetWordWrap(true)
  r.text:SetJustifyH("LEFT"); r.text:SetJustifyV("TOP"); r.text:SetSpacing(2)
  r.sub = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "note", 13, S.INK, true)
  r.sub:SetWordWrap(true); r.sub:SetJustifyH("LEFT"); r.sub:SetSpacing(1)
  -- its objectives, one line each: made when needed, see ObjRow
  r.objs = {}
  -- where it is and what finishes it
  r.pin = r:CreateTexture(nil, "ARTWORK"); r.pin:SetTexture(MEDIA .. "place"); r.pin:SetSize(10, 11); r.pin:SetVertexColor(S.FLAG[1], S.FLAG[2], S.FLAG[3])
  r.place = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "body", 12, S.INK, true); r.place:SetWordWrap(false)
  r.when = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "note", 12, S.SOFT, true); r.when:SetWordWrap(false); r.when:SetJustifyH("LEFT")
  r.go = S.Button(r, "Next", 60, 22, "OpenGuideTrackerRow" .. i .. "Next", nil, "primary")
  r.go:SetPoint("BOTTOMRIGHT", 0, 2)
  r.go:SetScript("OnClick", function() GF.Run.Next() end)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  S.Links(r)
  r:SetScript("OnClick", RowClick)
  SizeRow(r)
  return r
end

-- section dropdown: every section with its done / total, a click jumps to its first step
local function MenuRow(i)
  local r = CreateFrame("Button", "OpenGuideSectionMenuRow" .. i, menu)
  r:SetSize(RowW() - 12, 20)
  r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); S.Fill(r.hl, S.PICKED)
  r.no = r:CreateFontString(nil, "OVERLAY", "OpenGuideFaint"); r.no:SetPoint("LEFT", 6, 0); r.no:SetWidth(18); r.no:SetJustifyH("RIGHT")
  r.count = r:CreateFontString(nil, "OVERLAY", "OpenGuideSmall"); r.count:SetPoint("RIGHT", -6, 0)
  r.check = r:CreateTexture(nil, "ARTWORK"); r.check:SetSize(12, 12); r.check:SetPoint("RIGHT", -6, 0); S.Art(r.check, S.ART.check)
  -- the way to a part; a pin on the nearest
  r.far = r:CreateFontString(nil, "OVERLAY", "OpenGuideSmall"); r.far:SetPoint("RIGHT", -46, 0); r.far:SetJustifyH("RIGHT")
  r.pin = r:CreateTexture(nil, "ARTWORK"); r.pin:SetTexture(MEDIA .. "place"); r.pin:SetSize(10, 11); r.pin:SetPoint("RIGHT", r.far, "LEFT", -4, 0)
  r.pin:SetVertexColor(S.FLAG[1], S.FLAG[2], S.FLAG[3])
  r.name = r:CreateFontString(nil, "OVERLAY", "OpenGuideText"); r.name:SetPoint("LEFT", 30, 0)
  r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
  r:SetScript("OnClick", function(self) menu:Hide(); if self.go then self.go() end end)
  return r
end

-- the lines of the menu: the sections, or (menu.parts) the parts of the guide. { name, done, total, go }, and which one is open
local function MenuItems(g)
  local out, cur = {}, 1
  if menu.parts then
    for k, p in ipairs(GF.Run.PartList(nil, true)) do
      out[k] = { name = p.name, done = p.done, total = p.total, yards = p.yards, near = p.near, go = function() GF.Run.GoPart(k) end }
      if p.current then cur = k end
    end
  else
    local secs, of = GF.Guide.Sections(g)
    local idx = GF.Run.Index()
    for k, sec in ipairs(secs) do
      local total = sec.to - sec.from + 1
      out[k] = { name = sec.name, done = math.max(0, math.min(total, idx - sec.from)), total = total, go = function() GF.Run.Goto(sec.from) end }
    end
    cur = of[GF.Run.View()] or #secs
  end
  return out, cur
end

local function FillMenu()
  local g = GF.Run.Guide()
  if not (menu and menu:IsShown() and g) then return end
  if menu.parts and not g.whole then menu:Hide() return end
  local list, cur = MenuItems(g)
  local shown = math.min(#list, MENU_ROWS)
  menu.off = math.max(0, math.min(menu.off or 0, #list - shown))
  for _, r in ipairs(menu.rows) do r:Hide() end
  for i = 1, shown do
    local n = i + menu.off
    local it = list[n]
    menu.rows[i] = menu.rows[i] or MenuRow(i)
    local r = menu.rows[i]
    local total, done = it.total, it.done
    r.go = it.go
    r.no:SetText(n)
    r.name:SetText(it.name)
    local ink = native and S.WHITE or S.INK
    local c = n == cur and (native and { 1, .82, 0 } or S.RED) or done >= total and (native and { .6, .6, .6 } or S.DONE) or ink
    r.name:SetTextColor(c[1], c[2], c[3]); r.count:SetTextColor(ink[1], ink[2], ink[3])
    local faint = native and { .6, .6, .6 } or S.FAINT
    r.no:SetTextColor(faint[1], faint[2], faint[3])
    r.check:SetShown(done >= total)
    r.far:SetText(it.yards and ("%d yd"):format(it.yards) or ""); r.pin:SetShown(it.near and true or false)
    local way = it.near and (native and { 1, .82, 0 } or S.RED) or faint
    r.far:SetTextColor(way[1], way[2], way[3])
    r.name:SetPoint("RIGHT", it.yards and -(50 + r.far:GetStringWidth() + (it.near and 16 or 0)) or -44, 0)
    r.count:SetText(done >= total and "" or ("%d/%d"):format(done, total))
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 20)
    r:Show()
  end
  menu:SetHeight(12 + shown * 20)
end

local function ToggleMenu(parts)
  if not menu then
    menu = CreateFrame("Frame", "OpenGuideSectionMenu", f, "BackdropTemplate")
    S.Panel(menu, "card", 12)
    menu:EnableMouse(true); menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", function(self, d) self.off = (self.off or 0) - d; FillMenu() end)
    menu.rows = {}
    menu:Hide()
  end
  if menu:IsShown() and menu.parts == parts then menu:Hide() return end
  local g = GF.Run.Guide()
  if not g then return end
  menu.parts = parts
  menu:SetParent(f); menu:SetFrameStrata("DIALOG")
  if native then Dark(menu) else S.Tint(menu, "card") end
  menu:SetWidth(RowW())
  for _, r in ipairs(menu.rows) do r:SetWidth(RowW() - 12) end
  menu:ClearAllPoints(); menu:SetPoint("TOPLEFT", parts and f.parts or f.bar, "BOTTOMLEFT", 0, -2)
  -- open with the current one in view
  local _, cur = MenuItems(g)
  menu.off = math.max(0, cur - math.ceil(MENU_ROWS / 2))
  menu:Show(); FillMenu()
end

-- a question of the runner (R.Asked) under the tracker: go on to the step the player has really reached, or back to a quest he gave up
local asks = {}
local function PlaceAsk()
  local a = f and f:IsShown() and GF.Run.Asked() or nil
  for look, b in pairs(asks) do if not a or look ~= native then b:Hide() end end
  if not a then return end
  local b = asks[native]
  if not b then
    b = CreateFrame("Frame", native and "OpenGuideAskNative" or "OpenGuideAsk", f, "BackdropTemplate")
    asks[native] = b
    S.Panel(b, "current", 12)
    b:EnableMouse(true)
    b.text = b:CreateFontString(nil, "OVERLAY", native and "GameFontHighlight" or "OpenGuideText")
    b.text:SetPoint("TOPLEFT", 12, -9); b.text:SetJustifyH("LEFT"); b.text:SetWordWrap(true)
    b.yes = Push(b, "", 110, 22, "OpenGuideAskYes"); b.yes:SetPoint("BOTTOMLEFT", 10, 9)
    b.yes:SetScript("OnClick", function() GF.Run.Answer(true) end)
    b.no = Push(b, "Stay here", 90, 22, "OpenGuideAskNo"); b.no:SetPoint("LEFT", b.yes, "RIGHT", 6, 0)
    b.no:SetScript("OnClick", function() GF.Run.Answer(false) end)
  end
  if native then Dark(b) end
  if a.kind == "ahead" then
    b.text:SetText(("You have already done the quests up to step %d."):format(a.to - 1))
  else
    local ok, title = pcall(function() return C_QuestLog.GetTitleForQuestID(a.quest) end)
    b.text:SetText(("%s is no longer in your quest log. Step %d takes it again."):format(ok and type(title) == "string" and title or "A quest of this guide", a.to))
  end
  local g = GF.Run.Guide()
  b.yes:SetText(a.to > #g.steps and "Finish" or ("Go to step %d"):format(a.to))
  b:SetWidth(RowW()); b.text:SetWidth(RowW() - 24)
  b:SetHeight(b.text:GetStringHeight() + 48)
  b:ClearAllPoints(); b:SetPoint("TOPLEFT", f, "BOTTOMLEFT", PAD, -4)
  b:Show()
end

local function GotoSection(delta)
  local g = GF.Run.Guide()
  if not g then return end
  local secs, of = GF.Guide.Sections(g)
  local sec = secs[(of[GF.Run.View()] or #secs) + delta]
  if sec then GF.Run.Goto(sec.from) end
end

-- how high the panel may get: it stops above the action bars. In its own units (the player can scale it)
local function Room()
  local scale, top = f:GetScale() or 1, f:GetTop()
  if type(top) ~= "number" then return Z.max end
  return math.min(Z.max, top - KEEP_BELOW / scale)
end

local function GotoPart(delta)
  local g = GF.Run.Guide()
  if g and g.whole then GF.Run.GoPart(g.part + delta) end
end
-- the list of parts: opened when a guide with parts is started, so the player picks where to begin
function T.ShowParts()
  local g = GF.Run.Guide()
  if not (g and g.whole and f and f:IsShown()) then return end
  if not (menu and menu:IsShown() and menu.parts) then ToggleMenu(true) end
end
function T.CloseMenu() if menu then menu:Hide() end end -- it lies over the other windows

local function Scale() return math.max(.7, math.min(1.5, UI().trackerScale or 1)) * Z.scale end
-- a new scale; the top left corner stays where it is
local function Rescale()
  local left, top, old, s = f:GetLeft(), f:GetTop(), f:GetScale(), Scale()
  if f.aside then local p = UI().trackerPos; left, top = p and p[1], p and p[2] end -- the player's own spot, not the one beside the quest tracker
  f:SetScale(s)
  f.placed = nil
  if left and top and s ~= old then UI().trackerPos = { left * old / s, top * old / s } end
  Place()
end
-- the parts of the panel that have two sizes
local function SizePanel()
  f:SetWidth(Z.w)
  if native then return end
  f.banner.h = Z.head; f.scene = nil
  f.dir:SetSize(Z.dir, Z.dir); f.dir.arrow:SetSize(Z.dir * .55, Z.dir * .55); f.icon:SetSize(Z.dir * .4, Z.dir * .4)
  f.dir:ClearAllPoints(); f.dir:SetPoint("TOPLEFT", 9, Z.tile and -7 or -9)
  S.Size(f.title, Z.title)
  local x = Z.dir + 16
  f.title:ClearAllPoints(); f.title:SetPoint("TOPLEFT", x, Z.tile and -11 or -9); f.title:SetPoint("RIGHT", Z.tile and f.hlBtn or f.menu, "LEFT", -6, 0)
  f.where:ClearAllPoints(); f.where:SetPoint("TOPLEFT", x, Z.tile and -31 or -25); f.where:SetPoint("RIGHT", -10, 0)
  f.arrowBtn:SetShown(Z.tile); f.hlBtn:SetShown(Z.tile) -- small: /og arrow and /og highlight
  f.parts.Resize(); f.bar.Resize()
  for _, r in ipairs(rows) do SizeRow(r) end
end
local frames = {} -- [native] = the tracker in that look
local function Pick()
  native = S.Native()
  Z = (native and GF.Native.SIZES or SIZES)[S.Compact() and "compact" or "normal"]
end
-- the look or the size has changed
function T.Resize()
  local old = f
  Pick()
  if not old then return end
  if menu then menu:Hide() end
  for _, m in pairs(rowMenus) do m:Hide() end
  if frames[native] == old then SizePanel(); Rescale(); T.Refresh() return end
  -- the other tracker takes its place, by its top left corner
  local left, top, s = old:GetLeft(), old:GetTop(), old:GetScale()
  if old.aside then local p = UI().trackerPos; left, top = p and p[1], p and p[2] end
  if left and top then UI().trackerPos = { left * s / Scale(), top * s / Scale() } end
  old:Hide()
  f = nil
  T.Create()
  SizePanel(); f:SetScale(Scale()); f.placed = nil; Place()
  T.Refresh()
end

local function Drag(self)
  dragging = true
  self:StartMoving()
  if act then if InCombatLockdown() then act:SetAlpha(0) else act:Hide() end end
end
local function Drop(self) self:StopMovingOrSizing(); dragging = nil; f.placed = nil; SavePos(); Place(); PlaceAct() end
-- wheel: scroll the step list; with Ctrl: size of the panel
local function Wheel(d)
  if IsControlKeyDown and IsControlKeyDown() then
    UI().trackerScale = math.max(.7, math.min(1.5, (UI().trackerScale or 1) + d * .05))
    Rescale(); PlaceAct()
  elseif d > 0 or not T.atEnd then
    T.scroll = (T.scroll or 0) - d
    T.Refresh()
  end
end
local function Stop() GF.Run.Stop() end
local function Less() UI().trackerMin = not UI().trackerMin or nil; T.scroll = nil; T.Refresh() end
local function Guides() GF.Picker.Toggle() end

function T.Create()
  if f then return f end
  Pick()
  f = frames[native]
  if f then rows = f.rows return f end
  if native then
    f = GF.Native.Create({ stop = Stop, min = Less, guides = Guides, part = GotoPart, section = GotoSection, list = ToggleMenu, drag = Drag, drop = Drop, wheel = Wheel })
    frames[native], rows = f, f.rows
    f:SetScale(Scale()); Place()
    return f
  end
  f = CreateFrame("Frame", "OpenGuideTracker", UIParent, "BackdropTemplate")
  frames[native] = f
  S.Panel(f, "panel", 14)
  f:SetFrameStrata("MEDIUM")
  f:SetScale(Scale())
  f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:EnableMouseWheel(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", Drag); f:SetScript("OnDragStop", Drop)
  f:SetScript("OnMouseWheel", function(_, d) Wheel(d) end)
  Place()

  -- header, on the picture of the guide's zone
  f.banner = S.Banner(f, 4, 50, .5)
  -- round button: an arrow that points to the current step's spot, or the icon of the step when it has none
  f.dir = CreateFrame("Frame", "OpenGuideTrackerArrow", f)
  f.dir:SetSize(40, 40); f.dir:SetPoint("TOPLEFT", 9, -7)
  f.dir.ring = f.dir:CreateTexture(nil, "BACKGROUND"); f.dir.ring:SetAllPoints(); f.dir.ring:SetTexture(MEDIA .. "ring")
  f.dir.arrow = f.dir:CreateTexture(nil, "ARTWORK")
  f.dir.arrow:SetSize(22, 22); f.dir.arrow:SetPoint("CENTER"); f.dir.arrow:SetTexture(MEDIA .. "needle")
  f.icon = f.dir:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(16, 16); f.icon:SetPoint("CENTER")
  f.dir:SetScript("OnUpdate", function(self, dt)
    self.t = (self.t or 0) + dt
    if self.t < .05 or not self.at then return end
    self.t = 0
    local a = GF.Run.Env.bearing and GF.Run.Env.bearing(self.at)
    if a then self.arrow:SetRotation(a) end
  end)
  f.close = S.RoundButton(f, "OpenGuideTrackerClose", "close", "Stop this guide", "Your place in it is kept.")
  f.close:SetPoint("TOPRIGHT", -8, -8)
  f.close:SetScript("OnClick", Stop)
  f.min = S.RoundButton(f, "OpenGuideTrackerMin", "up", function() return UI().trackerMin and "Show all steps" or "Show only the current step" end)
  f.min:SetPoint("RIGHT", f.close, "LEFT", -3, 0)
  f.min:SetScript("OnClick", Less)
  f.menu = S.RoundButton(f, "OpenGuideTrackerMenu", "guides", "Choose a guide", "Ctrl + mouse wheel on the tracker changes its size.")
  f.menu:SetPoint("RIGHT", f.min, "LEFT", -3, 0)
  f.menu:SetScript("OnClick", Guides)
  -- switches (dim when off): the world arrow, the markers on the step's NPCs and mobs
  local function Switch(b, on) b:SetOn(on) end
  f.arrowBtn = S.RoundButton(f, "OpenGuideTrackerArrowToggle", "way",
    function() return GF.Arrow.On() and "Hide the world arrow" or "Show the world arrow" end, "The arrow on the screen that points to the step's spot (/og arrow). Drag it to move it.")
  f.arrowBtn:SetPoint("RIGHT", f.menu, "LEFT", -3, 0)
  f.arrowBtn:SetScript("OnClick", function() GF.Arrow.Toggle() end)
  f.hlBtn = S.RoundButton(f, "OpenGuideTrackerHighlightToggle", "mark",
    function() return GF.Highlight.On() and "Stop marking the step's NPCs and mobs" or "Mark the step's NPCs and mobs" end,
    "A marker over the nameplate of who the step is about, and a line in their tooltip (/og highlight). Nameplates have to be on.")
  f.hlBtn:SetPoint("RIGHT", f.arrowBtn, "LEFT", -3, 0)
  f.hlBtn:SetScript("OnClick", function() GF.Highlight.Toggle() end)
  f.Switch = Switch
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  S.Font(f.title, "title", 17, S.CREAM)
  f.title:SetJustifyH("LEFT"); f.title:SetWordWrap(false)
  f.where = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  S.Font(f.where, "label", 11, S.GOLD)
  f.where:SetJustifyH("LEFT"); f.where:SetWordWrap(false)

  -- a bar: a sign with a name (click: the list), the arrows to the ones before and after. One for the section; a guide with
  -- parts has one for the part above it
  local function Bar(name, what, go, open)
    local b = CreateFrame("Frame", nil, f)
    local function Way(way, glyph, tip) return S.IconButton(b, "OpenGuideTracker" .. way, { file = MEDIA .. "glyphs\\" .. glyph }, 16, tip, nil, S.INK) end
    local nxt = Way(name == "Section" and "Next" or name .. "Next", "right", "Next " .. what); nxt:SetPoint("RIGHT", 2, 0)
    nxt:SetScript("OnClick", function() go(1) end)
    local no = S.Font(b:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "body", 12, S.INK, true); no:SetPoint("RIGHT", nxt, "LEFT", -1, 0)
    local prev = Way(name == "Section" and "Prev" or name .. "Prev", "left", "Previous " .. what); prev:SetPoint("RIGHT", no, "LEFT", -1, 0)
    prev:SetScript("OnClick", function() go(-1) end)
    local sec = CreateFrame("Button", "OpenGuideTracker" .. name, b)
    sec:SetPoint("TOPLEFT"); sec:SetPoint("BOTTOMLEFT")
    local sign = S.Sign(sec)
    sec:SetScript("OnClick", function(self) if self.many then open() end end)
    local label = S.Font(sec:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), "title", 17, S.CREAM)
    label:SetPoint("LEFT", 11, 0); label:SetWordWrap(false); label:SetJustifyH("LEFT")
    local down = sec:CreateTexture(nil, "ARTWORK")
    down:SetSize(14, 14); down:SetPoint("LEFT", label, "RIGHT", 4, 0); S.Glyph(down, "down"); down:SetVertexColor(1, .965, .863)
    function b.Resize() b:SetHeight(Z.bar); S.Size(label, Z.label) end
    function b.Set(y, text, k, n, color)
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", PAD, -y); b:SetPoint("TOPRIGHT", -PAD, -y); b:Show()
      local many = n > 1
      sec.many = many
      prev:SetShown(many); nxt:SetShown(many); down:SetShown(many)
      prev:SetEnabled(k > 1); nxt:SetEnabled(k < n)
      no:SetText(many and ("%d/%d"):format(k, n) or "")
      label:SetWidth(0)
      S.SetText(label, text)
      local extra = many and 34 or 16
      local room = RowW() - (many and 84 or 0) - 13 - 11 - extra
      if label:GetStringWidth() > room then label:SetWidth(room) end
      local w = 11 + math.min(room, label:GetStringWidth()) + extra - 8
      sign.Set(w, color); sec:SetWidth(w + 13)
    end
    return b
  end
  f.parts = Bar("Part", "part", GotoPart, function() ToggleMenu(true) end)
  f.bar = Bar("Section", "section", GotoSection, function() ToggleMenu(false) end)
  f.road = S.Road(f, PAD)

  -- footer: progress of the whole guide
  f.prog = S.Progress(f, 4, true)
  f.steps = f:CreateFontString(nil, "OVERLAY", "OpenGuideSmall")
  f.steps:SetPoint("TOPLEFT", f.prog, "BOTTOMLEFT", 0, -5)
  f.pct = f:CreateFontString(nil, "OVERLAY", "OpenGuideLabel")
  f.pct:SetPoint("TOPRIGHT", f.prog, "BOTTOMRIGHT", 0, -5)
  f.foot = f:CreateFontString(nil, "OVERLAY", "OpenGuideFaint")
  f.foot:SetPoint("TOP", f.prog, "BOTTOM", 0, -5); f.foot:SetJustifyH("CENTER")
  rows = {}
  f.rows = rows
  SizePanel()
  f:Hide()
  return f
end

-- one objective line of a step: a dot, what it is, how far
local function ObjRow(r, k)
  local o = {}
  o.icon = r:CreateTexture(nil, "ARTWORK"); o.icon:SetTexture(MEDIA .. "circle"); o.icon:SetSize(6, 6); S.Dye(o.icon, S.INK)
  o.count = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "body", 13, S.INK, true); o.count:SetJustifyH("RIGHT")
  o.name = S.Font(r:CreateFontString(nil, "OVERLAY", "OpenGuideText"), "body", 13, S.INK, true)
  o.name:SetPoint("LEFT", o.icon, "RIGHT", 6, 0); o.name:SetPoint("RIGHT", o.count, "LEFT", -6, 0)
  o.name:SetJustifyH("LEFT"); o.name:SetWordWrap(false)
  o.art = r:CreateTexture(nil, "ARTWORK"); o.art:Hide() -- Objective() names a goal and picks an art for it; the dot is drawn instead
  r.objs[k] = o
  return o
end

local function ItemName(id, fallback)
  return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or fallback
end

local QUEST_VERB = { accept = "Accept", turnin = "Turn in", complete = "Complete" }
local ITEM_VERB = { use = "Use ", buy = "Buy ", equip = "Equip " }
local SPELL_VERB = { learn = "Learn ", cast = "Cast ", aura = "" }
local function SpellName(id)
  local ok, n = pcall(function() return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) end)
  return ok and type(n) == "string" and n or nil
end
local function Named(s, key, id) local t = s[key]; return t and (not s.goals or t.id == id) and t.name or nil end

-- what an objective counts: sets the icon, returns its name. d = the step's `done` or one of its goals (which may carry a name).
local function Objective(tex, s, d)
  local t = d.type
  if t == "kill" then
    S.Art(tex, S.ART.skull)
    return d.name or (s.mob and (not s.goals or s.mob.id == d.npc) and s.mob.name) or "Kills"
  elseif t == "item" or t == "use" or t == "loot" or t == "buy" or t == "equip" then
    local id = d.id or d.item
    local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    if icon then tex:SetTexture(icon); tex:SetTexCoord(.08, .92, .08, .92) else S.Art(tex, S.ART.item) end
    local name = d.name or (s.item and (s.item.id == id or not s.item.id and not s.goals) and s.item.name) or ItemName(id, "Items")
    return ITEM_VERB[t] and not d.name and (ITEM_VERB[t] .. name) or name
  elseif t == "learn" or t == "cast" or t == "aura" then
    local ok, icon = pcall(function() return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(d.spell) end)
    if ok and icon then tex:SetTexture(icon); tex:SetTexCoord(.08, .92, .08, .92) else S.Art(tex, t == "learn" and S.ART.skill or S.ART.use) end
    return d.name or (SPELL_VERB[t] .. (SpellName(d.spell) or "the spell"))
  elseif t == "emote" then
    S.Art(tex, S.ART.emote)
    return d.name or ("/" .. d.emote:lower())
  elseif t == "friendly" or t == "target" then
    S.Art(tex, t == "target" and S.ART.target or S.ART.emote)
    local who = Named(s, "mob", d.npc) or Named(s, "npc", d.npc)
    return d.name or (t == "target" and ("Target " .. (who or "it")) or ((who or "It") .. " is friendly"))
  elseif t == "level" or t == "train" then
    S.Art(tex, S.ART.skill)
    return d.name or (t == "train" and ("Skill cap " .. d.cap) or "Level")
  elseif t == "area" or t == "flight" then
    S.Art(tex, S.ART.go)
    if t == "flight" then return d.name or "Take the flight" end
    local ok, n = pcall(function() return d.zone and C_Map.GetAreaInfo(d.zone) or C_Map.GetMapInfo(d.map).name end)
    return d.name or (ok and type(n) == "string" and n) or "Go there"
  elseif t == "home" then
    S.Art(tex, S.ART.talk)
    return d.name or "Make this inn your home"
  elseif t == "interact" then
    S.Art(tex, S.ART.use)
    return d.name or Named(s, "object", d.object) or "Open it"
  elseif t == "objective" then
    S.Art(tex, d.npc and S.ART.skull or S.ART.turnin)
    local ok, text = pcall(function()
      local o = d.index and C_QuestLog.GetQuestObjectives(d.quest)[d.index]
      if o and type(o.text) == "string" then return (o.text:gsub("^%d+/%d+%s*", "")) end
      return C_QuestLog.GetTitleForQuestID(d.quest)
    end)
    return d.name or (ok and text) or "Quest objective"
  elseif t == "quest" then
    S.Art(tex, d.state == "accept" and S.ART.accept or S.ART.turnin)
    local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(d.id)
    return d.name or (QUEST_VERB[d.state] .. (title and (": " .. title) or " the quest"))
  elseif t == "talk" then
    S.Art(tex, S.ART.talk)
    return d.name or (s.npc and (not s.goals or s.npc.id == d.npc) and s.npc.name) or "Talk"
  end
  S.Art(tex, S.ART.skill)
  return d.name or (t == "skill" and GF.LINES[d.line]) or "Skill"
end

local COUNTED = { kill = true, item = true, skill = true, loot = true, buy = true, cast = true, level = true, objective = true }

local function Where(s)
  if not s.at then return end
  local d = GF.Run.Env.yards(s.at)
  return d and ("%d yd"):format(d) or ("go to %.0f, %.0f"):format(s.at.x, s.at.y), d ~= nil
end

local finished_ = false
local function MapName(map)
  local ok, info = pcall(function() return C_Map.GetMapInfo(map) end)
  return ok and info and info.name or ("map " .. map)
end

T.Objective, T.COUNTED, T.Where, T.MapName = Objective, COUNTED, Where, MapName -- for Native.lua

local function Fill(r, idx, s, current, done, ticked)
  r.idx = idx
  done = done or ticked
  if native then
    local states = not done and (s.goals or current and s.done and COUNTED[s.done.type]) and GF.Run.Goals(s, idx) or {}
    return GF.Native.Fill(r, idx, s, current, done, states, current and not finished_ and true or false)
  end
  S.Mark(r, idx, s, current, done)
  local tw = RowW() - Z.text
  r.text:SetWidth(tw); r.sub:SetWidth(tw)
  S.SetText(r.text, done and (S.Hex.DONE .. GF.Guide.Plain(s.text) .. "|r") or GF.Guide.Render(s.text, S.light, GF.Guide.TipOf(s, S.ZoneId)))
  local h = (Z.tile and 6 or 3) + r.text:GetStringHeight() + 4
  local function Under(fs, x) fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", r, "TOPLEFT", Z.text + (x or 0), -h) end
  -- the note, on the step to do now
  local sub = current and s.note or ""
  S.SetText(r.sub, sub)
  if sub ~= "" then Under(r.sub); h = h + r.sub:GetStringHeight() + 4 end
  -- objectives: all goals of a step, and a single `done` that counts something on the step to do now
  local single = not s.goals and current and s.done and COUNTED[s.done.type]
  local states = not done and (s.goals or single) and GF.Run.Goals(s, idx) or {}
  for k, o in ipairs(r.objs) do
    local on = states[k] ~= nil
    o.icon:SetShown(on); o.name:SetShown(on); o.count:SetShown(on)
  end
  for k, g in ipairs(states) do
    local o = r.objs[k] or ObjRow(r, k)
    local d = g.goal
    o.icon:Show(); o.name:Show(); o.count:Show()
    local name = Objective(o.art, s, d)
    local tip = GF.Guide.GoalTip(d)
    if tip then name = "|Hog:" .. tip .. "|h" .. name .. "|h" end
    local counts = COUNTED[d.type] and (g.need or 1) >= 1
    S.SetText(o.name, counts and name or (name .. ": " .. S.Hex.SOFT .. GF.Guide.Finish(d) .. "|r"))
    o.icon:ClearAllPoints(); o.icon:SetPoint("TOPLEFT", r, "TOPLEFT", Z.text + 2, -(h + 5))
    o.count:ClearAllPoints(); o.count:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -h - 1.5)
    o.count:SetText(counts and ("%d/%d"):format(g.have, g.need) or g.done and "done" or "")
    local c = g.done and S.LEAF or S.INK
    o.name:SetTextColor(c[1], c[2], c[3]); o.count:SetTextColor(c[1], c[2], c[3])
    h = h + 18
  end
  -- the place, and what finishes the step
  local small = not Z.tile -- the small panel: the place on the step to do now only, no "Done when"
  local place = not done and s.at and (current or not small) and ("%s %.1f, %.1f"):format(MapName(s.at.map), s.at.x, s.at.y) or nil
  r.pin:SetShown(place ~= nil); r.place:SetShown(place ~= nil)
  local x = 0
  if place then
    S.SetText(r.place, "|Hog:zone:" .. s.at.map .. "|h" .. place .. "|h"); Under(r.place, 14); r.pin:ClearAllPoints(); r.pin:SetPoint("RIGHT", r.place, "LEFT", -4, 0)
    x = 14 + r.place:GetStringWidth() + 12
  end
  local when = not done and not s.goals and not small and ("Done when " .. GF.Guide.Finish(s.done)) or ""
  r.when:SetText(when); r.when:SetShown(when ~= "")
  if when ~= "" and place and x + r.when:GetStringWidth() > tw then h = h + 16; x = 0 end -- no room beside the place
  if when ~= "" then Under(r.when, x) end
  if place or when ~= "" then h = h + 17 end
  local manual = current and ((not s.goals and (not s.done or s.done.type == "manual")) or GF.Run.Armed())
  -- the current step always has a Next button (also on a step the addon detects, when the detection
  -- misses, e.g. a quest the game does not flag)
  local go = current and not finished_ and true or false
  r.go:SetShown(go)
  r.go:SetText("Next")
  local wantAct = current and not finished_ and T.Macro(s, idx) and true or false -- its button: PlaceAct
  -- the buttons stand on the last line when it leaves room, else under it
  local need = (go and 66 or 0) + (wantAct and 102 or 0)
  if need > 0 then h = h + ((x + (when ~= "" and r.when:GetStringWidth() or 0) + need <= tw and not s.goals) and 6 or 26) end
  r:SetHeight(math.max(Z.row, h))
end

function T.Refresh()
  local g = GF.Run.Guide()
  if not g then
    if f then f:Hide() end
    if menu then menu:Hide() end
    PlaceAct()
    return
  end
  T.Create()
  local idx, n = GF.Run.Index(), #g.steps
  local secs, of = GF.Guide.Sections(g)
  local si = of[GF.Run.View()] or #secs
  local sec = secs[si]
  local total = sec.to - sec.from + 1
  local finished = idx > n
  finished_ = finished
  -- the step on screen can already be done (the player went back to it): it is ticked, still the current card
  local curDone = false

  -- the list goes back to the current step whenever the step changes
  local key = g.id .. ":" .. idx .. ":" .. GF.Run.View()
  if T.key ~= key then T.key, T.scroll = key, nil end

  -- header: where the current step is
  local step = g.steps[idx]
  local where, near = nil, false
  if step then where, near = Where(step) end
  local whole = g.whole
  local scene = GF.Scenes.Of(g)
  local band = GF.Scenes.BAND[scene]
  if native then f.Head((whole or g).title, UI().trackerMin)
  else
    S.SetText(f.title, (whole or g).title)
    if f.scene ~= scene then
      f.scene = scene
      f.banner.Set(GF.Scenes.Wide(scene), Z.w - 8)
    end
    f.dir.at = near and step.at or nil
    f.dir.arrow:SetShown(near and true or false); f.icon:SetShown(not near)
    if not near then
      S.Glyph(f.icon, step and GF.Guide.Icon(step) or "check")
    end
    if finished then f.where:SetText("|cff5fd35f" .. (whole and "Part" or "Guide") .. " finished|r")
    elseif where then f.where:SetText(where)
    else f.where:SetText(("step %d of %d"):format(idx, n)) end
    S.Glyph(f.min.icon, UI().trackerMin and "expand" or "up")
    f.Switch(f.arrowBtn, GF.Arrow.On()); f.Switch(f.hlBtn, GF.Highlight.On())
  end

  -- the bars: the part, the section. A part without sections of its own needs no second bar
  local top = Z.head + Z.under
  if whole then f.parts.Set(top, g.title, g.part, #g.parts, S.FLAG); top = top + Z.bar + 6 else f.parts:Hide() end
  if whole and #secs == 1 then f.bar:Hide() else f.bar.Set(top, sec.name, si, #secs, band); top = top + Z.bar + Z.barGap end

  -- the steps that fit: one done step above the current one, the rest below; the wheel moves the window
  local room, stop = Room() - Z.foot, sec.to
  if UI().trackerMin then stop = math.min(idx, n) end
  local function Lay(from) -- lays out the steps from this one on; returns the last one that fits, and where it ends
    for _, r in ipairs(rows) do r:Hide() end
    local y, last = -top, from - 1
    for i = from, stop do
      local k = i - from + 1
      rows[k] = rows[k] or Row(k)
      local r = rows[k]
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
      Fill(r, i, g.steps[i], i == idx, i < idx, i == idx and curDone)
      if k > 1 and r:GetHeight() - y > room then r:Hide() break end
      r:Show()
      y, last = y - r:GetHeight() - Z.gap, i
    end
    return last, y
  end
  local from = idx
  if not UI().trackerMin then
    local first = math.max(sec.from, math.min(idx - 1, sec.to))
    T.scroll = math.max(sec.from - first, math.min(sec.to - first, T.scroll or 0))
    from = first + T.scroll
  end
  local last, y = Lay(from)
  if not UI().trackerMin and T.scroll == 0 then
    if last < idx and idx <= sec.to then from = idx; last, y = Lay(from) end -- the current step is always in view
    while last == sec.to and from > sec.from do -- near the end of a section: fill the panel with done steps
      local l2, y2 = Lay(from - 1)
      if l2 < sec.to then last, y = Lay(from) break end
      from, last, y = from - 1, l2, y2
    end
  end
  T.atEnd = last >= sec.to
  local hidden = UI().trackerMin and 0 or total - (last - from + 1)
  -- footer
  local doneSteps = math.min(idx - 1 + (curDone and 1 or 0), n)
  local more = finished and (whole and "choose another part" or "choose another guide") or hidden > 0 and "scroll for more" or ""
  if native then
    y = f.Foot(y, doneSteps, n, finished and (whole and "Part finished: " or "Guide finished: ") .. more or more)
  else
    f.road.Set(top - 22, -y - Z.gap)
    f.prog:ClearAllPoints()
    f.prog:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, y - 4); f.prog:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD - 4, y - 4)
    f.prog:SetValue(doneSteps / n)
    f.steps:SetText(("%d / %d steps"):format(doneSteps, n))
    f.pct:SetText(("%d %%"):format(math.floor(doneSteps / n * 100 + .5)))
    f.foot:SetText(more)
    y = y - 4 - 3 - 5 - 12 - PAD - 2
  end
  f:SetHeight(-y)
  f:Show()
  Place()
  PlaceAct()
  PlaceAsk()
  FillMenu()
end

GF.Run.Subscribe(T.Refresh)
-- distance text keeps moving while walking
if C_Timer and C_Timer.NewTicker then
  C_Timer.NewTicker(0.5, function()
    local s = GF.Run.Guide() and GF.Run.Step()
    if not (f and f:IsShown()) then return end
    if s and s.at then T.Refresh() elseif native then Place(); PlaceAct() end -- the quest tracker grew
  end)
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED") -- after a fight the macro button can move again
ev:SetScript("OnEvent", function(_, e) if e == "PLAYER_REGEN_ENABLED" then PlaceAct() return end; S.SetTheme(GF.DB().ui.theme or "light"); if GF.Run.Guide() then GF.Run.Evaluate(); T.Refresh() end end)
