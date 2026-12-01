# Plugins y exportación

`PluginNotekat` define el contrato común y `RegistroPlugins` (`lib/plugins/registro_plugins.dart`) reúne los plugins integrados: `PluginSincronizacion` ([detalles](sincronizacion.md)), `PluginExportacion`, `PluginCasillas`, `PluginCalendario` y `PluginPlanificacion`. Se activan o desactivan desde **Opciones → Plugins**, y su estado se guarda en las preferencias de la bóveda. Por ahora se compilan con la aplicación; no hay descarga ni ejecución dinámica de plugins externos.

## Tareas avanzadas

1. Activa **Tareas avanzadas** en **Opciones → Plugins**.
2. Abre **Tareas**. Verás las mismas tareas que antes, con estas vistas:
   - **Resumen:** lo abierto y lo atrasado, avance de los proyectos, próximos hitos y carga por responsable.
   - **Lista:** árbol de tareas, o agrupadas por proyecto, estado, prioridad, hito o responsable.
   - **Tablero:** una columna por estado. Arrastra las tarjetas; en pantallas táctiles, mantenlas pulsadas antes. Muestra las tareas sin subtareas.
   - **Gantt:** arrastra una barra para moverla y sus extremos para cambiar la duración. Con el teclado, flechas y Mayús + flechas sobre la barra. Pulsa en un día de una tarea sin fechas para programarla.
   - **Hoja de ruta:** proyectos, fases (tareas de primer nivel con subtareas) e hitos.
   - **Hitos:** fechas clave con sus tareas y su situación.

Al mover una tarea, las que dependen de ella se retrasan lo necesario, sin adelantarse nunca; se puede deshacer y desactivar en **Opciones → Tareas avanzadas**. La ruta crítica señala las tareas que, si se retrasan, alargan el proyecto. La línea base guarda las fechas actuales para compararlas después.

El menú **Más acciones** exporta a CSV o crea una nota con el plan. Los días cuentan como naturales: los fines de semana se sombrean, pero no se excluyen del cálculo.

