
#!/opt/bin/sh
set -eu

# Other side (SoC / SBC), mDNS, API Server and Mode Monitor: asks, and installs only what is missing. Never fatal.
sh "$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/scripts/oc-peer.sh" soc "${1:-}" || true

# opencreator-mdns provides opencreatorsoc.local / opencreatorsbc.local.
# New install: required. Update of an installed plugin: only a warning.
PLUGINS_DIR="$(dirname -- "${OC_PLUGIN_DIR:-/usr/data/opencreator/plugins/this}")"
if [ ! -f "$PLUGINS_DIR/opencreator-mdns/opencreator-plugin.json" ]; then
    if [ "${1:-}" = "--update" ]; then
        echo "WARNING: opencreator-mdns is not installed. Install it with:"
        echo "  oc-plugin install https://github.com/pappicio/opencreator-mdns"
    else
        echo "ERROR: opencreator-mdns is required. Install it first, then retry:"
        echo "  oc-plugin install https://github.com/pappicio/opencreator-mdns"
        exit 1
    fi
fi

PLUGIN_DIR="${OC_PLUGIN_DIR:-$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)}"
PLUGIN_DATA="${OC_PLUGIN_DATA:?OC_PLUGIN_DATA is not set}"
CONFIG_DIR="${OC_CONFIG_DIR:-/usr/data/opencreator/klipper/config}"
PYTHON="/usr/data/python-hf/bin/python3"

GRUMPY_DIR="/usr/data/grumpyscreen"
GRUMPY_BIN="$GRUMPY_DIR/grumpyscreen"

HELIX_DIR="/usr/data/helixscreen"
HELIX_BIN="$HELIX_DIR/bin/helix-screen"
HELIX_URL="https://github.com/prestonbrown/helixscreen/releases/download/v1.1.0-rc.4/helixscreen-k1-v1.1.0-rc.4.tar.gz"

SOURCE="$PLUGIN_DIR/scripts/display-manager.run"
SUPERVISOR_SOURCE="$PLUGIN_DIR/scripts/display-manager-supervisor"

LEGACY_DIR="/usr/data/opencreator/startup/scripts"
LEGACY_BACKUP_DIR="$PLUGIN_DATA/legacy-startup"

SHARED_SCRIPTS="/usr/data/opencreator/scripts"

HAPPY_BIN="/usr/data/happyscreen/happyscreen"
SWITCHSCREEN="/usr/data/opencreator/startup/commands/oc-switchscreen"

echo
echo "========== DISPLAY MANAGER INSTALLER =========="

# Validate native plugin files.
for FILE in "$SOURCE" "$SUPERVISOR_SOURCE" "$PLUGIN_DIR/scripts/display-manager-supervisor.sh" "$PLUGIN_DIR/scripts/restore-startup.sh"; do
    if [ ! -f "$FILE" ]; then
        echo "[ERROR] Missing $FILE"
        [ "$FILE" = "$SUPERVISOR_SOURCE" ] && echo "        Build it with 'make' (see README) and copy it into scripts/."
        exit 1
    fi
done
chmod 755 "$PLUGIN_DIR/scripts/display-manager-supervisor.sh"

[ -x "$PYTHON" ] || {
    echo "[ERROR] Python interpreter not found: $PYTHON"
    exit 1
}

echo "[OK] Native plugin files verified."

echo
echo "========== OPENCREATOR SCREEN SCRIPTS =========="

# Older versions moved the screens' startup scripts away; oc-switchscreen needs them.
OC_PLUGIN_DIR="$PLUGIN_DIR" OC_PLUGIN_DATA="$PLUGIN_DATA" sh "$PLUGIN_DIR/scripts/restore-startup.sh"

# Every switch goes through oc-switchscreen (with HappyScreen support).
if grep -q 'happyscreen' "$SWITCHSCREEN" 2>/dev/null; then
    echo "[OK] oc-switchscreen: $SWITCHSCREEN"
elif [ "${1:-}" = "--update" ]; then
    echo "[WARNING] oc-switchscreen is missing or too old: update OpenCreator."
    echo "          Until then the current screen works, but it cannot be switched."
else
    echo "[ERROR] oc-switchscreen is missing or too old. Update OpenCreator, then retry."
    exit 1
fi

echo
echo "========== GRUMPYSCREEN =========="

