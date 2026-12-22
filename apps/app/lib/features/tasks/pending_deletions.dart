import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';

import '../groups/groups_providers.dart';
import 'tasks_providers.dart';
import 'tasks_repository.dart';

/// Ventana de "Deshacer" tras borrar (research R7).
const kVentanaDeshacer = Duration(seconds: 6);

/// Duración de la ventana; los tests la acortan cuando usan la base real.
final ventanaDeshacerProvider = Provider<Duration>((_) => kVentanaDeshacer);

/// Lo que las vistas deben ocultar: grupos y tareas con el borrado diferido
/// (o ya escrito: sus ids siguen ocultos hasta que el flujo de la base lo
/// confirma, para que no parpadeen).
@immutable
class BorradosOcultos {
  const BorradosOcultos({this.grupos = const {}, this.tareas = const {}});

  final Set<String> grupos;
  final Set<String> tareas;

  bool get vacio => grupos.isEmpty && tareas.isEmpty;
}

/// Identifica un borrado diferido: "Deshacer" solo vale para el suyo.
class _Pendiente {
  _Pendiente(this.grupos, this.tareas, this.escribir);

  final Set<String> grupos;
  final Set<String> tareas;
  final Future<void> Function() escribir;
  Timer? temporizador;
}

/// Escritura diferida de borrados con "Deshacer" (F1, D18, research R7).
///
/// En el servidor un borrado es definitivo (*tombstone*), así que durante la
/// ventana de [kVentanaDeshacer] la app **no escribe nada** (ni en la base ni
/// en la cola): oculta de las vistas lo borrado y, al vencer, ejecuta la
/// escritura. "Deshacer" solo cancela. Solo hay un borrado pendiente a la vez.
///
/// Se confirma (se escribe) antes de tiempo si:
/// - empieza otro borrado ([programar]);
/// - la app pasa a `hidden`, `paused` o `detached`;
/// - se cierra sesión ([confirmar] desde `sincronizarAntesDeCerrar`, antes de
///   su ciclo de 5 s) o caduca la sesión (la base se conserva).
///
/// Se **descarta** sin escribir ([descartar]) al cerrar sesión definitiva, al
/// cerrar en todos los dispositivos y al activar una sesión: la base se va a
/// vaciar o a cambiar de dueño y nada de una cuenta debe escribirse en otra.
///
/// Si el proceso muere dentro de la ventana, el borrado no ocurre: el grupo o
/// la tarea reaparece, sin pérdida de datos.
class PendingDeletions extends Notifier<BorradosOcultos>
    with WidgetsBindingObserver {
  _Pendiente? _actual;

  /// El observador del ciclo de vida se registra con el primer borrado, no al
  /// crear el proveedor (así no exige el `WidgetsBinding` en los tests de
  /// sesión, que no borran nada).
  bool _observando = false;

  /// Escrituras ya lanzadas, en orden: la siguiente espera a la anterior.
  Future<void> _cola = Future.value();

  @override
  BorradosOcultos build() {
    ref.onDispose(() {
      if (_observando) WidgetsBinding.instance.removeObserver(this);
      _observando = false;
      _actual?.temporizador?.cancel();
      _actual = null;
    });
    return const BorradosOcultos();
  }

  /// `true` mientras hay un borrado esperando su ventana.
  bool get hayPendiente => _actual != null;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(confirmar());
    }
  }

  /// Oculta [grupos] y [tareas] y escribe con [escribir] al vencer la
  /// ventana. Si había otro borrado pendiente, lo escribe antes (y espera a
  /// que termine).
  // Oculta ids que el usuario acaba de borrar antes del primer `await`;
  // `descartar` los olvida al cambiar de cuenta.
  // sesión: no añade datos de cuenta (solo ids de un borrado en curso)
  Future<Object> programar({
    Set<String> grupos = const {},
    Set<String> tareas = const {},
    required Future<void> Function() escribir,
  }) async {
    // Todo lo que cambia el estado va ANTES del primer `await`: dos llamadas
    // seguidas no se pisan (la segunda encuentra a la primera en `_actual`, la
    // confirma y queda en cola). La parte síncrona de `confirmar` ya deja el
    // borrado anterior encolado.
    final anterior = confirmar();
    if (!_observando) {
      WidgetsBinding.instance.addObserver(this);
      _observando = true;
    }
    final p = _Pendiente(grupos, tareas, escribir);
    _actual = p;
    state = BorradosOcultos(
      grupos: {...state.grupos, ...grupos},
      tareas: {...state.tareas, ...tareas},
    );
    p.temporizador = Timer(ref.read(ventanaDeshacerProvider), () {
      if (identical(_actual, p)) unawaited(confirmar());
    });
    await anterior;
    return p;
  }

  /// "Deshacer": cancela el borrado pendiente [token] (el que devolvió
  /// [programar]) y lo vuelve a mostrar. No escribe nada. Si ese borrado ya se
  /// escribió, o hay otro pendiente, no hace nada.
  /// Devuelve `false` si ya no se podía deshacer (para que la interfaz lo diga).
  // sesión: no añade datos de cuenta (vuelve a mostrar lo oculto)
  bool deshacer(Object token) {
    final p = _actual;
    if (p == null || !identical(p, token)) return false;
    p.temporizador?.cancel();
    _actual = null;
    state = BorradosOcultos(
      grupos: {...state.grupos}..removeAll(p.grupos),
      tareas: {...state.tareas}..removeAll(p.tareas),
    );
    return true;
  }

  /// Escribe ya el borrado pendiente (si lo hay) y espera a que termine,
  /// también si otra escritura anterior seguía en curso.
  Future<void> confirmar() {
    final p = _actual;
    if (p != null) {
      p.temporizador?.cancel();
      _actual = null;
      _cola = _cola.then((_) => _escribir(p));
    }
    return _cola;
  }

  Future<void> _escribir(_Pendiente p) async {
    try {
      await p.escribir();
    } catch (e) {
      // No se pudo escribir: lo oculto vuelve a verse. Solo el tipo del
      // error, nunca datos del usuario.
      debugPrint('borrado diferido: no se pudo escribir (${e.runtimeType})');
      state = BorradosOcultos(
        grupos: {...state.grupos}..removeAll(p.grupos),
        tareas: {...state.tareas}..removeAll(p.tareas),
      );
    }
  }

  /// Cancela lo pendiente **sin escribirlo**, espera a lo que ya se estuviera
  /// escribiendo y olvida todo lo oculto. Para cuando la base local va a
  /// vaciarse o a cambiar de dueño.
  // sesión: no añade datos de cuenta (lo olvida todo)
  Future<void> descartar() async {
    _actual?.temporizador?.cancel();
    _actual = null;
    await _cola;
    state = const BorradosOcultos();
  }
}

