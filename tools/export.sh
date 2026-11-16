#!/usr/bin/env bash
# Builds the release for Linux and Windows (x86_64) into build/<version>/:
#   DragonLife-<version>-linux-x86_64/    game, pack, voxel library, server.sh, README.txt
#   DragonLife-<version>-windows-x86_64/  game (+ console exe), pack, voxel library, server.bat, README.txt
# and a .tar.gz / .zip of each. Then runs the smoke test on the Linux build:
# the `release` scenario, and a dedicated server started by its server.sh
# that a bot (tests/multiplayer/smoke.gd) joins; the server must save on quit.
#   tools/export.sh [--no-smoke] [--smoke-only]
# Needs the export templates: tools/setup.sh --templates. Version: project.godot
# application/config/version. Logs in out/export/. Exit code 0 only if all pass.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

smoke=1
build=1
for a in "$@"; do
	case "$a" in
		--no-smoke) smoke=0 ;;
		--smoke-only) build=0 ;;
		*) echo "Unknown option $a" >&2; exit 2 ;;
	esac
done

VERSION="$(sed -n 's/^config\/version="\(.*\)"$/\1/p' "$ROOT/project.godot")"
[[ -n "$VERSION" ]] || { echo "No application/config/version in project.godot" >&2; exit 2; }
GODOT_VERSION="$("$GODOT" --version | head -1 | cut -d. -f1-4)"   # e.g. 4.7.2.stable
TPL_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$GODOT_VERSION"
BUILD="$ROOT/build/$VERSION"
LIN="$BUILD/DragonLife-$VERSION-linux-x86_64"
WIN="$BUILD/DragonLife-$VERSION-windows-x86_64"
LOGS="$OUT/export"
mkdir -p "$LOGS"
rc=0

if ((build)); then
	for f in linux_release.x86_64 windows_release_x86_64.exe; do
		if [[ ! -f "$TPL_DIR/$f" ]]; then
			echo "Export template $TPL_DIR/$f is missing. Run tools/setup.sh --templates first." >&2
			exit 2
		fi
	done
	ensure_import
	rm -rf "$BUILD"
	mkdir -p "$LIN" "$WIN"
	echo "[export] DragonLife $VERSION with Godot $GODOT_VERSION"
	"$GODOT" --headless --path "$ROOT" --export-release "Linux" "$LIN/DragonLife.x86_64" >"$LOGS/linux.log" 2>&1 || true
	"$GODOT" --headless --path "$ROOT" --export-release "Windows" "$WIN/DragonLife.exe" >"$LOGS/windows.log" 2>&1 || true
	for f in "$LIN/DragonLife.x86_64" "$LIN/DragonLife.pck" "$LIN/libvoxel.linux.template_release.x86_64.so" \
			"$WIN/DragonLife.exe" "$WIN/DragonLife.console.exe" "$WIN/DragonLife.pck" "$WIN/libvoxel.windows.template_release.x86_64.dll"; do
		if [[ ! -s "$f" ]]; then
			echo "[export] FAIL: ${f#$ROOT/} was not made (see out/export/*.log)"
			rc=1
		fi
	done
	((rc)) && exit $rc
	cp "$ROOT/tools/release/server.sh" "$LIN/"
	chmod +x "$LIN/server.sh" "$LIN/DragonLife.x86_64"
	cp "$ROOT/tools/release/server.bat" "$WIN/"
	for d in "$LIN" "$WIN"; do
		sed "s/{VERSION}/$VERSION/" "$ROOT/tools/release/README.txt" >"$d/README.txt"
	done
	sed -i 's/$/\r/' "$WIN/README.txt"
	(cd "$BUILD" && tar -czf "$(basename "$LIN").tar.gz" "$(basename "$LIN")")
	(cd "$BUILD" && rm -f "$(basename "$WIN").zip" && zip -qr "$(basename "$WIN").zip" "$(basename "$WIN")")
	echo "[export] built:"
	(cd "$BUILD" && du -sh -- *) | sed 's/^/  /'
fi

if ((smoke)); then
	[[ -x "$LIN/DragonLife.x86_64" ]] || { echo "No Linux build at ${LIN#$ROOT/}; run without --smoke-only" >&2; exit 2; }
	# 1. A scenario on the exported game.
	rm -rf "$LOGS/release"
	mkdir -p "$LOGS/release"
	"$LIN/DragonLife.x86_64" --headless -- --scenario=release --out="$LOGS/release" >"$LOGS/release/log.txt" 2>&1 || true
	if grep -q '"passed": true' "$LOGS/release/release.json" 2>/dev/null; then
		echo "[export] smoke scenario PASS"
	else
		echo "[export] smoke scenario FAIL (see out/export/release/)"
		grep -h "FAIL\|ERROR" "$LOGS/release/log.txt" | head -20 || true
		rc=1
	fi
	# 2. The build's own server.sh, answering a bot from the build.
	PORT="${SMOKE_PORT:-24557}"
	SAVE="smoke_export"
	SAVES="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/DragonLife/saves"
	rm -rf "${SAVES:?}/$SAVE" "$LOGS/server" "$LOGS/bot"
	mkdir -p "$LOGS/server" "$LOGS/bot"
	fifo="$LOGS/server/stdin"
	mkfifo "$fifo"
	"$LIN/server.sh" --port="$PORT" --seed=7 --start=adult --save="$SAVE" <"$fifo" >"$LOGS/server/log.txt" 2>&1 &
	server=$!
	exec 3>"$fifo"
	for _ in $(seq 60); do
		grep -q "^\[net\] dedicated on port $PORT" "$LOGS/server/log.txt" 2>/dev/null && break
		sleep 1
	done
	if grep -q "^\[net\] dedicated on port $PORT" "$LOGS/server/log.txt"; then
		"$LIN/DragonLife.x86_64" --headless -- --scenario=tests/multiplayer/smoke --out="$LOGS/bot" \
			--connect="127.0.0.1:$PORT" --name=SmokeBot >"$LOGS/bot/log.txt" 2>&1 || true
	else
		echo "[export] the server did not start"
	fi
	echo "players" >&3
	sleep 1
	echo "quit" >&3
	exec 3>&-
	for _ in $(seq 60); do
		kill -0 "$server" 2>/dev/null || break
		sleep 1
	done
	if kill -0 "$server" 2>/dev/null; then
		echo "[export] the server did not stop on quit"
		kill "$server" 2>/dev/null || true
		rc=1
	fi
	wait "$server" 2>/dev/null || true
	rm -f "$fifo"
	if grep -q '"passed": true' "$LOGS/bot/smoke.json" 2>/dev/null; then
		echo "[export] smoke bot PASS"
	else
		echo "[export] smoke bot FAIL (see out/export/bot/)"
		grep -h "FAIL" "$LOGS/bot/log.txt" | head -20 || true
		rc=1
	fi
	if grep -q "SmokeBot joined" "$LOGS/server/log.txt" && grep -q "^\[save\] Saved" "$LOGS/server/log.txt" \
			&& [[ -d "$SAVES/$SAVE" ]]; then
		echo "[export] smoke server PASS (the bot joined; saved on quit)"
	else
		echo "[export] smoke server FAIL (see out/export/server/log.txt)"
		rc=1
	fi
	rm -rf "${SAVES:?}/$SAVE"
fi
exit $rc
