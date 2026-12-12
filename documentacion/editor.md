# Editor y organización de notas

## Apertura rápida y comandos

**Ctrl/Cmd+P**, o la lupa de la barra lateral, abre una nota escribiendo parte de su título o de su contenido. Las coincidencias en el título van primero; una nota hallada por su contenido se abre con la búsqueda puesta en el pasaje que coincide.

**Ctrl/Cmd+Mayús+P** abre la misma ventana buscando comandos, y también lo hace escribir «>» o pulsar el botón del rayo. Un comando es algo que la aplicación sabe hacer: crear una nota, una carpeta, una tarea o un espacio, cambiar entre Editar, Dividir y Leer, renombrar, mover (a una carpeta o a otro espacio), enlazar, compartir o exportar la nota abierta, ir a otro módulo o a otro espacio, abrir los plugins, cambiar la apariencia o el tamaño del texto, sincronizar… Solo se ofrecen los que tienen sentido en ese momento. Se buscan sin acentos ni mayúsculas, se eligen con las flechas y se ejecutan con Intro.

Estos atajos, y los de nueva nota y búsqueda, responden aunque el cursor no esté en ningún texto. Los de formato, como **Ctrl/Cmd+B**, solo actúan en el editor: en Leer no cambian la nota.

La apertura rápida y la búsqueda de la columna de notas no distinguen tildes ni mayúsculas: «guia» encuentra «Guía». Al abrir una nota desde la búsqueda de la columna, se abre en la primera coincidencia de su texto.

## Nota de hoy

El botón del calendario, junto al de nueva nota, **Ctrl/Cmd+D** o el comando **Nota de hoy** abren la nota del día. Se titula con la fecha (`2026-12-02`) y, si no existe, se crea. Se abre para apuntar algo: pasa a edición si se estaba leyendo y deja el cursor al final de lo escrito.

**Opciones → Escritura** permite elegir la carpeta en la que se crean (de fábrica, «Diario»; vacía para dejarlas sueltas) y una plantilla con la que empieza cada una, que admite `{{fecha}}`, `{{hora}}` y `{{titulo}}`. Cada espacio tiene sus propias notas diarias.

## Sugerencias al escribir

Al escribir `[[`, el editor propone las notas del espacio, las más recientes primero, y las va filtrando con lo que se escribe; al elegir una, cierra el enlace. Tras `[[Nota#` propone los encabezados de esa nota, y tras `[[#` los de la propia. Tras `#` y una letra propone las etiquetas que ya se usan. Las flechas eligen, **Intro** o **Tab** insertan y **Esc** cierra la lista para seguir escribiendo. Dentro del código no se sugiere nada. Se desactivan en **Opciones → Escritura**.

## Copiar código

En la lectura, un doble clic o un doble toque sobre un texto marcado como código lo copia entero, tanto el código escrito dentro de una frase como los bloques. Los bloques muestran además un botón de copiar, al pasar el ratón o siempre en pantallas táctiles. El texto se sigue pudiendo seleccionar como el resto.

## Código y HTML

El botón **Código** y **Ctrl/Cmd+E** rodean lo seleccionado con comillas invertidas. Si la selección abarca varias líneas crean un bloque de código, que es lo que conserva cada línea al leer; con el bloque seleccionado, lo quitan. **Bloque de código** hace lo mismo con la línea en la que estás.

Tras las comillas de apertura se puede indicar el lenguaje, y en la lectura el bloque sale en colores: palabras clave, cadenas, números, comentarios, funciones y tipos.

````markdown
```javascript
const saludo = () => console.log("Hola Markdown");
```
````

Conoce JavaScript y TypeScript (`js`, `ts`), Python (`py`), Dart, Java y Kotlin, C y C++, C#, Go, Rust, Swift, PHP, Ruby, Bash (`sh`), PowerShell, SQL, JSON, YAML, CSS y HTML/XML. Con otro lenguaje, o sin él, el bloque se lee sin colores. La exportación HTML conserva los colores; el PDF, no.

Las **notas al pie** se escriben `texto[^1]` y, en cualquier otro sitio de la nota, `[^1]: La nota.`. En la lectura la llamada sale como superíndice y las notas, numeradas al final; pulsar la llamada lleva a su nota y la flecha **↩** vuelve. La exportación HTML conserva los superíndices y los saltos; el PDF, los superíndices y la lista.

