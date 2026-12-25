# Balance rules v2 (temporary, for testing)

Per-block values are in `blocks.json`, taken from Sparkia's client data (v42).

## Rules
| What | Rule |
|---|---|
| Hits to break | 3, all blocks |
| Gem drop | `gems` gems with chance `gem_chance` (mostly 50% up to rarity 9, 90% from rarity 10) |
| Seed drop on break | `seed_chance`, rolled separately from gems (mostly 0.11 to 0.48) |
| Harvest | `yield` blocks, `harvest_seed` (10%) chance of 1 seed, no gems |
| Grow time | `grow` seconds, set by rarity (30 s to 459,000 s) |
| Block XP | rarity 1–9: 5–7, 10–19: 9–11, 20+: 13–16 |
| Farming skills | +2% per level: harvest seed, extra block, shorter grow time, farming XP. Bought with farming XP (costs in `MDD.md`) |

`GEM_CHANCE_BONUS` (0.08) in `balance.gd` is added to every block's gem chance.

## Assumption
The source lists a gem amount and a chance per block. We treat the amount as fixed.

## Watch during testing
- One planted seed returns on average: average yield x seed chance + 10%. Below 1.0 the farm shrinks over time. 90 of 225 blocks are below 1.0; Dirt is 0.78.
- A Dirt tree gives about 2 gems when broken, so a 2,000 gem World Lock is about 1,000 trees.

## Editing
Each entry in `blocks.json`: `name`, `kind`, `rarity`, `gems`, `gem_chance`, `seed_chance`, `grow`, `yield`, `harvest_seed`, `color` (stand-in picture), optional `hazard` (a label; damage is set in `player.gd`). A block without `grow` can't be planted. Recipes are `[block_a, block_b, result]`.
Don't change a block's ID (the key) once players have saves; change `name` instead.
