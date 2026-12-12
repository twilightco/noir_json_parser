use crate::_string_tools::slice_packed_field::slice_field;
use crate::_string_tools::slice_packed_field::slice_fields;

mod get_last_limb_path {
    use crate::_string_tools::slice_packed_field::get_last_limb_path;

    #[test]
    fn returns_expected_values() {
        // test cases taken from documentation on `LAST_LIMB_PATH`, note that indices are offset by 1 from
        // the value passed to `get_last_limb_path`.
        let mut test_cases: [[bool; 36]] = [[false; 36]; 36];
        for i in 0..36 {
            test_cases[i] = [false; 36];
            for j in 0..i {
                test_cases[i][j] = true;
            }
        }
        for i in 0..35 {
            let path = get_last_limb_path::<36>(i as Field);
            let expected_path = test_cases[i];
            assert_eq(
                path,
                test_cases[i],
                f"Expected {path} to equal {expected_path} for index {i}",
            );
        }
    }
}

unconstrained fn build_slices_for_test<let N: u32>(
    bytes: [u8; N],
    start: u32,
    num_bytes: u32,
) -> [Field; 3] {
    let mut slices: [Field; 3] = [0; 3];
    for i in 0..3 {
        for k in 0..31 {
            let idx = i * 31 + k;
            slices[i] *= 0x100;
            if (idx < num_bytes) {
                slices[i] += bytes[idx + start] as Field;
            }
        }
    }
    slices
}

#[test]
fn test_slice_fields_nolength() {
    let text: [u8; 1405] = "Charlie is genius, right. He's made from a million pieces of old bubble gum. Imagine that! In the summer of 1976, on his way home from an Alice Cooper concert, Charlie started to melt onto the pavement. It was too hot in L.A., and he melted like a pink bitch. Luckily though, there was Eric Phillips, a local crocodile who dabbled in black magic. He took pity on Charlie and scraped him off the floor with a pair of fish slicers. He poured him into an antique soup ladle, and boarded his magic carpet. Destination: Alaska! Eric Phillips decided to refreeze Charlie, but in his cold-blooded reptilian haste, he refroze him into to the shape of a Hoover. Charlie wasn't fazed though, he just zoomed about the place, sucking up Inuits. Ha ha! Oh. The Inuits didn't mind; they loved it in Charlie's pink, tight warm belly pouch, and they refused to come out. Charlie said, \"I'm cool with that,\" and set fire to a posh hammer to make it official. he downside was that the Inuits suffocated immediately. It was air-tight in there. Charlie panicked and fired the tiny Inuit bullets into Eric's crocodile peepers. The green shape was frozen. After a quick drink, Charlie stole Eric Phillips's magic carpet and left for Seattle. Charlie was racked with guilt: he'd killed 50 Inuits, noone needs that. He decided to spend the rest of his life putting small hairstyles onto boots, monkey nuts, trumpets and spanners."
        .as_bytes();
    let mut slices: [Field; 46 + 3] = [0; 46 + 3];
    for i in 0..46 {
        for j in 0..31 {
            let idx = i * 31 + j;
            slices[i] *= 0x100;
            if (idx < 1405) {
                slices[i] += text[idx] as Field;
            }
        }
    }
    // let start_byte = 26;
    let num_bytes = 0;
    let start_byte: u32 = 0;
    // Safety: this is a test
    let expected_slices: [Field; 3] = unsafe { build_slices_for_test(text, start_byte, num_bytes) };
    let result_slices: [Field; 3] = slice_fields(slices, start_byte as Field, num_bytes as Field);
    assert(result_slices == expected_slices);
}

#[test]
fn test_slice_fields() {
    let text: [u8; 1405] = "Charlie is genius, right. He's made from a million pieces of old bubble gum. Imagine that! In the summer of 1976, on his way home from an Alice Cooper concert, Charlie started to melt onto the pavement. It was too hot in L.A., and he melted like a pink bitch. Luckily though, there was Eric Phillips, a local crocodile who dabbled in black magic. He took pity on Charlie and scraped him off the floor with a pair of fish slicers. He poured him into an antique soup ladle, and boarded his magic carpet. Destination: Alaska! Eric Phillips decided to refreeze Charlie, but in his cold-blooded reptilian haste, he refroze him into to the shape of a Hoover. Charlie wasn't fazed though, he just zoomed about the place, sucking up Inuits. Ha ha! Oh. The Inuits didn't mind; they loved it in Charlie's pink, tight warm belly pouch, and they refused to come out. Charlie said, \"I'm cool with that,\" and set fire to a posh hammer to make it official. he downside was that the Inuits suffocated immediately. It was air-tight in there. Charlie panicked and fired the tiny Inuit bullets into Eric's crocodile peepers. The green shape was frozen. After a quick drink, Charlie stole Eric Phillips's magic carpet and left for Seattle. Charlie was racked with guilt: he'd killed 50 Inuits, noone needs that. He decided to spend the rest of his life putting small hairstyles onto boots, monkey nuts, trumpets and spanners."
        .as_bytes();
    let mut slices: [Field; 46 + 3] = [0; 46 + 3];
    for i in 0..46 {
        for j in 0..31 {
            let idx = i * 31 + j;
            slices[i] *= 0x100;
            if (idx < 1405) {
                slices[i] += text[idx] as Field;
            }
        }
    }
    // let start_byte = 26;
    let byte_sizes: [u32; 10] = [0, 1, 5, 30, 31, 32, 47, 61, 62, 90];

    let byte_positions: [u32; 18] =
        [0, 1, 14, 15, 16, 20, 28, 29, 30, 31, 32, 33, 38, 40, 55, 60, 61, 62];

    for i in 0..10 {
        let num_bytes = byte_sizes[i];
        for j in 0..18 {
            let start_byte: u32 = byte_positions[j];
            // Safety: this is a test
            let expected_slices: [Field; 3] =
                unsafe { build_slices_for_test(text, start_byte, num_bytes) };
            let result_slices: [Field; 3] =
                slice_fields(slices, start_byte as Field, num_bytes as Field);
            assert(result_slices == expected_slices);
        }

        for j in 0..18 {
            let start_byte: u32 = text.len() - num_bytes - byte_positions[j];
            let expected_slices: [Field; 3] =
                // Safety: this is a test
                unsafe { build_slices_for_test(text, start_byte, num_bytes) };
            let result_slices: [Field; 3] =
                slice_fields(slices, start_byte as Field, num_bytes as Field);
            assert(result_slices == expected_slices);
        }
    }
}

#[test]
fn test_slice_field() {
    let input = 0xffeebbccbbaa99887766554433221100112233445566778899aabbccddeeff;

    let input_bytes: [u8; 32] = input.to_be_bytes();

    for i in 0..32 {
        let num_bytes = i;
        let (head, tail) = slice_field(input, num_bytes);
        let mut expected_head: Field = 0;
        let mut expected_tail: Field = 0;
        for j in 0..num_bytes as u32 {
            expected_head *= 0x100;
            expected_head += input_bytes[j + 1] as Field;
        }
        for j in 0..(31 - num_bytes as u32) {
            expected_tail *= 0x100;
            expected_tail += input_bytes[j + num_bytes + 1] as Field;
        }
        assert(expected_head == head);
        assert(expected_tail == tail);
    }
    let (head, tail) = slice_field(input, 11);
    let head_expected = 0xffeebbccbbaa9988776655;
    let tail_expected = 0x4433221100112233445566778899aabbccddeeff;
    assert(head_expected == head);
    assert(tail_expected == tail);
}
