global PLO: Field = 0x2833E84879B9709143E1F593F0000001;

pub(crate) global PLO_200_felt: Field = 0x29B85045B68181585D2833E84879B9709143E1F593F0000001;
pub(crate) global PHI_54_felt: Field = 0x30644E72E131A0;
global TWO_POW_200: Field = 0x100000000000000000000000000000000000000000000000000;
struct Slice200 {
    hihi: u64, // 7 bytes
    hilo: u64, // 7 bytes
    lohi: u64, // 7 bytes
    lolo: u32, // 4 bytes
}
global PLO_200: Slice200 = Slice200 {
    hihi: 0x29B85045B68181,
    hilo: 0x585D2833E84879,
    lohi: 0xB9709143E1F593,
    lolo: 0xF0000001,
};

unconstrained fn __slice_200_bits_from_field(f: Field) -> (Field, Field, bool) {
    let b: [u8; 32] = f.to_be_bytes();

    let mut res200: Slice200 = Slice200 { hihi: 0, hilo: 0, lohi: 0, lolo: 0 };
    let mut res54: u64 = 0;
    for i in 0..7 {
        res200.hihi <<= 8;
        res200.hilo <<= 8;
        res200.lohi <<= 8;
        res200.hihi += b[i + 7] as u64;
        res200.hilo += b[i + 14] as u64;
        res200.lohi += b[i + 21] as u64;
    }
    for i in 0..4 {
        res200.lolo <<= 8;
        res200.lolo += b[28 + i] as u32;
    }
    for i in 0..7 {
        res54 <<= 8;
        res54 += b[i] as u64;
    }

    let mut lo: Field = res200.hihi as Field; // 56 bits
    lo *= 0x100000000000000; // 56 + 56 bits
    lo += res200.hilo as Field; // 56 + 56 bits
    lo *= 0x100000000000000; // 56 + 56 + 56 bits
    lo += res200.lohi as Field; // 56 + 56 + 56 bits = 168 bits
    lo *= 0x100000000; // 56 + 56 + 56 + 32 bits = 200 bits?
    lo += res200.lolo as Field;

    let hi = res54 as Field;

    // (p - 1) - x: the check bounds the split by p - 1, and the low limb of p is
    // 0xF0000001, so subtracting 1 borrows nothing
    let mut PLO = PLO_200;
    PLO.lolo -= 1;
    let mut borrow: bool = false;
    borrow = PLO.lolo < res200.lolo;
    PLO.lohi -= borrow as u64;
    borrow = PLO.lohi < res200.lohi;
    PLO.hilo -= borrow as u64;
    borrow = PLO.hilo < res200.hilo;
    PLO.hihi -= borrow as u64;
    borrow = PLO.hihi < res200.hihi;
    (lo, hi, borrow)
}

pub fn slice_200_bits_from_field(f: Field) -> Field {
    // Safety: `slice_200_bits_from_field_inner` checks the split
    let (lo, hi, borrow) = unsafe { __slice_200_bits_from_field(f) };
    slice_200_bits_from_field_inner(f, lo, hi, borrow)
}

/// The constrained core of `slice_200_bits_from_field`, taking the hint's split of
/// `f` into its low 200 bits `lo`, its high bits `hi`, and `borrow`, the borrow of
/// `(p - 1) - lo` in the low 200 bits, which is set exactly when `lo >= PLO_200`.
pub(crate) fn slice_200_bits_from_field_inner(
    f: Field,
    lo: Field,
    hi: Field,
    borrow: bool,
) -> Field {
    // checks that lo and hi are the correct slices of f
    assert(
        hi * TWO_POW_200 + lo == f,
        "slice_200_bits_from_field: the split does not recompose its input",
    );
    // checks that lo and hi are the correct bit sizes
    lo.assert_max_bit_size::<200>();
    hi.assert_max_bit_size::<56>();
    // `hi * 2^200 + lo <= p - 1` as integers. `PHI_54 * 2^200 + PLO_200` is p
    // itself, and a non-strict bound against it would admit p as a second split
    // of 0.
    let lo_diff = PLO_200_felt - 1 - lo + (borrow as Field * TWO_POW_200);
    let hi_diff = PHI_54_felt - hi - borrow as Field;
    lo_diff.assert_max_bit_size::<200>();
    hi_diff.assert_max_bit_size::<56>();
    lo
}
