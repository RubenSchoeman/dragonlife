class_name ContentFiles
extends RefCounted
## Lists resource files in a content folder. Works in exported builds, where
## files appear as `<name>.tres.remap`. A missing folder lists nothing.


## Full paths of the `.tres` files directly inside `dir_path`, sorted.
static func list(dir_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir_path):
		return out
	for file in DirAccess.get_files_at(dir_path):
		var file_name := file.trim_suffix(".remap")
		if file_name.ends_with(".tres"):
			out.append(dir_path.path_join(file_name))
	out.sort()
	return out
