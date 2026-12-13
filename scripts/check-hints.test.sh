#!/usr/bin/env bash
# check_hints: scripts/check-hints.sh fails on any hint call that constrained code
# makes, in whatever form, without its tampered-hint test function, and passes
# when every hint has one. A call through a type needs the test named for that
# type. A hint that returns nothing, called by its plain name, needs no test
# function. It refuses a call inside an unsafe block whose callee is not a name,
# library code that names a tests module other than to declare it, an impl
# block in a test file, a call through a qualifier that is not a struct the
# package declares, and library code that names a hint with no return type
# other than to call or declare it.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
check="$root/scripts/check-hints.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

passed=0
failed=0

# A package whose library calls one hint, `__halve`, in a constrained wrapper.
package() {
  local dir="$work/$1"
  mkdir -p "$dir/src/tests"
  cat > "$dir/src/halve.nr" <<'NR'
pub fn halve(x: Field) -> Field {
    // Safety: the result is checked by `halve_core`.
    let y = unsafe { __halve(x) };
    halve_core(x, y)
}

pub fn halve_core(x: Field, y: Field) -> Field {
    assert(y + y == x, "half does not double back");
    y
}

unconstrained fn __halve(x: Field) -> Field {
    x / 2
}
NR
  printf '%s\n' "$2" > "$dir/src/tests/hints.nr"
  echo "$dir"
}

# A package with library `$2` in src/lib.nr and tests `$3` in src/tests/hints.nr.
package_with() {
  local dir="$work/$1"
  mkdir -p "$dir/src/tests"
  printf '%s\n' "$2" > "$dir/src/lib.nr"
  printf '%s\n' "$3" > "$dir/src/tests/hints.nr"
  echo "$dir"
}

# A tampered-hint test for hint `$1`.
tested_by() {
  printf '#[test(should_fail_with = "tampered")]\nfn tampered_hint_refused_%s() {}\n' "$1"
}

# row <name> <expected exit> <expected output, empty for none> <command...>
row() {
  local name="$1" want_exit="$2" want_out="$3"
  shift 3
  local out got_exit=0
  out="$("$@" 2>&1)" || got_exit=$?
  if [[ "$got_exit" == "$want_exit" ]] &&
    { [[ -z "$want_out" && -z "$out" ]] || [[ -n "$want_out" && "$out" == *"$want_out"* ]]; }; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "FAIL check_hints row \"$name\": exit $got_exit (want $want_exit), output:" >&2
    echo "$out" >&2
  fi
}

untested="$(package untested '')"
row "fixture with an untested hint fails naming it" 1 "src/halve.nr:3: hint __halve" \
  bash "$check" "$untested"

named_in_body="$(package named_in_body '#[test(should_fail_with = "half does not double back")]
fn halve_refused() {
    // tampered_hint_refused_halve
    let _ = crate::halve::halve_core(4, 3);
}')"
row "fixture whose hint is named only inside another function's body fails" 1 "hint __halve" \
  bash "$check" "$named_in_body"

tested="$(package tested '#[test(should_fail_with = "half does not double back")]
fn tampered_hint_refused_halve() {
    let _ = crate::halve::halve_core(4, 3);
}')"
row "fixture with every hint tested passes" 0 "" bash "$check" "$tested"

let_bound="$(package_with let_bound 'pub fn f(x: Field) -> Field {
    // Safety: checked by the caller.
    unsafe {
        let t = __a(x);
        t
    }
}' '')"
row "a hint bound by let inside its unsafe block fails" 1 "hint __a" bash "$check" "$let_bound"

block_comment="$(package_with block_comment 'pub fn f(x: Field) -> Field {
    unsafe { /* Safety: checked by the caller. */ __b(x) }
}' '')"
row "a hint after a block comment inside its unsafe block fails" 1 "hint __b" bash "$check" "$block_comment"

turbofish="$(package_with turbofish 'pub fn f(x: Field) -> Field {
    // Safety: checked by the caller.
    unsafe { helpers::__c::<Foo<3>, [u8; 2]>(x) }
}' '')"
row "a hint whose turbofish nests generics fails" 1 "hint __c" bash "$check" "$turbofish"

