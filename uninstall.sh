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
