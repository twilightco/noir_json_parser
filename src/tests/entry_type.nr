//! An entry's packed field decomposes into exactly one id, parent index and type, so
//! no hint reports a lower type than the record holds.
use crate::json::JSON;
use crate::json_entry::JSONEntry;

type Record = JSON<32, 5, 32, 16, 2>;

global TWO_POW_32: Field = 0x100000000;
global TWO_POW_120: Field = 0x1000000000000000000000000000000;
global TWO_POW_152: Field = 0x100000000000000000000000000000000000000;
global OBJECT_TYPE: Field = 2;
global ARRAY_TYPE: Field = 4;
global NUMBER_TYPE: Field = 8;

fn record() -> Record {
    JSON::parse_json_from_string("{\"x\":7,\"arr\":[\"a\",\"b\"]}")
}

/// The packed entry of the one entry of type `t`, and that entry's honest
/// `(id, parent_index, mid)`, read through the unique full decode.
fn entry_of_type(json: Record, t: Field) -> (Field, Field, Field, Field) {
    let mut found = (0, 0, 0, 0);
    let mut count = 0;
    for i in 0..16 {
        let f = json.json_entries_packed[i].value;
        let entry: JSONEntry = json.json_entries_packed[i].into();
        if entry.entry_type == t {
            let mid = (f - entry.id - entry.parent_index * 0x10000 - t * TWO_POW_152) / TWO_POW_32;
            found = (f, entry.id, entry.parent_index, mid);
            count += 1;
        }
    }
    assert(count == 1);
    found
}

/// Reports the entry of type `t` as an object: `(id, parent_index, mid + (t - 2) * 2^120, 2)`
/// recomposes to the same packed field.
fn report_as_object(t: Field) {
    let (f, id, parent_index, mid) = entry_of_type(record(), t);
    let _ = JSONEntry::extract_entry_type_id_and_parent_index_inner(
        f,
        id,
        parent_index,
        mid + (t - OBJECT_TYPE) * TWO_POW_120,
        OBJECT_TYPE,
    );
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_extract_entry_type_id_and_parent_index_from_field_json_entry() {
    report_as_object(ARRAY_TYPE);
}

#[test(should_fail_with = "call to assert_max_bit_size")]
fn entry_type_reported_truly_number_reported_as_an_object() {
    report_as_object(NUMBER_TYPE);
}

#[test]
fn entry_type_reported_truly_accepted() {
    let json = record();
    for i in 0..16 {
        let (full_type, _, _, _) = json.adapter_entry_at(i);
        let (reported_type, _, _) = json.adapter_entry_type_id_parent(i);
        assert_eq(reported_type, full_type);
    }
}
