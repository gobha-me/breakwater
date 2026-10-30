extends SceneTree

const Book := preload("res://ui/story/story_book.gd")
const TEST_PATH := "user://s1-story-test.tres"
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func run() -> void:
	var book := Book.new()
	check(book.load_book(), "shipping story resource loads")
	check(book.data.chapters.size() == 5, "all five watches have data")
	for index in 5:
		var chapter := book.chapter(index)
		check(
			not chapter.briefing.is_empty() and not chapter.debrief.is_empty(), "watch %d has both story frames" % index
		)
	var first := book.chapter(0)
	first.title = "Changed by caller"
	check(book.chapter(0).title != first.title, "callers cannot mutate the book")
	check(book.chapter(-1) == Book.FALLBACK and book.chapter(5) == Book.FALLBACK, "out-of-range chapter is safe")
	check(not book.load_book("user://s1-no-such-story.tres"), "missing story resource rejected")
	check(book.data.is_empty() and book.chapter(0) == Book.FALLBACK, "missing resource cannot retain stale content")
	var invalid := [null, "story", {}, {"objective": "", "chapters": []}]
	var wrong_count: Dictionary = Book.DEFAULT.data.duplicate(true)
	wrong_count.chapters.pop_back()
	invalid.append(wrong_count)
	var bad_entry: Dictionary = Book.DEFAULT.data.duplicate(true)
	bad_entry.chapters[1].briefing = ["not text"]
	invalid.append(bad_entry)
	var too_long: Dictionary = Book.DEFAULT.data.duplicate(true)
	too_long.chapters[0].debrief = "x".repeat(4001)
	invalid.append(too_long)
	var bad_ending: Dictionary = Book.DEFAULT.data.duplicate(true)
	bad_ending.endings.won.body = []
	invalid.append(bad_ending)
	var missing_ending: Dictionary = Book.DEFAULT.data.duplicate(true)
	missing_ending.endings.erase("lost")
	invalid.append(missing_ending)
	for value in invalid:
		var resource := JSON.new()
		resource.data = value
		check(ResourceSaver.save(resource, TEST_PATH) == OK, "adversarial resource written")
		check(not book.load_book(TEST_PATH), "malformed story rejected")
		check(book.chapter(0) == Book.FALLBACK and not book.objective().is_empty(), "bad data has playable fallback")
		check(
			book.ending(false) == Book.ENDINGS.lost and book.ending(true) == Book.ENDINGS.won,
			"bad data has safe epilogues"
		)
	check(
		book.load_book() and book.chapter(4).title == Book.DEFAULT.data.chapters[4].title,
		"valid data recovers after failures"
	)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	print("book tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
