# Plugins y exportación

`PluginNotekat` define el contrato común y `RegistroPlugins` (`lib/plugins/registro_plugins.dart`) reúne los plugins integrados: `PluginSincronizacion` ([detalles](sincronizacion.md)), `PluginExportacion`, `PluginCasillas`, `PluginCalendario`, `PluginPlanificacion` y `PluginPestanas`. Se activan o desactivan desde **Opciones → Plugins**, y su estado se guarda en las preferencias de la bóveda. Los integrados se compilan con la aplicación; no hay descarga ni ejecución dinámica de código externo. Los [plugins importados](#importar-exportar-y-crear-plugins) aportan textos y [módulos descritos en su ficha](#módulos-importados), sin código.

## Tareas avanzadas

1. Activa **Tareas avanzadas** en **Opciones → Plugins**.
2. Abre **Tareas**. Verás las mismas tareas que antes, con estas vistas:
   - **Resumen:** lo abierto y lo atrasado, avance de los proyectos, próximos hitos y carga por responsable.
   - **Lista:** árbol de tareas, o agrupadas por fecha (atrasadas, hoy, mañana y más tarde), proyecto, estado, prioridad, hito o responsable.
   - **Tablero:** una columna por estado. Arrastra las tarjetas; en pantallas táctiles, mantenlas pulsadas antes. Muestra las tareas sin subtareas.
   - **Gantt:** arrastra una barra para moverla y sus extremos para cambiar la duración. Con el teclado, flechas y Mayús + flechas sobre la barra. Pulsa en un día de una tarea sin fechas para programarla.
   - **Hoja de ruta:** proyectos, fases (tareas de primer nivel con subtareas) e hitos.
   - **Hitos:** fechas clave con sus tareas y su situación.

Al mover una tarea, las que dependen de ella se retrasan lo necesario, sin adelantarse nunca; se puede deshacer y desactivar en **Opciones → Tareas avanzadas**. La ruta crítica señala las tareas que, si se retrasan, alargan el proyecto. La línea base guarda las fechas actuales para compararlas después.

El menú **Más acciones** exporta a CSV o crea una nota con el plan. Los días cuentan como naturales: los fines de semana se sombrean, pero no se excluyen del cálculo.

Las tareas, los proyectos y los hitos [se comparten al sincronizar](sincronizacion.md#tareas-proyectos-e-hitos).

### Orígenes de datos

Tareas avanzadas puede enseñar el tablero de otro programa y trabajar con sus tareas, si ofrece una API con [el formato de Notekat](origen_de_tareas.md). Los estados los decide ese programa; Notekat pinta los que reciba.

1. En **Tareas**, pulsa **Nuevo → Añadir origen de datos** (o **Opciones → Tareas avanzadas → Añadir origen de datos**).
2. Escribe la **dirección** de su tablero, tu usuario y tu contraseña en ese programa, y elige el **espacio** al que pertenece. Notekat comprueba la conexión antes de guardarlo.
3. En ese espacio aparece una fila para pasar de **Mis tareas** al tablero del origen. Arrastra una tarjeta, usa su menú o cambia el estado desde su ficha.

Al pulsar una tarjeta se abre su ficha. Si el origen lo ofrece, desde ella puedes:

- Leer los comentarios y escribir otros. Un comentario a medias se conserva al cerrar la ficha, hasta que cierres Notekat.
- Asignarla a otra persona (también con **Asignar a…**, en el menú de la tarjeta) y cambiar su prioridad y su fecha límite.
- Marcar, añadir y quitar subtareas.
- Corregir el título, la descripción y las etiquetas, con el lápiz.
- Ver los adjuntos y abrir la tarea en su programa.

Cada origen decide qué ofrece y qué puede cambiar tu cuenta; lo que no ofrezca no aparece. Si solo permite mover tarjetas, la ficha lo dice.

- Cada origen es de un solo espacio y no se ve en los demás. Si eliminas el espacio, el origen queda en Opciones como «Sin espacio» para asociarlo a otro o quitarlo.
- Las tareas del origen se consultan en directo: no se guardan en la bóveda, ni se sincronizan, ni van en las copias de seguridad. Sin conexión no se pueden abrir.
- Si otra persona ha movido la tarea antes que tú, se queda donde ella la puso y Notekat te avisa. Con los demás datos pasa igual si el origen lleva la cuenta de las versiones; si no, queda lo último que se guarde.
- La contraseña va al almacén seguro del sistema, si dejas activado **Recordar el acceso en este dispositivo**. En la versión web se pide cada vez.
- La dirección tiene que ser `https://`.

Un programa que no pueda ofrecer ese formato necesita en el código una clase que cumpla `TransporteTareas` (`lib/sincronizacion/transporte_tareas.dart`) y que `GestorOrigenesTareas._transporteDe` sepa cuándo usarla.

## Pestañas avanzadas

La fila de pestañas sencilla es del núcleo: abrir, cerrar, reordenar, reabrir, recorrerlas con el teclado y recordarlas por espacio. Todo lo que va más allá está en el plugin **Pestañas avanzadas** (`PluginPestanas`), y las mejoras futuras de las pestañas crecen en él:

- **Grupos** con nombre y color, que se pliegan, se mueven y se cierran enteros.
- **Pestañas fijadas**, compactas y delante de todas.
- **Fila vertical**, en una columna lateral, además de la horizontal.
- El módulo **Pestañas**, en la barra lateral, para organizarlo todo en una página.

Se activa en **Opciones → Plugins** y viene desactivado. Quien organizó grupos, fijadas o la fila vertical con la versión 0.9.0, cuando aún no era un plugin, lo encuentra activado. Al desactivarlo la fila vuelve a ser sencilla, pero los grupos, las fijadas y la disposición se siguen guardando en la sesión de cada espacio, y reaparecen al activarlo. Mientras está desactivado, reordenar una pestaña no la saca de su grupo. El uso de las pestañas se explica en el [editor](editor.md#pestañas).

## Importar, exportar y crear plugins

En **Opciones → Plugins**:

- **Importar plugin**, en el apartado **Importados**, añade un plugin nuevo desde un ZIP con `plugin.xml`. Antes de guardarlo muestra su ficha y, si ya estaba, de qué versión a cuál se pasa. El comando **Plugins** de la paleta lleva a esta página.
- **Crear plugin** reúne notas (como plantillas o como fragmentos) y proyectos en un ZIP para compartir. En su apartado **Módulo** se describe además un módulo: título, etiqueta, carpeta, icono y la nota que hace de plantilla.
- **Exportar** guarda un plugin importado, tal como llegó.
- **Exportar ajustes**, en los plugins incluidos en Notekat que tienen ajustes, guarda su ficha y esos ajustes, nunca cuentas, direcciones, credenciales ni imágenes. El plugin en sí no viaja en el paquete: ya está en la aplicación. Al importarlo en otro dispositivo se aplican los ajustes.

Los plugins importados **no ejecutan código**: solo aportan textos y la descripción de sus módulos. Sus plantillas aparecen en **Nueva nota con plantilla** (menú de la columna y de las carpetas), los fragmentos en **Insertar** del editor y los proyectos tipo en **Nuevo** de Tareas avanzadas. El formato está en la [guía de plugins](crear_plugin.md#paquetes-importables).

### Módulos importados

Un plugin importado puede añadir módulos propios: Recetas, Lecturas, Clientes, Diario de sueños…

- Cada módulo aparece en la barra lateral, bajo los de Notekat, con su icono; en el móvil está en el menú **Módulos**. También se abre desde la paleta de comandos, por su nombre. Si son tantos que no caben, la barra se desplaza.
- Reúne las notas del espacio activo que llevan su etiqueta (o una que cuelga de ella, como `#receta/postres`) o que están en su carpeta o en una de sus subcarpetas. No distingue mayúsculas. Las notas siguen siendo notas normales: el módulo es otra forma de llegar a ellas.
- **Nueva nota** pide el título y abre la nota en el editor, ya en la carpeta del módulo y con su plantilla. Si el módulo solo reúne una etiqueta y la plantilla no la lleva, se añade para que la nota aparezca en él.
- Cada tarjeta abre su nota; con el botón derecho, la pulsación larga o su botón de opciones se llega a las mismas acciones que en la lista de notas. Con más de cinco notas aparece un buscador.
- Al desactivar o desinstalar el plugin, el módulo se retira. Las notas y la carpeta se conservan.

Los plugins importados se guardan en las preferencias del dispositivo y no se sincronizan: hay que importarlos en cada uno. Las notas de sus módulos sí viajan con las demás, de modo que el módulo las encuentra en cuanto el plugin está importado allí.

## Calendario y Google Calendar

1. Activa **Calendario y Google Calendar** en **Opciones → Plugins**.
2. Abre **Calendario** en la barra lateral (o en el menú **Módulos** en móvil) para consultar la vista mensual de eventos y tareas con fecha de vencimiento.
3. Pulsa **Sincronizar Google Calendar** o configura el calendario remoto en **Opciones → Calendario**.

La sincronización bidireccional usa la API de Google Calendar v3 (`calendar.events` y `calendar.calendarlist.readonly`) con `syncToken` incremental, `If-Match` por ETag y conservación de ambas versiones en caso de conflicto. Para compilar con acceso a Google Calendar, activa también la **Google Calendar API** y esos dos alcances en el mismo proyecto de Google Cloud descrito en [sincronizacion.md](sincronizacion.md#credenciales-para-compilar).

Si el calendario elegido es de solo lectura, sus eventos se reciben pero los cambios hechos en Notekat no se envían; el desplegable lo marca como «(Solo lectura)». Tampoco se envían los cambios a eventos periódicos, para no alterar la serie entera: Notekat muestra cada serie en su primera fecha. Un evento que Google rechaza (sin permiso o eliminado) se omite y se reintenta en la siguiente sincronización. Mientras se espera el permiso de Google, **Cancelar** corta la espera. Al desconectar, Notekat olvida primero el acceso; si no puede retirarlo en Google, lo avisa para hacerlo en myaccount.google.com/permissions.

Las tareas del módulo **Tareas** admiten una fecha de vencimiento desde su menú de opciones; las que tienen fecha aparecen automáticamente en el día correspondiente del calendario. Las tareas y los eventos pueden llevar además un [recordatorio](editor.md#recordatorios).

## Casillas Markdown

1. Activa **Casillas Markdown** en **Opciones → Plugins**.
2. Abre **Casillas** en la barra lateral (o en el menú **Módulos** en móvil).
3. Filtra entre pendientes, todas o completadas, marca casillas directamente para actualizar la nota o pulsa en una fila para saltar a su línea exacta en el editor.

Omite las casillas escritas dentro de bloques de código (` ``` ` o `~~~`) y las notas en la papelera. En **Opciones → Casillas** puedes elegir si agruparlas por nota y si mostrar las completadas al abrir.

## Usar el exportador

1. Activa **Exportación de notas** en **Opciones → Plugins**.
2. Vuelve a Notas y pulsa el botón derecho sobre una nota. En móvil puedes mantenerla pulsada o usar su botón de opciones.
3. Abre **Exportar a…** y elige Markdown, HTML, PDF, Word u ODS.

El menú actúa sobre la nota pulsada, aunque otra esté abierta en el editor. El botón de opciones del editor ofrece las mismas acciones para la nota abierta. Al desactivar el plugin desaparece la exportación de ambos menús.

Para exportar varias notas, selecciónalas con **Ctrl/Cmd + clic**, con **Mayús + clic** para un rango, o activa **Seleccionar notas** y usa las casillas. Abre el menú de una nota marcada o **Acciones de la selección**. La selección también permite mover a carpeta, añadir o quitar favoritas, enviar a la papelera y restaurar. Enviar varias notas a la papelera permite deshacer todo el lote. «Seleccionar todas» incluye solo las notas visibles; cambiar de búsqueda o filtro limpia la selección. Con el foco en el listado, Ctrl/Cmd+A selecciona las notas visibles y Escape limpia la selección. Mayús+F10 o la tecla de menú contextual abren las acciones del elemento enfocado. Estos atajos no sustituyen la selección de texto dentro del editor. Un clic normal tras usar Ctrl/Cmd abre la nota y termina la selección; el modo de casillas activado expresamente se mantiene hasta cancelarlo.

El formato se elige en cada exportación. En **Opciones → Exportación** se configuran la marca de agua (un texto o una imagen, desactivada de fábrica, en PDF, HTML y Word), el título y los datos de la nota, el papel (A4, A5 o Carta), la orientación y el número de página. Con más de un espacio y la marca de imagen, **Imagen de cada espacio** permite dar a cada uno su propio logo: las notas de ese espacio se exportan con él y las de los demás, con la imagen general. Las imágenes se guardan en este equipo y no viajan al exportar los ajustes del plugin. Markdown y ODS no se modifican. PDF, HTML, Word y ODS reúnen las notas seleccionadas en un documento; Markdown utiliza un ZIP cuando hay varias.

## Formatos

- **Markdown:** contenido original en UTF-8. Una selección múltiple genera un ZIP con identificadores en los nombres para evitar colisiones.
- **HTML:** documento independiente con estilos, títulos, listas, tablas, código en colores, [diagramas](editor.md#diagramas) y enlaces seguros. Se escapan los fragmentos HTML del contenido y se aplica una política de contenido sin scripts. Puede llevar dentro el contenido de las [notas incrustadas](#notas-incrustadas-incluir-contenido).
- **PDF:** documento paginado, fuentes incluidas, con marcadores en los títulos, negrita, cursiva, código, resaltado, tachado, enlaces que se pueden pulsar (los `[[ ]]` llevan a la nota dentro del mismo PDF), listas anidadas, casillas, citas, tablas, bloques de código en colores, [diagramas](editor.md#diagramas) e imágenes PNG y JPEG incrustadas. Inter no tiene variantes de negrita ni cursiva para el PDF, así que se dibujan a partir de la normal; el texto se puede buscar y copiar. Los adjuntos que no se imprimen aparecen por su nombre y salen con el PDF en un ZIP. Puede llevar dentro el contenido de las [notas incrustadas](#notas-incrustadas-incluir-contenido).
- **Word:** documento `.docx` con los estilos de Word (Título, Título 1 a 6, Cita…), así que se puede cambiar su aspecto de una vez y sacar un índice. Las listas, las tablas con cabecera repetida, las casillas que se marcan con un clic y las notas al pie son las de Word; el código sale en colores, los [diagramas](editor.md#diagramas) como imagen y los `[[ ]]` llevan a la nota dentro del documento. Cada nota empieza página. Las imágenes PNG, JPEG y GIF van dentro; los demás adjuntos se enlazan y salen con el documento en un ZIP. La marca de agua va en la cabecera. Puede llevar dentro el contenido de las [notas incrustadas](#notas-incrustadas-incluir-contenido).
- **ODS:** libro OpenDocument con una hoja `Notas`. Cada nota ocupa una fila con título, carpeta, contenido Markdown, etiquetas y fecha de modificación. Las celdas son texto, no fórmulas.

El selector nativo permite elegir el destino. En web inicia la descarga. Los archivos exportados son copias: exportar no mueve ni elimina las notas.

Si las notas contienen adjuntos, los formatos se entregan en un ZIP con el documento y los archivos originales referenciados; el PDF y el Word salen solos si llevan dentro todas las imágenes. Markdown, HTML y Word usan rutas relativas; el HTML muestra las imágenes locales. Extrae el ZIP completo para conservar esos enlaces. Consulta [los detalles y límites de los adjuntos](editor.md#adjuntos).

### Notas incrustadas: «Incluir contenido»

Una [nota incrustada](editor.md#notas-incrustadas) (`![[Nota]]` o `![[Nota#Sección]]`) se exporta como un enlace: en el archivo solo entra lo que has elegido. Si al exportar a **HTML**, **PDF** o **Word** alguna de las notas incrusta otras, antes de guardar aparece un cuadro con la casilla **Incluir contenido**, sin marcar, y lo que entraría en el archivo si la marcas:

- **Notas que se incluirían**, y de cuáles solo una sección.
- **Adjuntos que arrastran**: los de esas notas que no viajaban ya con las elegidas. Si con ellos el archivo pasa a ser un ZIP, lo dice.
- **Avisos**: las incrustaciones que no se pueden incluir porque no existe la nota o la sección, y las que quedan como enlace de retorno.

**Exportar** sin marcar la casilla hace lo de siempre: cada incrustada, un enlace. Marcándola, el documento lleva dentro ese contenido, y nada más que lo que el cuadro enseña. **Cancelar** o Escape no exportan nada. La casilla se decide en cada exportación y no se recuerda. Con el teclado: Intro exporta, y Tabulador lleva a la casilla, que se marca con Espacio.

Con el contenido incluido:

- Cada incrustada sale en su sitio, en un recuadro con su título («Nota» o «Nota › Sección»). `![[Nota#Sección]]` trae solo esa sección, desde su encabezado hasta el siguiente de igual o mayor nivel.
- Los encabezados llevan ancla: un enlace `[[Nota#Sección]]` salta a esa sección dentro del archivo si está en él, sea en una nota elegida o en un recuadro. Si la sección no está, el enlace queda como texto.
- Las notas al pie de cada incrustada van dentro de su recuadro, con su propia numeración y, en HTML, sus saltos de ida y vuelta (en Word, al pie de la página y numeradas seguidas): dos notas que usan `[^1]` no se mezclan. Una sección se lleva las notas al pie que llama, aunque estén definidas al final de su nota.
- Una nota no se repite dentro de sí misma. Si A incrusta B y B incrusta A, la segunda A queda como un enlace que vuelve a donde A ya está en el documento.
- Lo que no se puede incluir queda como su enlace, seguido del motivo, y la exportación sigue.
- Valen las reglas de la lectura: solo notas del mismo espacio y fuera de la papelera, y hasta cuatro notas una dentro de otra, contando la que se exporta. Un documento lleva dentro, como mucho, 200 incrustadas.

Markdown y ODS no ofrecen la casilla y conservan `![[Nota]]` tal como está escrito. Compartir una nota como archivo tampoco la ofrece: cada incrustada sale como enlace.

## Añadir otro plugin

Consulta la [guía completa para crear e integrar un plugin](crear_plugin.md). En resumen:

1. Implementar `PluginNotekat` en un archivo de `lib/plugins/`.
2. Añadir su configuración y activación a la sección de plugins dentro de Opciones. Registrar sus acciones donde se utilicen (por ejemplo, en los menús de notas y selección), respetando su estado habilitado.
3. Guardar sus preferencias a través de `ControladorBoveda.configurar`.
4. Incluir textos en los cinco catálogos XML y probar su comportamiento y los formatos que produzca.
