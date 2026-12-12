//! `slice_200_bits_from_field` returns the low 200 bits of `f`, and no other split of
//! `f` passes: `p` itself, `PHI_54 * 2^200 + PLO_200`, is a split of 0.
use crate::_string_tools::slice_field::{
    PHI_54_felt, PLO_200_felt, slice_200_bits_from_field, slice_200_bits_from_field_inner,
};

// 0 split as p: the high and low parts of the modulus.
#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_slice_200_bits_from_field() {
    let _ = slice_200_bits_from_field_inner(0, PLO_200_felt, PHI_54_felt, false);
}

// The same split with the borrow set: the low bound then passes, and only the high bound
// refuses it.
#[test(should_fail_with = "call to assert_max_bit_size")]
fn low_bits_unique_zero_split_as_the_modulus_with_a_borrow() {
    let _ = slice_200_bits_from_field_inner(0, PLO_200_felt, PHI_54_felt, true);
}

// A split of 5 that adds up to 6: every bound holds, and only the recomposition refuses it.
#[test(should_fail_with = "slice_200_bits_from_field: the split does not recompose its input")]
fn low_bits_unique_split_of_another_value() {
    let _ = slice_200_bits_from_field_inner(5, 6, 0, false);
}

#[test]
fn low_bits_unique_accepted() {
    let two_pow_200 = 0x100000000000000000000000000000000000000000000000000;
    assert_eq(slice_200_bits_from_field(0), 0);
    // p - 1, the largest value: its low 200 bits sit one below those of p
    assert_eq(slice_200_bits_from_field(-1), PLO_200_felt - 1);
    // low 200 bits equal to those of p, high bits below those of p
    assert_eq(slice_200_bits_from_field(PLO_200_felt), PLO_200_felt);
    assert_eq(slice_200_bits_from_field(two_pow_200 + PLO_200_felt), PLO_200_felt);
    // low 200 bits above those of p
    assert_eq(slice_200_bits_from_field(two_pow_200 - 1), two_pow_200 - 1);
}
