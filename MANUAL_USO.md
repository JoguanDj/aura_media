# Manual de uso y configuración de AuraMedia 0.3.0

AuraMedia es un centro multimedia personal para **descargar audio, convertirlo y gestionar/reproducir una biblioteca local**. Funciona en Windows y Android, sin cuentas, sin perfiles públicos y sin funciones sociales.

> Los nombres de botones, ajustes y mensajes de este manual son los que aparecen literalmente en la interfaz.

---

## 1. Instalación y primer arranque

### 1.1 Windows

1. Ejecuta `dist\windows\aura_media.exe`. No hace falta instalación.
2. Si quieres que el ejecutable esté en el Escritorio, crea un acceso directo; la app no instala servicios en segundo plano.
3. Para conversiones, la app indica: *«La conversión usa FFmpeg. Instálalo y asegúrate de que "ffmpeg" esté disponible en el sistema.»* Si tienes `ffmpeg.exe` junto al ejecutable, también funciona.
4. Algunos enlaces de YouTube pueden necesitar la herramienta opcional `yt-dlp`; se busca en el `PATH` y junto al ejecutable.

**Datos en Windows:** la app usa la carpeta `data` dentro del proyecto. Si existen datos antiguos en `%APPDATA%\com.aurastream\AuraMedia\AuraMedia`, se migran automáticamente la primera vez.

### 1.2 Android

1. Instala `dist\android\aura_media.apk` (hay que permitir la instalación de fuentes desconocidas en el móvil).
2. Para **importar archivos o escanear carpetas**, concede el permiso de acceso a archivos cuando el sistema lo pida.
3. La app pide permiso para mostrar notificaciones (Android 13+). Acéptalo para ver la notificación **«Reproducción de AuraMedia»** y los controles con la pantalla bloqueada. Si la rechazaste, abre **Ajustes del sistema → Aplicaciones → AuraMedia → Notificaciones** y actívalas.
4. La notificación permite play/pausa, siguiente y anterior, también desde auriculares Bluetooth. El servicio sigue sonando con la pantalla bloqueada; al descartar la notificación se detiene la música. Si cierras la app desde el gestor de tareas (deslizarla hacia arriba), la música se detiene.
5. Android incluye FFmpeg dentro del APK: *«La app incluye FFmpeg: no necesitas instalar nada más.»*

### 1.3 Primer inicio

Al abrir la app aparece durante unos 8 segundos la pantalla de marca **AuraMedia — «Tu música, tu ritmo»** con la marca Aura Wave, y después **«Cargando AuraMedia...»** mientras se lee la biblioteca. No hay registro ni inicio de sesión: la biblioteca empieza vacía con el mensaje **«Tu biblioteca está vacía»**.

La primera vez que descargues desde YouTube aparecerá el diálogo de permiso (ver §6.2).

---

## 2. Mapa de la interfaz

Hay **cuatro secciones**, con los mismos nombres en escritorio y móvil:

| Sección | Para qué sirve |
|---|---|
| **Inicio** | «Tu centro multimedia»: resumen, accesos rápidos y continuación de la escucha. |
| **Biblioteca** | «Tu audio, organizado»: pistas, búsqueda, listas y menú de cada canción. |
| **Cola** | «Descargas y conversiones»: progreso e historial de trabajos. |
| **Ajustes** | «Preferencias»: apariencia, sincronización, descargas, reproducción y About. |

- En **escritorio**, las secciones están en la barra lateral izquierda, bajo el título **«Tu música.\nTu ritmo.»** y el lema **«Tu audio, en un solo lugar»**. Debajo aparece una tarjeta de almacenamiento.
- En **móvil**, las secciones están en la barra inferior de navegación, siempre con etiqueta visible.
- En la barra del buscador se muestra la etiqueta **«Ctrl K»** como indicación del atajo de búsqueda en escritorio.
- En la parte inferior hay una **barra del reproductor** permanente con la pista actual, controles, progreso y volumen.

---

## 3. Inicio

