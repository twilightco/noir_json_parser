//! An object that holds one key twice is refused at any depth, whatever hint the
//! prover passes to the duplicate check; one key in two different objects is not a
//! duplicate.
use crate::json::JSON;

type Record = JSON<32, 5, 32, 16, 2>;

// {"a":1,"a":2}
fn repeated_key() -> Record {
    JSON::parse_json_from_string("{\"a\":1,\"a\":2}")
}

#[test(should_fail_with = "assert_no_duplicate_keys: duplicate key in the record")]
fn duplicate_key_refused_whatever_the_hint_honest_hint() {
    repeated_key().assert_no_duplicate_keys();
}

// The prefix of length 1 with the all-ones mask at boundary 0: every adjacent pair
// would be skipped, so no duplicate is ever seen.
#[test(should_fail_with = "get_validity_flags: the first flag must be set exactly when the boundary is non-zero")]
fn duplicate_key_refused_whatever_the_hint_hint_marks_no_duplicate() {
    repeated_key().assert_no_duplicate_keys_inner(1, [1; 16]);
}

// No padding prefix at all: the sorted list always starts with the forced 0, so a hint
// that claims none is refused.
#[test(should_fail_with = "assert_no_duplicate_keys: empty padding prefix")]
fn duplicate_key_refused_whatever_the_hint_empty_padding_prefix() {
    repeated_key().assert_no_duplicate_keys_inner(0, [0; 16]);
}

// The prefix stretched over all 16 slots, both `a` entries included, with the honest
// mask of that boundary (15).
#[test(should_fail_with = "call to assert_max_bit_size")]
fn duplicate_key_refused_whatever_the_hint_hint_points_at_another_entry() {
    let mut mask: [u32; 16] = [1; 16];
    mask[15] = 0;
    repeated_key().assert_no_duplicate_keys_inner(16, mask);
}

#[test(should_fail_with = "assert_no_duplicate_keys: duplicate key in the record")]
fn duplicate_key_refused_whatever_the_hint_duplicate_inside_a_nested_object() {
    let json: Record = JSON::parse_json_from_string("{\"o\":{\"a\":1,\"a\":2}}");
    json.assert_no_duplicate_keys();
}

#[test(should_fail_with = "assert_no_duplicate_keys: duplicate key in the record")]
fn duplicate_key_refused_whatever_the_hint_duplicate_inside_an_array_element() {
    let json: Record = JSON::parse_json_from_string("[{\"a\":1,\"a\":2}]");
    json.assert_no_duplicate_keys();
}

#[test]
fn duplicate_key_refused_whatever_the_hint_accepted() {
    // the same key in two sibling objects
    let siblings: Record = JSON::parse_json_from_string("{\"x\":{\"a\":1},\"y\":{\"a\":2}}");
    siblings.assert_no_duplicate_keys();

    // the same key in two elements of one array
    let elements: Record = JSON::parse_json_from_string("[{\"a\":1},{\"a\":2}]");
    elements.assert_no_duplicate_keys();
}
