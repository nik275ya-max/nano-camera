import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';

import '../../app_scope.dart';

class PhotoScreen extends StatefulWidget {
  const PhotoScreen({super.key, required this.photo});

  final File photo;

  @override
  State<PhotoScreen> createState() => _PhotoScreenState();
}

class _PhotoScreenState extends State<PhotoScreen> {
  late final File _current = widget.photo;
  bool _saving = false;

  bool get _isAi => _current.uri.pathSegments.last.startsWith('AI_');

  Future<void> _saveToGallery() async {
    setState(() => _saving = true);
    try {
      await AppScope.of(context).photos.saveToGallery(_current);
      _snack('Фото сохранено в галерею устройства.');
    } on GalException catch (error) {
      _snack(
        error.type == GalExceptionType.permissionDenied
            ? 'Нет доступа к галерее. Разрешите его в настройках Android.'
            : 'Не удалось сохранить: ${error.platformException.message ?? error.type}',
      );
    } catch (error) {
      _snack('Не удалось сохранить: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить фото?'),
        content: const Text(
          'Фото будет удалено из приложения. Копия в галерее устройства '
          'останется.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await AppScope.of(context).photos.delete(_current);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      _snack('Не удалось удалить: $error');
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(_isAi ? 'AI-фото' : 'Снимок'),
        actions: [
          IconButton(
            onPressed: _delete,
            tooltip: 'Удалить',
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: InteractiveViewer(
        maxScale: 5,
        child: Center(
          child: Image.file(
            _current,
            key: ValueKey(_current.path),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Не удалось открыть файл',
                style: TextStyle(color: Colors.white70),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: FilledButton.icon(
            onPressed: _saving ? null : _saveToGallery,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_alt),
            label: Text(_saving ? 'Сохраняем…' : 'Сохранить в галерею'),
          ),
        ),
      ),
    );
  }
}
