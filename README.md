# Essentials Forever — a WoW Forever addon suite

Licence: GNU GPL v3.0 or later (`addons/Essential/LICENSE.txt`); third-party notices in `addons/Essential/THIRD_PARTY_LICENSES.txt`. `modules/` is for third-party addons you install yourself next to Essential (deploy copies them); they are not part of this repo.

In game you get two suites: **EllesmereUI** (the UI) and **Essential** (everything else). Essential is a fork of OneForAll 6.17 (GPL-3, by Smoergi) with its own code in `addons/Essential/Ess/`. The bundled addons appear under the same "Essential" group in the AddOns list.

## Layout

| Path | What |
|---|---|
| `addons/Essential/` | The fork. Upstream OneForAll files + `Ess/` (ours) + one hook line each in `UI/Dungeons.lua`, `UI/QoL.lua` (`FLT.Ess.QoLRows`) and `SkillUp.lua` (`atr()`) + 3 SavedVariables in `Essential.toc` |
| `addons/Essential/Ess/` | Our core code: header character pick (`ViewAs`), detail pane, Modules page (`ModuleManager.lua`), `/ess` |
| `addons/Essential/Ess/Layers.lua`, `LayersUI.lua` | Swap layer with guild members who have Essential (hidden guild messages, prefix `EssLayer`): dialog from the info bar, the Guild page, a key or `/ess layer`. Own code; the LayerSwap addon is only started through its slash commands |
| `addons/Essential_<Name>/` | Modules, each its own addon that depends on Essential and can be turned off (Settings > Modules): Quests, Auction, Gathering ("Farming" in game), Mobs, Bank, Inspect, Guild, Sparkles, Tooltips, Fishing, Books. Their files keep the paths they had inside Essential. They reach the core through the global `Essential` (`local _, FLT = ..., Essential`). Split by `tools/modules/split.py` (2026-12-20); their saved variables stay declared in `Essential.toc` |
| `addons/Essential_Quests/Ess/Data/QuestDB.lua` | Generated from QuestieDB Forever (6150 quests). Do not edit |
| `addons/Essential_Tooltips/` | The pretty tooltips: panels of PrettyTooltip (MIT, FallenShard) copied by `tools/port_prettytooltip.py <release folder>`; do not edit them. Ours: `Ess/PrettyTips.lua` (the switch, opacity, padding and border shadow, Quality of Life > Tooltips) |
| `addons/Essential_DropData/` | Which mobs drop an item (10,000 items). Load on demand: read at the first search of the Items page. Generated, do not edit |
| `addons/Essential_Lang_<code>/` | One language each (deDE, frFR, esES, ptBR): `<code>.lua` = our texts, `Names_<code>.lua` = names from the game's data (generated). Load on demand (`Locales/Locale.lua`): an English login reads none |
| `addons/Essential_Data_Items/`, `addons/Essential_Data_Pets/` | Lists that only a page needs (reputation and set rewards, reagent sources, gear names; hunter pets). Load on demand: the first read of `FLT.<NAME>` loads them, the names are in `addons/Essential/DataAddons.lua` |
| `addons/Essential_Data_Bosses/` | Boss tactics (raids and dungeons), a few short lines per role. Hand-written on 2026-12-24 in our own words, sources in the head of each file. Load on demand (first boss page) |
| `tools/dropdb/gen.py` | QuestieDB + CMaNGOS classic-db to `DropData.lua` generator |
| `tools/questdb/extras.py` | QuestieDB + CMaNGOS to `DungeonRep.lua` (dungeon reputation, "Worth it?" view) and `RareSpawns.lua` (rares on the world map) |
| `modules/<Addon>/` | Pristine copies of bundled addons. `deploy.py` adds `## Group: Essential` to their TOCs |
| `tools/deploy.py` | Installs everything into the game folder (see below). `--live`: only Essential and its modules, allowed while WoW runs (then `/reload`); it says when a new file or addon needs a restart |
| `tools/update_upstream.py` | Merges a new OneForAll release into the fork (no longer used: since the module split, 2026-12-20, upstream is not merged) |
| `tools/fork/rename.py` | Mechanical OneForAll to Essential rename (runs on the `upstream` branch) |
| `tools/questdb/` | QuestieDB to `QuestDB.lua` generator (runs QuestieDB's own Lua offline); `repack.py` writes the file again in `gen.py`'s format without a dump |
| `tests/` | Lua 5.1 (lupa) + Python tests |

Branches: `upstream` = OneForAll releases plus the rename only. `main` = upstream + our code.

## In game

- Main window: new **Quests** tab. Search by name or ID. Filter by status (for me, available, in log, done, not done) and by type (dungeon, raid, key, raid attunement, tier set reward, special reward, class, profession, missable, event, repeatable).
- **Look** (Settings > Appearance, `/ess look ember|grove|onyx|classic`): Ember (the default; close to EllesmereUI, menu left; takes its font and accent colour while it runs), Grove (forest green, very round, the menu a card), Onyx (black and crimson, cut corners, the menu a rail of icons) or Classic (the game's own stone, metal frame and red buttons, drawn with the client's pictures). Ember, Grove and Onyx let you choose the menu's side, left or right (`OneForAllDB.window.side[look]`). Every look has five palettes and six colours of its own to change (`OneForAllDB.window.colors[look]`); a sample shows them at once, the windows take them over with a reload. Transparency and the windows' shadow count for every look and change at once. `UI/Looks.lua`, `UI/Appearance.lua`; the corners, the shadow, the treeline and the palette come from `tools/art/look_round.py`. New UI code writes its colours in the old golds and greys through `FLT.SkinC` / `FLT.TextC` and makes its texts with `FLT.NewFS`; the look turns them into its own.
- Quest detail shows:
  - objective text, plus your live progress when the quest is in your log
  - items needed, with who drops them and a Map button for each
  - quest giver and turn-in NPC, each with a Map button
  - the whole chain (click a step to open it), required quests, and what the quest leads to
  - which dungeon, raid or key the quest belongs to; a link opens it in Dungeons & Raids
- **Quest items in bags**: every quest item you carry, marked as needed, for a later quest, or leftover (safe to sell). Always for the character you play, also with another one picked in the header.
- **Reputation** (Character): every faction with your standing, its vendor and the rewards of each rank, in the groups of the game's own reputation window, with a search. It was a page of the Armory.
- Item tooltips name the quests that use the item and that quest's status. Alt+click an item link to open it in the Quests tab.
- Dungeons & Raids > a quest: the **Quest details** button opens the same quest in the Quests tab.
- **Auction** tab (replaces Auctionator): cheapest price per item from every full scan and every Browse search, 14 day history, search in the open auction house, shopping lists sent by Skill-Up / Favor Calculator. Tooltip line "Auction". Full scan: Essential's tab in the auction house, the tab's button or `/ess scan` (Blizzard: once per 15 min). Skill-Up, Favor Calculator and disenchant values read these prices (`FLT.Ess.AuctionAPI`). Not rebuilt: Auctionator's selling/undercut and cancel pages (use Blizzard's Sell page).
- **Statistics** (Character): the numbers of the character window in tabs (General, Melee, Ranged, Spells, Defense), Skills, and Lifetime (the game's own statistics and honorable kills). Kept per character, so the header's pick shows an alt as of its last login; Lifetime only for the played one. Numbers the game hides in combat keep their last value (`Ess/CharStats.lua`).
- **Rank gear for** (Armory > Gear Planner > Suggested, the button left of the slot name): Raids & dungeons (the spec's weights), PvP (the spec's PvP stat order from WoW Forever guides, `Data/GearActivity.lua`, made into weights by `GV.ActivityWeights`) or World farming (more stamina, armor, regeneration). Per character; tooltips and bag arrows follow it. A slot's Suggested comes in categories (Raid, Dungeon, PvP, Auction, ...), the 5 best upgrades of each.
- **Gear Planner numbers** (Armory, `UI/GearStats.lua`): under the character its attributes, crit, hit, haste, power ... (chosen by spec) from the character window. Pointing at an item of the lists shows the change, a click tries it on (several at once), another click, a right-click on the slot or Reset takes it off. Changes count item stats and set bonuses with the game's own rates (`CharStats.Rates`), without enchants and without talents that raise a stat by a percentage.
- **Collections** (module Collections, folder `Essential_Books`; was the Library Books tab): Library Books; Writs = the 150 Craftsman's Writs that can be delivered once (`Data/Writs.lua`, made by `tools/questdb/writs.py`), by profession, with who takes them and a Map button; Pets and Mounts from the game's own journals (read only, their filters are never changed). Pets the journal leaves out, where all of them come from and their last auction price: `Data/Pets.lua` (made by `tools/questdb/pets.py` from the client's tables and QuestieDB) and the Auction module.
- **Guild professions** (`Essential/UI/ProfessionGuild.lua`, shown on Professions and Guild): who has a profession comes from the game's guild list; recipes from members who share them with the addon, and from asking the game recipe by recipe who knows it while such a page is open. Not confirmed yet that Forever's servers answer: `OneForAllDB.guildRecipeScan` counts questions and answers, `guildRecipeCheck` keeps why nothing was asked.
- **Calendar** (Character): a month with events and the weekly reset, and next to it this week's checklist: Pix Xizzix's weekly quest, raid bosses killed, Undermine Reals today, cooldowns. "My characters" shows the same for all. Events come from the game's calendar; months without any holiday there use `Data/Events.lua` (dates from players' sites, up to December 2027). Saved in `OneForAllDB.chars[key].week` (`Ess/Week.lua`).
- **Battleground timers** (Settings > Modules > Dungeon tracker): bases being taken, flags, gates, spirit healer, score and when it ends; outside, the queue. `Ess/BattleTimers.lua`: capture times are counted from the picture change on the map; the Warsong flag's return is measured in game (`flagWait`).
- Dungeons & Raids > a boss: **Loot | Tactics** (raids also Abilities).
- **Buttons under the world map** (QoL > World Map): herbs, ore, fishing, rares, quests and landmarks on / off; right click = only this, again = as before; the arrow picks single nodes of the map. Only the world map, not the minimap. On the full screen map they lie on its lower edge.
- **PvP** tab (module PvP, own code, `/ess pvp [name]`): who killed you and whom you killed in the open world, each fight with date, place and both levels. A warning (line + sound) when you point at, target or focus one of them, also in battlegrounds; red "ganking" from the 4th kill within 10 minutes. Killer card: killed in the open world, a window shows who it was (model, level, race, class, guild, honor rank, health left, killing blow, damage, helpers, your score); it closes when you are alive again. Battleground line-up: a small window with the enemies from your book and the teammates from your Roster. Battlegrounds, arenas and duels are never written down. The bundled Revenge Book (DeathNote) is gone (2026-12-25), its data was taken over. Shares fights with guild members and friends (friend list, Battle.net) who use the Revenge Book or Essential, never where you are (Settings in the tab). "Friends and guild" lists what they share: who killed them, whom they killed (all kills only from Essential; the Revenge Book tells those of a mate's killer).
- **Pretty tooltips** (Quality of Life > Tooltips): items, spells, players, creatures and quests as coloured panels; lines of other addons stay at the bottom, Alt shows the game's own tooltip.
- **Loot sparkles** (Quality of Life > Loot & Vendors): sparkle on quest items, glints on herbs, ore, corpses with loot, skinnable corpses, footlockers, quest objects. One master switch, one per category. Ported from Forever Loot Sparkles + Herbs & Ores (GPL-3) by `tools/port_sparkles.py`; your old settings were imported.
- **Talents** (Character, one page since 2026-12-25): opens with the talents of the character picked on top, read only. "Plan with these talents" or a class in the list starts planning: two presets per class, import and export.
- **Inspect** (module Inspect, like Examiner, own code): when you inspect a player, a panel next to the game's inspect window shows Gear (item level, enchants, missing enchants marked), Stats (items + enchants + set bonuses, next to yours) and Talents (points per tree, every talent's rank, Open in Talents / Copy build). Everyone you inspect is kept (`EssInspectDB`, last 300) for the **Inspect** tab (More, `/ess inspect [name]`; no name inspects your target). Talents are read from the game's inspect config (`FLT.TalentBuildOf`, TalentPlanner.lua). The **Inspect** tab shows a player as the Guild tab does: Armory (character, gear, stats) and Talents (the three trees); both use the same component (`Essential/Ess/Sheet.lua`, `Essential_Inspect/Doll.lua`). Guild members near you (group, nameplates, target, mouseover) are always inspected quietly.
- Lists that fold (Quests by chain / zone, Mobs by zone) share `FLT.Ess.FoldList` (`Essential/Ess/Pane.lua`).
- **Gathering sounds** (Quality of Life > Gathering nodes): a sound (and a line on screen) when a herb, ore or fishing pool is near, per kind. Found = the game picks the node as interact target (really there, ~15 yards); known spot = a spot you know enters the minimap's tracking ring (farther, may not have spawned). Not in combat, once per node for 5 minutes (`Ess/GatherAlert.lua`).
- **Shared gathering spots** (Quality of Life > Loot & Vendors > Gathering nodes, off by default; `/ess gather share [on|off|clear]`): herbs and ore you pick are told to guild and group members who also have it on, and entering a zone or opening its map asks them for the spots they know there. Only your own spots go out (map, place, kind, name); theirs are kept apart in `EssGatherDB.shared` and count in no statistic (`Ess/GatherShare.lua`).
- **Items** tab (module Mobs, `/ess drops <item>`): search an item by name, ID or shift-click and see how to get it: crafted (with the recipe), quest, reputation, vendor, gathered, and which mobs drop it: chance, level, zone, Map button, and your own kills next to it. Chances are Classic's (CMaNGOS); dungeon bosses show the same chance as Dungeons & Raids (measured in Forever where known); "?" = Forever drop without a known chance. Mobs friendly to you are left out.
- **Bank** tab (module Bank): the bags and bank of every character of yours, from anywhere. Characters on the left (or all of them added up), Bank / Bags / Both, search by item name or ID; the tooltip says who has how many. Follows the character picked in the header until you pick another one here. Worth at auction prices when Auction, Auctionator or TSM is on. A character's bank is known once it was opened on him.
- **Modules** (Settings, the gear button > Modules, `/ess modules`): turn each module on or off. Off = the game does not load it. Each card says what it needs, what needs it and what it adds to others; turning one off offers to turn off what needs it, turning one on also turns on what it needs. For all characters, after a reload (the page shows a Reload button).
- `/ess quest <name or ID>`, `/ess bags`, `/ess auction`, `/ess bank [name]`, `/ess scan`, `/ess modules`, `/ess options`. Also `/ess mobs [name]`, `/ess drops <item>`, `/ess farm` (`/ess farm stop` ends the session), `/ess guild [name]`, `/ess inspect [name]`, `/ess ring [yards]`, `/ess buttons`, `/ess errors`. A command or tab of a module that is off says so. Any other `/ess …` goes to the old `/ofa` commands.

## Commands

```
python -m unittest discover tests          # all tests (needs: pip install lupa)
python tools/bench.py                      # offline cost: memory per addon / file / SavedVariables, login, hot functions
python tools/bench.py --check              # fails when over tools/bench_budget.json or a case's budget_ms
python -I tools/deploy.py --dry-run        # show what deploy would do
python -I tools/deploy.py                  # install (close WoW first)
python -I tools/update_upstream.py <OneForAll.zip or folder>
```

### What deploy does
1. Moves OneForAll, GatherMate2Storage_* (and the earlier removed ones, if present) to `Interface/AddOns_retired/<timestamp>/`. To undo, move them back.
2. Installs `Essential`, every `addons/Essential_<Name>` module and each bundled addon in `modules/` (those TOCs get `## Group: Essential` and a title prefix).
3. Copies `SavedVariables/OneForAll.lua` to `Essential.lua` once, so your OneForAll settings carry over.
   Appends `ForeverLootSparkles_Coloring.lua` to `Essential.lua` once as `EssSparklesDB` (loot sparkle settings).
4. `AddOns.txt`: `EllesmereUIQoL: enabled` (QoL lives in Essential), `Essential: enabled`. Modules (and LayerSwap) are turned on only when `AddOns.txt` does not name them yet: what you turned off in Settings > Modules stays off.

### CurseForge
- Uninstall **OneForAll** in CurseForge, or it comes back.
- **LFG Forever** is its own addon again (2026-12-22): install it from CurseForge. Deploy hands its saved data back (`LFGForever.lua`).
- Essential also disables the original OneForAll and warns you if it finds it loaded.
- Also uninstall in CurseForge (Essential replaced or dropped them): Auctionator, Decursive, Forever Loot Sparkles (+ Herbs & Ores), Item Tooltip Profession Icons. Deploy retires them again if they come back.
- Do **not** uninstall LayerSwap in CurseForge: that deletes the deployed folder.
- Uninstall **DeathNote** (Revenge Book) in CurseForge if it is listed there: deploy retires its folder, its saved data stays in `SavedVariables/DeathNote.lua`.
- **GatherMate2** and **ForeverFishing** are replaced by Essential's gathering pins and fishing. Their data was imported (2026-12-17), so deploy retires both folders.
- Where Essential and EllesmereUI do the same (repair, junk, durability, quests, NPC talk, map icons, copy chat), EllesmereUI is the main one: Ess/EUI.lua switches ours off once. The minimap button bar is ours.
- If CurseForge updates a module, it overwrites our TOC patch. The addon keeps working; it only drops out of the Essential group until the next deploy.

### Performance
- **In the game**: every login and `/reload` is measured by itself (`addons/Essential/LoadTimes.lua`). `/ess load` shows the last one; a `/reload` is measured in full, with the other addons. `python tools/login_times.py` compares the installed builds and says what got slower.
- **While playing**: `/ess perf on`, later `/ess perf`: which part of Essential takes time.
- **Offline**: `python tools/bench.py --compare` counts source size, memory and Lua instructions (the same on every run) against `tools/bench_baseline.json`; `tests/test_bench.py` does this in every test run. A rise on purpose: `python tools/bench.py --save "why"`.

### Updating
- **A module**: replace `modules/<Name>` with the new version, then run the tests and deploy.
- **Drop data**: `python tools/dropdb/gen.py <QuestieDB dir> <ClassicDB_*.sql.gz> addons/Essential_DropData/DropData.lua "<versions>"` (needs `pip install cbor2`).
- **Dungeon reputation, rare creatures**: `python tools/questdb/extras.py <QuestieDB dir> <ClassicDB_*.sql.gz> "<versions>"`.
- **Quest data** (new QuestieDB): `python tools/questdb/dump.py <QuestieDB dir> qdb.json`, then `python tools/questdb/gen.py qdb.json addons/Essential_Quests/Ess/Data/QuestDB.lua <version>`.

