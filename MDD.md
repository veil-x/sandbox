# 2D Sandbox MMO: Master Design Document

Last updated: 2026-12-27 · Engine: Godot 4 (GDScript)

## Update rules
- Update this file with every major change: new system, rule change or balance change.
- Change the matching section and add a line to the changelog.
- The code is what runs. If this file and the code disagree, fix one of them.

## Vision
A 2D sandbox MMO with a loop inspired by Pixel Worlds, Growtopia, Gridmere and Sparkia, without copying them. No theme yet; the core loop comes first.

**Loop:** break blocks → collect gems and seeds → plant and splice → harvest → build and buy.

## Files
| File | Handles |
|---|---|
| `world.gd` | World generation, blocks, breaking, placing, drops, grid, door |
| `player.gd` | Movement, zoom, name tag, health and damage |
| `farming.gd` | Trees, growth, splicing, harvest |
| `save.gd` | Autoload `Save`: all saving and loading |
| `hud.gd` | Menu, shop, recipes, help, hotbar, inventory, gem counter, tree card, fishing screens |
| `main_menu.gd`, `main_menu.tscn` | Main screen: join a world, world lists, shop |
| `skills_window.gd` | Full-screen Skills window |
| `recipes_window.gd` | Full-screen Recipe Book |
| `titles.gd` | Name tags and staff titles |
| `ui_style.gd` | Colors and the shared Godot theme |
| `items.gd` | Rods, baits, fish, materials, sizes, boxes, wearables, stand-in art |
| `fishing.gd` | Casting, STRIKE!, minigame, catch |
| `reel.gd` | Reeling minigame |
| `touch_controls.gd` | On-screen buttons for touchscreens |
| `boxes.gd` | Placed tackle boxes and their timers |
| `skills.gd` | Levels, XP, skill points and skill trees |
| `sound.gd` | Autoload `Sound`: effects and music |
| `blocks.json` | Every block's numbers and the splice recipes |
| `block_db.gd` | Loads `blocks.json` |
| `balance.gd` | Break and harvest drop rolls |
| `drops.gd` | Items lying on the ground: stacks, falling, pickup |
| `effects.gd` | Punch wobble, particles, placing fly-in |
| `net.gd` | Autoload `Net`: connecting, sign-in, protocol version, other players |
| `online.gd`, `world_state.gd` | Online actions and the server's world rules |
| `player_data.gd` | Server-owned player data, shop, fishing rolls, movement check |
| `trade.gd` | Player trading |
| `chat.gd`, `social.gd`, `front.gd` | Chat; friends and moderation; login, active worlds, news |
| `weather.gd`, `wear.gd` | Sky and weather machines; visible equipment |
| `db.gd` | The server's database |
| `world_gen.gd` | New world generation, used by the game and the server |
| `staff.gd` | Staff ranks, STAFF panel and commands |
| `settings_panel.gd` | Settings window: Audio, Controls, Graphics |

## World
- 100 × 60 tiles, 32 px each. Surface at row 25.
- Bottom 2 rows are unbreakable bedrock. Lava generates from row 50 down.
- Natural blocks: Dirt, Dirt Background, Stone, Lava, Grass, Flower, Tree Trunk, Leaves. Grass is passable.
- One spawn door per world. It can't be broken and only the Door Mover moves it. The block under it can be broken.

## Breaking and drops
- All blocks take 3 hits. Damage heals after 4 s. Reach is 2 tiles.
- Gems and seed are rolled separately, using each block's values in `blocks.json` (full rules in `BALANCE.md`).

## Dropped items (coded)
- Hold a hotbar (slots 3–5) or inventory item, tap Drop, then choose the amount. Fist and Wrench can't be dropped.
- Items land on the tile in front of you (your own tile if facing a block) and fall until they reach a solid block.
- You don't pick up your own drop until you step away from it.
- Drops are 14 px wide (a tile is 32) and float up to 3 px, once every 2 s, after landing.
- Per tile: up to 999 of one item per stack, up to 20 stacks.
- Gems never pile up: if a tile already has a dropped gem (or Diamond Block), breaking a block there drops no more gems. Blocks and seeds still stack.
- A gem drop is drawn as up to 8 gems sized by value (1, 5, 10, 50), with no number.
- Drops from breaking and harvesting stay on that tile: no falling or spilling. Items you throw still fall.
- On a full tile, extra drops are lost.
- Dropping your last equipped item takes it off.

