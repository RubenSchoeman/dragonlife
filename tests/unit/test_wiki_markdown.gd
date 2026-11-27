extends GutTest
## WikiMarkdown (wiki Markdown -> BBCode) and WikiPages (contents, links,
## search) for the in-game wiki.


func test_headings_and_paragraphs() -> void:
	var b := WikiMarkdown.to_bbcode("# Title\n\nSome text\nmore text.\n\n## Part two\nEnd")
	assert_string_contains(b, "[b]Title[/b]")
	assert_string_contains(b, "Some text more text.", "lines of a paragraph join")
	assert_string_contains(b, "[font_size=%d]" % WikiMarkdown.HEADING_SIZES[2])
	assert_eq(WikiMarkdown.title("Intro\n# The Title\n## b"), "The Title")


func test_inline_marks() -> void:
	assert_eq(WikiMarkdown.inline("**bold** and *it*"), "[b]bold[/b] and [i]it[/i]")
	assert_string_contains(WikiMarkdown.inline("press `F`"), "[code]")
	assert_eq(WikiMarkdown.inline("a [x] b"), "a [lb]x[rb] b", "brackets are escaped")
	assert_eq(WikiMarkdown.inline("2 * 3"), "2 * 3", "a lone star is not italics")
	assert_string_contains(WikiMarkdown.inline("`[a|b]`"), "[lb]a|b[rb]", "brackets in code are escaped")
	var link := WikiMarkdown.inline("see [Food and **hunting**](food-and-hunting.md#the-hunt)")
	assert_string_contains(link, "[url=food-and-hunting.md#the-hunt]")
	assert_string_contains(link, "[b]hunting[/b]")


func test_lists_nest() -> void:
	var b := WikiMarkdown.to_bbcode("- one\n- two\n  - a\n  - b\n- three\n\n1. first\n2. second")
	assert_eq(b.count("[ul]"), 2)
	assert_eq(b.count("[/ul]"), 2)
	assert_string_contains(b, "two[ul]a\nb[/ul]\nthree")
	assert_string_contains(b, "[ol type=1]first\nsecond[/ol]")


func test_tables() -> void:
	var b := WikiMarkdown.to_bbcode("| A | B |\n|---|:---:|\n| 1 | `x \\| y` |\n| 2 | 3 |")
	assert_string_contains(b, "[table=2]")
	assert_eq(b.count("[cell"), 6)
	assert_string_contains(b, "[b]A[/b]", "the header row is bold")
	assert_string_contains(b, "x | y", "an escaped bar stays in its cell")
	assert_eq(WikiMarkdown.split_row("| a | b \\| c |"), PackedStringArray(["a", "b | c"]))


func test_comments_and_code_blocks() -> void:
	var b := WikiMarkdown.to_bbcode("<!-- table:x -->\nText\n<!-- /table -->\n\n```bash\ntools/wiki.sh [x]\n```")
	assert_false(b.contains("table:x"), "comments are dropped")
	assert_string_contains(b, "tools/wiki.sh [lb]x[rb]")
	assert_false(b.contains("```"))


func test_slug_like_github() -> void:
	assert_eq(WikiMarkdown.slug("Food and water"), "food-and-water")
	assert_eq(WikiMarkdown.slug("Coin and prices"), "coin-and-prices")
	assert_eq(WikiMarkdown.slug("What's `F` for? (eating)"), "whats-f-for-eating")


func test_resolve_links() -> void:
	assert_eq(WikiPages.resolve("a.md", "#x"), ["a.md", "x"])
	assert_eq(WikiPages.resolve("a.md", "b.md"), ["b.md", ""])
	assert_eq(WikiPages.resolve("a.md", "b.md#y"), ["b.md", "y"])
	assert_eq(WikiPages.resolve("a.md", "https://example.com")[0], "")
	assert_eq(WikiPages.resolve("a.md", "../ROADMAP.md")[0], "", "only wiki pages")


func test_the_wiki_reads_and_every_link_lands() -> void:
	var pages := WikiPages.new()
	var files := pages.files()
	assert_gt(files.size(), 10, "the wiki has pages")
	var listed := {}
	for sec in pages.sections():
		for f: String in sec["pages"]:
			listed[f] = true
	assert_eq(pages.sections()[0]["pages"][0], WikiPages.HOME, "Home first")
	for f in files:
		assert_true(listed.has(f), "%s is in the contents" % f)
		var md := pages.text(f)
		assert_ne(pages.title(f), "", "%s has a title" % f)
		var b := WikiMarkdown.to_bbcode(md)
		assert_eq(b.count("[table="), b.count("[/table]"), "%s: tables close" % f)
		assert_eq(b.count("[ul]"), b.count("[/ul]"), "%s: lists close" % f)
		for target in WikiMarkdown.links(md):
			var to: Array = WikiPages.resolve(f, target)
			assert_true(pages.exists(to[0]), "%s links to a page: %s" % [f, target])
			if to[0] != "" and to[1] != "":
				var slugs := WikiMarkdown.headings(pages.text(to[0])).map(func(h: Dictionary) -> String: return h["slug"])
				assert_true(slugs.has(to[1]), "%s links to a heading: %s" % [f, target])


func test_search() -> void:
	var pages := WikiPages.new()
	assert_eq(pages.search("a"), [] as Array[Dictionary], "one letter finds nothing")
	var found := pages.search("survival")
	assert_gt(found.size(), 0)
	assert_eq(found[0]["file"], "survival.md", "a page's title counts most")
	assert_string_contains(found[0]["snippet"].to_lower(), "survival")
	assert_eq(pages.search("qqqzzzxx"), [] as Array[Dictionary])