if [ -f "$GRUMPY_BIN" ]; then
    echo "[OK] GrumpyScreen already exists: $GRUMPY_BIN"
else
    echo "[MISSING] GrumpyScreen not found."
    echo "[DOWNLOAD] Searching latest stable MIPS/K1 release..."

    "$PYTHON" - "$GRUMPY_DIR" <<'PY'
import json
import shutil
import sys
import tarfile
import tempfile
import urllib.request
import zipfile
from pathlib import Path

dest = Path(sys.argv[1])
api = "https://api.github.com/repos/FlashForge-C5-Modding-Group/grumpyscreen/releases/latest"
headers = {"User-Agent": "OpenCreator-DisplayManager"}

def get(url):
    return urllib.request.urlopen(
        urllib.request.Request(url, headers=headers), timeout=90
    )

with get(api) as response:
    release = json.load(response)

print("[INFO] Release:", release.get("tag_name"))

assets = release.get("assets", [])
candidates = [
    a for a in assets
    if any(x in a["name"].lower() for x in ("mips", "mipsel", "xburst", "k1"))
    and a["name"].lower().endswith((".tar.gz", ".tgz", ".tar", ".zip"))
]

if len(candidates) != 1:
    print("[ERROR] Expected exactly one MIPS/K1 archive.")
    for asset in assets:
        print("  " + asset["name"])
    sys.exit(1)

asset = candidates[0]
print("[DOWNLOAD]", asset["name"])

with tempfile.TemporaryDirectory(prefix="grumpy-") as tmp:
    archive = Path(tmp) / asset["name"]

    with get(asset["browser_download_url"]) as response, archive.open("wb") as out:
        shutil.copyfileobj(response, out)

    extracted = Path(tmp) / "extract"
    extracted.mkdir()

    if zipfile.is_zipfile(archive):
        with zipfile.ZipFile(archive) as z:
            for name in z.namelist():
                p = Path(name)
                if p.is_absolute() or ".." in p.parts:
                    raise SystemExit("[ERROR] Unsafe archive path")
            z.extractall(extracted)

    elif tarfile.is_tarfile(archive):
        with tarfile.open(archive) as t:
            for member in t.getmembers():
                p = Path(member.name)
                if p.is_absolute() or ".." in p.parts:
                    raise SystemExit("[ERROR] Unsafe archive path")
            t.extractall(extracted)
    else:
        raise SystemExit("[ERROR] Unsupported archive format")

    binaries = list(extracted.rglob("grumpyscreen"))
    if not binaries:
        raise SystemExit("[ERROR] grumpyscreen binary not found")

    source_dir = binaries[0].parent
    dest.mkdir(parents=True, exist_ok=True)

    for item in source_dir.iterdir():
        target = dest / item.name
        if item.is_dir():
            shutil.copytree(item, target, dirs_exist_ok=True)
        else:
            shutil.copy2(item, target)

    installed = dest / "grumpyscreen"
    if not installed.is_file():
        raise SystemExit("[ERROR] GrumpyScreen installation failed")

    installed.chmod(installed.stat().st_mode | 0o111)
    print("[OK] GrumpyScreen installed.")
PY
fi

if [ ! -f "$GRUMPY_BIN" ]; then
    echo "[ERROR] GrumpyScreen verification failed."
    exit 1
fi

echo "[OK] GrumpyScreen verified."

echo
echo "========== HELIXSCREEN =========="

if [ -f "$HELIX_BIN" ]; then
    echo "[OK] HelixScreen already exists: $HELIX_BIN"
else
    echo "[MISSING] HelixScreen not found."
    echo "[DOWNLOAD] Downloading HelixScreen v1.1.0-rc.4..."

    ARCHIVE="/tmp/helixscreen-k1-v1.1.0-rc.4.tar.gz"
    EXTRACT="/tmp/helixscreen-k1-extract"

    rm -rf "$EXTRACT"
    mkdir -p "$EXTRACT"

    curl -fL --retry 2 --progress-bar "$HELIX_URL" -o "$ARCHIVE"

    echo "[EXTRACT] Extracting HelixScreen package..."
    tar -xzf "$ARCHIVE" -C "$EXTRACT"

    PACKAGE_DIR="$EXTRACT/helixscreen"

    if [ ! -d "$PACKAGE_DIR" ]; then
        echo "[ERROR] HelixScreen directory not found in package."
        exit 1
    fi

    mkdir -p "$HELIX_DIR"
    cp -a "$PACKAGE_DIR/." "$HELIX_DIR/"

    if [ ! -f "$HELIX_BIN" ]; then
        echo "[ERROR] HelixScreen binary not found: $HELIX_BIN"
        exit 1
    fi

    find "$HELIX_DIR/bin" -type f -exec chmod 755 {} \;

    rm -rf "$EXTRACT" "$ARCHIVE"

    echo "[OK] HelixScreen installed successfully."
