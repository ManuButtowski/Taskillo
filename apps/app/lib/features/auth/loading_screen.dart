import 'package:material_ui/material_ui.dart';
import 'package:taskillo/shared/marca/taskillo_logo.dart';

/// Carga (lámina 1): logo, "Taskillo" y, abajo, el círculo de progreso con
/// "Cargando…" mientras se comprueba la sesión guardada.
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      key: const Key('pantalla-carga'),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ExcludeSemantics(child: TaskilloLogo(size: 112)),
                    const SizedBox(height: 20),
                    Text(
                      'Taskillo',
                      style: tema.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: tema.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                semanticsLabel: 'Abriendo Taskillo',
              ),
            ),
            const SizedBox(height: 12),
            ExcludeSemantics(
              child: Text(
                'Cargando…',
                style: tema.textTheme.bodyMedium?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 64),
          ],
        ),
      ),
    );
  }
}
