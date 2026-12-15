import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

class NanoBananaException implements Exception {
  const NanoBananaException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

class ImageEditResult {
  const ImageEditResult({
    required this.bytes,
    required this.jobId,
    this.priceRub,
  });

  final Uint8List bytes;
  final String jobId;
  final double? priceRub;
}

/// Thin client for the PlusVibe media API (Nano Banana 3).
///
/// Generation is asynchronous: `POST /api/media/generate` returns a job id and
/// `GET /api/media/jobs/{id}` is polled until the result URL is ready.
class NanoBananaApi {
  NanoBananaApi({required this.apiKeyProvider, http.Client? client})
    : _client = client ?? http.Client();

  final String Function() apiKeyProvider;
  final http.Client _client;

  Map<String, String> get _headers => {
    'Authorization': 'Bearer ${apiKeyProvider().trim()}',
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  /// Returns the current account balance in RUB.
  Future<double> fetchBalance() async {
    _requireKey();
    final http.Response response;
    try {
      response = await _client
          .get(Uri.parse('${AppConfig.baseUrl}/v1/balance'), headers: _headers)
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw NanoBananaException('Сервер не ответил. Проверьте интернет.');
    }

    final data = _decode(response);
    if (response.statusCode != 200) {
      throw _error(response, data);
    }
    return _asDouble(data['balance_rub']) ?? 0;
  }

  Future<ImageEditResult> editImage({
    required Uint8List imageBytes,
    required String prompt,
    String mimeType = 'image/jpeg',
    String aspectRatio = 'auto',
    String resolution = '1K',
    bool transparentBackground = false,
    void Function(Duration elapsed)? onProgress,
    bool Function()? isCancelled,
  }) async {
    _requireKey();

    if (isCancelled?.call() ?? false) {
      throw const NanoBananaException(
        'Ожидание генерации прервано.',
        code: 'cancelled',
      );
    }

    final body = jsonEncode({
      'model': AppConfig.imageModel,
      'prompt': prompt,
      'opts': {
        'aspect_ratio': aspectRatio,
        'resolution': resolution,
        'background': transparentBackground ? 'transparent' : 'auto',
        'input_base64': ['data:$mimeType;base64,${base64Encode(imageBytes)}'],
      },
    });

    final http.Response created;
    try {
      created = await _client
          .post(
            Uri.parse('${AppConfig.baseUrl}/api/media/generate'),
            headers: _headers,
            body: body,
          )
          .timeout(AppConfig.requestTimeout);
    } on TimeoutException {
      throw NanoBananaException(
        'Сервер не принял задачу за 90 секунд. Повторите попытку.',
      );
    }

    final createdData = _decode(created);
    if (created.statusCode != 200 && created.statusCode != 202) {
      throw _error(created, createdData);
    }

    final jobId = createdData['jobId']?.toString() ?? '';
    if (jobId.isEmpty) {
      throw NanoBananaException('Сервер не вернул идентификатор задачи.');
    }

    var priceRub = _asDouble(createdData['priceRub']);
    final resultUrl = await _waitForResult(jobId, onProgress, (price) {
      if (price != null) priceRub = price;
    }, isCancelled);

    final http.Response image;
    try {
      image = await _client
          .get(Uri.parse(resultUrl))
          .timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw NanoBananaException('Не удалось скачать готовое изображение.');
    }
    if (image.statusCode != 200) {
      throw NanoBananaException(
        'Не удалось скачать результат (${image.statusCode}).',
      );
    }

    return ImageEditResult(
      bytes: image.bodyBytes,
      jobId: jobId,
      priceRub: priceRub,
    );
  }

  Future<String> _waitForResult(
    String jobId,
    void Function(Duration elapsed)? onProgress,
    void Function(double? priceRub) onPrice,
    bool Function()? isCancelled,
  ) async {
    final started = DateTime.now();
    final jobsUri = Uri.parse('${AppConfig.baseUrl}/api/media/jobs/$jobId');

    while (true) {
      if (isCancelled?.call() ?? false) {
        throw const NanoBananaException(
          'Ожидание генерации прервано.',
          code: 'cancelled',
        );
      }

      final elapsed = DateTime.now().difference(started);
      onProgress?.call(elapsed);

      if (elapsed > AppConfig.pollTimeout) {
        throw NanoBananaException(
          'Генерация не завершилась за ${AppConfig.pollTimeout.inMinutes} мин. '
          'Попробуйте ещё раз.',
        );
      }

      final http.Response response;
      try {
        response = await _client
            .get(jobsUri, headers: _headers)
            .timeout(const Duration(seconds: 30));
      } on TimeoutException {
        throw NanoBananaException('Сервер перестал отвечать. Повторите.');
      }

      final data = _decode(response);
      if (response.statusCode != 200) {
        throw _error(response, data);
      }

      onPrice(_asDouble(data['priceRub']));
      final status = (data['status'] ?? '').toString().toLowerCase();

      if (status == 'success') {
        final urls = data['resultUrls'];
        if (urls is List && urls.isNotEmpty) {
          return urls.first.toString();
        }
        throw NanoBananaException('Генерация завершилась без результата.');
      }

      if (status == 'fail' ||
          status == 'failed' ||
          status == 'error' ||
          status == 'canceled' ||
          status == 'cancelled') {
        final message = (data['failMsg'] ?? data['error'] ?? data['message'])
            ?.toString();
        throw NanoBananaException(
          message?.trim().isNotEmpty == true
              ? message!
              : 'Не удалось сгенерировать изображение. Повторите попытку.',
        );
      }

      await Future<void>.delayed(AppConfig.pollInterval);
    }
  }

  void _requireKey() {
    if (apiKeyProvider().trim().isEmpty) {
      throw NanoBananaException(
        'Не задан API-ключ PlusVibe. Откройте настройки и вставьте ключ.',
      );
    }
  }

  Map<String, dynamic> _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return const {};
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) return decoded;
      return {'data': decoded};
    } catch (_) {
      return {'raw': utf8.decode(response.bodyBytes, allowMalformed: true)};
    }
  }

  NanoBananaException _error(
    http.Response response,
    Map<String, dynamic> data,
  ) {
    String? apiMessage;
    String? apiCode;

    final error = data['error'];
    if (error is Map) {
      apiMessage = error['message']?.toString();
      apiCode = error['code']?.toString() ?? error['type']?.toString();
    } else if (error is String) {
      apiMessage = error;
    }

    apiMessage ??=
        data['message']?.toString() ??
        data['failMsg']?.toString() ??
        data['raw']?.toString();
    apiCode ??= data['code']?.toString();

    final friendly = switch (response.statusCode) {
      400 => 'Запрос отклонён: проверьте параметры редактирования.',
      401 => 'Неверный или отозванный API-ключ (401).',
      402 => 'Недостаточно средств на балансе PlusVibe (402).',
      403 => 'Доступ запрещён (403).',
      404 => 'Модель или задача не найдены (404).',
      413 => 'Файл слишком большой (413).',
      422 => 'Сервер не принял параметры запроса (422).',
      429 => 'Слишком много запросов. Подождите и повторите (429).',
      502 => 'Провайдер не смог выполнить генерацию. Деньги не списаны.',
      503 => 'Модель временно недоступна. Попробуйте позже (503).',
      504 => 'Генерация не успела завершиться. Попробуйте ещё раз (504).',
      _ => null,
    };

    final hasMessage = apiMessage != null && apiMessage.trim().isNotEmpty;
    final message = friendly != null
        ? (hasMessage ? '$friendly\n$apiMessage' : friendly)
        : (hasMessage
              ? apiMessage.trim()
              : 'Ошибка сервера (${response.statusCode}).');

    return NanoBananaException(
      message,
      statusCode: response.statusCode,
      code: apiCode,
    );
  }

  double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.replaceAll(',', '.'));
    return null;
  }
}
