"""Copies the screenshots a UI test run attached into a folder, one PNG per name.

Usage: python3 collect_screenshots.py <exported-attachments-dir> <output-dir> [max-pixels]

The attachments come from `xcrun xcresulttool export attachments`, which writes the
files under generated names plus a manifest.json that maps them to the names the
tests gave them. Runs on macOS (uses `sips` to scale the images down).
"""
import json
import os
import re
import shutil
import subprocess
import sys


def main() -> None:
    source, output = sys.argv[1], sys.argv[2]
    max_pixels = sys.argv[3] if len(sys.argv) > 3 else "1400"
    manifest = os.path.join(source, "manifest.json")
    if not os.path.exists(manifest):
        print("No screenshots this run.")
        return

    found = {}

    def walk(node):
        if isinstance(node, dict):
            name, file = node.get("suggestedHumanReadableName"), node.get("exportedFileName")
            if name and file and file.endswith(".png"):
                found[re.sub(r"_\d+_[0-9A-F-]{36}\.png$", "", name)] = file
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    with open(manifest) as handle:
        walk(json.load(handle))

    os.makedirs(output, exist_ok=True)
    for name, file in sorted(found.items()):
        target = os.path.join(output, f"{name}.png")
        shutil.copyfile(os.path.join(source, file), target)
        subprocess.run(["sips", "-Z", max_pixels, target], check=True, stdout=subprocess.DEVNULL)
        print(target)


if __name__ == "__main__":
    main()
