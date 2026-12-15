// Los nombres que Dart y Kotlin escriben cada uno por su lado, leídos de
// packages/contrato/widget/widget.json (T009 de la pasada de pulido tras la 006).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/features/today_widget/today_snapshot.dart';
import 'package:taskillo/features/today_widget/widget_actions.dart';
import 'package:taskillo/features/today_widget/widget_launch.dart';

Map<String, dynamic> _contrato() =>
    jsonDecode(File('../../packages/contrato/widget/widget.json').readAsStringSync())
        as Map<String, dynamic>;

List<String> _lista(Object? valor) => [for (final v in valor! as List) v as String];

void main() {
  final contrato = _contrato();
  final snapshot = contrato['snapshot'] as Map<String, dynamic>;
  final accion = contrato['accionCompletar'] as Map<String, dynamic>;
  final enlaces = contrato['enlaces'] as Map<String, dynamic>;
  final ahora = DateTime.utc(2026, 12, 14, 9);

  test('la instantánea con sesión lleva los campos del contrato', () {
    final s = buildTodaySnapshot(
      tasks: const [],
      exceptions: const [],
      completions: const [],
      groups: const [],
      timezone: 'Europe/Madrid',
      generation: 'g1',
      now: ahora,
    );
    final json = s.toJson();
    expect(json.keys, unorderedEquals(_lista(snapshot['raiz'])));
    expect(json['v'], snapshot['version']);
    expect(kTodaySnapshotVersion, snapshot['version']);
    expect(json['state'], (snapshot['estados'] as Map)['conSesion']);
  });

  test('la instantánea sin sesión lleva solo los campos del contrato', () {
    final json = TodaySnapshot.signedOut(now: ahora).toJson();
    expect(json.keys, unorderedEquals(_lista(snapshot['raizSinSesion'])));
    expect(json['state'], (snapshot['estados'] as Map)['sinSesion']);
  });

  test('cada ocurrencia lleva los campos del contrato', () {
    const item = TodayItem(
      taskId: 't',
      occurrenceDate: '2026-12-14',
      title: 'x',
      startTime: null,
      colorHex: null,
    );
    expect(item.toJson().keys, unorderedEquals(_lista(snapshot['ocurrencia'])));
  });

  test('la acción de completar se lee con las claves del contrato y con ninguna menos', () {
    final claves = _lista(accion['claves']);
    Map<String, dynamic> datos() => {
      for (final c in claves) c: 'x',
      accion['claveAccion'] as String: accion['accion'],
      'occurrenceDate': '2026-12-14',
    };
    expect(CompleteAction.parse(datos()), isNotNull);
    for (final falta in claves) {
      expect(CompleteAction.parse(datos()..remove(falta)), isNull, reason: falta);
    }
  });

  String relleno(String plantilla) => plantilla
      .replaceAll('{taskId}', '01930000-0000-7000-8000-000000000001')
      .replaceAll('{occurrenceDate}', '2026-12-12')
      .replaceAll('{date}', '2026-12-14')
      .replaceAll('{generation}', 'g1');

  test('la app entiende los enlaces del contrato que abren pantallas', () {
    expect(parseLaunchUri(Uri.parse(relleno(enlaces['hoy'] as String))), isA<TodayTarget>());
    final o = parseLaunchUri(Uri.parse(relleno(enlaces['ocurrencia'] as String)));
    expect(o, isA<OccurrenceTarget>());
    expect((o! as OccurrenceTarget).taskId, '01930000-0000-7000-8000-000000000001');
    expect('${(o as OccurrenceTarget).occurrenceDate}', '2026-12-12');
    final n = parseLaunchUri(Uri.parse(relleno(enlaces['tareaNueva'] as String)));
    expect(n, isA<NewTaskTarget>());
    expect('${(n! as NewTaskTarget).date}', '2026-12-14');
  });
}
