# Open Guide: the guide format and the share code

For anything that reads or writes guides outside the game (a website, a tool). Source of truth: `OpenGuide/Guide.lua`
(format + validator), `OpenGuide/Share.lua` (the code). A runnable reference for the code is `tools/og_code.py`
(Python 3, standard library only; `python3 tests/code_test.py` checks it against the addon both ways).

The format is **version 1** (`v = 1`, code prefix `!OG1!`). It does not change for existing guides: new optional fields may be
added, and a guide that uses a field an older addon does not know is refused by that older addon (it refuses unknown fields),
never misread.

## 1. A guide

A guide is plain data: numbers, strings, lists and maps. Never code. Written here as JSON; in Lua it is the same shape
(`{ v = 1, id = "..", steps = { .. } }`).

```json
{
  "v": 1,
  "id": "hello-guide",
  "title": "Hello",
  "steps": [
    { "text": "Talk to {n:Farmer Saldean}",
      "npc": { "id": 233, "name": "Farmer Saldean" },
      "at": { "map": 1436, "x": 55.9, "y": 31.1 },
      "done": { "type": "talk", "npc": 233 } },
    { "text": "Wave", "done": { "type": "emote", "emote": "WAVE" } }
  ]
}
```

| field | type | rules |
|---|---|---|
| `v` | number | required, `1` |
| `id` | string | required, 1-60 characters of `A-Z a-z 0-9 - _`. The guide's identity: importing a guide whose id is already saved **replaces** it (a new version). The builder makes it once, at the first save: the title as a slug + `-` + 4 random characters (`westfall-chicken-pet-k3x9`), and keeps it when the title changes. Editing a guide somebody else made starts a copy with a new id. |
| `title` | string | required, 1-80 bytes |
| `steps` | list | required, 1-500 steps (below) |
| `author` | string | optional, up to 60 bytes |
| `desc` | string | optional, up to 600 bytes |
| `faction` | string | optional: `"Alliance"`, `"Horde"` or `"both"` (absent = both) |
| `minLevel` | number | optional |
| `tags` | list of strings | optional, up to 8, each up to 30 bytes |
| `icon` | number | optional, a client icon file id for the guide list |
| `video` | string | optional (addon 1.2), one link to a video, see 1.1. In a share code it is **not** in the guide but in the extras after it, see 5.3. |
| `game` | string | optional (addon 1.2): the version of World of Warcraft the guide is for: `forever`, `retail`, `era`, `tbc`, `mop`. Absent = `forever`; only WoW Forever is supported so far. The addon refuses a guide for another version than the one it runs in. **Leave it out for WoW Forever**: older addons do not know the field. |

