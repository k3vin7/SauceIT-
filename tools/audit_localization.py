"""Run from any folder with Python 3.10+ to check player text and placeholders."""
import ast
import collections
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TABLE = "scripts/i18n/messages.gd"
KOREAN = re.compile(r"[가-힣ㄱ-ㅎㅏ-ㅣ]")
TOKENS = re.compile(r'''#[^\n]*|"""(?:\\.|[^\\])*?"""|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*' '''.strip())
SCENE = re.compile(r'^(?:text|room_name|placeholder_text|tooltip_text|accessibility_name|accessibility_description|title|dialog_text|tabs/\d+/title|popup/item_\d+/text) = "((?:[^"\\]|\\.)*)"', re.M)
# Also flag a new English literal at a display site. Ignore internal node names,
# player numbers, units and the standalone developer scale measurement scenes.
DISPLAY_SITE = re.compile(
    r"(?:^|\.)\s*(?:text|tooltip_text|placeholder_text|accessibility_name|accessibility_description|dialog_text)\s*=\s*$"
    r"|\b(?:_?(?:add_)?(?:sign|button|eyebrow|label|board)|_panel_label|set_(?:text|dialogue|title)"
    r"|add_item|tr|L10n\.t|Language\.t)\(\s*$"
    r"|draw_(?:multiline_)?string\([^,]+,[^)]*?\)\s*,\s*$"
)
NON_GAME = {"scripts/scale_test_base.gd", "test_scale_180.tscn", "test_scale_227.tscn"}
SYMBOLS = {"%d m", "P%d"}
FORMAT = re.compile(r"%(?:[0+-]?\d*(?:\.\d+)?[dsifxX]|%)")
SHORTCUT = re.compile(r"(?<![A-Za-z])(?:WASD|F[1-9]\d?|\[[A-Z0-9]\])(?![a-zA-Z])")
KEY_NAMES = {
    "Space": ("Espacio", "Espaço", "Espace", "空格", "Пробел"),
    "Esc": ("Échap",), "Enter": ("Intro", "Entrée", "回车"),
    "Tab": (), "Shift": (), "Ctrl": (), "Q": (), "E": (), "IP": (), "UDP": (),
}
STAT = re.compile(r"[+\-−]?\d+(?:[.,]\d+)?\s*[%％]")
ACTION = re.compile(r"\{[a-zA-Z_0-9]+\}")
DIRECTION = re.compile(r"[←→↑↓↗↘↖↙◀▶]")
# Korean-only grammatical particles. The other languages translate the whole
# phrase without attaching a postposition to the item name.
INTERNAL = {"과", "와", "이랑", "랑"}


def read(name):
    with open(os.path.join(ROOT, name), encoding="utf-8-sig") as source:
        return source.read()


def scripts():
    for folder in ("scripts", "maps", "assets"):
        for directory, _, names in os.walk(os.path.join(ROOT, folder)):
            for name in sorted(names):
                path = os.path.relpath(os.path.join(directory, name), ROOT).replace(os.sep, "/")
                if path != TABLE and name.endswith((".gd", ".tscn", ".tres")):
                    yield path
    for name in os.listdir(ROOT):
        if name.endswith((".tscn", ".gd", ".tres")):
            yield name


def occurrences():
    for name in scripts():
        if name in NON_GAME or name == "scripts/i18n/language.gd":
            continue
        text = read(name)
        script = name.endswith(".gd")
        previous = 0
        line = 1
        for token in (TOKENS if script else SCENE).finditer(text):
            if script and token[0].startswith("#"):
                continue
            if not KOREAN.search(token[0]):
                if script and not DISPLAY_SITE.search(text[text.rfind("\n", 0, token.start()) + 1:token.start()]):
                    continue
            key = ast.literal_eval(token[0]) if script else token[1].replace("\\n", "\n")
            if not KOREAN.search(key) and not re.search("[a-zA-Z]", FORMAT.sub("", key)):
                continue
            line += text.count("\n", previous, token.start())
            previous = token.start()
            if key not in INTERNAL and key not in SYMBOLS:
                yield name, line, key


def missing_key_name(key, value):
    # "Enter" and "E" may be ordinary words in a translation. Only require
    # these tokens when there is a corresponding shortcut in the source.
    def count(name, text):
        return len(re.findall(rf"(?<![A-Za-z]){name}(?![A-Za-z])", text))
    for name, aliases in KEY_NAMES.items():
        if name in key and count(name, key) > sum(count(word, value) for word in (name, *aliases)):
            return True
    return False


def percentages(text):
    return sorted(s.replace("−", "-").replace(",", ".").replace("％", "%").replace(" ", "")
                  for s in STAT.findall(FORMAT.sub("", text)))


