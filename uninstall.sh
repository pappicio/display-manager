#!/opt/bin/sh
set -eu

CONFIG_DIR="${OC_CONFIG_DIR:-/usr/data/opencreator/klipper/config}"
PLUGIN_DATA="${OC_PLUGIN_DATA:?OC_PLUGIN_DATA is not set}"
STARTUP_DIR="/usr/data/opencreator/startup/scripts"
PYTHON="/usr/data/python-hf/bin/python3"

echo "[Display Manager] Removing plugin configuration..."

"$PYTHON" - "$CONFIG_DIR" <<'PY'
import re
import sys
from pathlib import Path

config = Path(sys.argv[1])


BEGIN, END = "# BEGIN display-manager", "# END display-manager"
OURS = r"(gcode_shell_command[ \t]+switch_(grumpy|helix|happy)|gcode_macro[ \t]+SCREEN_(GRUMPY|HELIX|HAPPY))"

def repair(content):
    """Put back a "# BEGIN" line that something else deleted, before our sections that end at "# END"."""
    last = re.search(r"(?m)^%s[ \t]*$" % re.escape(END), content)
    if not last or re.search(r"(?m)^%s[ \t]*$" % re.escape(BEGIN), content):
        return content
    start = last.start()
    for header in reversed(list(re.finditer(r"(?m)^\[([^\]\n]+)\]", content[:start]))):
        if not re.fullmatch(OURS, header.group(1).strip()):
            break
        start = header.start()
    return content[:start] + BEGIN + "\n" + content[start:]


def remove_managed_block(path, begin, end):
    """Remove one marker-delimited block (marker lines matched exactly)."""
    if not path.is_file():
        return
    text = path.read_text()
    if begin == BEGIN:
        text = repair(text)
    starts = list(re.finditer(r"(?m)^%s[ \t]*\n?" % re.escape(begin), text))
    ends = list(re.finditer(r"(?m)^%s[ \t]*\n?" % re.escape(end), text))
    if len(starts) != len(ends) or len(starts) > 1:
        raise SystemExit(f"Invalid markers in {path}; file left untouched")
    if not starts:
        return
    if starts[0].start() > ends[0].start():
        raise SystemExit(f"Invalid marker order in {path}; file left untouched")
    cleaned = text[:starts[0].start()] + text[ends[0].end():]
    cleaned = re.sub(r"\n{3,}", "\n\n", cleaned)
    path.write_text(cleaned)
    print(f"[OK] Removed {begin} block from {path}")


# Display Manager macros live in my-printer.cfg.
remove_managed_block(
    config / "my-printer.cfg",
    "# BEGIN display-manager",
    "# END display-manager",
)

# Remove obsolete oc-macros.cfg includes from every configuration file.
old_include = re.compile(
    r"(?im)^[ \t]*\[include[ \t]+oc-macros\.cfg[ \t]*\]"
    r"(?:[ \t]*#.*)?[ \t]*(?:\n|$)"
)
for cfg_file in config.rglob("*.cfg"):
    if not cfg_file.is_file():
        continue
    content = cfg_file.read_text()
    cleaned = old_include.sub("", content)
    if cleaned != content:
        cfg_file.write_text(cleaned)
        print(f"[OK] Removed obsolete oc-macros.cfg include from {cfg_file}")

# Remove include-marker blocks left by older Display Manager installers.
# Do not remove the shared [include my-printer.cfg] entry from printer.cfg.
for name in ("my-printer.cfg", "printer.base.cfg"):
    remove_managed_block(
        config / name,
        "# BEGIN display-manager include",
        "# END display-manager include",
    )

# The old macro file is obsolete and must not remain on disk.
obsolete = config / "oc-macros.cfg"
if obsolete.is_file() or obsolete.is_symlink():
    obsolete.unlink()
    print(f"[OK] Deleted obsolete file: {obsolete}")

print("[OK] Display Manager macros removed.")
print("[OK] Shared [include my-printer.cfg] in printer.cfg preserved.")
PY

echo "[Display Manager] Restoring original startup scripts..."

LEGACY_DIR="$PLUGIN_DATA/legacy-startup"

for FILE in 40-grumpyscreen.sh 41-helixscreen.sh; do
    BACKUP="$LEGACY_DIR/$FILE"

    if [ -f "$BACKUP" ]; then
        mkdir -p "$STARTUP_DIR"

        if [ ! -e "$STARTUP_DIR/$FILE" ]; then
            cp -p "$BACKUP" "$STARTUP_DIR/$FILE"
            rm -f "$BACKUP"
            echo "[OK] Restored $FILE"
        else
            echo "[SKIP] $FILE already exists; backup preserved."
        fi
    fi
done

echo "[Display Manager] Uninstallation completed."
