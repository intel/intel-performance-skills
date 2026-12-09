#!/bin/bash
# run-intra-library-plt-bench.sh - Build the bench in intra-library-plt/
# twice, once as a baseline and once with -Wl,-Bsymbolic-functions:
#   step.c + loop.c -> libplt.so   (lib_loop calls lib_step)
#   main.c          -> bench       (timing driver)
# Show how lib_loop calls lib_step in each build, time the calls, and
# profile both with perf.
#
# Usage:
#   ./run-intra-library-plt-bench.sh [calls] [reps] [cc]
#
#   calls   calls per timed run (default 200000000)
#   reps    timed runs, best is reported (default 5)
#   cc      compiler (default gcc; clang also works)
#
# Linking always goes through LINK_CC (default gcc, i.e. the system linker),
# so results from different compilers share the same linker. The baseline
# PLT cost depends on how the linker lays out the stub, so compare runs that
# use the same linker. The driver pins itself to CPU 0.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_DIR="$SCRIPT_DIR/intra-library-plt"
CALLS="${1:-200000000}"
REPS="${2:-5}"
CC="${3:-gcc}"
LINK_CC="${LINK_CC:-gcc}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

build() {   # dir extra-lib-ldflags
    local d="$1" lf="$2"
    mkdir -p "$d"
    $CC -O2 -fPIC -c "$SRC_DIR/step.c" -o "$d/step.o"
    $CC -O2 -fPIC -c "$SRC_DIR/loop.c" -o "$d/loop.o"
    # shellcheck disable=SC2086
    $LINK_CC -shared $lf -o "$d/libplt.so" "$d/step.o" "$d/loop.o"
    $LINK_CC -O2 "$SRC_DIR/main.c" -o "$d/bench" -L"$d" -lplt -Wl,-rpath,'$ORIGIN'
}

# The call instruction lib_loop uses to reach lib_step.
call_insn() {
    objdump -d --no-show-raw-insn "$1" |
        awk '$2=="<lib_loop>:"{p=1;next} p&&/^$/{exit} p' |
        grep -oE 'callq? .*' | head -1 | tr -s ' '
}

build "$WORK/base" ""
build "$WORK/bsym" "-Wl,-Bsymbolic-functions"

echo "=== compile: $CC, link: $($LINK_CC -Wl,--version 2>/dev/null | head -1)"
echo "=== $CALLS calls x best of $REPS ==="
echo
printf "%-28s %10s   %s\n" "variant" "ns/call" "call instruction in lib_loop"
printf "%-28s %10s   %s\n" "-------" "-------" "----------------------------"
for v in "base|baseline" "bsym|-Wl,-Bsymbolic-functions"; do
    IFS='|' read -r dir name <<<"$v"
    line="$("$WORK/$dir/bench" "$name" "$CALLS" "$REPS")"
    printf "%s   %s\n" "${line%%   (sink*}" "$(call_insn "$WORK/$dir/libplt.so")"
done
echo

echo "=== Functions libplt.so defines AND calls through its own PLT ==="
for v in "base|baseline" "bsym|-Wl,-Bsymbolic-functions"; do
    IFS='|' read -r dir name <<<"$v"
    lib="$WORK/$dir/libplt.so"
    hits="$(comm -12 \
        <(objdump -R "$lib" | awk '/JUMP_SLOT/{sub(/@.*/,"",$3); print $3}' | sort -u) \
        <(nm -D --defined-only "$lib" | awk '$2~/[TW]/{sub(/@.*/,"",$3); print $3}' | sort -u) | tr '\n' ' ')"
    printf "  %-28s %s\n" "$name:" "${hits:-(none)}"
done
echo

if command -v perf >/dev/null 2>&1; then
    for v in "base|baseline" "bsym|-Wl,-Bsymbolic-functions"; do
        IFS='|' read -r dir name <<<"$v"
        echo "=== perf report, $name ==="
        perf record -q -o "$WORK/$dir.data" -- \
            "$WORK/$dir/bench" "$name" "$CALLS" 1 >/dev/null 2>&1
        perf report -i "$WORK/$dir.data" --stdio --no-children --sort dso,sym 2>/dev/null |
            grep -E 'libplt\.so' | head -5
        echo
    done
else
    echo "=== perf report skipped: perf not installed ==="
    echo
fi

echo "=== Done ==="
echo "See intra-library-plt-results.md for a sample output and interpretation."
