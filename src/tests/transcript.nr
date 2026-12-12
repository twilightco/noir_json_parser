//! The transcript the parser reads is the one the bytes produce, whatever the
//! transcript hints say. `build_transcript_inner` ties each pushed raw entry to the byte
//! it was scanned from; `capture_missing_tokens_inner` ties each entry of the updated
//! transcript to its raw entry or to the token the raw entry is missing, and holds every
//! slot past the length empty.
use crate::enums::Token::{BEGIN_OBJECT_TOKEN, END_OBJECT_TOKEN};
use crate::json::{__capture_missing_tokens, JSON};
use crate::json_entry::JSONEntryPacked;
use crate::transcript_entry::TranscriptEntry;

type Record = JSON<16, 4, 16, 8, 2>;

global TWO_POW_8: Field = 0x100;
global TWO_POW_16: Field = 0x10000;

/// `{"a":1}`, parsed. Its raw transcript is `{`, `"a"`, `:`, `1`: the `}` after the
/// number is a token the scan misses, and the updated transcript inserts it.
fn record() -> Record {
    JSON::parse_json_from_string("{\"a\":1}")
}

/// The record as `build_transcript` leaves it, and the honest updated transcript.
fn after_the_scan() -> (Record, [Field; 16]) {
    let parsed = record();
    let scanned = parsed.build_transcript_inner(parsed.raw_transcript);
    // Safety: the hint's honest output, which each row then alters
    let updated =
        unsafe { __capture_missing_tokens(scanned.raw_transcript, scanned.transcript_length) };
    (scanned, updated)
}

// The key's raw entry, its index one byte off.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_build_transcript() {
    let parsed = record();
    let mut raw = parsed.raw_transcript;
    raw[1] += TWO_POW_16;
    let _ = parsed.build_transcript_inner(raw);
}

// The `}` the updated transcript inserts after the number, left out.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_capture_missing_tokens() {
    let (mut scanned, mut updated) = after_the_scan();
    assert(TranscriptEntry::from_field(updated[4]).token == END_OBJECT_TOKEN as Field);
    updated[4] = 0;
    scanned.capture_missing_tokens_inner(updated);
}

// The key's entry copied from its raw entry, its index one byte off.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_capture_missing_tokens_entry_changed() {
    let (mut scanned, mut updated) = after_the_scan();
    updated[1] += TWO_POW_8;
    scanned.capture_missing_tokens_inner(updated);
}

// Sixteen spaces hold no token. Read through `capture_missing_tokens`'s core, an updated
// transcript of `{}` would make the record an empty object, so any key would read as
// absent: the tail check refuses it.
#[test(should_fail_with = "capture_missing_tokens: non-empty transcript tail")]
fn capture_missing_tokens_tail_refused() {
    let spaces = Record {
        json: [32; 16],
        json_packed: [0; 4],
        raw_transcript: [0; 16],
        transcript: [0; 16],
        transcript_length: 0,
        key_data: [0; 8],
        key_hashes: [0; 8],
        layer_type_of_root: 0,
        root_id: 1,
        root_index_in_transcript: 0,
        json_entries_packed: [JSONEntryPacked::default(); 8],
        unsorted_json_entries_packed: [JSONEntryPacked::default(); 8],
    };
    let mut scanned = spaces.build_transcript_inner([0; 16]);
    assert(scanned.transcript_length == 0);

    let mut empty_object: [Field; 16] = [0; 16];
    empty_object[0] =
        TranscriptEntry { token: BEGIN_OBJECT_TOKEN as Field, index: 0, length: 0 }.to_field();
    empty_object[1] =
        TranscriptEntry { token: END_OBJECT_TOKEN as Field, index: 1, length: 0 }.to_field();
    scanned.capture_missing_tokens_inner(empty_object);
}