La sección **Inicio** muestra:

- Una insignia **«AURA WAVE • PERSONAL»** y, si hay trabajos, **«$n EN COLA»**.
- Contadores: **Pistas**, **Listas** y **En cola**.
- El bloque **«Continuar escuchando — Retoma donde te quedaste»** y **«Recientes — Tus últimas pistas agregadas»**.
- Cuatro accesos rápidos:

| Acceso | Subtítulo | Acción |
|---|---|---|
| **Importar archivos** | «Agrega audio desde tu equipo» | Abre el selector de archivos de audio. |
| **Escanear carpeta** | «Indexa una carpeta completa» | Indexa todos los audios de una carpeta. |
| **Ver cola** | «Progreso y conversiones» | Va a la sección **Cola**. |
| **Tu DJ local** | «Mezcla tu biblioteca por ambiente» | Activa el modo DJ (si estaba *Off* lo pone en *Energía*) y empieza a reproducir. |

- Si aún no hay nada sonando, el panel **«Ahora suena»** muestra **«Nada reproduciendose»** y **«Elige una pista de tu biblioteca»**.
- Las listas **Inteligentes** (Recientes, Favoritas, Sin escuchar) aparecen cuando tienen pistas; al pulsarlas se reproducen.

---

## 4. Biblioteca

### 4.1 Añadir música

- **Importar** (botón *«Importar»* / icono **+**): selecciona uno o varios archivos de audio. Extensiones admitidas: mp3, m4a, mp4, aac, wav, flac, ogg, opus, wma, aiff.
- **Escanear carpeta**: elige una carpeta y se indexan todos los audios que contenga.
- Mensajes habituales: **«Importada 1 pista desde M3U.»**, **«Importadas $n pistas desde M3U.»**, **«No se importaron pistas.»**

### 4.2 Buscar

El cuadro de búsqueda muestra, según el filtro, una de estas pistas:

- **«Buscar artista en YouTube...»**
- **«Buscar título en YouTube...»**
- **«Buscar artista/título en YouTube...»**

El menú **«Buscar por»** ofrece: **«Artista / Título»**, **«Solo artista»** y **«Solo título»**. La búsqueda consulta YouTube y, mientras haya texto en el cuadro, la vista **«Resultados en YouTube»** ocupa casi toda la pantalla: se ocultan la cabecera **«Biblioteca»** y los filtros para dar protagonismo a los resultados, y la lista se ajusta cuando aparece el teclado (se oculta la mini barra del reproductor para dejar más espacio). Muestra **«Buscando en YouTube...»**, los **«Resultados en YouTube»** o **«Sin resultados de YouTube para "$q"»**. Debajo se puede desplegar **«Coincidencias locales (N)»** para ver las pistas guardadas que coinciden.

### 4.3 Reproducir y gestionar cada pista

En cada fila hay:

- Botón **«Favorita»** (corazón) para marcar/desmarcar como favorita.
- Botón **«Reproducir»** / **«Pausar»**. Si la pista ya suena, el botón cambia a pausa: *«reproduce desde Biblioteca (el botón pausa si ya suena)»*.
- Menú **⋯** con estas opciones:

| Opción | Qué hace |
|---|---|
| **Reproducir siguiente** | La pone justo detrás de la actual. |
| **Agregar a cola** | Añade la pista a la cola de reproducción. |
| **Convertir formato** | Abre el diálogo de conversión. |
| **Agregar a lista** | Abre el diálogo para elegir o crear una lista. |
| **Abrir carpeta** | Abre la carpeta que contiene el archivo. |
| **Quitar de biblioteca** | Elimina la pista de la biblioteca (no borra el archivo del disco). |

- **«Agregar a lista»** muestra **«Elige una pista de tu biblioteca»** / **«Nombre de la lista»** y el botón **«Crear»**. Existen las listas inteligentes `p_fav` (**Favoritas**) y `p_rec` (**Recientes**), que no se pueden eliminar (**«Eliminar»** desactivado). Si no hay listas: **«No hay listas aún. Crea una con "Nueva".»**
- En la vista de listas están **«Nueva»**, **«Nueva lista»**, **«Reproducir»** y **«Eliminar»**.

