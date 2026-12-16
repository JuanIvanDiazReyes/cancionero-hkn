# CTEA · Cancionero HKN

**CTEA** es una app para iPhone y iPad para leer y tocar cancioneros como si fueran un cuaderno:
acordes, cambio de tono, marcas de quién canta, instrumentos, notas, dibujo con Apple Pencil,
listas para el servicio y exportación a PDF.

- Está en el App Store (México): <https://apps.apple.com/mx/app/ctea/id6835608906>
- La app **no trae canciones**: se cargan desde un archivo `.ctea` (ver más abajo).
  El cancionero de Hakuna está en `data/Cancionero HKN 2026.ctea`.
- Hecha con SwiftUI, SwiftData y PencilKit. Requiere iOS 17 o más reciente.
- Historial de cambios por versión: [CHANGELOG.md](CHANGELOG.md).

## Qué puede hacer

### Leer y tocar
- Lista de canciones con búsqueda y filtros (todas, favoritas o una lista).
- Letra con acordes encima, zoom, **una o dos columnas** y modo **solo letra** (oculta los acordes).
- **Cambio de tono** con ♯/♭, cejilla, y etiqueta de **Tono** que se puede corregir a mano.
- **Diagramas de acordes** de guitarra y piano al tocar un acorde.
- **Desplazamiento automático** con velocidad ajustable (x0,5 a x3); la pantalla no se apaga mientras avanza.
- **Metrónomo** y tempo (con «tap tempo»).
- **Links** por canción (Spotify, YouTube, Drive…) y búsqueda directa en Spotify o YouTube.
- **Modo día/noche** rápido con el botón de luna/sol (mantener pulsado para «Automático»).

### Anotar (cuaderno)
- **¿Quién canta?**: franja, **marcatextos** o **subrayado** en rosa (mujer), azul (hombre) o morado (juntos),
  en toda la línea o solo en unas palabras.
- **Instrumentos**: cuándo entra o sale guitarra, piano, bajo, batería, **cajón**, **shakers**, cuerdas, vientos, palmas y más.
- Iconos (repetir, x2, pausa, dinámicas como p, f o cresc.…), notas de texto, melodías en pentagrama y dibujo libre con Apple Pencil.

### Editar
- Modo **Editar**: tocar una letra para poner o mover un acorde, teclado de acordes (nota, ♯/♭, tipo y bajo),
  insertar o borrar líneas y **agregar estrofas**. Las anotaciones se recorren solas.
- Crear canciones propias (aparecen en **Mis canciones**) o **pegarlas desde texto**: entiende acordes
  arriba de la letra, `[G]` en línea, ChordPro, Do-Re-Mi, «Cejilla 2» y encabezados como «Coro».

### Listas
- Favoritas y listas (setlists) con barra para ir a la canción anterior o siguiente.
- **Tono por lista**: el tono que cambies dentro de una lista se guarda solo en esa lista.
- **Duplicar** y **compartir** una lista como archivo `.ctea`.

### Exportar e importar
- **PDF** de una canción, de una lista o del cancionero completo: carta, 1 o 2 columnas, con o sin acordes, con índice.
- **Exportar cancionero** (Ajustes): «Solo canciones» para compartir o «Todo» como copia de seguridad.
- **Importar** un `.ctea`: «Combinar» con lo que ya tienes o «Reemplazar todo».

## Archivos `.ctea`

Un `.ctea` es un cancionero en un solo archivo. Al tocarlo en Archivos, WhatsApp, Mail o AirDrop se abre en CTEA.
La primera vez que abres la app aparece **Importar cancionero**.

Por dentro es JSON. El formato completo está en [docs/formato-ctea.md](docs/formato-ctea.md).

Si cambias el cancionero `.md`, vuelve a generar el JSON y el `.ctea`:

```sh
python3 tools/importer/import_songbook.py data/source/HKN_2026_cancionero_acordes.md data/songbook.json
python3 tools/importer/make_ctea.py data/songbook.json "data/Cancionero HKN 2026.ctea"
```

## Compilar y probar en tu iPhone

1. Abre `App/CancioneroHKN.xcodeproj` en Xcode (16 o más reciente).
2. En el proyecto, pestaña **Signing & Capabilities**, elige tu equipo en **Team**.
3. Conecta el iPhone, elígelo arriba y pulsa ▶︎ (**Run**).
4. Dentro de la app, importa `data/Cancionero HKN 2026.ctea` (por ejemplo, mandándolo por AirDrop).

Con una cuenta gratuita de Apple la app caduca a los 7 días; vuelve a pulsar Run para renovarla.
Para subir una versión nueva al App Store: sube el número de **Version** o **Build** en el proyecto
y usa **Product → Archive**.

## Pruebas

```sh
# Scripts de Python (importador)
python3 -m unittest discover -s tools/importer

# Lógica de la app (en la Mac)
cd CancioneroCore && swift test
```

## Estructura

| Carpeta | Qué hay |
| --- | --- |
| `App/` | Proyecto de Xcode y pantallas de la app (SwiftUI + SwiftData) |
| `App/CancioneroHKN/Views/` | Pantallas: lista, canción, anotaciones, edición, ajustes, PDF… |
| `App/CancioneroHKN/Model/` | Lo que se guarda en el teléfono (SwiftData) y la biblioteca de canciones |
| `CancioneroCore/` | Paquete Swift con el modelo de canciones, tonos, acordes, formato `.ctea` y sus pruebas |
| `tools/importer/` | Scripts que convierten el cancionero `.md` a JSON y a `.ctea` |
| `tools/icon/` | Generador del ícono de la app |
| `data/` | Cancionero original, JSON generado, `Cancionero HKN 2026.ctea` y canciones de ejemplo |
| `docs/` | Documentación (formato `.ctea`, informe de la fase 1) |

## Cómo se trabaja en este repositorio

- `main` tiene siempre la versión buena de la app.
- Cada mejora se hace en una rama aparte y llega a `main` con un *pull request* (PR) que explica qué cambia.
- El [CHANGELOG.md](CHANGELOG.md) resume cada versión en lenguaje sencillo.
