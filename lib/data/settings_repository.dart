import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.dart';

/// Keeps app settings in the platform secure storage.
class SettingsRepository extends ChangeNotifier {
  SettingsRepository({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  final FlutterSecureStorage _storage;

  String _apiKey = '';
  bool _aiEnabled = false;
  String _aiPrompt = AppConfig.defaultAiPrompt;
  bool _loaded = false;

  String get apiKey => _apiKey;
  bool get isLoaded => _loaded;
  bool get hasApiKey => _apiKey.trim().isNotEmpty;
  bool get aiEnabled => _aiEnabled;
  String get aiPrompt => _aiPrompt;
  String get effectiveAiPrompt =>
      _aiPrompt.trim().isEmpty ? AppConfig.defaultAiPrompt : _aiPrompt.trim();
  bool get aiCaptureActive => _aiEnabled && hasApiKey;

  Future<void> load() async {
    String? storedKey;
    String? storedAiEnabled;
    String? storedPrompt;
    try {
      storedKey = await _storage.read(key: AppConfig.apiKeyStorageKey);
      storedAiEnabled = await _storage.read(key: AppConfig.aiEnabledStorageKey);
      storedPrompt = await _storage.read(key: AppConfig.aiPromptStorageKey);
    } catch (_) {
      // A broken keystore entry must not prevent the app from starting.
    }

    _apiKey = (storedKey ?? '').trim();
    _aiEnabled = storedAiEnabled == '1';
    final prompt = (storedPrompt ?? '').trim();
    _aiPrompt = prompt.isEmpty ? AppConfig.defaultAiPrompt : prompt;
    _loaded = true;
    notifyListeners();
  }

  Future<void> setApiKey(String value) async {
    _apiKey = value.trim();
    notifyListeners();

    try {
      if (_apiKey.isEmpty) {
        await _storage.delete(key: AppConfig.apiKeyStorageKey);
      } else {
        await _storage.write(key: AppConfig.apiKeyStorageKey, value: _apiKey);
      }
    } catch (error) {
      throw StateError('Не удалось сохранить ключ: $error');
    }
  }

  Future<void> setAiEnabled(bool value) async {
    _aiEnabled = value;
    notifyListeners();
    try {
      await _storage.write(
        key: AppConfig.aiEnabledStorageKey,
        value: value ? '1' : '0',
      );
    } catch (error) {
      throw StateError('Не удалось сохранить настройку: $error');
    }
  }

  Future<void> setAiPrompt(String value) async {
    final normalized = value.trim().isEmpty
        ? AppConfig.defaultAiPrompt
        : value.trim();
    _aiPrompt = normalized;
    notifyListeners();
    try {
      await _storage.write(
        key: AppConfig.aiPromptStorageKey,
        value: normalized,
      );
    } catch (error) {
      throw StateError('Не удалось сохранить промпт: $error');
    }
  }
}