### 4.4 Playlists M3U

En **Ajustes → Biblioteca y descargas → Playlists M3U**:

- **Importar**: lee un `.m3u`/`.m3u8` con rutas locales. Aviso: **«Importa o exporta rutas locales (M3U/M3U8)»**.
- **Exportar**: crea `auramedia_playlists.m3u` en la carpeta de descargas y muestra **«Exportado: $pth»** o **«No se pudo exportar.»**

---

## 5. Conversión de audio

1. En el menú de una pista elige **«Convertir formato»**, o pulsa **«Convertir formato»** en el panel **Ahora suena**.
2. Aparece **«Convertir "$título"»** con **«Formato de salida»** y los formatos **MP3, M4A, WAV, FLAC, AAC, OGG**.
3. Pulsa **«Convertir»**. El trabajo entra en la sección **Cola**.
4. El formato rápido se elige en **Ajustes → Conversión → Formato por defecto** (**«Se usará al convertir rápido»**).

Nota según plataforma:

- Android: **«La app incluye FFmpeg: no necesitas instalar nada más.»**
- Windows: **«La conversión usa FFmpeg. Instálalo y asegúrate de que "ffmpeg" esté disponible en el sistema.»** / **«Requiere FFmpeg instalado (o ffmpeg.exe junto a la app).»**

---

## 6. Descargas desde YouTube

### 6.1 Buscar o pegar un enlace

1. En la barra de búsqueda escribe un artista o título, o **pega directamente un enlace de YouTube** (`https://www.youtube.com/watch?v=...`, enlaces `youtu.be`, `youtube-nocookie.com` o un enlace de playlist `https://www.youtube.com/playlist?list=...`). La playlist se abre como una lista de vídeos.
2. Resultados: **«Resultados en YouTube»**, con contador de resultados; cada fila muestra miniatura, título en dos líneas, `autor • duración`, su casilla de selección y un botón de descarga.
3. Para descargar uno solo, pulsa el botón de descarga de esa fila (**«Descargar»**) para abrir **«Descargar desde YouTube»**.
4. Para descargar varios, marca las casillas que quieras o pulsa **«Seleccionar todo»** (su texto cambia a **«Deseleccionar todo»**). El botón **«Descargar seleccionados»** (en móvil, **«Descargar (N)»**) muestra cuántos hay marcados; al pulsarlo se abre un diálogo con la lista y un único formato de salida, y los vídeos se descargan uno por uno.

### 6.2 Permiso de descarga (solo la primera vez)

Aparece el diálogo **«Permiso para descargar»** con el texto:

> «Descarga/convierte solo contenido propio o con permiso. Respeta los términos de la fuente. No uses esto para evadir DRM ni protección.»

Marca la casilla **«Tengo permiso para descargar este contenido y respetaré los términos de la fuente.»** y pulsa **«Aceptar y continuar»**. Si no marcas la casilla, el botón queda desactivado. Puedes **«Cancelar»**.

Después, el diálogo indicará **«Permiso ya confirmado para esta app (solo contenido propio o con permiso).»**

### 6.3 Elegir salida y descargar

En **«Descargar desde YouTube»** puedes editar:

- **Título** y **Artista** (metadatos).
- **Formato de salida**: `MP3`, `M4A`, `WAV`, `FLAC`, `AAC`, `OGG`.
- Texto informativo: **«Se descargará el audio, se convertirá y se incrustarán tags/metadatos y portada cuando el formato lo soporte.»**

Pulsa **«Descargar y convertir»**. La app guarda el archivo en la **carpeta de descargas** y salta a la sección **Cola** para seguir el progreso.

---

## 7. Cola de descargas y conversiones

La sección **Cola** muestra **«Cola de descargas y conversiones — Sigue el progreso en tiempo real»**, el botón **«Descargar URL»** (pega un enlace http/https directo) y tres contadores: **Activas**, **Completadas** y **Con error**.

