# Formato de archivo `.ctea`

Un `.ctea` es un archivo JSON con extensión `.ctea`. Tipo de archivo propio de la app:
`com.juanivandiazreyes.cancionerohkn.ctea` (declarado en `App/CancioneroHKN-Info.plist`).

El código que lo lee y escribe está en `CancioneroCore/Sources/CancioneroCore/CteaFile.swift`
y `Backup.swift`; las pruebas, en `CancioneroCore/Tests/CancioneroCoreTests/CteaFileTests.swift`.

## Estructura

```json
{
  "format": "ctea",
  "version": 1,
  "name": "Cancionero HKN 2026",
  "exportedAt": "2026-11-16T12:00:00Z",
  "songs": [ ... ],
  "notebook": { ... }
}
```

| Campo | Qué es |
| --- | --- |
| `format` | Siempre `"ctea"`. Si no, la app dice que no es un cancionero. |
| `version` | Versión del formato (hoy `1`). Una versión mayor pide actualizar la app. |
| `name` | Nombre del cancionero o de la lista. |
| `exportedAt` | Fecha de exportación. |
| `songs` | Cancionero base: cada canción con `id`, título, álbum, tono (`key`) y letra con acordes. |
| `notebook` | Lo del usuario (ver abajo). Puede venir vacío. |

## `notebook`

| Campo | Qué es | Cuándo viene |
| --- | --- | --- |
| `songs` | Canciones editadas (mismo `id` que la base) y canciones propias (`id` 1001 en adelante) | Siempre que existan |
| `settings` | Tono, cejilla, ♯/♭, tempo y compás de cada canción | «Todo» |
| `annotations` | Marcas de voz, instrumentos, iconos, notas y melodías | «Todo» |
| `drawings` | Dibujos con Apple Pencil | «Todo» |
| `favorites` | Ids de las canciones favoritas | «Todo» |
| `setLists` | Listas, con su orden y, opcionalmente, el tono de cada canción en la lista (`transposes`) | «Todo» o al compartir una lista |
| `links` | Links de cada canción | «Todo» o al compartir una lista |

### Marcas de voz

Las anotaciones de tipo voz guardan su estilo en `detail`:

- sin valor → franja (como en las primeras versiones)
- `stripe`, `highlight` (marcatextos) o `underline` (subrayado)
- con rango de palabras opcional: `highlight:2-4` marca de la palabra 2 a la 4

## Importar

- **Combinar**: las canciones del archivo reemplazan a las del mismo `id` y se agregan las nuevas;
  lo que ya tenías se queda. Las canciones propias con número repetido se renumeran.
- **Reemplazar todo**: borra lo que había y deja solo lo del archivo.

La app también abre las copias de seguridad `.json` anteriores y el `songbook.json` original.

## Compatibilidad

Los campos nuevos se agregan como opcionales para que los archivos viejos sigan abriendo
(por ejemplo `links` y `setLists[].transposes`).
