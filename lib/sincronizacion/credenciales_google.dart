/// Identificadores OAuth de Notekat en Google Cloud.
///
/// No se versionan: se inyectan al compilar, desde las variables de GitHub
/// Actions o con `--dart-define-from-file=configuracion/google_drive.json`. Una
/// compilación sin ellos funciona con la conexión a Google Drive desactivada.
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

/// Cliente de iOS; su esquema de retorno se configura en `Google.xcconfig`.
const idClienteGoogleIos = String.fromEnvironment('NOTEKAT_GOOGLE_IOS_ID');

/// Solo la carpeta privada de la aplicación en Drive: Notekat no ve ni toca
/// el resto de archivos del usuario.
const alcancesGoogleDrive = ['https://www.googleapis.com/auth/drive.appdata'];

/// Acceso a eventos y lista de calendarios de Google Calendar.
const alcancesGoogleCalendar = [
  'https://www.googleapis.com/auth/calendar.events',
  'https://www.googleapis.com/auth/calendar.calendarlist.readonly',
];