Las tareas, los proyectos y los hitos [se comparten al sincronizar](sincronizacion.md#tareas-proyectos-e-hitos).

## Importar, exportar y crear plugins

En **Opciones → Plugins**:

- **Importar plugin** admite un ZIP con `plugin.xml`. Antes de guardarlo muestra su ficha y, si ya estaba, de qué versión a cuál se pasa.
- **Crear plugin** reúne notas (como plantillas o como fragmentos) y proyectos en un ZIP para compartir.
- **Exportar** guarda cualquier plugin. El paquete de los incluidos en Notekat lleva su ficha y sus ajustes, nunca cuentas, direcciones, credenciales ni imágenes; al importarlo en otro dispositivo se aplican esos ajustes.

Los plugins importados **no ejecutan código**: solo aportan textos. Sus plantillas aparecen en **Nueva nota con plantilla** (menú de la columna y de las carpetas), los fragmentos en **Insertar** del editor y los proyectos tipo en **Nuevo** de Tareas avanzadas. El formato está en la [guía de plugins](crear_plugin.md#paquetes-importables).

## Calendario y Google Calendar

1. Activa **Calendario y Google Calendar** en **Opciones → Plugins**.
2. Abre **Calendario** en la barra lateral (o en el menú **Módulos** en móvil) para consultar la vista mensual de eventos y tareas con fecha de vencimiento.
3. Pulsa **Sincronizar Google Calendar** o configura el calendario remoto en **Opciones → Calendario**.

La sincronización bidireccional usa la API de Google Calendar v3 (`calendar.events` y `calendar.calendarlist.readonly`) con `syncToken` incremental, `If-Match` por ETag y conservación de ambas versiones en caso de conflicto. Para compilar con acceso a Google Calendar, activa también la **Google Calendar API** y esos dos alcances en el mismo proyecto de Google Cloud descrito en [sincronizacion.md](sincronizacion.md#credenciales-para-compilar).

Las tareas del módulo **Tareas** admiten una fecha de vencimiento desde su menú de opciones; las que tienen fecha aparecen automáticamente en el día correspondiente del calendario.

## Casillas Markdown

1. Activa **Casillas Markdown** en **Opciones → Plugins**.
2. Abre **Casillas** en la barra lateral (o en el menú **Módulos** en móvil).
3. Filtra entre pendientes, todas o completadas, marca casillas directamente para actualizar la nota o pulsa en una fila para saltar a su línea exacta en el editor.

Omite las casillas escritas dentro de bloques de código (` ``` ` o `~~~`) y las notas en la papelera. En **Opciones → Casillas** puedes elegir si agruparlas por nota y si mostrar las completadas al abrir.

## Usar el exportador

1. Activa **Exportación de notas** en **Opciones → Plugins**.
2. Vuelve a Notas y pulsa el botón derecho sobre una nota. En móvil puedes mantenerla pulsada o usar su botón de opciones.
3. Abre **Exportar a…** y elige Markdown, HTML, PDF u ODS.

El menú actúa sobre la nota pulsada, aunque otra esté abierta en el editor. El botón de opciones del editor ofrece las mismas acciones para la nota abierta. Al desactivar el plugin desaparece la exportación de ambos menús.

Para exportar varias notas, selecciónalas con **Ctrl/Cmd + clic**, con **Mayús + clic** para un rango, o activa **Seleccionar notas** y usa las casillas. Abre el menú de una nota marcada o **Acciones de la selección**. La selección también permite mover a carpeta, añadir o quitar favoritas, enviar a la papelera y restaurar. Enviar varias notas a la papelera permite deshacer todo el lote. «Seleccionar todas» incluye solo las notas visibles; cambiar de búsqueda o filtro limpia la selección. Con el foco en el listado, Ctrl/Cmd+A selecciona las notas visibles y Escape limpia la selección. Mayús+F10 o la tecla de menú contextual abren las acciones del elemento enfocado. Estos atajos no sustituyen la selección de texto dentro del editor. Un clic normal tras usar Ctrl/Cmd abre la nota y termina la selección; el modo de casillas activado expresamente se mantiene hasta cancelarlo.

El formato se elige en cada exportación. En **Opciones → Exportación** se configuran la marca de agua (un texto o una imagen, desactivada de fábrica, en PDF y HTML), el título y los datos de la nota, el papel (A4, A5 o Carta), la orientación y el número de página. Markdown y ODS no se modifican. PDF, HTML y ODS reúnen las notas seleccionadas en un documento; Markdown utiliza un ZIP cuando hay varias.

## Formatos

- **Markdown:** contenido original en UTF-8. Una selección múltiple genera un ZIP con identificadores en los nombres para evitar colisiones.
- **HTML:** documento independiente con estilos, títulos, listas, tablas, código y enlaces seguros. Se escapan los fragmentos HTML del contenido y se aplica una política de contenido sin scripts.
- **PDF:** documento paginado, fuentes incluidas, encabezados, listas, código y tablas. La primera versión simplifica algunos estilos en línea y no incrusta imágenes.
- **ODS:** libro OpenDocument con una hoja `Notas`. Cada nota ocupa una fila con título, carpeta, contenido Markdown, etiquetas y fecha de modificación. Las celdas son texto, no fórmulas.

El selector nativo permite elegir el destino. En web inicia la descarga. Los archivos exportados son copias: exportar no mueve ni elimina las notas.

Si las notas contienen adjuntos, cualquiera de los formatos se entrega en un ZIP con el documento y los archivos originales referenciados. Markdown y HTML usan rutas relativas; el HTML muestra las imágenes locales. Extrae el ZIP completo para conservar esos enlaces. Consulta [los detalles y límites de los adjuntos](editor.md#adjuntos).

## Añadir otro plugin

Consulta la [guía completa para crear e integrar un plugin](crear_plugin.md). En resumen:

1. Implementar `PluginNotekat` en un archivo de `lib/plugins/`.
2. Añadir su configuración y activación a la sección de plugins dentro de Opciones. Registrar sus acciones donde se utilicen (por ejemplo, en los menús de notas y selección), respetando su estado habilitado.
3. Guardar sus preferencias a través de `ControladorBoveda.configurar`.
4. Incluir textos en los cinco catálogos XML y probar su comportamiento y los formatos que produzca.
