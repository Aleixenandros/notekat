# Historial de cambios

## [0.11.0] — 2027-01-01

### Tareas y calendario
- **Recordatorios.** Una tarea o un evento pueden avisar a la hora que elijas. Desde el aviso se pospone o se marca la tarea como hecha; en Android, sin abrir Notekat. Se encienden, se apagan y se ajustan en **Opciones → Recordatorios**. [Cómo funcionan](documentacion/editor.md#recordatorios).
- **Hoy, Mañana y Más tarde.** Las tareas se pueden agrupar por fecha, también en la lista de **Tareas avanzadas**.

### Notas
- **Plantillas propias.** Cualquier nota sirve de plantilla: **Usar como plantilla**, en su menú, la añade a **Nueva nota con plantilla**. [Cómo se usan](documentacion/editor.md#plantillas-propias).
- **Casillas hechas en la lista de notas**: «2/4» junto al título de las que llevan casillas.

### En Android
- **El widget enseña los próximos recordatorios y las últimas notas**, además de los botones para crear. Si ya lo tenías puesto, hazlo más alto.

### Enlaces
- `notekat://nota` admite también el identificador de la nota, y hay enlaces a una tarea y a un evento.

## [0.10.2] — 2026-12-30

### Tareas de otros programas
- **Ficha completa al pulsar una tarjeta**, con sus comentarios, adjuntos, quién la creó y cuándo, y un enlace para abrirla en su programa.
- **Escribir comentarios** desde la ficha.
- **Asignar a otra persona**, desde la ficha o el menú de la tarjeta, y cambiar la prioridad, la fecha límite, el título, la descripción, las etiquetas y las subtareas.
- Si otra persona la ha cambiado entretanto, Notekat avisa y no deshace lo suyo.
- Todo esto aparece cuando el origen lo ofrece: el [formato](documentacion/origen_de_tareas.md) se ha ampliado con campos opcionales. Los orígenes de antes siguen funcionando igual.

## [0.10.1] — 2026-12-26

### Escribir y leer
- **Diagramas.** Un bloque `mermaid` de flujo, de secuencia, de estados o de tarta se ve dibujado en la lectura, sin conexión. Al pulsarlo se amplía. [Qué admiten](documentacion/editor.md#diagramas).
- **El código sale en colores también al escribir**, no solo al leer.

### Exportar
- Los diagramas van dibujados en HTML, PDF y Word.
- **El PDF lleva el código en colores**, como ya hacían HTML y Word.

### Archivos
- En Android, guardar una exportación encima de un archivo que ya existe lo sustituye entero. Antes podían quedar restos del anterior o perderse el archivo.
- Al importar, un archivo del ZIP que no se puede leer sale en **Archivos omitidos**. Antes daba una nota vacía.

## [0.10.0] — 2026-12-26

### En el teléfono
- **Diseño nuevo, con más sitio para la nota.** Una sola línea arriba, con la ruta y el título; abajo, un **botón +** flotante y una barra con la búsqueda, las pestañas, el mapa y los módulos. [Cómo es](documentacion/editor.md#en-el-teléfono).
- **El botón +** crea una nota, abre la de hoy o añade una tarea. Mantenerlo pulsado crea la nota directamente.
- **Pestañas en tarjetas**, con el principio de cada nota. Deslizar el dedo sobre la barra pasa de una a otra.
- **Panel de formato** en el sitio del teclado, con todos los formatos, los títulos y los colores.
- Los botones de la barra y los de formato se eligen en **Opciones → Apariencia → Botones del teléfono**.
- **Hacer una foto** y **Elegir fotos** al añadir adjuntos, sin dar permiso para ver las demás.

### Con otras aplicaciones
- **Compartir con Notekat** (Android): texto, enlaces, fotos y archivos van a una nota nueva, a la de hoy o a la que tengas abierta.
- **Abrir un `.md` con Notekat** en Android, iOS, Linux, macOS y Windows. [Cómo funciona](documentacion/editor.md#recibir-de-otras-aplicaciones).
- **Widget** de Android con **Nota nueva** y **Nota de hoy**. Los dos accesos están también al mantener pulsado el icono, en Android y en iOS, y en su menú en Linux.
- **Enlaces `notekat://`** para llamar a Notekat desde otros programas. Lo que trae texto se enseña y espera confirmación. [Qué admiten](documentacion/editor.md#enlaces-notekat).
- En Linux, abrir Notekat otra vez enseña la ventana que ya hay. Con `notekat --otra-ventana` se abre una segunda.

### Escribir y leer
- **Resaltado en seis colores.**
- **Avisos destacados**: consejos, advertencias, ejemplos… en un recuadro con su icono, que se puede plegar. [Cómo se escriben](documentacion/editor.md#avisos-destacados).
- **Plantilla para las notas nuevas**, en **Opciones → Escritura**.
- `#invert` detrás de la dirección de una imagen invierte sus colores con la apariencia oscura.

### Organizar y buscar
- **Fusionar varias notas en una.** Los enlaces la siguen y las demás van a la papelera.
- **Renombrar una etiqueta** en todas las notas, con las que lleva dentro. Al elegir una etiqueta se ven también las notas de esas.
- **Ordenar por relevancia** al buscar.
- La búsqueda encuentra «Straße» al escribir «strasse» y «Łódź» al escribir «lodz».

## [0.9.8] — 2026-12-22

### Editar
- **Tablas.** Con el cursor en una tabla, **Tab** e **Intro** recorren las celdas y añaden filas. El botón **Tabla** de la barra inserta, duplica, mueve y elimina filas y columnas, las alinea y ordena la tabla por una columna, con los números por su valor. [Cómo se usan](documentacion/editor.md#tablas).
- **Pegar con formato.** Lo copiado de una web, un documento o un correo se pega como Markdown, con sus títulos, listas, enlaces y tablas. **Pegar sin formato** (**Ctrl/Cmd+Mayús+V**) pega solo el texto. [Qué se conserva](documentacion/editor.md#pegar-con-formato).

### Exportar
- **Word.** **Exportar a…** ofrece también un documento `.docx`, con estilos, listas, tablas, casillas y notas al pie de Word, las imágenes dentro y la marca de agua. [Detalles](documentacion/plugins.md#formatos).

## [0.9.7] — 2026-12-22

### Tareas avanzadas
- **Añadir un origen de datos es más sencillo**: ya no hay que elegir el programa, solo escribir su dirección. Vale la del tablero (`https://ejemplo.es/api/tareas`) o la del sitio (`https://ejemplo.es`): con esta última, Notekat lo busca en `/api/tareas`.
- Si dejas el nombre en blanco, se usa el del tablero.
- **Cómo debe responder su API** está siempre a la vista al añadirlo.

## [0.9.6] — 2026-12-22

### Tareas avanzadas
- **Orígenes de datos.** El módulo Tareas puede enseñar el tablero de otro programa y mover sus tarjetas, si ofrece una API con [este formato](documentacion/origen_de_tareas.md). Se añaden desde **Nuevo → Añadir origen de datos** o en **Opciones → Tareas avanzadas**.
- Cada origen pertenece a un espacio y solo se ve en él. Sus tareas se consultan en directo y no entran en la bóveda, la sincronización ni las copias. La contraseña va al almacén seguro del sistema.
- **Los estados los decide el origen**: Notekat pinta las columnas que reciba, sean tres o siete, con sus nombres y en su orden.
- Al añadir uno, **Cómo debe responder su API** explica el formato con un ejemplo para copiar. Si la respuesta no lo cumple, el aviso dice qué campo revisar.
- Si otra persona mueve una tarea antes que tú, no se pisa su cambio.

## [0.9.5] — 2026-12-15

### Editar
- **Vista viva.** Al escribir, el texto se ve con su formato, como al leer: con `**hola**` se lee **hola**. Las marcas de Markdown solo asoman en la línea del cursor, o en las seleccionadas, para poder cambiarlas; el archivo guarda el mismo Markdown de siempre. Se activa con el botón ✨ de la barra de formato (en el teléfono, en **Más**) o en **Opciones → Apariencia → Vista viva**, y viene apagada.
- En la vista viva, los títulos se ven más grandes y sin `#`; la negrita, la cursiva, el tachado, el resaltado, el subrayado y el código, sin sus signos; los enlaces y `[[Nota|alias]]`, solo con su texto. Las listas llevan viñetas, las citas una barra al lado, las líneas divisorias son una raya y las imágenes de los adjuntos y de la web se ven en su sitio.
- **Las casillas de la vista viva se marcan con un toque**, sin mover el cursor y con **Deshacer**; las hechas se ven tachadas.
- Los bloques de código, la cabecera YAML y las tablas se quedan como texto. En **Dividir** la mitad **Markdown** sigue enseñándolo tal cual: al lado está la vista previa.

### Apariencia
- **Un botón para pasar de apariencia clara a oscura y al revés** sin entrar en Opciones: en la barra lateral, encima de **Ayuda y atajos**; en el teléfono, al final del menú **Módulos**.
- Con la apariencia **Sistema**, cambiarla (también desde la paleta de comandos) pasa siempre a la contraria de la que se ve. Antes, con el sistema en oscuro, la primera vez podía no cambiar nada.

## [0.9.4] — 2026-12-13

### Proteger lo que se escribe
- **Guardar ya no pisa lo que otra aplicación acaba de escribir.** Antes de sustituir un archivo, Notekat comprueba que sigue como lo leyó o lo guardó por última vez. Si cambió, se conservan las dos versiones: la de aquí en su nota y la de fuera como «Título (cambio externo)». Antes, una edición externa hecha justo antes de un guardado se perdía sin aviso. El mismo texto de fuera no deja dos copias, y lo mismo vale para dos Notekat abiertos sobre la misma carpeta.
- Una nota nueva, renombrada o movida no ocupa el sitio de un archivo ajeno que acaba de aparecer con ese nombre: se guarda con otro.
- **Cerrar espera a que lo escrito esté en el disco.** Si no se puede guardar, Notekat no se cierra: dice el motivo y ofrece **Reintentar** o **Seguir en Notekat**.
- El repaso al volver a la ventana compara el texto de cada archivo, así que ve también un cambio que conserva la fecha y el tamaño.
- Si falta la carpeta de las notas (una unidad desconectada), la única nota de un espacio ya no va a la papelera: el borrado solo se da por bueno si la carpeta sigue ahí pasados unos segundos.
- Un adjunto cuyo archivo falta conserva su ficha y vuelve cuando el archivo reaparece; antes dejaba de estar adjunto al guardar.
- Los títulos largos en alfabetos de varios bytes (chino, japonés, emojis) ya se guardan: el nombre del archivo se acorta sin partir caracteres y el título queda entero.
- Restaurar una copia mientras se repasa el disco ya no deja la aplicación bloqueada.
- En la web, un registro dañado se aparta sin impedir que se abra el resto de la bóveda ni sobrescribirse.

### Cambios por revisar
- **Acceso en la cabecera** con el número de asuntos pendientes, que sigue ahí cuando el aviso temporal desaparece. Reúne las notas que cambiaron aquí y fuera a la vez (**Comparar**), las que se borraron fuera (**Ver papelera**), los adjuntos cuyo archivo falta y los archivos que no se pudieron leer (**Reintentar**), y, aparte, los conflictos de la copia remota.
- Las copias «(cambio externo)» se comparan y se resuelven como los conflictos de la sincronización: quedarse con una, con las dos o con una mezcla.
- El aviso de cambios externos ya no esconde los borrados cuando llegan junto a una copia.
- El indicador de la cabecera dice **Guardado en este dispositivo**: una nota guardada aquí puede seguir pendiente de sincronizar.

### Copia de seguridad
- **Restaurar enseña antes qué va a cambiar**, en cuatro grupos: notas nuevas, las que se sustituirán, las que cambiarán de título y las que quedan igual, con la comparación de cada texto y **Guardar copia previa**. Cancelar no cambia nada.
- El texto que una restauración sustituye queda siempre en el historial, aunque el de la copia esté lleno o los relojes no coincidan.
- Si la copia trae una nota distinta con el mismo título que una de aquí, se separan con un número y los enlaces de cada bóveda siguen llegando a su nota. Restaurar el mismo ZIP otra vez no crea más copias.
- Restaurar y sincronizar ya no se cruzan: la sincronización automática espera a que termine la restauración.

### Enlaces
- Renombrar una nota cambiando su `title:` con otro editor actualiza los enlaces `[[Título]]`, `[[Título#Sección]]` y `![[Título]]` del espacio, igual que al renombrarla en Notekat.
- Con una nota «Plan» y otra «Plan#Hoy», renombrar «Plan» ya no cambia los enlaces que iban a «Plan#Hoy».
- Los títulos subrayados con `===` y `---` cuentan como secciones en el índice, en lo que se propone tras `[[Nota#` y en las notas incrustadas, igual que en la lectura. Una cabecera entre `---` al principio del texto se lee como código y no como título.
- Al sincronizar dos dispositivos que crearon por separado una nota con el mismo título, cada enlace sigue llegando a la nota a la que iba; si no se puede saber a cuál, se guarda una copia en conflicto en lugar de reescribirlo.
- **Revisar los enlaces del espacio**, desde los detalles de la nota: reúne los enlaces a notas que no existen, a secciones que no existen y los que se pueden leer de dos maneras, con la frase donde están y destinos parecidos. Antes de reparar uno se ve cómo quedará y se puede ir a su nota o cancelar; se conservan el alias, la sección y la incrustación, y se deshace con **Ctrl/Cmd+Z**.

### Leer y editar
- **Buscar y seguir leyendo.** Al abrir un resultado de la búsqueda mientras se lee, la nota sigue en Leer: va a la primera coincidencia y las señala todas, también en tablas y código y sin distinguir tildes ni mayúsculas. Una barra permite pasar a la anterior y a la siguiente (también con **F3** y **Mayús+F3**) y **Volver a resultados** con la consulta, los filtros y el desplazamiento como estaban. Antes pasaba a Editar.
- **Búsquedas guardadas por espacio.** Una búsqueda o un filtro de la columna de notas (texto, carpeta, etiqueta o favoritas, con su orden) se guarda con un nombre en el panel lateral y se abre también desde la paleta de comandos y la apertura rápida. Guarda los criterios, no una lista: incorpora las notas nuevas que los cumplen. Sobrevive al reinicio, sigue a su carpeta si se renombra o se mueve, y eliminarla no toca ninguna nota.
- **Vista dividida con una sola cabecera**: el título, la carpeta y la favorita aparecen una vez sobre dos mitades rotuladas **Markdown** y **Vista previa**, y se distingue la que tiene el foco. Deja más sitio al texto al abrir la nota y conserva el punto en que se estaba al cambiar entre Editar, Dividir y Leer.
- **Detalles de la nota**: el índice, los enlaces entrantes y las menciones se pliegan desde su título, que dice cuántos hay; **Ver más** enseña el resto, sin el tope de veinte notas y tres extractos, y cada espacio recuerda qué apartados tenía abiertos. Un enlace con un alias muy largo ya no rompe el panel.
- **Exportar con las notas incrustadas dentro.** Al exportar a HTML o PDF una nota que incrusta otras con `![[Nota]]`, un diálogo enseña qué notas y adjuntos entrarían y permite marcar **Incluir contenido**. Con la casilla, cada incrustada sale en su sitio dentro de un recuadro con su título, `![[Nota#Sección]]` lleva solo esa sección, los enlaces a una sección saltan dentro del archivo y cada nota conserva sus notas al pie. Sin marcarla todo sale como hasta ahora, con un enlace.

### Teléfono
- La navegación inferior crece con el texto ampliado en lugar de desbordarse, se recorre en orden con el teclado y dice el nombre de cada botón al lector de pantalla.
- Al escribir con el teclado en pantalla, la barra de formato baja hasta él y se apartan el pie y la navegación; sus menús caben sobre el teclado y la vista va al cursor tras dar formato o deshacer.
- **Buscar notas** y el mapa caben con el texto al 200 % y con el teclado abierto.

### Rendimiento
- Marcar una casilla en una nota con 2.000 casillas tarda unas tres veces menos.
- Los detalles de la nota no vuelven a leer todas las notas del espacio cada vez que se redibujan: solo la que cambia.

### Componentes
- Actualizados `flutter_markdown_plus` 1.1.0, `markdown` 7.4.0, `idb_shim` 2.11.5, `uuid` 4.7.0, `xml` 7.2.0 y `file_picker` 13.6.1, con sus dependencias. Las compilaciones pasan a Flutter 3.50.3.

## [0.9.3] — 2026-12-12

### Bóveda en disco
- **Lo que se cambia con otra aplicación se ve sin reiniciar.** Mientras Notekat está abierto vigila las carpetas de `notes/` (también las de los espacios con carpeta propia) y, al volver a la ventana, repasa todos los archivos. Una nota editada fuera se pone al día, también si está abierta, y la versión anterior queda en el historial. Antes, ni volver a abrir la nota traía los cambios.
- Si la nota cambió a la vez aquí y fuera, no se pierde ninguna: la de Notekat sigue en su sitio y la otra llega como «Título (cambio externo)», con un aviso.
- Un archivo borrado fuera manda su nota a la papelera, de donde se puede recuperar; si desaparecen todos a la vez (una unidad desconectada, por ejemplo), no se toca nada. Una nota copiada desde otra bóveda, con su cabecera, aparece en la lista.
- Lo que guarda el propio Notekat no cuenta como cambio externo. Renombrar o mover el archivo fuera no cambia el título ni la carpeta de la nota: eso se hace en Notekat. Si se borra la cabecera, todo el texto pasa a ser la nota y la cabecera se vuelve a escribir. En la web no aplica.

### Notas conectadas
- **Enlaces a una sección**: `[[Nota#Sección]]` abre la nota en ese encabezado y `[[#Sección]]` lleva a uno de la misma. La sección se reconoce sin mayúsculas, tildes ni marcas. Al escribir `[[Nota#`, el editor propone sus encabezados. Renombrar la nota conserva la sección en los enlaces, y estos cuentan como entrantes y en el mapa. Un título con «#», como «C#», se sigue enlazando igual.
- **Notas incrustadas**: `![[Nota]]` en su propia línea muestra la otra nota dentro de un recuadro, y `![[Nota#Sección]]` solo esa sección. Sigue sus cambios y su título la abre. No se repite sin fin si una nota se incluye a sí misma o dos se incluyen entre ellas. Al exportar queda como enlace.
- **Menciones sin enlazar** en el panel de detalles: las notas que escriben el título de la abierta sin enlazarlo, con **Enlazar** para convertir cada mención en enlace.

### Lectura y exportación
- **Notas al pie** (`[^1]`): pulsar la llamada en la lectura lleva a su nota y la flecha **↩** vuelve; antes salía «Este enlace no se puede abrir». La exportación HTML conserva el superíndice, la lista del final y los saltos (sin cruzarse entre notas del mismo archivo), y el PDF las pinta en superíndice y en una lista bajo una línea, en lugar de pegarlas al texto.
- **Un logo de marca de agua por espacio**: en **Opciones → Exportación**, con la marca de imagen y más de un espacio, cada espacio puede tener su imagen. Sus notas se exportan con ella; los espacios sin imagen propia usan la general.
- **Código en colores**: los bloques con lenguaje (` ```javascript `, ` ```python `…) distinguen palabras clave, cadenas, números, comentarios, funciones y tipos, en claro y en oscuro. Conoce JavaScript y TypeScript, Python, Dart, Java y Kotlin, C, C++, C#, Go, Rust, Swift, PHP, Ruby, Bash, PowerShell, SQL, JSON, YAML, CSS y HTML/XML. Un lenguaje que no conoce, o ninguno, se lee como antes. La exportación HTML conserva los colores.

## [0.9.2] — 2026-12-05

### Carpetas y espacios
- **Color de la carpeta**, en su menú, y **Color del espacio**, en el selector de espacios, eligen uno de los ocho colores de los grupos de pestañas o **Sin color**. El color tiñe el icono de la carpeta o del espacio; el de una carpeta la sigue al renombrarla o moverla, también a otro espacio, y no pasa a la que la contenía al eliminarla. Se sincronizan y entran en la copia de seguridad.
- **Líneas del árbol**: cada carpeta se une con sus notas y subcarpetas mediante una línea, con un codo en la última y el color de la carpeta si lo tiene. Se pueden quitar en **Opciones → Apariencia**.

### Notas y adjuntos
- Soltar en la columna de notas imágenes, PDF u otros archivos que no son Markdown los adjunta en una nota nueva, en la carpeta abierta y con el nombre del archivo si es uno solo.

### Sincronización
- Cada sincronización manual repasa la lista de objetos de la copia y vuelve a subir los que falten y este dispositivo tenga. Antes, el objeto perdido de una nota que todos tenían en la misma versión solo se notaba al conectar un dispositivo nuevo, que no podía sincronizar. En WebDAV desde la web no se hace, porque pediría más permisos CORS.
- Una versión anterior que no conoce los colores no los borra al escribir la copia: quitar un color se guarda como tal.

### Rendimiento
- Marcar una casilla en la lectura de una nota con cientos de casillas ya no se queda pensando (antes, hasta segundos o decenas de segundos), y los números de línea no frenan las notas de miles de líneas.

## [0.9.1] — 2026-12-05

### Pestañas
- Los grupos, las pestañas fijadas, la fila vertical y el módulo **Pestañas** pasan a ser el plugin **Pestañas avanzadas** (**Opciones → Plugins**). Sin él, la fila es la sencilla. Al desactivarlo no se pierde la organización: vuelve al activarlo. Quien ya usaba grupos, fijadas o la fila vertical lo encuentra activado.

### Carpetas
- Al abrir una nota desde una pestaña, la apertura rápida, un enlace o la búsqueda, o al restaurarla de la papelera, el árbol despliega su carpeta y la lleva a la vista.
- Los resultados de búsqueda, las favoritas, las etiquetas y la papelera indican en qué carpeta está cada nota (`Proyectos › Web · …`).
- **Mover a carpeta** despliega la carpeta de destino para que la nota no desaparezca dentro de una plegada.

### Editor
- En pantallas estrechas, la barra de formato ocupa una línea sin desplazarse: muestra las acciones más usadas que quepan y el resto en **Más**.

### Bóveda en disco
- **Las notas se guardan como se ven**: `notes/<espacio>/<carpeta>/<título>.md`, con el árbol de carpetas (también las vacías), en escritorio y móvil. Antes iban todas en `notes/` con un identificador por nombre.
- Las bóvedas existentes se ordenan solas al guardar por primera vez: cada archivo se mueve sin reescribirse y nunca se borra uno antes de escribir su sustituto. Renombrar o mover una nota, o renombrar un espacio, mueve sus archivos.
- Los títulos con caracteres que el sistema no admite se adaptan (`Diseño: "ñ"` → `Diseño_ _ñ_.md`) y, si dos nombres coinciden, el segundo lleva « (2)». La nota se sigue reconociendo por el identificador de su cabecera.
- Tras ordenarla, una versión anterior de Notekat avisa de que no puede abrir la bóveda en lugar de mostrarla vacía. Conviene hacer antes una **Copia de seguridad completa**.

### Rendimiento
- Escribir ya no reconstruye la pantalla: solo siguen cada pulsación la lectura de la vista dividida y el recuento de palabras; la lista de notas y los detalles se ponen al día al dejar de escribir. Con 1.000 notas, cada pulsación reconstruye 79 elementos en lugar de unos 3.900 y el fotograma baja de 25–40 ms a unos 5 ms (en modo depuración).
- Una nota que aparece en dos archivos con la misma fecha (un traslado interrumpido y una copia hecha a mano) se resuelve igual en cualquier sistema: se queda la que tiene una copia idéntica y la otra se avisa sin tocarla.
- Web: cada nota se guarda por separado. Con 1.000 notas, un guardado pasa de escribir unos 2 MB a unos 13 KB. Las bóvedas existentes se convierten al guardar por primera vez; después, una versión anterior de Notekat no puede abrirlas en ese navegador.
- Escritorio: si nada fuera del texto ha cambiado, `workspace.json` ya no se reescribe en cada guardado, y las notas sin cambios no se vuelven a componer.

### Sincronización
- **Solo viaja lo que cambia.** La copia compartida pasa a ser un índice y un archivo por nota y por adjunto, con nombre por su huella. Editar una nota de una bóveda grande envía esa nota y el índice; los adjuntos viajan una sola vez y sin base64. Vale para WebDAV, Google Drive y Carpeta / NAS. [Cómo se guarda la copia](documentacion/sincronizacion.md#cómo-se-guarda-la-copia).
- La primera sincronización convierte la copia existente. **Actualiza Notekat en todos los dispositivos**: desde entonces, la 0.9.0 y anteriores avisan de que la bóveda no es compatible y no la modifican.
- Con más de 20 MB de adjuntos ya no se espera 5 minutos como mínimo tras un cambio: cada adjunto viaja una sola vez.
- Desde web, un servidor WebDAV debe permitir también `DELETE` en CORS para retirar los objetos que ya no se usan; si no, se quedan sin afectar a nada.

### Datos
- Web: si dos pestañas escriben a la vez en la misma nota, lo que teclea la segunda mientras pierde el control ya no se queda solo en memoria. Se guarda como «(copia de otra pestaña)» igual que el resto.

### Idiomas
- **Restablecer el original** en **Opciones → Idioma** descarta, tras confirmar, la traducción personal del idioma elegido.
- Las notas nuevas sin título, el título del diálogo para importar notas y el nombre del formato al compartir como archivo salen ya en el idioma elegido. Compartir con adjuntos indica «(ZIP con adjuntos)».

## [0.9.0] — 2026-12-04

### Pestañas
- **Grupos de pestañas** con nombre y uno de ocho colores. La etiqueta del grupo va delante de sus pestañas; pulsarla lo pliega y su menú permite editarlo, moverlo, desagruparlo o cerrarlo entero. Arrastrar una pestaña la lleva al grupo en el que se suelta.
- **Pestañas fijadas**: compactas, siempre delante y a salvo de **Cerrar las demás**.
- Módulo **Pestañas** para organizarlas en una página y elegir la fila horizontal o una columna vertical.
- **Ctrl+Tab** / **Ctrl+Mayús+Tab** (y **Ctrl+AvPág** / **Ctrl+RePág**; en macOS también **Cmd+Alt+→/←**) recorren las pestañas.
- Cada pestaña recuerda su cursor, su desplazamiento y lo que se puede deshacer. Una pestaña reabierta vuelve a su grupo o a su fijación. Al cerrar una pestaña se pasa a la de la derecha.
- Las pestañas de notas que una sincronización elimina, manda a la papelera o lleva a otro espacio se cierran solas.

### Datos y recuperación
- **Copia de seguridad completa** en **Opciones → Almacenamiento**: un ZIP con toda la bóveda, sin credenciales, que se comprueba y se resume antes de restaurar. Restaurar fusiona sin borrar nada y deja lo sustituido en el historial.
- **Web: una sola pestaña edita cada bóveda.** Si se abre en otra pestaña del navegador, esa queda en solo lectura con **Tomar el control**. Antes, dos pestañas podían borrarse notas la una a la otra.
- Una bóveda con un archivo de nota o de adjunto dañado se abre igualmente con el resto y avisa de cuántos no se han podido leer, sin tocar los dañados.
- Al eliminar un espacio con carpeta propia se olvida esa carpeta, también al volver a abrir Notekat.
- Los idiomas personales de una bóveda ya no se quedan aplicados al abrir otra.
- Cambiar solo el icono de un espacio deja la sincronización pendiente, como cualquier otro cambio.

### Sincronización
- **Resolver conflictos**: desde el aviso de la sincronización o el pie de la columna, **Revisar conflictos** enseña cada pareja con sus diferencias para conservar una, las dos o combinarlas. Lo descartado queda en el historial. Si las dos versiones tienen el mismo texto, ya no se crea una copia.
- **WebDAV** exige HTTPS cuando hay contraseña; para un NAS en la red local se puede permitir HTTP por servidor. **Probar conexión** comprueba la carpeta sin escribir, y los fallos se explican uno a uno (credenciales, permisos, carpeta, servidor que no es WebDAV, ETag, CORS en la web) sin mostrar la dirección ni la contraseña.
- **Google Drive** lee bien carpetas con muchas versiones (paginación) y se puede cancelar la espera del permiso. Desconectar funciona sin red.
- **Google Calendar**: los eventos guardados con el calendario «principal» ya no se duplican al elegirlo por su nombre; un evento rechazado por Google ya no detiene la sincronización; los calendarios de solo lectura y las series periódicas no reciben cambios que no aceptarían.
- La carpeta de escritorio o NAS solo vuelve a leer la copia cuando cambia, y una sincronización sin cambios avisa menos veces a la interfaz.

### Notas, búsqueda y conexiones
- **Importar carpeta**: trae una colección de Markdown (de Obsidian, por ejemplo; en la web, en un ZIP) con vista previa de lo que entra, lo que se omite y por qué. Conserva subcarpetas, adjunta las imágenes, convierte los enlaces relativos en `[[ ]]` y, si se repite, solo trae lo que ha cambiado. Acepta archivos en Windows-1252, latin1 y UTF-16.
- Importar notas sueltas entra ahora en un solo paso, con una sola pestaña, respeta la carpeta filtrada y sanea los títulos con `[`, `]` o `|`.
- **Pegar una captura** con **Ctrl/Cmd+V** la guarda como adjunto en el cursor, y en escritorio se pueden **soltar archivos** sobre la nota para adjuntarlos.
- **Opciones → Almacenamiento → Adjuntos** muestra cuánto ocupan y **Liberar adjuntos sin usar** borra, tras una vista previa, los que no usa ninguna nota, versión ni la papelera.
- **Buscar sin tildes**: la apertura rápida y la búsqueda de la columna encuentran «Guía» escribiendo «guia». Abrir desde la búsqueda de la columna lleva a la primera coincidencia.
- Los **enlaces entrantes** muestran la frase de cada mención y la abren en ese punto.
- **Ver alrededor en el mapa**: la nota con las que enlaza y las que la enlazan; con el botón derecho o una pulsación larga se centra en otra.
- **Mover a otro espacio** permite elegir la carpeta de destino, y los enlaces entre las notas que viajan juntas siguen a sus títulos nuevos.
- **Abrir ubicación del archivo** en el menú de la nota y en la paleta (Linux, Windows y macOS).
- Una tarea vinculada a una nota que está en la papelera lo explica y ofrece **Restaurar**.
- Al crear una nota, el cursor queda en el cuerpo, listo para escribir.
- El índice de encabezados respeta el modo: en Leer desplaza la vista y en Editar sitúa el cursor. Buscar en la nota ya no quita la vista dividida.
- **Ctrl/Cmd+B** y los demás atajos de formato ya no cambian la nota en modo Leer, y en macOS usan Cmd.

### Exportación
- El menú **Exportar a…** dice qué saldrá: «HTML (ZIP con adjuntos)», «PDF»…
- El **PDF** incrusta imágenes PNG y JPEG y conserva negrita, cursiva, código, enlaces (también entre notas), listas anidadas, casillas, citas y tablas, con marcadores en los títulos. Los adjuntos que no se imprimen salen al lado, en un ZIP.
- El HTML enlaza entre sí las notas exportadas juntas y declara el idioma de la aplicación; la hoja ODS traduce sus cabeceras.

### Móvil y primera apertura
- En una bóveda nueva, **Crear mi primera nota** y **Ver ejemplos** aparecen antes del texto de bienvenida.
- La barra inferior dice **Nueva** y **Buscar notas**; **Buscar en esta nota** y **Detalles de la nota** pasan al menú de la nota.
- Los botones Editar, Dividir y Leer miden al menos 48 × 48 en Android e iOS.
- La cabecera del mapa ya no le quita sitio al mapa en ventanas estrechas.

## [0.8.3] — 2026-12-03

- **El código con HTML ya no se corta en la lectura.** Un texto entre comillas invertidas con una etiqueta al principio de una línea (`<tbody>`, `<tr>`, `<div>`…) se quedaba en su primera línea y el resto desaparecía. Notekat no interpreta HTML, y ahora lo trata siempre como texto: se ve entero, escrito tal cual, dentro o fuera del código, en la lectura y al exportar.
- Un comentario `<!-- … -->` en una línea propia sigue sin verse, y tampoco sale ya al exportar. Si no está cerrado se muestra, en vez de esconder el resto de la nota.
- `<br>` salta de línea donde Markdown no deja, como dentro de una tabla.
- El botón **Código** y **Ctrl/Cmd+E**, con varias líneas seleccionadas, crean un bloque de código en lugar de rodearlas con comillas simples, que al leer juntaban todas las líneas en una. Con el bloque seleccionado, lo quitan.
- Dentro de un código en línea que ocupa varias líneas, un color como `#33403f` ya no cuenta como etiqueta ni un `[[texto]]` como enlace.
- **Ctrl/Cmd+W** cierra la pestaña a la vista y **Ctrl/Cmd+Mayús+T** vuelve a abrir la última cerrada. Los dos están también en la paleta de comandos; en la web esos atajos son del navegador.

## [0.8.2] — 2026-12-03

- En la lectura, arrastrando se selecciona de un párrafo a otro (listas, tablas y bloques de código incluidos), y **Ctrl/Cmd+A** selecciona la nota entera. Antes la selección no salía del párrafo en que empezaba.
- Las pestañas abiertas se recuerdan: al volver a abrir Notekat están las mismas, en el mismo orden y en cada espacio las suyas. Se guardan en el dispositivo y no se sincronizan.
- Una pestaña se cierra también con el botón central del ratón. El botón derecho abre un menú con **Cerrar**, **Cerrar las demás** y **Cerrar las de la derecha**.
- En la vista dividida, el texto y su lectura se desplazan a la vez: al moverte por una mitad, la otra la acompaña.

## [0.8.1] — 2026-12-03

- Las versiones de App Store y de Google Play ya no muestran **Comprobar actualizaciones** en **Acerca de**: las actualizaciones las entrega la tienda. En el resto de plataformas no cambia nada.
- El paquete para Google Play se compila con `--dart-define=NOTEKAT_TIENDA=true`; sin él, la compilación se detiene.
- `herramientas/compilar_ios_tienda.sh` compila el IPA para App Store y se detiene si faltaría el acceso a Google.

## [0.8.0] — 2026-12-03

- **Compartir**: botón nuevo en la cabecera de la nota, con la misma opción en el menú de cada nota y en la paleta de comandos. En Android, iOS, macOS y Windows abre la hoja de compartir del sistema con el texto de la nota o con un archivo Markdown, HTML, PDF u ODS; los archivos los genera el plugin de exportación. En Linux, que no tiene hoja de compartir, copia el texto o lo abre en un mensaje de correo. En la web depende del navegador.
- El texto compartido lleva el título de la nota y el nombre de sus adjuntos. Un archivo compartido incluye los adjuntos en un ZIP, igual que al exportar.
- **Texto de las notas a tu medida**: en **Opciones → Apariencia** se eligen el tamaño de la letra, del 80 % al 160 %, el ancho de la línea (estrecho, normal, ancho o completo) y la letra con la que se escribe, de ancho fijo o proporcional. Vale para leer y para escribir; el resto de la aplicación no cambia. La paleta de comandos tiene **Texto más grande**, **Texto más pequeño** y **Tamaño de texto normal**.
- Pegar una dirección web sobre un texto seleccionado lo convierte en enlace: `[texto](dirección)`.
- Las pestañas se cambian de sitio arrastrándolas; con el dedo, tras mantenerlas pulsadas.
- El editor de traducciones rechaza la que añade un marcador `{…}` que el texto original no tiene: se habría visto tal cual en pantalla. Una traducción guardada así vuelve al texto original.
- El aviso «Escribe un título.» del calendario ya se traduce.
- En alemán, la vista dividida se llama ahora «Geteilt»: «Teilen» queda para compartir.

## [0.7.0] — 2026-12-02

- **Módulos importables**: un plugin importado puede añadir módulos a la barra lateral (en el móvil, al menú **Módulos**). Cada uno reúne las notas de una etiqueta o de una carpeta del espacio activo y crea las nuevas en su carpeta y con su plantilla: Recetas, Lecturas, Clientes… Siguen sin ejecutar código: el paquete solo describe el módulo.
- **Crear plugin** incluye el apartado **Módulo**: título, etiqueta, carpeta, icono y la nota que sirve de plantilla. Al importar un plugin con módulos, el aviso ofrece abrirlos; también están en la paleta de comandos.
- **Mover a otro espacio** también en el menú de las carpetas: la carpeta llega al otro proyecto con sus subcarpetas y sus notas. La paleta de comandos permite además llevar la nota abierta a otro espacio.
- **Copiar enlace interno** sustituye a «Copiar enlace»: el aviso enseña el `[[Título]]` copiado y explica que sirve para enlazar la nota desde otra. También está en la paleta de comandos.
- **Opciones → Plugins**: el apartado **Importados** se ve siempre, con **Importar plugin** destacado y lo que aporta un plugin importado. Los incluidos en Notekat ofrecen **Exportar ajustes**, que es lo que contiene su paquete. El comando **Plugins** abre esta página.

## [0.6.0] — 2026-12-02

- En la lectura, un doble clic o doble toque sobre un texto marcado como código lo copia. Los bloques de código tienen además un botón de copiar.
- Paleta de comandos: **Ctrl/Cmd+Mayús+P**, o «>» en la apertura rápida, busca por su nombre lo que la aplicación sabe hacer: crear, cambiar de modo, exportar, cambiar de espacio o de apariencia…
- **Nota de hoy**: el botón del calendario, **Ctrl/Cmd+D** o su comando abren la nota del día, titulada con la fecha y lista para escribir; si no existe, se crea. La carpeta y la plantilla se eligen en **Opciones → Escritura**.
- Al escribir `[[` o `#`, el editor sugiere notas y etiquetas. Se eligen con las flechas y se insertan con Intro o Tab; se desactiva en **Opciones → Escritura**.
- Una nota hallada por su contenido en la apertura rápida se abre en el pasaje que coincide.
- Los atajos de nueva nota, apertura rápida, búsqueda y formato responden aunque el cursor no esté en ningún texto.
- Las listas de notas y de etiquetas no se recalculan mientras nada cambia: las bóvedas grandes responden mejor.
- El extracto de cada nota en la lista muestra el nombre de los adjuntos en lugar de su identificador.

## [0.5.0] — 2026-12-02

- Plugin **Tareas avanzadas**, opcional: proyectos, hitos, fechas, dependencias, prioridades, responsables, horas, repeticiones y notas vinculadas, con seis vistas: resumen, lista, tablero, Gantt, hoja de ruta e hitos. Usa las mismas tareas; al desactivarlo vuelve la lista sencilla sin perder nada.
- Las tareas, los proyectos y los hitos se sincronizan con las notas. **Actualiza todos los dispositivos**: una versión anterior no los envía, y si abre la bóveda después de esta olvida los proyectos, los hitos y los datos avanzados de las tareas.
- Plugins con ficha XML (versión, autor, licencia…). **Opciones → Plugins** permite importarlos, exportarlos y crearlos con notas y proyectos. Los importados aportan plantillas, fragmentos y proyectos tipo; no ejecutan código.
- La marca de agua de la exportación puede ser una imagen.
- **Nueva carpeta** crea la carpeta dentro de aquella desde la que se usa. Las carpetas se pueden mover a la raíz desde su menú o soltándolas en el hueco de la lista.
- En apariencia oscura, los campos de los diálogos se distinguen del fondo.

## [0.4.0] — 2026-12-01

- Subcarpetas: **Nueva subcarpeta** y **Mover carpeta** en el menú de cada carpeta. En escritorio, las notas y las carpetas se arrastran. Al eliminar una carpeta, sus notas y subcarpetas pasan a la que la contenía. Una carpeta existente llamada «A/B» pasa a ser «B» dentro de «A».
- Títulos T1 a T6, subrayado, resaltado, sangría y quitar formato en la barra y en el menú del botón derecho.
- **Insertar**: tabla, bloque de código, línea divisoria, imagen o archivo, fecha y hora. Enlace web con su diálogo, y las notas se enlazan eligiéndolas de una lista.
- Intro continúa listas y citas. Atajos para títulos, formatos, mover y duplicar líneas, en **Ayuda y atajos**.
- Las carpetas soltadas sobre la columna se importan con sus subcarpetas; una carpeta se puede exportar entera.
- El aviso de la papelera se cierra solo, como los demás que tienen un botón.

## [0.3.3] — 2026-12-01

- El editor colorea el Markdown mientras escribes. **Opciones → Apariencia → Colores del editor** ofrece seis esquemas, uno de ellos sin color.

## [0.3.2] — 2026-12-01

- Plugin **Calendario**, opcional: vista mensual de eventos y de tareas con fecha de vencimiento, con sincronización con Google Calendar.
- Plugin **Casillas**, opcional: reúne las casillas `- [ ]` de las notas y salta a su línea.
- [Guía para crear plugins](documentacion/crear_plugin.md).

## [0.3.1] — 2026-12-01

- En el móvil, el botón Atrás vuelve a las notas desde Opciones, Tareas, el mapa o el modo sin distracciones, y solo sale desde las notas.
- El paquete de Google Play no se puede compilar sin los identificadores de Google Drive.

## [0.3.0] — 2026-12-01

- **Cambia la carpeta de las notas y el nombre del archivo sincronizado: la aplicación abre una bóveda nueva y no recoge las notas anteriores.** No se borran, pero en Android, iOS, macOS y la web solo se recuperan exportándolas **antes de actualizar**. En Linux y Windows, apunta la carpeta que muestra **Opciones → Almacenamiento** y ábrela desde ahí después; los espacios con carpeta propia deben volver antes a guardarse con los demás. Actualiza todos los dispositivos para que vuelvan a sincronizar; hay que volver a conectar el destino.

- Un solo Intro pasa a la línea siguiente en la lectura, y también al exportar a HTML y PDF.
- En Dividir, el editor y la lectura empiezan a la misma altura.
- La papelera es un icono más, junto a Buscar, Todas las notas y Favoritas.
- El menú del botón derecho sobre el texto ofrece negrita, cursiva, tachado, código, enlace, encabezado, listas, tarea y cita; en el móvil, la barra de selección. Tachado está también en la barra de formato.

## [0.2.8] — 2026-12-01

- Cada espacio puede guardar sus notas, adjuntos e historial en su propia carpeta, en Linux y en Windows instalado; de fábrica siguen todos en la bóveda. Si la carpeta no está disponible, ese espacio y la sincronización se bloquean hasta que vuelva, y lo demás se sigue guardando.
- Cada espacio puede llevar su icono, que se sincroniza.
- Arrastra y suelta archivos `.md`, `.markdown` o `.txt` en la columna de notas para importarlos.
- Buscar, Todas las notas y Favoritas son iconos en una misma línea; Buscar despliega el buscador y Escape lo cierra.
- Números de línea opcionales en el margen izquierdo del editor.
- La exportación tiene su menú en Opciones: marca de agua (desactivada de fábrica), título, datos de la nota, tamaño y orientación de página y numeración.
- En Opciones, Acerca de es la última sección; las de los plugins van con las demás.
- La ubicación de la bóveda se puede cambiar desde **Opciones → Almacenamiento** en Linux y en Windows instalado. También se puede abrir otra bóveda existente o volver a la ubicación predeterminada. Cambiarla no borra la copia anterior, y si la carpeta no está disponible no se crea una bóveda vacía.
- En escritorio se recuerda el tamaño de la ventana, y si estaba maximizada, al cerrar y volver a abrir.

## [0.2.7] — 2026-11-30

- Al redimensionar: la papelera y la sincronización permanecen visibles en ventanas bajas, el mapa se encuadra de nuevo y tiene un botón para verlo entero, y los avisos vacíos se desplazan en lugar de recortarse.
- En la lectura, el código largo pasa a la línea siguiente y las tablas reparten el ancho sin partir palabras; si no caben, se desplazan en horizontal.

## [0.2.6] — 2026-11-30

- Sincronización automática: al abrir Notekat o volver a él, después de cada cambio, cada cierto tiempo y al cerrar. Cada momento se configura en **Opciones → Sincronización**; empieza a funcionar tras la primera sincronización manual con el destino.
- El acceso a Google Drive en escritorio y la contraseña de WebDAV se pueden recordar en el almacén seguro del sistema. Viene activado y al desactivarlo se borran.
- Si no hay cambios no se descarga ni se envía la bóveda. Si otro dispositivo se adelanta, se reintenta. Si la copia remota desaparece, no se repone sin pedirlo.
- «Cambios pendientes» tiene en cuenta también carpetas, espacios, adjuntos y notas eliminadas.
- Google Drive deja de estar limitado a las cuentas de prueba y funciona también en la versión web, publicada en https://aleixenandros.github.io/notekat/app/.

- Dos temas de color con fondo blanco: Zafiro, azul, y Esmeralda, verde, también en oscuro. Zafiro es el predeterminado; quien había elegido otro tema lo conserva.
- Capturas de la portada renovadas.

## [0.2.5] — 2026-11-30

- Espacios: proyectos independientes, cada uno con sus notas, carpetas, etiquetas, tareas y papelera. Se cambian, crean, renombran y eliminan desde el selector situado sobre la búsqueda y en Tareas; una nota se mueve a otro espacio desde su menú. Se sincronizan entre dispositivos (las tareas siguen siendo locales).
- El botón derecho en la columna de notas permite crear notas, carpetas, tareas y espacios, o importar Markdown; el menú de una carpeta también crea carpetas y tareas.
- La sincronización es un plugin que se activa en **Opciones → Plugins** y viene desactivado; quien ya la usaba la conserva activa. El pie de la columna muestra el tipo, el estado y la última sincronización, con un botón para sincronizar. La contraseña de WebDAV se conserva en memoria hasta cerrar la aplicación.
- Las casillas `- [ ]` se marcan al pulsarlas en la vista de lectura, también en listas con líneas en blanco, donde antes aparecía una viñeta.
- La papelera permite eliminar notas definitivamente o vaciarla, con confirmación. La eliminación llega a los demás dispositivos, salvo si tienen cambios de la nota sin sincronizar.
- Selector de emoticonos en el texto, los títulos, las carpetas, los espacios y las tareas.
- Al editar, el título se desplaza con el texto. Barra superior más baja y botón de nueva nota solo con icono.
- Las notas de ejemplo se rellenan con texto de Chiquito Ipsum y no enlazan a ninguna web.

## [0.2.4] — 2026-11-28

- Historial de cada nota: hasta diez versiones anteriores, comparación por líneas con la actual y restauración reversible. Está en el menú de la nota, **Historial**.
- Sincronización con Google Drive en Linux, Windows, macOS, Android, iOS y web, en la carpeta privada de la aplicación. De momento, solo para las cuentas de prueba autorizadas; en web falta publicar la aplicación en un dominio.
- El tema claro es el predeterminado en las bóvedas nuevas; las existentes conservan el suyo.

## [0.2.3] — 2026-11-28

- Preparada para Google Play con el identificador `io.github.aleixenandros.notekat`, firma de publicación opcional y política de privacidad.
- Android solo solicita acceso a internet; se retiran los permisos de fotos, vídeo, audio y almacenamiento que no se usaban.
- Las Releases de GitHub se publican solas cuando tienen todos los paquetes.
- «Sistema» en Opciones → Apariencia ya no se parte en dos líneas en pantallas estrechas.

## [0.2.2] — 2026-11-28

- La columna de notas es un árbol: cada carpeta se pliega y muestra sus notas debajo. **Opciones → Apariencia → Lista de notas** permite volver a carpetas y notas separadas.
- Interfaz revisada: la tipografía Inter se aplica en toda la aplicación, con tamaños y jerarquía más legibles y una vista de lectura a medida fija; cada tema de color tiñe también paneles y fondos.
- Apertura rápida de notas navegable con el teclado, ayuda de atajos en forma de tabla, selector visual de temas, estados vacíos explicativos, y menús, diálogos y avisos con un mismo estilo. Las acciones de cada fila aparecen al pasar el ratón.
- Iconos propios de Notekat en las seis plataformas, instaladores, portable y Acerca de; variantes de apariencia, iconos adaptativos Android y recursos PWA.

## [0.2.1] — 2026-11-18

- Instaladores DEB y RPM para Linux, MSI y EXE para Windows, y DMG y PKG para macOS, además de los paquetes portables.
- Accesos de lanzamiento y dependencias declaradas en Linux; runtime de Visual C++ incluido en Windows.
- Windows portable en un único `_portable.exe`, sin instalación, con bóveda y preferencias en `datos/boveda` junto al ejecutable, independiente de la versión instalada.
- CI comprueba instalación y desinstalación, y exige todos los formatos antes de preparar una Release.

## [0.2.0] — 2026-11-17

- Adjuntos de imágenes, audio, vídeo, documentos y otros archivos desde el editor; visor, reproductor y descarga del original. Copias locales verificadas, sincronización conservando conflictos y exportaciones ZIP con archivos y enlaces portables.
- Modo sin distracciones con nota centrada, cabecera mínima, botón y atajo Ctrl/Cmd+Mayús+F; Esc restaura la disposición anterior conservando selección e historial de edición.
- Pestañas y nueva nota integradas en la cabecera de ventana, con desplazamiento a la pestaña activa.
- Bóveda redimensionable con arrastre, teclado o doble clic para restablecer; ancho y visibilidad de las columnas conservados entre sesiones. Botón de cierre dentro del panel de detalles.
- Columna de notas compacta y ocultable, carpetas y etiquetas plegables, sin accesos duplicados a ajustes.
- Opciones dividida en apariencia, idiomas, bóveda local, plugins y acerca de, con sincronización al final.
- Controles de ventana integrados en la cabecera de escritorio, arrastre, doble clic para maximizar y cierre que espera al guardado.
- Ordenación persistente del listado por modificación, creación o título; duplicación individual y por lotes.
- Buscar y reemplazar en la nota con resaltado, mayúsculas opcionales y navegación entre coincidencias.
- Deshacer/Rehacer acotado a la nota abierta; listas, tareas, citas y encabezados sobre selecciones de varias líneas.
- Notas de ejemplo con humor de Chiquito Ipsum y carga desde Opciones sin sobrescribir contenido existente.
- Menús contextuales de notas y carpetas mediante botón derecho, pulsación larga o botón de opciones.
- Selección múltiple con Ctrl/Cmd, Mayús y casillas; acciones por lote y exportación de la selección.
- Atajos de menú contextual y selección total limitados al listado, respetando los atajos del editor.
- Plugins dentro de Opciones; el exportador habilita el submenú «Exportar a…» en notas y selecciones.
- Renombrado y eliminación de carpetas conservando sus notas, incluida la papelera, y propagación de los cambios al sincronizar.
- Nuevos textos en los cinco idiomas y conservación de traducciones personales al actualizar los catálogos.

## [0.1.0] — 2026-11-15

- Base Flutter para Android, iOS, Linux, Windows, macOS y web.
- Editor Markdown con búsqueda, carpetas, etiquetas, favoritas, papelera y conexiones entre notas.
- Módulo de tareas y subtareas.
- Cinco idiomas XML editables y temas configurables.
- Sincronización manual WebDAV y carpeta/NAS con control de concurrencia.
- Plugin de exportación Markdown, ZIP, HTML, PDF y ODS.
- Opciones, acerca de y comprobación de actualizaciones.
- Pruebas y CI multiplataforma con artefactos y borradores de versión.
