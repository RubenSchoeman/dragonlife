extends GutTest
## The player wiki's data tables (docs/wiki/) match the content files.
## Fix a failure with tools/wiki.sh.

const TablesScript := preload("res://tools/wiki/wiki_tables.gd")


func test_every_page_is_up_to_date() -> void:
	var tables: RefCounted = TablesScript.new(ContentRegistry)
	var pages: PackedStringArray = TablesScript.pages()
	assert_gt(pages.size(), 0, "the wiki has pages")
	for path in pages:
		var text := FileAccess.get_file_as_string(path)
		assert_eq(tables.apply(text), text, "%s is out of date: run tools/wiki.sh" % path)


func test_every_table_is_used_and_known() -> void:
	var tables: RefCounted = TablesScript.new(ContentRegistry)
	var known: Dictionary = tables.tables()
	var used := {}
	var re := RegEx.create_from_string("<!-- table:([a-z_]+) -->")
	for path in TablesScript.pages():
		for m in re.search_all(FileAccess.get_file_as_string(path)):
			assert_true(known.has(m.get_string(1)), "%s names an unknown table %s" % [path, m.get_string(1)])
			used[m.get_string(1)] = true
	for name: String in known:
		assert_true(used.has(name), "table %s is on no wiki page" % name)


func test_apply_fills_only_between_markers() -> void:
	var tables: RefCounted = TablesScript.new(ContentRegistry)
	var text := "before\n<!-- table:levels -->\nold\n<!-- /table -->\nafter\n"
	var filled: String = tables.apply(text)
	assert_true(filled.begins_with("before\n<!-- table:levels -->\n| Level |"))
	assert_true(filled.ends_with("<!-- /table -->\nafter\n"))
	assert_false(filled.contains("old"))
	assert_eq(tables.apply(filled), filled, "applying twice changes nothing")
