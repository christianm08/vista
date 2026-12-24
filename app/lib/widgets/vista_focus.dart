import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Che aspetto prende un elemento col fuoco.
enum VistaFocusKind {
  /// Card e poster: scala 1,06, anello staccato, ombra.
  card,

  /// Pulsanti: scala 1,04, anello staccato, ombra.
  button,

  /// Celle della guida e chip: niente scala né ombra; anello vicino e
  /// superficie un gradino più chiara.
  flat,

  /// Voci di elenchi, menu e pannelli, a contatto fra loro: come [flat], ma
  /// l'anello sta dentro la voce (fuori lo coprirebbe quella dopo).
  item,
}

extension on VistaFocusKind {
  double get scale => switch (this) {
    VistaFocusKind.card => VistaFocus.cardScale,
    VistaFocusKind.button => VistaFocus.buttonScale,
    VistaFocusKind.flat || VistaFocusKind.item => 1.0,
  };

  double get gap => switch (this) {
    VistaFocusKind.card || VistaFocusKind.button => VistaFocus.ringGap,
    VistaFocusKind.flat => VistaFocus.ringGapTight,
    VistaFocusKind.item => VistaFocus.ringInside,
  };

  bool get shadow =>
      this == VistaFocusKind.card || this == VistaFocusKind.button;
}

/// Regola di navigazione col telecomando: sposta solo il fuoco.
///
/// Flutter, di suo, a ogni spostamento chiama `Scrollable.ensureVisible` su
/// tutti gli scrollable antenati, di scatto e a filo del bordo. Qui no: lo
/// scorrimento lo decidono la riga ([VistaRow], in orizzontale) e la pagina
/// ([VistaRowsPage], in verticale). Un solo responsabile per asse.
class VistaTraversalPolicy extends ReadingOrderTraversalPolicy {
  VistaTraversalPolicy() : super(requestFocusCallback: _focusOnly);

  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    final scope = currentNode.nearestScope;
    if (scope != null) invalidateScopeData(scope);
    if (scope != null && _atRowEnd(currentNode, scope, direction)) return false;
    return super.inDirection(currentNode, direction);
  }

  /// In fondo a una riga che scorre, destra e sinistra non portano altrove:
  /// Flutter sceglierebbe una card fuori schermo di un'altra riga.
  static bool _atRowEnd(
    FocusNode node,
    FocusScopeNode scope,
    TraversalDirection direction,
  ) {
    final right = direction == TraversalDirection.right;
    if (!right && direction != TraversalDirection.left) return false;
    final context = node.context;
    if (context == null ||
        Scrollable.maybeOf(context)?.position.axis != Axis.horizontal) {
      return false;
    }
    final from = node.rect;
    return !scope.traversalDescendants.any((n) {
      if (n == node) return false;
      final r = n.rect;
      return r.top < from.bottom &&
          r.bottom > from.top &&
          (right ? r.center.dx >= from.right : r.center.dx <= from.left);
    });
  }

  static void _focusOnly(
    FocusNode node, {
    ScrollPositionAlignmentPolicy? alignmentPolicy,
    double? alignment,
    Duration? duration,
    Curve? curve,
  }) {
    node.requestFocus();
    final context = node.context;
    if (context == null ||
        context.getInheritedWidgetOfExactType<_ScrollManaged>() != null) {
      return;
    }
    _revealNearest(context);
  }

  static void _revealNearest(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    final position = Scrollable.maybeOf(context)?.position;
    if (viewport == null ||
        position == null ||
        !position.hasContentDimensions) {
      return;
    }
    const margin = VistaSpace.s16;
    final top = viewport.getOffsetToReveal(box, 0).offset - margin;
    final bottom = viewport.getOffsetToReveal(box, 1).offset + margin;
    final target = (bottom > top ? top : position.pixels.clamp(bottom, top))
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (target == position.pixels) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(target);
    } else {
      position.animateTo(
        target,
        duration: VistaMotion.rowScroll,
        curve: VistaMotion.enter,
      );
    }
  }
}

