//! A lookup target packs a 200-bit hash, a 16-bit array index and a 16-bit parent
//! identity, each range-checked, so a lookup under a container of identity 256 or more
//! succeeds and no part spills into another; a key lookup under an array is refused;
//! and a forged key search witness is refused whatever it claims.
use crate::getters::{KeyHashable, search_for_key_in_map};
use crate::json::JSON;
use crate::KeySearchResult;

// {"b":[5,6]}: element 0 of the array carries the key hash of `b`, the last key seen.
#[test(should_fail_with = "adapter_entry_under: parent_id does not name an object")]
fn lookup_target_checked_key_b_under_the_array_b() {
    let json: JSON<16, 4, 16, 8, 2> = JSON::parse_json_from_string("{\"b\":[5,6]}");
    let array_b = 2; // the root object is identity 1, the array `b` identity 2
    let _ = json.adapter_entry_under(array_b, "b".as_bytes().get_keyhash::<2>());
}

// After `get_array("b")` the root is the array `b`, whose element 0 carries the key hash
// of `b`: a key lookup there would find the element, not a key.
#[test(should_fail_with = "cannot extract array elements via a key")]
fn lookup_target_checked_key_exists_on_an_array_root() {
    let json: JSON<16, 4, 16, 8, 2> = JSON::parse_json_from_string("{\"b\":[5,6]}");
    let array_b = json.get_array("b".as_bytes()).unwrap();
    let _ = array_b.key_exists("b".as_bytes());
}

// The hint for the parent's entry pointed at the root object instead of the array `b`:
// an object, but not the container the lookup names.
#[test(should_fail_with = "adapter_entry_under: parent_id does not name an object")]
fn lookup_target_checked_parent_hint_points_at_another_object() {
    let json: JSON<16, 4, 16, 8, 2> = JSON::parse_json_from_string("{\"b\":[5,6]}");
    let array_b = 2;
    let mut root_object_index = 0;
    for i in 0..8 {
        let (entry_type, _, parent) = json.adapter_entry_type_id_parent(i);
        if (entry_type == 2) & (parent == 0) {
            root_object_index = i;
        }
    }
    let keyhash = "b".as_bytes().get_keyhash::<2>();
    let target = keyhash + array_b * 0x100000000000000000000000000000000000000000000000000000000;
    // Safety: the honest key search witness; only the parent hint is tampered
    let search_result = unsafe { search_for_key_in_map(json.adapter_key_hashes(), target) };
    let _ = json.adapter_entry_under_inner(array_b, keyhash, search_result, root_object_index);
}

// Key `b` exists, but the witness says it does not, naming the two sorted entries on
// either side of it as adjacent neighbours of the target.
#[test(should_fail_with = "call to assert_max_bit_size")]
fn lookup_target_checked_forged_not_found_witness() {
    let json: JSON<16, 4, 16, 8, 2> = JSON::parse_json_from_string("{\"a\":1,\"b\":2}");
    let keyhash = "b".as_bytes().get_keyhash::<2>();
    let root_id = 1;
    let target = keyhash + root_id * 0x100000000000000000000000000000000000000000000000000000000;
    let key_hashes = json.adapter_key_hashes();
    let mut b_index = 0;
    for i in 0..8 {
        if key_hashes[i] == target {
            b_index = i;
        }
    }
    let lhs_index = if b_index == 0 { 0 } else { b_index - 1 };
    let forged = KeySearchResult {
        found: false,
        target_lt_smallest_entry: false,
        target_gt_largest_entry: false,
        lhs_index,
        rhs_index: lhs_index + 1,
    };
    let _ = json.adapter_key_exists_at_inner(keyhash, 0, root_id, forged);
}

// Key `b` exists; the witness says it does not and names the entries on either side of
// it, two apart, so the target falls strictly between their values.
#[test(should_fail_with = "key_exists: not-found witness entries are not adjacent")]
fn lookup_target_checked_forged_non_adjacent_witness() {
    let json: JSON<32, 5, 32, 8, 2> = JSON::parse_json_from_string("{\"a\":1,\"b\":2,\"c\":3}");
    let keyhash = "b".as_bytes().get_keyhash::<2>();
    let root_id = 1;
    let target = keyhash + root_id * 0x100000000000000000000000000000000000000000000000000000000;
    let key_hashes = json.adapter_key_hashes();
    let mut b_index = 0;
    for i in 0..8 {
        if key_hashes[i] == target {
            b_index = i;
        }
    }
    assert((b_index != 0) & (b_index != 7), "the test needs `b` between two entries");
    let forged = KeySearchResult {
        found: false,
        target_lt_smallest_entry: false,
        target_gt_largest_entry: false,
        lhs_index: b_index - 1,
        rhs_index: b_index + 1,
    };
    let _ = json.adapter_key_exists_at_inner(keyhash, 0, root_id, forged);
}

// {"a":1,"b":2,"c":3}, and the index of `b` in its sorted list, which must have an entry
// on either side of it.
fn three_keys() -> (JSON<32, 5, 32, 8, 2>, Field, u32) {
    let json: JSON<32, 5, 32, 8, 2> = JSON::parse_json_from_string("{\"a\":1,\"b\":2,\"c\":3}");
    let keyhash = "b".as_bytes().get_keyhash::<2>();
    let target = keyhash + 0x100000000000000000000000000000000000000000000000000000000;
    let key_hashes = json.adapter_key_hashes();
    let mut b_index = 0;
    for i in 0..8 {
        if key_hashes[i] == target {
            b_index = i;
        }
    }
    assert((b_index != 0) & (b_index != 7), "the test needs `b` between two entries");
    (json, keyhash, b_index)
}

