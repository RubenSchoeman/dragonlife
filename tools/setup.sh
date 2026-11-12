#!/usr/bin/env bash
# Downloads the pinned Godot binary and voxel add-on into the project.
# Safe to re-run; skips anything already present.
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

"$ROOT/.tools/godot/godot" --version
echo "Setup complete."
