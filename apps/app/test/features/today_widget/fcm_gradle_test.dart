// Firebase es opcional (spec 006, research R13): la CI compila sin
// `google-services.json` y el fichero de cada proyecto nunca se sube.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String leer(String ruta) => File(ruta).readAsStringSync();

  test('el plugin de Google Services solo se aplica si hay configuración', () {
    final gradle = leer('android/app/build.gradle.kts');
    expect(gradle, contains('file("google-services.json").exists()'));
    expect(
      'apply(plugin = "com.google.gms.google-services")'.allMatches(gradle),
      hasLength(1),
    );
    expect(gradle, contains('if (fcmEnabled) {'));
    expect(gradle, contains('manifestPlaceholders["fcmEnabled"] = fcmEnabled'));
    expect(
      leer('android/settings.gradle.kts'),
      matches(RegExp(r'com\.google\.gms\.google-services.*apply false')),
    );
  });

  test('google-services.json está en .gitignore', () {
    expect(
      leer('../../.gitignore'),
      contains('apps/app/android/app/google-services.json'),
    );
  });

  test('Firebase no entra en Flutter: Windows no cambia (FR-013)', () {
    expect(leer('pubspec.yaml'), isNot(contains('firebase')));
  });
}
