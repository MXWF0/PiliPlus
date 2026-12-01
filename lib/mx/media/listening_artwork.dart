import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:material_ui/material_ui.dart';

class ListeningArtwork extends StatelessWidget {
  const ListeningArtwork({super.key, required this.cover});

  final String cover;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF161618),
      child: Center(
        child: FractionallySizedBox(
          widthFactor: 0.86,
          heightFactor: 0.76,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 348),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: LayoutBuilder(
                  builder: (context, constraints) => NetworkImgLayer(
                    src: cover,
                    width: constraints.maxWidth,
                    height: constraints.maxHeight,
                    borderRadius: const .all(Radius.circular(14)),
                    fadeInDuration: Duration.zero,
                    fadeOutDuration: Duration.zero,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
