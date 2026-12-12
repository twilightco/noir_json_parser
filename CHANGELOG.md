# Changelog

## 0.4.1-twilight.3 (Twilight fork, 2026-12-12)

No public API or constraint changes. Library code is split into `pub(crate)` constrained cores that tests can reach. A consumer circuit keeps its gate count and verification key. Its bytecode and program hash change, because some hint calls now run before the checks that bind them.

### Tests

* Every unconstrained hint that constrained code calls has a constrained core that takes the hint's output, and a `tampered_hint_refused_<hint>` row that hands the core a tampered output and expects a refusal. The rows cover the field decoders, the transcript builder, the missing-token capture, the root-entry lookup, the key map, the root key list, `__divmod`, `__slice_field` and the key sort.
* `capture_missing_tokens_tail_refused` hands the token capture a whitespace-only record. It fails if the check that the transcript tail is empty is removed.
* The key sort is a fork-side core (`src/key_sort.nr`). It runs the same order and shuffle checks as `noir_sort`, so a tampered sort hint can be tested.
* Two rows the 0.4.1-twilight.2 notes cite are renamed: `lookup_target_checked_forged_not_found_witness` is now `tampered_hint_refused_search_for_key_in_map`, and `lookup_target_checked_parent_hint_points_at_another_object` is now `tampered_hint_refused_container_entry_index`.

### CI

* `scripts/check-hints.sh`, run by a new `hints` job, refuses a hint call that has no tampered-hint row. A hint called through a type is keyed by that type. The gate also refuses the forms its scan cannot follow: a raw string, a call whose callee is not a name, and library code that names a tests module other than to declare it.

### Removed

* Six private wrappers that nothing called, and the four hints only they used.

## 0.4.1-twilight.2 (Twilight fork, 2026-12-11)

Soundness fixes from an internal audit of `v0.4.1-twilight.1`.

### ⚠ BREAKING CHANGES

