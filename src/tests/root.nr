//! The root index names the record's one root entry, whatever the root hint says. In
//! `{"a":[{"x":"y"}],"b":1}` a root index naming the array `a` would make the object
//! inside it the record's root, so a root-level read of `x` would find `y`.
use crate::json::JSON;
use crate::json_entry::JSONEntry;

type Record = JSON<32, 5, 32, 16, 2>;

global ARRAY_TYPE: Field = 4;

fn record() -> Record {
    JSON::parse_json_from_string("{\"a\":[{\"x\":\"y\"}],\"b\":1}")
}

/// The index of the record's one array entry.
fn array_index(json: Record) -> u32 {
    let mut found = 0;
    let mut count = 0;
    for i in 0..16 {
        let entry: JSONEntry = json.json_entries_packed[i].into();
        if entry.entry_type == ARRAY_TYPE {
            found = i;
            count += 1;
        }
    }
    assert(count == 1);
    found
}

#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_find_root_entry() {
    let mut json = record();
    let index = array_index(json);
    json.set_root_entry_inner(index);
}

// The sort leaves slot 0 empty, and an empty slot decodes with parent 0, so only the
// check that the named entry is not empty refuses it.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_find_root_entry_empty_entry() {
    let mut json = record();
    assert(json.json_entries_packed[0].value == 0);
    json.set_root_entry_inner(0);
}
