import 'package:flutter/widgets.dart';

import 'data/nano_banana_api.dart';
import 'data/photo_repository.dart';
import 'data/settings_repository.dart';

/// Exposes the app services to every route.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.settings,
    required this.photos,
    required this.api,
    required super.child,
  });

  final SettingsRepository settings;
  final PhotoRepository photos;
  final NanoBananaApi api;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) {
    return settings != oldWidget.settings ||
        photos != oldWidget.photos ||
        api != oldWidget.api;
  }
}
