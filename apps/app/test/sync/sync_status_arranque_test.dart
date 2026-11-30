import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/sync/sync_engine.dart';
import 'package:taskillo/sync/sync_status.dart';

import '../support/app_harness.dart';

void main() {
  // T022: el estado se construye con la app, no con el primer indicador que
  // se monta; si no, un ciclo fallido antes de la pantalla de inicio (sin
  // indicador) se perdía y el indicador salía "Sincronizado".
  testWidgets('un ciclo fallido antes de montar ningún indicador se refleja '
      'después', (tester) async {
    final avisos = StreamController<SyncCycleEvent>.broadcast(sync: true);
    addTearDown(avisos.close);
    final app = await montarApp(
      tester,
      hayRed: true,
      overrides: [syncCycleEventsProvider.overrideWithValue(avisos.stream)],
    );
    // Pantalla de acceso: ningún SyncIndicator montado.
    // ignore: deprecated_member_use
    expect(app.container.exists(syncStatusProvider), isTrue);

    final o = RequestOptions(path: '/sync/pull');
    avisos.add(const SyncCycleEvent.started());
    avisos.add(
      SyncCycleEvent.failed(
        DioException(
          requestOptions: o,
          response: Response<Object?>(requestOptions: o, statusCode: 500),
        ),
      ),
    );
    await tester.pump();

    expect(app.container.read(syncStatusProvider).kind, SyncKind.error);
  });
}
