extends RefCounted

## Player text is local to this client. Persist locale codes, never menu indices.
const Messages := preload("res://scripts/i18n/messages.gd")
const DEFAULT := "ko"
const NAMES := {
	"ko": "한국어",
	"en": "English",
	"ja": "日本語",
	"zh_CN": "简体中文",
	"es": "Español",
	"pt_BR": "Português (Brasil)",
	"pt_PT": "Português (Portugal)",
	"fr": "Français",
	"ru": "Русский",
}

static var current := DEFAULT
static var _active: Translation


static func valid_code(value: Variant) -> String:
	if value is String and NAMES.has(value):
		return value
	return DEFAULT


static func apply(value: Variant) -> void:
	var code := valid_code(value)
	if current == code and TranslationServer.get_locale() == TranslationServer.standardize_locale(code):
		return
	if _active != null:
		TranslationServer.remove_translation(_active)
		_active = null
	current = code
	var index := Messages.LOCALES.find(code)
	if index >= 0:
		_active = Translation.new()
		_active.locale = code
		for key: String in Messages.ROWS:
			_active.add_message(key, Messages.ROWS[key][index])
		TranslationServer.add_translation(_active)
	TranslationServer.set_locale(code)


## Labels and buttons use Godot's automatic translation. Translate first for
## formatted strings, custom drawing, text measurement and typewriter effects.
static func t(source: String) -> String:
	if current == DEFAULT or source.is_empty():
		return source
	return TranslationServer.translate(source)