- **En curso**: una tarjeta por trabajo con barra de progreso. Botones **«Cancelar»** (icono ✕) y **«Reintentar»**. Si hay error, se muestra el motivo en rojo.
- Si no hay nada: **«No hay trabajos activos ahora mismo.»** o **«No hay trabajos en cola. Descarga o convierte un audio.»**
- **Historial**: trabajos terminados, fallidos o cancelados, con **«Limpiar historial»** y **«Aun no hay historial.»**

---

## 8. Reproductor

### 8.1 Barra inferior

Muestra la pista actual (**«Nada en reproducción»** si no hay ninguna), **«Importa o elige una pista para empezar»** si la biblioteca está vacía, y:

- **Anterior**, **Reproducir/Pausa**, **Siguiente**.
- Barra de progreso con tiempo actual y total.
- **Volumen** (deslizador) y el icono de altavoz: **«Silenciar»** / **«Activar sonido»** alterna el mute sin perder el volumen anterior.
- **«Ver en pantalla completa»** (icono de expandir).
- Botón **«Modo compacto» / «Modo normal»**: compacta la barra (útil en ventanas pequeñas).
- Si BeatBuddy está activo y suena música, aparece un mini ecualizador animado.

### 8.2 Panel «Ahora suena» (escritorio)

Incluye portada, título, `artista · álbum`, barra de progreso y los botones:

- Corazón (favorita), **anterior**, **play/pausa**, **siguiente**.
- **«Letras en pantalla completa»** (icono de letras).
- **«Convertir formato»** en la cabecera del panel.

### 8.3 Pantalla completa «Ahora suena»

Se abre con **«Ver en pantalla completa»** o **«Letras en pantalla completa»**. Contiene:

- Flecha abajo para cerrar, título **«Ahora suena»** y el formato de la pista (este último solo en escritorio).
- Botón **«Letras: sí» / «Letras: no»** (tooltip **«Ocultar letras» / «Mostrar letras»**) para activar o desactivar el panel de letras. La preferencia se guarda y se recuerda al reabrir la app.
- **Letras desactivadas**: la carátula ocupa todo el espacio disponible y debajo quedan el título grande, `artista · álbum` y los controles de reproducción, progreso y volumen, sin panel de letras.
- **Letras activadas**: el espacio se reparte entre una carátula compacta, el panel de letras, el título con artista/álbum y los controles; en móvil las pestañas **Cola**, **Letras** e **Info** pasan a iconos para no quitar alto al karaoke. Ninguna sección se superpone.

**Pestaña Cola:** arrastra el tirador para reordenar; pulsa una pista para reproducirla; **✕** para quitarla (**«Quitar de biblioteca»** no aparece aquí, solo se retira de la cola).

**Pestaña Letras:**

- Muestra **«Letras»** con **«Incrustadas en el archivo»** si el archivo tiene letras sincronizadas, **«Incrustadas · seguimiento estimado»** si no tienen marcas de tiempo, o **«Vista en vivo (sin letra sincronizada incrustada)»** si no hay letras.
- La línea activa se resalta con la línea coloreada avanzando como un karaoke y la lista se desplaza sola para seguirla.
- Contenido de ejemplo si no hay letras reales: título, **«Reproduciendo desde tu biblioteca local»**, **«Artista: …»**, **«Álbum: …»**, **«Agrega letras incrustadas para ver sincronización real.»**; si no hay nada: **«Sin letras disponibles.»**
- Ajuste de sincronización: botones **«-0.2s»** y **«+0.2s»** para retrasar/adelantar las letras.

**Pestaña Info:** filas **Título**, **Artista**, **Álbum**, **Formato**, **Duración**, **Archivo**, **Calidad** (`formato • local`) y **Letras** (**«Incrustadas»** / **«No incrustadas»**).

### 8.4 Velocidad, fundido, sueño y DJ

