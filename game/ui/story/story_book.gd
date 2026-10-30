extends RefCounted
## Story content is a native data resource, automatically included by resource exports.

const DEFAULT := preload("res://ui/story/campaign.tres")
const FALLBACK := {
	"title": "The next watch",
	"briefing":
	"A fresh crew takes the shore. Read the strikes, keep the cottages standing, and retreat before the water rises.",
	"debrief": "This watch has held. The next crew follows the lights inland."
}
const OBJECTIVE := "Hold for five turns. Keep at least two cottages standing and one engineer alive."
const ENDINGS := {
	"won": {"title": "The town stands.", "body": "Five watches held. There is a town left to rebuild."},
	"lost":
	{"title": "The town is lost.", "body": "The defence has ended. Try the watch again, or return to the journal."}
}
var data := {}
var error := ""


func load_book(path: String = "") -> bool:
	data = {}
	error = "Story data unavailable; using the field instructions."
	var resource: Resource = DEFAULT
	if not path.is_empty():
		if not ResourceLoader.exists(path):
			return false
		resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if not resource is JSON or not _valid(resource.data):
		return false
	data = resource.data.duplicate(true)
	error = ""
	return true


func chapter(index: int) -> Dictionary:
	if data.is_empty() or index < 0 or index >= data.chapters.size():
		return FALLBACK.duplicate()
	return data.chapters[index].duplicate()


func objective() -> String:
	return data.get("objective", OBJECTIVE)


func ending(won: bool) -> Dictionary:
	var key := "won" if won else "lost"
	return data.get("endings", ENDINGS)[key].duplicate()


static func _text(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and not value.strip_edges().is_empty() and value.length() <= 4000


static func _valid(value: Variant) -> bool:
	if (
		typeof(value) != TYPE_DICTIONARY
		or not _text(value.get("objective"))
		or not _valid_endings(value.get("endings"))
	):
		return false
	var chapters: Variant = value.get("chapters")
	if typeof(chapters) != TYPE_ARRAY or chapters.size() != 5:
		return false
	for entry in chapters:
		if typeof(entry) != TYPE_DICTIONARY:
			return false
		for field in ["title", "briefing", "debrief"]:
			if not _text(entry.get(field)):
				return false
	return true


static func _valid_endings(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	for key in ["won", "lost"]:
		var entry: Variant = value.get(key)
		if typeof(entry) != TYPE_DICTIONARY or not _text(entry.get("title")) or not _text(entry.get("body")):
			return false
	return true
