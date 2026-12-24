-- Built-in demo guide: it shows every kind of step and how sections work. The first quests of a start zone are not stable ids
-- across rulesets, so the quest / mob ids here are examples only: step through it with Next or by clicking a step.
-- The `manual` steps here are pages to read (nothing happens in the game that could finish them), so they keep the Next button.
if OpenGuide.Game.key ~= "forever" then return end
OpenGuide.Library.Add({
  v = 1, id = "demo-how-it-works", title = "Demo: how a guide works", author = "Open Guide",
  desc = "A tour of the tracker in three sections: what a step looks like, the kinds of steps that finish by themselves, and how to get around. Make your own guides and share them as a code.",
  steps = {
    { section = "Welcome", text = "This is a {q:guide}. The step to do now has a red number; tap {n:Next} when you have done it.", done = { type = "manual" } },
    { text = "A guide is cut into {q:sections}. The bar on top names this one and counts its steps; the arrows go to the next one.", done = { type = "manual" } },
    { text = "Click the section name to jump to any section. Click a step to go back to it.", done = { type = "manual" } },

    { section = "Quests and kills", text = "Accept {q:A Visitor to Dun Morogh} from {n:Beldin Steelgrill} {d:(level 9)}",
      npc = { id = 1376, name = "Beldin Steelgrill" }, done = { type = "quest", id = 990001, state = "accept" } },
    { text = "Kill {n:Rockjaw Troggs} {d:(they count by themselves)}", mob = { id = 707, name = "Rockjaw Trogg" },
      done = { type = "kill", npc = 707, count = 8 }, note = "Any trogg in the valley counts." },
    { text = "Loot {i:Linen Cloth} from them", item = { id = 2589, name = "Linen Cloth", count = 6 }, done = { type = "item", id = 2589, count = 6 } },
    { text = "Talk to {n:Grelin Whitebeard} {d:(opening his window is enough)}", npc = { id = 786, name = "Grelin Whitebeard" },
      done = { type = "talk", npc = 786 } },
    { text = "Turn in {q:A Visitor to Dun Morogh} to {n:Earthseer Farsen} {d:(level 9)}",
      npc = { id = 990002, name = "Earthseer Farsen" }, done = { type = "quest", id = 990001, state = "turnin" } },

    { text = "Type {q:/wave} {d:(an emote finishes its step when the game shows it)}", done = { type = "emote", emote = "WAVE" } },

    { section = "Travel and skills", text = "Go to {n:Kharanos} {d:(the step ends when you are there)}", at = { map = 1426, x = 46.8, y = 52.4, r = 1.5 },
      done = { type = "arrive" }, note = "The distance shows while you are in the same zone." },
    { text = "Train {q:Leatherworking} to {i:50}", done = { type = "skill", line = 165, level = 50 } },
    { text = "That is all. Use the {n:guides} button on this tracker to pick another guide, or {n:Import} a share code.", done = { type = "manual" } },
  },
})