## Effects (coded)
- Every hit: the block shakes, zooms in 15% and back (0.18 s), and throws particles in its own color. Trees and tackle boxes react too.
- Breaking or harvesting: a bigger particle burst.
- Placing blocks, seeds, boxes and the door: a copy slides from the player to the spot (0.18 s), then a small dust puff. The block counts as placed (and is solid) immediately.
- Tuning numbers are at the top of `effects.gd`.

## Farming
- Planting needs an empty tile with a block under it.
- Grow time depends on rarity: 30 s (rarity 1) to about 5.3 days (rarity 115).
- Trees keep growing and float if the block under them is broken.
- Ripe tree: 1 punch. Gives the block's yield range and a 10% seed chance.
- Growing tree: 3 hits. A single planted seed always drops; a spliced tree drops its seed 50% of the time.
- Splicing: add a second seed to a growing, unspliced tree. 164 recipes, listed in the Recipes window.

## Blocks (temporary test set)
- 230 blocks. Numbers, names and recipes come from Sparkia's client data (v42) for testing only. Rename and retune them, and use our own art, before release.
- 225 are farmable. Not farmable: Bedrock, Door, Swamp Water, Abyss Water, Cloud Water.
- Kinds: solid, decor (walk through), platform (jump up through), background, liquid (swim).
- Spikes and Lava take 1 health.
- New worlds get every natural base block (a base block that a recipe needs), placed as flowers, small cave pockets or veins. Trees can have normal, apple or autumn leaves.
- Left out for now: locks, ores, vending and other machines (they need their own mechanics). Special effects such as bouncing, climbing ladders, doors and checkpoints are not coded.
- Plank became Wood Planks. Old saves convert automatically.

## Weather (coded)
- Every world has a default sky. Each weather machine holds one background (Sunset, Night; 3 Diamond Cubes each).
- Punch toggles it; only one is on at a time. Tap it with the Wrench to pick it up.

## Clothing and equipment
- Equipped items are drawn on the character (`wear.gd`); art goes in `sprites/wear/`.
- Slots (1 item each): Hair, Head Accessory, Mask, Body, Jacket, Pants/Shorts, Shoes, Hand, Necklace, Back, Pet.
- Equip from the inventory. A new item in the same slot replaces the old one, which returns to the inventory. Tap an equipped item to remove it.
- No MMORPG-style equipment screen: equipped items are only marked in the inventory.
- Fishing rods use the Hand slot.
- All wings (Back) give +1 jump (double jump), refreshed on landing.

## Fishing (coded)
**Flow:** equip any rod → select bait → tap water within 3 tiles → wait for a bite → full-screen reeling minigame → "CAUGHT!" → catch popup.

- **Standing still:** you can't move or jump from the cast until the catch popup closes.
- **Cancel while waiting:** punch (Space, or Fist selected and tap). Damage, respawning or the water disappearing also interrupts.
- **Bite:** after each bite time the game rolls the bite chance. A bite starts the minigame at once (no STRIKE step). 1 bait is used, win or lose.
- **Minigame (`reel.gd`):** 2.5 s "GET READY!", then 20 s. The hook follows the mouse; on touch, drag anywhere. Progress starts at 0, +17%/s x combo on the fish, -7%/s off it. 100% catches. Time up, a bottle, Give up or Esc loses.
- **Combo:** +0.1 every 1.5 s on the fish without leaving, up to x2.
- **Rods:** besides bite stats, catch radius grows by bite chance x 50 px.
- **Traits:** small fish and materials are Calm; bigger fish are Skittish (turns twice as often) or Slippery (dashes away).
- **Wild (50%):** fish 20% faster, jellyfish appear. A sting stuns 0.8 s and takes 12% progress.
- **Bottle rain (75%, 50% chance):** 1.8 s warning, 4 s of bottles. One hit loses the fish.
- **Pickups:** gems worth 10% of the catch, at least 2 (max 2 per fish, paid only on a catch), Slow Fish 5 s, Big Net 5 s.
- **Fish catch popup:** name, size, weight, gem value, play bonus, Sell or Keep. Kept fish go to the inventory and can't be sold later (for now).
- **Material catch:** 20% of bites give a material instead of a fish. It can't be sold, but comes with 10 gems x water value x bait value.

