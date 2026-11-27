class_name WikiMarkdown
extends RefCounted
## Turns a page of the player wiki (the Markdown in docs/wiki/) into BBCode for
## a RichTextLabel: headings, paragraphs, bold, italics, inline code, links,
## bullet and numbered lists (nested), tables and code blocks: the part of
## Markdown the wiki uses. A link becomes [url=<target as written>]; the wiki
## screen follows it. HTML comments (the generated-table markers) are dropped.
## Plain rules, no scene tree. See docs/design/menus.md, "Wiki".

const HEADING_SIZES: Array[int] = [0, 28, 22, 18, 17, 16, 16]
const HEADING_COLOR := "#f2a050"
const CODE_COLOR := "#ffd9a8"
const LINK_COLOR := "#8cc8ff"
const HEAD_BG := "#ffffff26"
const ROW_BG := "#ffffff0a"
const ROW_BG_ALT := "#ffffff14"
const CELL_PADDING := "8,4,8,4"

static var _re_heading := RegEx.create_from_string("^(#{1,6})\\s+(.*?)\\s*#*\\s*$")
static var _re_list := RegEx.create_from_string("^(\\s*)([-*+]|\\d+[.)])\\s+(.*)$")
static var _re_rule := RegEx.create_from_string("^\\|?\\s*:?-{2,}:?\\s*(\\|\\s*:?-{2,}:?\\s*)*\\|?\\s*$")
static var _re_link := RegEx.create_from_string("\\[([^\\]]*)\\]\\(([^)]*)\\)")
static var _re_slug_drop := RegEx.create_from_string("[^\\p{L}\\p{N} _-]")
static var _re_hr := RegEx.create_from_string("^\\s*([-*_])(\\s*\\1){2,}\\s*$")


## The page as BBCode.
static func to_bbcode(md: String) -> String:
	var lines := _lines(md)
	var blocks: PackedStringArray = []
	var para: PackedStringArray = []
	var i := 0
	while i < lines.size():
		var line := lines[i]
		if line.strip_edges() == "":
			_flush(blocks, para)
			i += 1
			continue
		if line.strip_edges().begins_with("```"):
			_flush(blocks, para)
			var code: PackedStringArray = []
			i += 1
			while i < lines.size() and not lines[i].strip_edges().begins_with("```"):
				code.append(lines[i])
				i += 1
			i += 1
			blocks.append("[indent][code][color=%s]%s[/color][/code][/indent]" % [CODE_COLOR, escape("\n".join(code))])
			continue
		var h := _re_heading.search(line)
		if h != null:
			_flush(blocks, para)
			var level := h.get_string(1).length()
			blocks.append("[font_size=%d][color=%s][b]%s[/b][/color][/font_size]" % [HEADING_SIZES[level], HEADING_COLOR, inline(h.get_string(2))])
			i += 1
			continue
		if _re_hr.search(line) != null and para.is_empty():
			blocks.append("[color=#ffffff40]%s[/color]" % "―".repeat(40))
			i += 1
			continue
		if line.strip_edges().begins_with("|") and i + 1 < lines.size() and _re_rule.search(lines[i + 1].strip_edges()) != null:
			_flush(blocks, para)
			var rows: Array = [split_row(line)]
			i += 2
			while i < lines.size() and lines[i].strip_edges().begins_with("|"):
				rows.append(split_row(lines[i]))
				i += 1
			blocks.append(_table(rows))
			continue
		if _re_list.search(line) != null:
			_flush(blocks, para)
			var items: Array = []  # [indent, ordered, text]
			while i < lines.size():
				var m := _re_list.search(lines[i])
				if m != null:
					var marker := m.get_string(2)
					items.append([m.get_string(1).replace("\t", "    ").length(), marker[0].is_valid_int(), m.get_string(3)])
				elif lines[i].strip_edges() != "" and (lines[i].begins_with(" ") or lines[i].begins_with("\t")) and not items.is_empty():
					items[-1][2] += " " + lines[i].strip_edges()
				else:
					break
				i += 1
			blocks.append(_list(items))
			continue
		para.append(line.strip_edges())
		i += 1
	_flush(blocks, para)
	return "\n\n".join(blocks)


