#!/usr/bin/env bash
# Fail on any unconstrained hint of a Noir package without its tampered-hint test.
#
#   scripts/check-hints.sh [package dir...]
#
# The invariant: every hint call that constrained code makes has a test that
# replaces the hint's output and expects the constraint checking it to refuse.
# Constrained code reaches an unconstrained function only inside an `unsafe`
# block, so every call inside one counts as a hint call: a plain call, a path
# call, a method call, a call with a turbofish, wherever it sits in the block and
# however it is spread over lines. Keep anything else out of the block.
#
# Library code is every file under the package's src/ outside a tests/
# directory or a tests.nr, and outside the body of a `#[test]` function. Each
# hint `__name` needs, somewhere in src/, a test function declared as
#
#   #[test(should_fail_with = "...")]
#   fn tampered_hint_refused_name() { ... }
#
# A hint declared in the package with no return type needs no test: it returns
# nothing a prover could replace, and only chooses an error message.
#
# Comments never hold a hint call or a test. A raw string (`r"..."`, `r#"..."#`
# at any count of `#`) is refused anywhere under src/, tests included: the scan
# does not read raw strings, so one could hide a hint call or fake a test. Write
# it as a plain string with escapes instead.
#
# With no argument it checks this repository's package. Exit 1 names each hint
# call without its test and each raw string; exit 0 prints nothing.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ $# -eq 0 ]]; then
  set -- "$root"
fi

exec python3 - "$@" <<'PY'
import os
import re
import sys

TEST_FN = re.compile(
    r'#\[test\(\s*should_fail_with\s*=\s*"(?:[^"\\]|\\.)*"\s*\)\]\s*'
    r"(?:pub(?:\([a-z]+\))?\s+)?(?:unconstrained\s+)?fn\s+tampered_hint_refused_(\w+)\s*[<(]"
)
IDENT = re.compile(r"[A-Za-z_]\w*")
RAW_STRING = re.compile(r'r(#*)"')
TEST_ATTR = re.compile(r"#\[test\b")
FN = re.compile(r"\bfn\b")
DECLARATION = re.compile(r"\bunconstrained\s+fn\s+(\w+)")
NOT_CALLS = {"if", "while", "for", "match", "return", "in", "let", "mut", "else"}


def strip(code: str) -> tuple:
    """`code` with its comments blanked, a copy with string contents blanked too,
    and the offset of every raw string. Newlines stay, so offsets and line
    numbers hold in both copies."""
    keep, mask, raw = list(code), list(code), []
    i, n = 0, len(code)
    while i < n:
        if code.startswith("//", i):
            while i < n and code[i] != "\n":
                keep[i] = mask[i] = " "
                i += 1
        elif code.startswith("/*", i):
            depth = 0
            while i < n:
                if code.startswith("/*", i):
                    depth += 1
                    step = 2
                elif code.startswith("*/", i):
                    depth -= 1
                    step = 2
                else:
                    step = 1
                for j in range(i, min(i + step, n)):
                    if code[j] != "\n":
                        keep[j] = mask[j] = " "
                i += step
                if depth == 0:
                    break
        elif (raw_match := RAW_STRING.match(code, i)) and not (
            i > 0 and (code[i - 1].isalnum() or code[i - 1] == "_")
        ):
            raw.append(i)
            close = code.find('"' + raw_match.group(1), raw_match.end())
            end = n if close < 0 else close + 1 + len(raw_match.group(1))
            for j in range(i, end):
                if code[j] != "\n":
                    keep[j] = mask[j] = " "
            i = end
        elif code[i] == '"':
            i += 1
            while i < n and code[i] != '"':
                step = 2 if code[i] == "\\" else 1
                for j in range(i, min(i + step, n)):
                    if code[j] != "\n":
                        mask[j] = " "
                i += step
            i += 1
        else:
            i += 1
    return "".join(keep), "".join(mask), raw


def skip_space(code: str, i: int) -> int:
    while i < len(code) and code[i].isspace():
        i += 1
    return i


def skip_generics(code: str, i: int) -> int:
    """From a `<`, the index after its matching `>`."""
    depth = 0
    while i < len(code):
        if code[i] == "<":
            depth += 1
        elif code[i] == ">":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    return i


def unsafe_blocks(code: str):
    for match in re.finditer(r"\bunsafe\s*\{", code):
        start = match.end()
        depth, i = 1, start
        while i < len(code) and depth:
            depth += {"{": 1, "}": -1}.get(code[i], 0)
            i += 1
        yield start, i - 1


def calls(code: str, start: int, end: int):
    """(offset, name) of every call between `start` and `end`."""
    for match in IDENT.finditer(code, start, end):
        if match.start() > 0 and (code[match.start() - 1].isalnum() or code[match.start() - 1] == "_"):
            continue
        i = skip_space(code, match.end())
        if code.startswith("::", i):
            j = skip_space(code, i + 2)
            if j < end and code[j] == "<":
                i = skip_space(code, skip_generics(code, j))
        if i < end and code[i] == "(" and match.group() not in NOT_CALLS:
            yield match.start(), match.group()


def close(code: str, i: int, pair: str) -> int:
    """From the opening bracket of `pair` at `i`, the index after its match."""
    depth = 0
    while i < len(code):
        depth += {pair[0]: 1, pair[1]: -1}.get(code[i], 0)
        i += 1
        if depth == 0:
            break
    return i


def test_bodies(code: str):
    """(start, end) of the body of every function with a `#[test...]` attribute."""
    for match in TEST_ATTR.finditer(code):
        fn = FN.search(code, match.end())
        if fn:
            start = code.find("{", fn.end())
            if start >= 0:
                yield start, close(code, start, "{}")


def declarations(code: str):
    """(name, returns a value) of every unconstrained function declared in `code`."""
    for match in DECLARATION.finditer(code):
        i = code.find("(", match.end())
        if i >= 0:
            i = skip_space(code, close(code, i, "()"))
            yield match.group(1), code.startswith("->", i)


def is_test_file(rel: str) -> bool:
    parts = rel.split(os.sep)
    return "tests" in parts[:-1] or parts[-1] == "tests.nr"


failed = False
for package in sys.argv[1:]:
    src = os.path.join(os.path.normpath(package), "src")
    if not os.path.isdir(src):
        continue
    hints, tested, raw_strings = [], set(), []
    returning, silent = set(), set()
    for top, _, names in sorted(os.walk(src)):
        for name in sorted(names):
            if not name.endswith(".nr"):
                continue
            path = os.path.join(top, name)
            with open(path) as f:
                code, masked, raw = strip(f.read())
            raw_strings += [(path, code.count("\n", 0, offset) + 1) for offset in raw]
            tested.update(TEST_FN.findall(code))
            for declared, returns in declarations(masked):
                (returning if returns else silent).add(declared)
            if is_test_file(os.path.relpath(path, src)):
                continue
            skipped = list(test_bodies(masked))
            for start, end in unsafe_blocks(masked):
                for offset, hint in calls(masked, start, end):
                    if not any(s <= offset < e for s, e in skipped):
                        hints.append((path, masked.count("\n", 0, offset) + 1, hint))
    for path, line in raw_strings:
        print(f"{os.path.relpath(path)}:{line}: raw string; write it as a plain string")
        failed = True
    for path, line, hint in hints:
        if hint in silent and hint not in returning:
            continue
        if hint.lstrip("_") not in tested:
            print(
                f"{os.path.relpath(path)}:{line}: hint {hint} has no "
                f"#[test(should_fail_with = ...)] fn tampered_hint_refused_{hint.lstrip('_')}"
            )
            failed = True
sys.exit(1 if failed else 0)
PY
