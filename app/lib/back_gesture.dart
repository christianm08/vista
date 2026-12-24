import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// Come sta una pagina durante un cambio: quanto si vede, dov'è, quanto è
/// grande e quanto è arrotondata. L'albero è sempre lo stesso: passare dalla
/// quiete al movimento non rifà la pagina.
class VistaPose extends StatelessWidget {
  const VistaPose({
    super.key,
    this.opacity = 1,
    this.offset = Offset.zero,
    this.scale = 1,
    this.radius = 0,
    required this.child,
  });

  final double opacity;
  final Offset offset;
  final double scale;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: opacity,
    child: Transform(
      alignment: Alignment.center,
      transform: Matrix4.translationValues(offset.dx, offset.dy, 0)
        ..scaleByDouble(scale, scale, 1, 1),
      child: Container(
        // Il filo del bordo: su un fondo quasi nero la pagina che si stacca
        // non si distinguerebbe da quella sotto.
        foregroundDecoration: BoxDecoration(
          border: radius == 0 ? null : Border.all(color: VistaColors.outline),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          clipBehavior: radius == 0 ? Clip.none : Clip.antiAlias,
          child: child,
        ),
      ),
    ),
  );
}

/// Il gesto Indietro di Android su una pagina: col dito si stringe, si
/// arrotonda e si scosta dal bordo da cui è partito; lasciata, svanisce
/// (misure delle linee guida di Android per il "predictive back").
class VistaBackDrag {
  VistaBackDrag(this._start) : _now = _start;

  final PredictiveBackEvent _start;
  PredictiveBackEvent _now;
  double? _released;

  void move(PredictiveBackEvent e) => _now = e;

  /// Il dito ha lasciato con il gesto arrivato a [progress].
  void release(double progress) => _released = progress;

  /// [t] è l'avanzamento del gesto; dopo il rilascio, quello dell'uscita.
  Widget apply(BuildContext context, double t, Widget child) {
    final size = MediaQuery.sizeOf(context);
    final p = _released ?? t;
    final out = _released == null ? 0.0 : VistaMotion.enter.transform(t);
    double reach(double side) =>
        side * VistaMotion.backShift - VistaMotion.backMargin;
    final dy =
        ((_now.touchOffset?.dy ?? 0) - (_start.touchOffset?.dy ?? 0)) /
        MediaQuery.devicePixelRatioOf(context) /
        size.height;
    return VistaPose(
      opacity: 1 - out,
      offset: Offset(
        reach(size.width) *
            (_start.swipeEdge == SwipeEdge.right ? -1 : 1) *
            (p + out),
        reach(size.height) * dy.clamp(-1, 1) * p,
      ),
      scale: 1 - (1 - VistaMotion.backScale) * p,
      radius: VistaRadius.panel * p,
      child: child,
    );
  }
}

/// Due contenuti della stessa pagina, uno dei quali Indietro porta via (una
/// sezione del telefono e la Home): col gesto di Android [behind] si vede già
/// sotto. Le chiavi di [child] e [behind] dicono chi è chi: quando [behind]
/// prende il posto di [child] resta com'è, senza ricominciare.
class VistaBackSwitcher extends StatefulWidget {
  const VistaBackSwitcher({
    super.key,
    required this.onBack,
    required this.behind,
    required this.child,
  });

  /// Cosa fa Indietro; `null` se qui non c'è dove tornare.
  final VoidCallback? onBack;
  final Widget behind;
  final Widget child;

  @override
  State<VistaBackSwitcher> createState() => _VistaBackSwitcherState();
}

class _VistaBackSwitcherState extends State<VistaBackSwitcher>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _progress = AnimationController(
    vsync: this,
    duration: VistaMotion.page,
  );
  VistaBackDrag? _drag;

  /// Quanto era spenta la pagina sotto quando il dito ha lasciato.
  double? _dim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progress.dispose();
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent e) {
    if (e.isButtonEvent ||
        widget.onBack == null ||
        _drag != null ||
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        VistaMotion.reduced(context)) {
      return false;
    }
    setState(() => _drag = VistaBackDrag(e));
    _progress.value = e.progress;
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent e) {
    _drag?.move(e);
    _progress.value = e.progress;
  }

  @override
  void handleCancelBackGesture() => _progress.reverse().whenComplete(_end);

  @override
  void handleCommitBackGesture() {
    _drag?.release(_progress.value);
    _dim = 1 - _progress.value;
    _progress.forward(from: 0).whenComplete(() {
      if (mounted) widget.onBack?.call();
      _end();
    });
  }

  void _end() {
    if (!mounted) return;
    setState(() => _drag = _dim = null);
    _progress.value = 0;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _progress,
    builder: (context, _) {
      final drag = _drag;
      final t = _progress.value;
      return Stack(
        fit: StackFit.expand,
        children: [
          if (drag != null)
            KeyedSubtree(
              key: widget.behind.key,
              child: VistaPose(
                opacity: 1 - VistaMotion.backDim * (_dim ?? 1) * (1 - t),
                child: widget.behind,
              ),
            ),
          KeyedSubtree(
            key: widget.child.key,
            child:
                drag?.apply(context, t, widget.child) ??
                VistaPose(child: widget.child),
          ),
        ],
      );
    },
  );
}