class _ScrollManaged extends InheritedWidget {
  const _ScrollManaged({required super.child});

  @override
  bool updateShouldNotify(_ScrollManaged old) => false;
}

class VistaScrollManaged extends StatelessWidget {
  const VistaScrollManaged({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => _ScrollManaged(child: child);
}

/// Molla che, ferma, vale esattamente il suo obiettivo: a riposo ogni
/// elemento è a scala 1 e spostamento 0, non "quasi".
SpringSimulation _spring(double from, double to, double velocity) =>
    SpringSimulation(
      VistaMotion.focusSpring,
      from,
      to,
      velocity,
      snapToEnd: true,
    );

/// Aspetto del fuoco: scala a molla, anello disegnato fuori dal box, ombra,
/// e forma che cambia (Material 3 Expressive) quando la voce è a fuoco,
/// premuta o scelta.
///
/// Dipende solo dallo stato attuale. Ogni cambio riparte dal valore e dalla
/// velocità correnti verso il nuovo obiettivo: niente sequenze né ritardi.
/// Anima solo trasformazioni, forme e colori: il layout non si muove mai.
class VistaFocusEffect extends StatefulWidget {
  const VistaFocusEffect({
    super.key,
    required this.active,
    required this.child,
    this.kind = VistaFocusKind.card,
    this.radius = VistaRadius.card,
    this.corners,
    this.activeRadius,
    this.pressed = false,
    this.elevated = true,
    this.fill,
    this.activeFill,
  });

  /// A fuoco (o sotto il mouse).
  final bool active;
  final VistaFocusKind kind;
  final double radius;

  /// Angoli a riposo, se non sono tutti uguali (voci di un gruppo).
  final BorderRadius? corners;

  /// Raggio a fuoco e mentre si preme; null: la forma non cambia.
  final double? activeRadius;

  /// Si sta premendo: velo sopra il contenuto e forma attiva.
  final bool pressed;

  /// Ombra (sì col fuoco, no col solo passaggio del mouse).
  final bool elevated;

  /// Riempimento a riposo e a fuoco (per [VistaFocusKind.flat]).
  final Color? fill;
  final Color? activeFill;
  final Widget child;

  /// La forma di adesso.
  BorderRadius get shape => switch (activeRadius) {
    final r? when active || pressed => BorderRadius.circular(r),
    _ => corners ?? BorderRadius.circular(radius),
  };

  @override
  State<VistaFocusEffect> createState() => VistaFocusEffectState();
}

class VistaFocusEffectState extends State<VistaFocusEffect>
    with TickerProviderStateMixin {
  late final AnimationController _scale = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final AnimationController _ring = AnimationController(
    vsync: this,
    duration: VistaMotion.focusRingFade,
    value: 0,
  );
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: VistaMotion.pressHold,
    value: 0,
  );

  /// Passaggio dalla forma [_from] a quella attuale, da 0 a 1.
  late final AnimationController _shape = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late BorderRadius _from = widget.shape;
  bool _reduce = false;

  /// Avanzamento della scala: 0 a riposo, 1 a fuoco (solo per i test).
  @visibleForTesting
  double get scaleProgress => _scale.value;

  /// Scala effettiva in questo momento.
  double get scale => 1 + (widget.kind.scale - 1) * _scale.value;

  /// Opacità dell'anello: 0 a riposo, 1 a fuoco.
  double get ringOpacity => _ring.value;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce != _reduce) {
      _reduce = reduce;
      _go();
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _go();
      });
    }
  }

  @override
  void didUpdateWidget(VistaFocusEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (old.shape != widget.shape) {
      _from = BorderRadius.lerp(_from, old.shape, _shape.value.clamp(0, 1))!;
      _shape.value = _reduce ? 1 : 0;
      if (!_reduce) _shape.animateWith(_spring(0, 1, 0));
    }
    if (old.pressed != widget.pressed) {
      _press.animateTo(
        widget.pressed ? 1 : 0,
        curve: VistaMotion.focusRingCurve,
      );
    }
    if (old.active != widget.active) _go();
  }

  void _go() {
    final target = widget.active ? 1.0 : 0.0;
    _ring.animateTo(
      target,
      duration: _reduce ? VistaMotion.reducedFade : VistaMotion.focusRingFade,
      curve: VistaMotion.focusRingCurve,
    );
    if (_reduce || widget.kind.scale == 1.0) {
      _scale.value = 0;
      return;
    }
    if (_scale.value == target && !_scale.isAnimating) return;
    _scale.animateWith(_spring(_scale.value, target, _scale.velocity));
  }

  @override
  void dispose() {
    _scale.dispose();
    _ring.dispose();
    _press.dispose();
    _shape.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return AnimatedBuilder(
      animation: Listenable.merge([_scale, _ring, _press, _shape]),
      builder: (context, c) {
        final s = scale;
        final shape = _Shape(_from, w.shape, _shape.value);
        final rest = w.fill ?? VistaColors.transparent;
        return Transform.scale(
          scale: s,
          child: CustomPaint(
            painter: _SurfacePainter(
              shape: shape,
              fill: Color.lerp(
                rest,
                w.activeFill ?? rest,
                math.max(_ring.value, _press.value),
              )!,
              shadow: w.kind.shadow && w.elevated ? _ring.value : 0,
            ),
            foregroundPainter: _RingPainter(
              shape: shape,
              gap: w.kind.gap,
              opacity: _ring.value,
              press: _press.value,
              scale: s,
            ),
            child: c,
          ),
        );
      },
      child: RepaintBoundary(child: w.child),
    );
  }
}

