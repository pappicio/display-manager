#!/opt/bin/sh
set -eu

PLUGIN_DIR="${OC_PLUGIN_DIR:-$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)}"

# via sh: git may hand install.sh over without its executable bit
exec sh "$PLUGIN_DIR/install.sh" --update
