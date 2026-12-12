//! Slicing packed bytes splits a byte offset into a limb and a byte within it, and a
//! limb into the bytes before and after a cut. Each split is the one the input fixes,
//! whatever the hint returns. Each row first hands the core the honest split, then the
//! tampered one, so only the tampering can make it fail.
use crate::_string_tools::slice_packed_field::{__slice_field, divmod_31_inner, slice_field_inner};

global TWO_POW_128: Field = 0x100000000000000000000000000000000;

// 100 = 3 * 31 + 7, claimed as 4 * 31 + 7.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_divmod() {
    let _ = divmod_31_inner(100, 3, 7);
    let _ = divmod_31_inner(100, 4, 7);
}

// 93 = 3 * 31, claimed as 2 * 31 + 31: a remainder that fits in 5 bits and recomposes.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_divmod_remainder_of_31() {
    let _ = divmod_31_inner(93, 3, 0);
    let _ = divmod_31_inner(93, 2, 31);
}

// 100 = 3 * 31 + 7, claimed as 2 * 31 + 38: a remainder that recomposes but needs 6 bits.
#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_divmod_remainder_too_wide() {
    let _ = divmod_31_inner(100, 3, 7);
    let _ = divmod_31_inner(100, 2, 38);
}

/// 31 bytes, 0x01 to 0x1f, packed into one limb.
fn limb() -> Field {
    let mut f: Field = 0;
    for i in 0..31 {
        f = f * 256 + (i + 1) as Field;
    }
    f
}

// The limb cut after 11 bytes, one chunk claimed one greater.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_slice_field() {
    let f = limb();
    // Safety: the hint's honest output, which the row then alters
    let mut chunks = unsafe { __slice_field(f, 11) };
    let _ = slice_field_inner(f, 11, chunks);
    chunks[2] += 1;
    let _ = slice_field_inner(f, 11, chunks);
}

// The limb cut after no bytes, so every chunk is tail and the 128-bit chunk is the
// lowest: a unit moved into it from the 64-bit chunk above still recomposes the limb.
#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_slice_field_unit_moved() {
    let f = limb();
    // Safety: the hint's honest output, which the row then alters
    let mut chunks = unsafe { __slice_field(f, 0) };
    let _ = slice_field_inner(f, 0, chunks);
    chunks[4] += TWO_POW_128;
    chunks[3] -= 1;
    let _ = slice_field_inner(f, 0, chunks);
}
