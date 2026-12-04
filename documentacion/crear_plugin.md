# Guía para crear e integrar un plugin en Notekat

Esta guía explica cómo diseñar, implementar, integrar y probar un plugin en **Notekat**, siguiendo la arquitectura y convenciones del repositorio.

Los plugins de Notekat se compilan junto con la aplicación: no hay descarga ni ejecución dinámica de código externo. Esto permite mantener un comportamiento predecible, seguro y compatible con las seis plataformas soportadas (Linux, Windows, macOS, Android, iOS y web).

---

## Principios que debe cumplir todo plugin

- **Todo en castellano:** archivos, clases, métodos, comentarios y claves base de traducción en castellano (conservando únicamente los nombres exigidos por Dart, Flutter y cada plataforma).
- **Activación opcional y reversible:** el usuario debe poder activar o desactivar el plugin en **Opciones → Plugins**. Desactivarlo oculta sus acciones y paneles, pero **nunca borra datos** del usuario.
- **Lógica pura separada de la interfaz:** el núcleo del plugin en `lib/plugins/` debe poder probarse sin montar widgets ni depender de `BuildContext`.
- **Preferencias defensivas:** los ajustes se guardan en `ControladorBoveda.preferencias` con un prefijo propio y deben tolerar valores ausentes o inesperados sin lanzar excepciones.
- **Privacidad y seguridad:** sin telemetría ni conexiones externas no solicitadas. Nunca guardar contraseñas ni tokens dentro de `ControladorBoveda.preferencias` ni en la bóveda sincronizada; si el plugin requiere secretos locales, debe usar `AlmacenSecreto` (`lib/sincronizacion/almacen_secreto.dart`).
- **Multiplataforma real:** no importar `dart:io` en código compartido con web. Si un plugin necesita acceso nativo al sistema de archivos o APIs de plataforma, usar importaciones condicionales (`if (dart.library.js_interop)`), como en `lib/datos/fabrica_repositorio.dart` o `lib/sincronizacion/transporte_carpeta.dart`.
- **Sistema de diseño común:** en la interfaz usar siempre `TemaAplicacion` (`tituloPagina`, `tituloApartado`, `etiquetaSeccion`, `sidebar`, `tenue`, `exito`), `Theme.of(context).colorScheme` y los componentes de `lib/interfaz/componentes/elementos_comunes.dart` (`EstadoVacio`, `mostrarAviso`, `Tecla`). No introducir colores `0xFF…` fijos.

---

## Mapa de archivos implicados

Notekat incluye cinco plugins integrados en `RegistroPlugins` (`lib/plugins/registro_plugins.dart`) como referencia real:

- **Sincronización:** `lib/plugins/plugin_sincronizacion.dart`, `lib/sincronizacion/` y `lib/interfaz/modulos/panel_sincronizacion.dart`.
- **Exportación de notas:** `lib/plugins/plugin_exportacion.dart`, `lib/plugins/ajustes_exportacion.dart` y `lib/interfaz/modulos/panel_exportacion.dart`.
- **Casillas Markdown:** `lib/plugins/plugin_casillas.dart`, `lib/plugins/ajustes_casillas.dart`, `lib/interfaz/modulos/panel_casillas.dart` y `lib/interfaz/modulos/panel_ajustes_casillas.dart`.
- **Calendario y Google Calendar:** `lib/plugins/plugin_calendario.dart`, `lib/plugins/ajustes_calendario.dart`, `lib/sincronizacion/transporte_google_calendar.dart`, `lib/sincronizacion/servicio_calendario.dart`, `lib/sincronizacion/gestor_calendario.dart`, `lib/interfaz/modulos/panel_calendario.dart` y `lib/interfaz/modulos/panel_ajustes_calendario.dart`.

- **Tareas avanzadas:** `lib/plugins/plugin_planificacion.dart`, `lib/plugins/ajustes_planificacion.dart`, `lib/plugins/planificacion/` (cálculo puro), `lib/dominio/proyecto.dart` y `lib/interfaz/modulos/planificacion/`.
- **Pestañas avanzadas:** `lib/plugins/plugin_pestanas.dart`, `lib/dominio/grupo_pestanas.dart`, `lib/interfaz/componentes/grupos_pestanas.dart` y `lib/interfaz/modulos/panel_pestanas.dart`. La fila sencilla (`lib/interfaz/componentes/pestanas_notas.dart`) y la sesión de pestañas son del núcleo; el controlador oculta la organización mientras el plugin está desactivado, sin borrarla.

