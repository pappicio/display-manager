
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

def remove(path, begin, end):
    if not path.is_file():
        return
    text = path.read_text()
    a = list(re.finditer(r"(?m)^%s[ \t]*$" % re.escape(begin), text))
    b = list(re.finditer(r"(?m)^%s[ \t]*$" % re.escape(end), text))
    if len(a) != len(b) or len(a) > 1 or (a and a[0].start() > b[0].start()):
        raise SystemExit(f"Invalid markers in {path}; file left untouched")
    if a:
        path.write_text(text[:a[0].start()] + text[b[0].end():].lstrip("\n"))

remove(config / "my-printer.cfg", "# BEGIN display-manager", "# END display-manager")

# Leftovers of older versions.
remove(config / "oc-macros.cfg", "# BEGIN display-manager", "# END display-manager")
for name in ("my-printer.cfg", "printer.base.cfg"):
    remove(config / name, "# BEGIN display-manager include", "# END display-manager include")

# Do not remove [include my-printer.cfg] from printer.cfg:
# it is shared by other plugins and user configuration.

print("[Display Manager] Own macros and include removed.")
print("[Display Manager] Shared configuration preserved.")
PY

echo "[Display Manager] Restoring original startup scripts..."

LEGACY_DIR="$PLUGIN_DATA/legacy-startup"
mkdir -p "$STARTUP_DIR"

for FILE in 40-grumpyscreen.sh 41-helixscreen.sh; do
    BACKUP="$LEGACY_DIR/$FILE"

    if [ -f "$BACKUP" ]; then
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
