class_name WikiPages
extends RefCounted
## The player wiki's pages (docs/wiki/*.md, packed into the release build):
## reading them, the contents as the wiki's home page groups them, link
## targets, and search. Plain, no scene tree. See docs/design/menus.md, "Wiki".

const DIR := "res://docs/wiki/"
const HOME := "README.md"

var dir := DIR
var _texts := {}  # file -> Markdown
var _plain := {}  # file -> lower-case plain text


func _init(p_dir: String = DIR) -> void:
	dir = p_dir


func exists(file: String) -> bool:
	return file.ends_with(".md") and not file.contains("/") and FileAccess.file_exists(dir.path_join(file))


## A page's Markdown ("" when there is no such page).
func text(file: String) -> String:
	if not _texts.has(file):
		_texts[file] = FileAccess.get_file_as_string(dir.path_join(file)) if exists(file) else ""
	return _texts[file]


func title(file: String) -> String:
	var t := WikiMarkdown.title(text(file))
	return t if t != "" else file.get_basename()


## Every page in the folder, sorted.
func files() -> PackedStringArray:
	var out: PackedStringArray = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".md"):
			out.append(f)
	out.sort()
	return out


## The contents as the home page lists them, under its bold group lines:
## [{title, pages: [file, ...]}, ...]. The home page comes first on its own,
## pages it does not list come last under "More".
func sections() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"title": "", "pages": PackedStringArray([HOME])}]
	var listed := {HOME: true}
	var current := {}
	for line in text(HOME).split("\n"):
		var t := line.strip_edges()
		if t.begins_with("**") and t.ends_with("**") and t.length() > 4:
			current = {"title": t.substr(2, t.length() - 4), "pages": PackedStringArray()}
			out.append(current)
		elif t.begins_with("## ") and not current.is_empty():
			current = {}
		elif t.begins_with("- [") and not current.is_empty():
			for target in WikiMarkdown.links(t):
				var f: String = resolve(HOME, target)[0]
				if exists(f) and not listed.has(f):
					current["pages"].append(f)
					listed[f] = true
				break
	var more := PackedStringArray()
	for f in files():
		if not listed.has(f):
			more.append(f)
	if not more.is_empty():
		out.append({"title": "More", "pages": more})
	return out


## Pages that contain the words (case does not count), most hits first:
## [{file, title, hits, snippet}]. Under 2 letters finds nothing.
func search(query: String) -> Array[Dictionary]:
	var q := query.strip_edges().to_lower()
	var out: Array[Dictionary] = []
	if q.length() < 2:
		return out
	for f in files():
		var p := plain_text(f)
		var hits := p.count(q)
		if WikiMarkdown.plain(title(f)).to_lower().contains(q):
			hits += 100
		if hits == 0:
			continue
		var at := p.find(q)
		var raw := plain_text(f, false)
		var from := maxi(at - 40, 0)
		if from > 0:
			var space := raw.find(" ", from)
			if space >= 0 and space < at:
				from = space + 1
		var end := mini(at + q.length() + 60, raw.length())
		var space_end := raw.rfind(" ", end)
		if end < raw.length() and space_end > at + q.length():
			end = space_end
		var snippet := " ".join(raw.substr(from, end - from).replace("\n", " ").split(" ", false))
		out.append({"file": f, "title": title(f), "hits": hits, "snippet": ("…" if from > 0 else "") + snippet + ("…" if end < raw.length() else "")})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["hits"] > b["hits"] or (a["hits"] == b["hits"] and a["title"] < b["title"]))
	return out


## The page's text without Markdown marks (lower-case unless `lower` is false).
func plain_text(file: String, lower: bool = true) -> String:
	if not _plain.has(file):
		var lines: PackedStringArray = []
		for line in WikiMarkdown._lines(text(file)):
			var t := line.strip_edges()
			if WikiMarkdown._re_rule.search(t) != null:
				continue
			t = t.lstrip("#|-> ").replace(" | ", "  ").trim_suffix("|")
			lines.append(WikiMarkdown.plain(t))
		_plain[file] = "\n".join(lines)
	var s: String = _plain[file]
	return s.to_lower() if lower else s


## A link target seen from `from_file`: [file, anchor]. "#a" -> this page,
## "x.md#a" -> page x.md at a. Anything else (the web) -> ["", target].
static func resolve(from_file: String, target: String) -> Array:
	var t := target.strip_edges()
	if t.begins_with("#"):
		return [from_file, t.substr(1)]
	var hash := t.find("#")
	var file := t if hash < 0 else t.substr(0, hash)
	var anchor := "" if hash < 0 else t.substr(hash + 1)
	file = file.trim_prefix("./")
	if not file.ends_with(".md") or file.contains("/") or file.contains(":"):
		return ["", t]
	return [file, anchor]