Cada plugin integrado tiene su ficha en `recursos/plugins/<identificador>.xml`, con el mismo nombre y descripción que la clase. Sube su `version` al cambiarlo. `PluginNotekat.ajustesExportables` indica qué preferencias acompañan al paquete al exportarlo.

Al añadir un nuevo plugin (por ejemplo, `estadisticas` o uno similar a `casillas`), tocarás estas piezas:

| Archivo | Responsabilidad |
| --- | --- |
| `lib/plugins/plugin_notekat.dart` | Contrato base `PluginNotekat` que extienden todos los plugins. |
| `lib/plugins/plugin_<nombre>.dart` | Subclase de `PluginNotekat` con metadatos, estado por defecto y lógica pura. |
| `lib/plugins/ajustes_<nombre>.dart` | *(Opcional)* Modelo inmutable de ajustes, `predeterminados` y fábrica `desde()` defensiva. |
| `lib/plugins/registro_plugins.dart` | Registro central `RegistroPlugins.integrados` (genera automáticamente su tarjeta en **Opciones → Plugins**). |
| `lib/aplicacion/controlador_boveda.dart` | Consulta de estado vía `pluginHabilitado(id)` y, si conviene, getter específico `<nombre>Habilitado`. |
| `lib/interfaz/modulos/panel_<nombre>.dart` | *(Opcional)* Panel de configuración y/o vista propia del plugin. |
| `lib/interfaz/modulos/panel_opciones.dart` | *(Si `tieneAjustes == true`)* Sección en `_secciones` y rama en `build` (la visibilidad en `_visibles` ya se resuelve automáticamente con `RegistroPlugins`). |
| `lib/interfaz/pantalla_espacio.dart` *(u otro punto de UI)* | Conexión de acciones contextuales, módulo, vista en inspector o sintaxis Markdown. |
| `recursos/idiomas/{es,en,fr,de,pt}.xml` | Todas las cadenas visibles al usuario con paridad exacta en los cinco idiomas. |
| `test/<nombre>_test.dart` | Pruebas unitarias de la lógica y pruebas de widget de su integración. |

---

## Paso a paso: crear e integrar un plugin

A modo de referencia concreta se toma el diseño de `PluginCasillas` (`lib/plugins/plugin_casillas.dart`).

### Paso 1 · Extender `PluginNotekat` y separar la lógica pura

El contrato base vive en `lib/plugins/plugin_notekat.dart`:

```dart
abstract class PluginNotekat {
  const PluginNotekat();

  String get identificador;
  String get nombre;
  String get descripcion;
  String get ayudaActivacion => '';
  String get clavePreferencia => 'plugin_$identificador';
  bool get tieneAjustes => false;
  String get tituloAjustes => nombre;

  bool estaHabilitado(Map<String, dynamic> preferencias) =>
      preferencias[clavePreferencia] as bool? ?? false;
}
```

Crea `lib/plugins/plugin_<nombre>.dart` extendiendo `PluginNotekat` y manteniendo la lógica libre de dependencias de interfaz (`BuildContext`, widgets). Consulta `lib/plugins/plugin_casillas.dart` como ejemplo completo con escaneo de Markdown, omisión de bloques de código y actualización por desplazamiento.