### Rods
Every rod works in every water. Better rods shorten bite time and raise bite chance.

| Rod | Bite time | Bite chance |
|---|---|---|
| Bamboo (starter) | x1.00 | +0% |
| Fiberglass | x0.92 | +5% |
| Carbon | x0.84 | +8% |
| Titanium | x0.76 | +12% |
| Mythril | x0.68 | +16% |
| Starforged | x0.60 | +20% |

Bite chance is capped at 95%.

### Fishing materials and rod crafting
| Material | Drop weight |
|---|---|
| Driftwood | 50 |
| Fish Scale | 30 |
| Rusty Gear | 15 |
| River Pearl | 5 |

Planned: rods are crafted in an Oven from a number of fish plus materials. Oven and recipes are not coded yet.

### Bait and tackle boxes
| | Basic Tackle Box (newbie) | Professional Tackle Box |
|---|---|---|
| Gives | 1 Worm Bait per 10 min | 3 special baits per 12 h |
| How to get | 1 free per player; Shop: 2 for 1 Diamond Cube | Shop: 2 Diamond Cubes |

- Worm Bait: all environments, bite check every 6–10 s at 55% (the worst stats). Only from the Basic box.
- Special bait: one type per environment (random from unlocked ones), bite check every 3–6 s at 80%, works only there.
- Boxes are passable placeable blocks. Stand on one to see its cooldown. It shows an open sprite when ready. Holds one harvest.
- Punch a ready box: the bait drops on the box's tile (even if your bag is full) and the timer restarts. 3 hits on a waiting box returns it to the inventory (never dropped). Its timer is discarded.
- Every placed box starts a full cooldown.
- A box stays ready only if its tile has no room for the bait (999 x 20 stacks).

### Environments and fish (in unlock order)
| Environment | Water | Fish (common, uncommon, rare) | Value and XP |
|---|---|---|---|
| Normal | Water | Minnow, Carp, Catfish | x1 |
| Swamp | Swamp Water | Mudskipper, Bog Eel, Snapping Gar | x1.5 |
| Frost | Frost Water | Ice Smelt, Snow Trout, Glacier Pike | x2 |
| Lava | Lava | Ember Guppy, Magma Eel, Obsidian Shark | x3 |
| Abyss | Abyss Water | Lantern Fish, Void Angler, Deep Serpent | x4 |
| Sky | Cloud Water | Puff Fish, Wind Ray, Storm Koi | x5 |

| Size | Base gems | Base fishing XP | Chance, Worm Bait | Chance, special bait |
|---|---|---|---|---|
| Small | 12 | 10 | 60 | 45 |
| Medium | 25 | 20 | 25 | 27 |
| Large (skill) | 60 | 45 | 12 | 20 |
| Huge (skill) | 160 | 100 | 3 | 8 |

**Sale value** = size base x water x fish x bait x weight x (1 + play bonus) x (1 + Gem Bonus skill)

| Part | Value |
|---|---|
| Fish | common x1.00 (50%), uncommon x1.25 (33%), rare x1.6 (17%) |
| Bait | Worm x1, special x2 |
| Weight | x0.8 (lightest of its size) to x1.2 (heaviest) |
| Play bonus | +20% with no jellyfish stings, +5% per +0.1 of best combo |

XP = size XP x water, rounded up. Normal Water spawns as 2 ponds per new world (5–8 wide, 2–3 deep, stepped sides), passable and unbreakable.

