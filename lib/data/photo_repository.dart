import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../config/app_config.dart';

/// Stores every photo inside the app sandbox so the gallery survives
/// restarts, and mirrors selected photos into the system gallery.
class PhotoRepository {
  Directory? _directory;

  Future<Directory> _ensureDirectory() async {
    final cached = _directory;
    if (cached != null) return cached;

    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'photos'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _directory = dir;
    return dir;
  }

  Future<List<File>> list() async {
    final dir = await _ensureDirectory();
    final files = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File && _isImage(entity.path)) {
        files.add(entity);
      }
    }

    final stamps = await Future.wait(
      files.map((file) async {
        try {
          return (await file.stat()).modified;
        } catch (_) {
          return DateTime.fromMillisecondsSinceEpoch(0);
        }
      }),
    );

    final entries = [
      for (var i = 0; i < files.length; i++) (files[i], stamps[i]),
    ];
    entries.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final entry in entries) entry.$1];
  }

  Future<File?> latest() async {
    final photos = await list();
    return photos.isEmpty ? null : photos.first;
  }

  Future<File> addCaptured(XFile source) async {
    final dir = await _ensureDirectory();
    final target = File(p.join(dir.path, 'IMG_${_stamp(DateTime.now())}.jpg'));
    await source.saveTo(target.path);
    return target;
  }

  Future<File> addBytes(
    Uint8List bytes, {
    String prefix = 'AI',
    String extension = 'png',
  }) async {
    final dir = await _ensureDirectory();
    final target = File(
      p.join(dir.path, '${prefix}_${_stamp(DateTime.now())}.$extension'),
    );
    await target.writeAsBytes(bytes, flush: true);
    return target;
  }

  Future<void> delete(File file) async {
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Copies the file into the system photo gallery.
  /// Throws [GalException] when the permission is denied.
  Future<void> saveToGallery(File file) {
    return Gal.putImage(file.path, album: AppConfig.galleryAlbum);
  }

  Future<void> openSystemGallery() => Gal.open();

  bool _isImage(String path) {
    final extension = p.extension(path).toLowerCase();
    return extension == '.jpg' || extension == '.jpeg' || extension == '.png';
  }

  String _stamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}_'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}_'
        '${time.millisecond.toString().padLeft(3, '0')}';
  }
}
