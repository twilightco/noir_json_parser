use crate::enums::CaptureMode::{NUM_CAPTURE_MODES, NUM_PUSHING_CAPTURE_MODES};
use crate::json_tables::ASCII_TO_TOKEN_TABLE;
use crate::json_tables::JSON_CAPTURE_TABLE;
use crate::json_tables::PROCESS_RAW_TRANSCRIPT_TABLE;
use crate::json_tables::TOKEN_FLAGS_TABLE;
use crate::json_tables::TOKEN_VALIDATION_TABLE;
use super::{
    capture_sub_tables, generate_token_flags_table, make_ascii_to_token_table,
    make_json_capture_table, make_process_raw_transcript_table, make_token_validation_table,
};

#[test]
fn test_generate_token_flags_table() {
    // Safety: test code
    unsafe {
        let r = generate_token_flags_table();
        assert(r == TOKEN_FLAGS_TABLE);
    }
}

/// `ASCII_TO_TOKEN_TABLE` and `PROCESS_RAW_TRANSCRIPT_TABLE` are sized to
/// `NUM_PUSHING_CAPTURE_MODES * 256`, not `NUM_CAPTURE_MODES * 256`, because they are
/// indexed by the `mode * 256 + byte` of a transcript entry. That is only sound while
/// every mode that can push a transcript entry sorts below the line: a pushing mode
/// above it would read past the end of both tables on a perfectly valid document.
///
/// Nothing in the type system holds the ordering, so hold it here.
#[test]
fn test_pushing_modes_come_first() {
    // Safety: test code
    unsafe {
        let sub = capture_sub_tables();
        for i in NUM_PUSHING_CAPTURE_MODES..NUM_CAPTURE_MODES {
            for j in 0..128 {
                assert(
                    !sub.push_transcript[i][j],
                    "a capture mode above NUM_PUSHING_CAPTURE_MODES can push a transcript entry",
                );
            }
        }
    }
}

/// ...and the line is not slack either: every mode below it really does push something,
/// so the two tables are no bigger than they need to be.
#[test]
fn test_no_idle_mode_below_the_pushing_line() {
    // Safety: test code
    unsafe {
        let sub = capture_sub_tables();
        for i in 0..NUM_PUSHING_CAPTURE_MODES {
            let mut pushes = false;
            for j in 0..128 {
                pushes |= sub.push_transcript[i][j];
            }
            assert(pushes, "a capture mode below NUM_PUSHING_CAPTURE_MODES never pushes");
        }
    }
}

#[test]
fn test_make_json_capture_table() {
    // Safety: test code
    unsafe {
        let r = make_json_capture_table();
        assert(r == JSON_CAPTURE_TABLE);
    }
}

#[test]
fn test_make_validation_flags() {
    // Safety: test code
    unsafe {
        let f = make_token_validation_table();
        assert(f == TOKEN_VALIDATION_TABLE);
    }
}
#[test]
fn test_make_ascii_to_token_table() {
    // Safety: test code
    unsafe {
        let r = make_ascii_to_token_table();
        assert(r == ASCII_TO_TOKEN_TABLE);
    }
}

#[test]
fn test_make_process_raw_transcript_table() {
    // Safety: test code
    unsafe {
        let r = make_process_raw_transcript_table();
        assert(r == PROCESS_RAW_TRANSCRIPT_TABLE);
    }
}

// Emitters for the generated tables in `src/json_tables.nr`.
//
// The `test_make*` tests above only *verify* that the committed tables still
// match the sub-tables; the original implementation has no way of *printing* a new table after the
// sub-tables change. These tests do. The regeneration cycle is:
//
//   nargo test --show-output emit_table_ | grep '^EMIT ' > /tmp/tables.txt
//   python3 <splicer> /tmp/tables.txt src/json_tables.nr
//   nargo test test_make        # the verifiers become the regression check
//
// `json_tables.nr` is generated: never hand-edit it.
//
// A format string cannot index an array, hence the temporary `v`.
#[test]
fn emit_table_json_capture() {
    // Safety: test code
    unsafe {
        let r = make_json_capture_table();
        for i in 0..r.len() {
            let v = r[i];
            println(f"EMIT JSON_CAPTURE_TABLE {i} {v}");
        }
    }
}

#[test]
fn emit_table_ascii_to_token() {
    // Safety: test code
    unsafe {
        let r = make_ascii_to_token_table();
        for i in 0..r.len() {
            let v = r[i];
            println(f"EMIT ASCII_TO_TOKEN_TABLE {i} {v}");
        }
    }
}

#[test]
fn emit_table_process_raw_transcript() {
    // Safety: test code
    unsafe {
        let r = make_process_raw_transcript_table();
        for i in 0..r.len() {
            let v = r[i];
            println(f"EMIT PROCESS_RAW_TRANSCRIPT_TABLE {i} {v}");
        }
    }
}

#[test]
fn emit_table_token_validation() {
    // Safety: test code
    unsafe {
        let r = make_token_validation_table();
        for i in 0..r.len() {
            let v = r[i];
            println(f"EMIT TOKEN_VALIDATION_TABLE {i} {v}");
        }
    }
}

#[test]
fn emit_table_token_flags() {
    // Safety: test code
    unsafe {
        let r = generate_token_flags_table();
        for i in 0..r.len() {
            let v = r[i];
            println(f"EMIT TOKEN_FLAGS_TABLE {i} {v}");
        }
    }
}