- Weight: Small 0.2–0.9 kg, Medium 1.0–3.9, Large 4.0–9.9, Huge 10–30.

| Size | Catch radius (px) | Fish speed (px/s) | New direction about every |
|---|---|---|---|
| Small | 42 | 120 | 1.8 s |
| Medium | 38 | 150 | 1.4 s |
| Large | 34 | 180 | 1.0 s |
| Huge | 30 | 210 | 0.8 s |

- Kept fish stack by species; size and weight are not stored.
- Both boxes are sold in the Shop.
- Names: the Normal special bait is River Bait.

## Water movement
- While your body's center is in water (not lava): move speed 75 (land 120), gentle sinking (gravity 220, max 55).
- Hold jump to swim up (100). At the surface, holding jump hops you out (290).
- Fishing art: optional `sprites/fishing_sheet.png`, 6 frames in one row (wind-up, cast, 2 waiting, 2 pulling).

## Levels and skills (coded)
| Level | Max | XP from | XP to next level |
|---|---|---|---|
| Character | 125 | All farming and fishing XP | 50 + 10 × level |
| Farming | 60 | Block broken 5–16 (by rarity), ripe tree harvested 5 | 50 + 10 × level |
| Fishing | 60 | Catches | 50 + 10 × level |

Farming skills are bought with farming XP. Fishing gives 1 skill point per level for now (see Fishing skills). Character level has no rewards yet.

| Block rarity | Farming XP per block broken |
|---|---|
| Low (1–9) | 5–7 |
| Mid (10–19) | 9–11 |
| High (20+) | 13–16 |

### Farming skills
| Skill | Max | Per level |
|---|---|---|
| Seed Drop | 5 | +2% seed chance on harvest |
| Block Drop | 5 | +2% chance of 1 extra block on harvest |
| Grow Time | 5 | Trees you plant or splice take 2% less time |
| Deep Pockets | 6 | +50 max stack (200 → 500) |
| EXP Boost | 5 | +2% farming XP |

| Skill level | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| Farming XP cost | 500 | 1,500 | 3,000 | 6,000 | 10,000 | 15,000 |

- Skills never cost gems, Diamond Cubes or skill points. The costs above are first test numbers (`FARMING_COSTS` in `skills.gd`).
- Spending XP does not lower your level. XP to spend = total farming XP - XP already spent, and it keeps counting after level 60.
- Maxing everything costs 120,000 farming XP.
- "+2%" adds percentage points (20% becomes 22%). Grow Time and EXP Boost multiply instead.
- A tree's grow time is fixed when planted. EXP below 1 point becomes a chance of 1 XP.
- Levels start at 1. The Skills window is in the menu.
- At max stack, drops stay on the ground.
- Gem Finder was removed. Old points in it are refunded; old ranks above 5 count as 5.

### Fishing skills (strictly in order)
**On hold:** no fishing skill changes for now. Rule for when work resumes: fishing skills cost fishing XP, not gems. Below is what is coded now (skill points).

Each environment must be fully unlocked before the next one opens.

1. Water unlock (1 point; Normal is free).
2. Large Catch (1 point).
3. Gem Bonus (5 levels, +2% sale value each).
4. Huge Catch (1 point).

- Rods are not tied to environments and need no skill.
- Total: 47 points (7 for Normal, 8 for each other environment).
- Gem Bonus: a fraction of a gem is paid as a chance of 1 gem.
- Material catches give Medium fishing XP.
- A fish caught at max stack can be sold or released. A material is lost.

## Health and damage
- 4 health. Lava takes 1 per hit (0.5 s between hits) with knockback, so the 4th hit kills.
- Healing starts after 3 s safe, 1 health every 0.75 s. The bar is hidden at full health.
- Respawn at the door after 1 s.
- Instant-death blocks: supported through `DEADLY_BLOCKS`, none yet.

