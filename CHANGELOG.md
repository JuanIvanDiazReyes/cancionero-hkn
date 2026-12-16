# Historial de cambios

Lo que cambia en cada versión de CTEA, en lenguaje sencillo. Lo más nuevo va arriba.

## [Sin publicar] (siguiente versión, 1.1)

Ya está en `main`, pero todavía no se ha subido al App Store.

### Cuaderno (PR #10)
- **Marcatextos y subrayado** en rosa, azul o morado, además de la franja. Se puede marcar toda la línea o solo unas palabras.
- **Una o dos columnas**, con un botón en la barra flotante. Las estrofas se reparten sin partirse.
- **Editar acordes y letra**: tocar cualquier letra para poner o mover un acorde, teclado de acordes,
  insertar y borrar líneas, «Agregar estrofa». Las anotaciones y dibujos se recorren solos.
- Instrumentos nuevos: **cajón** y **shakers**. «Cajón / percusión» ahora se llama «Percusión».
- **Modo día/noche** rápido con el botón de luna/sol (mantener pulsado para «Automático»).

### Ideas tomadas del cancionero web de Hakuna (PR #11)
- **Corregir el tono** tocando la etiqueta «Tono» (solo cambia la etiqueta, no los acordes).
- **Solo letra**: oculta los acordes y deja las marcas.
- **Desplazamiento automático** con pausa y velocidad de x0,5 a x3.
- **Buscar en Spotify o YouTube** desde Opciones y desde Links.
- **Tono por lista**: el tono cambiado dentro de una lista se guarda solo en esa lista.
- **Duplicar lista** y **compartir lista** como `.ctea`.
- **Pegar canción desde texto** (acordes arriba, `[G]` en línea, ChordPro, Do-Re-Mi) con vista previa.
- **Exportar PDF** de una canción, una lista o todo el cancionero: 1 o 2 columnas, con o sin acordes, con índice.

### Documentación
- README nuevo con todas las funciones, cómo compilar y cómo se trabaja en el repositorio.
- Este historial de cambios y [docs/formato-ctea.md](docs/formato-ctea.md).

## 1.0 (build 2) · 18 de noviembre de 2026 · App Store México

- **La app ya no trae canciones**: se cargan con archivos `.ctea` (PR #8).
- Pantalla de bienvenida para importar el cancionero o crear una canción.
- Exportar cancionero «Solo canciones» o «Todo»; importar con «Combinar» o «Reemplazar todo».
- Preparación para el App Store: manifiesto de privacidad, sin cifrado propio, categoría Música (PR #9).

## 0.2 · 16 de noviembre de 2026

- Nombre **CTEA** e ícono nuevo: fondo azul marino, disco blanco y aro dorado (PR #6).
- Fase 5 (PR #5): favoritas, listas con canción anterior/siguiente, filtros, ajustes de apariencia y colores,
  copia de seguridad, **diagramas de acordes** de guitarra y piano, y **links** por canción (PR #7).

## 0.1 · 17 de octubre de 2026

- Fase 4 (PR #4): tempo y «tap tempo», metrónomo, edición de acordes y letra, melodías en pentagrama, canciones propias.
- Fase 3 (PR #3): cuaderno con marcas de voz, instrumentos, iconos, notas, dibujo con Apple Pencil y zoom.
- Fase 2 (PR #2): lector de canciones y cambio de tono.
- Fase 1 (PR #1): importador del cancionero `.md` a JSON (126 canciones).