En **Ajustes → Reproducción y extras**:

- **Velocidad**: chips **0.75x**, **1x**, **1.25x**, **1.5x**, **2x**. El subtítulo muestra **«Actual: …x»**.
- **Fundido entre canciones**: chip **«Activado»** y duraciones **2s**, **3s**, **5s**, **8s**. Al terminar una pista, baja el volumen, abre la siguiente y vuelve a subirlo. Subtítulo: **«Desactivado»** o **«… s entre pistas»**. Cambiar de pista a mano o ajustar el volumen corta el fundido.
- **Temporizador de sueño**: **15m**, **30m**, **60m** y **Off**. Muestra **«Quedan …»** o **«Desactivado»**. Al terminar, la reproducción se detiene.
- **Tu DJ local**: modos **Off**, **Chill**, **Energía**, **Enfoque**, **Noche** y botón **«Play»**. El subtítulo indica **«Modo: … (usa tu biblioteca local)»**. El acceso rápido **Tu DJ local** activa *Energía* si estaba en *Off*.

---

## 9. Ajustes

### 9.1 Apariencia

- **Piel (skin)**: seis paletas glassmorphism: **Aura Wave**, **Atardecer**, **Violeta**, **Esmeralda**, **Glaciar**, **Rosa**. El subtítulo indica la paleta activa.
- El cambio de piel se aplica de inmediato a toda la interfaz.

### 9.2 Biblioteca y descargas

| Ajuste | Opciones |
|---|---|
| **Carpeta de descargas** | En PC: **«Cambiar»** y **«Abrir»**. En Android: carpeta privada de la app; las descargas se añaden a la biblioteca. Si no hay carpeta: **«Sin configurar»** / **«Carpeta no configurada»**. |
| **Playlists M3U** | **Importar** / **Exportar**. |
| **Importar archivos de audio** | **Importar**. |
| **Escanear carpeta** | **Escanear**. |

### 9.3 Conversión

- **Formato por defecto**: MP3, M4A, WAV, FLAC, AAC u OGG (**«Se usará al convertir rápido»**).
- **Conversión**: texto informativo según plataforma (ver §5).

### 9.4 Privacidad y uso

- **Privado por defecto**: «AuraMedia no incluye perfiles públicos ni funciones sociales.»
- **Uso permitido**: «Descarga/convierte solo contenido propio o con permiso. Respeta los términos de la fuente.»

### 9.5 Reproducción y extras

- **Velocidad**, **Fundido entre canciones**, **Temporizador de sueño**, **Tu DJ local** (ver §8.4).
- **Auto-scan carpetas**: **«Agregar»** para vigilar una carpeta y **«Escanear»** para indexarla. Se vuelve a escanear automáticamente cada 2 minutos; si no hay: **«Sin carpetas vigiladas»**; si las hay, se listan separadas por `•`.
- **Efectos visuales**: chips **Aurora** (luces de fondo) y **BeatBuddy** (ecualizador en la barra). Si están apagados: **«Desactivados: activa Aurora o BeatBuddy para verlos»**.

### 9.6 Acerca de

- **AuraMedia**: descripción de la app y marca Aura Wave.
- **Novedades 0.3.0**: sincronización Wi-Fi, biblioteca global o por dispositivo, control con auriculares Bluetooth, 6 pieles, enlaces de YouTube pegables, Aurora y BeatBuddy.
- **Cómo usar**: resumen de uso integrado en la propia app.
- **Diseño y desarrollo**: interfaz glassmorphism, letras sincronizadas, cola persistente y pantalla completa «Ahora suena». Creado para uso personal y familiar.
- **Versión**: `0.3.0`.

---

## 10. Sincronización Wi-Fi PC ↔ móvil

Permite pasar música entre el PC y el móvil **en la misma red Wi-Fi**, de forma bidireccional y solo después de autorizar manualmente cada dispositivo. El servidor usa el puerto LAN por defecto **8765** y muestra una dirección y un **código de 6 dígitos**.

### 10.1 En el PC (servidor)

