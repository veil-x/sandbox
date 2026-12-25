class_name Balance
extends RefCounted
## All drop math lives here. Per-block numbers are in blocks.json.
## In the online game, only the SERVER should call the roll_* functions.

## Call when a block breaks. Gems and seed are rolled separately.
const GEM_CHANCE_BONUS := 0.08   # added to every block's gem chance

static func roll_break(block: Dictionary, gem_bonus := 0.0) -> Dictionary:
	var gems := int(block.get("gems", 0))
	if gems > 0 and randf() >= float(block["gem_chance"]) + GEM_CHANCE_BONUS + gem_bonus:
		gems = 0
	return {"gems": gems, "seed": randf() < float(block.get("seed_chance", 0.0))}

## Call when a grown tree is harvested. Never gives gems.
static func roll_harvest(block: Dictionary, seed_bonus := 0.0, extra_chance := 0.0) -> Dictionary:
	var blocks := randi_range(int(block["yield"][0]), int(block["yield"][1]))
	if randf() < extra_chance:
		blocks += 1
	return {"blocks": blocks, "seed": randf() < float(block["harvest_seed"]) + seed_bonus}
