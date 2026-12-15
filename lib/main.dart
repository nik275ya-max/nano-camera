import 'package:flutter/material.dart';

import 'app.dart';
import 'data/photo_repository.dart';
import 'data/settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settings = SettingsRepository();
  await settings.load();

  runApp(NanoCameraApp(settings: settings, photos: PhotoRepository()));
}