## Staff powers (coded, offline)
- Ranks: Player, Moderator, Admin, Developer. Each rank has the powers of the ranks below it.
- Open with the STAFF button (upper left) or the `/` key. `help` lists your commands.
- Moderator and up: fly, noclip, god mode.
- Developer: give, gems, level, skills, grow, tp, break, reach, catch, debug, reset, rank.
- Fly and noclip: jump goes up, S / Down / ▼ goes down. God mode blocks all block damage.
- `TEST_RANK = DEVELOPER` in `staff.gd` is temporary. Ranks are not saved.
- Online ranks come from `server.cfg`; the server checks them. Offline uses the temporary test rank.
- Online, `give`, `gems`, `level` and `skills` run on the server (Developer only). `catch`, `grow` and `reset` are offline only.
- Planned: lookup, full action logs, rollback.

## Staff online: permissions, titles, moderation (coded)
The server checks all of this. Ranks come from `server.cfg` (`admins` = Developer, `mods` = Moderator).

| | Developer | Moderator | Trusted moderator |
|---|---|---|---|
| Build and break in locked worlds | Yes | Yes | Yes |
| Break a World Lock, change lock settings | Yes | No | No |
| Pick up and take items in open worlds, own worlds, worlds with access | Yes | Yes | Yes |
| Pick up and take items in worlds locked by others | Yes | No | Yes |

- Staff can switch their own pickup off: STAFF panel, Mod Tools or `/pickup`. It is on by default.
- Only the Developer grants trust: player card, `/trust name` or `/untrust name`.
- Developer also has unlimited reach and free broadcasts with no cooldown.
- Titles: staff show as `@Name` with thick letters, shadow and highlight. Moderator: blue pulse. Developer: gold shine and twinkles. Admin style (purple wave) exists but no online rank uses it yet. Styles are in `titles.gd`.
- Disguise: `/disguise name level` or Mod Tools, only while invisible. Others see that name and level with no title; staff clicking it are told who it is. Ends on sign out.
- No punching (or breaking) while invisible, for any rank.
- Bans: 1 day, 7 days, 30 days, permanent or custom, with a required reason. Account bans show a chat line to everyone, without reason or length. World bans are not. `/ban name 7d reason`.
- Later: IP and hardware bans.

## Online (Phase B)
**Plan:** self-hosted server for the first alpha playtest (you and 5 friends), later moved to paid dedicated hosting. Setup and moving steps are in `SERVER.md`.

**Coded:**
- A separate server program (`start_server.bat` / `.sh`), UDP 8910, encrypted, settings in `server_data/server.cfg`.
- SQLite database (`db.gd`, Godot SQLite add-on): accounts and worlds, with hourly backups.
- Sign in with name and password. New accounts need the server's join code.
- The server creates, stores and sends worlds. Players in the same world see each other.
- The server decides every world change (`world_state.gd`): breaking, placing, planting, splicing, harvest, drops, pickup, tackle boxes, weather and the door. Offline play is unchanged.

### World Lock (online only)
- 2000 gems in the Shop. One per world; placing it makes you the owner.
- Visitors can walk, fish, pick up and drop items. They can't break, place, plant, harvest, or use boxes, weather or the door.
- Wrench it (owner) for settings: get the World Key, give or remove access. Only players in the world can be added.
- Players with access can build like the owner, but can't break the lock or change its settings.
- Only the owner can break it; it returns to the inventory, access is cleared and the World Key is removed.
- World Key: can't be dropped. Trading it moves ownership and clears the access list.

### Server-owned player data (coded)
- The server keeps each account's inventory, gems, XP, skills, equipment and hotbar, and handles the shop and broadcast fee.
- It only saves and sends data when something changed.
- Online accounts start fresh. Offline saves stay on the device and are not imported.
- Fishing: the server checks the cast and rolls the bite and catch. The minigame runs on the device; the server checks its minimum time and limits its rewards.

### Movement check (coded)
- The server rejects moving too fast, jumping too high or going into solid blocks, and snaps the player back.
- Moderators and Developers are exempt. It does not detect hovering.

