## Novedades de la 0.9.2

> **Si vienes de la 0.9.0 o anterior, actualiza Notekat en todos tus dispositivos antes de sincronizar.** La 0.9.1 cambió el formato de la copia sincronizada y el de la bóveda: después, la 0.9.0 avisa de que no puede abrirlas en lugar de modificarlas. Conviene hacer antes una **Copia de seguridad completa** (**Opciones → Almacenamiento**).

- **La sincronización se ve trabajar**: el icono del pie late y el del botón gira, el texto dice en qué paso va (comprobando, recibiendo o enviando cambios) y al acabar el icono entra con un destello verde, o rojo si ha fallado.
- **Sin conexión ya no parece un error**: si una sincronización automática no llega al destino, el pie lo dice en gris, «Sin conexión · se reintentará», y lo vuelve a intentar solo.
- **Compartir varias notas a la vez**: con varias seleccionadas, su menú ofrece **Compartir** con el texto de todas o un archivo, igual que con una.
- **Soltar imágenes, PDF u otros archivos en la columna de notas** los adjunta en una nota nueva.
- **Carpetas y espacios con color**, desde su menú, y **líneas en el árbol** que unen cada carpeta con lo que contiene.
- Al sincronizar a mano se reponen los archivos que falten en la copia sincronizada, si este dispositivo los tiene.
- Marcar casillas en notas con cientos de ellas y los números de línea en notas de miles de líneas ya no se atascan.

### De la 0.9.1

- **Sincronización que solo envía lo que cambia**: cada nota y cada adjunto viajan aparte. Editar una nota de una bóveda grande ya no vuelve a subirla entera, y los adjuntos se suben una sola vez. En WebDAV, Google Drive y Carpeta / NAS.
- **Notas con nombre legible en disco**: `notes/<espacio>/<carpeta>/<título>.md`, con el árbol de carpetas. Las bóvedas existentes se ordenan solas, sin perder nada.
- **Escribir es más fluido**: la pantalla ya no se reconstruye entera en cada pulsación, y en web cada nota se guarda por separado.
- **El árbol muestra la nota abierta** y los resultados de búsqueda dicen en qué carpeta está cada una.
- **Pestañas avanzadas** pasa a ser un plugin; quien ya usaba grupos o fijadas lo encuentra activado.
- En pantallas estrechas, la barra de formato cabe en una línea, con el resto en **Más**.
- Web: lo que se escribe en una pestaña que pierde el control ya no se pierde.

De la 0.9.0: grupos y fijado de pestañas, copia de seguridad completa, resolución de conflictos, importación de carpetas y PDF con imágenes.

Si vienes de la 0.4.x o anterior, esas versiones tampoco sincronizan las tareas ni conservan los proyectos y los hitos. Si vienes de la 0.2.8 o anterior, lee antes [los avisos de la 0.3.0](https://github.com/Aleixenandros/notekat/releases/tag/v0.3.0): no recoge las notas anteriores.

[Instalación](https://github.com/Aleixenandros/notekat/blob/main/documentacion/instalacion.md) · [Historial de cambios](https://github.com/Aleixenandros/notekat/blob/main/CAMBIOS.md)
