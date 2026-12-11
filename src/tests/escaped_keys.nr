//! A record with an escape sequence inside any object key is refused, so no two
//! spellings of one key can coexist. An escape inside a value parses.
use crate::json::JSON;

type Record = JSON<32, 5, 32, 16, 2>;

// {"a":1,"\u0061":2}
#[test(should_fail_with = "an object key holds an escape sequence")]
fn escaped_key_refused_two_spellings() {
    let _: Record = JSON::parse_json_from_string("{\"a\":1,\"\\u0061\":2}");
}

// {"\u0061":1}
#[test(should_fail_with = "an object key holds an escape sequence")]
fn escaped_key_refused_unicode_escape() {
    let _: Record = JSON::parse_json_from_string("{\"\\u0061\":1}");
}

// {"a\"b":1}
#[test(should_fail_with = "an object key holds an escape sequence")]
fn escaped_key_refused_quote() {
    let _: Record = JSON::parse_json_from_string("{\"a\\\"b\":1}");
}

// {"a\/b":1}
#[test(should_fail_with = "an object key holds an escape sequence")]
fn escaped_key_refused_solidus() {
    let _: Record = JSON::parse_json_from_string("{\"a\\/b\":1}");
}

// {"a\\b":1}
#[test(should_fail_with = "an object key holds an escape sequence")]
fn escaped_key_refused_backslash() {
    let _: Record = JSON::parse_json_from_string("{\"a\\\\b\":1}");
}

// {"a\nb":1}
#[test(should_fail_with = "an object key holds an escape sequence")]
fn escaped_key_refused_letter_escape() {
    let _: Record = JSON::parse_json_from_string("{\"a\\nb\":1}");
}

// {"a":"\u0061"}
#[test]
fn escaped_key_refused_accepted() {
    let json: Record = JSON::parse_json_from_string("{\"a\":\"\\u0061\"}");
    let value: BoundedVec<u8, 6> = json.get_string_unchecked("a".as_bytes());
    assert_eq(value.len(), 6);
}