### Trading (coded, full test pending)
- Wrench a player in the same world, tap Trade; the other player accepts.
- Each side offers up to 8 kinds of items. Gems can't be traded. Both Lock, then both Confirm.
- Lock is delayed 1.5 s after an offer changes. The server rechecks ownership and room, then swaps everything at once.
- Closing the window or leaving the world cancels. No trading while invisible or disguised.
- Completed trades are logged (last 500).

### Login and lobby (coded)
- Register (needs the join code), log in, or play offline. Passwords are not saved on the device.
- Main screen: active worlds with player counts (top 20), online count, and news from `server_data/news.txt`.

### Chat (coded)
- World chat with speech bubbles (4 s), private messages (`/w name text`), admin announcements and ping.
- Global broadcast: 1000 gems, 10 s cooldown (Developer: free, no cooldown).
- Messages are up to 120 characters, at most one every 0.7 s.

### Friends and moderation (coded)
- Player card: add friend (max 100), private message, trade, report.
- A locked world's owner and added players can pull or kick visitors to the door. Only the owner can world ban, for 1 hour. Staff are not limited.
- Staff: mute, disconnect, ban, reports, mod tools, staff log, invisibility.

## Saving (coded for inventory, gems, hotbar, equipment, box timers and named worlds)
Offline data is saved on the device; online data is in the server database. All device saves go through one autoload, `save.gd`, which later becomes the link to the server.

| File in `user://` | Holds |
|---|---|
| `player.json` | Inventory, equipped items, gems, levels, XP, skills, free-box claim |
| `device.json` | Recently visited and favorite worlds, settings |
| `world_<name>.json` | Tiles, trees, door, placed tackle boxes |

- Only `save.gd` reads or writes files. Game code asks it to make changes (add item, spend gems).
- Items and blocks are saved by fixed text IDs (`dirt`, `bamboo_rod`), never by list position.
- Timers are saved as timestamps (tree planted at, box ready at), so they run while the game is closed.
- Every file has a `version` number for upgrading old saves.
- Autosave every 10 s if something changed, and when the app is paused or closed.
- Write to a temporary file, keep the old one as a backup, then rename.
- Online: the server owns player and world data and uses its own clock. Offline saves are not imported.

## UI and controls
- Gem icon and count: upper middle-left.
- Menu (☰): upper right. Shop, Skills and Settings work; Player Info is a placeholder.
- Settings (in-world menu and main screen), one drawer open at a time:
  - Audio: music volume, effects volume.
  - Controls: button size (50–140%, default 70% = 67 px), button visibility, swap sides, pinch to zoom.
  - Graphics: particles, punch wobble, clouds and stars, show FPS, frame rate limit.
- Hotbar: bottom center, drag up for inventory. Slot 1 punch, slot 2 wrench, slots 3–5 free and lockable by holding.
- Placement grid shows when a block, seed or Door Mover is selected.
- Tree info card (name, time left, harvest range) shows while standing at a tree.
- Name tag above the player, set with `set_ign()`.
- Keys: 1–5 hotbar, E inventory, Esc menu, +/- or wheel zoom. Left click or touch uses the selected item.

- Touchscreens: ◀ ▶ bottom left; ▼, PUNCH and JUMP bottom right. ▼ + PUNCH hits downward. Tap the world to use the selected item. Buttons hide while a menu, window or the inventory is open. Target: Android, landscape.
- Pinch with two fingers on the world to zoom. A touch waits 0.09 s before acting, so a pinch doesn't also punch or place.

## Shop and economy
- Gems come from breaking blocks and selling a fresh catch, not from harvesting.
- Max stack: 200 per item, up to 500 with Deep Pockets.
- **Diamond Cube** (ID `diamond_block`): bought for 3000 gems. The main trading currency; not placeable.

| Shop item | Price |
|---|---|
| Diamond Cube | 3000 gems |
| World Lock | 2000 gems |
| Door Mover | 10 gems (test price) |
| 2 x Basic Tackle Box | 1 Diamond Cube |
| Professional Tackle Box | 2 Diamond Cubes |
| Sunset Machine / Night Machine | 3 Diamond Cubes each |