final pendingDeletionsProvider =
    NotifierProvider<PendingDeletions, BorradosOcultos>(PendingDeletions.new);

/// Grupos sin los que se están borrando.
final visibleGroupsProvider = Provider<AsyncValue<List<LocalTaskGroup>>>((ref) {
  final ocultos = ref.watch(pendingDeletionsProvider.select((s) => s.grupos));
  return ref
      .watch(groupsProvider)
      .whenData(
        (l) => ocultos.isEmpty
            ? l
            : [
                for (final g in l)
                  if (!ocultos.contains(g.id)) g,
              ],
      );
});

/// Bandeja "Sin fecha" sin las tareas que se están borrando.
final visibleUndatedProvider = Provider<AsyncValue<List<UndatedTaskEntry>>>((
  ref,
) {
  final ocultas = ref.watch(pendingDeletionsProvider.select((s) => s.tareas));
  return ref
      .watch(undatedProvider)
      .whenData(
        (l) => ocultas.isEmpty
            ? l
            : [
                for (final u in l)
                  if (!ocultas.contains(u.task.id)) u,
              ],
      );
});

/// Plantillas (y su recuento en el Calendario) sin las tareas que se están borrando.
final visibleRecurringProvider =
    Provider.autoDispose<AsyncValue<List<RecurringTask>>>((ref) {
      final ocultas = ref.watch(
        pendingDeletionsProvider.select((s) => s.tareas),
      );
      return ref
          .watch(recurringTasksProvider)
          .whenData(
            (l) => ocultas.isEmpty
                ? l
                : [
                    for (final r in l)
                      if (!ocultas.contains(r.task.id)) r,
                  ],
          );
    });

/// Avisa del borrado con un `SnackBar` de [kVentanaDeshacer] y "Deshacer".
///
/// Recibe el mensajero y el notificador ya leídos, para poder llamarla justo
/// antes de cerrar la pantalla que borra sin tocar su `context` ni su `ref`.
void avisarBorradoConDeshacer(
  ScaffoldMessengerState mensajes,
  PendingDeletions pendientes,
  Object token,
  String texto,
) {
  mensajes
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(texto),
        duration: kVentanaDeshacer,
        // Con acción, `material_ui` lo dejaría en pantalla sin `persist: false`.
        persist: false,
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () {
            if (pendientes.deshacer(token)) return;
            // Ya se escribió (otro borrado, la app pasó a segundo plano, cierre
            // de sesión): decirlo, no quedarse callado.
            mensajes
              ..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(content: Text('Ya no se puede deshacer.')),
              );
          },
        ),
      ),
    );
}
