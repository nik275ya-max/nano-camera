import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../gallery/gallery_screen.dart';
import '../photo/photo_screen.dart';
import '../settings/settings_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const [];
  CameraController? _controller;
  int _cameraIndex = 0;
  FlashMode _flashMode = FlashMode.off;
  bool _initializing = true;
  bool _takingPicture = false;
  String? _error;
  File? _lastPhoto;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    _controller = null;
    unawaited(controller?.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      final controller = _controller;
      if (controller == null) return;
      _controller = null;
      unawaited(controller.dispose());
      if (mounted) {
        setState(() => _initializing = true);
      }
      return;
    }

    if (state == AppLifecycleState.resumed &&
        _controller == null &&
        _cameras.isNotEmpty) {
      unawaited(
        _initController(_cameras[_cameraIndex]).catchError((Object error) {
          if (mounted) {
            _fail(
              error is CameraException
                  ? _cameraErrorText(error)
                  : 'Не удалось запустить камеру: $error',
            );
          }
        }),
      );
    }
  }

  Future<void> _bootstrap() async {
    if (mounted) {
      setState(() {
        _initializing = true;
        _error = null;
      });
    }

    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
        _fail('Камера не найдена на этом устройстве.');
        return;
      }

      _cameras = cameras;
      _cameraIndex = cameras.indexWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
      );
      if (_cameraIndex < 0) _cameraIndex = 0;

      await _initController(cameras[_cameraIndex]);
      await _refreshLatestPhoto();
    } on CameraException catch (error) {
      _fail(_cameraErrorText(error));
    } catch (error) {
      _fail('Не удалось запустить камеру: $error');
    }
  }

  Future<void> _initController(CameraDescription description) async {
    final previous = _controller;
    _controller = null;
    await previous?.dispose();

    final controller = CameraController(
      description,
      ResolutionPreset.max,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await controller.initialize();
      await controller.setFlashMode(_flashMode);
    } catch (_) {
      await controller.dispose();
      rethrow;
    }

    if (!mounted) {
      await controller.dispose();
      return;
    }

    setState(() {
      _controller = controller;
      _initializing = false;
      _error = null;
    });
  }

  Future<void> _refreshLatestPhoto() async {
    if (!mounted) return;
    final latest = await AppScope.of(context).photos.latest();
    if (!mounted) return;
    if (latest?.path != _lastPhoto?.path) {
      setState(() => _lastPhoto = latest);
    }
  }

  Future<void> _takePicture() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _takingPicture) {
      return;
    }

    final scope = AppScope.of(context);
    final photos = scope.photos;
    final aiActive = scope.settings.aiCaptureActive;
    final silent = aiActive;

    // In AI mode keep the UI indistinguishable from a normal idle camera.
    if (!silent) {
      setState(() => _takingPicture = true);
    } else {
      _takingPicture = true;
    }

    try {
      final shot = await controller.takePicture();

      File file;
      if (aiActive) {
        // Take a normal photo first, then silently replace it with the
        // AI-processed result. No prompts, no extra dialogs.
        file = await photos.addCaptured(shot);
        if (mounted) {
          setState(() => _lastPhoto = file);
        }

        try {
          final bytes = await file.readAsBytes();
          final result = await scope.api.editImage(
            imageBytes: bytes,
            prompt: scope.settings.effectiveAiPrompt,
            mimeType: _mimeTypeFor(file.path),
          );

          final processed = await photos.addBytes(
            result.bytes,
            prefix: 'IMG',
            extension: _extensionFor(result.bytes),
          );
          try {
            await photos.delete(file);
          } catch (_) {
            // Best effort: the processed photo is the one we keep.
          }
          file = processed;
        } catch (_) {
          // Silent mode: keep no broken state visible; remove the original so
          // only an AI-processed photo is ever kept.
          try {
            await photos.delete(file);
          } catch (_) {}
          if (mounted && _lastPhoto?.path == file.path) {
            setState(() => _lastPhoto = null);
            unawaited(_refreshLatestPhoto());
          }
          return;
        }
      } else {
        file = await photos.addCaptured(shot);
      }

      try {
        await photos.saveToGallery(file);
      } catch (_) {
        if (!silent) {
          _showSnack(
            'Фото сохранено в приложении, но не в галерее устройства. '
            'Разрешите доступ в настройках Android.',
          );
        }
      }

      if (!mounted) return;
      setState(() => _lastPhoto = file);

      if (!silent) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => PhotoScreen(photo: file)),
        );
        await _refreshLatestPhoto();
      }
    } on CameraException catch (error) {
      if (!silent) _showSnack(_cameraErrorText(error));
    } catch (error) {
      if (!silent) _showSnack('Не удалось сохранить фото: $error');
    } finally {
      if (mounted) {
        if (_takingPicture) {
          setState(() => _takingPicture = false);
        }
      } else {
        _takingPicture = false;
      }
    }
  }

  String _mimeTypeFor(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.heic') || lower.endsWith('.heif')) return 'image/heic';
    return 'image/jpeg';
  }

  String _extensionFor(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'jpg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'webp';
    }
    return 'jpg';
  }

  Future<void> _cycleFlash() async {
    final controller = _controller;
    if (controller == null) return;

    final next = switch (_flashMode) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.torch,
      _ => FlashMode.off,
    };

    try {
      await controller.setFlashMode(next);
      if (mounted) setState(() => _flashMode = next);
    } catch (_) {
      _showSnack('Не удалось переключить вспышку.');
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2) return;

    final next = (_cameraIndex + 1) % _cameras.length;
    setState(() {
      _cameraIndex = next;
      _initializing = true;
    });

    try {
      await _initController(_cameras[next]);
    } on CameraException catch (error) {
      _fail(_cameraErrorText(error));
    } catch (error) {
      _fail('Не удалось переключить камеру: $error');
    }
  }

  Future<void> _openPhoto(File photo) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => PhotoScreen(photo: photo)));
    await _refreshLatestPhoto();
  }

  Future<void> _openGallery() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const GalleryScreen()));
    await _refreshLatestPhoto();
  }

  Future<void> _openSettings() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _initializing = false;
    });
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _cameraErrorText(CameraException error) {
    return switch (error.code) {
      'CameraAccessDenied' ||
      'CameraAccessDeniedWithoutPrompt' ||
      'CameraAccessRestricted' =>
        'Нет доступа к камере. Разрешите его в настройках Android.',
      _ => 'Ошибка камеры: ${error.description ?? error.code}',
    };
  }

  FlashIcon _flashIcon() {
    return switch (_flashMode) {
      FlashMode.auto => const FlashIcon(Icons.flash_auto, 'Вспышка: авто'),
      FlashMode.torch => const FlashIcon(Icons.flash_on, 'Вспышка: включена'),
      _ => const FlashIcon(Icons.flash_off, 'Вспышка: выключена'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (ready) _CameraPreview(controller: controller) else _placeholder(),

          // Readability gradients.
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.center,
                  colors: [Color(0x99000000), Color(0x00000000)],
                ),
              ),
            ),
          ),
          const IgnorePointer(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                height: 220,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Color(0xB3000000), Color(0x00000000)],
                    ),
                  ),
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [_topBar(), const Spacer(), _bottomBar(ready)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeholder() {
    if (_initializing) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_outlined,
                size: 56,
                color: Colors.white54,
              ),
              const SizedBox(height: 16),
              Text(
                _error ?? 'Камера недоступна',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _bootstrap,
                child: const Text('Повторить'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    final flash = _flashIcon();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          _roundButton(
            icon: Icons.photo_library_outlined,
            tooltip: 'Галерея',
            onPressed: _openGallery,
          ),
          const Spacer(),
          _roundButton(
            icon: flash.icon,
            tooltip: flash.tooltip,
            onPressed: _cycleFlash,
          ),
          const SizedBox(width: 8),
          _roundButton(
            icon: Icons.flip_camera_android,
            tooltip: 'Сменить камеру',
            onPressed: _switchCamera,
          ),
          const SizedBox(width: 8),
          _roundButton(
            icon: Icons.settings_outlined,
            tooltip: 'Настройки',
            onPressed: _openSettings,
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(bool ready) {
    final photo = _lastPhoto;

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GestureDetector(
            onTap: photo == null ? null : () => _openPhoto(photo),
            child: Container(
              width: 58,
              height: 58,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white30),
                color: Colors.white10,
              ),
              child: photo == null
                  ? const Icon(
                      Icons.photo_library_outlined,
                      color: Colors.white54,
                      size: 24,
                    )
                  : Image.file(
                      photo,
                      fit: BoxFit.cover,
                      cacheWidth: 174,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white54,
                      ),
                    ),
            ),
          ),
          _shutter(enabled: ready && !_takingPicture),
          const SizedBox(width: 58),
        ],
      ),
    );
  }

  Widget _shutter({required bool enabled}) {
    return Semantics(
      button: true,
      label: 'Сделать фото',
      child: GestureDetector(
        onTap: enabled ? _takePicture : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: enabled ? 1 : 0.5,
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 4),
            ),
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: _takingPicture ? 28 : 66,
                height: _takingPicture ? 28 : 66,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _roundButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, color: Colors.white),
      style: IconButton.styleFrom(
        backgroundColor: Colors.black.withValues(alpha: 0.35),
        foregroundColor: Colors.white,
      ),
    );
  }
}

class FlashIcon {
  const FlashIcon(this.icon, this.tooltip);
  final IconData icon;
  final String tooltip;
}

class _CameraPreview extends StatelessWidget {
  const _CameraPreview({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    final preview = controller.value.previewSize;
    if (preview == null) {
      return const ColoredBox(color: Colors.black);
    }

    // The preview size is reported in landscape orientation, so the sides are
    // swapped to fill a portrait screen without black bars.
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: preview.height,
          height: preview.width,
          child: CameraPreview(controller),
        ),
      ),
    );
  }
}
