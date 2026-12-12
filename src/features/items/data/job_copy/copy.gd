extends Note
## Resolve the original each time the paper changes hands. Progress belongs
## to the reader, never to the inventory item.

const Posting := preload("res://src/features/missions/mafia/posting.gd")

func _ready() -> void:
	super()
	%Label3D.font_size = 19
	var id: int = ItemManager.get_item_data(owner.item_id, &"job_id", -1)
	for note: Posting in get_tree().get_nodes_in_group("mafia_postings"):
		if note.job.id == id:
			note.job.changed.connect(_read.bind(note))
			note.tree_exiting.connect(_closed)
			_read(note)
			return
	_closed()


func _read(note: Posting) -> void:
	var local := PlayerManager.get_local_player_or_null()
	text = note.job.paper_text(local.player_id if local else 0)


func _closed() -> void:
	text = "Job closed"
