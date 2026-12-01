import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/motion/cover_motion.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Holds the image actually displayed by a collection card, including its
/// cache sizing, so opening the card does not have to resolve a second image.
class CollectionCoverAnchor {
  CollectionCoverAnchor(this.tag);

  final String tag;
  (String?, ImageProvider)? _displayed;

  CoverTransitionData? motion(BuildContext context, String? url) {
    final displayed = _displayed;
    if (displayed == null ||
        displayed.$1 != url ||
        !Pref.coverPageTransition ||
        MediaQuery.disableAnimationsOf(context)) {
      return null;
    }
    return CoverTransitionData(
      tag: tag,
      image: displayed.$2,
      radius: Style.mdRadius,
    );
  }

  Widget thumbnail(
    BuildContext context, {
    required String? url,
    required double width,
    required double height,
    bool legacyHero = false,
  }) {
    final continuous =
        Pref.coverPageTransition && !MediaQuery.disableAnimationsOf(context);
    final image = NetworkImgLayer(
      src: url,
      width: width,
      height: height,
      onImageReady: continuous ? (image) => _displayed = (url, image) : null,
    );
    if (!continuous &&
        (!legacyHero || MediaQuery.disableAnimationsOf(context))) {
      return image;
    }
    return Hero(
      tag: tag,
      curve: CoverTransitionData.motionCurve,
      transitionOnUserGestures: true,
      child: image,
    );
  }

  Future<Object?>? openFolder(BuildContext context, FavFolderInfo folder) {
    final cover = motion(context, folder.cover);
    return Get.toNamed(
      '/favDetail',
      arguments: {'folder': folder, 'coverTransition': ?cover},
      parameters: {
        'mediaId': folder.id.toString(),
        'heroTag': tag,
      },
    );
  }

  CoverTransitionData? videoMotion(
    BuildContext context,
    String? url,
    Dimension? dimension,
  ) {
    final cover = motion(context, url);
    final width = dimension?.width, height = dimension?.height;
    if (cover == null ||
        width == null ||
        height == null ||
        width <= 0 ||
        height <= 0 ||
        PlPlayerController.instance?.videoController != null) {
      return null;
    }
    final portrait = CoverTransitionData.portraitAspectRatio(width, height);
    if (width <= height && portrait == null) return null;
    return CoverTransitionData(
      tag: tag,
      image: cover.image,
      radius: cover.radius,
      contentAspectRatio: portrait,
    );
  }
}
