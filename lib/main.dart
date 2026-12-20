import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';

import 'src/app/app.dart';
import 'src/services/aura_audio_handler.dart';
import 'src/services/library_service.dart';
import 'src/state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  final AppState state = AppState(LibraryService());
  await state.init();

  // Sesión de medios solo en móvil: permite controlar la reproducción con los
  // botones de los auriculares Bluetooth (play/pausa, siguiente, anterior) y
  // desde la notificación/control de la pantalla de bloqueo.
  if (Platform.isAndroid || Platform.isIOS) {
    try {
      await AudioService.init(
        builder: () => AuraAudioHandler(state),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.aurastream.aura_media.audio',
          androidNotificationChannelName: 'Reproducción de AuraMedia',
          // El servicio permanece en primer plano en pausa: evita el error
          // ForegroundServiceStartNotAllowedException al reanudar en Android 12+.
          androidStopForegroundOnPause: false,
        ),
      );
    } catch (_) {
      // Si falla la sesión de medios, la reproducción local debe seguir.
    }
  }

  runApp(AuraMediaApp(state: state));
}
