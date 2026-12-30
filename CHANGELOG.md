# Changelog

## Unreleased

- Dungeons: a kill step for a Wailing Caverns boss ticks when the boss dies, without looting the body. A boss killed before you reach its step ticks it when you get there.
- Step notes show names in colour instead of the raw `{n:...}` / `{d:...}` markup.

## 1.3.0

- Each guide keeps its own place: switch to another guide and come back to the same step.
- Automatic quests, off by default: accepts and turns in the quests of your step. It never picks a reward for you; hold Shift to leave a quest window alone.
- Target button: targets the NPC of the step and marks it.
- The tracker asks to skip ahead when you are already further on, and to go back when you drop a quest of an earlier step.
- The arrow says what to do at the spot and how long the way still takes, and shows a ring when you arrive.
- The parts menu shows distances and puts the nearest part on top.
- Key bindings: "Open Guide" in the game's Keybindings.
- A button on the minimap. `/og minimap` hides it or brings it back.
- The guide list can be resized, sorts guides into categories and has a page for each guide.
- World of Warcraft look: the tracker stands beside the game's quest tracker instead of over it.

## 1.2.0

- A guide can have a video: paste a YouTube or Facebook Reel link in the builder. The guide list shows the link to copy into your browser. Older versions of the addon still import such a guide, without the link.
- The tracker and the arrow can look like the game's own quest tracker and navigation: `/og wow`, or the arrow button at the top of the guide list. The look with the zone posters stays the default.
- Compact size: a narrow, short tracker. The button beside it, or `/og compact`.
- The addon knows which version of World of Warcraft it runs in. It works in WoW Forever, as before; a guide for another version is refused with a clear message instead of leading you to the wrong places.

## 1.1.0

- Parts: one guide can hold several small ones, for example "15 Secret Pets". Pick any part in the tracker; each has its own steps and progress. The builder makes them with "+ Part".
- The tracker never covers the action bars: a long section scrolls with the mouse wheel.

## 1.0.0

First release.

- Guides with a tracker whose steps tick themselves off, a world arrow and markers over NPCs.
- One guide for each of the twelve professions, from your current skill on.
- A guide builder with name suggestions and a recorder.
- Share codes (`!OG1!`): export your guide, import one from a friend or from wowopenguide.com.
- Light and dark look.
