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


static func _text(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and not value.strip_edges().is_empty() and value.length() <= 4000


static func _valid(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY or not _text(value.get("objective")):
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
