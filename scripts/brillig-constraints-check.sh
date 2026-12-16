#!/usr/bin/env bash
#
# Run the compiler's missing-Brillig-constraint check where it can actually see anything.
#
# `bug: Brillig function call isn't properly covered by a manual constraint` is the
# compiler telling us a value produced by an unconstrained function reaches constrained
# code without being pinned to its inputs -- the exact shape of every soundness bug in
# this repository's history. It is on by default, and `--skip-brillig-constraints-check`
# should never be used here.
#
# But it runs during compilation, on MONOMORPHISED code. A library has no `main` and
# nothing concrete to compile, so it never reaches the lint at all:
#
#     nargo check           on the library     -> misses it
#     nargo test            on the library     -> misses it
#     nargo compile         on a bin consumer  -> catches it
#
# Measured, not assumed: `scripts/brillig-check/canary.py` inserts a call that is
# genuinely uncovered, and only the third command reports it. A CI job that greps
# `nargo check` output for `^bug:` therefore cannot fail, which is worse than no job --
# it is a green tick that means nothing.
#
# Usage: scripts/brillig-constraints-check.sh [--prove]
#
#   1. Compile each consumer, check for `bug:` and execute every fixture.
#      With --prove, prove and verify each witness with that consumer's key.
#   2. Compile the canary against a temporary library copy and require the lint to fire.
#
# Step 2 is the one that keeps step 1 honest. Without it, a future toolchain that quietly
# drops the lint would turn this job green forever.
set -euo pipefail

prove=false
if [[ $# == 1 && $1 == --prove ]]; then
  prove=true
  # Resolve relative paths before changing into the temporary packages.
  BB=$(command -v "${BB:-bb}") || { echo "bb not found (set BB=/path/to/bb)" >&2; exit 1; }
  [[ $BB = /* ]] || BB="$PWD/$BB"
elif [[ $# != 0 ]]; then
  echo "Usage: $0 [--prove]" >&2
  exit 2
fi

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC="$ROOT/scripts/brillig-check"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# A package under the library's own directory is not resolvable as a separate crate, so
# the consumer is materialised outside it, pointing back by path.
make_pkg() {   # <dir> <library-path> <main.nr>
  mkdir -p "$1/src"
  cp "$3" "$1/src/main.nr"
  cat > "$1/Nargo.toml" <<EOF
[package]
name = "consumer"
type = "bin"
authors = [""]
compiler_version = ">=1.0.0"

[dependencies]
json_parser = { path = "$2" }
EOF
}

# --- 1: compile once per consumer; vary only the inputs between cases -------------
run_consumer() (
  local src=$1 name=${1##*/} fixture case_name
  local fixtures=("$src"/*.toml)
  echo "== consumer: $name"
  [[ -f ${fixtures[0]} ]] || { echo "$name: no TOML fixtures" >&2; exit 1; }

  # Nargo accepts any result when the fixture omits its expected return.
  python3 - "${fixtures[@]}" <<'PY'
import sys
import tomllib

for path in sys.argv[1:]:
    with open(path, "rb") as f:
        if "return" not in tomllib.load(f):
            sys.exit(f"{path}: missing expected return")
PY

  make_pkg "$WORK/consumers/$name" "$ROOT" "$src/main.nr"
  cd "$WORK/consumers/$name"
  if ! nargo compile --force >compile.log 2>&1 ||
     [[ ! -f target/consumer.json ]] || grep -q '^bug:' compile.log; then
    echo "$name: compilation failed or reported a missing Brillig constraint" >&2
    cat compile.log >&2
    exit 1
  fi

  if $prove; then
    "$BB" write_vk -b target/consumer.json -o target
  fi
  for fixture in "${fixtures[@]}"; do
    case_name=${fixture##*/}
    case_name=${case_name%.toml}
    echo "== $name/$case_name"
    cp "$fixture" Prover.toml
    nargo execute -- "$case_name"
    if $prove; then
      # Keep witnesses, proofs and public inputs separate across cases.
      local out="proofs/$case_name"
      mkdir -p "$out"
      "$BB" prove -b target/consumer.json -w "target/$case_name.gz" -k target/vk -o "$out"
      "$BB" verify -k target/vk -p "$out/proof" -i "$out/public_inputs"
    fi
  done
)

for consumer in "$ROOT"/scripts/consumers/*/; do
  run_consumer "${consumer%/}"
done

# --- 2: and the check must still be capable of failing ----------------------------
echo "== canary: an uncovered call the lint is required to catch"
mkdir "$WORK/canary-lib"
git -C "$ROOT" archive HEAD | tar -x -C "$WORK/canary-lib"
( cd "$WORK/canary-lib" && python3 - "$SRC/canary.py" <<'PY'
import sys, runpy
spec = runpy.run_path(sys.argv[1])
for path, old, new in [(spec["apply_to"], spec["old"], spec["new"])] + list(spec.get("also", [])):
    s = open(path).read()
    if old not in s:
        raise SystemExit("canary does not apply to " + path)
    open(path, "w").write(s.replace(old, new, 1))
PY
)

make_pkg "$WORK/canary" "$WORK/canary-lib" "$SRC/canary_main.nr"
cp "$SRC/canary_Prover.toml" "$WORK/canary/Prover.toml"
# The diagnostic, not the compiler's exit code, is the expected result here.
( cd "$WORK/canary" && nargo compile --force ) >"$WORK/canary.log" 2>&1 || true
if grep -qE '^bug:' "$WORK/canary.log"; then
  echo "   caught, as required"
else
  echo "   FAIL: the lint did not fire on a call that is definitely uncovered."
  echo "         This check is no longer evidence of anything. Do not trust step 1"
  echo "         until this is understood -- the toolchain may have dropped the lint."
  sed -n '1,20p' "$WORK/canary.log" | sed 's/^/     /'
  exit 1
fi
