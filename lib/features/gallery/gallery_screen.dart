import 'dart:io';

import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../photo/photo_screen.dart';

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  Future<List<File>>? _photosFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _photosFuture ??= AppScope.of(context).photos.list();
  }

  void _refresh() {
    setState(() => _photosFuture = AppScope.of(context).photos.list());
  }

  Future<void> _openPhoto(File photo) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => PhotoScreen(photo: photo)));
    _refresh();
  }

  Future<void> _openSystemGallery() async {
    try {
      await AppScope.of(context).photos.openSystemGallery();
    } catch (error) {
      _snack('Не удалось открыть галерею: $error');
    }
  }

  Future<void> _deletePhoto(File photo) async {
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
      await AppScope.of(context).photos.delete(photo);
      _refresh();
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
      appBar: AppBar(
        title: const Text('Галерея'),
        actions: [
          IconButton(
            onPressed: _openSystemGallery,
            tooltip: 'Открыть галерею устройства',
            icon: const Icon(Icons.open_in_new),
          ),
        ],
      ),
      body: FutureBuilder<List<File>>(
        future: _photosFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return _message(
              icon: Icons.error_outline,
              title: 'Не удалось прочитать фото',
              subtitle: '${snapshot.error}',
            );
          }

          final photos = snapshot.data ?? const <File>[];
          if (photos.isEmpty) {
            return _message(
              icon: Icons.photo_camera_outlined,
              title: 'Пока нет снимков',
              subtitle: 'Сделайте первое фото и оно появится здесь.',
              action: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('К камере'),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: photos.length,
              itemBuilder: (context, index) {
                final photo = photos[index];
                final isAi = photo.uri.pathSegments.last.startsWith('AI_');
                return GestureDetector(
                  onTap: () => _openPhoto(photo),
                  onLongPress: () => _deletePhoto(photo),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.file(
                          photo,
                          fit: BoxFit.cover,
                          cacheWidth: 360,
                          errorBuilder: (_, _, _) => const ColoredBox(
                            color: Color(0xFF1A1A1E),
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: Colors.white38,
                            ),
                          ),
                        ),
                        if (isAi)
                          const Positioned(
                            left: 6,
                            top: 6,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.all(
                                  Radius.circular(8),
                                ),
                              ),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                child: Text(
                                  'AI',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _message({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? action,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Colors.white38),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54),
            ),
            if (action != null) ...[const SizedBox(height: 20), action],
          ],
        ),
      ),
    );
  }
}