1. Ve a **Ajustes → Sincronización Wi-Fi**.
2. El bloque se llama **«Servidor del PC»**. Pulsa **«Activar»**.
3. El bloque pasa a **«Servidor activo»** y muestra:

   > «Dirección: $dirección» / «Código: $código» / «Comparte el código solo con tus dispositivos.»

   Debajo aparece un código QR con la instrucción **«Escanea este QR con el móvil para rellenar la dirección y el código.»**
4. Deja la app abierta mientras dure la sincronización. Para detenerlo: **«Detener»** (mensaje: **«Servidor detenido.»**).
5. Cuando el móvil intente conectarse, aparece **«Solicitudes pendientes»** con el nombre del dispositivo y un identificador corto. Revisa que sea tu dispositivo y pulsa:
   - **«Autorizar»** → *«Dispositivo autorizado. Ya puede sincronizar.»*
   - **«Rechazar»** → *«Solicitud rechazada.»*
6. En **«Dispositivos autorizados»** puedes quitar el acceso con **«Quitar»** → *«Dispositivo desautorizado.»*

### 10.2 En el móvil (cliente)

1. Ve a **Ajustes → Sincronización Wi-Fi → Conectar este dispositivo** (*«IP del PC y código mostrados en el servidor.»*).
2. Formas de rellenar los datos (elige una):
   - **Recomendada:** pulsa **«Escanear QR»** y apunta la cámara al QR del PC. La dirección y el código se rellenan solos y se inicia el emparejamiento.
   - Escribe la dirección en **«IP: Puerto»** (`192.168.1.20`, `192.168.1.20:8765` o `http://…`) y el código en **«Código de 6 dígitos»**.
3. Si ya emparejaste antes, aparece **«Conexión guardada»** con el botón **«Conectar»**: reconecta sin volver a escribir el código, aunque el PC haya generado uno nuevo. Para vincular otro dispositivo, usa **«Escanear QR»** o **«Emparejar»**.
4. Pulsa **«Emparejar»** si rellenaste los datos a mano. Estados posibles:
   - **«Buscando servidor...»**
   - **«Solicitud enviada a $nombre. Autorízala en el PC y pulsa "Comprobar".»**
   - **«Autorizado en $nombre. Ya puedes sincronizar.»**
   - **«$nombre rechazó este dispositivo. Pide autorización de nuevo.»**
   - Errores: **«Escribe una IP válida (por ejemplo 192.168.1.20:8765).»**, **«Introduce el código de 6 dígitos que muestra el PC.»**, **«No se pudo conectar: …»**
5. Después de autorizar en el PC, la app comprueba el estado **automáticamente** cada 2 segundos (hasta 1 minuto), así que no hace falta pulsar nada. **«Comprobar»** sigue disponible como opción manual. Mensajes: **«Comprobando autorización...»**, **«Autorización confirmada.»**, **«Aún pendiente de autorización en el PC.»** o **«Autorización rechazada en el PC.»**
6. En **«Nombre de este dispositivo»** escribe cómo quieres que aparezca en el PC (*«Así aparecerá en la lista del PC.»*).

### 10.3 Elegir qué sincronizar y sincronizar

En **«Qué sincronizar»**:

- **Global**: «Biblioteca global: todas las descargas del PC (excepto la carpeta Sync).»
- **Por dispositivo**: «Biblioteca individual: solo tu carpeta por dispositivo (Sync/<dispositivo>).»

Pulsa **«Sincronizar ahora»**: prepara y transfiere directamente. Solo si hay conflictos de nombre aparece el diálogo **«Sincronizar ahora»** con un resumen:

> «Se enviarán $n archivos y se recibirán $n ($x MB). [n conflictos de nombre se omitirán.] Solo continúa si son tus dispositivos y tu contenido.»

