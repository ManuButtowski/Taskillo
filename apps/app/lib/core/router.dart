import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/features/completions/history_screen.dart';
import 'package:taskillo/features/timeline/post_detail_screen.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/assistant/assistant_screen.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/auth/forgot_password_screen.dart';
import 'package:taskillo/features/auth/loading_screen.dart';
import 'package:taskillo/features/auth/login_screen.dart';
import 'package:taskillo/features/auth/register_screen.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/group_form.dart';
import 'package:taskillo/features/groups/groups_screen.dart';
import 'package:taskillo/features/profile/privacy_screen.dart';
import 'package:taskillo/features/profile/profile_screen.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/social/invite_link.dart';
import 'package:taskillo/features/social/add_friend_screen.dart';
import 'package:taskillo/features/social/friend_detail_screen.dart';
import 'package:taskillo/features/social/friend_schedule_screen.dart';
import 'package:taskillo/features/social/requests_screen.dart';
import 'package:taskillo/features/social/social_screen.dart';
import 'package:taskillo/features/stats/stats_screen.dart';
import 'package:taskillo/features/templates/templates_screen.dart';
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
  // Navegador raíz: formularios a pantalla completa, sin la barra de pestañas.
  final raiz = GlobalKey<NavigatorState>(debugLabel: 'raiz');
  ref.listen<SessionState>(sessionProvider, (_, _) => cambios.value++);

  final router = GoRouter(
    navigatorKey: raiz,
    initialLocation: '/',
    refreshListenable: cambios,
    redirect: (context, state) {
      final sesion = ref.read(sessionProvider);
      // Enlace de invitación (spec 008, research R7): el token del fragmento
      // se guarda solo en memoria y la vista previa la abre el armazón con
      // sesión (`PendingInviteListener`); sin sesión, tras iniciarla.
      if (state.uri.path == '/invitacion') {
        final token = parseInviteToken(
          state.uri.fragment,
          origin: inviteOrigin,
        );
        if (token != null) ref.read(pendingInviteProvider).hold(token);
        return switch (sesion) {
          SessionLoading() => '/cargando',
          SessionAnonymous() => '/entrar',
          SessionActive() => '/social',
        };
      }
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
              GoRoute(
                path: '/',
                builder: (_, _) => const CalendarScreen(),
                routes: [
                  GoRoute(
                    path: 'sin-fecha',
                    builder: (_, _) => const UndatedScreen(),
                  ),
                  GoRoute(
                    path: 'plantillas',
                    builder: (_, _) => const TemplatesScreen(),
                  ),
                ],
              ),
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
                path: '/grupos',
                builder: (context, _) => GroupsScreen(
                  onCrear: () => context.push('/grupos/nuevo'),
                  onEditar: (g) => context.push('/grupos/editar', extra: g),
                ),
                routes: [
                  // El editor se abre a pantalla completa, sin la barra.
                  GoRoute(
                    path: 'nuevo',
                    parentNavigatorKey: raiz,
                    builder: (_, _) => const GroupFormScreen(),
                  ),
                  GoRoute(
                    path: 'editar',
                    parentNavigatorKey: raiz,
                    // Sin el grupo (p. ej. recarga directa), vuelve a la lista.
                    redirect: (_, state) =>
                        state.extra is LocalTaskGroup ? null : '/grupos',
                    builder: (_, state) =>
                        GroupFormScreen(grupo: state.extra! as LocalTaskGroup),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/social',
                builder: (_, _) => const SocialScreen(),
                routes: [
                  GoRoute(
                    path: 'anadir',
                    builder: (_, _) => const AddFriendScreen(),
                  ),
                  GoRoute(
                    path: 'solicitudes',
                    builder: (_, _) => const RequestsScreen(),
                  ),
                  GoRoute(
                    path: 'publicaciones/:postId',
                    builder: (_, s) =>
                        PostDetailScreen(postId: s.pathParameters['postId']!),
                  ),
                  GoRoute(
                    path: 'amigos/:userId',
                    builder: (_, s) =>
                        FriendDetailScreen(userId: s.pathParameters['userId']!),
                    routes: [
                      GoRoute(
                        path: 'cuadrante',
                        builder: (_, s) => FriendScheduleScreen(
                          userId: s.pathParameters['userId']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/perfil',
                builder: (_, _) => const ProfileScreen(),
                routes: [
                  GoRoute(
                    path: 'estadisticas',
                    builder: (_, _) => const StatsScreen(),
                  ),
                  GoRoute(
                    path: 'historial',
                    builder: (_, _) => const HistoryScreen(),
                  ),
                  GoRoute(
                    path: 'privacidad',
                    builder: (_, _) => const PrivacyScreen(),
                    routes: [
                      GoRoute(
                        path: 'bloqueados',
                        builder: (_, _) => const BlockedUsersScreen(),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      // Enlaces antiguos: el calendario es ahora la pantalla de inicio.
      GoRoute(path: '/calendario', redirect: (_, _) => '/'),
      // La resuelve el redirect global; esta entrada solo evita la página de error.
      GoRoute(path: '/invitacion', redirect: (_, _) => '/social'),
      GoRoute(path: '/cargando', builder: (_, _) => const LoadingScreen()),
      GoRoute(path: '/entrar', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/registro', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/olvide', builder: (_, _) => const ForgotPasswordScreen()),
      // Asistente de creación (spec 010): a pantalla completa, sin la barra. Con
      // un `LocalDate` como `extra`, ese día se propone si la frase no dice
      // cuándo (el `+` del widget).
      GoRoute(
        path: '/asistente',
        builder: (_, state) => AssistantScreen(
          defaultDate: state.extra is LocalDate
              ? state.extra! as LocalDate
              : null,
        ),
      ),
      GoRoute(
        path: '/tareas',
        // `/tareas` ya no es una pantalla (la sustituyen Calendario y Sin fecha): solo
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
    ],
  );
  ref.onDispose(() {
    router.dispose();
    cambios.dispose();
  });
  return router;
});
