// Guardia de la spec 009 (T014, research R9): elegir una foto de la galería o hacerla con la cámara no
// pide permisos nuevos en Android. `image_picker` usa el selector de fotos del sistema y la cámara por
// intent, sin `CAMERA` ni permisos de almacenamiento. Se leen el manifiesto de la app y el del plugin
// (el que se fusiona al compilar). Desde la spec 010 vigila también el plugin de voz: la lista de
// permisos de la app es esta y ninguno más.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _permiso = RegExp(r'<uses-permission[^>]*android:name="([^"]+)"');

Set<String> _permisos(String manifiesto) =>
    _permiso.allMatches(manifiesto).map((m) => m.group(1)!).toSet();

const _deFotos = {
  'android.permission.CAMERA',
  'android.permission.READ_EXTERNAL_STORAGE',
  'android.permission.WRITE_EXTERNAL_STORAGE',
  'android.permission.READ_MEDIA_IMAGES',
  'android.permission.READ_MEDIA_VIDEO',
  'android.permission.READ_MEDIA_VISUAL_USER_SELECTED',
  'android.permission.ACCESS_MEDIA_LOCATION',
};

/// Raíz de un paquete según `.dart_tool/package_config.json`.
Directory _paquete(String nombre) {
  final config =
      jsonDecode(
            File('.dart_tool/package_config.json').readAsStringSync(),
          )
          as Map<String, Object?>;
  final entrada = (config['packages']! as List)
      .cast<Map<String, Object?>>()
      .singleWhere((p) => p['name'] == nombre);
  final raiz = Uri.parse(entrada['rootUri']! as String);
  return Directory.fromUri(
    raiz.isAbsolute
        ? raiz
        : File('.dart_tool/package_config.json').absolute.uri.resolveUri(raiz),
  );
}

void main() {
  test('el manifiesto de la app no pide permisos de cámara ni de fotos', () {
    final permisos = _permisos(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
    );
    expect(permisos, {
      'android.permission.INTERNET',
      'android.permission.POST_NOTIFICATIONS',
      'android.permission.SCHEDULE_EXACT_ALARM',
      'android.permission.RECEIVE_BOOT_COMPLETED',
      // Dictar en el asistente (spec 010, T012).
      'android.permission.RECORD_AUDIO',
    });
    expect(permisos.intersection(_deFotos), isEmpty);
  });

  test('el manifiesto de image_picker_android no añade permisos', () {
    final manifiesto = File(
      '${_paquete('image_picker_android').path}/android/src/main/AndroidManifest.xml',
    );
    expect(manifiesto.existsSync(), isTrue, reason: manifiesto.path);
    expect(_permisos(manifiesto.readAsStringSync()), isEmpty);
  });

  test('el manifiesto de speech_to_text no añade permisos', () {
    final manifiesto = File(
      '${_paquete('speech_to_text').path}/android/src/main/AndroidManifest.xml',
    );
    expect(manifiesto.existsSync(), isTrue, reason: manifiesto.path);
    expect(_permisos(manifiesto.readAsStringSync()), isEmpty);
  });

  test('el detector encuentra un permiso', () {
    expect(
      _permisos(
        '<uses-permission android:name="android.permission.CAMERA"/>',
      ),
      {'android.permission.CAMERA'},
    );
  });
}
