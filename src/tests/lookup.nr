//! A lookup target packs a 200-bit hash, a 16-bit array index and a 16-bit parent
//! identity, each range-checked, so a lookup under a container of identity 256 or more
//! succeeds; and a key lookup under an array is refused.
use crate::getters::KeyHashable;
use crate::json::JSON;

// {"b":[5,6]}: element 0 of the array carries the key hash of `b`, the last key seen.
#[test(should_fail_with = "adapter_entry_under: parent_id does not name an object")]
fn lookup_target_checked_key_b_under_the_array_b() {
    let json: JSON<16, 4, 16, 8, 2> = JSON::parse_json_from_string("{\"b\":[5,6]}");
    let array_b = 2; // the root object is identity 1, the array `b` identity 2
    let _ = json.adapter_entry_under(array_b, "b".as_bytes().get_keyhash::<2>());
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
    let _ = json.adapter_entry_under_inner(
        array_b,
        "b".as_bytes().get_keyhash::<2>(),
        root_object_index,
    );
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
