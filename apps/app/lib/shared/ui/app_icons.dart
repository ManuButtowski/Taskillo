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
  static const IconData add = Symbols.add_rounded;
  static const IconData remove = Symbols.remove_rounded;
  static const IconData previous = Symbols.chevron_left_rounded;
  static const IconData next = Symbols.chevron_right_rounded;

  // Fila de tarea y su menú (láminas 6, 10 y 11).
  static const IconData repeats = Symbols.repeat_rounded;
  static const IconData alarm = Symbols.notifications_rounded;
  static const IconData notUploaded = Symbols.cloud_upload_rounded;
  static const IconData more = Symbols.more_vert_rounded;
  static const IconData edit = Symbols.edit_rounded;
  static const IconData skip = Symbols.event_busy_rounded;
  static const IconData delete = Symbols.delete_rounded;
  static const IconData setDate = Symbols.edit_calendar_rounded;

  // Formulario de tarea (lámina 7).
  static const IconData close = Symbols.close_rounded;
  static const IconData calendar = Symbols.calendar_today_rounded;
  static const IconData time = Symbols.schedule_rounded;
  static const IconData noGroup = Symbols.label_off_rounded;
  static const IconData groupDot = Symbols.circle_rounded;

  // Cuadrante (láminas 8 y 13).
  static const IconData dragHandle = Symbols.drag_indicator_rounded;

  // Destinos de la navegación (láminas 9, 10 y 12); el elegido, con relleno.
  static const IconData navCalendar = Symbols.calendar_month_rounded;
  static const IconData navSchedule = Symbols.view_week_rounded;
  static const IconData navGroups = Symbols.folder_rounded;
  static const IconData navSocial = Symbols.group_rounded;
  static const IconData navProfile = Symbols.account_circle_rounded;

  // Copas (spec 007, research R12) y la ilustración de Social (lámina 9). La
  // copa confirmada se pinta con relleno (`fill: 1`); la pendiente de
  // confirmar, solo el contorno.
  static const IconData trophy = Symbols.emoji_events_rounded;
  static const IconData trophyPending = Symbols.emoji_events_rounded;
  static const IconData streak = Symbols.local_fire_department_rounded;
  static const IconData goal = Symbols.flag_rounded;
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

  // Grupos (láminas 9 y 14).
  static const IconData reorder = Symbols.drag_handle_rounded;
  static const IconData noIcon = Symbols.block_rounded;

  // Acceso (láminas 1 y 2).
  static const IconData back = Symbols.arrow_back_rounded;
  static const IconData showPassword = Symbols.visibility_rounded;
  static const IconData hidePassword = Symbols.visibility_off_rounded;
  static const IconData recoverPassword = Symbols.lock_reset_rounded;
  static const IconData mail = Symbols.mail_rounded;
  static const IconData mailSent = Symbols.mark_email_read_rounded;

  // Perfil (láminas 5 y 15).
  static const IconData timeZone = Symbols.public_rounded;
  static const IconData email = Symbols.alternate_email_rounded;
  static const IconData username = Symbols.badge_rounded;
  static const IconData phone = Symbols.smartphone_rounded;
  static const IconData computer = Symbols.computer_rounded;
  static const IconData logout = Symbols.logout_rounded;
  static const IconData allDevices = Symbols.devices_rounded;

  // Social y privacidad (spec 008).
  static const IconData privacy = Symbols.shield_person_rounded;
  static const IconData block = Symbols.block_rounded;
  static const IconData visible = Symbols.visibility_rounded;
  static const IconData hidden = Symbols.visibility_off_rounded;
  static const IconData busy = Symbols.event_busy_rounded;
  static const IconData addFriend = Symbols.person_add_rounded;
  static const IconData requests = Symbols.move_to_inbox_rounded;
  static const IconData link = Symbols.link_rounded;
  static const IconData copy = Symbols.content_copy_rounded;
  static const IconData paste = Symbols.content_paste_rounded;
  static const IconData search = Symbols.search_rounded;
  static const IconData refresh = Symbols.refresh_rounded;
  static const IconData ranking = Symbols.leaderboard_rounded;
  static const IconData friends = Symbols.group_rounded;

  // Timeline y fotos (spec 009): publicado, publicación pendiente, foto,
  // cámara, comentarios, me gusta e historial.
  static const IconData published = Symbols.dynamic_feed_rounded;
  static const IconData publishPending = Symbols.schedule_send_rounded;
  static const IconData photo = Symbols.photo_rounded;
  static const IconData camera = Symbols.photo_camera_rounded;
  static const IconData comment = Symbols.mode_comment_rounded;
  static const IconData like = Symbols.favorite_rounded;
  static const IconData history = Symbols.history_rounded;
  static const IconData timeline = Symbols.dynamic_feed_rounded;
  static const IconData send = Symbols.send_rounded;

  // Asistente (spec 010).
  static const IconData assistant = Symbols.auto_awesome_rounded;
  static const IconData duration = Symbols.timelapse_rounded;
  static const IconData group = Symbols.folder_rounded;
  static const IconData microphone = Symbols.mic_rounded;
  static const IconData stop = Symbols.stop_rounded;

  // Estado vacío por defecto.
  static const IconData empty = Symbols.event_available_rounded;
}