method="$(package_with method 'impl Thing {
    pub fn f(self, x: Field) -> Field {
        // Safety: checked by the caller.
        unsafe {
            self
                .__d(
                    x,
                )
        }
    }
}' '')"
row "a hint called as a method across lines fails" 1 "hint __d" bash "$check" "$method"

second="$(package_with second 'pub fn f(x: Field) -> (Field, Field) {
    // Safety: checked by the caller.
    unsafe { (__e(x), __f(x)) }
}' "$(tested_by e)")"
row "a second hint in one unsafe block fails" 1 "hint __f" bash "$check" "$second"

commented_test="$(package_with commented_test 'pub fn f(x: Field) -> Field {
    // Safety: checked by the caller.
    unsafe { __g(x) }
}' "/*
$(tested_by g)
*/")"
row "a tampered-hint test inside a block comment does not count" 1 "hint __g" bash "$check" "$commented_test"

every_form="$(package_with every_form 'pub fn f(x: Field) -> Field {
    // Safety: checked by the caller.
    unsafe {
        let t = __a(x);
        /* a comment */ __b(t);
        helpers::__c::<Foo<3>>(x);
        self
            .__d(x);
        (__e(x), __f(x))
    }
}' "$(for h in a b c d e f; do tested_by "$h"; done)")"
row "fixture with every swept form tested passes" 0 "" bash "$check" "$every_form"

raw_string="$(package_with raw_string 'pub fn greeting() -> str<2> {
    r"hi"
}' '')"
row "a raw string in library code is refused" 1 "src/lib.nr:2: raw string" bash "$check" "$raw_string"

raw_quote="$(package_with raw_quote 'pub fn f(x: Field) -> Field {
    let _s = r#"a"b"#;
    // Safety: checked by the caller.
    unsafe { __a(x) }
}' '')"
row "a raw string holding a quote is refused" 1 "src/lib.nr:2: raw string" bash "$check" "$raw_quote"

raw_fake_test="$(package_with raw_fake_test 'pub fn f(x: Field) -> Field {
    // Safety: checked by the caller.
    unsafe { __a(x) }
}' '#[test]
fn fixture() {
    let _s = r##"#[test(should_fail_with = "x")] fn tampered_hint_refused_a() {}"##;
}')"
row "a raw string holding a fake tampered_hint_refused_ declaration is refused" 1 \
  "src/tests/hints.nr:3: raw string" bash "$check" "$raw_fake_test"

test_fn_called="$(package_with test_fn_called 'pub fn uses_a_test_fn(x: Field) -> Field {
    helper(x)
}

#[test]
fn helper(x: Field) -> Field {
    // Safety: probe
    let y = unsafe { __double(x) };
    y
}

unconstrained fn __double(x: Field) -> Field {
    x * 2
}' '')"
row "a hint in a #[test] function that library code calls fails" 1 "src/lib.nr:8: hint __double" \
  bash "$check" "$test_fn_called"

silent="$(package_with silent 'pub fn f(x: Field) {
    // Safety: it only chooses an error message.
    unsafe { __check(x) };
}

unconstrained fn __check(x: Field) {
    assert(x != 0, "zero");
}' '')"
row "a hint declared with no return type passes" 0 "" bash "$check" "$silent"

both="$(package_with both 'pub fn f(x: Field) -> Field {
    // Safety: checked by the caller.
    unsafe { __z(x) }
}

unconstrained fn __z(x: Field) -> Field {
    x
}

mod other {
    unconstrained fn __z(x: Field) {
        assert(x != 0);
    }
}' '')"
row "a hint named both with and without a return type fails" 1 "hint __z" bash "$check" "$both"

path_to_silent="$(package_with path_to_silent 'pub fn f(x: Field) -> Field {
    // Safety: probe
    unsafe { dep::sq(x) }
}

mod m {
    unconstrained fn sq(x: Field) {
        assert(x != 0);
    }
}' '')"
row "a path call sharing its name with a hint that returns nothing fails" 1 "src/lib.nr:3: hint sq" \
  bash "$check" "$path_to_silent"

method_to_silent="$(package_with method_to_silent 'pub fn f(x: dep::Thing) -> Field {
    // Safety: probe
    unsafe { x.sq() }
}

