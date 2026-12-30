class_name Prefs
## The player's settings, in one small file on this computer. Tests never read or change it.

const FILE := "user://settings.cfg"

static var _file: ConfigFile

static func _open() -> ConfigFile:
	if not _file:
		_file = ConfigFile.new()
		if not testing():
			_file.load(FILE)
	return _file

static func testing() -> bool:
	return Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--test="))

static func read(section: String, key: String, other: Variant) -> Variant:
	var v: Variant = _open().get_value(section, key, other)
	return v if typeof(v) == typeof(other) else other      # somebody wrote nonsense into the file

static func write(section: String, key: String, value: Variant) -> void:
	_open().set_value(section, key, value)
	if not testing():
		_file.save(FILE)
