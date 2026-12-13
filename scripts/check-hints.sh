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
# however it is spread over lines. Keep anything else out of the block. A call
# whose callee is an expression, not a name, is refused, since the scan cannot
# tell which function it reaches: `(f)(x)`, `[f][0](x)`, `{ f }(x)`, `t.0(x)`.
# The scan reads that as a `(` straight after `)`, `]`, `}` or a tuple index, so
# a tuple after a block statement, `for ... { } (a, b)`, is refused too. Call
# the hint by its name.
#
# Library code is every file under the package's src/ outside a tests/
# directory or a tests.nr, `#[test]` functions included: library code can call
# one. Keep test code in a tests/ directory or a tests.nr. Library code names a
# `tests` module only to declare it, `mod tests;`: a path or an alias through
# one is refused, since the scan does not read test files for hint calls. A
# test file holds no `impl`, since library code can call the methods an impl
# block adds to a library type.
#
# Each hint `__name` needs, somewhere in src/, a test function declared as
#
#   #[test(should_fail_with = "...")]
#   fn tampered_hint_refused_name() { ... }
#
# A hint called through a type, `Type::__name`, `<Type as Trait>::__name`, or
# `Self::__name` inside `impl Type` or `impl Trait for Type`, needs
# `tampered_hint_refused_name_type` instead, `type` the last segment of the
# type's path in snake case: types share hint names such as `__from_field`, and
# each needs its own test. `JSONEntry::__from_field` needs
# `tampered_hint_refused_from_field_json_entry`, and `Self::__dec` inside
# `impl a::B` needs `tampered_hint_refused_dec_b`. The type must be a struct the
# package declares: a call through a trait, a type parameter, `Self` outside an
# impl block or a type declared elsewhere is refused, since one test would cover
# every type such a call reaches. The rule matches the qualifier's name, not the
# type it resolves to, so a type parameter or a test file's struct that shares a
# declared struct's name passes. The scan looks for the qualifier in the 256
# characters before the hint's name and reads a lower-case qualifier as a
# module, so a qualifier behind a long comment, or a lower-case trait or type
# parameter, leaves the call keyed by the hint alone. A method call,
# `x.__name()`, is keyed by the hint alone too, so one test covers every type
# with a method of that name, a type parameter's included. Give each hint method
# a name no other type declares.
#
# A hint declared in the package with no return type, and called by its plain
# name, needs no test: it returns nothing a prover could replace, and only
# chooses an error message. A path or method call can reach another function of
# that name, so it always needs its test. Library code names such a hint only
# to declare or call it: any other use, such as a `let` or a parameter of that
# name, is refused, since a binding could put another function behind the name.
#
# Comments never hold a hint call or a test. A raw string (`r"..."`, `r#"..."#`
# at any count of `#`) is refused anywhere under src/, tests included: the scan
# does not read raw strings, so one could hide a hint call or fake a test. Write
# it as a plain string with escapes instead.
#
# The scan reads source text, not the code a comptime macro assembles from it.
# A hint call written out whole in a `quote { ... }` is seen. A fragment spliced
# in with `$`, or code built from a string, goes unseen whatever it holds: a
# hint call, or a refused form such as an `impl` in a test file. Write quoted
# `unsafe` blocks whole, and never build code from a string.
#
# With no argument it checks this repository's package. Exit 1 names each hint
# call without its test and each form refused above; exit 0 prints nothing.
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
TYPE_PATH = re.compile(r"(?:[A-Za-z_]\w*\s*::\s*)*([A-Za-z_]\w*)")
EXPRESSION_CALLEE = re.compile(r"(?:[)\]}]|(?<!\w)\d+)\s*\(")
TESTS_MODULE = re.compile(r"\b(mod\s+)?tests\b")
QUALIFIER = re.compile(r"(\w+)\s*(?:::\s*<[^;{}]*>\s*)?::\s*$")
IMPL = re.compile(r"\bimpl\b")
WORD_BOUNDARY = re.compile(r"(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])")
RAW_STRING = re.compile(r'r(#*)"')
DECLARATION = re.compile(r"\bunconstrained\s+fn\s+(\w+)")
DECLARED_TYPE = re.compile(r"\bstruct\s+([A-Za-z_]\w*)")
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


def plain(code: str, offset: int) -> bool:
    """Whether the call at `offset` names its function alone, not through a path
    or a receiver."""
    return not code[:offset].rstrip().endswith(("::", "."))


def impls(code: str):
    """(start, end, type) of the body of every impl block, `type` the last
    segment of the path of the type it is for, in order. An `impl Trait`
    parameter or return type yields a span inside its function; the impl block
    holding that function starts first."""
    for match in IMPL.finditer(code):
        i = skip_space(code, match.end())
        if code.startswith("<", i):
            i = skip_generics(code, i)
        brace = code.find("{", i)
        name = TYPE_PATH.search(re.split(r"\bfor\b", code[i:brace])[-1])
        if brace >= 0 and name:
            yield brace, close(code, brace, "{}"), name.group(1)


