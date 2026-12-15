import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Fa scorrere una banda chiara sugli skeleton figli ("sta caricando").
/// Un solo controller per gruppo di skeleton. Con le animazioni ridotte i
/// figli restano fermi.
///
/// Adattato dal template `animation/shimmer_loading` di Flutter Templates
/// (MIT, https://fluttertemplates.dev/r/LICENSE).
class VistaShimmer extends StatefulWidget {
  const VistaShimmer({super.key, required this.child});
  final Widget child;

  @override
  State<VistaShimmer> createState() => _VistaShimmerState();
}

class _VistaShimmerState extends State<VistaShimmer>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: VistaMotion.shimmer,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (VistaMotion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (VistaMotion.reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) => LinearGradient(
          colors: const [
            VistaColors.surface,
            VistaColors.surfaceHigh,
            VistaColors.surface,
          ],
          stops: const [0.35, 0.5, 0.65],
          transform: _Slide(_c.value * 2 - 1),
        ).createShader(r),
        child: child,
      ),
    );
  }
}

class _Slide extends GradientTransform {
  const _Slide(this.slide);
  final double slide;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * slide, 0, 0);
}
