import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/strings.dart';
import 'widgets.dart';

/// BodyTMI's own licence, identical to the repository's LICENSE
/// (app/test/version_test.dart checks this).
const bodytmiLicence = r'''BSD-2-Clause-Patent

Copyright (c) 2026 BodyTMI contributors

Redistribution and use in source and binary forms, with or without modification,
are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this
   list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

Subject to the terms and conditions of this license, each copyright holder and
contributor hereby grants to those receiving rights under this license a
perpetual, worldwide, non-exclusive, no-charge, royalty-free, irrevocable (except
for failure to satisfy the conditions of this license) patent license to make,
have made, use, offer to sell, sell, import, and otherwise transfer this software,
where such license applies only to those patent claims, already acquired or
hereafter acquired, licensable by such copyright holder or contributor that are
necessarily infringed by:

(a) their Contribution(s) (the licensed copyrights of copyright holders and
    non-copyrightable additions of contributors, in source or binary form) alone;
    or

(b) combination of their Contribution(s) with the work of authorship to which
    such Contribution(s) was added by such copyright holder or contributor, if,
    at the time the Contribution is added, such addition causes such combination
    to be necessarily infringed. The patent license shall not apply to any other
    combinations which include the Contribution.

Except as expressly stated above, no rights or licenses from any copyright
holder or contributor is granted under this license, whether expressly, by
implication, estoppel or otherwise.

DISCLAIMER

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDERS OR CONTRIBUTORS BE LIABLE
FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED
AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
''';

/// Adds BodyTMI's own licence and the bundled data sources to the licence
/// page, beside the packages Flutter lists by itself.
void registerLicences() {
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(['BodyTMI'], bodytmiLicence);
    yield const LicenseEntryWithLineBreaks(
      ['Livsmedelsverket food composition data'],
      'Contains data from the Swedish Food Agency food composition database '
      '(Livsmedelsverket, Livsmedelsdatabasen), licensed under CC BY 4.0 '
      '(https://creativecommons.org/licenses/by/4.0/). Values are copied as '
      'published per 100 g edible part; the kJ energy and waste columns are '
      'omitted.',
    );
    yield const LicenseEntryWithLineBreaks(
      ['OpenExerciseDB exercise data'],
      'The exercise library contains data from OpenExerciseDB '
      '(https://github.com/rfivesix/OpenExerciseDB), licensed under CC BY-SA '
      '4.0 (https://creativecommons.org/licenses/by-sa/4.0/), and derived in '
      'part from the wger project (https://wger.de). Each exercise keeps its '
      'upstream licence (CC BY-SA 4.0, CC BY-SA 3.0 or CC0 1.0) and author; '
      'the per-exercise authors are listed in OpenExerciseDB\'s ATTRIBUTION.md. '
      'Converted to the app\'s format with English text only; descriptions '
      'written by AI are labelled. The converted data is shared under the '
      'same licence.',
    );
    yield const LicenseEntryWithLineBreaks(
      ['Natural Earth country outlines'],
      'Country outlines from Natural Earth (naturalearthdata.com), in the '
      'public domain, simplified to 0.01 degrees.',
    );
    yield const LicenseEntryWithLineBreaks(
      ['Open Food Facts'],
      'Foods looked up on request come from Open Food Facts '
      '(openfoodfacts.org), whose database is available under the Open '
      'Database License (ODbL) and its contents under the Database Contents '
      'License (DbCL).',
    );
  });
}

/// Version, licence and the licence page, at the bottom of More.
final class AboutSection extends StatelessWidget {
  const AboutSection({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SectionCard(
      title: s.about,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.versionLine(applicationVersion)),
          const SizedBox(height: 4),
          Muted(s.aboutNote),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: 'BodyTMI',
                applicationVersion: applicationVersion,
                applicationLegalese: s.aboutLegalese,
              ),
              child: Text(s.licences),
            ),
          ),
        ],
      ),
    );
  }
}
