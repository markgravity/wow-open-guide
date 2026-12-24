-- Built-in guide: the Westfall Chicken companion (hidden quest CLUCK!, quest 3861). Ids from Forever's world database
-- (Farmer Saldean 233, Chicken 620, Special Chicken Feed 11109, Farm Chicken Egg object 161513, Chicken Egg 11110). Checked in the
-- Forever client 2026-12-18: /chicken on a Chicken turns it friendly after about ten tries, CLUCK! completes with the feed in the bags,
-- and /cheer at the chicken makes it peck at the feed. No step waits for the Next button: the /cheer step is an `emote` (2026-12-19). The egg after the hand-in follows the classic guides (warcraft.wiki.gg "Westfall Chicken").
if OpenGuide.Game.key ~= "forever" then return end
local M = 1436 -- Westfall
local FARM = { map = M, x = 55.9, y = 31.1, r = 4 }
OpenGuide.Library.Add({
  v = 1, id = "westfall-chicken-pet", title = "Westfall Chicken pet", author = "Open Guide", faction = "Alliance", minLevel = 1,
  tags = { "pet" },
  desc = "Get the Westfall Chicken companion: buy Special Chicken Feed at Saldean's Farm, befriend a chicken with /chicken, finish the hidden quest CLUCK! and loot the egg. Horde cannot take the quest but can loot the egg an Alliance friend makes.",
  steps = {
    { section = "Buy the feed", icon = "buy", text = "Buy {i:Special Chicken Feed} from {n:Farmer Saldean} at Saldean's Farm", npc = { id = 233, name = "Farmer Saldean", act = "Buy {i:Special Chicken Feed}" },
      at = FARM, done = { type = "item", id = 11109, count = 1 } },
    { section = "Befriend a chicken", icon = "emote", text = "Target a {n:Chicken} near the farm and type {q:/chicken} again and again until it turns friendly (green)",
      note = "About ten tries. Do not use the feed on it yet.", mob = { id = 620, name = "Chicken", act = "{q:/chicken} until friendly" }, at = FARM, macro = "/targetexact Chicken\n/chicken", btn = "Befriend", done = { type = "friendly", npc = 620 } },
    { text = "Accept {q:CLUCK!} from the friendly {n:Chicken}", npc = { id = 620, name = "Chicken" }, at = FARM, done = { type = "quest", id = 3861, state = "accept" } },
    { text = "With the feed in your bags, type {q:/cheer} at the chicken. It starts pecking at the feed", icon = "emote", note = "Never use the feed on the chicken directly: you would eat it.",
      npc = { id = 620, name = "Chicken", act = "{q:/cheer} at it" }, at = FARM, macro = "/cheer", btn = "Cheer", done = { type = "emote", emote = "CHEER", npc = 620 } }, -- finishes when "You cheer at Chicken." comes back
    { text = "Turn in {q:CLUCK!} to the {n:Chicken}", npc = { id = 620, name = "Chicken" }, at = FARM, done = { type = "quest", id = 3861, state = "turnin" } },
    { section = "Get the pet", icon = "loot", text = "Loot the {i:Farm Chicken Egg} that appears on the ground", object = { id = 161513, name = "Farm Chicken Egg" },
      at = FARM, done = { type = "item", id = 11110, count = 1 } },
    { text = "Use the {i:Chicken Egg} to add the Prairie Chicken to your pet journal", icon = "use", item = { id = 11110, name = "Chicken Egg" }, done = { type = "use", item = 11110 } },
  },
})
