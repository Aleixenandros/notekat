# Notekat 0.2.8

- **Elige dónde se guardan las notas**, en Linux y en Windows instalado: la bóveda entera o cada espacio en su propia carpeta, en **Opciones → Almacenamiento**. Cambiar la bóveda no borra la copia anterior; las notas de un espacio se mueven a su carpeta. No abras una misma carpeta desde dos equipos a la vez.
- **Importar arrastrando**: suelta archivos Markdown en la columna de notas.
- **Iconos para los espacios**, números de línea opcionales y una columna más despejada, con Buscar, Todas las notas y Favoritas en una línea.
- **Opciones de exportación**: marca de agua (desactivada de fábrica), papel, orientación, título, datos y numeración.
- **La ventana recuerda su tamaño** en escritorio.

Si vuelves a una versión anterior después de cambiar una carpeta, esa versión seguirá usando la ubicación de siempre.

## Desde la 0.2.7

- **Nada se corta al redimensionar.** La papelera y la sincronización permanecen visibles en ventanas bajas y el mapa de ideas se encuadra solo, con un botón para verlo entero.
- **Lectura.** El código largo pasa a la línea siguiente. Las tablas reparten el ancho sin partir palabras y, si no caben, se desplazan en horizontal.

## Desde la 0.2.6

