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
import 'package:taskillo/features/profile/profile_screen.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/schedule/today_screen.dart';
import 'package:taskillo/features/schedule/undated_screen.dart';
import 'package:taskillo/features/shell/app_shell.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/task_form.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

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
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const TodayScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/cuadrante', builder: (_, _) => const DayScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/calendario',
                builder: (_, _) => const CalendarScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: '/sin-fecha', builder: (_, _) => const UndatedScreen()),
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
        // `/tareas` ya no es una pantalla (la sustituyen Hoy y Sin fecha): solo
        // quedan el formulario de nueva tarea y el de edición. En el redirect de
        // esta ruta padre, `matchedLocation` vale '/tareas' también al ir a sus
        // hijas: hay que mirar la ruta completa.
        redirect: (_, state) => state.uri.path == '/tareas' ? '/' : null,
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
                : '/',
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
