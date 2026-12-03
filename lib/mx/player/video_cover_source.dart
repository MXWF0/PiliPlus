import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/motion/cover_motion.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

/// Shares the cover actually painted by a custom video card with the player.
class VideoCoverSource extends StatefulWidget {
  const VideoCoverSource({
    super.key,
    required this.identity,
    required this.builder,
  });

  final Object identity;
  final Widget Function(BuildContext, VideoCoverAnchor) builder;

  @override
  State<VideoCoverSource> createState() => _VideoCoverSourceState();
}

class _VideoCoverSourceState extends State<VideoCoverSource> {
  VideoCoverAnchor _anchor = VideoCoverAnchor();

  @override
  void didUpdateWidget(VideoCoverSource oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.identity != widget.identity) {
      _anchor = VideoCoverAnchor();
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _anchor);
}

class VideoCoverAnchor {
  final _tag = Object();
  ImageProvider? _image;
  BorderRadius _radius = Style.mdRadius;

  Widget thumbnail(
    BuildContext context, {
    required String? src,
    required double width,
    required double height,
    BorderRadius borderRadius = Style.mdRadius,
  }) {
    final enabled =
        Pref.coverPageTransition && !MediaQuery.disableAnimationsOf(context);
    final image = NetworkImgLayer(
      src: src,
      width: width,
      height: height,
      borderRadius: borderRadius,
      getPlaceHolderImage: enabled ? () => _image : null,
      onImageReady: enabled
          ? (provider) {
              _image = provider;
              _radius = borderRadius;
            }
          : null,
    );
    return enabled
        ? Hero(
            tag: _tag,
            curve: CoverTransitionData.motionCurve,
            reverseCurve: CoverTransitionData.motionCurve,
            flightShuttleBuilder: CoverTransitionData.flight,
            child: image,
          )
        : image;
  }

  CoverTransitionData? motion(BuildContext context, Dimension? dimension) {
    final image = _image;
    if (image == null ||
        !Pref.coverPageTransition ||
        MediaQuery.disableAnimationsOf(context)) {
      return null;
    }
    final portrait = CoverTransitionData.portraitAspectRatio(
      dimension?.width,
      dimension?.height,
    );
    if (dimension?.isVertical == true && portrait == null) return null;
    return CoverTransitionData(
      tag: _tag,
      image: image,
      radius: _radius,
      contentAspectRatio: portrait,
    );
  }
}