def key(code: str, offset: int, hint: str, blocks: list) -> tuple:
    """The name after `tampered_hint_refused_` that the hint call at `offset`
    needs, and the name of the type qualifying the call, None for none: the
    hint's own name, then the type's in snake case."""
    name = hint.lstrip("_")
    owner = qualified_type(code, offset)
    if owner is None:
        match = QUALIFIER.search(code, max(0, offset - 256), offset)
        if not match or not match.group(1)[0].isupper():
            return name, None
        owner = match.group(1)
    if owner == "Self":
        owner = next((t for s, e, t in blocks if s <= offset < e), owner)
    return f"{name}_{WORD_BOUNDARY.sub('_', owner).lower()}", owner


def before(code: str, i: int) -> int:
    """The index of the last non-space character before `i`, -1 for none."""
    i -= 1
    while i >= 0 and code[i].isspace():
        i -= 1
    return i


def qualified_type(code: str, offset: int):
    """The last segment of `Type` when the call at `offset` goes through
    `<Type as Trait>::`, else None."""
    i = before(code, offset)
    if i < 1 or code[i - 1 : i + 1] != "::":
        return None
    end = before(code, i - 1)
    if end < 0 or code[end] != ">":
        return None
    depth, start = 0, end
    while start >= 0:
        depth += {">": 1, "<": -1}.get(code[start], 0)
        if depth == 0:
            break
        start -= 1
    i = before(code, start)
    if start < 0 or (i >= 1 and code[i - 1 : i + 1] == "::"):
        return None
    name = TYPE_PATH.search(re.split(r"\bas\b", code[start + 1 : end])[0])
    return name.group(1) if name else None


def close(code: str, i: int, pair: str) -> int:
    """From the opening bracket of `pair` at `i`, the index after its match."""
    depth = 0
    while i < len(code):
        depth += {pair[0]: 1, pair[1]: -1}.get(code[i], 0)
        i += 1
        if depth == 0:
            break
    return i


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
    hints, tested, refused = [], set(), []
    returning, silent, types, library = set(), set(), set(), []
    for top, _, names in sorted(os.walk(src)):
        for name in sorted(names):
            if not name.endswith(".nr"):
                continue
            path = os.path.join(top, name)
            with open(path) as f:
                code, masked, raw = strip(f.read())
            refused += [
                (path, code.count("\n", 0, offset) + 1, "raw string; write it as a plain string")
                for offset in raw
            ]
            tested.update(TEST_FN.findall(code))
            for declared, returns in declarations(masked):
                (returning if returns else silent).add(declared)
            types.update(DECLARED_TYPE.findall(masked))
            if is_test_file(os.path.relpath(path, src)):
                refused += [
                    (path, masked.count("\n", 0, match.start()) + 1,
                     "impl in a test file; library code can call its methods")
                    for match in IMPL.finditer(masked)
                ]
                continue
            library.append((path, masked))
            refused += [
                (path, masked.count("\n", 0, match.start()) + 1,
                 "library code names the tests module; only `mod tests;` may")
                for match in TESTS_MODULE.finditer(masked)
                if not match.group(1)
            ]
            blocks = list(impls(masked))
            for start, end in unsafe_blocks(masked):
                refused += [
                    (path, masked.count("\n", 0, match.end()) + 1,
                     "call whose callee is not a name; call the hint by its name")
                    for match in EXPRESSION_CALLEE.finditer(masked, start, end)
                ]
                for offset, hint in calls(masked, start, end):
                    line = masked.count("\n", 0, offset) + 1
                    needs, owner = key(masked, offset, hint, blocks)
                    hints.append((path, line, hint, plain(masked, offset), needs, owner))
    exempt = silent - returning
    for path, masked in library:
        called = {offset for offset, _ in calls(masked, 0, len(masked))}
        called |= {match.start(1) for match in DECLARATION.finditer(masked)}
        refused += [
            (path, masked.count("\n", 0, match.start()) + 1,
             f"{match.group()} named other than to call or declare it; "
             "its exemption from a test goes by name")
            for match in IDENT.finditer(masked)
            if match.group() in exempt
            and match.start() not in called
        ]
    for path, line, reason in refused:
        print(f"{os.path.relpath(path)}:{line}: {reason}")
        failed = True
    for path, line, hint, unqualified, needs, owner in hints:
        if owner is not None and owner not in types:
            print(
                f"{os.path.relpath(path)}:{line}: hint {hint} called through "
                f"{owner}, not a struct the package declares"
            )
            failed = True
            continue
        if unqualified and hint in exempt:
            continue
        if needs not in tested:
            print(
                f"{os.path.relpath(path)}:{line}: hint {hint} has no "
                f"#[test(should_fail_with = ...)] fn tampered_hint_refused_{needs}"
            )
            failed = True
sys.exit(1 if failed else 0)
PY
