"""Чтение текстовых полей из .tres/.tscn (Godot 4, text format)."""
import re

CYR = re.compile(r'[А-Яа-яЁё]')
# Поля ресурсов, которые игрок видит на экране.
TEXT_FIELDS = {
    "result_text", "body_text", "text", "description", "choice_text", "speaker_name",
    "name", "scene_title", "unit_name", "mission_name", "role_description", "item_name",
    "stat_label", "spell_name", "title", "extra_effect_description", "dialogue_name",
    "location_name", "tooltip_text", "placeholder_text",
    # исходные имена (вычисляемые unit_name/name/item_name/spell_name в .tres не хранятся)
    "unit_name_ru", "name_ru", "item_name_ru", "spell_name_ru",
}
_FIELD = re.compile(r'^([A-Za-z_][\w/]*)\s*=\s*"', re.M)


def unescape(s):
    out = []
    i = 0
    while i < len(s):
        c = s[i]
        if c == '\\' and i + 1 < len(s):
            n = s[i + 1]
            out.append({'n': '\n', 't': '\t', '"': '"', '\\': '\\', 'r': '\r'}.get(n, '\\' + n))
            i += 2
        else:
            out.append(c)
            i += 1
    return ''.join(out)


def iter_fields(text):
    """(field, value, section_header) для каждого строкового поля."""
    section = ''
    pos = 0
    for m in _FIELD.finditer(text):
        # заголовок секции, в которой стоит поле
        hdr = text.rfind('\n[', 0, m.start())
        if hdr >= 0:
            section = text[hdr + 1: text.find(']', hdr) + 1]
        i = m.end()
        buf = []
        while i < len(text):
            c = text[i]
            if c == '\\':
                buf.append(text[i:i + 2]); i += 2; continue
            if c == '"':
                break
            buf.append(c); i += 1
        yield m.group(1), unescape(''.join(buf)), section
