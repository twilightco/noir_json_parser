//! A record with no token parses as nothing, whatever the hints for its transcript
//! tail: whitespace never parses as an object or an array.
use crate::enums::Token::{
    BEGIN_ARRAY_TOKEN, BEGIN_OBJECT_TOKEN, END_ARRAY_TOKEN, END_OBJECT_TOKEN, KEY_SEPARATOR_TOKEN,
    NUMERIC_TOKEN, STRING_TOKEN,
};
use crate::json::assert_transcript_tail_empty;
use crate::transcript_entry::TranscriptEntry;

// Sixteen spaces hold no token, so the transcript length the tail check receives is 0.
global SIXTEEN_SPACES_LENGTH: u32 = 0;

fn token(token: u32, index: Field, length: Field) -> Field {
    TranscriptEntry { token: token as Field, index, length }.to_field()
}

// {" ":"   "} read out of the sixteen spaces
#[test(should_fail_with = "get_validity_flags: the first flag must be set exactly when the boundary is non-zero")]
fn empty_record_refused_whatever_the_hint_forged_object_transcript() {
    let mut transcript: [Field; 8] = [0; 8];
    transcript[0] = token(BEGIN_OBJECT_TOKEN, 0, 0);
    transcript[1] = token(STRING_TOKEN, 1, 1);
    transcript[2] = token(KEY_SEPARATOR_TOKEN, 3, 0);
    transcript[3] = token(STRING_TOKEN, 4, 3);
    transcript[4] = token(END_OBJECT_TOKEN, 8, 0);
    assert_transcript_tail_empty(transcript, SIXTEEN_SPACES_LENGTH, [1; 8]);
}

// The same forged transcript with the honest mask of length 0: the tail check itself
// refuses it.
#[test(should_fail_with = "capture_missing_tokens: non-empty transcript tail")]
fn empty_record_refused_whatever_the_hint_honest_mask() {
    let mut transcript: [Field; 8] = [0; 8];
    transcript[0] = token(BEGIN_OBJECT_TOKEN, 0, 0);
    transcript[1] = token(END_OBJECT_TOKEN, 1, 0);
    assert_transcript_tail_empty(transcript, SIXTEEN_SPACES_LENGTH, [0; 8]);
}

// [0], its number read past the end of the sixteen spaces
#[test(should_fail_with = "get_validity_flags: the first flag must be set exactly when the boundary is non-zero")]
fn empty_record_refused_whatever_the_hint_forged_array_transcript() {
    let mut transcript: [Field; 8] = [0; 8];
    transcript[0] = token(BEGIN_ARRAY_TOKEN, 0, 0);
    transcript[1] = token(NUMERIC_TOKEN, 20, 1);
    transcript[2] = token(END_ARRAY_TOKEN, 2, 0);
    assert_transcript_tail_empty(transcript, SIXTEEN_SPACES_LENGTH, [1; 8]);
}