fi

if [ ! -f "$HELIX_BIN" ]; then
    echo "[ERROR] HelixScreen verification failed: $HELIX_BIN"
    exit 1
fi

echo "[OK] HelixScreen verified."

echo
echo "========== HAPPYSCREEN =========="

if [ -f "$HAPPY_BIN" ]; then
    echo "[OK] HappyScreen already exists: $HAPPY_BIN"
else
    echo "[INFO] HappyScreen is not installed: oc-switchscreen downloads it at the first switch."
fi

echo
echo "========== KLIPPER CONFIGURATION =========="

"$PYTHON" - "$CONFIG_DIR" <<'PY'
import re
import sys
from pathlib import Path

config = Path(sys.argv[1])
printer = config / "printer.cfg"
my_printer = config / "my-printer.cfg"

begin = "# BEGIN display-manager"
end = "# END display-manager"

block = """# BEGIN display-manager
[gcode_shell_command switch_grumpy]
command: sh -c "echo grumpy > /usr/data/opencreator/screen"
timeout: 5.
verbose: False

[gcode_shell_command switch_helix]
command: sh -c "echo helix > /usr/data/opencreator/screen"
timeout: 5.
verbose: False

[gcode_shell_command switch_happy]
command: sh -c "echo happy > /usr/data/opencreator/screen"
timeout: 5.
verbose: False

[gcode_macro SCREEN_GRUMPY]
description: Switch to GrumpyScreen
gcode:
    RUN_SHELL_COMMAND CMD=switch_grumpy

[gcode_macro SCREEN_HELIX]
description: Switch to HelixScreen
gcode:
    RUN_SHELL_COMMAND CMD=switch_helix

[gcode_macro SCREEN_HAPPY]
description: Switch to HappyScreen
gcode:
    RUN_SHELL_COMMAND CMD=switch_happy
# END display-manager"""

def read(path):
    return path.read_text() if path.is_file() else ""

OURS = r"(gcode_shell_command[ \t]+switch_(grumpy|helix|happy)|gcode_macro[ \t]+SCREEN_(GRUMPY|HELIX|HAPPY))"

def repair(content):
    """Put back a "# BEGIN" line that something else deleted, before our sections that end at "# END"."""
    last = re.search(r"(?m)^%s[ \t]*$" % re.escape(end), content)
    if not last or re.search(r"(?m)^%s[ \t]*$" % re.escape(begin), content):
        return content
    start = last.start()
    for header in reversed(list(re.finditer(r"(?m)^\[([^\]\n]+)\]", content[:start]))):
        if not re.fullmatch(OURS, header.group(1).strip()):
            break
        start = header.start()
    return content[:start] + begin + "\n" + content[start:]

def find_block(content, path):
    starts = list(re.finditer(r"(?m)^%s[ \t]*$" % re.escape(begin), content))
    ends = list(re.finditer(r"(?m)^%s[ \t]*$" % re.escape(end), content))
    if len(starts) != len(ends) or len(starts) > 1:
        raise SystemExit(f"Invalid or duplicate Display Manager markers in {path}")
    if starts and starts[0].start() > ends[0].start():
        raise SystemExit(f"Invalid Display Manager marker order in {path}")
    return (starts[0].start(), ends[0].end()) if starts else None

def append_block(content, addition):
    content = content.rstrip("\n")
    return (content + "\n\n" if content else "") + addition + "\n"

def replace_block(content, span, addition):
    return content[:span[0]] + addition + content[span[1]:]

# Validate printer.cfg before changing either configuration file.
if not printer.is_file():
    raise SystemExit(f"Missing {printer}")

config.mkdir(parents=True, exist_ok=True)

# Create my-printer.cfg when it does not exist.
my_printer.touch(exist_ok=True)
mine = repair(read(my_printer))

