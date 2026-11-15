#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/agy-bionic-support.XXXXXX")"
cleanup() {
    rm -rf "$tmp"
}
trap cleanup EXIT INT TERM

fail() {
    printf 'bionic-runtime-support: FAIL: %s\n' "$*" >&2
    exit 1
}

# shellcheck disable=SC1091
. "$ROOT_DIR/lib/agy-termux-lib.sh"

case "$AGY_MANIFEST_URL" in
    *android_arm64.json) ;;
    *) fail "AGY_MANIFEST_URL does not default to android_arm64: $AGY_MANIFEST_URL" ;;
esac

compiler=""
for candidate in clang cc; do
    if command -v "$candidate" >/dev/null 2>&1; then
        compiler="$candidate"
        break
    fi
done

if [ -z "$compiler" ]; then
    fail 'C compiler required for actual native execution proof'
fi

# Build a native Bionic sample binary that records its arguments
cat >"$tmp/bionic_app.c" <<'C'
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv) {
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--version") == 0) {
            printf("1.2.16\n");
            return 0;
        }
    }
    return 0;
}
C

"$compiler" -O2 -Wall -Wextra -o "$tmp/bionic_app" "$tmp/bionic_app.c"
# These glibc rewrite patterns in data must never be rewritten on Bionic.
python3 - "$tmp/bionic_app" <<'PY_BAIT'
import pathlib, struct, sys
with pathlib.Path(sys.argv[1]).open('ab') as target:
    target.write(struct.pack('<II', 0x92D3800A, 0xF2E0000A))
PY_BAIT
agy_is_bionic_binary "$tmp/bionic_app" || fail 'bionic sample not recognized as bionic binary'

# Verify build-runtime.py succeeds on Bionic binary without glibc rewrites
python3 "$ROOT_DIR/tools/build-runtime.py" "$tmp/bionic_app" --output "$tmp/bionic_app.runtime" >"$tmp/build.log" 2>&1 \
    || { cat "$tmp/build.log" >&2; fail 'build-runtime failed on bionic binary'; }

cmp "$tmp/bionic_app" "$tmp/bionic_app.runtime" || fail 'native allocator/data bytes changed'

[ -x "$tmp/bionic_app.runtime" ] || fail 'bionic runtime output missing or not executable'
agy_is_bionic_binary "$tmp/bionic_app.runtime" || fail 'bionic runtime output not recognized as bionic'

# Verify build-runtime.py silences pre-init timezone log when pattern is present
python3 - "$tmp/bionic_app" "$tmp/bionic_app_tz" <<'PY_TZ'
import pathlib, struct, sys
data = bytearray(pathlib.Path(sys.argv[1]).read_bytes())
tz_str = b"Initialized Android local timezone to %s"
str_off = len(data)
data.extend(tz_str)
while len(data) % 4 != 0:
    data.append(0)
page_off = str_off & 0xFFF
str_len = len(tz_str)
add_inst = 0x910000C6 | (page_off << 10)
mov_inst = 0xD2800007 | (str_len << 5)
bl_inst = 0x94000001
data.extend(struct.pack('<IIIII', add_inst, mov_inst, 0xD503201F, 0xD503201F, bl_inst))
pathlib.Path(sys.argv[2]).write_bytes(data)
PY_TZ

python3 "$ROOT_DIR/tools/build-runtime.py" "$tmp/bionic_app_tz" --output "$tmp/bionic_app_tz.runtime" --report-json "$tmp/tz-report.json" >"$tmp/build-tz.log" 2>&1 \
    || { cat "$tmp/build-tz.log" >&2; fail 'build-runtime failed on bionic timezone sample'; }

python3 - "$tmp/tz-report.json" "$tmp/bionic_app_tz.runtime" <<'PY_VERIFY'
import json, struct, sys
with open(sys.argv[1], "r", encoding="utf-8") as handle:
    report = json.load(handle)
if report.get("timezone_quiet_count") != 1:
    raise SystemExit(f"expected timezone_quiet_count == 1, got {report}")
with open(sys.argv[2], "rb") as handle:
    data = handle.read()
last_inst = struct.unpack_from("<I", data, len(data) - 4)[0]
if last_inst != 0xD503201F:
    raise SystemExit(f"expected bl rewritten to NOP, got {hex(last_inst)}")
PY_VERIFY

# Compile agy-launcher
"$compiler" -O2 -Wall -Wextra -o "$tmp/agy-launcher" "$ROOT_DIR/tools/agy-launcher.c"

# Test direct execution of Bionic binary via launcher with missing glibc loader
export AGY_RUNTIME="$tmp/bionic_app.runtime"
export AGY_LOADER="$tmp/nonexistent-loader"
export AGY_GLIBC_LIB="$tmp/nonexistent-glibc"
export AGY_RESOLV_CONF="$tmp/resolv.conf"
echo "nameserver 1.1.1.1" > "$AGY_RESOLV_CONF"

launcher_output="$("$tmp/agy-launcher" --version 2>&1)" \
    || { printf '%s\n' "$launcher_output" >&2; fail 'launcher failed to execute bionic binary with missing loader'; }

[ "$launcher_output" = "1.2.16" ] || fail "unexpected launcher output: $launcher_output"

# Test agy_runtime_command runs bionic binary directly
shell_output="$(agy_runtime_command "$tmp/bionic_app.runtime" --version 2>&1)" \
    || { printf '%s\n' "$shell_output" >&2; fail 'agy_runtime_command failed to execute bionic binary'; }

[ "$shell_output" = "1.2.16" ] || fail "unexpected agy_runtime_command output: $shell_output"

printf 'bionic-runtime-support: ok\n'
