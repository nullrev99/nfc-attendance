import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the app's real Persian font and the icon font so widget tests lay
/// text out with real glyph widths instead of the square test font.
Future<void> loadRealFonts() async {
  Future<void> load(String family, List<String> files) async {
    final FontLoader l = FontLoader(family);
    for (final String f in files) {
      l.addFont(
        Future<ByteData>.value(ByteData.sublistView(File(f).readAsBytesSync())),
      );
    }
    await l.load();
  }

  await load('Vazirmatn', <String>[
    'assets/fonts/Vazirmatn-Regular.ttf',
    'assets/fonts/Vazirmatn-Medium.ttf',
    'assets/fonts/Vazirmatn-Bold.ttf',
  ]);
  final String root =
      Platform.environment['FLUTTER_ROOT'] ??
      '${Platform.environment['HOME']}/flutter';
  await load('MaterialIcons', <String>[
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
}
