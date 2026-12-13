# Sincronización de notas

La sincronización es un plugin desactivado de fábrica. Actívalo en **Opciones → Plugins → Sincronización**: aparecerán la sección **Opciones → Sincronización** y, al pie de la columna de notas, el destino, el estado, la fecha de la última sincronización y un botón para sincronizar. Desactivarlo no borra ninguna copia. «Cambios pendientes» indica que este dispositivo tiene notas, tareas, carpetas, espacios o adjuntos que el destino aún no ha recibido.

## Sincronización automática

Empieza a funcionar cuando sincronizas a mano por primera vez con el destino elegido; cambiar de destino exige hacerlo de nuevo. En **Opciones → Sincronización**:

| Ajuste | Valor inicial |
| --- | --- |
| Sincronizar automáticamente | Sí |
| Al abrir Notekat y al volver | Sí, una vez por minuto como máximo |
| Después de cada cambio | Sí |
| Espera tras el último cambio | 30 segundos (10 segundos a 5 minutos) |
| Buscar cambios de otros dispositivos cada | 5 minutos (nunca a 60 minutos) |
| Al cerrar Notekat | Sí, durante 10 segundos como máximo |
| Recordar el acceso en este dispositivo | Sí |

Primero se consulta la versión remota: si nadie ha cambiado nada, no se descarga ni se envía la bóveda. Después solo viaja lo que ha cambiado (ver [Cómo se guarda la copia](#cómo-se-guarda-la-copia)). Los ajustes son de cada dispositivo.

Sin conexión se reintenta en la siguiente comprobación. Si el servidor rechaza el acceso o desaparece la copia remota (por ejemplo, un NAS sin montar), se detiene hasta que sincronices a mano. En móvil, el sistema puede interrumpir el envío al salir; se completa al volver. Si la misma nota cambia en dos dispositivos antes de sincronizarse, se conservan ambas copias.

El acceso recordado se guarda en el almacén seguro del sistema (Secret Service en Linux, llavero en macOS e iOS, Administrador de credenciales en Windows y almacén de claves en Android). La contraseña de WebDAV solo se usa con el servidor y el usuario con los que se guardó. Si el almacén no está disponible, y siempre en web, el acceso se mantiene en memoria hasta cerrar.

## Cómo se guarda la copia

La copia compartida es un índice, `notekat-boveda.json`, con carpetas, espacios, tareas, eliminaciones, la lista de adjuntos y una huella (SHA-256) de cada nota. Cada nota y cada adjunto se guardan aparte, como un objeto con nombre por su huella que nunca se modifica: `notekat-objeto-n-…` para las notas y `notekat-objeto-a-…` para los adjuntos. Al sincronizar se descarga el índice y solo las notas y los adjuntos que este dispositivo no tiene; se suben solo los nuevos. Editar una nota en una bóveda de 1.000 envía esa nota y el índice, no la bóveda entera.

Lo que deja de usarse no se borra en la misma sincronización, sino en la siguiente, para que un dispositivo que esté leyendo el índice anterior lo encuentre. Si a una nota le falta su objeto (por ejemplo, borrado a mano), un dispositivo que la tenga en otra versión pone la suya y repara la copia; uno que no la tenga avisa de que la copia ha cambiado y lo vuelve a intentar. Si todos la tienen en la misma versión, nadie lo nota al sincronizar, porque nadie la descarga: por eso cada sincronización manual (el botón, no la automática) repasa la lista de objetos de la copia y vuelve a subir los que falten y este dispositivo tenga. En la web con WebDAV no se hace, porque pediría al servidor más permisos CORS (PROPFIND).

**Todos los dispositivos deben usar la misma versión de Notekat.** La primera sincronización de una versión con este formato convierte la copia existente; desde ese momento, Notekat 0.9.0 y anteriores avisan de que la versión de la bóveda no es compatible y no la modifican.

## WebDAV

1. Crea una carpeta dedicada en Nextcloud, ownCloud o el servicio WebDAV de tu NAS.
2. Abre **Opciones → Sincronización → WebDAV** e introduce la URL de esa carpeta, el usuario y una contraseña de aplicación.
3. Pulsa **Sincronizar ahora** en cada dispositivo. Después se sincroniza sola.

Notekat lee y escribe `notekat-boveda.json` y sus objetos `notekat-objeto-…` en esa carpeta. No modifica archivos ajenos. La contraseña se guarda solo en el [almacén seguro](#sincronización-automática), si lo permites; la URL y el usuario se guardan localmente.

Con usuario y contraseña, Notekat exige **HTTPS** y no envía nada a una dirección `http://`. Para un NAS de tu red local puedes activar **Permitir HTTP sin cifrar para este servidor**: la contraseña viajará en claro, así que úsalo solo en una red de confianza. El permiso vale para esa dirección; si la cambias, hay que darlo otra vez. El propio equipo (`localhost`) no lo necesita.

**Probar conexión** comprueba la carpeta sin escribir nada y dice si ya contiene una copia de Notekat. Los fallos se explican por separado: usuario o contraseña rechazados (en Nextcloud, usa una contraseña de aplicación), falta de permiso, carpeta inexistente, una dirección que no es WebDAV o un servidor sin ETag fuerte. Ninguno de esos mensajes muestra la dirección ni las credenciales.

La copia incluye notas, tareas, proyectos, hitos, carpetas, espacios y adjuntos, incluidas las copias conservadas para Deshacer y las notas de la papelera. Cada adjunto viaja una sola vez, tal cual. [Detalles de almacenamiento y límites](editor.md#adjuntos).

El servidor debe admitir GET, PUT y precondiciones HTTP; con HEAD se evita descargar el índice para comprobar si ha cambiado, y con DELETE se retiran los objetos que ya no se usan (si no lo admite, se quedan sin estorbar). Si existe el documento, debe proporcionar un ETag fuerte; la escritura utiliza `If-Match`. En la primera escritura se utiliza `If-None-Match: *`. Un cambio concurrente produce un error recuperable; vuelve a sincronizar para obtener la nueva versión. Los redireccionamientos no se siguen automáticamente para no reenviar credenciales a otro destino.

Desde web, el servidor debe permitir CORS desde el origen de Notekat: métodos GET/HEAD/PUT/DELETE, cabeceras Authorization, Content-Type, If-Match e If-None-Match, y `Access-Control-Expose-Headers: ETag`. También debe atender la preconsulta OPTIONS. Una aplicación web HTTPS no puede conectarse a un servidor HTTP bloqueado como contenido mixto.

## Google Drive

Disponible en Linux, Windows, macOS, Android, iOS y web si la compilación incluye credenciales. En **Opciones → Sincronización → Google Drive**, **Sincronizar ahora** abre Google para elegir la cuenta. El permiso (`drive.appdata`) solo alcanza la carpeta privada de Notekat: no aparece entre tus archivos y Notekat no puede ver los demás. Si eliminas los datos ocultos de la aplicación desde los ajustes de Drive, se borra esa copia.

En escritorio el permiso se recuerda en el [almacén seguro](#sincronización-automática); en Android e iOS lo gestiona el sistema, y en web se pide de nuevo al recargar la página. El correo de la cuenta se guarda en las preferencias locales. Mientras se espera el permiso en el navegador, **Cancelar** corta la espera. **Desconectar** olvida el acceso en el dispositivo aunque no haya red; si no se puede retirar también en Google, Notekat lo avisa para hacerlo en myaccount.google.com/permissions.

Cada sincronización crea un índice con un identificador reservado por la versión anterior. Si dos dispositivos escriben a la vez, Drive acepta uno y el otro recibe un error recuperable; vuelve a sincronizar. Se conserva también la versión inmediatamente anterior. Los objetos de notas y adjuntos son archivos de la misma carpeta privada.

### Credenciales para compilar

En un mismo proyecto de Google Cloud, con la API de Google Drive activada (y la **Google Calendar API** si vas a usar también el plugin [Calendario y Google Calendar](plugins.md#calendario-y-google-calendar)) y la pantalla de consentimiento configurada, se crean los clientes OAuth. Ningún valor se guarda en el repositorio: GitHub Actions los lee de **Settings → Secrets and variables → Actions**.

| Cliente OAuth | Dónde se configura |
| --- | --- |
| Aplicación de escritorio | Variable `NOTEKAT_GOOGLE_ESCRITORIO_ID` y secreto `NOTEKAT_GOOGLE_ESCRITORIO_SECRETO` |
| Aplicación web, con el origen donde se sirva Notekat | Variable `NOTEKAT_GOOGLE_WEB_ID`, que también usa Android |
| iOS (`io.github.aleixenandros.notekat`) | Variable `NOTEKAT_GOOGLE_IOS_ID` |
| Android (`io.github.aleixenandros.notekat`), uno por cada huella SHA-1 de firma | Solo en Google Cloud |

El secreto de escritorio se incluye en los ejecutables de escritorio: Google no lo considera confidencial en aplicaciones instaladas y la autorización se protege con PKCE.

Para compilar en local, copia `configuracion/google_drive.ejemplo.json` como `configuracion/google_drive.json`, que Git ignora, y rellénalo:

```bash
flutter run --dart-define-from-file=configuracion/google_drive.json
```

En iOS añade además `ios/Flutter/Google.xcconfig`, también ignorado, con el identificador invertido: `NOTEKAT_GOOGLE_IOS_ESQUEMA=com.googleusercontent.apps.…`. La aplicación debe estar firmada. Sin credenciales, la opción aparece desactivada.

Los paquetes para las tiendas llevan además `--dart-define=NOTEKAT_TIENDA=true`, que oculta **Comprobar actualizaciones**; el de Google Play no compila sin él:

```bash
flutter build appbundle --release --dart-define-from-file=configuracion/google_drive.json --dart-define=NOTEKAT_TIENDA=true
```

En iOS se oculta siempre. El IPA para App Store se compila en un Mac con `herramientas/compilar_ios_tienda.sh`, que escribe `Google.xcconfig`, se detiene si falta el identificador de Google para iOS y comprueba que el paquete lo incluye.

## Carpeta o NAS

En Linux, Windows o macOS, monta el recurso SMB/NFS mediante el sistema operativo. Selecciona su carpeta desde **Opciones → Sincronización → Carpeta / NAS**: Notekat escribe en ella `notekat-boveda.json` y la subcarpeta `notekat-objetos`. No es un cliente SMB incorporado. Esta opción utiliza bloqueo de archivo y comparación de la versión previa; el NAS debe respetar esos bloqueos. Las carpetas montadas no están disponibles desde web ni desde los selectores móviles de esta primera versión.

## Conflictos

Cada dispositivo conserva la huella de la última versión compartida. Si solo cambia una copia se propaga el cambio. Si cambian ambas se conservan la nota local y una copia remota con un identificador de conflicto. Si las dos versiones tienen el mismo texto no se crea ninguna copia.

El aviso de la sincronización y el pie de la columna ofrecen **Revisar conflictos**. Para cada pareja se ven las dos versiones y sus diferencias, y se elige **Conservar la local**, **Conservar la remota**, **Conservar ambas** o **Combinar**: un editor que parte de una de ellas o de una mezcla con marcas. La versión descartada queda en el historial de la nota, y cancelar deja las dos copias como estaban. La primera conexión a un destino con versiones distintas también conserva ambas copias.

Mover una nota a la papelera se propaga como estado recuperable. Eliminarla definitivamente también se propaga: el documento conserva su identificador y la fecha de su última versión para que no reaparezca. Si otro dispositivo la había modificado sin sincronizar, prevalece esa versión. Los adjuntos no se eliminan. Los que liberas en **Opciones → Almacenamiento** se borran solo de ese dispositivo: la copia remota los conserva y no se vuelven a descargar mientras ninguna nota los mencione.

Los espacios siguen las mismas reglas que las carpetas. Cuando existe más de uno, la bóveda usa el formato 3, que las versiones hasta la 0.2.4 rechazan: actualiza Notekat en todos los dispositivos antes de crear espacios. Si otro dispositivo elimina un espacio, las tareas que otro le hubiera añadido pasan al principal. El icono y el color de un espacio, y el color de cada carpeta, los decide el dispositivo que los ha cambiado desde la última sincronización; si los cambian los dos, este. Una versión anterior a la 0.9.2 no los conoce y no los borra al escribir.

 El renombrado y la eliminación de carpetas previamente sincronizadas también se propagan; al eliminar una carpeta, sus notas pasan a la raíz. Si una nota concurrente o en conflicto todavía utiliza una carpeta, esta se conserva. En la primera conexión se reúnen las carpetas existentes en ambos lados. No se sincronizan los eventos del calendario (tienen su propia sincronización), las preferencias, los plugins importados, catálogos personalizados ni credenciales. El transporte cifra en tránsito únicamente cuando se usa HTTPS; no hay cifrado de extremo a extremo del documento remoto.

### Notas con el mismo título

Los enlaces van por título, así que en cada espacio los títulos son únicos. Si dos dispositivos crean por separado una nota con el mismo título, al sincronizar se conservan las dos: mantiene el título la más antigua y la otra recibe el primer sufijo libre («Plan (2)»), sincronice antes quien sincronice. Los enlaces de cada dispositivo siguen llevando a su nota: donde hace falta, `[[Plan]]`, `[[Plan#Hoy|hoy]]` e `![[Plan]]` pasan a nombrar «Plan (2)» con la misma sección y el mismo alias. El código literal no se toca y el texto anterior queda en el historial de la nota. Lo mismo ocurre si un dispositivo cambia el título de una nota que otro acaba de enlazar con el título de antes. Un enlace a una nota que otro dispositivo ha eliminado o llevado a otro espacio sigue al título, como en un solo dispositivo.

Hay un caso que no se puede decidir: una nota que ya estaba en los dos dispositivos enlaza un título que cada uno ha dado después a una nota distinta. Entonces el texto no se toca, el enlace queda en la más antigua y la otra lectura se guarda como copia en conflicto: cuenta en el aviso de la sincronización y se resuelve en **Revisar conflictos** como cualquier otra («Local» es la nota tal como queda y «Remota», la que enlaza la otra). Si el título nuevo de una nota no cabe en un enlace (lleva `|` o corchetes), el enlace se deja como estaba y la sincronización lo cuenta entre los conflictos.

Para leer los enlaces que llegan de otro dispositivo sin descargar las notas que no han cambiado en la copia, cada dispositivo recuerda el título que tenía cada nota en la última sincronización. La primera sincronización tras actualizar desde una versión anterior aún no los tiene: si en este dispositivo se ha cambiado el título de una nota, los enlaces que otro haya escrito entretanto con el título de antes no la siguen.

### Tareas, proyectos e hitos

Se comparten siempre, con o sin el plugin **Tareas avanzadas**. Se mezclan campo a campo: completar una tarea en un dispositivo y cambiar su fecha en otro conserva ambas cosas. Si los dos cambian el mismo campo prevalece el cambio más reciente, según el reloj de cada dispositivo; si es el título o la descripción de una tarea, se conserva además la otra versión como una tarea aparte.

Lo eliminado se anota para que no reaparezca, salvo que otro dispositivo lo estuviera cambiando sin sincronizar. Que el documento llegue sin tareas no elimina nada: las versiones hasta la 0.4.0 lo reescriben sin ellas, y vuelven con la siguiente sincronización de un dispositivo actualizado.

Las pruebas del proyecto ejecutan un servidor HTTP local para comprobar autorización y ETag, y dos bóvedas sobre una carpeta temporal para comprobar intercambio y conflictos. Una configuración concreta de NAS debe probarse con su servidor real.
