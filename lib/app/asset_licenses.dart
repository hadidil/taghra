import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool _registered = false;
void registerTaghraLicenses() {
  if (_registered) return;
  _registered = true;
  LicenseRegistry.addLicense(() async* {
    for (final asset in const {
      'Nunito Sans': 'NunitoSans-OFL.txt',
      'Noto Sans Arabic': 'NotoSansArabic-OFL.txt',
      'Lucide and Feather': 'Lucide-LICENSE.txt',
      'lucide_icons_flutter': 'Lucide-Flutter-LICENSE.txt',
    }.entries) {
      yield LicenseEntryWithLineBreaks([
        asset.key,
      ], await rootBundle.loadString('assets/licenses/${asset.value}'));
    }
  });
}