- The list is `SHOP` in `items.gd`.

## Planned
- No seeds sold in the shop.
- Longer grow times: next tier 2–4 min, then 5+ min.
- Gem farmables dropping 3, 5, 8 and 10 gems (50% gem chance; 30 min to hours to grow).
- Player Info page, more menu pages, staff tools (lookup, rollback).

## UI redesign (Phases 1, 2 and fishing UI coded)
Layout follows Jay's reference screenshots (HUD-UI.pdf, from Sparkia). Art, colors and names are our own.

**Style:** dark blue rounded panels with darker borders, bright blue buttons, yellow highlight on the selected slot, white outlined text. One shared Godot `Theme`.

### Phase 1: in-world HUD
- Menu button (upper right) opens a dropdown: current world name, Respawn, Player Info, Shop, Recipes, Skills, Help, Settings, Leave World.
- Hotbar: bottom center with a pull tab. Item counts on slots, lock icon on locked slots.
- Inventory: panel opens under the raised hotbar, with search, item grid, green check on equipped items and the selected item's name.
- Gem icon and count: left side, upper middle.
- Tree info: card above the player with seed icon, name, progress bar, time left and harvest range (x1–3). Tackle boxes use the same card.

### Skills and Recipes windows
- Both fill the screen. Code: `skills_window.gd` and `recipes_window.gd`.
- Skills: Farming is a star of five branches around your character; Fishing is one ring in buying order. Tap a node for its card, then Learn. Rules and costs are unchanged.
- Optional skill art: `sprites/skill_<name>.png` (`seed_saver`, `extra_harvest`, `grow_time`, `deep_pockets`, `exp_boost`, `water`, `large`, `bonus`, `huge`).
- Recipes: item grid with search, sort (A–Z, rarity) and category filter. A green dot marks spliced items. Tap one to see its two seeds and what it is used in.

### Phase 2: main screen and worlds
- Title, "Enter world" name box with Join button, Settings and Shop.
- World lists: Recently Visited and Favorites (saved on this device).
- Each name loads or creates `world_<name>.json`.
- Punch while standing at the door, or Leave World, returns to the main screen. Holding down still digs under the door. With the Fist, tap the door.
- World names: 1–16 letters or numbers, not case-sensitive. Recently Visited keeps 8.

### Phase 3: fishing UI (built with fishing)
- Full-screen underwater minigame with progress and time bars at the top.

### Later
Notifications.

## Temporary test settings
- `world.gd`: `TEST_STACK = 200` (natural blocks, fishing waters, baits, seeds of every base block), all rods, both boxes, test wings, 1 Door Mover. Given once per save (`TEST_KIT`).
- `world.gd`: `TEST_ALL_BLOCKS = false`. Set to true and raise `TEST_KIT` to receive every block and seed.
- `world.gd`: `TEST_FISHING = true` unlocks all environments and lets water be punched away (it returns to the inventory).
- `fishing.gd`: `TEST_ALL_SIZES = true` allows Large and Huge without skills.
- `player_data.gd`: `TEST_FISHING = true` must match `world.gd`.
- `server.cfg`: `test_kit=true` gives new online accounts test items.
- `staff.gd`: `TEST_RANK = DEVELOPER` (offline only).
- Later: Bamboo Rod and Basic Tackle Box become the tutorial reward.
- Items without a PNG in `sprites/` use drawn stand-in art.

## Changelog
**2026-12-28**
- New 12-frame character (`sprites/char/`) with layered equipment: added Hair and Jacket slots and temporary test wearables. Hammer-swing and fall poses. Other players see your outfit. Protocol 11.
**2026-12-27**
- Gems can't be traded. New window style. Chat and friends buttons removed from the main screen. Movable chat drawer with its own input and a broadcast button.
- Account ban notice is chat only, without reason or length. World ban: owner only, 1 hour (staff unrestricted).
- Grass only on surface dirt, solid World Lock, wrench marks, softer placement grid. Protocol 10.
**2026-12-26**
- Fixed online lag: player data is saved and sent only when changed; faster database writes.
- Added player trading. Protocol 9.
- Moved player data to the server and added the movement check. Protocol 8.
- Added the login/register page, active worlds and news. Protocol 7.
- Added chat, friends, player menu and moderation tools. New worlds contain every natural base block.
- Rebuilt the Skills and Recipes windows as full screens.
- Added staff permissions, "@" titles, disguise, trusted moderators and timed or permanent bans with reasons. Protocol 6.