> **Consejo:** si el plugin analiza Markdown, recuerda ignorar bloques de código cercados (`` ``` `` / `~~~`) y notas eliminadas (`nota.eliminada`).

### Paso 2 · Definir ajustes opcionales (si los necesita)

Sigue el patrón de `lib/plugins/ajustes_exportacion.dart` o `lib/plugins/ajustes_casillas.dart`: usa un prefijo corto para las claves en `preferencias` (por ejemplo `cas_`), expón un mapa `predeterminados` para poder restablecer y valida tipos al leer:

```dart
class AjustesCasillas {
  const AjustesCasillas({
    this.mostrarCompletadas = false,
    this.agruparPorNota = true,
  });

  final bool mostrarCompletadas;
  final bool agruparPorNota;

  static const predeterminados = <String, Object>{
    'cas_completadas': false,
    'cas_agrupar': true,
  };

  factory AjustesCasillas.desde(Map<String, dynamic> preferencias) {
    bool bandera(String clave) {
      final valor = preferencias[clave];
      return valor is bool ? valor : predeterminados[clave] as bool;
    }

    return AjustesCasillas(
      mostrarCompletadas: bandera('cas_completadas'),
      agruparPorNota: bandera('cas_agrupar'),
    );
  }
}
```

Todas las preferencias guardadas mediante `controlador.configurar(clave, valor)` son locales al dispositivo (no se sincronizan entre dispositivos). Usa siempre tipos serializables a JSON (`bool`, `int`, `double`, `String`, `List`, `Map`).

### Paso 3 · Registrar el plugin en `RegistroPlugins` y `ControladorBoveda`

1. Añade una instancia `static const` en `lib/plugins/registro_plugins.dart` e inclúyela en `RegistroPlugins.integrados`.
   - `PanelPlugins` recorre `RegistroPlugins.integrados`, así que la tarjeta con `Key('activar-plugin-<id>')`, su texto de ayuda y el botón `Key('configurar-<id>')` (si `tieneAjustes` es `true`) aparecen automáticamente.
2. Si necesitas una lectura cómoda desde la interfaz, añade un getter en `lib/aplicacion/controlador_boveda.dart` delegando en `RegistroPlugins`:

```dart
bool get casillasHabilitadas =>
    RegistroPlugins.casillas.estaHabilitado(_preferencias);
```

Por defecto `PluginNotekat.estaHabilitado` devuelve `false` (recomendado para plugins especializados o con impacto visual/de red). Sobrescríbelo solo si la capacidad debe venir activa de fábrica (como `PluginExportacion`) o si requiere compatibilidad retroactiva (como `PluginSincronizacion`).

### Paso 4 · Añadir su sección de ajustes en `PanelOpciones` (si `tieneAjustes == true`)

1. Crea `lib/interfaz/modulos/panel_ajustes_<nombre>.dart` siguiendo el estilo de `panel_exportacion.dart` o `panel_ajustes_casillas.dart` (título con `TemaAplicacion.tituloPagina`, controles `SwitchListTile`/`ChoiceChip` y botón **Restablecer**).
2. En `lib/interfaz/modulos/panel_opciones.dart`:
   - Registra su entrada en `_secciones` **antes** de `'acerca'` (que siempre permanece al final).
   - Añade su rama en el `switch (seccion)` dentro de `build`.
   - No necesitas tocar `_visibles`: `PanelOpciones` consulta automáticamente `RegistroPlugins.porId(clave)` y oculta la sección cuando el plugin está desactivado.

### Paso 5 · Conectar el plugin en los puntos de extensión de la interfaz

Según lo que haga tu plugin, intégralo en el punto adecuado comprobando **siempre** `c.<nombre>Habilitado`:

| Tipo de capacidad | Punto de integración habitual |
| --- | --- |
| Acción sobre una o varias notas | `PantallaEspacio._accionesNotas` (`lib/interfaz/pantalla_espacio.dart`). Resuelve las notas por ID al ejecutarse para leer el contenido vigente. |
| Acción sobre carpetas o columna | `PantallaEspacio._accionesCarpeta` / `_accionesColumna`. |
| Módulo o vista completa nueva | `PantallaEspacio._barraLateral`, `_navegacionMovil`, `_nombresModulos` y `_panelModulo`. |
| Panel contextual de la nota abierta | `InspectorNota` (`lib/interfaz/componentes/inspector_nota.dart`). |
| Pie o indicador en la columna lateral | `PanelBoveda` (`lib/interfaz/componentes/panel_boveda.dart`), como hace `PieSincronizacion`. |
| Sintaxis o bloque Markdown en lectura | `EditorNota._vistaPrevia` (`blockSyntaxes`, `inlineSyntaxes`, `builders` en `MarkdownBody`). |
| Atajo de teclado global | `CallbackShortcuts` en `PantallaEspacio.build`, documentándolo también en la ayuda (`ayuda_contenido`). |

**Reglas importantes de integración:**

- Si el plugin ejecuta operaciones de archivo o red, bloquea reentradas (`_operacionArchivo` u `_ocupado`), protege `if (!mounted) return;` tras cada `await` y comunica errores con `mostrarAviso(context, ...)`.
- Si añade vistas o diálogos, comprueba su comportamiento tanto en escritorio amplio (`>= 900 px`) como en móvil estrecho (`< 700 px`) y con el teclado abierto.
- No modifiques la nota abierta si `nota.eliminada == true` (papelera en solo lectura).

### Paso 6 · Traducir los cinco catálogos XML

Todo texto visible debe pasar por `t('Clave en castellano')` (con marcadores `{nombre}` si interpola valores, nunca concatenaciones rígidas que rompan el orden en otros idiomas).

Añade exactamente las mismas claves nuevas en los cinco archivos:

- `recursos/idiomas/es.xml`
- `recursos/idiomas/en.xml`
- `recursos/idiomas/fr.xml`
- `recursos/idiomas/de.xml`
- `recursos/idiomas/pt.xml`

Requisitos verificados automáticamente por `herramientas/verificar_proyecto.py`:

1. **Mismo conjunto exacto de claves** en los cinco archivos.
2. **Sin claves duplicadas** ni textos vacíos.
3. **Mismos marcadores `{...}`** en la clave y en la traducción de cada idioma (pueden cambiar de orden para sonar naturales).
4. **No eliminar claves existentes** salvo necesidad justificada: las traducciones personalizadas de los usuarios se completan a partir del catálogo base.

### Paso 7 · Escribir pruebas

Añade un archivo `test/<nombre>_test.dart` con cobertura mínima de:

1. **Pruebas unitarias de lógica pura:** casos normales, casos límite (notas vacías, notas en papelera, bloques de código, caracteres especiales / UTF-8) y lectura defensiva de `Ajustes<Nombre>.desde(...)` con tipos corruptos.
2. **Pruebas de interfaz:** usar `RepositorioMemoria` (`test/soporte/repositorio_memoria.dart`) y `AplicacionNotekat` para comprobar que:
   - Al activar el plugin en **Opciones → Plugins**, aparecen sus acciones/paneles.
   - Al desactivarlo, desaparecen y los datos del usuario siguen intactos.
   - Funciona tanto en ancho de escritorio como en vista móvil.

Ejemplo mínimo de estructura de prueba:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/plugins/plugin_casillas.dart';

void main() {
  test('Extrae solo casillas pendientes fuera de bloques de código', () {
    final nota = Nota(
      id: 'n1',
      titulo: 'Plan',
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
      contenido: '- [ ] Pendiente\n- [x] Hecha\n```\n- [ ] Ejemplo\n```',
    );
    final resultado = PluginCasillas().extraer([nota]);
    expect(resultado.map((c) => c.texto), ['Pendiente']);
  });
}
```

---

## Comprobación antes de subir a Git

Ejecuta siempre la batería completa del proyecto antes de hacer commit o abrir una Pull Request:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
python3 herramientas/verificar_proyecto.py
flutter test
```

Si tu plugin añade dependencias en `pubspec.yaml`, comprueba también que compilen y funcionen en web y en las plataformas nativas (en Linux revisa si requiere bibliotecas del sistema en `herramientas/empaquetar.py` y `.github/workflows/compilar.yml`), y actualiza:

- `documentacion/plugins.md` (uso del nuevo plugin para usuarios).
- `CAMBIOS.md` (cuando se prepare la siguiente versión).

---

## Paquetes importables

Quien no compila Notekat puede compartir contenido en un ZIP con `plugin.xml` y los archivos que menciona (UTF-8, `.md`, `.txt` o `.xml`):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<plugin formato="1" id="actas-de-reunion" version="1.0.0" tipo="contenido">
  <nombre>Actas de reunión</nombre>
  <nombre idioma="en">Meeting minutes</nombre>
  <descripcion>Plantillas para reuniones.</descripcion>
  <autor>Nombre del autor</autor>
  <web>https://example.org</web>
  <licencia>CC BY 4.0</licencia>
  <novedades>Primera versión.</novedades>
  <notekat minima="0.7.0"/>
  <contenido>
    <modulo id="actas" icono="empresa" etiqueta="acta" carpeta="Reuniones/Actas" plantilla="plantillas/acta.md">
      <titulo>Actas</titulo>
      <titulo idioma="en">Minutes</titulo>
      <descripcion>Las actas de todas las reuniones.</descripcion>
    </modulo>
    <plantilla archivo="plantillas/acta.md">
      <titulo>Acta</titulo>
      <descripcion>Asistentes, acuerdos y tareas.</descripcion>
    </plantilla>
    <fragmento archivo="fragmentos/firma.md"><titulo>Firma</titulo></fragmento>
    <proyecto archivo="proyectos/lanzamiento.xml"><titulo>Lanzamiento</titulo></proyecto>
  </contenido>
</plugin>
```

- Obligatorios: `formato`, `id` (minúsculas, números y guiones), `version` (`1.0.0`), `nombre`, `autor` y al menos un contenido: un módulo, una plantilla, un fragmento o un proyecto tipo.
- Plantillas y fragmentos pueden usar `{{fecha}}`, `{{hora}}` y `{{titulo}}`.
- `notekat minima` indica la primera versión capaz de leer el paquete: `0.7.0` si declara módulos, `0.5.0` si no. Una versión anterior lo rechaza y pide actualizar.
- Límites: 512 KB comprimido, 256 KB de texto y 100 archivos. Se rechazan las entidades XML y las rutas que salgan del paquete; lo que la ficha no menciona no se guarda.
- El identificador de un plugin integrado está reservado. El autor es una declaración: los paquetes no van firmados.

### Módulos

Un `<modulo>` añade una entrada a la barra lateral. No lleva código: describe qué notas reúne y con qué plantilla se crean las nuevas.

| Atributo | Obligatorio | Significado |
| --- | --- | --- |
| `id` | Sí | Minúsculas, números y guiones, de 2 a 50 caracteres. Único dentro del plugin. |
| `etiqueta` | Uno de los dos | Sin espacios, con o sin `#`. Reúne las notas que la llevan y las de las etiquetas que cuelgan de ella (`acta/2026`). |
| `carpeta` | Uno de los dos | Ruta con `/`, sin espacios sobrantes. Reúne sus notas y las de sus subcarpetas; las notas nuevas se crean en ella, y la carpeta se crea si falta. |
| `plantilla` | No | Archivo del paquete con el que empieza cada nota nueva. Puede ser el mismo de una `<plantilla>`. |
| `icono` | No | Una de estas claves: `espacio`, `casa`, `trabajo`, `persona`, `familia`, `estudios`, `libro`, `codigo`, `terminal`, `ciencia`, `idea`, `proyecto`, `empresa`, `dinero`, `compras`, `salud`, `deporte`, `cocina`, `viajes`, `mapa`, `musica`, `arte`, `fotos`, `cine`, `juegos`, `naturaleza`, `mascotas`, `coche`, `herramientas`, `calendario`, `archivo`, `privado`. Sin icono, o con una clave desconocida, se usa el de los plugins. |

- Dentro van `<titulo>` (obligatorio, hasta 40 caracteres) y `<descripcion>` (opcional), cada uno con las traducciones que se quieran en `idioma="en"`, `"fr"`, `"de"`, `"pt"`…
- Con `etiqueta` y `carpeta` a la vez, el módulo reúne las notas que cumplan cualquiera de las dos. Ninguna distingue mayúsculas.
- Si solo hay `etiqueta` y la plantilla no la contiene, Notekat la añade a cada nota nueva.
- Un plugin admite hasta 8 módulos y puede no llevar nada más. **Crear plugin** genera uno; para varios, edita `plugin.xml` a mano.

En el código, `ModuloPlugin` (`lib/plugins/paquetes/manifiesto_plugin.dart`) guarda la declaración y decide qué notas reúne, `ControladorBoveda.crearNotaDeModulo` crea las nuevas y `PanelModuloPlugin` (`lib/interfaz/modulos/panel_modulo_plugin.dart`) es la pantalla.

### Proyectos tipo

Un proyecto tipo cuenta los días desde su comienzo:

```xml
<proyecto nombre="Lanzamiento" color="2">
  <hito id="h1" titulo="Publicación" dia="20"/>
  <tarea id="t1" titulo="Diseño" inicio="0" fin="4" prioridad="alta" horas="16"/>
  <tarea id="t2" titulo="Desarrollo" depende="t1" hito="h1">
    <tarea id="t3" titulo="Plantillas" inicio="5" fin="9"/>
  </tarea>
</proyecto>
```

---

## Evolución prevista de la arquitectura

`RegistroPlugins` ya centraliza la lista de plugins, su estado y su presencia en **Opciones → Plugins** y **Opciones**. Como evolución futura, `PluginNotekat` podrá incorporar descriptores declarativos adicionales (acciones contextuales de nota/selección, bloques/sintaxis Markdown y paneles en el inspector) para reducir aún más el acoplamiento con `PantallaEspacio` y `EditorNota`.