* `parse_json` refuses a record whose object keys hold an escape sequence or a byte of 0x80 or more (`an object key holds an escape sequence or a non-ASCII byte`). A key and an escaped spelling of it, such as `"a"` and `"\u0061"`, were two keys to the parser and one key to a reader that decodes escapes; two invalid UTF-8 keys, such as `"\xff"` and `"\xfe"`, were one key, U+FFFD, to a reader that decodes leniently. ([twilightco/twilight-one#8397](https://github.com/twilightco/twilight-one/issues/8397))
* `adapter_key_exists_at` takes the key hash, the array index and the parent identity as three arguments and range-checks each, in place of one packed target. ([twilightco/twilight-one#8411](https://github.com/twilightco/twilight-one/issues/8411))
* `adapter_entry_under` refuses a key that exists under a `parent_id` that does not name an object; a key lookup under an array found the array's first element. ([twilightco/twilight-one#8411](https://github.com/twilightco/twilight-one/issues/8411))
* `key_exists` refuses a root that is an array (`cannot extract array elements via a key`), as `get_json_entry` does. After `get_array`, a key lookup on the array found its first element, which carries the key hash of the last key seen.

### Features

* `adapter_key_exists_at_inner` and `adapter_entry_under_inner` are the public constrained cores of `adapter_key_exists_at` and `adapter_entry_under`. Each takes the key search witness, a `KeySearchResult`, which the crate root re-exports with public fields. Another crate can build a forged witness and check that it is refused. ([twilightco/twilight-one#8411](https://github.com/twilightco/twilight-one/issues/8411))

### Bug Fixes

* The prefix mask of `get_validity_flags` is unique at boundary 0, so a hint can no longer switch `assert_no_duplicate_keys` off or forge the transcript of a record with no token. ([twilightco/twilight-one#8396](https://github.com/twilightco/twilight-one/issues/8396))
* An entry's packed field decomposes into exactly one type, so `adapter_entry_type_id_parent` can no longer report an array or a value as an object. ([twilightco/twilight-one#8409](https://github.com/twilightco/twilight-one/issues/8409))
* The array getters refuse an index of 2^16 or more, so index -1 no longer reads a neighbouring container. ([twilightco/twilight-one#8410](https://github.com/twilightco/twilight-one/issues/8410))
* A lookup under a container of identity 256 or more succeeds; the layout constants are named for the powers they hold. ([twilightco/twilight-one#8411](https://github.com/twilightco/twilight-one/issues/8411))
* `slice_200_bits_from_field` returns the unique low 200 bits of its input: the split of 0 as the field modulus, `PHI_54 * 2^200 + PLO_200`, no longer passes.

### Soundness gaps shared with upstream

Four soundness gaps that the upstream parser also has, and where this fork closes each:

* A not-found witness could name two sorted entries that are not adjacent, so a key that is present could be proved absent: fixed in `v0.4.1-twilight.1` by `d29f08a`, which binds the two entries of a not-found witness to be adjacent. In this release every lookup that can answer absent, `key_exists` included, checks its witness in `adapter_key_exists_at_inner`, and the `lookup_target_checked_` rows pin each binding but the at-most-one-flag check, which the others imply.
* `lte_field_240_bit` accepted a false "greater than" for two equal or adjacent values, because its false branch tested `x - y + 1`: fixed in `v0.4.1-twilight.1` by `cf4bdf5`, which corrects the branch to `x - y - 1`. In this release the comparator checks its hint in `lte_field_240_bit_inner`, which `mutate_lte_240_claiming_greater_on_equal_values_is_rejected` and `mutate_lte_240_claiming_greater_on_adjacent_values_is_rejected` call with a false predicate.
* `slice_200_bits_from_field` admitted the field modulus as a second split of 0: fixed in this release, above.
* `get_validity_flags` admitted an all-ones mask at boundary 0: fixed in this release, as the prefix mask fix above (twilightco/twilight-one#8396).

## [0.4.0](https://github.com/noir-lang/noir_json_parser/compare/v0.3.0...v0.4.0) (2025-02-13)


### ⚠ BREAKING CHANGES

* fixed invalid json passing as valid json ([#32](https://github.com/noir-lang/noir_json_parser/issues/32))
* replace fixed size JSON modules with type aliases ([#19](https://github.com/noir-lang/noir_json_parser/issues/19))

### Bug Fixes

* Add safety blocks and safety comments ([#31](https://github.com/noir-lang/noir_json_parser/issues/31)) ([b6bbbd1](https://github.com/noir-lang/noir_json_parser/commit/b6bbbd1ec549c67842790d3396059265b324efdb))
* Export types mistakenly left private ([#27](https://github.com/noir-lang/noir_json_parser/issues/27)) ([682df8b](https://github.com/noir-lang/noir_json_parser/commit/682df8b6b734a7058c57d8ac58766b3ca7592df2))
* Fixed invalid json passing as valid json ([#32](https://github.com/noir-lang/noir_json_parser/issues/32)) ([cfb29f8](https://github.com/noir-lang/noir_json_parser/commit/cfb29f854d12ca351ed0143f68440695975efc59))


### Miscellaneous Chores

* Replace fixed size JSON modules with type aliases ([#19](https://github.com/noir-lang/noir_json_parser/issues/19)) ([e5669b6](https://github.com/noir-lang/noir_json_parser/commit/e5669b6ed89a4b047bb7dcaf33c6f4b99c7e42f2))

## [0.3.0](https://github.com/noir-lang/noir_json_parser/compare/v0.2.0...v0.3.0) (2024-11-25)


### ⚠ BREAKING CHANGES

* update to support Noir 0.37.0 ([#16](https://github.com/noir-lang/noir_json_parser/issues/16))

### Features

* Update to support Noir 0.37.0 ([#16](https://github.com/noir-lang/noir_json_parser/issues/16)) ([b31c3a7](https://github.com/noir-lang/noir_json_parser/commit/b31c3a7ad950634031ae692941e23a2f6f0b035e))


### Bug Fixes

* Add type declarations to globals ([#21](https://github.com/noir-lang/noir_json_parser/issues/21)) ([c32dcd5](https://github.com/noir-lang/noir_json_parser/commit/c32dcd5bc6c924b613500122bb84ca8cc94c6cb9))

## 0.2.0 (2024-09-27)


### ⚠ BREAKING CHANGES

* replace usage of u16s in generics with u32s ([#12](https://github.com/noir-lang/noir_json_parser/issues/12))
* update to 0.34.0 ([#6](https://github.com/noir-lang/noir_json_parser/issues/6))

### Features

* Update to 0.34.0 ([#6](https://github.com/noir-lang/noir_json_parser/issues/6)) ([ec163ab](https://github.com/noir-lang/noir_json_parser/commit/ec163ab7d1564db54a2db1f64ee479cc14dbdd68))


### Bug Fixes

* Replace usage of u16s in generics with u32s ([#12](https://github.com/noir-lang/noir_json_parser/issues/12)) ([09a5bde](https://github.com/noir-lang/noir_json_parser/commit/09a5bde90e7c5f1eb221a0da986b7e88113c187d))
