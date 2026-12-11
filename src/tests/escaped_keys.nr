//! A record with an escape sequence or a byte of 0x80 or more inside any object key is
//! refused, so no two spellings of one key can coexist: not through an escape, and not
//! through invalid UTF-8 that a lenient decoder turns into U+FFFD. Both parse inside a
//! value.
use crate::json::JSON;

type Record = JSON<32, 5, 32, 16, 2>;

// {"a":1,"\u0061":2}
#[test(should_fail_with = "an object key holds an escape sequence or a non-ASCII byte")]
fn escaped_key_refused_two_spellings() {
    let _: Record = JSON::parse_json_from_string("{\"a\":1,\"\\u0061\":2}");
}

// {"\u0061":1}
#[test(should_fail_with = "an object key holds an escape sequence or a non-ASCII byte")]
fn escaped_key_refused_unicode_escape() {
    let _: Record = JSON::parse_json_from_string("{\"\\u0061\":1}");
}

// {"a\"b":1}
#[test(should_fail_with = "an object key holds an escape sequence or a non-ASCII byte")]
fn escaped_key_refused_quote() {
    let _: Record = JSON::parse_json_from_string("{\"a\\\"b\":1}");
}

// {"a\/b":1}
#[test(should_fail_with = "an object key holds an escape sequence or a non-ASCII byte")]
fn escaped_key_refused_solidus() {
    let _: Record = JSON::parse_json_from_string("{\"a\\/b\":1}");
}

// {"a\\b":1}
#[test(should_fail_with = "an object key holds an escape sequence or a non-ASCII byte")]
fn escaped_key_refused_backslash() {
    let _: Record = JSON::parse_json_from_string("{\"a\\\\b\":1}");
}

// {"a\nb":1}
#[test(should_fail_with = "an object key holds an escape sequence or a non-ASCII byte")]
fn escaped_key_refused_letter_escape() {
    let _: Record = JSON::parse_json_from_string("{\"a\\nb\":1}");
}

// {"\xff":1,"\xfe":2}: two invalid UTF-8 keys, one key U+FFFD to a lenient decoder
#[test(should_fail_with = "an object key holds an escape sequence or a non-ASCII byte")]
fn escaped_key_refused_two_invalid_utf8_keys() {
    let _: Record = JSON::parse_json([123, 34, 255, 34, 58, 49, 44, 34, 254, 34, 58, 50, 125]);
}

// {"\xef\xbf\xbd":1,"\xff":2}: U+FFFD spelled in UTF-8, and an invalid byte decoding to it
#[test(should_fail_with = "an object key holds an escape sequence or a non-ASCII byte")]
fn escaped_key_refused_replacement_character_and_invalid_utf8() {
    let _: Record = JSON::parse_json([
        123, 34, 239, 191, 189, 34, 58, 49, 44, 34, 255, 34, 58, 50, 125,
    ]);
}

// {"a":1, "\xff" \n :2}: whitespace between a key and its colon
#[test(should_fail_with = "an object key holds an escape sequence or a non-ASCII byte")]
fn escaped_key_refused_whitespace_before_the_colon() {
    let _: Record = JSON::parse_json([
        123, 34, 97, 34, 58, 49, 44, 32, 34, 255, 34, 32, 10, 32, 58, 50, 125,
    ]);
}

// {"a":"\u0061"}
#[test]
fn escaped_key_refused_accepted() {
    let json: Record = JSON::parse_json_from_string("{\"a\":\"\\u0061\"}");
    let value: BoundedVec<u8, 6> = json.get_string_unchecked("a".as_bytes());
    assert_eq(value.len(), 6);
}

// {"a":"\xff"}
#[test]
fn escaped_key_refused_accepted_non_ascii_value() {
    let json: Record = JSON::parse_json([123, 34, 97, 34, 58, 34, 255, 34, 125]);
    let value: BoundedVec<u8, 1> = json.get_string_unchecked("a".as_bytes());
    assert_eq(value.get(0), 255);
}
