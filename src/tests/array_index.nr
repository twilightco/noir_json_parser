//! An array getter refuses an index of 2^16 or more before comparing it with the
//! array's length, so -1 never reads a neighbouring container whatever the comparison
//! hint says. Each row reads `b` at index -1 through a getter's constrained core with
//! the hint's predicate forced true.
use crate::json::JSON;

type Record = JSON<32, 5, 32, 16, 2>;

global MINUS_ONE: Field = -1;

#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_array_index_in_range() {
    // {"a":[10,20],"b":[30,40]}: b[-1] would be 20, the last element of a
    let json: Record = JSON::parse_json_from_string("{\"a\":[10,20],\"b\":[30,40]}");
    let b = json.get_array("b".as_bytes()).unwrap();
    let _ = b.get_entry_from_array_inner(MINUS_ONE, true);
}

// The string getters refuse a number before they reach the index, so their rows read
// string elements: b[-1] would be "q", the last element of a.
fn strings() -> Record {
    JSON::parse_json_from_string("{\"a\":[\"p\",\"q\"],\"b\":[\"r\",\"s\"]}")
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn array_index_refused_string_getter() {
    let b = strings().get_array("b".as_bytes()).unwrap();
    let _: Option<BoundedVec<u8, 1>> = b.get_string_from_array_inner(MINUS_ONE, true);
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn array_index_refused_unchecked_string_getter() {
    let b = strings().get_array("b".as_bytes()).unwrap();
    let _: BoundedVec<u8, 1> = b.get_string_from_array_unchecked_inner(MINUS_ONE, true);
}
