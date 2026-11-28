/// Identificadores OAuth de Notekat en Google Cloud.
///
/// Se inyectan al compilar con `--dart-define-from-file=configuracion/google_drive.json`
/// (y el secreto de escritorio con `--dart-define`), de modo que una compilación
/// sin ellos sigue funcionando y solo oculta la conexión con Google Drive.
const idClienteGoogleEscritorio = String.fromEnvironment(
  'NOTEKAT_GOOGLE_ESCRITORIO_ID',
);

/// Google trata el secreto de una aplicación de escritorio como no confidencial,
/// pero su endpoint de tokens lo exige. Llega desde un secreto de CI.
const secretoClienteGoogleEscritorio = String.fromEnvironment(
  'NOTEKAT_GOOGLE_ESCRITORIO_SECRETO',
);

/// Cliente web: autoriza en el navegador y actúa como `serverClientId` en Android.
const idClienteGoogleWeb = String.fromEnvironment('NOTEKAT_GOOGLE_WEB_ID');

/// Solo la carpeta privada de la aplicación en Drive: Notekat no ve ni toca
/// el resto de archivos del usuario.
const alcancesGoogleDrive = ['https://www.googleapis.com/auth/drive.appdata'];
