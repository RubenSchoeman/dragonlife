#!/usr/bin/env bash
# Runs the unit tests and every scenario headless. Exit code 0 only if all pass.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
ensure_import
failed=()
"$ROOT/tools/test.sh" >"$OUT/unit_tests.txt" 2>&1 || failed+=("unit tests (see out/unit_tests.txt)")
grep -E "Passing Tests|Failing Tests" "$OUT/unit_tests.txt" || true
for file in "$ROOT"/tests/scenarios/*.gd; do
	name="$(basename "$file" .gd)"
	"$ROOT/tools/run_scenario.sh" "$name" 2>&1 | grep -E "^\[scenario\] (PASS|FAIL)" || true
	grep -q '"passed": true' "$OUT/$name.json" 2>/dev/null || failed+=("scenario $name")
done
if ((${#failed[@]})); then
	printf 'FAILED: %s\n' "${failed[@]}"
	exit 1
fi
echo "All checks passed."
