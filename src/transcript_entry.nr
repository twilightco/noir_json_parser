pub(crate) struct ValidationFlags {
    pub(crate) push_layer: bool,
    pub(crate) push_layer_type_of_root: bool,
    pub(crate) pop_layer: bool,
}

impl ValidationFlags {
    pub(crate) fn to_field(self) -> Field {
        self.push_layer as Field
            + self.push_layer_type_of_root as Field * 0x100
            + self.pop_layer as Field * 0x10000
    }

    unconstrained fn __from_field(f: Field) -> Self {
        let bytes: [u8; 4] = f.to_be_bytes();
        let push_layer = bytes[3] != 0;
        let push_layer_type_of_root = bytes[2] != 0;
        let pop_layer = bytes[1] != 0;
        let error = bytes[0] as Field;

        assert(error == 0, "ValidationFlags: grammar error");
        // we are doing something very degenerate here.
        // in `validate_tokens` update a `depth` parameter via `depth = depth + push_layer - pop_layer`
        // we index a size-32 array `parent_layer_stack` using the `depth_parameter` immediately after updating `depth`
        // i.e. we implicitly validate `push_layer < 32`
        // If the Prover incorrectly generates the `push_layer` witness via encoding any other flag data within it,
        // an out of bounds error will be triggered
        // n.b. reason for doing this is that by only having 3 flags stored in our lookup table,
        // we can extract them all with 1 add gate. combined with 2 bool checks = 3 gates instead of 5/6 gates if we had 4 flags
        ValidationFlags { push_layer, push_layer_type_of_root, pop_layer }
    }

    // 3 gates
    pub(crate) fn from_field(f: Field) -> Self {
        // Safety: `from_field_inner` checks the flags recompose `f`
        let r = unsafe { ValidationFlags::__from_field(f) };
        ValidationFlags::from_field_inner(f, r)
    }

    /// The constrained core of `from_field`, taking the hint's flags.
    pub(crate) fn from_field_inner(f: Field, r: Self) -> Self {
        // checks the input field is a valid combination of the outputs of the decomposition d dddddd
        assert_eq(r.to_field(), f);
        r
    }
}

pub(crate) struct RawTranscriptEntry {
    pub(crate) encoded_ascii: Field,
    pub(crate) index: Field,
    pub(crate) length: Field,
}

impl RawTranscriptEntry {
    pub(crate) fn new() -> Self {
        RawTranscriptEntry { encoded_ascii: 0, index: 0, length: 0 }
    }

    pub(crate) fn to_field(self) -> Field {
        self.encoded_ascii + self.index * 0x10000 + self.length * (0x100000000)
    }

    unconstrained fn __from_field(felt: Field) -> Self {
        let slices: [u8; 6] = felt.to_be_bytes(); // 2 gates + 1.25 + 2 = 5.25
        let length = slices[1] as Field + slices[0] as Field * 0x100;
        let index = slices[3] as Field + slices[2] as Field * 0x100;
        let encoded_ascii = slices[5] as Field + slices[4] as Field * 0x100;
        Self { encoded_ascii, index, length }
    }
    // 2 gates to add bytes into sum
    // 1.25 gates for range checks
    // 2 gates to get u16s
    // 5.25 gates total
    pub(crate) fn from_field(felt: Field) -> Self {
        // Safety: `from_field_inner` range-checks every part and recomposes `felt` from them
        let result = unsafe { RawTranscriptEntry::__from_field(felt) };
        RawTranscriptEntry::from_field_inner(felt, result)
    }

    /// The constrained core of `from_field`, taking the hint's decomposition of `felt`.
    pub(crate) fn from_field_inner(felt: Field, result: Self) -> Self {
        result.length.assert_max_bit_size::<16>();
        result.index.assert_max_bit_size::<16>();
        result.encoded_ascii.assert_max_bit_size::<14>();
        assert_eq(result.to_field(), felt);
        result
    }
}

