@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';

/// Muestrario del tema (T002): botones, campo, aviso y selector de modo, en
/// claro y en oscuro. Las referencias se generan en Linux con
/// `scripts/goldens.sh`; en Windows se excluye (`--exclude-tags golden`).
void main() {
  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    testWidgets('muestrario del tema $nombre', (tester) async {
      tester.view.physicalSize = const Size(400, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: tema,
          home: const Scaffold(body: _Muestrario()),
        ),
      );
      await expectLater(
        find.byType(_Muestrario),
        matchesGoldenFile('referencias/tema_$nombre.png'),
      );
    });
  }
}

class _Muestrario extends StatelessWidget {
  const _Muestrario();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final texto = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Escribe el código', style: texto.headlineSmall),
        const SizedBox(height: 4),
        Text('Caduca en 30 minutos.', style: texto.bodyMedium),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: tokens.warningSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.schedule, color: tokens.warning, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tu sesión ha caducado. Inicia sesión de nuevo.',
                  style: TextStyle(color: tokens.onWarningSoft),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextFormField(
          initialValue: 'manuel@ejemplo.com',
          decoration: const InputDecoration(labelText: 'Correo electrónico'),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: () {}, child: const Text('Iniciar sesión')),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () {}, child: const Text('Crear cuenta')),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () {},
          child: const Text('He olvidado mi contraseña'),
        ),
        const SizedBox(height: 16),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Mes')),
            ButtonSegment(value: 1, label: Text('Semana')),
          ],
          selected: const {0},
          onSelectionChanged: (_) {},
        ),
      ],
    );
  }
}