/// Forma in corso, fra due raggi. Ogni raggio si limita a metà del lato corto
/// prima di mescolarli: da "pillola" (999) a 12 l'angolo si muove subito,
/// invece di restare tondo e poi scattare.
@immutable
class _Shape {
  const _Shape(this.from, this.to, this.t);
  final BorderRadius from;
  final BorderRadius to;
  final double t;

  RRect of(Size size, [double inflate = 0]) {
    final max = Radius.circular(size.shortestSide / 2);
    BorderRadius fit(BorderRadius r) => BorderRadius.only(
      topLeft: _min(r.topLeft, max),
      topRight: _min(r.topRight, max),
      bottomLeft: _min(r.bottomLeft, max),
      bottomRight: _min(r.bottomRight, max),
    );
    final r = BorderRadius.lerp(fit(from), fit(to), t)!;
    Radius out(Radius c) => Radius.circular(math.max(0, c.x + inflate));
    return RRect.fromRectAndCorners(
      (Offset.zero & size).inflate(inflate),
      topLeft: out(r.topLeft),
      topRight: out(r.topRight),
      bottomLeft: out(r.bottomLeft),
      bottomRight: out(r.bottomRight),
    );
  }

  static Radius _min(Radius a, Radius b) => a.x < b.x ? a : b;

  @override
  bool operator ==(Object other) =>
      other is _Shape && other.from == from && other.to == to && other.t == t;

  @override
  int get hashCode => Object.hash(from, to, t);
}

/// Anello di fuoco e velo della pressione. Lo spessore è diviso per la scala
/// corrente, così sullo schermo l'anello resta sempre di 3 px e staccato
/// sempre dello stesso spazio.
class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.shape,
    required this.gap,
    required this.opacity,
    required this.press,
    required this.scale,
  });

  final _Shape shape;
  final double gap;
  final double opacity;
  final double press;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    if (press > 0) {
      const veil = VistaColors.pressOverlay;
      canvas.drawRRect(
        shape.of(size),
        Paint()..color = veil.withValues(alpha: veil.a * press),
      );
    }
    if (opacity <= 0) return;
    final width = VistaFocus.ringWidth / scale;
    canvas.drawRRect(
      shape.of(size, gap / scale + width / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = VistaColors.focusRing.withValues(alpha: opacity),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.opacity != opacity ||
      old.press != press ||
      old.scale != scale ||
      old.shape != shape ||
      old.gap != gap;
}

/// Fondo della voce e, sotto l'elemento a fuoco, l'unica ombra dell'app.
class _SurfacePainter extends CustomPainter {
  _SurfacePainter({
    required this.shape,
    required this.fill,
    required this.shadow,
  });
  final _Shape shape;
  final Color fill;
  final double shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = shape.of(size);
    if (shadow > 0) {
      const s = VistaFocus.shadow;
      canvas.drawRRect(
        rect.shift(s.offset),
        s.toPaint()..color = s.color.withValues(alpha: s.color.a * shadow),
      );
    }
    if (fill.a > 0) canvas.drawRRect(rect, Paint()..color = fill);
  }

  @override
  bool shouldRepaint(_SurfacePainter old) =>
      old.shadow != shadow || old.fill != fill || old.shape != shape;
}

