import 'package:material_ui/material_ui.dart';

import 'app/service_locator.dart';
import 'ui/app_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VisionAssistBootstrap());
}

class VisionAssistBootstrap extends StatefulWidget {
  const VisionAssistBootstrap({super.key});

  @override
  State<VisionAssistBootstrap> createState() => _VisionAssistBootstrapState();
}

class _VisionAssistBootstrapState extends State<VisionAssistBootstrap> {
  late Future<ServiceLocator> _bootstrap = ServiceLocator.initialize();

  void _retry() {
    setState(() => _bootstrap = ServiceLocator.initialize());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ServiceLocator>(
    future: _bootstrap,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return MaterialApp(
          home: Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, size: 56),
                      const SizedBox(height: 16),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          'Local startup failed: ${snapshot.error}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _retry,
                        child: const Text('Retry startup'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }
      if (!snapshot.hasData) {
        return MaterialApp(
          home: Scaffold(
            body: Center(
              child: Semantics(
                liveRegion: true,
                label: 'Loading local database and AI configuration',
                child: const CircularProgressIndicator(),
              ),
            ),
          ),
        );
      }
      final locator = snapshot.data!;
      return VisionAssistApp(
        services: locator.services,
        initialSettings: locator.settings,
      );
    },
  );
}
