//! The key sort's output is its input in ascending order, whatever its three hints
//! return: the sorted list, the position each input moved to, and for each position the
//! input that moved there. Each tampered row first hands the core the honest outputs,
//! then the tampered ones, so only the tampering can make it fail.
use crate::key_sort::sort_key_hashes_inner;

global INPUT: [Field; 4] = [30, 10, 20, 0];
global SORTED: [Field; 4] = [0, 10, 20, 30];
// 30 moved to position 3, 10 to 1, 20 to 2, 0 to 0
global POSITIONS: [u32; 4] = [3, 1, 2, 0];
// position 0 holds input 3, position 1 input 1, position 2 input 2, position 3 input 0
global INVERSE: [u32; 4] = [3, 1, 2, 0];

#[test]
fn shuffle_accepts_an_honest_permutation() {
    let result = sort_key_hashes_inner(INPUT, SORTED, POSITIONS, INVERSE);
    assert_eq(result.sorted, SORTED);
    assert_eq(result.sort_indices, POSITIONS);
}

// 10 and 20 swapped, with positions and their inverse that match the swapped list, so
// only the adjacent-pair check refuses it.
#[test(should_fail_with = "call to assert_max_bit_size")]
fn tampered_hint_refused_quicksort_explicit() {
    let _ = sort_key_hashes_inner(INPUT, SORTED, POSITIONS, INVERSE);
    let _ = sort_key_hashes_inner(INPUT, [0, 20, 10, 30], [3, 2, 1, 0], [3, 2, 1, 0]);
}

// The positions of 30 and 10 swapped. The positions are still a permutation and the
// inverse matches them, so only the check that each input sits at its position refuses
// it.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_get_shuffle_indices() {
    let _ = sort_key_hashes_inner(INPUT, SORTED, POSITIONS, INVERSE);
    let _ = sort_key_hashes_inner(INPUT, SORTED, [1, 3, 2, 0], [3, 0, 2, 1]);
}

// The input at position 1 claimed to be input 2.
#[test(should_fail_with = "Failed constraint")]
fn tampered_hint_refused_get_index() {
    let _ = sort_key_hashes_inner(INPUT, SORTED, POSITIONS, INVERSE);
    let _ = sort_key_hashes_inner(INPUT, SORTED, POSITIONS, [3, 2, 2, 0]);
}

// The lie that matters: positions that are not one to one. Two inputs of 10 claim the
// same position, which leaves position 3 unclaimed, so 10 can be dropped and 20
// duplicated: the list is ascending and each input sits at its position, and only the
// check that every position is some input's refuses it.
global REPEATED: [Field; 4] = [20, 10, 10, 0];
global REPEATED_SORTED: [Field; 4] = [0, 10, 10, 20];

#[test(should_fail_with = "Failed constraint")]
fn mutate_shuffle_with_a_non_injective_index_array_is_rejected() {
    let _ = sort_key_hashes_inner(REPEATED, REPEATED_SORTED, [3, 1, 2, 0], [3, 1, 2, 0]);
    let _ = sort_key_hashes_inner(REPEATED, [0, 10, 20, 20], [2, 1, 1, 0], [3, 1, 0, 0]);
}

// The same, with the inverse chosen to try to cover the gap. No choice works:
// `inverse[3]` must name an input at position 3, and none is.
#[test(should_fail_with = "Failed constraint")]
fn mutate_shuffle_cannot_be_rescued_by_a_different_inverse() {
    let _ = sort_key_hashes_inner(REPEATED, REPEATED_SORTED, [3, 1, 2, 0], [3, 1, 2, 0]);
    let _ = sort_key_hashes_inner(REPEATED, [0, 10, 20, 20], [2, 1, 1, 0], [3, 2, 0, 1]);
}

// A genuine permutation, but the list is not the input under it: 30 became 99.
#[test(should_fail_with = "Failed constraint")]
fn mutate_shuffle_with_a_value_swapped_is_rejected() {
    let _ = sort_key_hashes_inner(INPUT, SORTED, POSITIONS, INVERSE);
    let _ = sort_key_hashes_inner(INPUT, [0, 10, 20, 99], POSITIONS, INVERSE);
}

// A position past the end is refused, not wrapped: with one input naming a fifth
// position, four inputs cannot cover the four there are.
#[test(should_fail_with = "Failed constraint")]
fn mutate_shuffle_with_an_out_of_range_index_is_rejected() {
    let _ = sort_key_hashes_inner(INPUT, SORTED, POSITIONS, INVERSE);
    let _ = sort_key_hashes_inner(INPUT, SORTED, [4, 1, 2, 0], [3, 1, 2, 0]);
}