**2026-12-25**
- Online worlds are now playable (server-decided actions). Added World Lock, access list and World Key.
- Online foundation: dedicated server, SQLite database, accounts, server-owned worlds, seeing other players. World generation moved to `world_gen.gd`.
- Farming skills now cost farming XP instead of gems and skill points. Block XP depends on rarity.
- Fishing skills put on hold.
- Added Diamond Cubes; tackle boxes and weather machines now cost cubes.
- Rebalanced fishing rewards: higher bases, rare fish, bait value, weight and play bonus; materials pay gems.
- Ready tackle boxes now drop their bait on the tile, fixing boxes stuck with a full bag.
- Reworked farming skills (Grow Time and EXP Boost added, Gem Finder removed, gem costs).
- Added pinch to zoom, smaller touch buttons and the Settings window.

**2026-12-24**
- Reworked fishing: no STRIKE step; full-screen hook minigame with timer, traits, combo, pickups, jellyfish and bottle rain (`reel.gd`).
- Gem drop chance +8 points; broken drops stay put; gem sizes; default sky and weather machines; visible equipment.
- Added staff ranks and commands (`staff.gd`): fly, noclip and god mode from Moderator up, test tools for Developer.
- Made dropped items bigger (10 → 14 px) and added a slow floating motion.
- Added dropping items and ground stacks (`drops.gd`), with no gem stacking.
- Added punch effects (shake, zoom, particles) and a slide-in effect for placing (`effects.gd`).
- Replaced the block rules with a 230-block data set (rarity, gem drops, seed chances, grow times, yields, recipes), loaded from `blocks.json`.
- Added platforms, more liquids and spikes.
- Recipes window now scrolls and can be searched.

**2026-12-23**
- Added touch controls for Android.
- Coded levels, XP, skill trees and max stack.
- Tackle boxes now start a full cooldown every time they are placed.
- Added sound effects and music (`sound.gd`).
- Coded the main screen: named worlds, recent and favorite lists, shop, door exit and Leave World.
- Punching (Space or any click) during STRIKE! now starts the minigame, and no longer cancels during the minigame.
- Fishing changes: no moving while fishing, punch to cancel, 5 s strike window, rods work in all water (renamed, give bite bonuses), bite chance, material catches, A / D minigame with a smaller bar and wilder big fish. Removed the Rod unlock skill.
- Added water movement (sinking, swimming up) and support for a fishing animation sheet.
- Coded the new HUD: menu, hotbar, searchable inventory, gem counter, tree card with harvest range.
- Coded fishing: rods, baits, water, ponds, tackle boxes, STRIKE!, minigame, sell or keep.
- Coded equipping (Hand and Back slots) and the wings' double jump.
- Designed the UI redesign: HUD, main screen and world select, door exit.
- Added saving (`save.gd`): inventory, gems, hotbar, world tiles, trees, door and drops.
- Designed saving (offline now, server later).
- Designed clothing slots, levels and skill trees.
- Redesigned fishing: tackle boxes, 6 environments, sell or keep. Replaces fishing v1 (no seeds, no worm bait from Dirt, no rod in shop).
- Designed fishing v1: water ponds, Bamboo Rod, Worm bait and catch minigame (not yet coded).
- Added planting, growing, splicing and the placement grid.
- Added gem icon counter, name tag, spawn door, Door Mover, health and damage.
- Ripe trees now take 1 punch; added seed drop rules for growing trees.
- Trees float; blocks under trees and the door are breakable.
- Moved the shop into the new main menu.
- Created this document.