// Key `b` exists; the witness says it is below every entry and names the largest entry
// as the one above it.
#[test(should_fail_with = "key_exists: target_lt_smallest_entry must point at index 0")]
fn lookup_target_checked_forged_below_every_entry() {
    let (json, keyhash, _) = three_keys();
    let forged = KeySearchResult {
        found: false,
        target_lt_smallest_entry: true,
        target_gt_largest_entry: false,
        lhs_index: 0,
        rhs_index: 7,
    };
    let _ = json.adapter_key_exists_at_inner(keyhash, 0, 1, forged);
}

// Key `b` exists; the witness says it is above every entry and names the entry below it
// as the largest.
#[test(should_fail_with = "key_exists: target_gt_largest_entry must point at the last index")]
fn lookup_target_checked_forged_above_every_entry() {
    let (json, keyhash, b_index) = three_keys();
    let forged = KeySearchResult {
        found: false,
        target_lt_smallest_entry: false,
        target_gt_largest_entry: true,
        lhs_index: b_index - 1,
        rhs_index: b_index,
    };
    let _ = json.adapter_key_exists_at_inner(keyhash, 0, 1, forged);
}

// Key `b` exists; the witness says found but names the entries on either side of it, so
// the lookup would return the entry of another key.
#[test(should_fail_with = "key_exists: a found witness must name one entry")]
fn lookup_target_checked_found_witness_names_two_entries() {
    let (json, keyhash, b_index) = three_keys();
    let forged = KeySearchResult {
        found: true,
        target_lt_smallest_entry: false,
        target_gt_largest_entry: false,
        lhs_index: b_index - 1,
        rhs_index: b_index + 1,
    };
    let _ = json.adapter_key_exists_at_inner(keyhash, 0, 1, forged);
}

// {"a":{"b":1}}: `b` sits under the object `a`, identity 2. Asked under the root,
// identity 1, with each part pushed past its width, the packed target is still that of
// `b` under `a`.
#[test(should_fail_with = "call to assert_max_bit_size")]
fn lookup_target_checked_keyhash_spills_into_the_parent() {
    let json: JSON<16, 4, 16, 8, 2> = JSON::parse_json_from_string("{\"a\":{\"b\":1}}");
    let keyhash = "b".as_bytes().get_keyhash::<2>();
    let two_pow_224 = 0x100000000000000000000000000000000000000000000000000000000;
    let _ = json.adapter_key_exists_at(keyhash + two_pow_224, 0, 1);
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn lookup_target_checked_array_index_spills_into_the_parent() {
    let json: JSON<16, 4, 16, 8, 2> = JSON::parse_json_from_string("{\"a\":{\"b\":1}}");
    let keyhash = "b".as_bytes().get_keyhash::<2>();
    let two_pow_16 = 0x10000;
    let _ = json.adapter_key_exists_at(keyhash, two_pow_16, 1);
}

// A key absent from the record, under a parent identity chosen so that the packed target
// is that of `b` under `a`.
#[test(should_fail_with = "call to assert_max_bit_size")]
fn lookup_target_checked_parent_id_chosen_to_match_another_entry() {
    let json: JSON<16, 4, 16, 8, 2> = JSON::parse_json_from_string("{\"a\":{\"b\":1}}");
    let two_pow_224 = 0x100000000000000000000000000000000000000000000000000000000;
    let b_under_a = "b".as_bytes().get_keyhash::<2>() + 2 * two_pow_224;
    let absent = "z".as_bytes().get_keyhash::<2>();
    let _ = json.adapter_key_exists_at(absent, 0, (b_under_a - absent) / two_pow_224);
}

global HIGH_IDENTITY_LENGTH: u32 = 784;

/// {"p":[255 empty arrays],"o":{"k":1}}: the root is identity 1, `p` identity 2, the
/// empty arrays 3 to 257, so `o` is identity 258.
fn high_identity_record() -> [u8; HIGH_IDENTITY_LENGTH] {
    let head = "{\"p\":[".as_bytes();
    let tail = "],\"o\":{\"k\":1}}".as_bytes();
    let mut doc: [u8; HIGH_IDENTITY_LENGTH] = [0; HIGH_IDENTITY_LENGTH];
    for i in 0..6 {
        doc[i] = head[i];
    }
    for n in 0..255 {
        doc[6 + 3 * n] = 91; // [
        doc[6 + 3 * n + 1] = 93; // ]
        if n != 254 {
            doc[6 + 3 * n + 2] = 44; // ,
        }
    }
    for i in 0..14 {
        doc[770 + i] = tail[i];
    }
    doc
}

#[test]
fn lookup_target_checked_accepted() {
    let json: JSON<1024, 37, 1024, 272, 2> = JSON::parse_json(high_identity_record());
    let object_o = 258;
    let (exists, entry_type, _, _, pointer, length) =
        json.adapter_entry_under(object_o, "k".as_bytes().get_keyhash::<2>());
    assert(exists);
    let number_token = 8;
    assert_eq(entry_type, number_token);
    let value: [u8; 1] = json.adapter_value_bytes(pointer, length);
    assert_eq(value[0], 49); // 1
}
