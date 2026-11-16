extends SceneTree
## Fills the data tables of every page in docs/wiki/ from the content files.
## Run through tools/wiki.sh. With `-- --check` it changes nothing and exits 1
## when a page is out of date.


func _initialize() -> void:
	# Loaded here, not preloaded: the tables script uses the ContentRegistry
	# autoload, which exists only once the tree is set up.
	var tables_script: GDScript = load("res://tools/wiki/wiki_tables.gd")
	if tables_script == null or not tables_script.can_instantiate():
		push_error("wiki: tools/wiki/wiki_tables.gd does not load")
		quit(2)
		return
	var tables: RefCounted = tables_script.new(root.get_node("ContentRegistry"))
	var check := "--check" in OS.get_cmdline_user_args()
	var stale := PackedStringArray()
	for path in tables_script.pages():
		var text := FileAccess.get_file_as_string(path)
		var filled: String = tables.apply(text)
		if filled == text:
			continue
		stale.append(path)
		if not check:
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_string(filled)
			f.close()
	if stale.is_empty():
		print("wiki: every page is up to date")
	else:
		print("wiki: %s %s" % ["out of date:" if check else "updated", ", ".join(stale)])
	quit(1 if check and not stale.is_empty() else 0)
