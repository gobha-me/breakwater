extends SceneTree
## A central crack used to reveal the sea through the entire board.
## Compare several pixels along that crack with unobstructed sea.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var sea := image.get_pixel(100, 350)
	var failures := 0
	for y in [300, 380, 460, 540]:
		var seam := image.get_pixel(640, y)
		var passed := seam.r < 0.75 and seam.b <= maxf(seam.r, seam.g) + 0.04
		print("board seam: %s pixel (640, %d) %s, sea %s" % ["PASS" if passed else "FAIL", y, seam, sea])
		if not passed:
			failures += 1
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)
