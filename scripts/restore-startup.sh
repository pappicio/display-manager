#!/bin/sh
# Puts back OpenCreator's screen startup scripts that older Display Manager
# versions moved away: oc-switchscreen starts the screens through them.
# A script that is in place is never touched.
OPENCREATOR="/usr/data/opencreator"
STARTUP_SCRIPTS="$OPENCREATOR/startup/scripts"
CHECKOUT="$OPENCREATOR/opencreator-fs/fs/usr/data/opencreator/startup/scripts"
PLUGIN_DIR="${OC_PLUGIN_DIR:-$OPENCREATOR/plugins/display-manager}"
PLUGIN_DATA="${OC_PLUGIN_DATA:-}"

for NAME in 40-grumpyscreen.sh 41-helixscreen.sh 42-happyscreen.sh; do
    TARGET="$STARTUP_SCRIPTS/$NAME"
    [ -f "$TARGET" ] && continue

    # OpenCreator's current copy first, then the backups of older versions
    for SOURCE in "$CHECKOUT/$NAME" "$PLUGIN_DIR/$NAME.bak" "${PLUGIN_DATA:+$PLUGIN_DATA/legacy-startup/$NAME}"; do
        [ -n "$SOURCE" ] && [ -f "$SOURCE" ] || continue
        mkdir -p "$STARTUP_SCRIPTS"
        if tr -d '\r' < "$SOURCE" > "$TARGET.dm" && chmod 755 "$TARGET.dm" && mv "$TARGET.dm" "$TARGET"; then
            echo "[OK] Restored startup script: $NAME (from $SOURCE)"
            break
        fi
        rm -f "$TARGET.dm"
    done

    [ -f "$TARGET" ] || echo "[WARNING] Startup script not found: $NAME"
done
exit 0
