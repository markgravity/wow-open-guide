-- Open Guide: "this step is wrong". The addon cannot send anything, so it writes a short text the player copies and pastes on the
-- website (web/src/report.js reads it: change the two together). No character or realm name is in it.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local P = {}
GF.Report = P

P.HEAD = "Open Guide step report"
P.URL = "wowopenguide.com/report"
local MAX_QUOTE = 100

-- one line, no "|" (an edit box reads it as the start of a code)
local function Clean(s) return (tostring(s):gsub("[%c|]+", " ")) end

-- the first `max` bytes, without cutting a letter in two
local function Cut(s, max)
  if #s <= max then return s end
  local n = max
  while n > 0 and s:byte(n + 1) >= 128 and s:byte(n + 1) < 192 do n = n - 1 end
  return s:sub(1, n) .. "..."
end

-- pure: the text of a report. g = the guide as it is followed (of a guide with parts: the part), i = the step in it,
-- c = { addon, version, build, interface, faction, class, level, map, x, y }, any of them may be missing
function P.Text(g, i, c)
  local s = g.steps[i]
  if not s then return end
  local out = { P.HEAD, ("Guide: %s - %s"):format(g.id, Clean((g.whole or g).title)) }
  if g.part then out[#out + 1] = ("Part: %d - %s"):format(g.part, Clean(g.title)) end
  out[#out + 1] = ("Step: %d of %d"):format(i, #g.steps)
  out[#out + 1] = "Step text: " .. Cut(Clean(GF.Guide.Plain(s.text)), MAX_QUOTE)
  out[#out + 1] = "Addon: " .. (c.addon or "unknown")
  out[#out + 1] = ("Game: %s.%s (%s)"):format(c.version or "?", c.build or "?", c.interface or "?")
  out[#out + 1] = ("Character: %s %s, level %s"):format(c.faction or "?", c.class or "?", c.level or "?")
  out[#out + 1] = c.map and ("Position: map %d at %.1f, %.1f"):format(c.map, c.x, c.y) or "Position: unknown"
  out[#out + 1] = "What is wrong: "
  return table.concat(out, "\n")
end

-- what the game can tell now
local function Client()
  local c = {}
  local meta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
  if meta then c.addon = meta("OpenGuide", "Version") end
  if GetBuildInfo then
    local version, build, _, interface = GetBuildInfo()
    c.version, c.build, c.interface = version, build, interface
  end
  if UnitFactionGroup then c.faction = UnitFactionGroup("player") end
  if UnitClass then c.class = select(2, UnitClass("player")) end -- the class's token, the same in every language
  if UnitLevel then c.level = UnitLevel("player") end
  local ok, map, x, y = pcall(GF.Run.Env.pos) -- nothing inside an instance
  if ok and map then c.map, c.x, c.y = map, x, y end
  return c
end

-- the box with the report of step i (default: the step on the screen); returns the text
function P.Show(i)
  local g = GF.Run.Guide()
  if not g then GF.Print("choose a guide first, then report the step that is wrong.") return end
  i = math.max(1, math.min(i or GF.Run.View(), #g.steps))
  local text = P.Text(g, i, Client())
  GF.Picker.ShowText("Report a problem", "Copy (Ctrl+C), then paste it at " .. P.URL .. " and say what is wrong.",
    ("%s  -  step %d"):format(g.title, i), text)
  return text
end
