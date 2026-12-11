import 'package:material_ui/material_ui.dart';

/// Clase de ventana por el ancho disponible (research R3).
///
/// - [compact]: menos de 600 dp; barra inferior y diseño de móvil.
/// - [medium]: de 600 a 1099 dp; raíl y diseño de móvil en una columna.
/// - [expanded]: 1100 dp o más; raíl con logo y disposición de escritorio.
enum WindowClass { compact, medium, expanded }

/// Primer ancho (en dp) de la clase [WindowClass.medium].
const kMediumMinWidth = 600.0;

/// Primer ancho (en dp) de la clase [WindowClass.expanded].
const kExpandedMinWidth = 1100.0;

/// Clase de ventana para un ancho en dp.
WindowClass windowClassFor(double width) {
  if (width >= kExpandedMinWidth) return WindowClass.expanded;
  if (width >= kMediumMinWidth) return WindowClass.medium;
  return WindowClass.compact;
}

/// Clase de ventana del contexto, por el ancho de la ventana.
WindowClass windowClassOf(BuildContext context) =>
    windowClassFor(MediaQuery.sizeOf(context).width);

/// Ancho máximo de las listas en una columna (Calendario en compacto y medio,
/// Sin fecha) en ventanas anchas (punto 19 b de la 003).
const anchoMaximoDeLista = 720.0;