- **Sincronización automática.** Al abrir o volver a Notekat, después de cada cambio, cada cinco minutos y al cerrar. Todo se configura en **Opciones → Sincronización**. Empieza a funcionar tras sincronizar una vez a mano con el destino. [Detalles](https://github.com/Aleixenandros/notekat/blob/main/documentacion/sincronizacion.md#sincronización-automática).
- **Acceso recordado** en el almacén seguro del sistema: ya no hay que volver a conectar Google Drive ni escribir la contraseña de WebDAV en cada arranque. Se puede desactivar.
- **Google Drive para cualquier cuenta**, también en la [versión web](https://aleixenandros.github.io/notekat/app/).
- **Temas Zafiro y Esmeralda**, azul y verde sobre fondo blanco. Zafiro es el predeterminado; si habías elegido otro tema, lo conservas.

Los espacios de la 0.2.5 requieren **actualizar todos los dispositivos** antes de crear un segundo espacio: las versiones hasta la 0.2.4 no pueden abrirlos.

En Android, si vienes de la 0.2.2 o anterior, el APK se instala como una aplicación nueva porque cambió el identificador en la 0.2.3. Para trasladar las notas, sincronízalas por WebDAV o expórtalas desde la versión anterior e impórtalas en la nueva antes de desinstalarla. La política de privacidad está en [PRIVACIDAD.md](https://github.com/Aleixenandros/notekat/blob/main/PRIVACIDAD.md).

Incluye también los cambios desde la 0.2.2, resumidos a continuación.

El historial de cada nota guarda hasta diez versiones anteriores y permite compararlas y restaurarlas. La 0.2.5 añadió espacios independientes, la sincronización como plugin, casillas marcables en la lectura, eliminación definitiva en la papelera, emoticonos y el menú contextual de la columna.

Glosala pasa a llamarse Notekat; las notas, los adjuntos y las preferencias existentes se conservan.

La interfaz se ha revisado por completo: tipografía Inter en toda la aplicación, lectura más cómoda, temas de color que tiñen también paneles y fondos, apertura rápida de notas con el teclado y ayuda de atajos en tabla. La columna de notas es ahora un árbol en el que cada carpeta muestra sus notas; la disposición anterior sigue disponible en **Opciones → Apariencia → Lista de notas**.

Incluye los iconos del gato Notekat en las aplicaciones, los instaladores y el portable, con recursos adaptativos Android, apariencias iOS y variantes web. [Detalles de los iconos](https://github.com/Aleixenandros/notekat/blob/main/documentacion/iconos.md).

Esta versión añade los instaladores que faltaban en 0.2.0: DEB/RPM, MSI/EXE y DMG/PKG, conservando los paquetes portables. Incluye los adjuntos y las mejoras de edición y organización de 0.2.0.

## Novedades

- Instalación de escritorio con accesos de lanzamiento, dependencias incluidas o declaradas y comprobaciones de instalación en CI. Desinstalar la aplicación conserva la bóveda del usuario.
- Adjuntos de imágenes, audio, vídeo y documentos, con visor, reproductor, descarga del original y sincronización. Exportaciones ZIP con los archivos y enlaces relativos en Markdown y HTML.
- Modo sin distracciones mediante el botón de enfoque o Ctrl/Cmd+Mayús+F.
- Columnas ocultables, ancho ajustable y pestañas junto a los controles de ventana. Opciones organizadas por secciones.
- Ordenación persistente, duplicación, menús contextuales y selección múltiple de notas.
- Buscar y reemplazar, deshacer/rehacer y formato Markdown sobre varias líneas.
- Cinco idiomas actualizados y notas de ejemplo que se pueden añadir conservando las existentes.

Las bóvedas con adjuntos usan el formato 2: actualiza Notekat en todos los dispositivos antes de sincronizarlas. El límite es de 100 MB por archivo y 512 MB por bóveda. Los formatos reproducibles dependen de los códecs del dispositivo o del navegador. Quitar un adjunto de una nota conserva el original para Deshacer y las copias de conflicto.

Los paquetes se crean después del análisis y las pruebas del mismo commit. El archivo `SHA256SUMS.txt` permite comprobar su integridad.

## Firma e instalación

- **Linux x64:** usar `.deb` en Ubuntu 24.04 o posterior y Debian compatible, o `.rpm` en Fedora 44 o posterior. `sudo apt install ./notekat_0.2.8_amd64.deb` o `sudo dnf install ./notekat-0.2.8-1.x86_64.rpm` resuelven las dependencias GTK 3, libmpv y libsecret. La aplicación se instala en `/opt/notekat`, con el comando `notekat` y una entrada de menú. Se desinstala con `sudo apt remove notekat` o `sudo dnf remove notekat`. El portable `.tar.gz` requiere esas bibliotecas ya instaladas; hay que conservar juntos el ejecutable, `data/` y `lib/`.
- **Windows x64:** abrir el instalador `.exe` o `.msi`, que instala en Archivos de programa y añade un acceso al menú Inicio. Ambos incluyen la aplicación completa y las DLL de Visual C++; el EXE contiene el mismo MSI. Desinstalar desde Aplicaciones de Windows. Los instaladores no tienen firma de editor.
- **Windows portable:** abrir directamente `notekat-0.2.8-windows-x64_portable.exe` desde una carpeta con permiso de escritura. Un único EXE incluye la aplicación y sus DLL, sin instalación ni permisos de administrador. Guarda una bóveda independiente en `datos/boveda`, junto al EXE original. Cierra la aplicación y copia el EXE con `datos/` para trasladarla; al actualizar, sustituye únicamente el EXE. Los binarios se extraen a una carpeta temporal que se elimina al cerrar. El CI comprueba el arranque autónomo, la limpieza temporal y la conservación de datos al moverla.
- **macOS:** abrir el `.dmg` y arrastrar Notekat a Aplicaciones, o ejecutar el `.pkg` para instalar en `/Applications`. Se conserva también el ZIP de la aplicación. La aplicación y el instalador no están notarizados ni firmados con un certificado de distribución de Apple.
- **Android:** APK de pruebas firmado con una clave de desarrollo. Para distribución estable o Play Store hay que configurar una clave de publicación y conservarla entre versiones.
- **iOS:** aplicación compilada sin firma. Requiere certificado, perfil de aprovisionamiento y empaquetado IPA desde Xcode para instalar o distribuir.
- **Web:** servir los archivos con un servidor estático. Los datos son locales al navegador y al origen; conviene mantener la misma dirección entre versiones.

No se crean certificados, claves de firma ni cuentas de tiendas automáticamente. El comprobador de actualizaciones muestra las GitHub Releases publicadas y no instala ejecutables.

## Comprobación del empaquetado

El CI instala y desinstala DEB, RPM, MSI y EXE, comprueba el arranque en Ubuntu y Windows, monta el DMG e instala el PKG. Los archivos deben superar la comprobación de formatos y estar completos antes de crear la Release. `SHA256SUMS.txt` incluye los doce paquetes.

Las herramientas están en `herramientas/empaquetar.py`; Los instaladores Windows utilizan WiX 5.0.2, con identificadores estables para las actualizaciones; el lanzador portable se empaqueta con NSIS 3.13. El runtime se copia del directorio de redistribuibles de Visual Studio siguiendo la [distribución local de Microsoft](https://learn.microsoft.com/en-us/cpp/windows/deployment-in-visual-cpp). Linux calcula las dependencias de las bibliotecas de cada binario con `dpkg-shlibdeps` y RPM.