Notekat no interpreta HTML: lo muestra escrito, dentro o fuera del código, y así sale también al exportar. Hay tres excepciones: `<u>texto</u>` subraya, `<br>` salta de línea (útil dentro de una tabla) y un comentario `<!-- … -->` en una línea propia no se ve en la lectura ni se exporta.

## Compartir una nota

El botón de compartir de la cabecera envía la nota abierta a otra aplicación. La misma opción está en el menú de cada nota (botón derecho, pulsación larga o el botón de opciones), para compartirla sin abrirla, y en la paleta de comandos.

| Dónde | Qué ofrece |
| --- | --- |
| Android, iOS, macOS y Windows | La hoja de compartir del sistema, con el **texto** de la nota o con un **archivo** Markdown, HTML, PDF u ODS. |
| Linux | **Copiar el texto** y **Enviar por correo**: Linux no tiene hoja de compartir. Para obtener un archivo, usa **Exportar a…**. |
| Web | Lo que admita el navegador: la hoja de compartir, con archivos o solo con texto, o las dos opciones de Linux. |

- El **texto** es el Markdown de la nota precedido de su título, salvo que la nota ya empiece por él. Los adjuntos no viajan: en su lugar queda su nombre.
- Los **archivos** los genera el plugin **Exportación de notas**, con los ajustes de **Opciones → Exportación**; sin él solo se comparte el texto. Si la nota tiene adjuntos, el archivo es un ZIP que los incluye, [como al exportar](#exportación).
- **Enviar por correo** abre un mensaje nuevo con el título como asunto y el texto en el cuerpo. Si la nota es demasiado larga para pasarla así, el texto se copia y el mensaje se abre vacío para pegarlo.

Compartir entrega una copia: la nota no cambia ni sale de la bóveda. Lo que haga con ella la aplicación elegida depende de esa aplicación.

## Modo sin distracciones

Actívalo con el botón de enfoque de la cabecera o **Ctrl/Cmd+Mayús+F** mientras tienes una nota abierta. La nota queda centrada y se ocultan navegación, columnas, pestañas, herramientas de formato y estadísticas. En la cabecera permanecen el estado de guardado, el selector de lectura/edición, **Salir** y los controles de ventana de escritorio.

**Esc**, **Salir** o el mismo atajo recuperan el ancho y la visibilidad anteriores de las columnas. La selección, el texto y el historial de deshacer se mantienen. La vista dividida muestra solo la edición mientras está activo y se recupera al salir, salvo que cambies explícitamente a lectura. El modo se activa para la sesión actual; al volver a abrir la aplicación se muestra la disposición habitual.

Puedes seguir usando los atajos de formato, búsqueda, guardado y apertura rápida. Con el buscador abierto, el primer **Esc** cierra la búsqueda y el siguiente sale del modo. El guardado automático y los avisos de error continúan activos. En móvil, **Salir** permanece accesible con el teclado abierto.

## Pestañas

Cada nota que se abre ocupa una pestaña en la cabecera; las nuevas se añaden al final. Al volver a una pestaña, la nota está donde la dejaste: el cursor, el desplazamiento y lo que se puede deshacer se conservan mientras la aplicación está abierta. Para cambiar una de sitio, arrástrala con el ratón. Con el dedo, mantenla pulsada hasta que se levante y llévala a su lugar; un gesto rápido solo desplaza la fila. Cada espacio conserva sus pestañas y su orden, y al volver a abrir la aplicación están como las dejaste. Se guardan en el dispositivo: no se sincronizan.

Una pestaña se cierra con su aspa, con el botón central del ratón o con **Ctrl/Cmd+W**. El botón derecho abre un menú con **Cerrar**, **Cerrar las demás** y **Cerrar las de la derecha**. **Ctrl/Cmd+Mayús+T** vuelve a abrir la última pestaña cerrada del espacio, y repitiéndolo, las anteriores; las cerradas se recuerdan mientras la aplicación está abierta. Los dos atajos están también en la paleta de comandos, porque en la web el navegador se los queda.

**Ctrl+Tab** y **Ctrl+Mayús+Tab** pasan a la pestaña siguiente o a la anterior, también en macOS. Además sirven **Ctrl+AvPág** y **Ctrl+RePág**; en macOS, **Cmd+Alt+→** y **Cmd+Alt+←**.

Lo que sigue, fijar, agrupar y la fila vertical, lo trae el plugin **Pestañas avanzadas** ([detalles](plugins.md#pestañas-avanzadas)). Sin él, la fila es la sencilla que se acaba de describir.

**Fijar pestaña**, en su menú, la deja delante de todas en forma compacta, sin aspa. **Cerrar las demás** y **Cerrar las de la derecha** no cierran las fijadas.

**Grupos**: el menú de una pestaña ofrece **Mover a grupo**, con los grupos existentes y **Nuevo grupo**. Cada grupo tiene nombre y uno de ocho colores, y se ve como una etiqueta delante de sus pestañas, que llevan una franja de ese color. Pulsar la etiqueta pliega el grupo: solo queda la etiqueta, salvo la pestaña a la vista. Con el botón derecho o una pulsación larga, la etiqueta ofrece **Editar**, **Plegar** o **Desplegar**, **Adelantar** y **Atrasar** el grupo, **Desagrupar** y **Cerrar grupo**. Arrastrar una pestaña la lleva al grupo en el que se suelta. Una pestaña que se reabre recupera su grupo o su fijación.

El módulo **Pestañas** reúne todo esto en una página: las pestañas de cada grupo, las fijadas y las sueltas, y la elección de la fila **horizontal**, en la cabecera, o **vertical**, en una columna lateral. Los grupos, las fijadas y la disposición se guardan en cada dispositivo y por espacio. Si una sincronización elimina una nota, la lleva a la papelera o a otro espacio, su pestaña se cierra.
## Vista dividida

**Dividir** muestra el texto a la izquierda y su lectura a la derecha en pantallas amplias. Las dos mitades se desplazan a la vez: al moverte por una, la otra va a la misma altura del documento. Como un título o una tabla no ocupan lo mismo escritos que leídos, se iguala la parte recorrida, de modo que el principio y el final siempre coinciden y el resto queda cerca.

## Ordenar y duplicar

El botón **Ordenar notas** del listado permite elegir última modificación, creación más reciente, título A–Z o título Z–A. La elección se conserva al cerrar la aplicación y respeta los filtros de carpeta, favoritas, etiquetas y búsqueda. Cambiar el orden mantiene las notas seleccionadas.

**Duplicar**, disponible en el menú de una nota o de la selección, crea copias independientes con títulos únicos, contenido, carpeta y favorita. La duplicación conserva los enlaces que ya contenían las notas. Para duplicar una nota de la papelera, primero restáurala.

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

## Conexiones y mapa

Los **enlaces entrantes** del panel de detalles muestran la frase de cada nota que enlaza a la abierta, con la mención resaltada; hasta tres por nota. Pulsar una abre esa nota justo en la mención.

**Menciones sin enlazar**, debajo, busca las notas del espacio que escriben el título de la abierta sin enlazarlo: como palabra suelta, sin distinguir mayúsculas ni tildes, y fuera de enlaces y de código. Empieza plegada, porque recorre todas las notas. **Enlazar** convierte esa mención en `[[Título]]`; si estaba escrita de otra forma, la conserva como texto del enlace (`[[Diario|diario]]`). Los títulos de menos de tres letras no se buscan.

### Enlaces a una sección

Al pulsarlo en la lectura o en la vista dividida, `[[Nota#Sección]]` abre la nota en ese encabezado; `[[#Sección]]` lleva a uno de la misma nota. La sección se reconoce sin mayúsculas, tildes ni marcas: `[[Nota#plan de accion]]` encuentra `## **Plan de acción**`. Si no la encuentra, la nota se abre al principio. Un título que lleva «#», como «C#», se sigue enlazando con `[[C#]]`. Al renombrar una nota, sus enlaces con sección cambian y conservan la sección; los enlaces a una sección cuentan como entrantes y en el mapa.

### Notas incrustadas

`![[Nota]]` en una línea propia muestra en la lectura el contenido de esa nota dentro de un recuadro, y `![[Nota#Sección]]`, solo esa sección, desde su encabezado hasta el siguiente de igual o mayor nivel. El recuadro sigue los cambios de la incrustada y su título la abre. Sus casillas se ven, pero se marcan en su nota. Una nota no se incrusta dentro de sí misma ni en un círculo (A dentro de B y B dentro de A): la segunda vez sale un aviso. Al exportar, el recuadro queda como un enlace a la nota.

**Ver alrededor en el mapa**, en el menú de la nota y en la paleta, muestra solo esa nota con las que enlaza y las que la enlazan. Con el botón derecho o una pulsación larga sobre otra nota del mapa, se centra en ella; **Ver el mapa completo** vuelve al espacio entero.

## Formato y deshacer

El menú **T** de la barra pone los títulos T1 a T6 o vuelve a texto normal, y muestra el nivel de la línea del cursor. El subrayado se escribe `<u>texto</u>` y el resaltado, el fondo amarillo de un rotulador, `==texto==` (botón **Resaltado** o **Ctrl/Cmd+Mayús+H**). **Quitar formato** limpia la selección o, sin ella, la línea. **Insertar** añade tablas, bloques de código, líneas divisorias, adjuntos, la fecha o la hora. Intro continúa la lista o la cita y, en un elemento vacío, la termina; Tab y Mayús+Tab cambian la sangría. Los atajos están en **Ayuda y atajos**; en la web, el navegador reserva algunos.

En pantallas estrechas la barra ocupa una sola línea, sin desplazarse: deshacer, rehacer y el menú **T** están siempre, después van las acciones más usadas (lista, enlace web, negrita, cursiva, tarea…) que quepan, y el resto está en **Más** (**⋯**), en el mismo orden que en la barra ancha. Con más anchura caben más botones; cuando caben todos, **Más** desaparece.

La barra de formato aplica listas, listas numeradas, tareas, citas y títulos a las líneas seleccionadas. Sin selección actúa sobre la línea del cursor. Volver a aplicar el mismo formato lo retira; negrita y cursiva también se pueden activar y quitar sin acumular marcadores. Los mismos formatos, y el tachado, están en el menú del botón derecho sobre el texto; en el móvil, en la barra que aparece al seleccionar.

Pegar una dirección web (`https://…`, `http://…` o `mailto:…`) sobre un texto seleccionado lo convierte en enlace, `[texto](dirección)`, con el cursor detrás. Sin selección, o si lo seleccionado ya es una dirección u ocupa varias líneas, se pega como siempre. Un **Deshacer** devuelve el texto anterior.

Un solo Intro pasa a la línea siguiente en la lectura y en lo exportado; una línea en blanco separa párrafos.

Los botones **Deshacer/Rehacer** trabajan con la nota abierta. Con el foco en el editor, **Ctrl/Cmd+Z** deshace y **Ctrl/Cmd+Mayús+Z** rehace; también se admite **Ctrl+Y**. Se agrupan las pulsaciones cercanas, mientras que una operación de formato o reemplazo queda separada. El historial conserva hasta 100 pasos durante la edición; se reinicia al cambiar de nota o recibir cambios externos. Para recuperar una nota de otra sesión, usa el [historial de versiones](#historial-de-versiones).

## Historial de versiones

En el menú **⋯** de una nota, **Historial** muestra hasta diez versiones anteriores de su contenido. Al elegir una se ven los cambios hasta la actual (− quitado, + añadido) o su texto completo. **Restaurar esta versión** sustituye el contenido y guarda el que había en el historial, así que también se puede deshacer. El título, la carpeta y la favorita no cambian.

Se anota una versión al empezar a escribir, tras cinco minutos de pausa, cada diez de escritura seguida, al desaparecer de golpe más de la mitad de un texto de 200 caracteres o más y antes de aplicar cambios recibidos al sincronizar. El historial es local: no se sincroniza ni se exporta. En escritorio y móvil está en `history/`, dentro de la bóveda; en web, en IndexedDB.

## Casillas, emoticonos y papelera

En la vista de lectura, pulsa una casilla `- [ ]` para marcarla o desmarcarla sin abrir el editor; el cambio se guarda y se puede deshacer al editar. El botón **Insertar emoticono** está en la barra de formato y en los diálogos de títulos, carpetas, espacios y tareas. El PDF exportado no incluye los emoticonos en color.

En la papelera, **Eliminar definitivamente** borra una nota o una selección con su historial, y **Vaciar papelera** todas las del espacio. No se puede deshacer.

## Espacios

Cada espacio es un proyecto independiente: sus notas, carpetas, etiquetas, tareas, enlaces `[[ ]]` y papelera no se mezclan con los demás. El selector está sobre la búsqueda y en Tareas. El espacio principal no se puede eliminar; al eliminar otro se elige entre pasar su contenido al principal o llevar las notas a su papelera y borrar las tareas. **Mover a otro espacio**, en el menú de cada nota y de cada carpeta, lleva algo de un proyecto a otro. Al elegir el espacio se despliega su árbol de carpetas para elegir dónde dejarlo; si no eliges ninguna, va a la raíz. Una carpeta llega con sus subcarpetas y sus notas; si en el destino ya hay una con ese nombre, se reúnen en ella. Si un título ya existe en el destino, la nota que llega recibe un número, y los enlaces `[[ ]]` de las notas que viajan juntas se actualizan a ese título nuevo. Las notas de esa carpeta que estén en la papelera se quedan en la papelera del espacio de origen. Los enlaces `[[ ]]` hacia lo que se ha ido dejan de resolverse, porque cada espacio enlaza solo sus notas.

El icono y el color se cambian desde el selector de espacios (**Cambiar icono** y **Color del espacio**) y se sincronizan. El color tiñe el icono del espacio en el selector y en **Mover a otro espacio**.

En Linux y en Windows instalado, **Opciones → Almacenamiento → Carpeta de cada espacio** permite guardar las notas, los adjuntos y el historial de un espacio en su propia carpeta; las tareas, las preferencias y los nombres siguen en la bóveda. Es un ajuste de cada equipo. Al elegir una carpeta las notas se mueven a ella; al volver con los demás, su copia se conserva. Una carpeta con otra bóveda no se abre como espacio: sus archivos se apartan en una subcarpeta. Si la carpeta no está disponible, el espacio y la sincronización se bloquean hasta que vuelva.

## Abrir la ubicación del archivo

**Abrir ubicación del archivo**, en el menú de cada nota y en la paleta de comandos, abre en el gestor de archivos la carpeta que contiene su `.md`, con el archivo seleccionado cuando el sistema lo permite. Está en Linux, Windows y macOS. Si el gestor de archivos o el aislamiento de la aplicación no permiten seleccionarlo, se abre la carpeta. No está en la web ni en el móvil.

## Editar las notas con otra aplicación

En escritorio y móvil cada nota es un archivo `.md` que se puede abrir con cualquier editor. Mientras Notekat está abierto vigila las carpetas de `notes/`, también las de los espacios con carpeta propia, y al volver a su ventana repasa todos los archivos, así que lo que se cambia fuera aparece sin reiniciar, también en la nota abierta. La versión que había queda en el [historial](#historial-de-versiones).

- **Cambios a la vez.** Si la nota tenía en Notekat cambios que aún no se habían guardado, se conservan las dos: la de Notekat sigue igual y la otra llega como «Título (cambio externo)». Un aviso lo indica.
- **Archivo borrado.** Su nota va a la papelera, de donde se recupera con su archivo. Si desaparecen todos a la vez, como al desconectar la unidad, no se toca nada.
- **Nombre y carpeta.** Los decide Notekat: renombrar o mover el archivo fuera no cambia el título ni la carpeta de la nota, y Notekat puede devolverlo a su sitio al guardarla. Un `title:` nuevo en la cabecera sí renombra la nota si no coincide con otra.
- **Cabecera.** Las líneas entre `---` del principio identifican la nota; conviene no tocar el `id:`. Si se borra la cabecera, todo el texto pasa a ser la nota y Notekat la vuelve a escribir.
- **Archivos nuevos.** Una nota copiada de otra bóveda de Notekat, con su cabecera, aparece en la lista. Un `.md` cualquiera sin cabecera no se incorpora solo: usa [Importar una carpeta](#importar-una-carpeta).

En la web las notas se guardan en el navegador y no hay archivos que editar.

## Importar una carpeta

**Importar carpeta**, en el menú de la columna de notas y en la paleta de comandos, trae una colección de notas Markdown, por ejemplo de Obsidian. En la web se elige un ZIP con la carpeta. Antes de importar, una vista previa enseña el destino, las notas, imágenes y carpetas nuevas, las notas que ya estaban, los títulos que se cambian (repetidos, o con `[`, `]` o `|`, que rompen los enlaces), los archivos convertidos a UTF-8 y los que se omiten y por qué. Las subcarpetas se conservan, las imágenes que usan las notas pasan a ser adjuntos y los enlaces relativos `[texto](otra.md)` se convierten en `[[Otra]]`. Los archivos originales no se modifican.

Si importas otra vez la misma carpeta en el mismo destino, solo entran las notas que han cambiado. Una nota que ya editaste en Notekat no se pisa: la nueva versión entra como copia. Todo entra en un solo paso: si los adjuntos no caben, no se importa nada.

## Copia de seguridad

**Opciones → Almacenamiento → Copia de seguridad** guarda la bóveda entera en un ZIP: notas, papelera, carpetas, espacios, tareas, proyectos, hitos, eventos, historial y adjuntos, con un manifiesto y sumas de comprobación. Las contraseñas, tokens y demás credenciales no se incluyen.

**Restaurar** comprueba antes el archivo y enseña lo que contiene. Una copia dañada o de una versión más reciente se rechaza sin tocar la bóveda. Restaurar **fusiona**: añade lo que solo está en la copia y, si algo está en las dos, recupera la versión de la copia; lo que solo existe en la bóveda actual no se borra. El texto que se sustituye queda en el historial de cada nota, así que se puede volver a él. Las preferencias siguen siendo las de este dispositivo.

## Tamaño y ancho del texto

**Opciones → Apariencia → Texto de las notas** ajusta cómo se ve el texto al leer y al escribir, sin cambiar el resto de la aplicación:

- **Tamaño**: del 80 % al 160 %, con una muestra. Se suma al tamaño de letra que ya pida el sistema. En la paleta de comandos están **Texto más grande**, **Texto más pequeño** y **Tamaño de texto normal**.
- **Ancho de la línea**: Estrecho, Normal, Ancho o Completo, que ocupa todo el espacio de la nota. Se mide en letras: al agrandar el texto, la línea se ensancha con él y caben las mismas palabras.
- **Letra al escribir**: de ancho fijo, que mantiene alineadas las tablas y las sangrías, o proporcional, la misma de la lectura.

Los tres ajustes se guardan con la bóveda.

## Colores del editor

Al editar, los encabezados, listas, código, enlaces, etiquetas, citas, negrita, cursiva y tachado se distinguen por su color o trazo. **Opciones → Apariencia → Colores del editor** permite elegir entre Vivo, Según el tema, Atardecer, Musgo, Sobrio o Sin color, con una muestra. Se adaptan al modo claro y oscuro y no dependen del tema de la aplicación, salvo Según el tema y Sobrio. Las notas de más de 200 000 caracteres se muestran sin color.

## Números de línea

El botón **#** de la barra del editor, o **Opciones → Apariencia**, muestra en el margen izquierdo el número de cada línea. Una línea que ocupa varios renglones lleva un solo número.

## Adjuntos

Abre el botón **Adjuntos** (clip) del editor y pulsa **Añadir archivos**. Puedes seleccionar varios archivos: se copian a la bóveda y se insertan en la posición del cursor. Las imágenes aparecen dentro de la nota; los demás archivos, como enlaces. No se modifica el original ni se depende de su ubicación después de importarlo.

También puedes **pegar una captura** con **Ctrl/Cmd+V**: si el portapapeles no tiene texto pero sí una imagen, se guarda como adjunto con el nombre «Captura» y la fecha, y se inserta en el cursor. Si hay texto, se pega el texto como siempre, aunque la aplicación de origen haya copiado también una imagen. Pegar otra vez la misma imagen reutiliza su copia. Sin texto en el portapapeles, el menú contextual ofrece **Pegar imagen**. En el escritorio puedes **soltar archivos** sobre la nota para adjuntarlos; soltados en la columna de notas, los Markdown se importan como notas nuevas y los demás (imágenes, PDF…) se adjuntan en una nota nueva, en la carpeta abierta, con el nombre del archivo si es uno solo. Los archivos que no son Markdown y vienen dentro de una carpeta soltada no se adjuntan: para eso está [Importar una carpeta](#importar-una-carpeta).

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

Solo se incluyen los archivos referenciados por las notas seleccionadas. La importación de notas Markdown sigue siendo de texto: un ZIP exportado no se importa automáticamente como bóveda. Para trasladar las notas con sus adjuntos entre instalaciones de Notekat, utiliza la sincronización.

### Reproducción en Linux

El reproductor utiliza [MediaKit](https://pub.dev/packages/media_kit). Linux necesita `libmpv` instalado; para compilar también se requieren sus cabeceras (`libmpv-dev` en Debian/Ubuntu o `mpv-devel` en Fedora). La biblioteca es un requisito para ejecutar el paquete Linux. Si un códec no está disponible, puedes guardar el adjunto para abrirlo con otra aplicación.

## Ejemplos con humor

La bienvenida se rellena con texto al estilo de Chiquito Ipsum, junto a textos redactados para Notekat. Se mantienen ejemplos funcionales de listas, tareas, citas, tablas, código y enlaces internos.

Para añadirlos a una bóveda existente, utiliza **Opciones → Almacenamiento → Añadir notas de ejemplo**. Se crean tres notas nuevas con títulos únicos y enlaces entre ellas. El contenido de los ejemplos está en castellano; el selector de idioma cambia los textos de la interfaz.
