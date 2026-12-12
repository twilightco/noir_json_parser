//! A packed field decodes into exactly one set of parts, whatever decomposition the
//! hint hands the decoder's core. Each decoder has a row that hands it the parts of
//! another value, which only the recomposition refuses. Where the parts are range
//! checked, a second row moves one unit between two adjacent parts, so the parts still
//! add up to the input and only a range check refuses them.
use crate::json_entry::{JSONContextStackEntry, JSONEntry};
use crate::keymap::KeyIndexData;
use crate::token_flags::TokenFlags;
use crate::transcript_entry::{RawTranscriptEntry, ScanData, TranscriptEntry, ValidationFlags};

global TWO_POW_8: Field = 0x100;
global TWO_POW_16: Field = 0x10000;
global TWO_POW_24: Field = 0x1000000;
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
fn tampered_hint_refused_from_field_json_entry() {
    let honest = object_entry();
    let mut parts = honest;
    parts.num_children += 1;
    let _ = JSONEntry::from_field_inner(honest.to_field(), parts);
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_from_field_json_entry_unit_moved() {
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
fn tampered_hint_refused_split_child_pointer_from_field_json_entry() {
    let (f, lo, child_pointer, hi) = child_pointer_split();
    let _ = JSONEntry::extract_child_pointer_inner(f, lo, child_pointer, hi + 1);
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_split_child_pointer_from_field_json_entry_unit_moved() {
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

// A table entry that marks a grammar error carries the error at bit 24, above the three
// flags. No set of flags adds up to it, so a hint that reports no error is refused.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_from_field_validation_flags() {
    let no_error =
        ValidationFlags { push_layer: false, push_layer_type_of_root: false, pop_layer: false };
    let _ = ValidationFlags::from_field_inner(TWO_POW_24, no_error);
}

/// The raw entry of a 3-byte string at byte 1, pushed from string capture on its
/// closing quote.
fn raw_entry() -> RawTranscriptEntry {
    RawTranscriptEntry { encoded_ascii: 256 + 34, index: 1, length: 3 }
}

#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_from_field_raw_transcript_entry() {
    let honest = raw_entry();
    let mut parts = honest;
    parts.length += 1;
    let _ = RawTranscriptEntry::from_field_inner(honest.to_field(), parts);
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_from_field_raw_transcript_entry_unit_moved() {
    let honest = raw_entry();
    let mut parts = honest;
    parts.encoded_ascii += TWO_POW_16;
    parts.index -= 1;
    let _ = RawTranscriptEntry::from_field_inner(honest.to_field(), parts);
}

// The scan token is not range checked, so moving the push flag's unit into it still
// adds up; the next table read refuses that token, and the last byte's mode is checked
// once the scan ends. Dropping the flag without moving its unit is refused here.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_from_field_scan_data() {
    let honest = ScanData { scan_token: 1, push_transcript: true, increase_length: false };
    let f = honest.scan_token + TWO_POW_8;
    let mut parts = honest;
    parts.push_transcript = false;
    let _ = ScanData::from_field_inner(f, parts);
}

/// The transcript entry of a 3-byte string at byte 1.
fn transcript_entry() -> TranscriptEntry {
    TranscriptEntry { token: 2, index: 1, length: 3 }
}

#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_from_field_transcript_entry() {
    let honest = transcript_entry();
    let mut parts = honest;
    parts.index += 1;
    let _ = TranscriptEntry::from_field_inner(honest.to_field(), parts);
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_from_field_transcript_entry_unit_moved() {
    let honest = transcript_entry();
    let mut parts = honest;
    parts.token += TWO_POW_8;
    parts.index -= 1;
    let _ = TranscriptEntry::from_field_inner(honest.to_field(), parts);
}

#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_from_field_token_flags() {
    let honest = TokenFlags {
        create_json_entry: true,
        is_end_of_object_or_array: false,
        is_start_of_object_or_array: false,
        new_context: false,
        is_key_token: false,
        is_value_token: true,
        preserve_num_entries: true,
    };
    let mut parts = honest;
    parts.create_json_entry = false;
    let _ = TokenFlags::from_field_inner(honest.to_field(), parts);
}

/// The key of a 1-byte key at byte 2, in the object of identity 1.
fn key_index() -> KeyIndexData {
    KeyIndexData { json_index: 2, json_length: 1, parent_id: 1, array_index: 0 }
}

#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_from_field_key_index_data() {
    let honest = key_index();
    let mut parts = honest;
    parts.json_length += 1;
    let _ = KeyIndexData::from_field_inner(honest.to_field(), parts);
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_from_field_key_index_data_unit_moved() {
    let honest = key_index();
    let mut parts = honest;
    parts.parent_id += TWO_POW_16;
    parts.json_index -= 1;
    let _ = KeyIndexData::from_field_inner(honest.to_field(), parts);
}
