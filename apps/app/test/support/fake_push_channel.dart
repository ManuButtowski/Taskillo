import 'package:taskillo/push/push_channel.dart';

/// Canal de avisos falso: entrega [token] como lo haría Kotlin.
class FakePushChannel implements PushChannel {
  FakePushChannel([this.token]);

  String? token;
  int pedidos = 0;

  @override
  Future<String?> getToken() async {
    pedidos++;
    return token;
  }

  @override
  void onSyncRequested(void Function()? handler) {}
}
