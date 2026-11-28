import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/auth/forgot_password_screen.dart';
import 'package:taskillo/features/auth/login_screen.dart';
import 'package:taskillo/features/auth/register_screen.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/group_form.dart';
import 'package:taskillo/features/groups/groups_screen.dart';
import 'package:taskillo/features/home/home_screen.dart';
import 'package:taskillo/features/profile/profile_screen.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/task_form.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/features/tasks/tasks_screen.dart';

const _publicas = {'/entrar', '/registro', '/olvide'};

/// Rutas de la app. La sesión decide a dónde se puede ir: sin sesión, solo las
/// pantallas de cuenta; con sesión, nunca vuelven a verse.
final routerProvider = Provider<GoRouter>((ref) {
  final cambios = ValueNotifier<int>(0);
  ref.listen<SessionState>(sessionProvider, (_, _) => cambios.value++);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: cambios,
    redirect: (context, state) {
      final sesion = ref.read(sessionProvider);
      final ruta = state.matchedLocation;
      return switch (sesion) {
        SessionLoading() => ruta == '/cargando' ? null : '/cargando',
        SessionAnonymous() => _publicas.contains(ruta) ? null : '/entrar',
        SessionActive() =>
          (_publicas.contains(ruta) || ruta == '/cargando') ? '/' : null,
      };
    },
    routes: [
      GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
      GoRoute(path: '/cargando', builder: (_, _) => const _Cargando()),
      GoRoute(path: '/entrar', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/registro', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/olvide', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(
        path: '/grupos',
        builder: (context, _) => GroupsScreen(
          onCrear: () => context.push('/grupos/nuevo'),
          onEditar: (g) => context.push('/grupos/editar', extra: g),
        ),
        routes: [
          GoRoute(path: 'nuevo', builder: (_, _) => const GroupFormScreen()),
          GoRoute(
            path: 'editar',
            // Sin el grupo (p. ej. recarga directa), vuelve a la lista.
            redirect: (_, state) =>
                state.extra is LocalTaskGroup ? null : '/grupos',
            builder: (_, state) =>
                GroupFormScreen(grupo: state.extra! as LocalTaskGroup),
          ),
        ],
      ),
      GoRoute(
        path: '/tareas',
        builder: (context, _) => TasksScreen(
          onNueva: (titulo) => context.push(
            '/tareas/nueva',
            extra: titulo.isEmpty ? null : TaskValues(title: titulo),
          ),
          onEditar: (t, ocurrencia) async {
            if (t.recurrenceType == null) {
              context.push('/tareas/editar', extra: t);
              return;
            }
            // Recurrente: primero el alcance (solo esta / esta y las
            // siguientes); el formulario nunca edita su patrón en sitio.
            if (ocurrencia == null) return;
            final peticion = await pedirAlcanceDeEdicion(
              context,
              tarea: t,
              ocurrencia: ocurrencia,
              hoy: ref.read(todayProvider)(),
            );
            if (peticion != null && context.mounted) {
              context.push('/tareas/editar', extra: peticion);
            }
          },
        ),
        routes: [
          GoRoute(
            path: 'nueva',
            builder: (_, state) => TaskFormScreen(
              inicial: state.extra is TaskValues
                  ? state.extra! as TaskValues
                  : null,
            ),
          ),
          GoRoute(
            path: 'editar',
            redirect: (_, state) =>
                (state.extra is LocalTask &&
                        (state.extra! as LocalTask).recurrenceType == null) ||
                    state.extra is TaskEditRequest
                ? null
                : '/tareas',
            builder: (_, state) {
              final extra = state.extra;
              if (extra is TaskEditRequest) {
                return TaskFormScreen(
                  tarea: extra.tarea,
                  ocurrencia: extra.ocurrencia,
                  alcance: extra.alcance,
                );
              }
              return TaskFormScreen(tarea: extra! as LocalTask);
            },
          ),
        ],
      ),
      GoRoute(path: '/perfil', builder: (_, _) => const ProfileScreen()),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    cambios.dispose();
  });
  return router;
});

class _Cargando extends StatelessWidget {
  const _Cargando();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: CircularProgressIndicator(semanticsLabel: 'Abriendo Taskillo'),
    ),
  );
}
