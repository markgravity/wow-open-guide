# Open Guide

<img src="docs/logo.png" width="96" alt="Open Guide logo">

Step-by-step guides inside **World of Warcraft**, for **WoW Forever** so far. Pick a guide, and the tracker walks you
through it: the steps tick themselves off as you play, an arrow points the way, and the people you need are marked. Make
your own guides in the game and share them as a code.

More guides, free to copy: **[wowopenguide.com](https://wowopenguide.com)**.

<p align="center">
  <img src="media/tracker.webp" width="560" alt="The tracker and the arrow">
  <br>
  <img src="media/guides.webp" width="270" alt="The guide list">
  <img src="media/professions.webp" width="236" alt="A profession guide">
  <br>
  <img src="media/builder.webp" width="560" alt="The guide builder">
</p>

## Features

- **Tracker**: sections, numbered steps, counters. A step finishes by itself when the game says so: a quest accepted or
  handed in, a kill, an item, a vendor buy, an emote, a place reached, a recipe learned, a skill level... Hover a quest,
  NPC or item name for its tooltip.
- **Arrow**: lies flat in the world and turns with you. Green when you head the right way, yellow, orange, red the more
  you turn away. Under it: how far, how long at your speed, and what to do there.
- **Your place is kept** in every guide you started. A guide whose quests you have already done offers to skip ahead, and one
  whose quest you gave up offers to go back.
- **Guide list**: sorted by kind, with a page for each guide. Drag its corner to change its size. A button on the minimap opens it.
- **Target button** on steps about an NPC or a mob: targets and marks it.
- **Automatic quests** (off by default): takes and hands in the quests of the current step when you talk to their NPC.
- **Markers**: a small card over the nameplate of the NPC or mob the step is about ("Turn in A Threat Within",
  "Kill 3/10").
- **Professions**: one guide for each of the twelve professions, for your side, from your current skill on, with the cheapest
  recipes at your own auction house (scan it with `/og scan` while the auction house is open).
- **Guide builder**: write a guide in the game. Type `!` to name a quest, item, NPC, mob, object, zone or spell and the
  step fills itself in, or press **Record** and play.
- **Share codes**: Export gives a code that starts with `!OG1!`. Anyone with the addon can import it.
- **Light and dark** look. The tracker and the arrow can also look like the game's own quest tracker, and the tracker has a compact size.

## Use a guide from the website

1. Copy the code of a guide on [wowopenguide.com](https://wowopenguide.com).
2. In the game type `/og import`, paste it and press Import.
3. Open `/og`, pick the guide and press Start.

## Commands

| Command | What it does |
|---|---|
| `/og` | The guide list |
| `/og import` | Import a share code |
| `/og build` | The guide builder (`/og build help` lists its commands) |
| `/og stop` | Stop the guide |
| `/og report` | Report the step on the screen as wrong (also in the right-click menu of a step) |
| `/og arrow`, `/og arrow reset` | Hide or show the arrow, put it back in its place |
| `/og auto` | Take and hand in the quests of the current step for you, on or off. Hold Shift to do it yourself |
| `/og minimap` | The button on the minimap on or off |
| `/og pin` | The map pin on or off |
| `/og highlight`, `/og highlight plates` | The markers on or off, the nameplates they need |
| `/og scan` | Read the auction house prices (with the auction house open, then `/reload`) |
| `/og light`, `/og dark` | The look |
| `/og wow` | The tracker and the arrow like the game's own, on or off |
| `/og compact` | A small tracker, on or off |

Keys for the next and the previous step, the guide list and the arrow: Options > Keybindings > Open Guide.

## Install

From CurseForge, or by hand: put both folders of the zip, `OpenGuide` and `OpenGuide_BuilderData`, into
`_forever_/Interface/AddOns`. `OpenGuide_BuilderData` holds the names the builder suggests; it loads only when you
open the builder.

## Good to know

- Profession guides are calculated from the game's data. How many crafts a skill level takes is an estimate.
- A guide is data, never code: an imported guide can only show text and use a short list of harmless commands.
- The markers need nameplates. The addon does not change that setting by itself.

## For developers

- The guide format and the share code: [docs/format.md](docs/format.md), with a decoder and encoder in Python,
  `tools/og_code.py`.
- Tests: `tools/test.sh` (needs luajit and Python 3)
- Release: set `## Version` in `OpenGuide/OpenGuide.toc`, add the section to `CHANGELOG.md`, tag `v<version>`. The workflow
  builds the zip, makes the GitHub release and uploads it to CurseForge.

## Licence and credits

MIT, see [LICENSE](LICENSE). The libraries, fonts and icons of others keep their own licences:
[LICENSE-THIRD-PARTY.md](LICENSE-THIRD-PARTY.md). World of Warcraft and its names are trademarks of Blizzard
Entertainment. This addon is not affiliated with or endorsed by Blizzard.
