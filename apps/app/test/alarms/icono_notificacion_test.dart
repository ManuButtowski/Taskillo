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

  test('es la silueta del logo: los dos trazados de logo.svg (spec 005, T004)',
      () {
    final xml = recurso.readAsStringSync();
    expect(xml, contains('android:viewportWidth="72"'));
    expect(xml, contains('android:translateX="-13.25"'));
    expect(xml, contains('android:translateY="-16.5"'));
    // La T.
    expect(
      xml,
      contains('M41.75,70 L41.75,39.5 L22,39.5 L28.5,30 L72,30 L65.5,39.5 '
          'L52.25,39.5 L52.25,70'),
    );
    expect(xml, contains('android:strokeWidth="4.5"'));
    // La marca de verificación.
    expect(xml, contains('M34.021,61.519 L45.324,70.201 L76.482,42.408'));
    expect(xml, contains('<clip-path'));
  });

  test('el reductor de recursos de release no lo quita', () {
    final keep = File('android/app/src/main/res/raw/keep.xml');
    expect(keep.readAsStringSync(), contains('@drawable/ic_stat_notificacion'));
  });
}
