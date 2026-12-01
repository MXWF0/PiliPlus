import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/common/widgets/motion/cover_motion.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:synchronized/synchronized.dart';
import 'package:uuid/uuid.dart';

class MainWallpaper {
  MainWallpaper(Directory supportDirectory)
    : _file = File(path.join(supportDirectory.path, 'main_wallpaper.png')) {
    selected = ValueNotifier(_file.existsSync() ? _file : null);
  }

  static final instance = MainWallpaper(Directory(appSupportDirPath));
  static const maxInputBytes = 24 * 1024 * 1024;
  static const _maxEdge = 1920;

  final File _file;
  final _writes = Lock();
  late final ValueNotifier<File?> selected;

  Future<void> replace(Uint8List bytes) => _writes.synchronized(() async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final ByteData encoded;
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        final width = descriptor.width;
        final height = descriptor.height;
        final codec = await descriptor.instantiateCodec(
          targetWidth: width >= height && width > _maxEdge ? _maxEdge : null,
          targetHeight: height > width && height > _maxEdge ? _maxEdge : null,
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            encoded =
                await frame.image.toByteData(format: .png) ??
                (throw const FormatException('无法编码图片'));
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } on Exception catch (error) {
      throw FormatException('无法处理这张图片', error);
    } finally {
      buffer.dispose();
    }

    await _file.parent.create(recursive: true);
    final pending = File('${_file.path}.${const Uuid().v4()}.tmp');
    try {
      await pending.writeAsBytes(
        encoded.buffer.asUint8List(
          encoded.offsetInBytes,
          encoded.lengthInBytes,
        ),
        flush: true,
      );
      await pending.rename(_file.path);
    } finally {
      try {
        await pending.delete();
      } on PathNotFoundException {
        // The file has already been renamed into place.
      }
    }
    await FileImage(_file).evict();
    selected.value = File(_file.path);
  });

  Future<void> remove() => _writes.synchronized(() async {
    try {
      await _file.delete();
    } on PathNotFoundException {
      // Removing the wallpaper is idempotent.
    }
    await FileImage(_file).evict();
    selected.value = null;
  });
}

class MainWallpaperImage extends StatelessWidget {
  const MainWallpaperImage({super.key, required this.file});

  final File file;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final wash = AdvancedMaterials.isEnabled(context)
        ? AdvancedMaterials.tint(colors)
        : colors.surface;
    final image = Image.file(
      file,
      key: ObjectKey(file),
      fit: .cover,
      excludeFromSemantics: true,
      color: wash.withValues(alpha: 0.80),
      colorBlendMode: .srcATop,
      errorBuilder: (_, _, _) => ColoredBox(color: colors.surface),
    );
    return FadeTransition(
      opacity:
          CoverUnderlayProgress.maybeOf(context) ?? kAlwaysCompleteAnimation,
      child: image,
    );
  }
}
