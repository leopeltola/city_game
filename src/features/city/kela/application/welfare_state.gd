extends RefCounted

const LIMIT := 500
const DROP_WINDOW_MS := 60_000
const STEP_MS := 120_000
# Index zero is the waiting period. The server and the schedule use the same steps.
const RATES := [0, 200, 250, 350, 500, 750]

var started_ms := Time.get_ticks_msec()
var dropped_ms := -DROP_WINDOW_MS


func progress(now: int) -> float:
	return clampf(float(now - started_ms) / STEP_MS, 0.0, RATES.size() - 1)


func amount(now: int) -> int:
	return RATES[floori(progress(now))]


func recent_drop(now: int) -> bool:
	return now - dropped_ms < DROP_WINDOW_MS


func seconds_to_next_step(now: int) -> int:
	var next := floori(progress(now)) + 1
	if next >= RATES.size():
		return 0
	return ceili((started_ms + next * STEP_MS - now) / 1000.0)


func reset_accumulation(now: int) -> void:
	started_ms = now


func cash(inventory: PlayerInventory) -> int:
	var total := 0
	for id in inventory.get_item_ids():
		total += int(ItemManager.get_item_data(id, "money", 0))
	return total
