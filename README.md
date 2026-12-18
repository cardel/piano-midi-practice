# Piano MIDI Practice

Aplicación en Flutter para practicar canciones en un piano con MIDI. Lee un
archivo `.mid`, muestra las notas cayendo hacia un teclado de 88 teclas y
compara lo que tocas con lo que está escrito.

**Página y demostración:** <https://cardel.github.io/piano-midi-practice/>

## Qué hace

- Lee archivos MIDI estándar con varias pistas y acordes.
- En modo espera, la música se detiene en cada nota hasta que suena. En modo a
  tempo sigue corriendo y cada nota admite 250 ms de desfase a cada lado.
- Cambia la velocidad sin tocar el archivo.
- Pinta cada mano de un color y cuenta aciertos, fallos y notas perdidas.
- Toca la pieza sola en modo demostración, sin instrumento conectado.

La entrada en vivo está escrita y probada con eventos simulados. Falta probarla
con un piano conectado.

## Ejecutar

Con Flutter 3.50.2:

```bash
cd app
flutter pub get
flutter run -d chrome     # o -d linux, o un teléfono Android
```

En el navegador, la entrada MIDI necesita Web MIDI, que está en Chrome y Edge.

## Añadir una canción

Deja el `.mid` en `app/assets/canciones/` y vuelve a compilar. La biblioteca
lee esa carpeta, así que no hay ninguna lista que editar.

## Partituras

El *Himno a la alegría* sale de `tools/generar_himno.py`, que escribe el MIDI y
la partitura en MusicXML con los mismos datos:

```bash
python3 tools/generar_himno.py app/assets/canciones sitio/partituras
```

La imagen `sitio/partituras/himno-a-la-alegria.svg` se dibuja a partir del
MusicXML con [Verovio](https://www.verovio.org).

## Pruebas

```bash
cd app
flutter test --exclude-tags pieza-local
```

Las pruebas con la etiqueta `pieza-local` comparan cifras de un arreglo con
derechos de autor que no se incluye en el repositorio.

## Estructura

| Carpeta | Contenido |
|---|---|
| `app/lib/midi` | lector de archivos MIDI y entrada del instrumento |
| `app/lib/dominio` | nota, canción y biblioteca |
| `app/lib/sesion` | motor de práctica y evaluación |
| `app/lib/ui` | teclado y cascada de notas |
| `sitio` | página del proyecto |
| `tools` | inspección de archivos MIDI y generación de la pieza |

## Licencia

[MIT](LICENSE).