class _MenuIntent extends Intent {
  const _MenuIntent();
}

/// Elemento selezionabile con tocco, mouse e telecomando: card, poster, voci.
///
/// Il fuoco si vede solo con tastiera e telecomando (col tocco no); il mouse
/// dà lo stesso aspetto, senza ombra. OK/Invio lo attivano, il tasto Menu (o
/// Shift+F10, o il tocco lungo) apre il menu.
///
/// Nelle liste dagli una chiave legata al contenuto (`ValueKey(id)`): lo stato
/// del fuoco segue il contenuto, non la posizione.
class VistaFocusable extends StatefulWidget {
  const VistaFocusable({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.onFocusChange,
    this.focusNode,
    this.autofocus = false,
    this.kind = VistaFocusKind.card,
    this.radius = VistaRadius.card,
    this.corners,
    this.activeRadius,
    this.fill,
    this.activeFill,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onFocusChange;
  final FocusNode? focusNode;
  final bool autofocus;
  final VistaFocusKind kind;
  final double radius;

  /// Vedi [VistaFocusEffect.corners] e [VistaFocusEffect.activeRadius].
  final BorderRadius? corners;
  final double? activeRadius;
  final Color? fill;
  final Color? activeFill;
  final String? semanticLabel;

  @override
  State<VistaFocusable> createState() => _VistaFocusableState();
}

/// Quanti elementi mostrano ora il fuoco da tastiera o telecomando. Finché
/// ce n'è uno, il passaggio del mouse non disegna un secondo anello: vince
/// il fuoco.
var _keyboardFocusCount = 0;
final _keyboardFocusShown = ValueNotifier<bool>(false);

var _focusNotifyQueued = false;

void _countKeyboardFocus(int delta) {
  _keyboardFocusCount += delta;
  if (_focusNotifyQueued) return;
  _focusNotifyQueued = true;
  scheduleMicrotask(() {
    _focusNotifyQueued = false;
    _keyboardFocusShown.value = _keyboardFocusCount > 0;
  });
}

class _VistaFocusableState extends State<VistaFocusable> {
  bool _focused = false;
  bool _hovered = false;
  bool _pressed = false;
  Timer? _release;

  void _setPressed(bool v) {
    _release?.cancel();
    if (mounted && v != _pressed) setState(() => _pressed = v);
  }

  /// Col telecomando OK non ha un "rilascio": la voce resta premuta un attimo.
  void _activate() {
    _setPressed(true);
    _release = Timer(VistaMotion.pressHold, () => _setPressed(false));
    widget.onTap?.call();
  }

  void _setFocused(bool v) {
    if (v == _focused) return;
    _countKeyboardFocus(v ? 1 : -1);
    setState(() => _focused = v);
  }

  @override
  void dispose() {
    if (_focused) _countKeyboardFocus(-1);
    _release?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final enabled = w.onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: w.semanticLabel,
      child: FocusableActionDetector(
        enabled: enabled,
        autofocus: w.autofocus,
        focusNode: w.focusNode,
        onFocusChange: w.onFocusChange,
        onShowFocusHighlight: _setFocused,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        shortcuts: w.onLongPress == null
            ? null
            : const {
                SingleActivator(LogicalKeyboardKey.contextMenu): _MenuIntent(),
                SingleActivator(LogicalKeyboardKey.f10, shift: true):
                    _MenuIntent(),
              },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
          if (w.onLongPress != null)
            _MenuIntent: CallbackAction<_MenuIntent>(
              onInvoke: (_) {
                w.onLongPress!();
                return null;
              },
            ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: w.onTap,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: enabled ? () => _setPressed(false) : null,
          onLongPress: w.onLongPress,
          onSecondaryTap: w.onLongPress,
          child: ValueListenableBuilder<bool>(
            valueListenable: _keyboardFocusShown,
            builder: (_, shown, child) => VistaFocusEffect(
              active: _focused || (_hovered && !shown),
              elevated: _focused,
              pressed: _pressed,
              kind: w.kind,
              radius: w.radius,
              corners: w.corners,
              activeRadius: w.activeRadius,
              fill: w.fill,
              activeFill: w.activeFill,
              child: child!,
            ),
            child: w.child,
          ),
        ),
      ),
    );
  }
}

/// Mostra il fuoco di un controllo Material ([FilledButton], …) con lo
/// stesso aspetto di [VistaFocusable], leggendo gli stati del controllo.
class VistaStatesFocusEffect extends StatefulWidget {
  const VistaStatesFocusEffect({
    super.key,
    required this.states,
    required this.child,
  });

