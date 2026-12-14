extends Node3D

@export var item: Node3D

@onready var _stock_name_label: Label3D = $StockName
@onready var _stock_count_label: Label3D = $StockCount

var _item_id: int = -1


func _ready() -> void:
	if item is ItemWorld:
		_item_id = (item as ItemWorld).item_id
	elif item is ItemEquip:
		_item_id = (item as ItemEquip).item_id
	set_process(_item_id != -1)
	_update_labels()


func _process(_delta: float) -> void:
	_update_labels()


func _update_labels() -> void:
	var stock_name: String = ItemManager.get_item_data(_item_id, &"stock_name", "")
	var amount: int = ItemManager.get_item_data(_item_id, &"amount", 0)
	_stock_name_label.text = "Unassigned" if stock_name.is_empty() else stock_name
	_stock_count_label.text = str(amount)