def check_sources(errors):
    # These identifiers are deliberately not translated on disk or on the wire.
    fair = read("scripts/texas_fair.gd")
    baked = read("assets/props/Stage3_TexasFair/Stage3_TexasFair_paint.tres")
    menus = re.search(r"^menu_names = PackedStringArray\((.*)\)", baked, re.M)
    if menus is None:
        errors.append("No Texas vendor names found in stage data")
    else:
        captions = fair.split("const MENU_CAPTIONS := {", 1)[-1].split("}", 1)[0]
        for name in json.loads("[" + menus[1] + "]"):
            if not re.search(rf'"{re.escape(name)}":\s*"[^"]*[가-힣]', captions):
                errors.append(f"Missing Texas menu caption for {name!r}")
    net = read("scripts/net_game.gd")
    statuses = net.split("const STATUS_TEXT := {", 1)[-1].split("}", 1)[0]
    for source in set(re.findall(r'\b_set_status\(\s*"([^"]+)"', net)):
        if not re.search(rf'"{re.escape(source)}":\s*"[^"]*[가-힣]', statuses):
            errors.append(f"Missing network status caption for {source!r}")


def check_equipment(rows, locales, errors):
    """Aiming tips must not refer to another nozzle. Allow grammatical inflections."""
    source = read("scripts/sauce_parts.gd")
    catalog_text = source.split("const CATALOG := [", 1)[-1].split("\n]", 1)[0]
    parts = re.findall(r'^\s*\["([^"]+)"', catalog_text, re.M)
    if not parts:
        errors.append("No equipment names found in SauceParts.CATALOG")
        return
    for column, locale in enumerate(locales):
        names = {part: rows[part][column].casefold() for part in parts if part in rows
                 and len(rows[part]) > column and isinstance(rows[part][column], str)}
        if len(set(names.values())) != len(names):
            errors.append(f"{locale} different equipment has the same name")
        for key, values in rows.items():
            if len(values) <= column or not isinstance(values[column], str):
                continue
            for part, name in names.items():
                if part == key or part not in key or name in values[column].casefold():
                    continue
                for other, alias in names.items():
                    if other not in key and alias and alias in values[column].casefold():
                        errors.append(f"{locale} wrong equipment {other!r} instead of {part!r}: {key!r}")


def catalog(errors):
    table = read(TABLE)
    locales = json.loads(re.search(r"^const LOCALES := (.+)$", table, re.M)[1])
    names = re.findall(r'^\s*"([a-z]{2}(?:_[A-Z]{2})?)": "', read("scripts/i18n/language.gd"), re.M)
    if ["ko"] + locales != names or len(set(names)) != len(names):
        errors.append("Language selector and catalog columns disagree")
    rows = {}
    for line, raw in enumerate(table.splitlines(), 1):
        if not raw.strip().startswith('"'):
            continue
        key, values = next(iter(json.loads("{" + raw.strip().removesuffix(",") + "}").items()))
        if key in rows:
            errors.append(f"{TABLE}:{line} duplicate {key!r}")
        rows[key] = values
        if len(values) != len(locales):
            errors.append(f"{TABLE}:{line} wrong number of translations for {key!r}")
        for code, value in zip(locales, values):
            why = None
            if not isinstance(value, str) or not value.strip() or value.strip() in ("TODO", "=", "?"):
                why = "empty or placeholder"
            elif KOREAN.search(value) or "\ufffd" in value:
                why = "untranslated or broken text"
            elif FORMAT.findall(value) != FORMAT.findall(key):
                why = "format mismatch"
            elif sorted(SHORTCUT.findall(value)) != sorted(SHORTCUT.findall(key)) or missing_key_name(key, value):
                why = "shortcut mismatch"
            elif percentages(key) and percentages(value) != percentages(key):
                why = "percentage mismatch"
            elif sorted(ACTION.findall(value)) != sorted(ACTION.findall(key)):
                why = "action mismatch"
            elif DIRECTION.findall(value) != DIRECTION.findall(key):
                why = "direction mismatch"
            elif value.count("\n") != key.count("\n"):
                why = "line break mismatch"
            if why:
                errors.append(f"{TABLE}:{line} {code} {why}: {key!r} -> {value!r}")
    return rows, locales


def main():
    errors = []
    rows, locales = catalog(errors)
    check_sources(errors)
    check_equipment(rows, locales, errors)
    seen = collections.Counter()
    for path, line, key in occurrences():
        seen[key] += 1
        if key not in rows and seen[key] == 1:
            errors.append(f"{path}:{line} missing: {key!r}")
    for message in errors:
        print(message)
    print(f"{len(rows)} keys, {len(locales)} target languages, {sum(seen.values())} source occurrences, "
          f"{len(set(seen) - rows.keys())} untranslated keys, {len(errors)} errors")
    return int(bool(errors))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main())
