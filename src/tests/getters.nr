//! A getter that finds a key by its index, or lists the root's keys by theirs, reads the
//! keys the record holds, whatever indices the hint returns.
use crate::getters::KeyHashable;
use crate::json::JSON;
use crate::json_entry::JSONEntry;

type Record = JSON<32, 5, 32, 8, 2>;

global TWO_POW_224: Field = 0x100000000000000000000000000000000000000000000000000000000;

fn record() -> Record {
    JSON::parse_json_from_string("{\"a\":1,\"b\":2}")
}

/// What the getters look up for `key` at the root of `json`.
fn target(json: Record, key: [u8; 1]) -> Field {
    key.get_keyhash::<2>() + json.root_id * TWO_POW_224
}

/// The slot of `target` in the sorted key hashes.
fn index_of(json: Record, target: Field) -> u32 {
    let mut found = 0;
    for i in 0..8 {
        if json.key_hashes[i] == target {
            found = i;
        }
    }
    found
}

// `a` looked up at the slot of `b`.
#[test(should_fail_with = "get_json_entry_unchecked: key not found")]
fn tampered_hint_refused_find_key_in_map() {
    let json = record();
    let b = index_of(json, target(json, "b".as_bytes()));
    let _ = json.get_json_entry_unchecked_inner(target(json, "a".as_bytes()), b);
}

/// The slots of the root's keys, in document order: the honest hint's answer.
fn root_key_slots(json: Record) -> [Field; 4] {
    let mut slots: [Field; 4] = [0; 4];
    let mut count = 0;
    for i in 0..8 {
        let entry: JSONEntry = json.unsorted_json_entries_packed[i].into();
        if entry.parent_index == json.root_id {
            slots[count] = i as Field;
            count += 1;
        }
    }
    assert(count == 2);
    slots
}

// `a` listed twice and `b` not at all: both slots belong to the root, so only the
// strict ascent refuses the repeat.
#[test(should_fail_with = "get_keys_at_root: returned indices are not strictly increasing")]
fn tampered_hint_refused_get_keys_at_root() {
    let json = record();
    let mut slots = root_key_slots(json);
    slots[1] = slots[0];
    let _: BoundedVec<BoundedVec<u8, 1>, 4> =
        json.get_keys_at_root_inner(BoundedVec::from_parts(slots, 2));
}

// `b` left out: the one slot left belongs to the root and nothing repeats, so only the
// count of the root's children refuses it.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_get_keys_at_root_key_left_out() {
    let json = record();
    let mut slots = root_key_slots(json);
    slots[1] = 0;
    let _: BoundedVec<BoundedVec<u8, 1>, 4> =
        json.get_keys_at_root_inner(BoundedVec::from_parts(slots, 1));
}
