//! The key sort: `noir_sort::sort_advanced` over key hashes with the 240-bit comparator,
//! its hints run here so that a test can hand the checks their outputs.
use crate::_comparison_tools::lt::{assert_lte_240_bit, lte_field_240_bit};
use noir_sort::quicksort::quicksort_explicit::quicksort as quicksort_explicit;
use noir_sort::SortResult;

/// Sorts `input` ascending and returns, for each input, the position it moved to:
/// `sorted[sort_indices[i]] == input[i]`. The order is the integer order only for values
/// below 2^240.
pub(crate) fn sort_key_hashes<let N: u32>(input: [Field; N]) -> SortResult<Field, N> {
    // Safety: `sort_key_hashes_inner` checks the list is ascending and holds the input
    let sorted = unsafe { quicksort_explicit(input, lte_field_240_bit) };
    // Safety: `sort_key_hashes_inner` checks each input sits at its position
    let shuffle_indices = unsafe { __get_shuffle_indices(input, sorted) };
    let mut inverse: [u32; N] = [0; N];
    for i in 0..N {
        // Safety: `sort_key_hashes_inner` checks the position it names is `i`
        inverse[i] = unsafe { __get_index(shuffle_indices, i) };
    }
    sort_key_hashes_inner(input, sorted, shuffle_indices, inverse)
}

/// The constrained core of `sort_key_hashes`, taking the hints' sorted list, the position
/// each input moved to, and for each position the input that moved there.
pub(crate) fn sort_key_hashes_inner<let N: u32>(
    input: [Field; N],
    sorted: [Field; N],
    shuffle_indices: [u32; N],
    inverse: [u32; N],
) -> SortResult<Field, N> {
    // Every position is some input's, so the positions are a permutation...
    for i in 0..N {
        assert_eq(shuffle_indices[inverse[i]], i);
    }
    // ...and each input sits at its position.
    for i in 0..N {
        assert_eq(sorted[shuffle_indices[i]], input[i]);
    }
    for i in 0..N - 1 {
        assert_lte_240_bit(sorted[i], sorted[i + 1]);
    }
    SortResult { sorted, sort_indices: shuffle_indices }
}

// The two hints below are noir_check_shuffle v0.2.1's, which that crate keeps private.

unconstrained fn __get_shuffle_indices<T, let N: u32>(lhs: [T; N], rhs: [T; N]) -> [u32; N]
where
    T: std::cmp::Eq,
{
    let mut shuffle_indices: [u32; N] = [0; N];

    let mut shuffle_mask: [bool; N] = [false; N];
    for i in 0..N {
        let mut found = false;
        for j in 0..N {
            if ((shuffle_mask[j] == false) & (!found)) {
                if (lhs[i] == rhs[j]) {
                    found = true;
                    shuffle_indices[i] = j;
                    shuffle_mask[j] = true;
                }
            }
            if (found) {
                continue;
            }
        }
        assert(found == true, "check_shuffle, lhs and rhs arrays do not contain equivalent values");
    }

    shuffle_indices
}

unconstrained fn __get_index<let N: u32>(indices: [u32; N], idx: u32) -> u32 {
    let mut result = 0;
    for i in 0..N {
        if (indices[i] == idx) {
            result = i;
            break;
        }
    }
    result
}
