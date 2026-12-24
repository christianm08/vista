import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Barra di avanzamento del player, con le parti di Material 3 Expressive:
/// la parte vista (a onda mentre il video va), il cursore verticale staccato,
/// il resto e il punto finale. Si tocca o si trascina per saltare.
///
/// Non prende il fuoco: col telecomando sinistra e destra saltano già dal
/// player.
class VistaSeekBar extends StatefulWidget {
  const VistaSeekBar({
    super.key,
    required this.progress,
    required this.playing,
    required this.onSeek,
  });

  final double progress;

  /// Il video va e i controlli si vedono: da nascosti niente si muove.
  final bool playing;
  final ValueChanged<double> onSeek;

  @override
  State<VistaSeekBar> createState() => _VistaSeekBarState();
}

class _VistaSeekBarState extends State<VistaSeekBar>
    with TickerProviderStateMixin {
  /// Scorrimento dell'onda, un giro per lunghezza.
  late final _phase = AnimationController(
    vsync: this,
    duration: VistaMotion.wave,
  );

  /// Quanto è alta l'onda: 0 in pausa (barra piatta), 1 mentre va.
  late final _height = AnimationController(
    vsync: this,
    duration: VistaMotion.overlayFade,
  );
  bool _dragging = false;

  void _sync() {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final wave = widget.playing && !_dragging && !reduce;
    // Su TV l'onda c'è ma sta ferma: sopra il video un disegno a ogni
    // fotogramma pesa sui televisori lenti.
    final moves = wave && !Device.isTv;
    if (moves != _phase.isAnimating) moves ? _phase.repeat() : _phase.stop();
    _height.animateTo(wave ? 1 : 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(VistaSeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _sync();
  }

  @override
  void dispose() {
    _phase.dispose();
    _height.dispose();
    super.dispose();
  }

  void _drag(bool v) {
    setState(() => _dragging = v);
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.progress.clamp(0.0, 1.0);
    void step(double by) => widget.onSeek((value + by).clamp(0.0, 1.0));
    return Semantics(
      slider: true,
      label: 'Avanzamento',
      value: '${(value * 100).round()}%',
      increasedValue: '${((value + 0.05).clamp(0.0, 1.0) * 100).round()}%',
      decreasedValue: '${((value - 0.05).clamp(0.0, 1.0) * 100).round()}%',
      onIncrease: () => step(0.05),
      onDecrease: () => step(-0.05),
      child: LayoutBuilder(
        builder: (context, c) {
          void seek(Offset at) => widget.onSeek(at.dx / c.maxWidth);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => seek(d.localPosition),
            onHorizontalDragStart: (_) => _drag(true),
            onHorizontalDragUpdate: (d) => seek(d.localPosition),
            onHorizontalDragEnd: (_) => _drag(false),
            onHorizontalDragCancel: () => _drag(false),
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size(c.maxWidth, VistaSize.seekTouch),
                painter: _SeekPainter(
                  value: value,
                  phase: _phase,
                  height: _height,
                  dragging: _dragging,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SeekPainter extends CustomPainter {
  _SeekPainter({
    required this.value,
    required this.phase,
    required this.height,
    required this.dragging,
  }) : super(repaint: Listenable.merge([phase, height]));

  final double value;
  final Animation<double> phase;
  final Animation<double> height;
  final bool dragging;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = VistaSize.progress;
    const handle = VistaSize.seekHandle;
    final y = size.height / 2;
    final x =
        handle.width / 2 + (size.width - handle.width).clamp(0, 1e9) * value;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final away = handle.width / 2 + VistaSize.seekGap + stroke / 2;

    final rest = x + away;
    if (rest < size.width - stroke / 2) {
      canvas.drawLine(
        Offset(rest, y),
        Offset(size.width - stroke / 2, y),
        line..color = VistaColors.trackOnImage,
      );
      canvas.drawCircle(
        Offset(size.width - stroke / 2, y),
        stroke / 2,
        Paint()..color = VistaColors.accent,
      );
    }

    final end = x - away;
    if (end > stroke / 2) {
      const wave = VistaSize.seekWave;
      final rise = wave.height * height.value;
      final path = Path()..moveTo(stroke / 2, y);
      if (rise == 0) {
        path.lineTo(end, y);
      } else {
        for (var dx = stroke / 2; ; dx = math.min(dx + 2, end)) {
          // Piatta agli estremi: non si stacca di colpo dal bordo.
          final edge = math.min(dx, end - dx) / (wave.width / 2);
          final a = rise * edge.clamp(0.0, 1.0);
          final turn = dx / wave.width - phase.value;
          path.lineTo(dx, y + a * math.sin(turn * 2 * math.pi));
          if (dx >= end) break;
        }
      }
      canvas.drawPath(path, line..color = VistaColors.accent);
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x, y),
          width: dragging ? handle.width / 2 : handle.width,
          height: handle.height,
        ),
        Radius.circular(handle.width / 2),
      ),
      Paint()..color = VistaColors.accent,
    );
  }

  @override
  bool shouldRepaint(_SeekPainter old) =>
      old.value != value || old.dragging != dragging;
}
