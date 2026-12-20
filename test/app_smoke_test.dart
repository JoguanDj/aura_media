import 'package:aura_media/src/app/app.dart';
import 'package:aura_media/src/services/library_service.dart';
import 'package:aura_media/src/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('AuraMedia shell renders desktop layout', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final AppState state = AppState(LibraryService());
    // Pre-mark ready to avoid async init / plugins in test.
    state.ready = true;
    state.downloadDir = r'C:\Music\AuraMedia';

    await tester.pumpWidget(
      AuraMediaApp(state: state, splashDuration: Duration.zero),
    );
    await tester.pump();

    expect(find.text('AuraMedia'), findsWidgets);
    expect(find.textContaining('Tu música.'), findsOneWidget);
    expect(find.text('Biblioteca'), findsWidgets);
    expect(find.text('Cola'), findsWidgets);
    expect(find.text('Nueva lista'), findsWidgets);
    expect(find.text('Importar'), findsWidgets);
  });
}
