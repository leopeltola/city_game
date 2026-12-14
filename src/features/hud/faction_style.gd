extends RefCounted

const MAFIA := Color("#692538")
const BANK := Color("#173e60")
const MUTED := Color("#525b69")
const HAT_ICON := """<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" fill="white">
	<path d="M5 15 7 7Q8 4 11 5L13 5.7Q14 6 15 5.7L17 5Q20 4 21 7L23 15Q14 16.5 5 15Z"/>
	<path d="M4.5 17Q14 18.5 23.5 17L26 19Q28 21 25 22Q14 25 3 22Q0 21 2 19Z"/>
</svg>"""
const BANK_ICON := """<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" fill="white">
	<path d="M3 7 12 2.5Q14 1.5 16 2.5L25 7Q28 9 25 10H3Q0 9 3 7Z"/>
	<path stroke="white" stroke-width="3.7" stroke-linecap="round" d="M6 13.5v6M14 13.5v6M22 13.5v6M3.5 24.5h21"/>
</svg>"""

const MAIL_ICON := """<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" fill="none" stroke="white" stroke-width="2.4" stroke-linejoin="round">
	<rect x="3" y="6" width="22" height="16" rx="3"/>
	<path d="M4 8L14 15 24 8"/>
</svg>"""


static func panel(color: Color, padding: int = 12) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(8)
	box.set_content_margin_all(padding)
	return box


static func icon(svg: String, extent: int = 24) -> TextureRect:
	var image := TextureRect.new()
	image.texture = DPITexture.create_from_string(svg)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.custom_minimum_size = Vector2.ONE * extent
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image
