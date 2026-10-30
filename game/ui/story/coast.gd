extends Control
## A chart-like coastline drawn with Godot primitives; no external art assets.


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var scale_factor := size / Vector2(1280, 720)
	draw_set_transform(Vector2.ZERO, 0.0, scale_factor)
	draw_rect(Rect2(0, 0, 1280, 720), Color("101f2c"))
	for row in range(8):
		var y := 210.0 + row * 64.0
		var points := PackedVector2Array()
		for x in range(740, 1320, 12):
			points.append(Vector2(x, y + sin(x * 0.014 + row) * 11))
		draw_polyline(points, Color("244451"), 1.5, true)
	var shore := PackedVector2Array(
		[
			Vector2(840, 720),
			Vector2(870, 530),
			Vector2(1010, 452),
			Vector2(990, 340),
			Vector2(1100, 245),
			Vector2(1280, 205),
			Vector2(1280, 720)
		]
	)
	draw_colored_polygon(shore, Color("284a49"))
	draw_polyline(shore, Color("66877b"), 2.0, true)
	for block in range(7):
		var pos := Vector2(879 + block * 27, 509 - block * 14)
		draw_line(pos, pos + Vector2(22, -11), Color("c5baa0"), 10, true)
	for pos in [Vector2(1110, 400), Vector2(1180, 345), Vector2(1198, 465)]:
		draw_rect(Rect2(pos, Vector2(24, 26)), Color("e7d9b9"))
		draw_colored_polygon(
			PackedVector2Array([pos + Vector2(-4, 0), pos + Vector2(12, -16), pos + Vector2(28, 0)]), Color("ce8969")
		)
	for i in range(3):
		var pos := Vector2(925 + i * 30, 552 - i * 15)
		draw_circle(pos, 5, Color("efb95b"))
		draw_line(pos + Vector2(0, 7), pos + Vector2(0, 17), Color("e0a04b"), 7, true)
	draw_arc(Vector2(1100, 170), 36, 0, TAU, 60, Color("64818a"), 1, true)
	draw_line(Vector2(1100, 122), Vector2(1100, 218), Color("64818a"), 1, true)
	draw_line(Vector2(1052, 170), Vector2(1148, 170), Color("64818a"), 1, true)
