#!/usr/bin/env python3
"""Миссии: `location = <номер перечисления MissionResource.Location>` → ссылка на ресурс
локации Locations/<id>.tres (LocationResource). Один источник данных о локации.

Запуск из корня проекта: python3 Tools/migrations/migrate_mission_location_to_resource.py
Повторный запуск ничего не меняет.
"""
import os, re

# Порядок прежнего перечисления MissionResource.Location (LOCATION_IDS).
OLD_IDS = ["helheim", "hell", "tunnels", "clouds", "stars", "mountains", "arena", "castle",
           "desert", "depths", "island", "ships", "jungle", "garden", "swamp", "home", "book"]
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def main():
    changed = 0
    for root, _, files in os.walk(os.path.join(ROOT, "Missions")):
        for f in files:
            if not f.endswith(".tres"):
                continue
            p = os.path.join(root, f)
            text = open(p, encoding="utf-8", newline="").read()
            if 'script_class="MissionResource"' not in text:
                continue
            m = re.search(r'^location = (\d+)\r?$', text, re.M)
            if not m:
                continue
            loc_id = OLD_IDS[int(m.group(1))]
            if not os.path.exists(os.path.join(ROOT, "Locations", loc_id + ".tres")):
                raise SystemExit(f"{p}: нет ресурса локации {loc_id}")
            nl = "\r\n" if "\r\n" in text else "\n"
            ext = f'[ext_resource type="Resource" path="res://Locations/{loc_id}.tres" id="loc_{loc_id}"]'
            head, body = text.split("[resource]", 1)
            # ext_resource — перед первой sub_resource (так пишет сам Godot).
            cut = head.find("[sub_resource")
            if cut >= 0:
                head = head[:cut].rstrip("\r\n") + nl + ext + nl + nl + head[cut:]
            else:
                head = head.rstrip("\r\n") + nl + ext + nl + nl
            body = re.sub(r'^location = \d+(\r?)$', f'location = ExtResource("loc_{loc_id}")\\1', body, count=1, flags=re.M)
            open(p, "w", encoding="utf-8", newline="").write(head + "[resource]" + body)
            changed += 1
    print(f"миссий переведено: {changed}")


if __name__ == "__main__":
    main()
