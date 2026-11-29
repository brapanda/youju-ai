import 'dart:io';

// Mapbox-specific Gradle mutations were removed. Generated Flutter AGP settings
// are retained; Maps key is provided through a Gradle property or environment.
void main() {
  final root = File.fromUri(Platform.script).parent.parent;
  final manifest = File(
    '${root.path}/android/app/src/main/AndroidManifest.xml',
  );
  if (!manifest.existsSync()) {
    stderr.writeln(
      'Generate the Android runner with flutter create --no-pub first.',
    );
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'Google Maps runner is checked in. Configure GOOGLE_MAPS_API_KEY, '
    'then run with --dart-define=GOOGLE_MAPS_ENABLED=true.',
  );
}
