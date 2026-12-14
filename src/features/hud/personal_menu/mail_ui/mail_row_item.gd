extends PanelContainer

const Style := preload("res://src/features/hud/faction_style.gd")
const CHEVRON := """<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18">
	<path d="M4 7L9 12 14 7" stroke="#525b69" stroke-width="2.4" fill="none" stroke-linecap="round" stroke-linejoin="round"/>
</svg>"""


func _ready() -> void:
	$Rows.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	$Rows/Header/Arrow.texture = DPITexture.create_from_string(CHEVRON)
	var normal := Style.panel(Color.WHITE, 9)
	var hover := Style.panel(Color("#f5f7fa"), 9)
	add_theme_stylebox_override("panel", normal)
	mouse_entered.connect(func(): add_theme_stylebox_override("panel", hover))
	mouse_exited.connect(func(): add_theme_stylebox_override("panel", normal))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		%Body.visible = not %Body.visible
		$Rows/Header/Arrow.flip_v = %Body.visible
		accept_event()


func set_message(msg: Dictionary) -> void:
	var color := Style.MUTED
	var svg := Style.MAIL_ICON
	match msg.sender:
		"Mafia":
			color = Style.MAFIA
			svg = Style.HAT_ICON
		"Bank":
			color = Style.BANK
			svg = Style.BANK_ICON
	var badge := $Rows/Header/Badge
	badge.add_theme_stylebox_override("panel", Style.panel(color.lerp(Color.WHITE, 0.90), 5))
	var icon := Style.icon(svg, 22)
	icon.modulate = color
	badge.add_child(icon)
	%Sender.add_theme_color_override("font_color", color)
	%Sender.text = msg.sender
	%Title.text = msg.title
	%Body.text = msg.msg
