# Editor y organización de notas

## Apertura rápida y comandos

**Ctrl/Cmd+P**, o la lupa de la barra lateral, abre una nota escribiendo parte de su título o de su contenido. Las coincidencias en el título van primero; una nota hallada por su contenido se abre en el pasaje que coincide: al escribir, con la búsqueda puesta en él; leyendo, señalado en la lectura (véase [Buscar y seguir leyendo](#buscar-y-seguir-leyendo)).

**Ctrl/Cmd+Mayús+P** abre la misma ventana buscando comandos, y también lo hace escribir «>» o pulsar el botón del rayo. Un comando es algo que la aplicación sabe hacer: crear una nota, una carpeta, una tarea o un espacio, cambiar entre Editar, Dividir y Leer, renombrar, mover (a una carpeta o a otro espacio), enlazar, compartir o exportar la nota abierta, ir a otro módulo o a otro espacio, abrir los plugins, cambiar la apariencia o el tamaño del texto, sincronizar… Solo se ofrecen los que tienen sentido en ese momento. Se buscan sin acentos ni mayúsculas, se eligen con las flechas y se ejecutan con Intro.

Estos atajos, y los de nueva nota y búsqueda, responden aunque el cursor no esté en ningún texto. Los de formato, como **Ctrl/Cmd+B**, solo actúan en el editor: en Leer no cambian la nota.

La apertura rápida y la búsqueda de la columna de notas no distinguen tildes ni mayúsculas: «guia» encuentra «Guía». Tampoco las letras de otros idiomas: «strasse» encuentra «Straße» y «lodz», «Łódź». Al abrir una nota desde la búsqueda de la columna, se abre en la primera coincidencia de su texto: en Editar y en Dividir, con el cursor en ella; en Leer, sin dejar de leer.

## Nota de hoy

El botón del calendario, junto al de nueva nota, **Ctrl/Cmd+D** o el comando **Nota de hoy** abren la nota del día. Se titula con la fecha (`2026-12-02`) y, si no existe, se crea. Se abre para apuntar algo: pasa a edición si se estaba leyendo y deja el cursor al final de lo escrito.

**Opciones → Escritura** permite elegir la carpeta en la que se crean (de fábrica, «Diario»; vacía para dejarlas sueltas) y una plantilla con la que empieza cada una, que admite `{{fecha}}`, `{{hora}}` y `{{titulo}}`. Cada espacio tiene sus propias notas diarias.

## Plantilla de las notas nuevas

**Opciones → Escritura → Notas nuevas** guarda el texto con el que empieza cada nota que creas. Admite `{{fecha}}`, `{{hora}}` y `{{titulo}}`, como la plantilla de la nota de hoy, que sigue siendo aparte. No se añade a lo que ya trae texto: notas importadas, duplicadas o recibidas de otra aplicación.

## Plantillas propias

Cualquier nota puede servir de plantilla. **Usar como plantilla**, en su menú (botón derecho, pulsación larga o el botón de opciones) o en la paleta de comandos, la marca; se reconoce por su icono en la lista. **Dejar de usar como plantilla** la devuelve a como estaba.

Las plantillas del espacio aparecen en **Nueva nota con plantilla**, en el menú de crear y en el de cada carpeta, y en la paleta como «Nueva nota con…». La nota nueva empieza con el texto de la plantilla y es independiente de ella. En el título y en el texto, `{{fecha}}` y `{{hora}}` se sustituyen al crearla, y en el texto también `{{titulo}}`: una plantilla llamada «Acta {{fecha}}» da «Acta 2026-12-02».

Una plantilla es una nota más: se edita, se busca, se sincroniza y se exporta igual.

## Sugerencias al escribir

Al escribir `[[`, el editor propone las notas del espacio, las más recientes primero, y las va filtrando con lo que se escribe; al elegir una, cierra el enlace. Tras `[[Nota#` propone los encabezados de esa nota, y tras `[[#` los de la propia. Tras `#` y una letra propone las etiquetas que ya se usan. Las flechas eligen, **Intro** o **Tab** insertan y **Esc** cierra la lista para seguir escribiendo. Dentro del código no se sugiere nada. Se desactivan en **Opciones → Escritura**.

## Copiar código

En la lectura, un doble clic o un doble toque sobre un texto marcado como código lo copia entero, tanto el código escrito dentro de una frase como los bloques. Los bloques muestran además un botón de copiar, al pasar el ratón o siempre en pantallas táctiles. El texto se sigue pudiendo seleccionar como el resto.

## Código y HTML

El botón **Código** y **Ctrl/Cmd+E** rodean lo seleccionado con comillas invertidas. Si la selección abarca varias líneas crean un bloque de código, que es lo que conserva cada línea al leer; con el bloque seleccionado, lo quitan. **Bloque de código** hace lo mismo con la línea en la que estás.

Tras las comillas de apertura se puede indicar el lenguaje, y el bloque sale en colores, en la lectura y al escribir: palabras clave, cadenas, números, comentarios, funciones y tipos. En el editor, los [colores](#colores-del-editor) **Sobrio** y **Sin color** no lo colorean.

````markdown
```javascript
const saludo = () => console.log("Hola Markdown");
```
````

Conoce JavaScript y TypeScript (`js`, `ts`), Python (`py`), Dart, Java y Kotlin, C y C++, C#, Go, Rust, Swift, PHP, Ruby, Bash (`sh`), PowerShell, SQL, JSON, YAML, CSS y HTML/XML. Con otro lenguaje, o sin él, el bloque se lee sin colores. Las exportaciones HTML, PDF y Word conservan los colores.

Las **notas al pie** se escriben `texto[^1]` y, en cualquier otro sitio de la nota, `[^1]: La nota.`. En la lectura la llamada sale como superíndice y las notas, numeradas al final; pulsar la llamada lleva a su nota y la flecha **↩** vuelve. La exportación HTML conserva los superíndices y los saltos; el PDF, los superíndices y la lista; en Word son notas al pie de Word.

Notekat no interpreta HTML: lo muestra escrito, dentro o fuera del código, y así sale también al exportar. Hay tres excepciones: `<u>texto</u>` subraya, `<br>` salta de línea (útil dentro de una tabla) y un comentario `<!-- … -->` en una línea propia no se ve en la lectura ni se exporta.

Si una nota traída de otro programa empieza por una cabecera YAML (`---`, unas claves con su valor y `---`), la lectura y la exportación la muestran como un bloque de código, no como una línea divisoria y un título.

## Diagramas

Un bloque de código con el lenguaje `mermaid` se ve en la lectura como un diagrama. Lo dibuja Notekat, sin conexión y con los colores del tema:

````markdown
```mermaid
flowchart TD
  A[Pedir presupuesto] --> B{¿Cabe?}
  B -->|Sí| C([Empezar])
  B -->|No| D[Buscar otro]
  D -.-> A
```
````

| Tipo | Qué admite |
| --- | --- |
| Flujo (`flowchart`, `graph`) | Las cuatro direcciones, las formas de caja más usadas, flechas y líneas continuas, de puntos y gruesas, con texto, y grupos con `subgraph`. |
| Secuencia (`sequenceDiagram`) | Participantes y actores, mensajes, notas, activaciones, numeración y los marcos `loop`, `alt`, `opt`, `par`, `critical`, `break` y `rect`. |
| Estados (`stateDiagram`, `stateDiagram-v2`) | Estados, transiciones con texto, inicio y fin, y estados compuestos. Con notas al margen se queda como código. |
| Tarta (`pie`) | Título, valores y porcentajes. |

Los colores propios de un diagrama (`style`, `classDef`) no se aplican. Los demás tipos de Mermaid, o un diagrama con algo que Notekat no reconoce, se quedan como código: nunca se dibuja uno a medias.

Al pulsar un diagrama se abre **ampliado**, para acercarlo y moverlo; el botón de copiar copia su código. Las exportaciones HTML, PDF y Word llevan el dibujo.

## Compartir una nota

El botón de compartir de la cabecera envía la nota abierta a otra aplicación. La misma opción está en el menú de cada nota (botón derecho, pulsación larga o el botón de opciones), para compartirla sin abrirla, y en la paleta de comandos.

| Dónde | Qué ofrece |
| --- | --- |
| Android, iOS, macOS y Windows | La hoja de compartir del sistema, con el **texto** de la nota o con un **archivo** Markdown, HTML, PDF, Word u ODS. |
| Linux | **Copiar el texto** y **Enviar por correo**: Linux no tiene hoja de compartir. Para obtener un archivo, usa **Exportar a…**. |
| Web | Lo que admita el navegador: la hoja de compartir, con archivos o solo con texto, o las dos opciones de Linux. |

- El **texto** es el Markdown de la nota precedido de su título, salvo que la nota ya empiece por él. Los adjuntos no viajan: en su lugar queda su nombre.
- Los **archivos** los genera el plugin **Exportación de notas**, con los ajustes de **Opciones → Exportación**; sin él solo se comparte el texto. Si la nota tiene adjuntos, el archivo es un ZIP que los incluye, [como al exportar](#exportación).
- **Enviar por correo** abre un mensaje nuevo con el título como asunto y el texto en el cuerpo. Si la nota es demasiado larga para pasarla así, el texto se copia y el mensaje se abre vacío para pegarlo.

Compartir entrega una copia: la nota no cambia ni sale de la bóveda. Lo que haga con ella la aplicación elegida depende de esa aplicación.

## Recibir de otras aplicaciones

Notekat también recibe:

| Dónde | Qué se puede hacer |
| --- | --- |
| Android | **Compartir** texto, enlaces, fotos y archivos con Notekat desde cualquier aplicación, y abrir con él un `.md` o un `.txt`. |
| iOS | Abrir un `.md` con Notekat desde Archivos o desde la hoja de compartir. |
| Linux, macOS y Windows | **Abrir con → Notekat** en un `.md`. En Windows, con el instalador; el portable no registra nada en el sistema. En Linux, con el `.deb` o el `.rpm`. |

- Un archivo de texto entra como una nota nueva, igual que al importarlo. Si ya lo habías abierto y no ha cambiado, se abre la nota que hay; si el archivo es de tu bóveda, su nota. El original no se modifica.
- Con texto, fotos u otros archivos, Notekat enseña lo que llega y pregunta dónde guardarlo: en **una nota nueva**, al final de **la nota de hoy** o al final de **la nota abierta**. Si cancelas, no se guarda nada.
- Con Notekat ya abierto, todo llega a esa ventana. En Linux, abrir Notekat otra vez enseña la ventana que hay en lugar de abrir una segunda; para tener dos, por ejemplo con bóvedas distintas, usa `notekat --otra-ventana`.

### Accesos rápidos

- **Android**: mantén pulsado el icono de Notekat para **Nota nueva** y **Nota de hoy**.
- **Widget de Android**: los mismos botones y, debajo, los próximos recordatorios y las últimas notas del espacio abierto, que se abren al pulsarlos. Enseña más o menos según su alto; en una fila quedan solo los botones. Se actualiza al usar Notekat.
- **iOS**: mantén pulsado el icono. No hay widget.
- **Linux**: en el menú del icono, con el botón derecho.

### Enlaces notekat://

Otros programas y automatizaciones pueden llamar a Notekat con un enlace:

| Enlace | Qué hace |
| --- | --- |
| `notekat://nueva` | Crea una nota. Con `?titulo=…&texto=…`, con ese título y ese texto. |
| `notekat://hoy` | Abre la nota de hoy. Con `?texto=…`, lo añade al final. |
| `notekat://nota?titulo=…` | Abre la nota del espacio actual que se llama así. Con `?id=…`, la que tiene ese identificador. |
| `notekat://tarea?id=…` | Abre esa tarea, con las opciones de su recordatorio. |
| `notekat://evento?id=…` | Abre ese evento en el calendario. |

Los valores van codificados, como en cualquier dirección: un espacio es `%20` y un salto de línea, `%0A`. Cualquier página web puede contener un enlace así, de modo que **lo que trae texto se enseña y espera tu confirmación**. Ningún enlace borra ni cambia lo que ya hay escrito.

## Recordatorios

Una tarea puede avisar a una hora: **Recordatorio**, en su menú o, con **Tareas avanzadas**, en su ficha. Un evento del calendario, un rato antes de empezar: el desplegable **Recordatorio** de su ficha va de la misma hora a un día antes; si dura todo el día, avisa a las nueve de esa mañana o de la anterior.

Al pulsar el aviso se abre la tarea o el evento. El aviso trae además dos botones: **Hecha**, que completa la tarea, y **Posponer**, que vuelve a avisar al cabo de un rato. Cuánto se elige en **Opciones → Recordatorios**, donde también se apagan en este dispositivo.

| Dónde | Cómo avisa |
| --- | --- |
| Android | Con Notekat cerrada y tras reiniciar el teléfono. Los botones responden sin abrirla. Android puede retrasar los avisos para ahorrar batería; para que lleguen a su hora, permite a Notekat usar alarmas cuando lo pregunte o en **Opciones → Recordatorios**. |
| iOS, macOS y Windows | Con Notekat cerrada. Los botones la abren. |
| Linux y web | Mientras Notekat está abierta. Lo que tocaba estando cerrada se enseña al abrirla. |

- Notekat pide permiso para avisar al poner el primer recordatorio, no antes.
- El de una tarea se sincroniza con ella: avisa en cada dispositivo que tenga los recordatorios encendidos. Posponerlo solo cuenta en el que lo pospone. Los de los eventos son de cada dispositivo y no se envían a Google Calendar.
- Al agrupar las tareas por fecha, la que tiene recordatorio y no tiene vencimiento va en el día en que avisa.
- Una tarea que se repite lleva su recordatorio a la siguiente, a la misma hora.
- No tienen recordatorio las tareas de [otros programas](plugins.md#orígenes-de-datos) ni los eventos periódicos de Google Calendar, de los que Notekat solo enseña la primera fecha.

## Modo sin distracciones

Actívalo con el botón de enfoque de la cabecera o **Ctrl/Cmd+Mayús+F** mientras tienes una nota abierta. La nota queda centrada y se ocultan navegación, columnas, pestañas, herramientas de formato y estadísticas. En la cabecera permanecen el estado de guardado, el selector de lectura/edición, **Salir** y los controles de ventana de escritorio.

**Esc**, **Salir** o el mismo atajo recuperan el ancho y la visibilidad anteriores de las columnas. La selección, el texto y el historial de deshacer se mantienen. La vista dividida muestra solo la edición mientras está activo y se recupera al salir, salvo que cambies explícitamente a lectura. El modo se activa para la sesión actual; al volver a abrir la aplicación se muestra la disposición habitual.

Puedes seguir usando los atajos de formato, búsqueda, guardado y apertura rápida. Con el buscador abierto, el primer **Esc** cierra la búsqueda y el siguiente sale del modo. El guardado automático y los avisos de error continúan activos. En móvil, **Salir** permanece accesible con el teclado abierto.

## Pestañas

Cada nota que se abre ocupa una pestaña en la cabecera; las nuevas se añaden al final. Al volver a una pestaña, la nota está donde la dejaste: el cursor, el desplazamiento y lo que se puede deshacer se conservan mientras la aplicación está abierta. Para cambiar una de sitio, arrástrala con el ratón. Con el dedo, mantenla pulsada hasta que se levante y llévala a su lugar; un gesto rápido solo desplaza la fila. Cada espacio conserva sus pestañas y su orden, y al volver a abrir la aplicación están como las dejaste. Se guardan en el dispositivo: no se sincronizan.

Una pestaña se cierra con su aspa, con el botón central del ratón o con **Ctrl/Cmd+W**. El botón derecho abre un menú con **Cerrar**, **Cerrar las demás** y **Cerrar las de la derecha**. **Ctrl/Cmd+Mayús+T** vuelve a abrir la última pestaña cerrada del espacio, y repitiéndolo, las anteriores; las cerradas se recuerdan mientras la aplicación está abierta. Los dos atajos están también en la paleta de comandos, porque en la web el navegador se los queda.

**Ctrl+Tab** y **Ctrl+Mayús+Tab** pasan a la pestaña siguiente o a la anterior, también en macOS. Además sirven **Ctrl+AvPág** y **Ctrl+RePág**; en macOS, **Cmd+Alt+→** y **Cmd+Alt+←**.

En el teléfono, el número de la barra de abajo dice cuántas hay y las enseña en tarjetas, con el principio de cada nota: se tocan para abrirlas, se cierran con su aspa y se ordenan manteniendo una pulsada y llevándola a su sitio. Con una nota abierta, deslizar el dedo sobre esa barra pasa a la pestaña siguiente o a la anterior.

Lo que sigue, fijar, agrupar y la fila vertical, lo trae el plugin **Pestañas avanzadas** ([detalles](plugins.md#pestañas-avanzadas)). Sin él, la fila es la sencilla que se acaba de describir.

**Fijar pestaña**, en su menú, la deja delante de todas en forma compacta, sin aspa. **Cerrar las demás** y **Cerrar las de la derecha** no cierran las fijadas.

**Grupos**: el menú de una pestaña ofrece **Mover a grupo**, con los grupos existentes y **Nuevo grupo**. Cada grupo tiene nombre y uno de ocho colores, y se ve como una etiqueta delante de sus pestañas, que llevan una franja de ese color. Pulsar la etiqueta pliega el grupo: solo queda la etiqueta, salvo la pestaña a la vista. Con el botón derecho o una pulsación larga, la etiqueta ofrece **Editar**, **Plegar** o **Desplegar**, **Adelantar** y **Atrasar** el grupo, **Desagrupar** y **Cerrar grupo**. Arrastrar una pestaña la lleva al grupo en el que se suelta. Una pestaña que se reabre recupera su grupo o su fijación.

El módulo **Pestañas** reúne todo esto en una página: las pestañas de cada grupo, las fijadas y las sueltas, y la elección de la fila **horizontal**, en la cabecera, o **vertical**, en una columna lateral. Los grupos, las fijadas y la disposición se guardan en cada dispositivo y por espacio. Si una sincronización elimina una nota, la lleva a la papelera o a otro espacio, su pestaña se cierra.
## Vista dividida

**Dividir** muestra el texto a la izquierda y su lectura a la derecha en pantallas amplias. Las dos mitades se desplazan a la vez: al moverte por una, la otra va a la misma altura del documento. Como un título o una tabla no ocupan lo mismo escritos que leídos, se iguala la parte recorrida, de modo que el principio y el final siempre coinciden y el resto queda cerca.

El título no se repite en cada mitad: va una sola vez en la cabecera de la nota, debajo de su carpeta y junto a la estrella de favorita, y deja su altura al texto. Pulsarlo sigue sirviendo para renombrar la nota. Si es largo ocupa hasta dos líneas; si aun así no cabe, se corta con puntos suspensivos y al pasar el ratón se lee entero. En **Editar** y **Leer** el título sigue encima del texto y se desplaza con él.

Cada mitad lleva su rótulo, **Markdown** y **Vista previa**, siempre a la vista. El de la mitad que tiene el foco se escribe en negrita y con una raya debajo, y los lectores de pantalla lo anuncian como «panel activo»: así se sabe adónde irá lo que se teclee. Con el ratón, el foco pasa a la lectura al pulsar en ella y vuelve al texto al pulsar en él.

Al cambiar entre **Editar**, **Dividir** y **Leer** se sigue en el mismo sitio de la nota. Entre Editar y Dividir queda arriba el mismo renglón, aunque el texto se reparta en otro ancho. La lectura no tiene renglones que comparar: se lleva a la misma parte recorrida, que queda cerca. Si no te desplazas mientras tanto, al volver al modo anterior todo está justo donde estaba. Lo mismo ocurre cuando la vista dividida deja de caber, al estrechar la ventana o mostrar las columnas de notas y de detalles, y cuando vuelve a caber.

## Vista viva

Con la **vista viva**, el texto se ve con su formato mientras se escribe, sin pasar a **Leer** ni dividir: con `**hola**` se lee **hola**. Se activa con el botón ✨ de la barra de formato (en el teléfono, en **Más**) o en **Opciones → Apariencia → Vista viva**, y se guarda con la bóveda.

Las marcas de Markdown solo asoman en la línea del cursor, y en todas las de una selección, para poder cambiarlas; las demás se leen como en la lectura. Los títulos se ven más grandes y sin `#`; la negrita, la cursiva, el tachado, el resaltado, el subrayado y el código, sin sus signos; un enlace, solo con su texto, y `[[Nota|alias]]`, con el alias. Las listas llevan viñetas, las citas una barra al lado y las líneas divisorias son una raya. Las imágenes de los adjuntos y de la web se ven en su sitio, hasta 360 puntos de alto; al pulsarlas aparece su Markdown.

Las casillas de una tarea se marcan con un toque, sin mover el cursor, y se desmarcan con **Deshacer** o con otro toque. Las hechas se ven tachadas.

Nada de esto cambia el archivo: lo oculto sigue escrito y se copia, se busca y se guarda como siempre. Los bloques de código, la cabecera YAML, las tablas y las notas incrustadas se quedan como texto. En **Dividir** no se aplica: la mitad **Markdown** enseña el texto tal cual y al lado está la vista previa. Con la letra proporcional (**Opciones → Apariencia → Texto de las notas**) se parece más a la lectura. La vista viva usa los colores de la lectura en lugar de los [colores del editor](#colores-del-editor).

## Ordenar y duplicar

El botón **Ordenar notas** del listado permite elegir última modificación, creación más reciente, título A–Z, título Z–A o relevancia al buscar. Con esta última, lo que se busca aparece primero en las notas que se llaman así, después en las que lo llevan en el título, en un encabezado y en el texto; sin nada que buscar, van delante las modificadas más tarde. La elección se conserva al cerrar la aplicación y respeta los filtros de carpeta, favoritas, etiquetas y búsqueda. Cambiar el orden mantiene las notas seleccionadas.

**Duplicar**, disponible en el menú de una nota o de la selección, crea copias independientes con títulos únicos, contenido, carpeta y favorita. La duplicación conserva los enlaces que ya contenían las notas. Para duplicar una nota de la papelera, primero restáurala.

**Fusionar en una nota**, en el menú de una selección de dos o más, reúne su texto en la que elijas, cada parte con su título. Las demás van a la papelera, de donde se pueden recuperar, y los enlaces que llevaban a ellas pasan a la nota que queda.

### Etiquetas

Elegir una etiqueta enseña también las que lleva dentro: `#casa` reúne `#casa/luz` y `#casa/obras`. **Renombrar etiqueta**, en su menú (botón derecho, pulsación larga o el botón de opciones), la cambia en todas las notas del espacio, con las que contiene, sin tocar lo que haya dentro del código. Si el nombre nuevo ya existe, las dos se juntan. Las búsquedas guardadas la siguen.

## Carpetas y subcarpetas

El menú de una carpeta permite crear notas y carpetas dentro de ella, moverla (también a la raíz), exportarla, renombrarla o eliminarla. En escritorio, las notas y carpetas se arrastran a otra carpeta, o al hueco libre o la cabecera de la lista para dejarlas en la raíz; en el móvil se usa **Mover a carpeta** o **Mover carpeta**. Eliminar una carpeta no borra notas: su contenido pasa a la que la contenía. Escribir `Trabajo/Clientes` al crear una carpeta crea las dos. **Mover a carpeta** despliega el destino para que la nota siga a la vista.

**Color de la carpeta**, en su menú, le da uno de los ocho colores de los grupos de pestañas o **Sin color**. El color tiñe el icono de la carpeta y las líneas del árbol que salen de ella; la sigue al renombrarla o moverla, también a otro espacio, y se sincroniza. En el árbol, unas líneas unen cada carpeta con sus notas y subcarpetas, y la última lleva un codo; se quitan en **Opciones → Apariencia → Líneas del árbol**.

Al abrir una nota desde una pestaña, la apertura rápida, un enlace o la búsqueda, el árbol despliega su carpeta y la lleva a la vista. Fuera del árbol (búsqueda, favoritas, etiquetas, papelera), cada nota indica su carpeta antes del extracto.

En escritorio y móvil, las carpetas se corresponden con las del disco: `notes/<espacio>/<carpeta>/<título>.md`. En web se guardan en el navegador. Una versión anterior a la 0.4.0 muestra la ruta completa como nombre. Una carpeta ya existente llamada «A/B» pasa a verse como «B» dentro de «A».

## Buscar y reemplazar

- **Ctrl/Cmd+F** o la lupa del editor: buscar dentro de la nota y resaltar las coincidencias. En pantallas estrechas, la lupa está en el menú de la nota, como **Buscar en esta nota**. Buscar no cambia el modo: en Leer se pasa a Editar, pero la vista dividida se mantiene.
- **Ctrl+H** (en macOS, **Cmd+Alt+F**): abrir también el reemplazo.
- **F3 / Mayús+F3**, o las flechas del buscador: coincidencia siguiente/anterior.
- **Escape** o el botón de cierre: cerrar la búsqueda.

La búsqueda es literal: puntos, corchetes y otros símbolos no se interpretan como expresiones regulares. Puedes activar **Distinguir mayúsculas**. El reemplazo también es literal, y admite texto vacío para eliminar una coincidencia. **Reemplazar todas** cambia las coincidencias de esa nota en un solo paso que puede deshacerse. En la papelera se permite buscar y leer, pero no reemplazar.

## Búsquedas guardadas

Con una búsqueda o un filtro en la columna de notas (lo escrito en el buscador, una carpeta, una etiqueta o las favoritas, con la ordenación elegida), **Guardar búsqueda**, en el apartado **Búsquedas guardadas** del panel lateral o en el menú de la columna, la guarda con un nombre. Aparecen en ese apartado y también en la paleta de comandos y en la apertura rápida (**Ctrl/Cmd+P**).

Una búsqueda guardada no es una lista fija: guarda los criterios. La nota que pasa a cumplirlos al editarla aparece sola, y la que deja de cumplirlos se va. El orden que se elija mientras se ve es el suyo. Se renombran y se eliminan desde su menú o desde la paleta; eliminar una no toca ninguna nota.

Son de cada espacio: en otro no se ven ni se aplican, y se van con él si se elimina el espacio. Se conservan al cerrar Notekat y entran en la copia de seguridad. Si su carpeta se renombra o se mueve, la búsqueda la sigue; si la carpeta desaparece, la búsqueda lo avisa en lugar de enseñar otra cosa.

## Buscar y seguir leyendo

Si estás en **Leer** y abres una nota desde la búsqueda de la columna de notas, o desde la apertura rápida cuando se ha hallado por su contenido, la nota sigue en Leer. La lectura se desplaza hasta la primera coincidencia y las señala todas, haya o no encabezados cerca, también dentro de tablas y de bloques de código. En pantallas táctiles el teclado se cierra al abrir el resultado y no vuelve a abrirse, porque la barra que aparece sobre el texto no tiene campos de texto. En ella:

- **Volver a resultados** regresa a la lista de la que vienes, con la misma consulta y los mismos filtros, desplazada hasta el mismo punto y con el foco en la nota abierta. En pantallas estrechas reabre el cajón de la bóveda. En pantallas anchas la lista ya está a la vista, así que solo lleva el foco a la nota en ella, y la lista se mueve únicamente si la nota no se veía; si la columna estaba oculta o estabas en el modo sin distracciones, vuelve a mostrarse. Si llegaste por la apertura rápida, esta se abre otra vez con lo que escribiste y la nota señalada. Si entretanto cambiaste la búsqueda o el filtro, se recuperan los de entonces.
- El contador dice cuántas coincidencias hay y en cuál estás («2 de 5»), y lo comunica a los lectores de pantalla al pasar de una a otra.
- **Coincidencia anterior** y **Coincidencia siguiente**, o **Mayús+F3** y **F3**: tras la última se vuelve a la primera.
- **Cerrar búsqueda**, o **Escape** con el foco en la barra, quita la barra y lo señalado.

La coincidencia actual lleva además un contorno: no se distingue solo por el color. La lectura sigue donde estaba al volver a la lista, y la barra se cierra sola al abrir otra nota o al pasar a Editar o a Dividir.

Se busca en lo que se lee, sin distinguir tildes ni mayúsculas: «cancion» encuentra «canción». Con varias palabras se señala cada una; desde la apertura rápida, la frase entera. Lo que solo está en el Markdown y no se ve, como la dirección de un enlace, no se puede señalar: la barra lo indica con «Sin coincidencias en la lectura». El texto de una nota incrustada pertenece a esa otra nota y no se cuenta.

## Conexiones y mapa

El índice (**En esta nota**), los **enlaces entrantes** y las **menciones sin enlazar** del panel de detalles se pliegan y se despliegan pulsando su título, que dice cuántos encabezados o cuántas notas tiene. Cada espacio recuerda qué apartados dejaste abiertos.

Los **enlaces entrantes** muestran la frase de cada nota que enlaza a la abierta, con la mención resaltada. Pulsar una abre esa nota justo en la mención. De cada nota se ven tres frases y de cada apartado, veinte notas: **Ver … más** enseña las demás frases de esa nota o las veinte notas siguientes.

**Menciones sin enlazar**, debajo, busca las notas del espacio que escriben el título de la abierta sin enlazarlo: como palabra suelta, sin distinguir mayúsculas ni tildes, y fuera de enlaces y de código. Empieza plegada, porque recorre todas las notas; con muchas las lee por partes y, mientras le quedan, el recuento lleva un «+» (`20+`) y debajo avisa de que sigue buscando. **Enlazar** convierte esa mención en `[[Título]]`; si estaba escrita de otra forma, la conserva como texto del enlace (`[[Diario|diario]]`). Los títulos de menos de tres letras no se buscan.

### Revisar los enlaces del espacio

**Revisar enlaces del espacio**, debajo de las menciones, abre la lista de los enlaces de todo el espacio, no solo de la nota abierta, que no llevan a donde parece. Van en tres grupos, cada uno con su recuento: **Notas que no existen**, **Secciones que no existen** y **Destinos ambiguos**. De cada enlace se ve la nota que lo lleva escrito, la frase con el enlace resaltado y los destinos que se le proponen: las notas del mismo espacio con un título parecido o, si lo que falta es la sección, los encabezados de la nota y la opción de enlazarla sin sección. No se revisan los enlaces escritos dentro de código ni las notas de la papelera, y nunca se proponen notas de otro espacio. Con muchas notas las lee por partes; al volver a abrirla solo relee las que han cambiado.

Al elegir un destino se ve el enlace como está y como quedará, antes de cambiar nada: **Reparar** lo aplica, **Cancelar** o Escape lo dejan como estaba e **Ir al origen**, que también está en cada enlace de la lista, abre la nota en ese enlace sin tocarla. Reparar cambia solo ese enlace, aunque haya otro igual en la misma nota, y conserva el texto que se lee (`[[Plan de viage|plan]]` pasa a `[[Plan de viaje|plan]]`), la sección si la nota propuesta la tiene y la `!` de una nota incrustada. La nota anota su versión anterior en el historial como con cualquier otro cambio, y **Deshacer** o **Ctrl/Cmd+Z**, en la misma ventana, devuelve el texto exacto. Si después has cambiado la nota en ese punto, deshacer no pisa lo escrito y lo avisa.

Es ambiguo el enlace que se puede leer de dos formas: con una nota «Plan#Hoy» y una sección «Hoy» en «Plan», `[[Plan#Hoy]]` abre la nota, y se propone `[[Plan #Hoy]]` para ir a la sección. También lo es el que nombra un título que llevan varias notas del espacio, algo que la aplicación no deja hacer y que solo puede venir de datos guardados así: abre la primera y, como ningún enlace las distingue, la revisión ofrece abrir cada una para cambiarle el título.

### Enlaces a una sección

Al pulsarlo en la lectura o en la vista dividida, `[[Nota#Sección]]` abre la nota en ese encabezado; `[[#Sección]]` lleva a uno de la misma nota. La sección se reconoce sin mayúsculas, tildes ni marcas: `[[Nota#plan de accion]]` encuentra `## **Plan de acción**`. Si no la encuentra, la nota se abre al principio. Un título que lleva «#», como «C#», se sigue enlazando con `[[C#]]`. Al renombrar una nota, sus enlaces con sección cambian y conservan la sección; los enlaces a una sección cuentan como entrantes y en el mapa.

Las secciones son los títulos que pinta la lectura: los escritos con `#` y los subrayados en la línea siguiente con `===` (nivel 1) o `---` (nivel 2). Son los mismos en el índice de los detalles, en lo que se propone tras `[[Nota#` y en las notas incrustadas. No cuenta lo que parece un título dentro de un bloque de código, ni los guiones de una línea divisoria o de una tabla, ni los títulos de dentro de una cita o una lista.

Si hay una nota que se llama «Plan#Hoy», `[[Plan#Hoy]]` lleva a ella y no a la sección «Hoy» de «Plan», y renombrar «Plan» no lo cambia. Cuando existen varias lecturas, gana el título más largo.

### Notas incrustadas

`![[Nota]]` en una línea propia muestra en la lectura el contenido de esa nota dentro de un recuadro, y `![[Nota#Sección]]`, solo esa sección, desde su encabezado hasta el siguiente de igual o mayor nivel. El recuadro sigue los cambios de la incrustada y su título la abre. Sus casillas se ven, pero se marcan en su nota. Una nota no se incrusta dentro de sí misma ni en un círculo (A dentro de B y B dentro de A): la segunda vez sale un aviso. Al exportar, el recuadro queda como un enlace a la nota; al exportar a HTML, PDF o Word se puede marcar **Incluir contenido** para que el documento lleve dentro lo incrustado ([detalles](plugins.md#notas-incrustadas-incluir-contenido)).

**Ver alrededor en el mapa**, en el menú de la nota y en la paleta, muestra solo esa nota con las que enlaza y las que la enlazan. Con el botón derecho o una pulsación larga sobre otra nota del mapa, se centra en ella; **Ver el mapa completo** vuelve al espacio entero.

## Formato y deshacer

El menú **T** de la barra pone los títulos T1 a T6 o vuelve a texto normal, y muestra el nivel de la línea del cursor. El subrayado se escribe `<u>texto</u>` y el resaltado, el fondo amarillo de un rotulador, `==texto==` (botón **Resaltado** o **Ctrl/Cmd+Mayús+H**). El resaltado puede llevar uno de seis colores: el menú **Resaltar en color** pone tras los primeros signos un círculo (`==🟢texto==`), que en la lectura no se ve y en otro programa se lee como un resaltado corriente. **Quitar formato** limpia la selección o, sin ella, la línea. **Insertar** añade tablas, bloques de código, [avisos destacados](#avisos-destacados), líneas divisorias, adjuntos, la fecha o la hora. Intro continúa la lista o la cita y, en un elemento vacío, la termina; Tab y Mayús+Tab cambian la sangría. Los atajos están en **Ayuda y atajos**; en la web, el navegador reserva algunos.

En pantallas estrechas la barra ocupa una sola línea, sin desplazarse: deshacer, rehacer y el menú **T** están siempre, después van las acciones más usadas (lista, enlace web, negrita, cursiva, tarea…) que quepan, y el resto está en **Más** (**⋯**), en el mismo orden que en la barra ancha. Con más anchura caben más botones; cuando caben todos, **Más** desaparece. En el teléfono se elige cuáles van delante en **Opciones → Apariencia → Botones del teléfono**.

En el teléfono, mientras escribes con el teclado en pantalla, esa misma barra baja hasta quedar justo encima del teclado, y se apartan el pie de la nota y la navegación inferior para dejar el sitio al texto. Arriba siguen el botón de la bóveda y los modos **Editar** y **Leer**, que son la salida. **Más** cambia el teclado por un panel con todos los formatos, los títulos y los colores, sin perder lo seleccionado; el mismo botón devuelve el teclado. Al guardar el teclado o pasar a **Leer** todo vuelve a su sitio. Después de pulsar un botón de la barra o de deshacer, la vista va al cursor aunque te hubieras desplazado a otra parte de la nota.

La barra de formato aplica listas, listas numeradas, tareas, citas y títulos a las líneas seleccionadas. Sin selección actúa sobre la línea del cursor. Volver a aplicar el mismo formato lo retira; negrita y cursiva también se pueden activar y quitar sin acumular marcadores. Los mismos formatos, y el tachado, están en el menú del botón derecho sobre el texto; en el móvil, en la barra que aparece al seleccionar.

Pegar una dirección web (`https://…`, `http://…` o `mailto:…`) sobre un texto seleccionado lo convierte en enlace, `[texto](dirección)`, con el cursor detrás. Sin selección, o si lo seleccionado ya es una dirección u ocupa varias líneas, se pega como siempre. Un **Deshacer** devuelve el texto anterior.

### Avisos destacados

Una cita que empieza por `[!tipo]` se ve en la lectura como un recuadro con su icono y su color:

```markdown
> [!consejo] Antes de empezar
> Corta la luz.
```

El título es opcional. Con un guion detrás (`[!consejo]-`) empieza plegado, y con un `+`, desplegado; en los dos casos se pliega tocando el título. Los tipos son **nota**, **resumen**, **pendiente**, **consejo**, **importante**, **hecho**, **pregunta**, **atención**, **peligro**, **ejemplo** y **cita**. También se entienden sus nombres en inglés (`tip`, `warning`…), que son los que escribe **Insertar → Aviso destacado** para que otros programas los reconozcan. Un tipo desconocido se ve como una nota.

En HTML se exporta con su color. En PDF y en Word queda como una cita con el título en negrita.

### Pegar con formato

Lo copiado de una página web, de un documento o de un correo se pega con su formato, convertido a Markdown: títulos, negrita, cursiva, tachado, enlaces, listas, casillas, citas, código y tablas. Los colores, los tipos de letra y las medidas se pierden, y las imágenes de una página siguen en su dirección de internet, sin guardarse en la bóveda.

- **Pegar sin formato**, en el menú del botón derecho o con **Ctrl/Cmd+Mayús+V**, pega solo el texto. En el teléfono está en la barra que sale al mantener pulsado.
- Dentro de un bloque de código o entre comillas invertidas se pega siempre el texto tal cual, y también lo copiado de un editor de código.
- En la celda de una tabla entra lo que cabe en una línea; si lo copiado tiene varios párrafos, se pega como texto.
- Un **Deshacer** quita todo lo pegado.

### Tablas

El botón **Tabla** de la barra inserta una tabla o, con el cursor dentro de una, la modifica: añade, duplica, mueve o elimina filas y columnas, alinea una columna, ordena las filas por ella o elimina la tabla. En el teléfono, el botón aparece al entrar en una tabla. Las acciones más usadas están también en el menú del botón derecho.

- **Tab** y **Mayús+Tab** pasan a la celda siguiente y a la anterior; desde la última, Tab añade una fila.
- **Intro** baja a la celda de debajo y, en la última fila, añade otra. En una fila vacía al final, la quita y sale de la tabla.
- **Alt+↑** y **Alt+↓** mueven la fila, y **Ctrl/Cmd+Mayús+D** la duplica.
- Al ordenar, los números y los importes se ordenan por su valor, y lo demás, alfabéticamente.
- Las columnas se alinean con espacios para que la tabla se lea también en Markdown, salvo si es muy ancha.

Un solo Intro pasa a la línea siguiente en la lectura y en lo exportado; una línea en blanco separa párrafos.

Los botones **Deshacer/Rehacer** trabajan con la nota abierta. Con el foco en el editor, **Ctrl/Cmd+Z** deshace y **Ctrl/Cmd+Mayús+Z** rehace; también se admite **Ctrl+Y**. Se agrupan las pulsaciones cercanas, mientras que una operación de formato o reemplazo queda separada. El historial conserva hasta 100 pasos durante la edición; se reinicia al cambiar de nota o recibir cambios externos. Para recuperar una nota de otra sesión, usa el [historial de versiones](#historial-de-versiones).

## Historial de versiones

En el menú **⋯** de una nota, **Historial** muestra hasta diez versiones anteriores de su contenido. Al elegir una se ven los cambios hasta la actual (− quitado, + añadido) o su texto completo. **Restaurar esta versión** sustituye el contenido y guarda el que había en el historial, así que también se puede deshacer. El título, la carpeta y la favorita no cambian.

Se anota una versión al empezar a escribir, tras cinco minutos de pausa, cada diez de escritura seguida, al desaparecer de golpe más de la mitad de un texto de 200 caracteres o más y antes de aplicar cambios recibidos al sincronizar. El historial es local: no se sincroniza ni se exporta. En escritorio y móvil está en `history/`, dentro de la bóveda; en web, en IndexedDB.

## Casillas, emoticonos y papelera

En la vista de lectura, pulsa una casilla `- [ ]` para marcarla o desmarcarla sin abrir el editor; el cambio se guarda y se puede deshacer al editar. El botón **Insertar emoticono** está en la barra de formato y en los diálogos de títulos, carpetas, espacios y tareas. El PDF exportado no incluye los emoticonos en color. En la lista de notas, las que llevan casillas enseñan cuántas están hechas, «2/4»; las plantillas, no.

En la papelera, **Eliminar definitivamente** borra una nota o una selección con su historial, y **Vaciar papelera** todas las del espacio. No se puede deshacer.

## Espacios

Cada espacio es un proyecto independiente: sus notas, carpetas, etiquetas, tareas, enlaces `[[ ]]` y papelera no se mezclan con los demás. El selector está sobre la búsqueda y en Tareas. El espacio principal no se puede eliminar; al eliminar otro se elige entre pasar su contenido al principal o llevar las notas a su papelera y borrar las tareas. **Mover a otro espacio**, en el menú de cada nota y de cada carpeta, lleva algo de un proyecto a otro. Al elegir el espacio se despliega su árbol de carpetas para elegir dónde dejarlo; si no eliges ninguna, va a la raíz. Una carpeta llega con sus subcarpetas y sus notas; si en el destino ya hay una con ese nombre, se reúnen en ella. Si un título ya existe en el destino, la nota que llega recibe un número, y los enlaces `[[ ]]` de las notas que viajan juntas se actualizan a ese título nuevo. Las notas de esa carpeta que estén en la papelera se quedan en la papelera del espacio de origen. Los enlaces `[[ ]]` hacia lo que se ha ido dejan de resolverse, porque cada espacio enlaza solo sus notas.

El icono y el color se cambian desde el selector de espacios (**Cambiar icono** y **Color del espacio**) y se sincronizan. El color tiñe el icono del espacio en el selector y en **Mover a otro espacio**.

En Linux y en Windows instalado, **Opciones → Almacenamiento → Carpeta de cada espacio** permite guardar las notas, los adjuntos y el historial de un espacio en su propia carpeta; las tareas, las preferencias y los nombres siguen en la bóveda. Es un ajuste de cada equipo. Al elegir una carpeta las notas se mueven a ella; al volver con los demás, su copia se conserva. Una carpeta con otra bóveda no se abre como espacio: sus archivos se apartan en una subcarpeta. Si la carpeta no está disponible, el espacio y la sincronización se bloquean hasta que vuelva.

## Abrir la ubicación del archivo

**Abrir ubicación del archivo**, en el menú de cada nota y en la paleta de comandos, abre en el gestor de archivos la carpeta que contiene su `.md`, con el archivo seleccionado cuando el sistema lo permite. Está en Linux, Windows y macOS. Si el gestor de archivos o el aislamiento de la aplicación no permiten seleccionarlo, se abre la carpeta. No está en la web ni en el móvil.

## Editar las notas con otra aplicación

En escritorio y móvil cada nota es un archivo `.md` que se puede abrir con cualquier editor. Mientras Notekat está abierto vigila las carpetas de `notes/`, también las de los espacios con carpeta propia, y al volver a su ventana repasa todos los archivos, así que lo que se cambia fuera aparece sin reiniciar, también en la nota abierta. La versión que había queda en el [historial](#historial-de-versiones). El repaso compara el texto de cada archivo, no su fecha ni su tamaño: ve también un cambio que los conserva.

- **Cambios a la vez.** Notekat no escribe encima de un archivo que ha cambiado desde la última vez que lo leyó o lo guardó. Si la nota tenía aquí cambios sin guardar, se conservan las dos versiones: la de Notekat sigue igual y la otra llega como «Título (cambio externo)». Lo mismo pasa con dos Notekat abiertos sobre la misma carpeta. El mismo texto de fuera no deja dos copias.
- **Archivo borrado.** Su nota va a la papelera, de donde se recupera con su archivo. Si desaparecen todos a la vez, o falta su carpeta, como al desconectar la unidad, no se toca nada: el borrado solo se da por bueno si la carpeta sigue ahí pasados unos segundos.
- **Nombre y carpeta.** Los decide Notekat: renombrar o mover el archivo fuera no cambia el título ni la carpeta de la nota, y Notekat puede devolverlo a su sitio al guardarla. Un `title:` nuevo en la cabecera sí renombra la nota si no coincide con otra, y los enlaces `[[Título]]`, `[[Título#Sección]]` y `![[Título]]` de las demás notas del espacio la siguen, igual que al renombrarla en Notekat.
- **Cabecera.** Las líneas entre `---` del principio identifican la nota; conviene no tocar el `id:`. Si se borra la cabecera, todo el texto pasa a ser la nota y Notekat la vuelve a escribir.
- **Archivos nuevos.** Una nota copiada de otra bóveda de Notekat, con su cabecera, aparece en la lista. Si otro programa deja un archivo justo donde Notekat iba a guardar una nota nueva, no lo pisa: la nota se guarda con otro nombre. Un `.md` cualquiera sin cabecera no se incorpora solo: usa [Importar una carpeta](#importar-una-carpeta).
- **Títulos largos.** El nombre del archivo se acorta para caber en el límite del sistema (255 bytes), sin partir letras ni emojis; el título de la nota no cambia.

En la web las notas se guardan en el navegador y no hay archivos que editar.

### Cambios por revisar

Los avisos de lo anterior duran unos segundos. Mientras quede algo pendiente, la cabecera muestra **Cambios por revisar** con el número de asuntos; en el teléfono, el icono y el número. Al pulsarlo se ve cada uno con lo que se puede hacer:

- **En este dispositivo:** las notas que cambiaron aquí y con otra aplicación a la vez (**Comparar** abre las dos versiones para quedarse con una, con las dos o con una mezcla), las notas cuyo archivo se borró fuera (**Ver papelera**; **Entendido** retira el aviso), los adjuntos cuyo archivo falta y los archivos que no se han podido leer (**Reintentar** vuelve a leer la bóveda).
- **Copia remota:** las notas con otra versión llegada al sincronizar (**Comparar**).

El indicador de guardado de la cabecera se refiere solo a este dispositivo: una nota guardada aquí puede seguir pendiente de sincronizar.

Si al cerrar la ventana no se pueden guardar los últimos cambios, Notekat no se cierra: dice el motivo y ofrece **Reintentar** o **Seguir en Notekat**.

## Importar una carpeta

**Importar carpeta**, en el menú de la columna de notas y en la paleta de comandos, trae una colección de notas Markdown, por ejemplo de Obsidian. En la web se elige un ZIP con la carpeta. Antes de importar, una vista previa enseña el destino, las notas, imágenes y carpetas nuevas, las notas que ya estaban, los títulos que se cambian (repetidos, o con `[`, `]` o `|`, que rompen los enlaces), los archivos convertidos a UTF-8 y los que se omiten y por qué. Las subcarpetas se conservan, las imágenes que usan las notas pasan a ser adjuntos y los enlaces relativos `[texto](otra.md)` se convierten en `[[Otra]]`. Los archivos originales no se modifican.

Si importas otra vez la misma carpeta en el mismo destino, solo entran las notas que han cambiado. Una nota que ya editaste en Notekat no se pisa: la nueva versión entra como copia. Todo entra en un solo paso: si los adjuntos no caben, no se importa nada.

## Copia de seguridad

**Opciones → Almacenamiento → Copia de seguridad** guarda la bóveda entera en un ZIP: notas, papelera, carpetas, espacios, tareas, proyectos, hitos, eventos, historial y adjuntos, con un manifiesto y sumas de comprobación. Las contraseñas, tokens y demás credenciales no se incluyen.

**Restaurar** comprueba antes el archivo y enseña lo que contiene. Una copia dañada o de una versión más reciente se rechaza sin tocar la bóveda. Restaurar **fusiona**: añade lo que solo está en la copia y, si algo está en las dos, recupera la versión de la copia; lo que solo existe en la bóveda actual no se borra. Las preferencias siguen siendo las de este dispositivo.

Antes de confirmar se ve qué pasará con cada nota de la copia, en cuatro grupos que se despliegan:

- **Nuevas**: las que aquí no existen.
- **Se sustituirán**: las que están en los dos lados y no son iguales; quedan como en la copia. Si cambia el texto, **Comparar con la copia** enseña los cambios del de ahora al de la copia (− quitado, + añadido).
- **Se renombrarán**: las que se llaman como otra nota distinta del mismo espacio. Se conservan las dos; la de la copia recibe un nombre libre, como «Plan (2)», que se ve aquí antes de aceptar, y los enlaces de las notas de la copia pasan a llevar ese nombre, con su alias y su sección, para seguir llegando a su nota. Los enlaces de las notas que ya estaban aquí siguen llegando a la de aquí. Restaurar otra vez la misma copia no crea más notas ni cambia el nombre.
- **Sin cambios**: las que ya están aquí igual.

Si la copia devuelve a una nota un título anterior, los enlaces de las notas de aquí se actualizan para seguir llegando a ella, y el resumen dice a cuántas afecta. Si algún enlace no puede conservar su destino, por ejemplo porque la nota a la que llega vuelve a la papelera, aparece en **Enlaces por revisar**.

El resumen se rehace solo si la bóveda cambia mientras está abierto, y **Cancelar** no toca nada. **Guardar copia previa** guarda desde ahí mismo un ZIP con la bóveda tal como está. Al terminar, el aviso cuenta lo que se ha aplicado.

El texto que se sustituye pasa al historial de la nota, el primero y con la fecha que tenía, así que se puede volver a él aunque la copia traiga el historial lleno o los relojes de los dispositivos no coincidan. Las versiones que ya había aquí conservan su sitio; las del historial de la copia ocupan el que quede, hasta diez en total, y las demás siguen en el ZIP.

Restaurar y sincronizar no se cruzan: con una sincronización en marcha, **Restaurar** espera a que termine y el resumen se pone al día con lo recibido; una sincronización pedida durante la restauración empieza cuando la bóveda ya se ha vuelto a leer.

En la web, si al abrir la bóveda el registro de una nota o de un adjunto está dañado en el almacenamiento del navegador, lo demás se abre con normalidad y se puede exportar. Un aviso lo indica y **Ver** enseña qué registro es (`notes/…` o `attachments/…`), con el título de la nota o el nombre del archivo cuando aún se leen. Notekat no cambia ni borra ese registro al guardar otras cosas, y conserva la ficha del adjunto: si vuelve a estar entero, se incorpora al recargar la página. También se recuperan al restaurar una copia de seguridad que los contenga y, el adjunto, al adjuntar de nuevo el mismo archivo.

## En el teléfono

La nota ocupa toda la pantalla. Arriba hay una sola línea, con la bóveda, la ruta y el título de la nota, el botón para pasar de **Leer** a **Editar** y el menú de la nota, donde está lo demás. Abajo flotan dos cosas:

- **El botón +** despliega **Nueva nota**, **Nota de hoy** y **Nueva tarea**. Mantenerlo pulsado crea la nota directamente.
- **La barra** lleva a la búsqueda, las pestañas, el mapa y los **Módulos**. **Opciones → Apariencia → Botones del teléfono** permite cambiar los tres primeros por otros, como **Nota de hoy**, **Tareas** o **Buscar en esta nota**.

## Tamaño y ancho del texto

El botón del sol o la luna de la barra lateral, encima de **Ayuda y atajos**, pasa de la apariencia clara a la oscura y al revés sin abrir Opciones. En el teléfono está al final del menú **Módulos**. Con **Sistema**, pasa a la contraria de la que se ve y la deja elegida.

**Opciones → Apariencia → Texto de las notas** ajusta cómo se ve el texto al leer y al escribir, sin cambiar el resto de la aplicación:

- **Tamaño**: del 80 % al 160 %, con una muestra. Se suma al tamaño de letra que ya pida el sistema. En la paleta de comandos están **Texto más grande**, **Texto más pequeño** y **Tamaño de texto normal**.
- **Ancho de la línea**: Estrecho, Normal, Ancho o Completo, que ocupa todo el espacio de la nota. Se mide en letras: al agrandar el texto, la línea se ensancha con él y caben las mismas palabras.
- **Letra al escribir**: de ancho fijo, que mantiene alineadas las tablas y las sangrías, o proporcional, la misma de la lectura.

Los tres ajustes se guardan con la bóveda.

En el teléfono, con la letra del sistema ampliada, crecen con ella las filas de **Buscar notas** y los nodos del **Mapa de ideas**, para que quepa lo que llevan escrito. Con el teclado en pantalla, la lista de resultados ocupa el alto que queda sobre él y se desplaza hasta la última nota. Si la cabecera del mapa apenas deja sitio al mapa, se desplaza en el suyo para cedérselo.

## Colores del editor

Al editar, los encabezados, listas, código, enlaces, etiquetas, citas, negrita, cursiva y tachado se distinguen por su color o trazo. **Opciones → Apariencia → Colores del editor** permite elegir entre Vivo, Según el tema, Atardecer, Musgo, Sobrio o Sin color, con una muestra. Se adaptan al modo claro y oscuro y no dependen del tema de la aplicación, salvo Según el tema y Sobrio. Las notas de más de 200 000 caracteres se muestran sin color.

## Números de línea

El botón **#** de la barra del editor, o **Opciones → Apariencia**, muestra en el margen izquierdo el número de cada línea. Una línea que ocupa varios renglones lleva un solo número.

## Adjuntos

Abre el botón **Adjuntos** (clip) del editor y pulsa **Añadir archivos**. Puedes seleccionar varios archivos: se copian a la bóveda y se insertan en la posición del cursor. Las imágenes aparecen dentro de la nota; los demás archivos, como enlaces. No se modifica el original ni se depende de su ubicación después de importarlo.

En Android y iOS, el mismo diálogo ofrece **Hacer una foto** y **Elegir fotos**. Notekat solo recibe las que haces o eliges: no pide permiso para ver las demás. Las de la cámara se guardan a un máximo de 2560 píxeles de lado, para no llenar la bóveda; las elegidas, como están.

También puedes **pegar una captura** con **Ctrl/Cmd+V**: si el portapapeles no tiene texto pero sí una imagen, se guarda como adjunto con el nombre «Captura» y la fecha, y se inserta en el cursor. Si hay texto, se pega el texto, [con su formato](#pegar-con-formato), aunque la aplicación de origen haya copiado también una imagen. Pegar otra vez la misma imagen reutiliza su copia. Sin texto en el portapapeles, el menú contextual ofrece **Pegar imagen**. En el escritorio puedes **soltar archivos** sobre la nota para adjuntarlos; soltados en la columna de notas, los Markdown se importan como notas nuevas y los demás (imágenes, PDF…) se adjuntan en una nota nueva, en la carpeta abierta, con el nombre del archivo si es uno solo. Los archivos que no son Markdown y vienen dentro de una carpeta soltada no se adjuntan: para eso está [Importar una carpeta](#importar-una-carpeta).

Un esquema de trazo negro casi no se ve con la apariencia oscura. Con `#invert` detrás de su dirección (`![plano](adjunto:identificador#invert)`) se invierten sus colores solo en esa apariencia; el archivo no cambia.

Pulsa una imagen, un enlace de archivo o una fila de la lista de adjuntos para abrirlo:

- **Imágenes:** vista previa con zoom. Si el formato no se puede visualizar, puedes guardar el archivo original.
- **Audio y vídeo:** reproductor con pausa, desplazamiento y silencio. No se inicia automáticamente y se detiene al cerrar el visor. Los formatos y códecs disponibles dependen del dispositivo; en web dependen del navegador.
- **Documentos:** PDF, documentos de Office/OpenDocument y otros formatos habituales se abren con la aplicación asociada del sistema. En web se puede abrir el PDF en otra pestaña; los demás documentos se guardan para abrirlos localmente.
- **Otros archivos:** se conservan y se pueden descargar mediante **Guardar una copia**.

Los cambios realizados por otra aplicación afectan a una copia temporal. Para incorporar una versión editada, vuelve a adjuntarla en Notekat.

### Edición y conservación

Los enlaces tienen la forma `[nombre](adjunto:identificador)`; las imágenes utilizan `![nombre](adjunto:identificador)`. La identidad incluye el nombre y el contenido. Dos archivos diferentes con el mismo nombre se conservan por separado; adjuntar otra vez el mismo contenido con el mismo nombre reutiliza su copia.

**Quitar de la nota** elimina sus referencias en el texto. Puede deshacerse con **Ctrl/Cmd+Z**. La copia binaria se conserva en la bóveda para que Deshacer, las notas duplicadas y los conflictos sigan funcionando; quitar un enlace no libera espacio en disco ni borra el archivo de otros dispositivos. Las notas en la papelera también conservan sus adjuntos.

**Opciones → Almacenamiento → Adjuntos** muestra cuánto ocupan, contando una vez cada archivo aunque lo usen varias notas, y cuánto se puede recuperar. **Liberar adjuntos sin usar** enseña antes cuántos archivos y cuánto espacio son, y borra solo los que no menciona ninguna nota, tampoco de la papelera, ni ninguna versión de su historial. Se borran de este dispositivo: la copia sincronizada los conserva para los demás, y la sincronización no los vuelve a traer salvo que una nota los use de nuevo. Mientras la carpeta de algún espacio no esté disponible no se libera nada.

El límite es de **100 MB por archivo** y **512 MB de adjuntos por bóveda**, incluidos los archivos conservados sin referencias. Los archivos se leen por bloques y un lote que exceda los límites se rechaza antes de insertar enlaces. Si falla el guardado, permanece el aviso de cambios pendientes y se puede reintentar.

### Almacenamiento y sincronización

En escritorio y móvil, los binarios se guardan en `attachments/`, junto a `notes/` y `workspace.json`. En web se utiliza un almacén separado de IndexedDB; actualizar desde la versión anterior conserva las notas existentes. Los archivos no se vuelven a escribir con cada cambio del texto. Se comprueban tamaño e integridad al leer una bóveda.

La sincronización incluye los adjuntos y reúne las copias necesarias para las notas en conflicto, también cuando se adjunta un archivo durante el envío. No sincroniza rutas de origen ni credenciales. Cada adjunto se guarda en la copia remota como un archivo aparte, tal cual, y solo se envía o descarga una vez: un vídeo grande no hace más lentas las sincronizaciones siguientes.

Las bóvedas con adjuntos utilizan el formato 2. Los clientes anteriores rechazan ese formato; actualiza Notekat en todos los dispositivos antes de sincronizarlos. Las bóvedas antiguas sin adjuntos siguen siendo compatibles.

### Exportación

Si una nota contiene adjuntos, la exportación crea un **ZIP** con el documento Markdown, HTML u ODS y una carpeta `adjuntos/` con los archivos originales. El menú **Exportar a…** dice de antemano qué saldrá, por ejemplo «HTML (ZIP con adjuntos)» o «PDF». Markdown y HTML utilizan enlaces relativos; extrae el ZIP completo para mantenerlos. El HTML incluye las imágenes locales y convierte los `[[enlaces]]` entre notas del mismo archivo en enlaces que llevan a ellas.

El **PDF** incrusta las imágenes PNG y JPEG y conserva negrita, cursiva, código, enlaces (los `[[ ]]` llevan a la nota dentro del mismo PDF), listas anidadas, casillas, citas y tablas; los títulos sirven de marcadores. Si todos los adjuntos van dentro como imagen, sale un PDF solo. Si hay alguno que no se puede imprimir (audio, vídeo, otro PDF…), aparece por su nombre y sale un ZIP con el PDF y los originales. Cancelar o fallar una exportación conserva la selección.

El documento de **Word** (`.docx`) está pensado para seguir escribiendo en él: usa los estilos de Word para los títulos, sus listas, tablas, casillas y notas al pie. Lleva dentro las imágenes PNG, JPEG y GIF, también las de las tablas. Como con el PDF, si algún adjunto no va dentro sale un ZIP, y el documento lo enlaza: extrae el ZIP completo para mantener esos enlaces.

Solo se incluyen los archivos referenciados por las notas seleccionadas. La importación de notas Markdown sigue siendo de texto: un ZIP exportado no se importa automáticamente como bóveda. Para trasladar las notas con sus adjuntos entre instalaciones de Notekat, utiliza la sincronización.

### Reproducción en Linux

El reproductor utiliza [MediaKit](https://pub.dev/packages/media_kit). Linux necesita `libmpv` instalado; para compilar también se requieren sus cabeceras (`libmpv-dev` en Debian/Ubuntu o `mpv-devel` en Fedora). La biblioteca es un requisito para ejecutar el paquete Linux. Si un códec no está disponible, puedes guardar el adjunto para abrirlo con otra aplicación.

## Ejemplos con humor

La bienvenida se rellena con texto al estilo de Chiquito Ipsum, junto a textos redactados para Notekat. Se mantienen ejemplos funcionales de listas, tareas, citas, tablas, código y enlaces internos.

Para añadirlos a una bóveda existente, utiliza **Opciones → Almacenamiento → Añadir notas de ejemplo**. Se crean tres notas nuevas con títulos únicos y enlaces entre ellas. El contenido de los ejemplos está en castellano; el selector de idioma cambia los textos de la interfaz.