mod m {
    unconstrained fn sq(x: Field) {
        assert(x != 0);
    }
}' '')"
row "a method call sharing its name with a hint that returns nothing fails" 1 "src/lib.nr:3: hint sq" \
  bash "$check" "$method_to_silent"

type_path="$(package_with type_path 'struct JSONThing {}

impl JSONThing {
    pub fn decode(x: Field) -> Field {
        // Safety: checked by the caller.
        unsafe { JSONThing::__decode(x) }
    }
}' "$(tested_by decode)")"
row "a Type::__hint call needs the test named for its type, not the bare hint" 1 \
  "src/lib.nr:6: hint __decode has no #[test(should_fail_with = ...)] fn tampered_hint_refused_decode_json_thing" \
  bash "$check" "$type_path"

typed_forms="$(package_with typed_forms 'struct JSONThing<let N: u32> {}
struct OtherThing<let N: u32> {}
struct Wrapper<let N: u32> {}

impl<let N: u32> JSONThing<N> {
    pub fn decode(x: impl Into<Field>) -> Field {
        // Safety: checked by the caller.
        unsafe { Self::__decode(x) }
    }
}

impl<let N: u32> Decode for OtherThing<N> {
    fn decode(x: Field) -> Field {
        // Safety: checked by the caller.
        unsafe { Self::__decode(x) }
    }
}

pub fn wrapped(x: Field) -> Field {
    // Safety: checked by the caller.
    unsafe { Wrapper::<3>::__decode(x) }
}' "$(for h in decode_json_thing decode_other_thing decode_wrapper; do tested_by "$h"; done)")"
row "Self:: in an impl, and a type with a turbofish, pass with the tests named for their types" 0 "" \
  bash "$check" "$typed_forms"

paren_callee="$(package_with paren_callee 'pub fn f(x: Field) -> Field {
    // Safety: probe
    unsafe { (__double)(x) }
}' "$(tested_by double)")"
row "a call through a parenthesised callee is refused" 1 "src/lib.nr:3: call whose callee is not a name" \
  bash "$check" "$paren_callee"

indexed_callee="$(package_with indexed_callee 'pub fn f(x: Field) -> Field {
    // Safety: probe
    unsafe { [__double][0](x) }
}' "$(tested_by double)")"
row "a call through an indexed callee is refused" 1 "src/lib.nr:3: call whose callee is not a name" \
  bash "$check" "$indexed_callee"

block_callee="$(package_with block_callee 'pub fn f(x: Field) -> Field {
    // Safety: probe
    unsafe {
        let y = { __double }(x);
        y
    }
}' "$(tested_by double)")"
row "a call through a block callee is refused" 1 "src/lib.nr:4: call whose callee is not a name" \
  bash "$check" "$block_callee"

tuple_callee="$(package_with tuple_callee 'pub fn f(x: Field) -> Field {
    let t = (__double, 0);
    // Safety: probe
    unsafe { t . 0 (x) }
}' "$(tested_by double)")"
row "a call through a tuple field is refused" 1 "src/lib.nr:4: call whose callee is not a name" \
  bash "$check" "$tuple_callee"

digit_name="$(package_with digit_name 'pub fn f(x: Field) -> Field {
    // Safety: checked by the caller.
    unsafe { __to_u8(x) }
}' "$(tested_by to_u8)")"
row "a hint whose name ends in a digit is a call by name" 0 "" bash "$check" "$digit_name"

outside_unsafe="$(package_with outside_unsafe 'fn g(x: Field) -> Field {
    x + 1
}

pub fn f(x: Field) -> Field {
    let fs = [g];
    // Safety: checked by the caller.
    let y = unsafe { __h(x) };
    (g)(fs[0](y))
}' "$(tested_by h)")"
row "a call through an expression outside an unsafe block passes" 0 "" bash "$check" "$outside_unsafe"

# A package with library `$2` in src/main.nr and the test module `$3` in src/tests.nr.
package_with_tests_module() {
  local dir="$work/$1"
  mkdir -p "$dir/src"
  printf '%s\n' "$2" > "$dir/src/main.nr"
  printf '%s\n' "$3" > "$dir/src/tests.nr"
  echo "$dir"
}

