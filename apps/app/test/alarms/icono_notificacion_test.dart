import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/alarms/alarm_scheduler.dart';

void main() {
  // H7 de la 003: las notificaciones de Android llevaban el icono por defecto.
  // El recurso tiene que existir con el nombre que usa el código y ser una
  // silueta monocroma (Android descarta el color y usa solo el canal alfa).
  final recurso = File(
    'android/app/src/main/res/drawable/ic_stat_notificacion.xml',
  );

  test('el código pide un recurso drawable con ese nombre', () {
    expect(kIconoDeNotificacionAndroid, '@drawable/ic_stat_notificacion');
    expect(recurso.existsSync(), isTrue);
  });

  test('el icono es un vector de un solo color blanco', () {
    final xml = recurso.readAsStringSync();
    expect(xml, contains('<vector'));
    final colores = RegExp(
      r'android:(?:fillColor|strokeColor)="(#[0-9A-Fa-f]+)"',
    ).allMatches(xml).map((m) => m.group(1)!.toUpperCase()).toSet();
    expect(colores, {'#FFFFFFFF'});
    expect(xml, isNot(contains('<gradient')));
  });

  test('el reductor de recursos de release no lo quita', () {
    final keep = File('android/app/src/main/res/raw/keep.xml');
    expect(keep.readAsStringSync(), contains('@drawable/ic_stat_notificacion'));
  });
}
