import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'vista_controls.dart';

/// Campo di testo che funziona anche col telecomando.
///
/// - Su/giù spostano il focus al campo o al pulsante vicino (in un campo
///   normale muoverebbero solo il cursore, intrappolando il focus).
/// - La tastiera si apre con OK o con un tocco, non al semplice passaggio del
///   focus: su Android TV comparirebbe a schermo intero a ogni spostamento.
class TvTextField extends StatefulWidget {
  const TvTextField({
    super.key,
    required this.controller,
    required this.hint,
    this.enabled = true,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.onSubmitted,
    this.autofocus = false,
    this.editOnFocus = false,
  }) : search = false;

  /// Campo di ricerca: a pillola, con la lente e, se c'è del testo, il
  /// pulsante per cancellarlo.
  const TvTextField.search({
    super.key,
    required this.controller,
    required this.hint,
    this.autofocus = false,
    this.editOnFocus = false,
  }) : search = true,
       onSubmitted = null,
       enabled = true,
       obscure = false,
       keyboardType = null,
       textInputAction = TextInputAction.search,
       autofillHints = null;

  final TextEditingController controller;
  final String hint;
  final bool enabled;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  /// Si scrive appena il campo ha il focus (PC e telefono); su TV serve OK,
  /// altrimenti la tastiera a schermo si aprirebbe passando col D-pad.
  final bool editOnFocus;
  final bool search;

  @override
  State<TvTextField> createState() => _TvTextFieldState();
}

class _TvTextFieldState extends State<TvTextField> {
  /// Il campo precedente è stato lasciato col tasto "avanti" della tastiera:
  /// quello che riceve il focus continua a scrivere.
  static bool _carryEditing = false;

  /// Dove si sta scrivendo: passando da un campo all'altro, quello lasciato può
  /// accorgersene dopo.
  static _TvTextFieldState? _writing;

  late final FocusNode _node = FocusNode(onKeyEvent: _onKey);
  bool _editing = false;

  /// Su PC e telefono si scrive subito: la sola lettura serve solo col
  /// telecomando, per non aprire la tastiera a schermo passando col D-pad.
  bool get _direct => widget.editOnFocus || !Device.isTv;

  @override
  void initState() {
    super.initState();
    Device.keyboard.addListener(_onKeyboard);
    _node.addListener(() {
      if (_node.hasFocus && (_carryEditing || widget.editOnFocus)) {
        _carryEditing = false;
        _setEditing(true);
      } else if (!_node.hasFocus) {
        _setEditing(false);
      }
    });
  }

  /// Tastiera chiusa con Indietro: si smette di scrivere. Appena aperta: il
  /// campo resta sopra.
  void _onKeyboard() {
    if (!_editing) return;
    if (!Device.keyboard.value) return _setEditing(false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  void _setEditing(bool on) {
    if (on == _editing) return;
    setState(() => _editing = on);
    if (on) {
      _writing = this;
    } else if (_writing == this) {
      _writing = null;
    }
    Device.typing(_writing != null);
  }

  void _next() {
    _carryEditing = true;
    if (!FocusScope.of(context).nextFocus()) _carryEditing = false;
  }

  @override
  void dispose() {
    Device.keyboard.removeListener(_onKeyboard);
    if (_writing == this) {
      _writing = null;
      Device.typing(false);
    }
    _node.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    // OK arriva qui solo a tastiera chiusa: la apre, anche dopo Indietro.
    if (Device.isTv &&
        (k == LogicalKeyboardKey.select ||
            k == LogicalKeyboardKey.gameButtonA ||
            !_editing &&
                (k == LogicalKeyboardKey.enter ||
                    k == LogicalKeyboardKey.numpadEnter))) {
      _startEditing();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
      _setEditing(false);
      node.focusInDirection(
        k == LogicalKeyboardKey.arrowDown
            ? TraversalDirection.down
            : TraversalDirection.up,
      );
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.arrowRight) {
      final sel = widget.controller.selection;
      final left = k == LogicalKeyboardKey.arrowLeft;
      final atEdge =
          !sel.isValid ||
          (sel.isCollapsed &&
              (left
                  ? sel.baseOffset <= 0
                  : sel.baseOffset >= widget.controller.text.length));
      if (atEdge &&
          node.focusInDirection(
            left ? TraversalDirection.left : TraversalDirection.right,
          )) {
        _setEditing(false);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _startEditing() {
    if (_editing) {
      _node.context
          ?.findAncestorStateOfType<EditableTextState>()
          ?.requestKeyboard();
    }
    _setEditing(true);
    _node.requestFocus();
  }

  OutlineInputBorder _pill([BorderSide side = BorderSide.none]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(VistaRadius.panel),
        borderSide: side,
      );

  @override
  Widget build(BuildContext context) {
    final compact = VistaLayout.of(context).compact;
    return TextField(
      controller: widget.controller,
      focusNode: _node,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      // In sola lettura Flutter non apre la connessione con la tastiera;
      // quando torna modificabile con il focus la apre da solo.
      readOnly: !_editing && !_direct,
      showCursor: _editing || _direct,
      // Le maniglie per il dito non servono a chi ha il telecomando.
      selectionControls: Device.isTv ? emptyTextSelectionControls : null,
      obscureText: widget.obscure,
      autocorrect: false,
      enableSuggestions: !widget.obscure,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      onTap: _startEditing,
      onEditingComplete: widget.textInputAction == TextInputAction.next
          ? _next
          : null,
      onSubmitted: (v) {
        _setEditing(false);
        widget.onSubmitted?.call(v);
      },
      decoration: InputDecoration(
        hintText: widget.hint,
        // Bordo a fuoco dal tema: anello bianco, come ogni altro fuoco. Che
        // si stia scrivendo lo dice il cursore.
        prefixIcon: widget.search ? const Icon(VistaIcons.search) : null,
        // Col telecomando no: sarebbe una fermata in più a ogni passaggio.
        suffixIcon: widget.search && !Device.isTv
            ? ValueListenableBuilder(
                valueListenable: widget.controller,
                builder: (context, v, _) => v.text.isEmpty
                    ? const SizedBox.shrink()
                    : VistaIconButton(
                        icon: VistaIcons.close,
                        tooltip: 'Cancella il testo',
                        fill: VistaColors.transparent,
                        onPressed: () {
                          widget.controller.clear();
                          _node.requestFocus();
                        },
                      ),
              )
            : null,
        enabledBorder: widget.search ? _pill() : null,
        focusedBorder: widget.search
            ? _pill(
                compact ? BorderSide.none : vistaFieldFocus(compact: compact),
              )
            : null,
      ),
    );
  }
}
