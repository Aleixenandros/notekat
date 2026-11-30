# Sincronización de notas

La sincronización es un plugin desactivado de fábrica. Actívalo en **Opciones → Plugins → Sincronización**: aparecerán la sección **Opciones → Sincronización** y, al pie de la columna de notas, el destino, el estado, la fecha de la última sincronización y un botón para sincronizar. Desactivarlo no borra ninguna copia. «Cambios pendientes» indica notas modificadas desde la última sincronización.

## WebDAV

1. Crea una carpeta dedicada en Nextcloud, ownCloud o el servicio WebDAV de tu NAS.
2. Abre **Opciones → Sincronización → WebDAV** e introduce la URL de esa carpeta, el usuario y una contraseña de aplicación.
3. Pulsa **Sincronizar ahora** en cada dispositivo.

Notekat lee y escribe `glosala-boveda.json`. No modifica archivos ajenos de la carpeta. La contraseña permanece solo en memoria, hasta cerrar Notekat; la URL y el usuario se guardan localmente. Usa HTTPS cuando envíes credenciales.

El documento incluye notas, carpetas, espacios y adjuntos, incluidas las copias conservadas para Deshacer y las notas de la papelera. Los binarios se transmiten en base64; los vídeos grandes aumentan el tamaño y el tiempo de cada sincronización. Las bóvedas con adjuntos requieren una versión actualizada de Notekat en ambos dispositivos. [Detalles de almacenamiento y límites](editor.md#adjuntos).

El servidor debe admitir GET, PUT y precondiciones HTTP. Si existe el documento, debe proporcionar un ETag fuerte; la escritura utiliza `If-Match`. En la primera escritura se utiliza `If-None-Match: *`. Un cambio concurrente produce un error recuperable; vuelve a sincronizar para obtener la nueva versión. Los redireccionamientos no se siguen automáticamente para no reenviar credenciales a otro destino.

Desde web, el servidor debe permitir CORS desde el origen de Notekat: métodos GET/PUT, cabeceras Authorization, Content-Type, If-Match e If-None-Match, y `Access-Control-Expose-Headers: ETag`. También debe atender la preconsulta OPTIONS. Una aplicación web HTTPS no puede conectarse a un servidor HTTP bloqueado como contenido mixto.

## Google Drive

Disponible en Linux, Windows, macOS, Android, iOS y web si la compilación incluye credenciales. En **Opciones → Sincronización → Google Drive**, **Sincronizar ahora** abre Google para elegir la cuenta. El permiso (`drive.appdata`) solo alcanza la carpeta privada de Notekat: no aparece entre tus archivos y Notekat no puede ver los demás. Si eliminas los datos ocultos de la aplicación desde los ajustes de Drive, se borra esa copia.

En escritorio y web el acceso se mantiene en memoria y se pide de nuevo al reiniciar; en Android e iOS lo gestiona el sistema. El correo de la cuenta se guarda en las preferencias locales.

Cada sincronización crea un archivo con un identificador reservado por la versión anterior. Si dos dispositivos escriben a la vez, Drive acepta uno y el otro recibe un error recuperable; vuelve a sincronizar. Se conserva también la versión inmediatamente anterior.

### Credenciales para compilar

En un mismo proyecto de Google Cloud, con la API de Google Drive activada y la pantalla de consentimiento configurada, se crean los clientes OAuth. Ningún valor se guarda en el repositorio: GitHub Actions los lee de **Settings → Secrets and variables → Actions**.

| Cliente OAuth | Dónde se configura |
| --- | --- |
| Aplicación de escritorio | Variable `NOTEKAT_GOOGLE_ESCRITORIO_ID` y secreto `NOTEKAT_GOOGLE_ESCRITORIO_SECRETO` |
| Aplicación web, con el origen donde se sirva Notekat | Variable `NOTEKAT_GOOGLE_WEB_ID`, que también usa Android |
| iOS (`app.glosala.glosala`) | Variable `NOTEKAT_GOOGLE_IOS_ID` |
| Android (`io.github.aleixenandros.notekat`), uno por cada huella SHA-1 de firma | Solo en Google Cloud |

El secreto de escritorio se incluye en los ejecutables de escritorio: Google no lo considera confidencial en aplicaciones instaladas y la autorización se protege con PKCE.

Para compilar en local, copia `configuracion/google_drive.ejemplo.json` como `configuracion/google_drive.json`, que Git ignora, y rellénalo:

```bash
flutter run --dart-define-from-file=configuracion/google_drive.json
```

En iOS añade además `ios/Flutter/Google.xcconfig`, también ignorado, con el identificador invertido: `NOTEKAT_GOOGLE_IOS_ESQUEMA=com.googleusercontent.apps.…`. La aplicación debe estar firmada. Sin credenciales, la opción aparece desactivada.

## Carpeta o NAS

En Linux, Windows o macOS, monta el recurso SMB/NFS mediante el sistema operativo. Selecciona su carpeta desde **Opciones → Sincronización → Carpeta / NAS**. No es un cliente SMB incorporado. Esta opción utiliza bloqueo de archivo y comparación de la versión previa; el NAS debe respetar esos bloqueos. Las carpetas montadas no están disponibles desde web ni desde los selectores móviles de esta primera versión.

## Conflictos

Cada dispositivo conserva la huella de la última versión compartida. Si solo cambia una copia se propaga el cambio. Si cambian ambas se conservan la nota local y una copia remota con un identificador de conflicto. Puedes compararlas, reunir el contenido y mover la copia sobrante a la papelera. La primera conexión a un destino con versiones distintas también conserva ambas copias.

Mover una nota a la papelera se propaga como estado recuperable. Eliminarla definitivamente también se propaga: el documento conserva su identificador y la fecha de su última versión para que no reaparezca. Si otro dispositivo la había modificado sin sincronizar, prevalece esa versión. Los adjuntos no se eliminan.

Los espacios siguen las mismas reglas que las carpetas. Cuando existe más de uno, la bóveda usa el formato 3, que las versiones hasta la 0.2.4 rechazan: actualiza Notekat en todos los dispositivos antes de crear espacios. Si otro dispositivo elimina un espacio, sus tareas locales pasan al principal.

 El renombrado y la eliminación de carpetas previamente sincronizadas también se propagan; al eliminar una carpeta, sus notas pasan a la raíz. Si una nota concurrente o en conflicto todavía utiliza una carpeta, esta se conserva. En la primera conexión se reúnen las carpetas existentes en ambos lados. No se sincronizan tareas, preferencias, catálogos personalizados ni credenciales. El transporte cifra en tránsito únicamente cuando se usa HTTPS; no hay cifrado de extremo a extremo del documento remoto.

Las pruebas del proyecto ejecutan un servidor HTTP local para comprobar autorización y ETag, y dos bóvedas sobre una carpeta temporal para comprobar intercambio y conflictos. Una configuración concreta de NAS debe probarse con su servidor real.
