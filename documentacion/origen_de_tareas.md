# Conectar tu programa con Tareas avanzadas

Notekat puede enseñar el tablero de tu programa, mover sus tarjetas, cambiar sus tareas y comentarlas si este ofrece una API con el formato de esta página. **Tu API dice qué estados hay y en cuál está cada tarea; Notekat solo los pinta.** Un tablero puede tener tres estados y otro, siete. También dice qué se puede hacer: lo que no ofrezca, no aparece.

Para añadirlo: **Tareas → Nuevo → Añadir origen de datos**, y en **Dirección** la de tu tablero, por ejemplo `https://ejemplo.es/api/tareas`. Con solo la del sitio (`https://ejemplo.es`), Notekat lo busca en `/api/tareas`.

## Lo que hay que ofrecer

| Petición | Para qué |
| --- | --- |
| `GET {dirección}` | Leer el tablero entero |
| `PATCH {dirección}/{id de la tarea}` | Cambiar una tarea de estado o [de datos](#cambiar-los-datos-de-una-tarea). No hace falta si el tablero es de solo consulta |
| `GET {dirección}/{id de la tarea}` | Opcional. [La ficha](#la-ficha-comentarios-y-adjuntos), con sus comentarios y adjuntos |
| `POST {dirección}/{id de la tarea}/comentarios` | Opcional. [Escribir un comentario](#escribir-un-comentario) |

- El usuario y la contraseña van en cada petición, en la cabecera `Authorization` (HTTP Basic).
- La dirección tiene que ser `https://`, sin parámetros (`?…`). Solo se admite `http://` en el propio equipo (`localhost`), para hacer pruebas.
- Las respuestas son JSON en UTF-8. Notekat no sigue redirecciones.
- Para usarlo desde la versión web de Notekat, tu servidor debe permitir CORS: `GET`, `PATCH` y, si admite comentarios, `POST`, con las cabeceras `Authorization` y `Content-Type`.

## El tablero

```json
{
  "tablero": { "nombre": "Obras del local" },
  "puede_modificar": true,
  "campos_editables": ["responsable", "prioridad", "fecha_limite"],
  "personas": [{ "id": "7", "nombre": "María" }],
  "detalle": true,
  "puede_comentar": true,
  "columnas": [
    { "id": "nueva", "nombre": "Por empezar", "tipo": "inicial" },
    { "id": "obra", "nombre": "En obras", "tipo": "en_curso" },
    { "id": "lista", "nombre": "Terminada", "tipo": "completado" }
  ],
  "tareas": [
    { "id": "1", "titulo": "Pintar la fachada", "columna": "nueva" },
    {
      "id": "2",
      "titulo": "Cambiar la puerta",
      "columna": "obra",
      "descripcion": "La medida está en el plano.",
      "prioridad": "alta",
      "fecha_limite": "2027-02-10",
      "responsable": "María",
      "responsable_id": "7",
      "grupo": "Planta baja",
      "etiquetas": ["carpintería"],
      "subtareas": [{ "titulo": "Pedir presupuesto", "hecha": true }]
    }
  ]
}
```

| Campo | Obligatorio | Qué es |
| --- | --- | --- |
| `tablero.nombre` | Sí | El nombre que se ve sobre el tablero |
| `puede_modificar` | No | `true` si esa cuenta puede mover tarjetas. Si falta, solo se consulta |
| `columnas` | Sí | Los estados, en el orden en que deben verse. Al menos uno |
| `tareas` | Sí | Todas las tareas, en el orden en que deben verse. Puede ir vacía: `[]` |
| `campos_editables` | No | Lo que esa cuenta puede [cambiar en una tarea](#cambiar-los-datos-de-una-tarea), además de moverla. Si falta, nada |
| `personas` | No | A quién se puede asignar: lista de `{ "id": "…", "nombre": "…", "grupo": "…" }`. `grupo` es opcional |
| `prioridades` | No | Las que admite tu programa, por ejemplo `["baja", "media", "alta"]`. Si falta, las cuatro y también ninguna |
| `detalle` | No | `true` si cada tarea tiene [su ficha](#la-ficha-comentarios-y-adjuntos) |
| `puede_comentar` | No | `true` si esa cuenta puede [escribir comentarios](#escribir-un-comentario). Necesita `detalle` |

Los campos que no aparecen en esta página se ignoran, así que puedes devolver más datos.

## Los estados: `columnas`

Cada columna es un estado. Vienen todas, también las que no tengan tareas.

| Campo | Obligatorio | Qué es |
| --- | --- | --- |
| `id` | Sí | Con lo que la tarea dice en qué estado está. No se ve |
| `nombre` | Sí | El título de la columna, tal como se escribe |
| `tipo` | No | El icono y el color con que se pinta |

| `tipo` | Para |
| --- | --- |
| `inicial` | Lo que aún no se ha empezado |
| `en_curso` | Lo que se está haciendo |
| `en_revision` | Lo que espera un visto bueno |
| `bloqueado` | Lo que está parado |
| `completado` | Lo que ya está. Su fecha límite deja de marcarse como vencida |

Varias columnas pueden tener el mismo `tipo`. Si falta o no es uno de estos, cuenta el sitio: la primera es la inicial, la última la completada y las demás, en curso. Un tablero de más estados se describe igual:

```json
"columnas": [
  { "id": "ideas", "nombre": "Ideas", "tipo": "inicial" },
  { "id": "pendiente", "nombre": "Por hacer", "tipo": "inicial" },
  { "id": "haciendo", "nombre": "Haciendo", "tipo": "en_curso" },
  { "id": "espera", "nombre": "Esperando al proveedor", "tipo": "bloqueado" },
  { "id": "revisar", "nombre": "Por revisar", "tipo": "en_revision" },
  { "id": "hecho", "nombre": "Hecho", "tipo": "completado" }
]
```

## Las tareas

| Campo | Obligatorio | Qué es |
| --- | --- | --- |
| `id` | Sí | Texto o número, único en el tablero |
| `titulo` | Sí | |
| `columna` | Sí | El `id` de una de las `columnas` |
| `descripcion` | No | Texto sin formato |
| `prioridad` | No | `baja`, `media`, `alta` o `urgente` |
| `fecha_limite` | No | `AAAA-MM-DD` |
| `responsable` | No | El nombre de la persona |
| `responsable_id` | No | Su `id` en `personas`. Hace falta para poder asignar |
| `grupo` | No | De quién o de qué es la tarea. Con más de uno, Notekat permite filtrar por él |
| `etiquetas` | No | Lista de textos |
| `subtareas` | No | Lista de `{ "titulo": "…", "hecha": true }`. Cada una puede llevar su `id` |
| `total_comentarios`, `total_adjuntos` | No | Números que se enseñan en la tarjeta |
| `creador` | No | El nombre de quien la creó |
| `creada`, `actualizada` | No | Fecha y hora, como `2027-01-12T09:30:00+01:00` |
| `enlace` | No | La página de la tarea en tu programa, completa. Notekat ofrece abrirla |
| `version` | No | Texto o número que cambia cada vez que cambia la tarea. Evita [pisar lo de otra persona](#cambiar-los-datos-de-una-tarea) |

Un campo opcional puede faltar o ser `null`.

## Cambiar de estado

Al mover la tarjeta 2 de «En obras» a «Terminada», Notekat envía `PATCH {dirección}/2`:

```json
{ "columna": "lista", "desde": "obra" }
```

Contesta con código 200 y la tarea como ha quedado, con los mismos campos que en el tablero:

```json
{ "tarea": { "id": "2", "titulo": "Cambiar la puerta", "columna": "lista" } }
```

`desde` es el estado en que la veía quien la mueve. Si otra persona ya la ha cambiado, no la muevas: contesta 409 con ese mismo cuerpo y la tarea como está ahora. Notekat la deja donde está y avisa.

## Cambiar los datos de una tarea

`campos_editables` lleva los que quieras de esta lista. Notekat solo deja cambiar esos.

| En `campos_editables` | Qué envía Notekat |
| --- | --- |
| `titulo` | `"titulo": "…"`, nunca vacío |
| `descripcion` | `"descripcion": "…"`, que puede quedar vacía |
| `prioridad` | `"prioridad": "alta"`, o `null` para quitarla |
| `fecha_limite` | `"fecha_limite": "2027-02-10"`, o `null` para quitarla |
| `responsable` | `"responsable_id": "7"`, o `null` para dejarla sin nadie. Necesita `personas` |
| `etiquetas` | `"etiquetas": ["…"]`, la lista entera |
| `subtareas` | `"subtareas": [{ "id": "…", "titulo": "…", "hecha": true }]`, la lista entera y en su orden. Las nuevas van sin `id`; las que falten se han quitado |

Va en un `PATCH {dirección}/{id}` **solo con lo que cambia**. Al asignar la tarea 2 a María:

```json
{ "responsable_id": "7", "version": "2027-01-12T09:30:00+01:00" }
```

Contesta igual que al moverla: código 200 y la tarea como ha quedado. Los `id` vuelven siempre como texto.

`version` solo va si la tarea la traía, tal como la mandaste. Si ya no es la vigente, no apliques el cambio: contesta 409 con `{ "tarea": {…} }` como está ahora. Sin `version`, gana el último que guarda.

## La ficha: comentarios y adjuntos

Con `"detalle": true`, Notekat pide `GET {dirección}/{id}` al abrir una tarjeta:

```json
{
  "tarea": { "id": "2", "titulo": "Cambiar la puerta", "columna": "obra" },
  "comentarios": [
    { "autor": "María", "fecha": "2027-01-12T09:30:00+01:00", "texto": "Llega el jueves." }
  ],
  "adjuntos": [
    { "nombre": "plano.pdf", "direccion": "https://ejemplo.es/archivos/plano.pdf", "tamano": 240000 }
  ]
}
```

| Campo | Obligatorio | Qué es |
| --- | --- | --- |
| `tarea` | Sí | La tarea, con los mismos campos que en el tablero |
| `comentarios` | No | En el orden en que deben verse. Solo `texto` es obligatorio, y va sin formato. Si no hay ninguno, `[]`; si tu programa no tiene comentarios, no lo mandes |
| `adjuntos` | No | Solo `nombre` es obligatorio. `direccion` se abre en el navegador, sin la contraseña de Notekat; `tamano` va en bytes |
| `personas` | No | A quién se puede asignar **esta** tarea, si no son las del tablero |

### Escribir un comentario

Con `"puede_comentar": true`, Notekat envía `POST {dirección}/{id}/comentarios`:

```json
{ "texto": "Ya está medida." }
```

El autor es la cuenta con la que se entra. Contesta con código 201, sin cuerpo o con un objeto JSON. Notekat vuelve a pedir la ficha para enseñarlo.

## Errores

| Código | Qué entiende Notekat |
| --- | --- |
| 401 | Usuario o contraseña incorrectos: los vuelve a pedir |
| 403 | La cuenta no tiene permiso |
| 404 | Al mover o cambiar una tarea, que ya no existe: la quita del tablero |
| 409 | Otra persona la había movido o cambiado antes |
| 422 | Ese cambio o ese comentario no se admite. Si mandas `{ "message": "…" }`, se enseña ese texto |
| 429 | Demasiados intentos: pide esperar |
| 500 o más | No se ha podido conectar |

Si la respuesta no cumple el formato, Notekat dice qué campo revisar, por ejemplo `tareas[3].columna`.

## Comprobarlo

```bash
curl -u usuario https://ejemplo.es/api/tareas
curl -u usuario -X PATCH https://ejemplo.es/api/tareas/2 \
  -H 'Content-Type: application/json' -d '{"columna": "lista", "desde": "obra"}'
curl -u usuario https://ejemplo.es/api/tareas/2
curl -u usuario -X POST https://ejemplo.es/api/tareas/2/comentarios \
  -H 'Content-Type: application/json' -d '{"texto": "Ya está medida."}'
```