  final WidgetStatesController states;
  final Widget child;

  @override
  State<VistaStatesFocusEffect> createState() => _VistaStatesFocusEffectState();
}

class _VistaStatesFocusEffectState extends State<VistaStatesFocusEffect> {
  /// Questo controllo mostra il fuoco da tastiera o telecomando (conta per
  /// [_keyboardFocusShown], come le card).
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    widget.states.addListener(_changed);
    FocusManager.instance.addHighlightModeListener(_mode);
  }

  @override
  void didUpdateWidget(VistaStatesFocusEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.states != widget.states) {
      oldWidget.states.removeListener(_changed);
      widget.states.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.states.removeListener(_changed);
    FocusManager.instance.removeHighlightModeListener(_mode);
    if (_shown) _countKeyboardFocus(-1);
    super.dispose();
  }

  void _changed() {
    // Il pulsante (figlio) imposta i suoi stati in initState, mentre si
    // costruisce: si ridisegna dopo il frame.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _changed();
      });
      return;
    }
    setState(() {});
    _sync();
  }

  void _mode(FocusHighlightMode _) {
    setState(() {});
    _sync();
  }

  bool get _focused =>
      widget.states.value.contains(WidgetState.focused) &&
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  void _sync() {
    final v = _focused;
    if (v == _shown) return;
    _shown = v;
    void apply() => _countKeyboardFocus(v ? 1 : -1);
    // Gli stati possono cambiare mentre si costruisce: si conta dopo.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focused;
    final states = widget.states.value;
    final hovered = states.contains(WidgetState.hovered);
    // Le stesse forme del pulsante (vedi filledButtonTheme).
    final radius = states.contains(WidgetState.pressed)
        ? VistaRadius.item
        : states.contains(WidgetState.selected)
        ? VistaRadius.card
        : VistaRadius.full;
    // Come per le card: se qualcosa ha il fuoco, il mouse non disegna un
    // secondo anello.
    return ValueListenableBuilder<bool>(
      valueListenable: _keyboardFocusShown,
      builder: (_, shown, child) => VistaFocusEffect(
        active: focused || (hovered && !shown),
        elevated: focused,
        kind: VistaFocusKind.button,
        radius: radius,
        child: child!,
      ),
      child: widget.child,
    );
  }
}

/// Il fuoco non fa scorrere da solo (VistaTraversalPolicy): l'elenco porta
/// al centro la voce a fuoco, con l'anello sempre in vista.
class VistaCenterOnFocus extends StatelessWidget {
  const VistaCenterOnFocus({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => VistaScrollManaged(
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (has) {
        if (!has) return;
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : VistaMotion.rowScroll,
          curve: VistaMotion.enter,
        );
      },
      child: child,
    ),
  );
}
