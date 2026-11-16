#!/usr/bin/env bash
# Downloads the pinned Godot binary and voxel add-on into the project.
# Safe to re-run; skips anything already present.
#   tools/setup.sh --templates   also the export templates for tools/export.sh
#                                (a 1.3 GB download; only the Linux and
#                                Windows release templates are kept)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

GODOT_VERSION="4.7.2-stable"
VOXEL_TAG="v1.7x"

if [[ ! -x "$ROOT/.tools/godot/godot" ]]; then
	echo "Downloading Godot $GODOT_VERSION..."
	mkdir -p "$ROOT/.tools/godot" "$ROOT/.tools/dl/godot"
	curl -fsSL -o "$ROOT/.tools/dl/godot/godot.zip" \
		"https://github.com/godotengine/godot/releases/download/$GODOT_VERSION/Godot_v${GODOT_VERSION}_linux.x86_64.zip"
	unzip -q -o "$ROOT/.tools/dl/godot/godot.zip" -d "$ROOT/.tools/godot"
	mv "$ROOT/.tools/godot/Godot_v${GODOT_VERSION}_linux.x86_64" "$ROOT/.tools/godot/godot"
	chmod +x "$ROOT/.tools/godot/godot"
fi

if [[ ! -d "$ROOT/addons/zylann.voxel" ]]; then
	echo "Downloading godot_voxel $VOXEL_TAG..."
	mkdir -p "$ROOT/.tools/dl/voxel/x"
	curl -fsSL -o "$ROOT/.tools/dl/voxel/voxel.zip" \
		"https://github.com/Zylann/godot_voxel/releases/download/$VOXEL_TAG/GodotVoxelExtension.zip"
	unzip -q -o "$ROOT/.tools/dl/voxel/voxel.zip" -d "$ROOT/.tools/dl/voxel/x"
	cp -r "$ROOT/.tools/dl/voxel/x/addons/zylann.voxel" "$ROOT/addons/"
	rm -rf "$ROOT/.tools/dl/voxel/x"
	# Keep only desktop x86_64 libraries.
	find "$ROOT/addons/zylann.voxel/bin" -type f ! -name '*linux*x86_64*' ! -name '*windows*x86_64*' -delete
	find "$ROOT/addons/zylann.voxel/bin" -type d -empty -delete
fi

if [[ "${1:-}" == "--templates" ]]; then
	# Where Godot looks for export templates of this version.
	TPL_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/${GODOT_VERSION/-/.}"
	TPL_FILES=(linux_release.x86_64 windows_release_x86_64.exe windows_release_x86_64_console.exe version.txt)
	missing=0
	for f in "${TPL_FILES[@]}"; do [[ -f "$TPL_DIR/$f" ]] || missing=1; done
	if ((missing)); then
		TPZ="$ROOT/.tools/dl/templates/templates.tpz"
		if [[ ! -s "$TPZ" ]] || ! unzip -tq "$TPZ" >/dev/null 2>&1; then
			echo "Downloading Godot $GODOT_VERSION export templates (1.3 GB)..."
			mkdir -p "$(dirname "$TPZ")"
			curl -fsSL -o "$TPZ" \
				"https://github.com/godotengine/godot/releases/download/$GODOT_VERSION/Godot_v${GODOT_VERSION}_export_templates.tpz"
		fi
		mkdir -p "$TPL_DIR"
		for f in "${TPL_FILES[@]}"; do
			unzip -q -o -j "$TPZ" "templates/$f" -d "$TPL_DIR"
		done
		chmod +x "$TPL_DIR/linux_release.x86_64"
		rm -f "$TPZ"
		echo "Export templates in $TPL_DIR"
	fi
fi

"$ROOT/.tools/godot/godot" --version
echo "Setup complete."
