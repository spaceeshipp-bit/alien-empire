extends RefCounted
## Small saves on this phone, one JSON object each, until the server keeps them
## (M4). A missing or damaged file reads as empty. A new save is written beside
## the old one and renamed into place, so a phone that dies halfway keeps the old one.


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		push_warning("save: %s can't be read; starting over" % path)
		return {}
	return parser.data


## Returns "" or what went wrong.
static func write(path: String, data: Dictionary) -> String:
	var file := FileAccess.open(path + ".new", FileAccess.WRITE)
	if file == null:
		return error_string(FileAccess.get_open_error())
	file.store_string(JSON.stringify(data))
	file.close()
	var renamed: int = DirAccess.rename_absolute(path + ".new", path)
	return "" if renamed == OK else error_string(renamed)
