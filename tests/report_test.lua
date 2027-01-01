-- luajit tests/report_test.lua  (run from the repo root)
local GF = dofile("tests/stub.lua")
for _, f in ipairs({ "Guide", "Report" }) do dofile("OpenGuide/" .. f .. ".lua") end
local fails = 0
local function ok(c, msg) if not c then fails = fails + 1; print("FAIL " .. msg) end end

local g = { id = "abc-1", title = "Pets | all", steps = { { text = "Go to {n:Saldean}" }, { text = ("é"):rep(80) } } }
local c = { addon = "1.3.0", version = "1.60.1", build = "60000", interface = 16001, faction = "Horde", class = "MAGE", level = 12, map = 1436, x = 55.94, y = 31.06 }
local t = GF.Report.Text(g, 1, c)
ok(t:sub(1, #GF.Report.HEAD) == GF.Report.HEAD, "head")
ok(t:find("\nGuide: abc-1 - Pets   all\n", 1, true), "guide line, no |")
ok(t:find("\nStep: 1 of 2\n", 1, true), "step")
ok(t:find("\nStep text: Go to Saldean\n", 1, true), "plain step text")
ok(t:find("\nGame: 1.60.1.60000 (16001)\nCharacter: Horde MAGE, level 12\nPosition: map 1436 at 55.9, 31.1\n", 1, true), "client")
ok(not t:find("|", 1, true) and not t:find("Tester", 1, true), "no | and no character name")
ok(not t:find("\nPart:", 1, true), "no part line")

local long = GF.Report.Text(g, 2, {})
ok(long:find("\nStep text: " .. ("é"):rep(50) .. "...\n", 1, true), "cut between letters")
ok(long:find("\nPosition: unknown\n", 1, true) and long:find("\nAddon: unknown\n", 1, true), "nothing known")

local part = { id = "abc-2", title = "Second", part = 2, whole = { title = "All pets" }, steps = { { text = "Buy it" } } }
ok(GF.Report.Text(part, 1, c):find("\nGuide: abc-2 - All pets\nPart: 2 - Second\nStep: 1 of 1\n", 1, true), "part")
ok(GF.Report.Text(g, 3, c) == nil, "no such step")

print(fails == 0 and "report: ok" or ("report: %d failed"):format(fails))
os.exit(fails == 0 and 0 or 1)