# Refuse to overwrite similarly named macros outside our managed block.
span = find_block(mine, my_printer)
outside = replace_block(mine, span, "") if span else mine
if re.search(
    r"(?m)^\[(gcode_shell_command\s+switch_(grumpy|helix|happy)|"
    r"gcode_macro\s+SCREEN_(GRUMPY|HELIX|HAPPY))\]",
    outside,
):
    raise SystemExit(
        f"Display Manager macro already exists outside its managed block in {my_printer}"
    )

# Write/update all Display Manager macros only in my-printer.cfg.
mine = replace_block(mine, span, block) if span else append_block(mine, block)
my_printer.write_text(mine)

# Remove obsolete oc-macros.cfg includes from configuration files, then
# delete the obsolete file itself.
old_include_pattern = re.compile(
    r"(?im)^[ \t]*\[include[ \t]+oc-macros\.cfg[ \t]*\]"
    r"(?:[ \t]*#.*)?[ \t]*(?:\n|$)"
)
for cfg_file in config.rglob("*.cfg"):
    if cfg_file == my_printer:
        content = mine
    elif cfg_file.is_file():
        content = read(cfg_file)
    else:
        continue
    cleaned = old_include_pattern.sub("", content)
    if cleaned != content:
        cfg_file.write_text(cleaned)
        print(f"[OK] Removed obsolete oc-macros.cfg include from {cfg_file}")

obsolete_macros = config / "oc-macros.cfg"
if obsolete_macros.is_file() or obsolete_macros.is_symlink():
    obsolete_macros.unlink()
    print(f"[OK] Deleted obsolete file: {obsolete_macros}")

# Ensure exactly one include in printer.cfg. If missing, insert it before
# Klipper's autogenerated custom configuration (#*#), or append it otherwise.
printer_text = read(printer)
include_pattern = (
    r"(?im)^[ \t]*\[include[ \t]+my-printer\.cfg[ \t]*\]"
    r"(?:[ \t]*#.*)?[ \t]*$"
)
includes = list(re.finditer(include_pattern, printer_text))

if len(includes) > 1:
    raise SystemExit(f"Duplicate [include my-printer.cfg] entries in {printer}")

if not includes:
    custom_config = re.search(r"(?m)^[ \t]*#\*#", printer_text)
    insertion = "[include my-printer.cfg]\n\n"
    if custom_config:
        printer_text = printer_text[:custom_config.start()] + insertion + printer_text[custom_config.start():]
    else:
        printer_text = append_block(printer_text, insertion.rstrip())
    printer.write_text(printer_text)

print("[OK] Display Manager macros installed in my-printer.cfg.")
print("[OK] my-printer.cfg include verified in printer.cfg.")
print("[OK] Obsolete oc-macros.cfg includes removed and file deleted if present.")
PY

# The startup scripts are back in place: the old backups are not needed.
for FILE in 40-grumpyscreen.sh 41-helixscreen.sh; do
    if [ -f "$LEGACY_DIR/$FILE" ]; then
        rm -f "$PLUGIN_DIR/$FILE.bak" "$LEGACY_BACKUP_DIR/$FILE"
    fi
done
rmdir "$LEGACY_BACKUP_DIR" 2>/dev/null || true

echo
echo "========== LEGACY SCRIPT CLEANUP =========="

# Remove only files previously owned by Display Manager.
# Never delete unrelated user scripts.
if [ -d "$SHARED_SCRIPTS" ]; then
    for FILE in \
        display-manager.sh \
        display-manager.sh.run \
        display-manager-supervisor.py
    do
        if [ -f "$SHARED_SCRIPTS/$FILE" ] || [ -L "$SHARED_SCRIPTS/$FILE" ]; then
            rm -f "$SHARED_SCRIPTS/$FILE"
            echo "[OK] Removed legacy shared file: $FILE"
        fi
    done
fi

echo
echo "========== INSTALLATION SUMMARY =========="
echo "[OK] GrumpyScreen: $GRUMPY_BIN"
echo "[OK] HelixScreen: $HELIX_BIN"
echo "[OK] Display Manager source: $SOURCE"
echo "[OK] Supervisor source: $SUPERVISOR_SOURCE"
echo "[OK] Screens switched by: $SWITCHSCREEN"
echo "[OK] No files copied to opencreator/scripts."
echo "[OK] OpenCreator will start the native service from the manifest."
echo
echo "========== INSTALLATION COMPLETE =========="
