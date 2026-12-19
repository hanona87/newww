import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visionassist/data/gallery_repository.dart';
import 'package:visionassist/models/app_settings.dart';
import 'package:visionassist/services/app_services.dart';
import 'package:visionassist/services/device_bridge.dart';
import 'package:visionassist/services/model_loader.dart';
import 'package:visionassist/services/speech_service.dart';
import 'package:visionassist/ui/app_shell.dart';

void main() {
  testWidgets('mock device lab emits and displays sensor messages', (
    tester,
  ) async {
    final bridge = MockDeviceBridge();
    await tester.pumpWidget(
      VisionAssistApp(
        initialSettings: const AppSettings(onboardingComplete: true),
        services: AppServices(
          gallery: InMemoryGalleryRepository(),
          deviceBridge: bridge,
          speech: RecordingSpeechService(),
          modelLoader: ModelLoader(),
        ),
      ),
    );

    await tester.tap(find.text('Test Lab'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect mock device'));
    await tester.pumpAndSettle();
    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChangeEnd!(25);
    await tester.pumpAndSettle();

    expect(find.text('Critical: 25 cm'), findsOneWidget);
    expect(find.textContaining('Distance: 25 cm'), findsOneWidget);
    await bridge.close();
  });
}
