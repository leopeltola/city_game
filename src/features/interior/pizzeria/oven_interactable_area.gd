extends Interactable

@export var oven: PizzaOven


func get_prompt(player_id: int) -> String:
	if oven.is_cooking:
		return "Pizza is baking"
	return prompt if can_interact(player_id) else "Hold a pizza with sauce to bake it"


func can_interact(player_id: int) -> bool:
	var player: Player = PlayerManager.get_player_node_by_id(player_id)
	if player == null or not active or oven.is_cooking:
		return false
	var item := player.get_equipped_item()
	return item != null and PizzaOven.can_bake(item.item_id)
