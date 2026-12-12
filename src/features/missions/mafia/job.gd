extends RefCounted
## One posting. Only the server keeps opponent histories. Each client receives
## its own best count, which is enough to render both the original and a copy.

signal changed

enum Kind { KEY, PHOTO, EVIDENCE, HIT_OR_DOWN, DOWN_PHOTO, POLICE, HITS, RAGDOLL }

const PLAYER_JOBS := [Kind.PHOTO, Kind.DOWN_PHOTO, Kind.HITS, Kind.RAGDOLL, Kind.HIT_OR_DOWN]
const COUNTED := [Kind.HITS, Kind.HIT_OR_DOWN, Kind.POLICE]

var id: int
var kind: Kind
var goal: int
var reward: int
var target_id: int
var target_name: String
var _counts: Dictionary[int, int] = {}
var _opponents: Dictionary[int, Dictionary] = {}


func _init(post_id: int, objective: Kind, required: int, euros: int, subject_id := 0, subject_name := "") -> void:
	id = post_id
	kind = objective
	goal = required
	reward = euros
	target_id = subject_id
	target_name = subject_name


## Base rates exclude the named-target premium and the posting's random tip.
static func base_reward(objective: Kind, required: int) -> int:
	match objective:
		Kind.PHOTO: return 300
		Kind.KEY: return 400
		Kind.EVIDENCE: return 520
		Kind.HIT_OR_DOWN: return 350 + 15 * required
		Kind.HITS: return 320 + 25 * required
		Kind.RAGDOLL: return 440
		Kind.DOWN_PHOTO: return 540
		Kind.POLICE: return 550 + 20 * required
	return 0


func accepts_subject(player_id: int, subject_id: int) -> bool:
	return subject_id > 0 and subject_id != player_id and (target_id == 0 or subject_id == target_id)


func _objective(player_id: int) -> String:
	var who := target_name if target_id else "a player"
	var count := "%d times" % goal
	if progress(player_id) > 0 and not completed(player_id):
		count += " (%d/%d)" % [progress(player_id), goal]
	match kind:
		Kind.KEY: return "Bring a jail key"
		Kind.PHOTO: return "Bring a photo of %s" % who
		Kind.EVIDENCE: return "Bring an item from police storage"
		Kind.HIT_OR_DOWN: return "Hit one player %s\nor ragdoll them" % count
		Kind.HITS: return "Hit %s %s" % [target_name if target_id else "one player", count]
		Kind.RAGDOLL: return "Ragdoll %s" % who
		Kind.DOWN_PHOTO: return "Bring a photo of %s while they're down" % who
		Kind.POLICE: return "Hit the cops %s" % count
	return ""


func progress(player_id: int) -> int:
	return _counts.get(player_id, 0)


func update_progress(player_id: int, count: int) -> void:
	_counts[player_id] = count
	changed.emit()


## Returns true only if visible progress changed. A slower opponent's history
## still matters if they later become the leader.
func record_hit(attacker: int, victim: int, officer: bool, knocked_down: bool) -> bool:
	var best := progress(attacker)
	if attacker <= 0 or best >= goal:
		return false
	if kind == Kind.POLICE and officer:
		update_progress(attacker, best + 1)
		return true
	if officer or not accepts_subject(attacker, victim):
		return false
	if kind == Kind.RAGDOLL and knocked_down:
		update_progress(attacker, 1)
		return true
	if kind not in [Kind.HITS, Kind.HIT_OR_DOWN]:
		return false
	var hits: Dictionary = _opponents.get_or_add(attacker, {})
	var shortcut := kind == Kind.HIT_OR_DOWN and knocked_down
	var count := goal if shortcut else int(hits.get(victim, 0)) + 1
	hits[victim] = count
	if count <= best:
		return false
	update_progress(attacker, count)
	return true


func completed(player_id: int) -> bool:
	return progress(player_id) >= goal


func matches_item(player_id: int, item_id: int) -> bool:
	if not ItemManager.has_item(item_id):
		return false
	var type: StringName = ItemManager.get_item_data(item_id, &"type")
	match kind:
		Kind.KEY:
			return type == &"jail_key"
		Kind.EVIDENCE:
			return ItemManager.get_item_data(item_id, &"was_in_evidence", false)
		Kind.PHOTO, Kind.DOWN_PHOTO:
			var subject: int = ItemManager.get_item_data(item_id, &"subject_player_id", 0)
			if type != &"photo" or not accepts_subject(player_id, subject):
				return false
			return kind == Kind.PHOTO or ItemManager.get_item_data(item_id, &"subject_ragdolled", false)
	return false


func paper_text(player_id: int) -> String:
	var payout := "€%d" % reward
	if target_id != 0 and player_id == target_id:
		payout += " · You're the target"
	elif completed(player_id):
		payout += " · Done"
	return "%s\n%s" % [_objective(player_id), payout]
