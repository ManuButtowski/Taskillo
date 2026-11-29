import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/generated/models/sync_entity.dart';
import 'package:taskillo/sync/sync_rejections.dart';

void main() {
  test('etiqueta de grupo (name) y de tarea (title) sacada del payload', () {
    expect(etiquetaDePayload('{"name":"Casa","colorHex":"#fff"}'), 'Casa');
    expect(etiquetaDePayload('{"title":"Pagar","notes":"x"}'), 'Pagar');
    expect(etiquetaDePayload(null), isNull);
    expect(etiquetaDePayload('no es json'), isNull);
    expect(etiquetaDePayload('{"otra":1}'), isNull);
  });

  test('texto por código', () {
    expect(textoDeCodigoRechazo('validation_error'), 'datos no válidos');
    expect(textoDeCodigoRechazo('task_gone'), 'la tarea ya no existe');
    expect(textoDeCodigoRechazo('id_conflict'), 'conflicto de identificador');
    expect(textoDeCodigoRechazo('otro'), 'error del servidor');
    expect(textoDeCodigoRechazo(null), 'error del servidor');
  });

  test('mensaje con y sin etiqueta', () {
    const t = SyncRejection(
      entity: SyncEntity.task,
      label: 'Pagar',
      code: 'task_gone',
    );
    expect(
      t.mensaje,
      'La tarea «Pagar» no se pudo guardar: la tarea ya no existe',
    );
    const g = SyncRejection(
      entity: SyncEntity.taskGroup,
      label: 'Casa',
      code: 'validation_error',
    );
    expect(g.mensaje, 'El grupo «Casa» no se pudo guardar: datos no válidos');
    const sin = SyncRejection(entity: SyncEntity.task, code: null);
    expect(
      sin.mensaje,
      'Un cambio en una tarea no se pudo guardar: error del servidor',
    );
  });

  test('tope de 20: descarta los más antiguos; clear vacía', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final n = c.read(syncRejectionsProvider.notifier);
    for (var i = 0; i < 25; i++) {
      n.add(SyncRejection(entity: SyncEntity.task, label: 't$i', code: null));
    }
    final l = c.read(syncRejectionsProvider);
    expect(l, hasLength(kMaxSyncRejections));
    expect(l.first.label, 't5');
    expect(l.last.label, 't24');
    n.clear();
    expect(c.read(syncRejectionsProvider), isEmpty);
  });
}
