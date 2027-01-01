<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="recursos/iconos/notekat_oscuro.png">
  <img src="recursos/iconos/notekat_claro.png" width="112" alt="El gato de Notekat">
</picture>

# Notekat

**Tus notas Markdown, en tu dispositivo y conectadas entre sí.**

Sin cuentas, sin anuncios y sin seguimiento. Para Linux, Windows, macOS, Android, iOS y web.

[![Última versión](https://img.shields.io/github/v/release/Aleixenandros/notekat?label=versi%C3%B3n&color=7155bd)](https://github.com/Aleixenandros/notekat/releases/latest)
[![Integración continua](https://github.com/Aleixenandros/notekat/actions/workflows/integracion.yml/badge.svg?branch=main)](https://github.com/Aleixenandros/notekat/actions/workflows/integracion.yml)
[![Flutter 3.50](https://img.shields.io/badge/Flutter-3.50-7155bd?logo=flutter&logoColor=white)](https://flutter.dev)

[**Descargar**](https://github.com/Aleixenandros/notekat/releases/latest) · [**Abrir en el navegador**](https://aleixenandros.github.io/notekat/app/) · [Guía del editor](documentacion/editor.md) · [Sincronización](documentacion/sincronizacion.md) · [Cambios](CAMBIOS.md) · [Privacidad](PRIVACIDAD.md)

<img src="documentacion/capturas/escritorio-lectura.png" alt="Lectura de una nota con el árbol de carpetas y el panel de detalles, en tema claro" width="900">

</div>

## De un vistazo

| | |
| --- | --- |
| 🌳 **Todo en un árbol**<br>Carpetas plegables con sus notas debajo. | 🔗 **Ideas conectadas**<br>Enlaces `[[entre notas]]`, enlaces entrantes y mapa. |
| ✍️ **Markdown a tu ritmo**<br>Editar, leer o ver ambas cosas a la vez. | 📎 **Adjuntos**<br>Imágenes, audio, vídeo y documentos dentro de la nota. |
| ✅ **Tareas**<br>Con subtareas anidadas y filtros. | 🔄 **Sincronización sin intermediarios**<br>Tu Google Drive, tu WebDAV o tu NAS, también automática. |
| 🎨 **Claro, oscuro y seis colores**<br>Zafiro, Esmeralda, Amatista, Bosque, Océano y Ámbar. | 📤 **Tus notas son tuyas**<br>Exporta a Markdown, HTML, PDF, Word u ODS. |

<div align="center">

<img src="documentacion/capturas/escritorio-dividir.png" alt="Edición Markdown y resultado en paralelo" width="290">
<img src="documentacion/capturas/escritorio-oscuro.png" alt="La misma nota en oscuro" width="290">
<img src="documentacion/capturas/escritorio-esmeralda.png" alt="La misma nota con el tema Esmeralda" width="290">

**Y en el bolsillo**

<img src="documentacion/capturas/movil-arbol.png" alt="Árbol de carpetas en el móvil" width="230">
<img src="documentacion/capturas/movil-lectura.png" alt="Lectura de una nota en el móvil" width="230">
<img src="documentacion/capturas/movil-editor-oscuro.png" alt="Editor en el móvil con tema oscuro" width="230">

</div>

> Los iconos del gato están descritos en [su documentación](documentacion/iconos.md).

## Ejecutar

Requiere **Flutter 3.50 / Dart 3.14** (como mínimo, Flutter 3.50.0). El CI utiliza Flutter 3.50.3 con Dart 3.14.3.

Para compilar en Linux, instala las bibliotecas de desarrollo GTK 3, libmpv y libsecret (`libmpv-dev` y `libsecret-1-dev` en Debian/Ubuntu, `mpv-devel` y `libsecret-devel` en Fedora). La reproducción utiliza libmpv del sistema.

```bash
flutter pub get
flutter run -d linux
# Alternativa: navegador
flutter run -d chrome
```

Para Android, conecta un dispositivo o inicia un emulador y ejecuta `flutter run`. Windows se compila en Windows; macOS e iOS requieren macOS y Xcode.

## Funcionalidades

- **Notas:** editor Markdown, lectura y vista dividida en pantallas amplias; guardado automático, búsqueda, carpetas lógicas, favoritas, etiquetas, pestañas y papelera reversible. Ordenación por modificación, creación o título, guardada entre sesiones; duplicación de notas individuales o selecciones con títulos únicos.
- **Edición:** búsqueda literal dentro de la nota, resaltado, navegación y reemplazo individual o completo. Deshacer/Rehacer con historial acotado de la nota abierta; títulos T1 a T6, subrayado, resaltado, listas, tareas, citas, sangría, tablas, enlaces y bloques de código desde la barra, el menú del botón derecho o el teclado. Intro continúa las listas. Al escribir `[[` o `#` se sugieren notas y etiquetas. Pegar una dirección web sobre un texto seleccionado lo convierte en enlace. La **vista viva** enseña el texto con su formato mientras se escribe: las marcas de Markdown solo asoman en la línea del cursor. [Cómo funciona](documentacion/editor.md#vista-viva).
- **Teclado:** **Ctrl/Cmd+P** abre una nota por su título o su contenido, en el pasaje que coincide. **Ctrl/Cmd+Mayús+P**, o «>» en esa misma ventana, busca comandos: crear, cambiar de modo, exportar, cambiar de espacio o de apariencia… Los atajos responden aunque el cursor no esté en un texto. [Cómo se usan](documentacion/editor.md#apertura-rápida-y-comandos).
- **Nota diaria:** el botón del calendario o **Ctrl/Cmd+D** abren la nota de hoy, titulada con la fecha y lista para escribir. La carpeta y la plantilla se eligen en **Opciones → Escritura**.
- **Plantillas propias:** cualquier nota puede servir de plantilla para otras. [Cómo se usan](documentacion/editor.md#plantillas-propias).
- **Recordatorios:** una tarea o un evento avisan a la hora elegida; desde el aviso se pospone o se marca la tarea como hecha. [Cómo funcionan](documentacion/editor.md#recordatorios).
- **Código:** en la lectura, un doble clic o doble toque sobre un texto marcado como código lo copia; los bloques tienen además un botón de copiar. Con su lenguaje indicado salen en colores, al leer, al escribir y al exportar.
- **Diagramas:** los bloques `mermaid` de flujo, secuencia, estados y tarta se dibujan en la nota, sin conexión. [Qué admiten](documentacion/editor.md#diagramas).
- **Historial:** hasta diez versiones anteriores de cada nota, con los cambios marcados por líneas y restauración reversible. [Cómo funciona](documentacion/editor.md#historial-de-versiones).
- **Tablas:** Tab e Intro recorren las celdas y añaden filas; el botón **Tabla** inserta, mueve, alinea, ordena y elimina filas y columnas. [Cómo se usan](documentacion/editor.md#tablas).
- **Resaltado en seis colores y avisos destacados** con recuadro e icono, plegables. [Cómo se escriben](documentacion/editor.md#avisos-destacados).
- **Pegar con formato:** lo copiado de una web o de un documento entra como Markdown; **Ctrl/Cmd+Mayús+V** pega solo el texto. [Qué se conserva](documentacion/editor.md#pegar-con-formato).
- **Adjuntos:** fotos de la cámara y la galería del teléfono, imágenes con vista previa, reproductor de audio/vídeo y documentos que se abren o descargan desde el botón de clip. Copias locales, sincronización y exportación en ZIP con los originales; hasta 100 MB por archivo. [Uso y límites](documentacion/editor.md#adjuntos).
- **Conexiones:** `[[Título]]`, `[[Título|alias]]`, enlaces a una sección (`[[Título#Sección]]`) y notas incrustadas (`![[Título]]`); enlaces entrantes con la frase de cada mención, menciones sin enlazar y mapa interactivo, completo o alrededor de una nota. Al renombrar una nota, en Notekat o cambiando su `title:` con otro editor, se actualizan sus enlaces internos. [Cómo funcionan](documentacion/editor.md#conexiones-y-mapa). **Copiar enlace interno**, en el menú de cada nota, deja su `[[Título]]` listo para pegarlo en otra.
- **Recibir de otras aplicaciones:** abrir un `.md` con Notekat, compartir con él en Android, widget con los próximos recordatorios y las últimas notas, accesos rápidos, y enlaces `notekat://`. [Qué admite cada plataforma](documentacion/editor.md#recibir-de-otras-aplicaciones).
- **Compartir:** el botón de compartir de cada nota abre la hoja del sistema con su texto o con un archivo Markdown, HTML, PDF, Word u ODS. En Linux copia el texto o lo lleva a un mensaje de correo. [Qué ofrece en cada plataforma](documentacion/editor.md#compartir-una-nota).
- **Tareas:** tareas y subtareas anidadas, edición, eliminación con confirmación, filtros y agrupación por fecha: atrasadas, hoy, mañana y más tarde. Completar una tarea completa sus subtareas; los padres reflejan el estado de sus hijas.
- **Idiomas:** español, inglés, francés, alemán y portugués. Selector en **Opciones → Idiomas** y editor XML con validación, importación y exportación. El contenido de las notas conserva su idioma original.
- **Apariencia:** claro (predeterminado), oscuro o sistema, y un botón en la barra lateral (en el teléfono, en **Módulos**) para pasar de una a otra; temas Zafiro (predeterminado), Esmeralda, Amatista, Bosque, Océano y Ámbar. El texto de las notas tiene su propio tamaño, del 80 % al 160 %, su ancho de línea y, al escribir, letra de ancho fijo o proporcional. [Cómo se ajusta](documentacion/editor.md#tamaño-y-ancho-del-texto).
- **Espacios:** proyectos independientes con sus propias notas, carpetas, etiquetas, tareas, papelera e icono y, si se quiere, su propia carpeta en disco. Las notas y las carpetas enteras se llevan de uno a otro desde su menú. [Cómo funcionan](documentacion/editor.md#espacios).
- **Sincronización:** plugin opcional que se activa en **Opciones → Plugins**, mediante WebDAV, Google Drive (en compilaciones con credenciales) o una carpeta de escritorio/NAS montada. Automática y configurable, o manual. Solo viaja lo que cambia: cada nota y cada adjunto van aparte. Comparación de versiones y copias de conflicto, sin descartar silenciosamente contenido, que se revisan y resuelven desde el aviso de la sincronización.
- **Lista de notas:** árbol de carpetas y subcarpetas plegables con sus notas debajo, unidas por líneas guía, que se arrastran con el ratón; carpetas y espacios pueden llevar color; las búsquedas, favoritas, etiquetas y la papelera se muestran como lista. Las notas con casillas enseñan cuántas están hechas. En **Opciones → Apariencia** se puede volver a carpetas y notas separadas.
- **Espacio de trabajo:** columna de notas ocultable y redimensionable arrastrando su borde derecho; doble clic en el separador restablece el ancho. La columna de detalles se oculta desde su botón de cierre o desde la cabecera. Se recuerdan el ancho y la visibilidad de ambas columnas. Carpetas y etiquetas son plegables. Opciones organiza apariencia, escritura, idiomas, bóveda, plugins, exportación, sincronización y acerca de en secciones independientes. Buscar, Todas las notas, Favoritas y Papelera son iconos en una línea. Se pueden soltar archivos Markdown en la columna para importarlos, u otros archivos para adjuntarlos en una nota nueva, o importar una carpeta entera con vista previa. [Importar una carpeta](documentacion/editor.md#importar-una-carpeta). En escritorio se recuerda el tamaño de la ventana.
- **Ventana de escritorio:** pestañas, nueva nota y controles de minimizar, maximizar/restaurar y cerrar comparten una sola cabecera. Las pestañas se cambian de sitio arrastrándolas, se cierran con el botón central del ratón, se recorren con Ctrl+Tab y siguen abiertas la próxima vez. Con el plugin **Pestañas avanzadas** se pueden fijar y reunir en grupos con nombre y color, plegables, y ponerse en vertical desde el módulo **Pestañas**. [Cómo se usan](documentacion/editor.md#pestañas). Arrastra el nombre de la aplicación o los espacios libres de la cabecera para moverla; haz doble clic allí para maximizar. Los bordes permiten cambiar su tamaño. El cierre espera al guardado y se cancela si falla.
- **Sin distracciones:** botón de enfoque en la cabecera o **Ctrl/Cmd+Mayús+F**. Centra la nota y oculta navegación, columnas, pestañas y herramientas. **Esc** o **Salir** recuperan la disposición anterior; se conservan la selección, el historial y el guardado automático.
- **Menús contextuales:** botón derecho, pulsación larga o botón de opciones en cada nota y carpeta. Las carpetas se pueden anidar, mover, exportar, renombrar o eliminar conservando sus notas.
- **Selección múltiple:** Ctrl/Cmd + clic, Mayús + clic para rangos o casillas. Permite mover, marcar favoritas, enviar a la papelera, restaurar y exportar las notas seleccionadas. «Seleccionar todas» respeta la búsqueda y la carpeta visibles. Con el foco en el listado, Ctrl/Cmd+A selecciona todas y Escape limpia la selección; Mayús+F10 abre el menú contextual.
- **Tareas avanzadas:** plugin opcional con proyectos, hitos, dependencias, tablero, Gantt y hoja de ruta. También enseña el tablero de [cualquier programa que cumpla el formato](documentacion/origen_de_tareas.md) y, si este lo ofrece, mueve, asigna, cambia y comenta sus tareas.
- **Pestañas avanzadas:** plugin opcional con grupos de pestañas con nombre y color, pestañas fijadas, fila vertical y el módulo **Pestañas**.
- **Plugins:** activación en **Opciones → Plugins**. Al habilitar Exportación de notas, el menú de cada nota o selección ofrece **Exportar a… → Markdown, HTML, PDF, Word u ODS**, con marca de agua de texto o imagen y otros ajustes en **Opciones → Exportación**. Varias notas en Markdown se reúnen en un ZIP.
- **Acerca de:** en **Opciones → Acerca de**, versión, repositorio, licencias y comprobación de actualizaciones en GitHub Releases.

## Editor y ejemplos

Consulta [los atajos y herramientas del editor](documentacion/editor.md). Las notas de bienvenida combinan ejemplos de Markdown con un toque de Chiquito Ipsum. Desde **Opciones → Almacenamiento → Añadir notas de ejemplo** puedes incorporarlas a una bóveda existente. Se crean copias con identificadores y títulos nuevos, conservando las notas que ya tenías y conectando los ejemplos entre sí.

## Persistencia

En Android, iOS y escritorio, cada nota es un `.md` con cabecera YAML dentro del directorio de soporte de la aplicación. La ruta se muestra en **Opciones → Almacenamiento → Ubicación de la bóveda**; en Linux y en Windows instalado se puede cambiar ahí. La bóveda se copia a la carpeta elegida y la anterior no se borra; si la carpeta ya contiene una bóveda, se abre o se sustituye, apartando sus archivos en una subcarpeta. Si la carpeta no está disponible al abrir (un disco sin conectar), Notekat avisa en lugar de crear otra bóveda. Si un archivo de nota o de adjunto está dañado, la bóveda se abre igualmente con el resto, avisa de cuántos archivos no se han podido leer y no toca los dañados. El portable guarda la suya junto al EXE, y en macOS el aislamiento de la aplicación no permite conservar el acceso a otra carpeta. Las notas se ordenan en disco como en la aplicación: `notes/<espacio>/<carpeta>/<título>.md`, con el árbol de carpetas aunque estén vacías. Renombrar o mover una nota mueve su archivo; la nota se reconoce por el identificador de su cabecera, no por el nombre. Las bóvedas anteriores se ordenan solas la primera vez que se guarda, sin reescribir el texto de las notas; después, una versión anterior de Notekat no las abre. **Opciones → Almacenamiento → Copia de seguridad** crea un ZIP con la bóveda entera, sin credenciales, y antes de restaurarla enseña qué notas son nuevas, cuáles se sustituirán, cuáles cambiarán de título y cuáles quedan igual. [Cómo funciona](documentacion/editor.md#copia-de-seguridad).

Los archivos se pueden editar con otra aplicación mientras Notekat está abierto: vigila sus carpetas, repasa el contenido al volver a la ventana y no escribe encima de un archivo que ha cambiado sin que lo haya leído. Si una nota cambia a la vez aquí y fuera se conservan las dos versiones, y lo que queda pendiente (copias por comparar, archivos borrados fuera, adjuntos cuyo archivo falta, archivos ilegibles) se reúne en **Cambios por revisar**, en la cabecera. [Qué se puede cambiar desde fuera](documentacion/editor.md#editar-las-notas-con-otra-aplicación).

En web se utiliza **IndexedDB**. Si la misma bóveda se abre en dos pestañas del navegador, solo una edita; la otra queda en solo lectura y puede **Tomar el control**: lee la bóveda vigente, conserva como copia lo que no había podido guardar y la primera deja de escribir. Así una pestaña no borra lo que guardó la otra. Cada nota se guarda por separado: escribir solo vuelve a grabar la nota que cambia, por grande que sea la bóveda. Aquí no hay archivos que editar con otra aplicación ni vigilancia de cambios externos. Un registro dañado (una nota con campos no válidos, un adjunto que no cuadra con su ficha) se aparta sin impedir que se abra el resto y no se sobrescribe. Los datos pertenecen al navegador y al origen de la aplicación; borrar los datos del sitio también elimina la bóveda. Usa exportación o sincronización para conservar otra copia. No hay cuentas ni servicio central de almacenamiento.

Las traducciones originales están en `recursos/idiomas/*.xml`. Las modificaciones hechas desde Opciones se guardan como preferencias locales y se pueden exportar como XML. No se modifica el catálogo instalado dentro del ejecutable. Al actualizar la aplicación se añaden las nuevas claves conservando las traducciones personales.

## Sincronización

Consulta [la configuración de sincronización](documentacion/sincronizacion.md). Se comparten notas, tareas, papelera, carpetas, espacios y adjuntos; preferencias, idiomas y credenciales permanecen en cada dispositivo.

## Exportación y plugins

Consulta [el contrato y los formatos de exportación](documentacion/plugins.md). Además de los integrados, se pueden importar, crear y exportar plugins con módulos, plantillas, fragmentos y proyectos tipo. Un módulo importado añade una entrada a la barra lateral que reúne las notas de una etiqueta o de una carpeta y crea las nuevas con su plantilla: Recetas, Lecturas, Clientes… Los plugins describen su versión y autor en `plugin.xml` y no ejecutan código.

## Comprobar el proyecto

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
python3 herramientas/verificar_proyecto.py
flutter test --coverage
```

Las pruebas cubren enlaces Markdown, guardado, fallos de escritura, papelera, tareas, catálogos XML, exportaciones, sincronización con un servidor HTTP real y la interfaz móvil/escritorio.

## Compilaciones y CI

Los workflows se inspiran en la separación entre validación y compilación de [Rustty](https://github.com/Aleixenandros/Rustty/tree/main/.github/workflows). Cada push a `main`, PR o ejecución manual valida primero el código y después compila seis plataformas:

| Plataforma | Artefacto |
| --- | --- |
| Linux x64 | Instaladores `.deb` y `.rpm`, y portable `.tar.gz` |
| Windows x64 | Instaladores `.msi` y `.exe`, y ejecutable `_portable.exe` |
| macOS | Imagen `.dmg`, instalador `.pkg` y aplicación `.zip`, sin notarización |
| Android | Google Play (`io.github.aleixenandros.notekat`); APK de pruebas en Releases, firmado con clave de desarrollo |
| iOS | ZIP de la aplicación sin firmar; no instalable directamente |
| Web | ZIP de los archivos estáticos y motor local |

Las etiquetas `v*` repiten las verificaciones y publican automáticamente una GitHub Release con artefactos y SHA-256 en cuanto todos los paquetes están subidos. La etiqueta debe coincidir con `pubspec.yaml` y `CAMBIOS.md`. No se publican versiones automáticamente ni se suben aplicaciones a tiendas. Consulta [cómo se instala](documentacion/instalacion.md).

Desde 0.2.1, el CI exige los doce paquetes y prueba los instaladores: DEB en Ubuntu, RPM en Fedora, MSI/EXE en Windows y DMG/PKG en macOS. Las pruebas de desinstalación conservan los datos de las notas. El `.exe` es un asistente que incluye el mismo MSI; ambos instalan la aplicación completa y el runtime de Visual C++.

Abre `notekat-0.11.0-windows-x64_portable.exe` directamente desde una carpeta con permiso de escritura. Es un único ejecutable con la aplicación y sus DLL incluidas; no necesita instalación ni permisos de administrador. Las notas, adjuntos y preferencias se guardan en `datos/boveda`, junto al EXE descargado. Cierra Notekat y copia el EXE junto con `datos/` para trasladarla; para actualizar, sustituye únicamente el EXE. La bóveda portable es independiente de la versión instalada. Los binarios se extraen temporalmente al abrir y se eliminan al cerrar.

## Organización

```text
lib/
  dominio/           # Notas, tareas, bóveda y enlaces Markdown
  aplicacion/        # Operaciones y estado observable
  datos/             # Repositorios nativo y web
  adjuntos/          # Recursos temporales y apertura por plataforma
  interfaz/          # Navegación, componentes y módulos
  idiomas/           # Lectura y validación de XML
  sincronizacion/    # Transporte, control de concurrencia y mezcla
  plugins/           # Contrato y exportador
  actualizaciones/   # Consulta de GitHub Releases
recursos/idiomas/     # Cinco catálogos XML
herramientas/        # Validación y empaquetado del CI
```

Nuestros archivos y conceptos están en castellano. Los nombres exigidos por Flutter, Dart, GitHub Actions y las plataformas conservan su forma estándar. La carpeta local `memoria/` está expresamente excluida de Git.

## Alcance y límites conocidos

Notekat no es compatible del todo con una bóveda de Obsidian. Las carpetas de Markdown ajenas no se abren tal cual: se [importan](documentacion/editor.md#importar-una-carpeta). No hay edición colaborativa ni enlaces a bloques.

- **Edición con otra aplicación:** solo donde las notas son archivos (escritorio y móvil). Notekat decide el nombre y la carpeta de cada archivo; desde fuera se cambian el texto y el `title:` de la cabecera. Los archivos borrados fuera que se avisan en **Cambios por revisar** dejan de avisarse al cerrar la aplicación, aunque sus notas siguen en la papelera.
- **Navegador:** la bóveda vive en IndexedDB, en una sola pestaña con permiso de escritura, y se pierde al borrar los datos del sitio.
- **Notas incrustadas:** se ven en la lectura. Al exportar quedan como enlace, salvo que se pida incluir su contenido en HTML, PDF o Word.
- **Imágenes:** Markdown admite imágenes locales y por URL en lectura; el PDF y el Word incrustan las adjuntas, pero no descargan las que están en una URL.
- **Actualizaciones:** se consultan y descargan manualmente.

## Privacidad

Notekat no recoge datos. Consulta la [política de privacidad](PRIVACIDAD.md).
