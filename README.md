# AuraMedia

**Centro multimedia de audio local, gratuito y de código abierto (MIT) para Windows y Android**, desarrollado con Flutter y en español.

**Qué es:** una app para gestionar y escuchar tu propia música sin cuentas, publicidad ni servicios en la nube. Todo se guarda en tu dispositivo.

**Para qué se utiliza:** importar y organizar archivos de audio, escucharlos con letras sincronizadas tipo karaoke, descargar y convertir audio de enlaces o YouTube, crear listas y sincronizar la biblioteca entre el PC y el móvil por Wi-Fi.

**Manual de uso y configuración:** [MANUAL_USO.md](MANUAL_USO.md).

## Qué hace

- **Biblioteca local**: importa archivos de audio o escanea carpetas, con metadatos (título/artista/álbum/duración), portada y letras incrustadas.
- **Reproductor**: reproducción real con `media_kit` (play/pausa, siguiente/anterior, seek, volumen, velocidad de reproducción y cola persistente).
- **Letras sincronizadas**: lee LRC incrustado en las etiquetas o en un archivo `.lrc` junto al audio, permite ajustar el desfase en pasos de ±0,2 s, resalta el karaoke y puede activarse o desactivarse desde «Ahora suena» (preferencia persistente).
- **Listas y recientes**: listas propias con portada, favoritos y «Continuar escuchando» basado en el historial.
- **Descargas**: enlaces directos HTTP/HTTPS y búsqueda/descarga de audio de YouTube con conversión y metadatos; las playlists se expanden paginando y sus vídeos se pueden seleccionar y descargar en lote.
- **Conversión**: convierte audio con FFmpeg a MP3/M4A/WAV/FLAC/AAC/OGG, incrustando título, artista, álbum y portada cuando el formato lo permite.
- **Extras**: temporizador de sueño, modo DJ local por ambiente, auto-scan de carpetas y exportación/importación de listas M3U.
- **Sincronización Wi-Fi**: emparejamiento con QR en el móvil, reconexión con un botón y sincronización en un paso; requiere autorización manual en el PC.
- **Privado**: sin cuentas, sin funciones sociales y sin compartir datos.

## Uso permitido

Usa las descargas y conversiones solo para contenido propio o con permiso. Respeta los términos de la fuente y la plataforma. AuraMedia no implementa DRM ni extracción desde catálogos de streaming.

## Licencia

AuraMedia se distribuye bajo licencia [MIT](LICENSE). El código de terceros incluido en `third_party/` conserva su propia licencia (MIT en `third_party/audiotags`).

## Requisitos

- Flutter SDK 3.14 o superior.
- Para conversión: FFmpeg disponible en `PATH` (o `ffmpeg.exe` junto al ejecutable en Windows).
- Para descargar de YouTube en Windows: `yt-dlp` en `PATH`; si no está, la app intenta descargarlo en `tools/` junto al ejecutable. En Android se usa el resolutor en Dart y, si falla, `yt-dlp` si está disponible.
- Para el emparejamiento con QR, Android solicita permiso de cámara (lo declara `mobile_scanner`); el lector QR solo aparece en móvil.

## Ejecutar

```bash
flutter pub get
flutter run -d windows
flutter run -d <android-device>
```

## Comprobaciones

```bash
flutter analyze
flutter test
flutter build windows --release
flutter build apk --release
```

## Estructura

- `lib/src/models` modelos (Track/Job/Playlist/LyricLine/RecentEntry).
- `lib/src/services` biblioteca, metadatos, descargas de YouTube y argumentos de FFmpeg.
- `lib/src/state` estado de app + reproducción + cola + descargas/conversión.
- `lib/src/screens` interfaz (biblioteca, reproductor, cola, ajustes).
- `lib/src/widgets` marca y componentes.
- `brand/final` assets de marca (Opción 01 Aura Wave).
- `third_party/audiotags`: copia local de audiotags 1.4.5 sin `kotlin-android` (evita el aviso de KGP con AGP 9 / Flutter 3.50).

## Ubicaciones

- Código y datos del proyecto: raíz del repositorio.
- Ejecutable de Windows: `dist\windows\aura_media.exe`.
- APK de Android: `dist\android\aura_media.apk`.
- Configuración y biblioteca en PC: carpeta `data` del proyecto (se migra automáticamente desde `%APPDATA%\com.aurastream\AuraMedia\AuraMedia`).
- Descargas del usuario: `Descargas\AuraMedia` (no se mueven).

## Verificación (20/12/2026)

- `flutter analyze`: sin incidencias.
- `flutter test`: 52 pruebas correctas (modelos, shell, FFmpeg, letras, cola, sincronización Wi-Fi, rutas de datos, parseo de playlists de YouTube y selección múltiple).
- `flutter build windows --release` y `flutter build apk --release`: correctos, sin avisos de Kotlin/AGP.
- Conversión real MP3 → MP3 con portada verificada con `ffprobe`.
- Búsqueda y descarga real de YouTube en Windows verificadas; playlist de ejemplo expandida a 189 vídeos.
- Resultados de YouTube en pantalla completa con selección/deselección y descarga en lote; búsquedas normales hasta 50 resultados y enlaces/playlists hasta 200.
- Reproductor: cierre de la app detiene el audio, pantalla bloqueada mantiene notificación y controles, mute persistente y fundidos de 2/3/5/8 s.
- Pantalla «Ahora suena»: toggle de letras persistente y diseño adaptable (carátula, título, karaoke y controles sin superposiciones), comprobado en Android.
- Reproducción en Windows con `media_kit`/MPV, incluidas rutas con acentos («Malú»).
- Android: importación, reproducción y toggle de letras con `media_kit` verificados.
- Sincronización Wi-Fi PC↔móvil con emparejamiento por código y autorización manual.
