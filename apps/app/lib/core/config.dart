/// Origen de la API (sin `/api/v1`). Se fija al compilar con
/// `--dart-define=API_BASE_URL=...`.
const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:3000',
);

/// Prefijo de versión de la API.
const apiPrefix = '/api/v1';

/// Hosts con los que un build de release puede usar `http` (solo la propia
/// máquina; `10.0.2.2` es el PC visto desde el emulador de Android y solo vale
/// en debug).
const _hostsHttpEnRelease = {'localhost', '127.0.0.1'};

/// Comprueba la URL base de la API y lanza [StateError] si no es válida.
///
/// En release solo se admite `https`, salvo `http` contra la propia máquina:
/// así un build publicado no manda credenciales sin cifrar. En debug se admite
/// además `http` contra cualquier host (`10.0.2.2` para el emulador). El mensaje
/// no incluye la URL (puede llevar credenciales).
void validarApiBaseUrl(String url, {required bool release}) {
  const ayuda = 'Compila con --dart-define=API_BASE_URL=https://tu-servidor '
      '(en release solo se admite https, salvo http://localhost y '
      'http://127.0.0.1).';
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) {
    throw StateError('API_BASE_URL no es una URL válida. $ayuda');
  }
  switch (uri.scheme) {
    case 'https':
      return;
    case 'http':
      if (!release || _hostsHttpEnRelease.contains(uri.host)) return;
      throw StateError('API_BASE_URL usa http en un build de release. $ayuda');
    default:
      throw StateError('API_BASE_URL debe empezar por https. $ayuda');
  }
}