## Inline Markdown (bold, italics, `code`, [links](target), \escapes) as BBCode.
static func inline(s: String) -> String:
	var out := ""
	var bold := false
	var italic := false
	var i := 0
	var n := s.length()
	while i < n:
		var c := s[i]
		if c == "\\" and i + 1 < n and "\\`*_[]|#()!-.+<>{}".contains(s[i + 1]):
			out += escape(s[i + 1])
			i += 2
			continue
		if c == "`":
			var j := s.find("`", i + 1)
			if j > i:
				out += "[code][color=%s]%s[/color][/code]" % [CODE_COLOR, escape(s.substr(i + 1, j - i - 1))]
				i = j + 1
				continue
		if c == "*" and i + 1 < n and s[i + 1] == "*":
			out += "[/b]" if bold else "[b]"
			bold = not bold
			i += 2
			continue
		if c == "*":
			var opens := not italic and i + 1 < n and s[i + 1] != " "
			var closes := italic and i > 0 and s[i - 1] != " "
			if opens or closes:
				out += "[/i]" if italic else "[i]"
				italic = not italic
				i += 1
				continue
		if c == "[":
			var m := _re_link.search(s, i)
			if m != null and m.get_start() == i:
				out += "[url=%s][color=%s]%s[/color][/url]" % [m.get_string(2).strip_edges().replace("]", ""), LINK_COLOR, inline(m.get_string(1))]
				i = m.get_end()
				continue
		if c == "<" and s.substr(i, 4) == "<!--":
			var e := s.find("-->", i)
			i = n if e < 0 else e + 3
			continue
		out += escape(c)
		i += 1
	if italic:
		out += "[/i]"
	if bold:
		out += "[/b]"
	return out


## Square brackets made safe for BBCode.
static func escape(s: String) -> String:
	return s.replace("[", "\u0001").replace("]", "[rb]").replace("\u0001", "[lb]")


## Text without Markdown marks (for titles, headings and search).
static func plain(s: String) -> String:
	var t := _re_link.sub(s, "$1", true)
	for mark in ["**", "`", "\\"]:
		t = t.replace(mark, "")
	var out := ""
	for k in t.length():
		var c := t[k]
		if c == "*" and ((k + 1 < t.length() and t[k + 1] != " ") or (k > 0 and t[k - 1] != " ")):
			continue
		out += c
	return out


## A heading's anchor, as GitHub makes it: "Food and water" -> "food-and-water".
static func slug(heading: String) -> String:
	return _re_slug_drop.sub(plain(heading).strip_edges().to_lower(), "", true).replace(" ", "-")


## The page's headings in order: {level, text (plain), slug}.
static func headings(md: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fence := false
	for line in _lines(md):
		if line.strip_edges().begins_with("```"):
			fence = not fence
			continue
		var h := _re_heading.search(line) if not fence else null
		if h != null:
			out.append({"level": h.get_string(1).length(), "text": plain(h.get_string(2)), "slug": slug(h.get_string(2))})
	return out


## The page's title: its first heading, or "".
static func title(md: String) -> String:
	var hs := headings(md)
	return hs[0]["text"] if not hs.is_empty() else ""


## Every link target on the page, in order.
static func links(md: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for m in _re_link.search_all(md):
		out.append(m.get_string(2).strip_edges())
	return out


## The cells of a table row "| a | b \| c |" -> ["a", "b | c"].
static func split_row(line: String) -> PackedStringArray:
	var t := line.strip_edges().replace("\\|", "\u0002")
	if t.begins_with("|"):
		t = t.substr(1)
	if t.ends_with("|"):
		t = t.substr(0, t.length() - 1)
	var cells: PackedStringArray = []
	for c in t.split("|"):
		cells.append(c.strip_edges().replace("\u0002", "|"))
	return cells


## The page without HTML comments, split into lines.
static func _lines(md: String) -> PackedStringArray:
	var t := md.replace("\r", "")
	var start := t.find("<!--")
	while start >= 0:
		var e := t.find("-->", start)
		if e < 0:
			t = t.substr(0, start)
			break
		t = t.substr(0, start) + t.substr(e + 3)
		start = t.find("<!--", start)
	return t.split("\n")


static func _flush(blocks: PackedStringArray, para: PackedStringArray) -> void:
	if para.is_empty():
		return
	blocks.append(inline(" ".join(para)))
	para.clear()


static func _table(rows: Array) -> String:
	var cols := 0
	for r: PackedStringArray in rows:
		cols = maxi(cols, r.size())
	var out := "[table=%d]" % cols
	for ri in rows.size():
		var r: PackedStringArray = rows[ri]
		var bg := HEAD_BG if ri == 0 else (ROW_BG if ri % 2 == 1 else ROW_BG_ALT)
		for ci in cols:
			var text := inline(r[ci]) if ci < r.size() else ""
			if ri == 0:
				text = "[b]%s[/b]" % text
			out += "[cell bg=%s padding=%s]%s[/cell]" % [bg, CELL_PADDING, text]
	return out + "[/table]"


## Nested lists from [indent, ordered, text] items.
static func _list(items: Array) -> String:
	var out := ""
	var stack: Array = []  # [indent, tag]
	for it: Array in items:
		var indent: int = it[0]
		var tag := "ol type=1" if it[1] else "ul"
		while not stack.is_empty() and indent < stack[-1][0]:
			out += "[/%s]" % stack.pop_back()[1].split(" ")[0]
		if stack.is_empty() or indent > stack[-1][0]:
			out += "[%s]" % tag
			stack.append([indent, tag])
		else:
			out += "\n"
		out += inline(it[2])
	while not stack.is_empty():
		out += "[/%s]" % stack.pop_back()[1].split(" ")[0]
	return out