- **«Cancelar»** aborta; **«Sincronizar»** ejecuta el trasvase.
- Durante el proceso: **«Preparando sincronización...»** y el progreso en **«syncProgress»**.
- Si falta emparejamiento: **«Empareja y autoriza el dispositivo antes de sincronizar.»**
- Si hay descargas o conversiones en curso: **«Espera a que terminen las descargas y conversiones antes de sincronizar.»**

**Seguridad:** comparte el código solo con tus dispositivos. Sin autorización en el PC, ningún dispositivo puede consultar el inventario ni transferir archivos (*«Dispositivo no autorizado»* / *«Codigo incorrecto»*).

---

## 11. Rutas y archivos

| Elemento | Ubicación |
|---|---|
| Datos y configuración (Windows) | Carpeta `data` dentro del proyecto (`library.json`, `jobs.json`, `settings.json`, etc.). Migración automática desde `%APPDATA%\com.aurastream\AuraMedia\AuraMedia`. |
| Datos (Android) | Directorio de soporte de la app/AuraMedia. |
| Descargas por defecto | `Descargas\AuraMedia` (o documentos si no hay carpeta de descargas). En Android, carpeta privada de la app. |
| Sincronización por dispositivo | `<carpeta de descargas>\Sync\<dispositivo>`. |
| Ejecutable Windows | `dist\windows\aura_media.exe`. |
| APK Android | `dist\android\aura_media.apk`. |
| Exportación M3U | `auramedia_playlists.m3u` dentro de la carpeta de descargas. |

> En la sincronización **Global** se excluye la carpeta `Sync` para no duplicar copias por dispositivo.

---

## 12. Uso responsable

AuraMedia descarga y convierte **solo contenido propio o con permiso**. Respeta los términos de la fuente y no uses la app para evadir DRM ni protección técnica. El permiso se confirma una sola vez y queda registrado en la configuración.

Si una plataforma externa cambia y rompe una integración (por ejemplo, YouTube), la app informa del error; no intenta eludir restricciones.

---

## 13. Solución de problemas

| Síntoma | Acción |
|---|---|
| «Tu biblioteca está vacía» | Pulsa **Importar archivos** o **Escanear carpeta** en Inicio o Biblioteca. |
| «No hay trabajos activos ahora mismo.» | Descarga desde YouTube o convierte una pista. |
| «Sin resultados de YouTube para …» | Revisa el texto y el filtro **Buscar por**; prueba con otro término. |
| «No se pudo conectar: …» (sincronización) | Comprueba que ambos dispositivos están en la misma Wi-Fi, que el PC tiene el servidor **Activo** y que la IP/puerto son correctos. |
| «Aún pendiente de autorización en el PC.» | Autoriza el dispositivo en **Ajustes → Sincronización Wi-Fi → Solicitudes pendientes**; la app detecta el cambio sola. |
| «Codigo incorrecto» / «Dispositivo no autorizado» | Verifica el código de 6 dígitos y vuelve a emparejar; si revocaste el dispositivo, empareja de nuevo. |
| La letra no coincide con la música | Usa **-0.2s** / **+0.2s** en la pestaña **Letras**. |
| El botón de reproducir se activa pero no avanza ni suena | La pista guardada de la sesión se vuelve a abrir al iniciar; pulsa play de nuevo. Si moviste el archivo, vuelve a importarlo. |
| «Espera a que termine la descarga o conversión antes de reproducir este archivo.» | El archivo se está escribiendo y aún está incompleto. Espera a que el trabajo aparezca como **Listo** en **Cola**. |
| «Error de reproducción: …» | Revisa el mensaje del reproductor; si el archivo está dañado, vuelve a descargarlo. |
| «Archivo no encontrado: …» | La pista se guardó con una ruta antigua o se movió. Las rutas se corrigen al iniciar; si el archivo ya no existe, vuelve a importarlo desde `Descargas\AuraMedia` o descárgalo de nuevo. |
| Convertir en Windows falla | Instala FFmpeg o pon `ffmpeg.exe` junto al ejecutable. |

---

*Manual de AuraMedia 0.3.0 (build +11). Documentación basada en la interfaz real de la aplicación.*
