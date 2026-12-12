//! A packed field decodes into exactly one set of parts, whatever decomposition the
//! hint hands the decoder's core. Each decoder has a row that hands it the parts of
//! another value, which only the recomposition refuses. Where the parts are range
//! checked, a second row moves one unit between two adjacent parts, so the parts still
//! add up to the input and only a range check refuses them.
use crate::json_entry::{JSONContextStackEntry, JSONEntry};

global TWO_POW_16: Field = 0x10000;
global TWO_POW_80: Field = 0x100000000000000000000;

/// An object with two children, inside the root object.
fn object_entry() -> JSONEntry {
    JSONEntry {
        entry_type: 2,
        id: 2,
        parent_index: 1,
        array_pointer: 0,
        child_pointer: 3,
        num_children: 2,
        json_pointer: 5,
        json_length: 0,
    }
}

#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_from_field() {
    let honest = object_entry();
    let mut parts = honest;
    parts.num_children += 1;
    let _ = JSONEntry::from_field_inner(honest.to_field(), parts);
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_from_field_unit_moved() {
    let honest = object_entry();
    let mut parts = honest;
    parts.id += TWO_POW_16;
    parts.parent_index -= 1;
    let _ = JSONEntry::from_field_inner(honest.to_field(), parts);
}

/// The object entry's packed field, split around its child pointer as
/// `(lo, child_pointer, hi)`.
fn child_pointer_split() -> (Field, Field, Field, Field) {
    let e = object_entry();
    let lo = e.id + e.parent_index * TWO_POW_16 + e.array_pointer * 0x10000000000000000;
    let hi = e.num_children
        + e.json_pointer * TWO_POW_16
        + e.json_length * 0x100000000
        + e.entry_type * 0x100000000000000;
    (e.to_field(), lo, e.child_pointer, hi)
}

#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_split_child_pointer_from_field() {
    let (f, lo, child_pointer, hi) = child_pointer_split();
    let _ = JSONEntry::extract_child_pointer_inner(f, lo, child_pointer, hi + 1);
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_split_child_pointer_from_field_unit_moved() {
    let (f, lo, child_pointer, hi) = child_pointer_split();
    let _ = JSONEntry::extract_child_pointer_inner(f, lo + TWO_POW_80, child_pointer - 1, hi);
}

/// The stack entry of an object at transcript index 7 holding two entries, its key at
/// index 1 and 3 bytes long.
fn stack_entry() -> JSONContextStackEntry {
    JSONContextStackEntry {
        num_entries: 2,
        context: 0,
        current_key_index_and_length: 1 + 3 * TWO_POW_16,
        json_index: 7,
        current_identity: 1,
    }
}

#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_from_field_json_context_stack_entry() {
    let honest = stack_entry();
    let mut parts = honest;
    parts.num_entries += 1;
    let _ = JSONContextStackEntry::from_field_inner(honest.to_field(), parts);
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_from_field_json_context_stack_entry_unit_moved() {
    let honest = stack_entry();
    let mut parts = honest;
    parts.current_identity += TWO_POW_16;
    parts.json_index -= 1;
    let _ = JSONContextStackEntry::from_field_inner(honest.to_field(), parts);
}
