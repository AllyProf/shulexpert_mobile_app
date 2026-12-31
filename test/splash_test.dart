import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('splash animation is small and covers the time it is shown', () async {
    final file = File('assets/images/splash_screen.webp');
    // A 65 MB splash once made up most of the Play Store download.
    expect(file.lengthSync(), lessThan(8 * 1024 * 1024));

    final codec = await ui.instantiateImageCodec(file.readAsBytesSync());
    var total = Duration.zero;
    for (var i = 0; i < codec.frameCount; i++) {
      final frame = await codec.getNextFrame();
      total += frame.duration;
      frame.image.dispose();
    }
    expect(codec.frameCount, greaterThan(50));
    expect(total, greaterThan(const Duration(milliseconds: 5380)));
  });
}
