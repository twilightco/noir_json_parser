// Exercise typed and raw getters from outside the library.
fn main(text: [u8; 256], key: [u8; 6]) -> pub [u64; 6] {
    let json: json_parser::JSONGeneric<256, 12, 64, 33, 2> =
        json_parser::JSONGeneric::parse_json(text);
    json.assert_no_duplicate_keys();

    // The input key is "user  ". Both lookups must ignore the two padding bytes.
    let user_key = BoundedVec::from_parts(key, 4);
    let user: BoundedVec<u8, 31> = json.get_string_unchecked(user_key);
    let raw: json_parser::JSONValue<31> = json.get_value(user_key).unwrap();
    assert(raw.is_string());
    assert_eq(user.len(), 3);
    assert_eq(user, raw.value);

    let amount = json.get_number_unchecked("amount".as_bytes());
    let flag = json.get_literal_unchecked("flag".as_bytes());
    let list = json.get_array_unchecked("list".as_bytes());
    let first: json_parser::JSONValue<31> = list.get_value_from_array_unchecked(0);
    assert(first.is_number());
    assert_eq(first.value.len(), 1);

    [
        amount,
        flag.to_bool() as u64,
        user.get(0) as u64,
        user.get(1) as u64,
        user.get(2) as u64,
        first.value.get(0) as u64,
    ]
}
