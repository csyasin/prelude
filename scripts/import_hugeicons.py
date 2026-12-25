"""Import a local Iconify json/hugeicons.json. No network access during builds."""
import json
import re
import sys
from pathlib import Path
from xml.etree import ElementTree

source = json.loads(Path(sys.argv[1]).read_text())
if source["prefix"] != "hugeicons" or source["info"]["license"]["spdx"] != "MIT":
    raise ValueError("Expected Hugeicons Free (MIT)")
icons = {}
for name, entry in sorted(source["icons"].items()):
    if entry.get("hidden"):
        continue
    if not re.fullmatch(r"[a-z0-9-]+", name) or len(name.replace("-", "")) > 64:
        raise ValueError(name)
    if any(entry.get(k, source[k]) != 24 for k in ("width", "height")):
        raise ValueError(name)
    body = entry["body"].replace("currentColor", "#000").replace('stroke-width="1.5"', 'stroke-width="1.8"')
    # Only bundled vector shapes and local references are needed by this set.
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">{body}</svg>'
    for node in ElementTree.fromstring(svg).iter():
        if node.tag.split("}")[-1] not in {"svg", "g", "path", "circle", "rect", "ellipse", "defs", "use"}:
            raise ValueError(name)
        for attr, value in node.attrib.items():
            if attr.startswith("on") or "url(" in value or (attr.endswith("href") and not value.startswith("#")):
                raise ValueError(name)
    icons[name] = body
if len(icons) != source["info"]["total"]:
    raise ValueError("Unexpected catalog size")
target = Path(__file__).resolve().parents[1] / "Sources/PreludeCore/Resources/hugeicons.json"
target.parent.mkdir(exist_ok=True)
target.write_text(json.dumps(icons, indent=2) + "\n")
print(f"Imported {len(icons)} icons")
