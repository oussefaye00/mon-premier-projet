#!/bin/bash
# exporter.sh [android] [web] : fabrique les versions jouables dans out/ (dossier ignoré par git).
# Android : la signature vient des variables GODOT_ANDROID_KEYSTORE_RELEASE_PATH, _USER et _PASSWORD ; rien de secret n'est gardé dans le dépôt.
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd); OUT=$ROOT/out; WHAT=${*:-android web}; mkdir -p "$OUT"
V=$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$ROOT/game/project.godot")
godot --headless --path "$ROOT/game" --import > "$OUT/import.log" 2>&1
case " $WHAT " in *" android "*)
	godot --headless --path "$ROOT/game" --export-release Android "$OUT/dakar-life-$V.apk" > "$OUT/android.log" 2>&1
	rm -f "$OUT/dakar-life-$V.apk.idsig"; echo "Android : $OUT/dakar-life-$V.apk ($(du -m "$OUT/dakar-life-$V.apk" | cut -f1) Mo)" ;;
esac
case " $WHAT " in *" web "*)
	T=$(mktemp -d); godot --headless --path "$ROOT/game" --export-release Web "$T/index.html" > "$OUT/web.log" 2>&1
	"${PY:-python3}" "$ROOT/tools/livraison/assembler.py" "$T" "$ROOT" "$OUT/web"; rm -rf "$T"; echo "Navigateur : $OUT/web" ;;
esac
