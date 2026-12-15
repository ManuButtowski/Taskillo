import 'dart:async';

import 'package:taskillo/features/today_widget/widget_launch.dart';

/// Enlaces del widget falsos: [arranque] es el que abrió la app; [tocar] simula
/// un toque con la app viva.
class FakeLaunchSource implements WidgetLaunchSource {
  FakeLaunchSource([this.arranque]);

  final String? arranque;
  final _toques = StreamController<Uri?>.broadcast(sync: true);

  void tocar(String uri) => _toques.add(Uri.parse(uri));

  @override
  Future<Uri?> initial() async =>
      arranque == null ? null : Uri.parse(arranque!);

  @override
  Stream<Uri?> get clicks => _toques.stream;
}
