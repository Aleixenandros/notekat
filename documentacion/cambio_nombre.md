# Cambio de nombre a Notekat

Desde la versión 0.2.2, el proyecto se llama **Notekat** y el paquete Dart es `notekat`. La interfaz, los catálogos XML, las notas de ejemplo nuevas, los ejecutables y los paquetes del CI utilizan el nuevo nombre. El archivo de entrada propio es `lib/aplicacion_notekat.dart`.

## Datos e instalaciones existentes

El cambio conserva las identidades persistentes para acceder a las bóvedas anteriores. Los títulos y contenidos de las notas del usuario no se reescriben.

- Android, iOS, macOS y Linux conservan `app.glosala.glosala` como identificador técnico de aplicación. Las actualizaciones móviles requieren la misma firma que la instalación anterior.
- El almacenamiento nativo conserva `Glosala/vault` dentro del soporte de aplicación. Windows sigue utilizando `app.glosala/Glosala/Glosala/vault` aunque el nombre visible y el ejecutable cambien. Linux admite también la ubicación antigua basada en el ejecutable `glosala`.
- La versión web mantiene la base IndexedDB `glosala`. Los datos siguen disponibles en el mismo navegador y origen web; cambiar de dominio no traslada el almacenamiento del navegador.
- El portable de Windows sigue guardando `datos/boveda` junto al EXE descargado. Se reconocen los marcadores `notekat.portable` y `glosala.portable`; el lanzador nuevo usa `NOTEKAT_PORTABLE_DIR` y la aplicación también admite la variable anterior.
- WebDAV y carpeta/NAS conservan `glosala-boveda.json` y `.glosala-bloqueo`. Mantener esos nombres evita crear bóvedas independientes o saltarse el bloqueo de clientes anteriores.
- Los enlaces Markdown internos nuevos se representan con `notekat:`; el editor también reconoce `glosala:`.

Los paquetes nuevos comienzan por `notekat`. DEB declara sustitución y conflicto con `glosala`; RPM declara su reemplazo. MSI y el instalador EXE conservan sus identificadores de actualización. La versión aumenta a 0.2.2 para que la instalación reconozca el cambio. En macOS la aplicación se llama `notekat.app`; al sustituir una copia manual anterior, retira la aplicación antigua de Aplicaciones para evitar dos accesos.

Las publicaciones históricas y sus archivos descargables mantienen sus nombres originales. Las notas de distribución identifican la versión a la que corresponden. `memoria/` continúa siendo privada y está excluida de Git.
