import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

/// Iconos de la interfaz (research R7): Material Symbols Rounded, como las
/// láminas. Los componentes y pantallas nuevas piden sus iconos aquí en lugar
/// de a `Icons.*`, para que el estilo sea uno solo. Se añaden según los usa cada
/// tarea (principio VI). Para el relleno de las láminas (icono elegido de la
/// navegación, chip de grupo) se usa `Icon(..., fill: 1)`.
abstract final class AppIcons {
  // Acciones generales.
  static const IconData today = Symbols.today_rounded;
  static const IconData check = Symbols.check_rounded;

  // Destinos de la navegación (láminas 9, 10 y 12); el elegido, con relleno.
  static const IconData navCalendar = Symbols.calendar_month_rounded;
  static const IconData navSchedule = Symbols.view_week_rounded;
  static const IconData navGroups = Symbols.folder_rounded;
  static const IconData navSocial = Symbols.group_rounded;
  static const IconData navProfile = Symbols.account_circle_rounded;

  // Ilustración de Social (lámina 9).
  static const IconData trophy = Symbols.trophy_rounded;
  static const IconData chat = Symbols.chat_bubble_rounded;

  // Estado de la sincronización (barra superior).
  static const IconData synced = Symbols.cloud_done_rounded;
  static const IconData syncing = Symbols.sync_rounded;
  static const IconData offline = Symbols.cloud_off_rounded;
  static const IconData syncError = Symbols.sync_problem_rounded;

  // Avisos.
  static const IconData error = Symbols.error_rounded;
  static const IconData warning = Symbols.schedule_rounded;
  static const IconData success = Symbols.check_circle_rounded;
  static const IconData info = Symbols.info_rounded;

  // Estado vacío por defecto.
  static const IconData empty = Symbols.event_available_rounded;
}
