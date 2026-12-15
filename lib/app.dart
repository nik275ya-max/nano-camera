import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'config/theme.dart';
import 'data/nano_banana_api.dart';
import 'data/photo_repository.dart';
import 'data/settings_repository.dart';
import 'features/camera/camera_screen.dart';

class NanoCameraApp extends StatefulWidget {
  const NanoCameraApp({
    super.key,
    required this.settings,
    required this.photos,
  });

  final SettingsRepository settings;
  final PhotoRepository photos;

  @override
  State<NanoCameraApp> createState() => _NanoCameraAppState();
}

class _NanoCameraAppState extends State<NanoCameraApp> {
  late final NanoBananaApi _api = NanoBananaApi(
    apiKeyProvider: () => widget.settings.apiKey,
  );

  @override
  Widget build(BuildContext context) {
    return AppScope(
      settings: widget.settings,
      photos: widget.photos,
      api: _api,
      child: MaterialApp(
        title: 'Nano Camera',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const CameraScreen(),
      ),
    );
  }
}
