extends RefCounted
## Shared validated data pages for the field guide and acknowledgements.

const FALLBACK := {
	"title": "Field notes unavailable", "body": "These pages could not be read. You can return to the main menu."
}
var data := {}


func load_pages(resource: Resource) -> bool:
	data = {}
	if not resource is JSON or typeof(resource.data) != TYPE_DICTIONARY:
		return false
	var candidate: Dictionary = resource.data
	var pages: Variant = candidate.get("pages")
	if typeof(pages) != TYPE_ARRAY or pages.is_empty() or pages.size() > 20:
		return false
	var ids := {}
	for entry in pages:
		if typeof(entry) != TYPE_DICTIONARY:
			return false
		for field in ["id", "title", "body"]:
			var text: Variant = entry.get(field)
			if typeof(text) != TYPE_STRING or text.strip_edges().is_empty() or text.length() > 4000:
				return false
		if ids.has(entry.id):
			return false
		ids[entry.id] = true
	data = candidate.duplicate(true)
	return true


func length() -> int:
	return data.get("pages", [FALLBACK]).size()


func page(index: int) -> Dictionary:
	if data.is_empty() or index < 0 or index >= length():
		return FALLBACK.duplicate()
	return data.pages[index].duplicate(true)
