# Política de privacidad de Notekat

Última actualización: 1 de enero de 2027.

Notekat es una aplicación de notas que funciona en tu dispositivo. Esta política explica qué datos maneja y adónde se envían.

## Datos que no recogemos

Notekat no tiene cuentas de usuario, publicidad, analítica ni sistemas de seguimiento. El desarrollador no recibe tus notas, tus adjuntos, tus tareas, tus eventos de calendario ni tus preferencias, ni ningún dato personal o de uso.

## Datos que se guardan en tu dispositivo

Las notas y sus versiones anteriores, las carpetas, adjuntos, tareas, eventos del calendario y preferencias se guardan en el almacenamiento de la aplicación en tu dispositivo (en la versión web, en el almacenamiento del navegador). Si desinstalas la aplicación o borras sus datos, se eliminan.

Si pones **recordatorios**, su título y su hora se entregan al sistema del dispositivo para que avise; no salen de él. En Android, Notekat guarda además los títulos de los próximos recordatorios y de las últimas notas para su **widget**, que los enseña en la pantalla de inicio si lo añades.

Si «Recordar el acceso en este dispositivo» está activado en **Opciones → Sincronización** o en **Opciones → Calendario**, la contraseña de WebDAV y, en escritorio, los permisos de Google Drive y Google Calendar se guardan en el almacén seguro del sistema (el llavero en Linux, macOS e iOS, el almacén de credenciales en Windows y el almacén de claves en Android). Nunca se incluyen en las notas, la sincronización ni las exportaciones. Se borran al desactivar esa opción, desconectar la cuenta o desactivar el plugin. En la versión web no se guardan.

## Conexiones de red

Notekat solo se conecta a internet en estos casos:

- **Sincronización.** Si configuras la sincronización WebDAV, tus notas, tareas, proyectos, hitos, carpetas y adjuntos se envían al servidor que indiques, con el usuario y la contraseña que escribas. Ese servidor es tuyo o de un proveedor que eliges tú, y su tratamiento de los datos se rige por sus propias condiciones. La contraseña solo se envía a ese servidor. La sincronización se repite automáticamente si la tienes activada. Te recomendamos usar HTTPS.
- **Google Drive.** Si eliges esta opción, Notekat pide permiso a Google para usar únicamente su carpeta privada en tu Drive (`drive.appdata`) y guarda allí tus notas, tareas, proyectos, hitos, carpetas y adjuntos. También consulta la dirección de correo de la cuenta para distinguir una cuenta de otra y la guarda en tu dispositivo. El desarrollador no recibe nada de ello. Puedes retirar el permiso en myaccount.google.com/permissions.
- **Google Calendar.** Si activas el plugin opcional **Calendario y Google Calendar** y decides sincronizar con tu cuenta de Google, Notekat solicita los alcances `calendar.calendarlist.readonly` (para que elijas qué calendario sincronizar) y `calendar.events` (para leer, crear, actualizar y eliminar tus eventos de forma bidireccional entre tu dispositivo y Google Calendar). La comunicación es directa entre tu dispositivo y las API de Google; el desarrollador no opera ningún servidor intermedio ni recibe, almacena o comparte tus datos de calendario. Puedes desconectar el calendario desde **Opciones → Calendario** o retirar el permiso en myaccount.google.com/permissions.
- **Orígenes de datos de Tareas avanzadas.** Si añades un origen, Notekat se conecta a la dirección que indiques con el usuario y la contraseña que escribas, para leer su tablero y las fichas que abras, y enviar los cambios que hagas y los comentarios que escribas. La comunicación es directa entre tu dispositivo y ese servidor. Sus tareas no se guardan en Notekat. La contraseña se guarda en el almacén seguro del sistema si activas «Recordar el acceso en este dispositivo», y se borra al quitar el origen.
- **Uso limitado de las API de Google.** El uso y la transferencia a cualquier otra aplicación que haga Notekat de la información recibida de las API de Google cumplen la [Política de datos de usuario de los servicios de las API de Google](https://developers.google.com/terms/api-services-user-data-policy), incluidos los requisitos de uso limitado.
- **Versión web.** La página y la aplicación web están alojadas en GitHub Pages; GitHub recibe las visitas, incluida la dirección IP, según su propia política de privacidad. Tus notas no se envían a GitHub.
- **Comprobar actualizaciones.** Al pulsar «Comprobar actualizaciones», la aplicación consulta la última versión publicada en GitHub (api.github.com). No se envía ningún dato de tus notas; GitHub recibe la petición como cualquier visita web.
- **Contenido que tú enlazas.** Si una nota contiene una imagen o un enlace a una dirección web, al mostrarla o abrirla se contacta con ese servidor.

## Compartir una nota

Al pulsar **Compartir**, Notekat entrega el texto de la nota, o el archivo que elijas, a la aplicación que selecciones en la hoja de compartir del sistema o a tu programa de correo. Notekat no lo envía a ningún otro sitio: lo que esa aplicación haga con la nota se rige por sus propias condiciones.

## Permisos

En Android, Notekat solicita acceso a internet para las funciones anteriores. Para los recordatorios, pide permiso para enviar notificaciones al poner el primero y, si quieres que suenen a su hora exacta, para usar alarmas; también se inicia con el teléfono, solo para volver a programarlos. Los archivos que adjuntas se eligen con el selector del sistema y se copian dentro de la aplicación.

## Menores

Notekat no está dirigida específicamente a menores y no recoge datos de nadie, tampoco de menores.

## Cambios

Si esta política cambia, la nueva versión se publicará en esta misma dirección con su fecha de actualización.

## Contacto

Para cualquier pregunta sobre privacidad: aleixenandros@gmail.com.