Any other field makes the guide invalid. String lengths are counted in **bytes of UTF-8** (Lua's `#`). Numbers must be finite
and between -1e9 and 1e9.

### 1.1 `video`

Exactly one of these spellings, nothing before or after it:

| link | the id |
|---|---|
| `https://www.youtube.com/watch?v=<id>` | 11 characters of `A-Z a-z 0-9 - _` |
| `https://www.youtube.com/shorts/<id>` | the same |
| `https://www.facebook.com/reel/<id>` | 8-20 digits |
| `https://www.facebook.com/share/r/<id>/` | 6-20 characters of `A-Z a-z 0-9 - _` |
| `https://fb.watch/<id>/` | 4-20 characters of `A-Z a-z 0-9 - _` |

The builder makes them from what people paste (`youtu.be`, `m.youtube.com`, links with more parameters).

## 2. A step

| field | type | rules |
|---|---|---|
| `text` | string | required, 1-400 bytes, no `|`. Markup below. |
| `part` | string | optional (addon 1.1), 1-60 bytes, no `|`. Starts a new part with this name, see 2.1 |
| `section` | string | optional, 1-60 bytes, no `|`. Starts a new section with this name; it runs until the next step that has one, or until the next part. Steps before the first named step form a section named after the guide (in a part: after the part). |
| `note` | string | optional, up to 400 bytes, no `|`: a small grey line under the step; the `{q:}` `{n:}` `{d:}` `{i:}` markup of `text` works in it (colour only, no tooltip) |
| `at` | map | optional spot: `map` (UiMap id), `x`, `y` (0-100, map percent), `r` (optional radius in map percent, default 1.2). The arrow points there. |
| `npc`, `mob`, `object`, `item` | map | optional targets the step is about: `id` (number), `name` (up to 80 bytes), `act` (1-60 bytes, no `|`: the line over the unit's nameplate, markup allowed), `count` (number). Only these keys. |
| `icon` | string | optional, one of `emote target buy loot item use equip open buff note talk go read craft wait fight skill`. Absent: picked from what finishes the step. |
| `macro` | string | optional button: 1-4 lines, up to 200 bytes; each line is `/command words` with a command of the list below and only letters, digits, space and `' - , .` after it |
| `btn` | string | optional label of that button, 1-14 bytes, no `|` |
| `done` | map | what finishes the step (one objective), see 3 |
| `goals` | list | or 1-8 objectives (never together with `done`), see 4 |

A step with neither `done` nor `goals` waits for the player's Next button, like `{ "type": "manual" }`.

**Text markup** (in `text`, `act`): `{q:Quest name}` gold, `{n:NPC or place}` green, `{i:Item}` blue, `{d:detail}` grey.
Plain text = the same string with `{x:` and `}` removed. No nesting.

**Macro commands**: `target targetexact cheer chicken wave hello bow salute thank point dance cry laugh kneel sit stand`.
Nothing else, no conditionals, no `;`. Example: `"/targetexact Chicken\n/chicken"`.

### 2.1 Parts

A guide can hold several small guides, for example "Top 15 pets" with one part for each pet. A step with `part` starts one; it runs
until the next step that has a `part`. The player does the parts in any order. Each part has its own step numbers (from 1), its own
sections and its own progress, which the addon keeps under the part's name.

- If any step has a `part`, the first step must have one too.
- Two parts of a guide cannot have the same name.
- The limit of 500 steps is for the whole guide.
- Addon 1.0.0 does not know the field and refuses such a guide. Guides without parts are the same as before.

## 3. `done`: what finishes a step

`{ "type": <type>, <fields> }`. All fields are numbers, except `state` and `emote`. **Bold** fields are required. A field that is not
listed for the type makes the guide invalid.

| type | fields | finished when |
|---|---|---|
| `manual` | | the player taps Next |
| `arrive` | (needs the step's `at`) | the player stands on the spot |
| `quest` | **`id`**, **`state`**: `"accept"` / `"complete"` / `"turnin"` | the quest is taken / ready to hand in / handed in |
| `objective` | **`quest`**, `index` (1 = first; absent = all), `npc` (the mob to mark for it) | that objective of the quest is full |
| `kill` | **`npc`**, `count` (default 1) | that many seen dead or looted |
| `talk` | **`npc`** | a window of that NPC opens |
| `item` | **`id`**, `count` (default 1) | that many are in the bags |
| `loot` | **`id`**, `count` | that many came into the bags (not from a vendor) since the step became current |
| `buy` | **`id`**, `count` | that many bought from a vendor |
| `use` | **`item`** | the item was used |
| `equip` | **`item`** | the item is worn |
| `emote` | **`emote`** (the client's token: letters, digits, `_`, up to 24: `"CHEER"`), `npc` | the player's emote went out (at that NPC) |
| `target` | **`npc`** | that NPC is targeted |
| `friendly` | **`npc`** | the targeted NPC is friendly |
| `interact` | **`object`** (game object id) | a window or loot list of that world object opens |
| `area` | `map` (UiMap id) and / or `zone` (AreaTable id); at least one | the player is there |
| `flight` | `node` (taxi node id) | on a flight (to that node) |
| `home` | `zone` (AreaTable id) | the hearthstone was set (there) |
| `level` | **`level`** | character level reached |
| `skill` | **`line`** (skill line id), **`level`** | profession skill reached |
| `train` | **`line`**, **`cap`** | the profession's skill cap reached `cap` |
| `learn` | **`spell`** | the spell / recipe is known |
| `cast` | **`spell`**, `count` | the spell was cast that many times |
| `aura` | **`spell`** | the buff / debuff is on the player |

## 4. `goals`: several objectives in one step

`"goals": [ { "type": "kill", "npc": 6, "count": 10, "name": "Kobold Vermin" }, { "type": "item", "id": 750, "count": 8 } ]`

Each goal is shaped like `done`, plus two optional strings: `name` (1-80 bytes, no `|`: its line on the step card) and `act`
(1-60 bytes, no `|`: its line over the nameplate). The step is finished when all goals are. `manual` and `arrive` cannot be
goals. `name` / `act` are not allowed on a single `done` (use a one-entry `goals` list for that).

## 5. The share code

```
code = "!OG1!" + print6( deflate( serialize( guide ) ) )
```

Decoding: strip all whitespace, check the prefix (`!OG<n>!` with another number = made by a newer addon; `!GPF1!`, from the addon's old name Guide Path Forever, reads like `!OG1!`), undo the three
layers, then **validate the result with the rules above** before using it. The addon refuses a code longer than 90,000
characters or more than 400,000 bytes once inflated.

Codes are **not canonical**: the same guide can give different codes (key order, back-references, compression). Compare
decoded guides, never code strings.

### 5.1 print6 (LibDeflate `EncodeForPrint`)

Not base64. The alphabet is

```
abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789()
```

(index 0 = `a` ... 63 = `)`). The bytes are read as one stream of bits, **least significant bit first**; every 6 bits make one
character. Three bytes `b1 b2 b3` give four characters from the number `b1 + b2*256 + b3*65536`: `n % 64`, `(n / 64) % 64`,
`(n / 4096) % 64`, `n / 262144`. A last group of 1 or 2 bytes gives 2 or 3 characters; there is no padding character.

### 5.2 deflate

Raw DEFLATE (RFC 1951): no zlib or gzip header, no checksum. Any inflater reads it (`zlib.decompress(data, -15)` in Python,
`pako.inflateRaw` / `DecompressionStream("deflate-raw")` in JavaScript); any raw deflater's output is accepted by the addon.

### 5.3 serialize (LibSerialize)

One byte `01` (the serializer's version; accept 1 and 2), then one object: the guide. After it there can be a second object, a map
of **extras** (addon 1.2): so far only `video`, which a reader puts into the guide. Addons before 1.2 pass over it, so a guide with a
video still imports there. A reader leaves out an extra it does not know or that breaks the rules. The back-references below run on
from the guide into the extras. Each object starts with a type byte:

| type byte (bits) | meaning |
|---|---|
| `NNNNNNN1` | the number 0-127 (`byte >> 1`) |
| `CCCCTT10` | a small string / table. `TT`: 0 = string, 1 = map, 2 = list, 3 = mixed. `CCCC` = byte length / number of pairs / number of items. For mixed: `(CCCC & 3) + 1` list items, then `(CCCC >> 2) + 1` pairs. |
| `NNNNS100` + 1 byte | a number up to 4095: `((next << 8) | byte) >> 4`, negative when `S` is 1 |
| `TTTTT000` | type index `TTTTT` (0-31), below |

| index | meaning | payload |
|---|---|---|
| 0 | nil | |
| 1, 2 | 16-bit integer, positive / negative | 2 bytes, big-endian |
| 3, 4 | 24-bit integer, positive / negative | 3 bytes |
| 5, 6 | 32-bit integer, positive / negative | 4 bytes |
| 7, 8 | 56-bit integer, positive / negative | 7 bytes |
| 9 | float | 8 bytes, IEEE 754 double, big-endian |
| 10, 11 | float written as text, positive / negative | 1 byte length, then the digits (`"55.9"`) |
| 12, 13 | true, false | |
| 14, 15, 16 | string | length in 1 / 2 / 3 bytes (big-endian), then the bytes |
| 17, 18, 19 | map | number of pairs in 1 / 2 / 3 bytes, then key, value, key, value ... |
| 20, 21, 22 | list | number of items in 1 / 2 / 3 bytes, then the items (keys 1..n) |
| 23, 24, 25 | mixed table | list count and pair count (1 / 2 / 3 bytes each), the items, then the pairs |
| 26, 27, 28 | a string seen before | its number in 1 / 2 / 3 bytes |
| 29, 30, 31 | a table seen before | its number in 1 / 2 / 3 bytes |

**Back-references.** While reading, keep two lists: every string **longer than 2 bytes**, in the order read (added after its bytes
are read), and every table (map, list, mixed), in the order it starts (added before its content is read). Index 26-28 / 29-31
name an entry of those lists, counting from 1. A decoder must support them: the addon's codes use them for repeated keys such as
`"text"`, `"done"`, `"type"`. An encoder does not have to write them.

Lua has one number type: `4.0` and `4` are the same value, and a list is a table with keys 1..n. A guide never contains nil
or mixed tables, but a code **can** contain references to tables: a guide file that uses one table for several steps (the spot of
the built-in chicken guide) is written that way. A decoder for untrusted codes has to refuse a reference to a table that is still
being read (a loop) and limit the total size once references are expanded (wowopenguide.com does both).

### 5.4 Worked example

The guide of section 1 gives (one possible code):

```
!OG1!Jr3cQKmljNudYJuZjN8fQmMvkZu2ugGyRB6LMzkPguXLKAbfRLBgLxbjRgq5McFoLxI5M6JClXIYn1Iui4eZjLutmpNsj)8svnNkPYcs1PssmNSVaRavxjPwrjfivia5Qqj5Rq15zfQ6PwLsSeZmk3el4irkufbWIPMQNLcvzaSySH6zOAxGBNcpXYs9cCO2f4mOuZn)ss9c87u4ogMRac
```

After print6 and inflate, the serialized bytes are (hex; this dump is the stable-order variant of the same guide):

```
01 46 22 69 64 b2 68 65 6c 6c 6f 2d 67 75 69 64 65 52 73 74 65 70 73 2a 46 22 61 74 36 32 6d 61 
70 c4 59 12 78 50 04 35 35 2e 39 12 79 50 04 33 31 2e 31 42 64 6f 6e 65 26 32 6e 70 63 94 0e 42 
74 79 70 65 42 74 61 6c 6b d0 05 26 22 69 64 94 0e 42 6e 61 6d 65 e2 46 61 72 6d 65 72 20 53 61 
6c 64 65 61 6e 42 74 65 78 74 70 1a 54 61 6c 6b 20 74 6f 20 7b 6e 3a 46 61 72 6d 65 72 20 53 61 
6c 64 65 61 6e 7d 26 d0 04 26 52 65 6d 6f 74 65 42 57 41 56 45 d0 06 d0 0c d0 0a 42 57 61 76 65 
52 74 69 74 6c 65 52 48 65 6c 6c 6f 12 76 03 
```

Read it: `01` version. `46` = `0100 01 10`: a map with 4 pairs. `22 69 64` = string of 2 bytes `"id"`; `b2` + 11 bytes =
`"hello-guide"`. `52` `"steps"`, then `2a` = `0010 10 10`: a list of 2 items. `46` a map with 4 pairs: `22` `"at"` → `36` a map
with 3 pairs: `32` `"map"` → `c4 59` = `(0x59 << 8 | 0xc4) >> 4` = 1436; `12` `"x"` → `50 04 "55.9"` (index 10: a float as
text); `12` `"y"` → `"31.1"`. `42` `"done"` → `26` a map with 2 pairs: `32` `"npc"` → `94 0e` = 233; `42` `"type"` → `42` `"talk"`.
Then `d0 05`: index 26, a string seen before, number 5 = `"npc"`. The strings remembered so far, in order: 1 `hello-guide`,
2 `steps`, 3 `map`, 4 `done`, 5 `npc`, 6 `type`, 7 `talk` (`id`, `at`, `x`, `y` are too short to be remembered, and `55.9` /
`31.1` are numbers written as text, not strings). And so on, to the last pair `12 76 03`: `"v"` → 1.

**The builder's tags are not part of the format.** In the in-game builder a step's text is typed as `Buy 240 !item: Turtle Scale`;
what is saved and shared is `"Buy 240 {i:Turtle Scale}"` with `done = { type = "buy", id = 8167, count = 240 }` and
`item = { id = 8167, name = "Turtle Scale" }`. A website builder can offer the same kind of input, as long as it writes this format.

## 6. Where the game keeps guides

Saved variables `OpenGuideDB`: `guides[id]` = the saved guides (imported and the player's own, in this same format),
`mine[id] = true` for the ones made in the builder, `builder.draft` = the builder's working copy (not this format: see
`Draft.lua`; `Draft.Compile` turns it into a guide).