test_helper='pub fn helper(x: Field) -> Field {
    // Safety: probe
    unsafe { __double(x) }
}

unconstrained fn __double(x: Field) -> Field {
    x * 2
}'

tests_path="$(package_with_tests_module tests_path 'mod tests;

fn main(x: Field) -> pub Field {
    tests::helper(x)
}' "$test_helper")"
row "library code calling into a tests module is refused" 1 "src/main.nr:4: library code names the tests module" \
  bash "$check" "$tests_path"

tests_alias="$(package_with_tests_module tests_alias 'mod tests;
use crate::tests as t;

fn main(x: Field) -> pub Field {
    t::helper(x)
}' "$test_helper")"
row "library code aliasing a tests module is refused" 1 "src/main.nr:2: library code names the tests module" \
  bash "$check" "$tests_alias"

tests_declared="$(package_with_tests_module tests_declared 'mod tests;

fn main(x: Field) -> pub Field {
    count_tests(x)
}

fn count_tests(x: Field) -> Field {
    x
}' "$test_helper")"
row "library code declaring a tests module, or naming a function after tests, passes" 0 "" \
  bash "$check" "$tests_declared"

tests_in_tests="$(package_with tests_in_tests 'mod tests;

pub fn f(x: Field) -> Field {
    x
}' 'use crate::tests::helpers::make;

#[test]
fn uses_a_helper() {
    let _ = make(1);
}')"
row "test code naming a tests module passes" 0 "" bash "$check" "$tests_in_tests"

self_in_path_impl="$(package_with self_in_path_impl 'mod a {
    pub struct B { pub v: Field }
    pub struct C { pub v: Field }
}

impl a::B {
    unconstrained fn __dec(x: Field) -> Field { x }
    pub fn dec(x: Field) -> Field {
        // Safety: probe
        unsafe { Self::__dec(x) }
    }
}

impl a::C {
    unconstrained fn __dec(x: Field) -> Field { x + 1 }
    pub fn dec(x: Field) -> Field {
        // Safety: probe
        unsafe { Self::__dec(x) }
    }
}' "$(tested_by dec_a)")"
row "Self:: in impl a::B needs the test named for B, the type path's last segment" 1 \
  "src/lib.nr:10: hint __dec has no #[test(should_fail_with = ...)] fn tampered_hint_refused_dec_b" \
  bash "$check" "$self_in_path_impl"

qualified="$(package_with qualified 'struct B { v: Field }
struct C { v: Field }
trait Dec { unconstrained fn __dec(x: Field) -> Field; }
impl Dec for B { unconstrained fn __dec(x: Field) -> Field { x } }
impl Dec for C { unconstrained fn __dec(x: Field) -> Field { x + 1 } }

pub fn f(x: Field) -> Field {
    // Safety: probe
    let b = unsafe { <B as Dec>::__dec(x) };
    // Safety: probe
    let c = unsafe { <C as Dec>::__dec(x) };
    b + c
}' "$(tested_by dec)")"
row "<B as Dec>::__dec needs the test named for B" 1 \
  "src/lib.nr:9: hint __dec has no #[test(should_fail_with = ...)] fn tampered_hint_refused_dec_b" \
  bash "$check" "$qualified"

typed_paths="$(package_with typed_paths 'mod a {
    pub struct B<let N: u32> { pub v: [Field; N] }
    pub struct C<let N: u32> { pub v: [Field; N] }
}

pub struct D { pub v: Field }

pub trait Dec {
    unconstrained fn __dec(x: Field) -> Field;
}

impl<let N: u32> a::B<N> {
    unconstrained fn __dec(x: Field) -> Field { x }
    pub fn dec(x: Field) -> Field {
        // Safety: checked by the caller.
        unsafe { Self::__dec(x) }
    }
}

impl<let N: u32> Dec for a::C<N> {
    unconstrained fn __dec(x: Field) -> Field { x + 1 }
}

impl Dec for D {
    unconstrained fn __dec(x: Field) -> Field { x + 2 }
}

impl D {
    pub fn dec(x: Field) -> Field {
        // Safety: checked by the caller.
        unsafe { <Self as Dec>::__dec(x) }
    }
}

pub fn dec_c(x: Field) -> Field {
    // Safety: checked by the caller.
    unsafe { <a::C<3> as Dec>::__dec(x) }
}

