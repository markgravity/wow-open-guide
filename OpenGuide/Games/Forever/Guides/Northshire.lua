-- Built-in guide: the Northshire Abbey starter quests. Ids and places come from Forever's own world database
-- (quest 15 opens only after 7 is turned in, and 7 after 783; Deputy Willem 823, Marshal McBride 197, Kobold Vermin 6, Kobold Worker 257).
if OpenGuide.Game.key ~= "forever" then return end
local M = 1429 -- Elwynn Forest map (Northshire Valley sits in its north-west)
OpenGuide.Library.Add({
  v = 1, id = "northshire-kobold-camp", title = "Northshire: Kobold Camp Cleanup", author = "Open Guide", faction = "Alliance", minLevel = 1,
  desc = "The first three quests of the Abbey: report to the Marshal, then clear the kobolds north of it, first the vermin, then the workers at Echo Ridge.",
  steps = {
    { section = "Northshire Abbey", text = "Accept {q:A Threat Within} from {n:Deputy Willem}", npc = { id = 823, name = "Deputy Willem" },
      at = { map = M, x = 48.2, y = 42.9, r = 1.5 }, done = { type = "quest", id = 783, state = "accept" } },
    { text = "Turn in {q:A Threat Within} to {n:Marshal McBride}", npc = { id = 197, name = "Marshal McBride" },
      at = { map = M, x = 48.9, y = 41.6, r = 1.5 }, done = { type = "quest", id = 783, state = "turnin" } },
    { text = "Accept {q:Kobold Camp Cleanup} from {n:Marshal McBride}", npc = { id = 197, name = "Marshal McBride" },
      at = { map = M, x = 48.9, y = 41.6, r = 1.5 }, done = { type = "quest", id = 7, state = "accept" } },
    { section = "Kobold camp", text = "Kill 10 {n:Kobold Vermin} north of the Abbey",
      at = { map = M, x = 48.9, y = 36.2, r = 4 },
      -- the quest log counts these kills (also the ones the player never targeted)
      goals = { { type = "objective", quest = 7, index = 1, npc = 6, name = "Kobold Vermin" } } },
    { text = "Turn in {q:Kobold Camp Cleanup} to {n:Marshal McBride} and accept {q:Investigate Echo Ridge}", npc = { id = 197, name = "Marshal McBride" },
      at = { map = M, x = 48.9, y = 41.6, r = 1.5 },
      goals = { { type = "quest", id = 7, state = "turnin", name = "Kobold Camp Cleanup" }, { type = "quest", id = 15, state = "accept", name = "Investigate Echo Ridge" } } },
    { section = "Echo Ridge", text = "Kill 10 {n:Kobold Worker} around the entrance of Echo Ridge Mine", note = "Past the vermin, further north. Some stand inside the mine.",
      at = { map = M, x = 48.0, y = 33.5, r = 4 },
      goals = { { type = "objective", quest = 15, index = 1, npc = 257, name = "Kobold Worker" } } },
    { section = "Report back", text = "Turn in {q:Investigate Echo Ridge} to {n:Marshal McBride}", npc = { id = 197, name = "Marshal McBride" },
      at = { map = M, x = 48.9, y = 41.6, r = 1.5 }, done = { type = "quest", id = 15, state = "turnin" } },
  },
})