pub(crate) struct TranscriptEntry {
    pub(crate) token: Field,
    pub(crate) index: Field,
    pub(crate) length: Field,
}

pub(crate) struct ScanData {
    pub(crate) scan_token: Field,
    pub(crate) push_transcript: bool,
    pub(crate) increase_length: bool,
}

impl ScanData {
    unconstrained fn __from_field(f: Field) -> Self {
        let bytes: [u8; 6] = f.to_le_bytes();

        let scan_token: Field = bytes[0] as Field;
        let push_transcript = bytes[1] != 0;
        let increase_length = bytes[2] != 0;
        // byte 3 used to carry "the previous byte was a backslash", which is now a scan
        // mode of its own; everything above the flags is the error marker.
        let error = bytes[3] as Field + bytes[4] as Field * 0x100 + bytes[5] as Field * 0x10000;
        assert(error == 0, "ScanData: Invalid token");
        ScanData { scan_token, push_transcript, increase_length }
    }

    pub(crate) fn from_field(f: Field) -> Self {
        // Safety: `from_field_inner` checks the parts recompose `f`
        let result = unsafe { ScanData::__from_field(f) };
        ScanData::from_field_inner(f, result)
    }

    /// The constrained core of `from_field`, taking the hint's decomposition of `f`.
    /// `scan_token` is not range checked: a split that moves a flag's unit into it still
    /// recomposes `f`, and the caller's next `JSON_CAPTURE_TABLE` read, or its check of
    /// the final scan mode, refuses the token it then holds.
    pub(crate) fn from_field_inner(f: Field, result: Self) -> Self {
        // checks the input field is a valid combination of the outputs of the decomposition
        assert(
            result.scan_token
                + result.push_transcript as Field * 0x100
                + result.increase_length as Field * 0x10000
                == f,
        );
        result
    }
}

pub(crate) struct PostProcessScanData {
    pub(crate) token: Field,
    pub(crate) new_grammar: Field,
    pub(crate) scan_token: Field,
}
impl PostProcessScanData {
    pub(crate) fn from_field(f: Field) -> Self {
        let bytes: [u8; 3] = f.to_be_bytes();
        let token = bytes[2] as Field;
        let new_grammar = bytes[1] as Field;
        let scan_token = bytes[0] as Field;
        PostProcessScanData { token, new_grammar, scan_token }
    }
}
impl TranscriptEntry {
    pub(crate) fn new() -> Self {
        TranscriptEntry { token: 0, index: 0, length: 0 }
    }
    pub(crate) fn to_field(self) -> Field {
        self.token + self.index * 0x100 + self.length * (0x1000000)
    }
    unconstrained fn __from_field(felt: Field) -> Self {
        let slices: [u8; 5] = felt.to_be_bytes(); // 2 gates + 1.25 + 2 = 5.25
        let length = slices[1] as Field + slices[0] as Field * 256;
        let index = slices[3] as Field + slices[2] as Field * 256;
        let token = slices[4] as Field;
        Self { token, index, length }
    }
    // 5.25 gates
    pub(crate) fn from_field(felt: Field) -> Self {
        // Safety: `from_field_inner` range-checks every part and recomposes `felt` from them
        let result = unsafe { TranscriptEntry::__from_field(felt) };
        TranscriptEntry::from_field_inner(felt, result)
    }

    /// The constrained core of `from_field`, taking the hint's decomposition of `felt`.
    pub(crate) fn from_field_inner(felt: Field, result: Self) -> Self {
        // checks that length is in range
        result.length.assert_max_bit_size::<16>();
        // checks that index is in range
        result.index.assert_max_bit_size::<16>();
        // checks that token is in range
        result.token.assert_max_bit_size::<8>();
        // checks that the input is a valid combination of the outputs of the decomposition
        assert_eq(result.to_field(), felt);
        result
    }
}
