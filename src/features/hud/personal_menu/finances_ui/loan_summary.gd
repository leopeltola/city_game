extends PanelContainer
## Presentation only. Each lender supplies its own payment schedule.

const Style := preload("res://src/features/hud/faction_style.gd")
const LATE := Color("#a32835")


func configure(title: String, svg: String, accent: Color, status: String) -> void:
	var icon := Style.icon(svg, 21)
	icon.modulate = accent
	$Rows/Header.add_child(icon)
	$Rows/Header.move_child(icon, 0)
	$Rows/Header/Name.text = title
	var fill := Style.panel(accent, 0)
	fill.set_corner_radius_all(3)
	%Progress.add_theme_stylebox_override("fill", fill)
	show_status(status)


func show_status(status: String) -> void:
	$Rows/Header/Status.text = status
	$Rows/Details.hide()


func show_payment(principal: int, paid: int, total: int, bill: Dictionary, urgent: bool) -> void:
	$Rows/Details.show()
	$Rows/Header/Status.text = "Borrowed %s" % MoneyManager.euros(principal)
	%Progress.max_value = total
	%Progress.value = paid
	%Paid.text = "Paid %s of %s" % [MoneyManager.euros(paid), MoneyManager.euros(total)]
	var late: bool = bill.overdue > 0
	var clock := "%02d:%02d" % [bill.seconds / 60, bill.seconds % 60]
	%Amount.text = MoneyManager.euros(bill.overdue if late else bill.due)
	%Amount.add_theme_color_override("font_color", LATE if late else Color("#24252b"))
	%Deadline.text = "Overdue" if late else "Due in %s" % clock
	%Deadline.add_theme_color_override("font_color", LATE if late else (Color("#925100") if urgent else Style.MUTED))
	%Next.visible = late and bill.due > 0
	if %Next.visible:
		%Next.text = "%s total due in %s" % [MoneyManager.euros(bill.due), clock]
