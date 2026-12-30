## Novedades de la 0.10.2

> **Si vienes de la 0.9.0 o anterior, actualiza Notekat en todos tus dispositivos antes de sincronizar.** La 0.9.1 cambió el formato de la copia sincronizada y el de la bóveda: después, la 0.9.0 avisa de que no puede abrirlas en lugar de modificarlas. Conviene hacer antes una **Copia de seguridad completa** (**Opciones → Almacenamiento**).

- **Las tareas de otros programas se abren enteras**: al pulsar una tarjeta de un origen de datos se ven sus comentarios, sus adjuntos y quién la creó, con un enlace para abrirla en su programa.
- **Se pueden comentar, asignar a otra persona y corregir** (prioridad, fecha límite, título, descripción, etiquetas y subtareas) sin salir de Notekat. Si otra persona la ha cambiado entretanto, avisa y no deshace lo suyo.
- Cada cosa aparece si el origen la ofrece. [El formato](https://github.com/Aleixenandros/notekat/blob/main/documentacion/origen_de_tareas.md) tiene campos nuevos, todos opcionales: los orígenes de antes siguen funcionando igual.

### De la 0.10.1

- **Diagramas en las notas**: un bloque `mermaid` de flujo, de secuencia, de estados o de tarta se ve dibujado al leer, sin conexión, y sale así en HTML, PDF y Word. [Qué admiten](https://github.com/Aleixenandros/notekat/blob/main/documentacion/editor.md#diagramas).
- **El código sale en colores también al escribir y en el PDF.**
- En Android, guardar una exportación encima de un archivo que ya existe lo sustituye entero. Antes podían quedar restos del anterior o perderse el archivo.
- Al importar un ZIP, un archivo que no se puede leer sale en **Archivos omitidos**, en lugar de dar una nota vacía.

### De la 0.10.0

- **El teléfono estrena diseño**: la nota ocupa casi toda la pantalla, con un botón **+** flotante para crear, una barra corta para buscar y moverse, las pestañas en tarjetas y un panel de formato en el sitio del teclado.
- **Notekat recibe de otras aplicaciones**: en Android, comparte con él texto, enlaces, fotos y archivos; en todas las plataformas instaladas, abre un `.md` con Notekat. También hay enlaces `notekat://` y, en Android, un widget para crear una nota o abrir la de hoy.
- **Fotos en las notas** desde la cámara o la galería del teléfono, sin dar permiso para ver las demás.
- **Resaltado en seis colores y avisos destacados**: consejos, advertencias o ejemplos en un recuadro que se puede plegar.
- **Fusionar notas, renombrar etiquetas**, ordenar la búsqueda por relevancia y una plantilla para las notas nuevas.
- En Linux, abrir Notekat otra vez enseña la ventana que ya hay; con `notekat --otra-ventana` se abre una segunda.

### De la 0.9.8

- **Tablas**: Tab e Intro recorren las celdas y añaden filas, y el botón **Tabla** inserta, mueve, alinea, ordena y elimina filas y columnas.
- **Pegar con formato**: lo copiado de una web, un documento o un correo entra como Markdown. **Ctrl/Cmd+Mayús+V** pega solo el texto.
- **Exportar a Word**: un `.docx` con estilos, listas, tablas, casillas y notas al pie de Word, para seguir escribiendo en él.

### De la 0.9.7

- **Conectar el tablero de otro programa es más sencillo**: basta con su dirección, la completa o solo la del sitio, sin elegir antes el programa.

### De la 0.9.6

- **Orígenes de datos en Tareas avanzadas**: el módulo Tareas enseña el tablero de otro programa y mueve sus tarjetas. Conecta con cualquiera que cumpla [el formato](https://github.com/Aleixenandros/notekat/blob/main/documentacion/origen_de_tareas.md), con los estados que tenga cada tablero. Cada origen pertenece a un espacio y sus tareas se consultan en directo, sin guardarse en tus notas.

### De la 0.9.5

- **Vista viva**: escribes y ves el texto con su formato, sin pasar a Leer ni dividir. Las marcas de Markdown solo asoman en la línea del cursor, las casillas se marcan con un toque y las imágenes se ven en su sitio. Se activa con el botón ✨ de la barra de formato.
- **Un botón para cambiar entre apariencia clara y oscura**, en la barra lateral (en el teléfono, en **Módulos**).

### De la 0.9.4

- **Guardar ya no pisa lo que acabas de cambiar con otra aplicación.** Si una nota cambia a la vez aquí y fuera conservas las dos versiones, y Notekat no se cierra si no ha podido guardar lo último.
- **Cambios por revisar**, en la cabecera: reúne lo pendiente (versiones por comparar, notas borradas fuera, adjuntos cuyo archivo falta) con lo que se puede hacer en cada caso.
- **Restaurar una copia enseña antes qué va a cambiar** y deja siempre en el historial el texto que sustituye.
- **Buscar y seguir leyendo**: un resultado se abre en la lectura, en la coincidencia, sin pasar a Editar.
- **Búsquedas guardadas** en el panel lateral de cada espacio, que se ponen al día solas.
- **Revisar los enlaces de un espacio** desde los detalles y **exportar a HTML o PDF con las notas incrustadas dentro**.
- **Vista dividida con una sola cabecera** y detalles de la nota con apartados plegables.
- En el teléfono, la navegación y la barra de formato se adaptan al texto ampliado y al teclado en pantalla.

### De la 0.9.3

- **Las notas que cambias con otra aplicación se ponen al día solas**, sin reiniciar Notekat, también la que tienes abierta.
- **Enlaces a una sección** (`[[Nota#Sección]]`), **notas incrustadas** (`![[Nota]]`) y **menciones sin enlazar** en los detalles.
- **Notas al pie** que llevan a su nota y vuelven, **un logo de marca de agua por espacio** y **bloques de código en colores**.

De la 0.9.2: adjuntar archivos soltándolos en la columna de notas, carpetas y espacios con color y líneas en el árbol.

De la 0.9.1: sincronización que solo envía lo que cambia, notas con nombre legible en disco, escritura más fluida y **Pestañas avanzadas** como plugin.

De la 0.9.0: grupos y fijado de pestañas, copia de seguridad completa, resolución de conflictos, importación de carpetas y PDF con imágenes.

Si vienes de la 0.4.x o anterior, esas versiones tampoco sincronizan las tareas ni conservan los proyectos y los hitos. Si vienes de la 0.2.8 o anterior, lee antes [los avisos de la 0.3.0](https://github.com/Aleixenandros/notekat/releases/tag/v0.3.0): no recoge las notas anteriores.

[Instalación](https://github.com/Aleixenandros/notekat/blob/main/documentacion/instalacion.md) · [Historial de cambios](https://github.com/Aleixenandros/notekat/blob/main/CAMBIOS.md)