pub struct E<T> { pub v: T }

impl<T> E<T> {
    unconstrained fn __dec(x: Field) -> Field { x + 3 }
}

pub fn dec_e(x: Field) -> Field {
    // Safety: checked by the caller.
    unsafe { E::<Field>::__dec(x) }
}' "$(for h in dec_b dec_c dec_d dec_e; do tested_by "$h"; done)")"
row "a type path, a type turbofish, <Type as Trait>:: and <Self as Trait>:: pass with the tests named for their types" 0 "" \
  bash "$check" "$typed_paths"

impl_in_tests="$(package_with_tests_module impl_in_tests 'mod tests;

pub struct S { pub x: Field }

fn main(x: Field) -> pub Field {
    S { x }.helper()
}' 'impl crate::S {
    pub fn helper(self) -> Field {
        // Safety: probe
        unsafe { __double(self.x) }
    }
}

unconstrained fn __double(x: Field) -> Field {
    x * 2
}')"
row "an impl block in a test file is refused" 1 "src/tests.nr:1: impl in a test file" \
  bash "$check" "$impl_in_tests"

trait_qualifier="$(package_with trait_qualifier 'struct B { v: Field }
struct C { v: Field }
trait Dec { unconstrained fn __dec(self) -> Field; }
impl Dec for B { unconstrained fn __dec(self) -> Field { self.v } }
impl Dec for C { unconstrained fn __dec(self) -> Field { self.v + 1 } }

pub fn f(x: Field) -> Field {
    // Safety: probe
    let b = unsafe { Dec::__dec(B { v: x }) };
    // Safety: probe
    let c = unsafe { Dec::__dec(C { v: x }) };
    b + c
}' "$(tested_by dec_dec)")"
row "a hint called through a trait is refused" 1 \
  "src/lib.nr:9: hint __dec called through Dec, not a struct the package declares" \
  bash "$check" "$trait_qualifier"

generic_qualifier="$(package_with generic_qualifier 'struct B { v: Field }
trait Dec { unconstrained fn __dec(x: Field) -> Field; }
impl Dec for B { unconstrained fn __dec(x: Field) -> Field { x } }

fn run<T: Dec>(x: Field) -> Field {
    // Safety: probe
    unsafe { T::__dec(x) }
}

pub fn f(x: Field) -> Field {
    run::<B>(x)
}' "$(tested_by dec_t)")"
row "a hint called through a type parameter is refused" 1 \
  "src/lib.nr:7: hint __dec called through T, not a struct the package declares" \
  bash "$check" "$generic_qualifier"

shadowed_silent="$(package_with shadowed_silent 'pub fn f(x: Field) -> Field {
    let __check = __double;
    // Safety: probe
    let y = unsafe { __check(x) };
    y
}

unconstrained fn __check(x: Field) {
    assert(x != 0, "zero");
}

unconstrained fn __double(x: Field) -> Field {
    x * 2
}' "$(tested_by double)")"
row "library code naming a hint with no return type other than to call or declare it is refused" 1 \
  "src/lib.nr:2: __check named other than to call or declare it" \
  bash "$check" "$shadowed_silent"

generic_silent="$(package_with generic_silent 'pub fn f(x: Field) {
    // Safety: it only chooses an error message.
    unsafe { __check::<3>(x) };
}

unconstrained fn __check<let N: u32>(x: Field) {
    assert(x != N as Field, "equal");
}' '')"
row "a generic hint declared with no return type passes" 0 "" bash "$check" "$generic_silent"

self_in_trait="$(package_with self_in_trait 'trait Dec {
    unconstrained fn __dec(x: Field) -> Field;
    fn dec(x: Field) -> Field {
        // Safety: probe
        unsafe { Self::__dec(x) }
    }
}' "$(tested_by dec_self)")"
row "Self:: outside an impl block is refused" 1 \
  "src/lib.nr:5: hint __dec called through Self, not a struct the package declares" \
  bash "$check" "$self_in_trait"

row "the repository passes" 0 "" bash -c "cd '$root' && bash scripts/check-hints.sh"

echo "check_hints: $passed rows passed, $failed failed"
[[ "$failed" == 0 ]]
