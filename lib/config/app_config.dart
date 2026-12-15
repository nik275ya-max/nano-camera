/// Central place for values that describe the PlusVibe / Nano Banana 3 setup.
class AppConfig {
  const AppConfig._();

  /// Base address of the OpenAI-compatible API.
  static const String baseUrl = 'https://plusvibeapi.ru';

  /// Image model used for every edit (catalog id).
  static const String imageModel = 'nano-banana-3';

  /// Approximate price shown in the UI (catalog: from 2.71 RUB per image).
  static const String priceNote = 'от 2,71 \u20BD за изображение';

  /// Key used for [FlutterSecureStorage].
  static const String apiKeyStorageKey = 'plusvibe_api_key';

  /// Album name used when the photo is copied to the system gallery.
  static const String galleryAlbum = 'NanoCamera';

  /// Settings keys.
  static const String aiEnabledStorageKey = 'ai_generation_enabled';
  static const String aiPromptStorageKey = 'ai_generation_prompt';

  static const String defaultAiPrompt =
      'Сделай фото более чётким и красивым, улучши освещение и цвета.';

  static const Duration pollInterval = Duration(seconds: 3);
  static const Duration pollTimeout = Duration(seconds: 180);
  static const Duration requestTimeout = Duration(seconds: 90);
}
