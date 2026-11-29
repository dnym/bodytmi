# Exercise reference data

`openexercisedb.json.gz` contains data from OpenExerciseDB
(<https://github.com/rfivesix/OpenExerciseDB>, release channel
`catalog-stable`), licensed under the
[Creative Commons Attribution-ShareAlike 4.0 International License](https://creativecommons.org/licenses/by-sa/4.0/)
(CC BY-SA 4.0). OpenExerciseDB is derived in part from the wger project
(<https://wger.de>); each exercise names its upstream licence (CC BY-SA 4.0,
CC BY-SA 3.0 or CC0 1.0) and author, as listed in OpenExerciseDB's
ATTRIBUTION.md. This file is not covered by the repository's
BSD-2-Clause-Patent licence; as an adaptation of that database it is
licensed under CC BY-SA 4.0.

Changes: the release database (checked against its manifest SHA-256) is
converted to the `bodytmi-exercise-dataset/1` format with English text only;
active exercises are kept and merged IDs become aliases; facts, texts and
their review status are copied as published. The release version, source
commit and checksum are in the file header. Rebuild with
`dart run tool/package_oedb.dart openexercisedb.db catalog_manifest.json
data/exercises/openexercisedb.json.gz` from the release assets.
