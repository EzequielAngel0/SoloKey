import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/app_palette.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';

/// A secure, on-screen keyboard widget for entering sensitive text.
///
/// Security properties:
/// - Each character group (lowercase, uppercase, digits, symbols) is
///   **scrambled** independently on every session start to defeat UI
///   automation and visual keyloggers.
/// - Never exposes the entered value as a readable String until confirmed.
///   Internally stores characters in a [List<String>] buffer that is zeroed
///   on dispose.
/// - Disables predictive text, autocorrect, and keyboard suggestions.
///
/// UX improvements over the flat layout:
/// - Split into 4 tabs: a-z · A-Z · 0-9 · !@# (symbols)
/// - Each tab shows at most 10 keys per row (comfortable tap targets ≥46 px).
/// - Tab bar stays visible at all times so the user always knows where they are.
///
/// Usage:
/// ```dart
/// SecureKeyboard(
///   onComplete: (value) { /* handle secure input */ },
///   mode: SecureKeyboardMode.password,
/// )
/// ```
class SecureKeyboard extends StatefulWidget {
  const SecureKeyboard({
    super.key,
    required this.onComplete,
    this.onCancel,
    this.mode = SecureKeyboardMode.password,
    this.maxLength = 64,
    this.hintText = 'Ingresa tu contraseña',
    this.confirmLabel = 'Confirmar',
  });

  /// Called when the user taps Confirm with the entered text.
  final ValueChanged<String> onComplete;

  /// Called when the user taps Cancel/X.
  final VoidCallback? onCancel;

  /// [SecureKeyboardMode.password] — input masked with dots.
  /// [SecureKeyboardMode.text]     — input visible.
  final SecureKeyboardMode mode;

  /// Maximum number of characters allowed.
  final int maxLength;

  final String hintText;
  final String confirmLabel;

  @override
  State<SecureKeyboard> createState() => _SecureKeyboardState();
}

// ── Character groups ──────────────────────────────────────────────────────────

const _lowercase = 'abcdefghijklmnopqrstuvwxyz';
const _uppercase = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const _digits = '0123456789';
const _symbols = '!@#\$%^&*()-_=+[]{}|;:,.<>?/`~\\\'"';

enum _Tab { lower, upper, digits, symbols }

// ── State ─────────────────────────────────────────────────────────────────────

class _SecureKeyboardState extends State<SecureKeyboard> {
  // Internal buffer — never exposes a String directly
  final List<String> _buffer = [];
  bool _showInput = false;
  _Tab _activeTab = _Tab.lower;

  // Scrambled layouts per tab — generated once per session
  late final Map<_Tab, List<String>> _layouts;

  @override
  void initState() {
    super.initState();
    _layouts = _buildLayouts();
  }

  @override
  void dispose() {
    // Zero the buffer on dispose — security hygiene
    _clearBuffer();
    super.dispose();
  }

  void _clearBuffer() {
    for (var i = 0; i < _buffer.length; i++) {
      _buffer[i] = '\x00';
    }
    _buffer.clear();
  }

  /// Shuffles each character group independently.
  ///
  /// Test seam: `--dart-define=SECURE_KEYBOARD_ORDERED=1` keeps the keys in
  /// order so the emulator can be driven by automation. Release builds always
  /// shuffle, whatever the define says.
  Map<_Tab, List<String>> _buildLayouts() {
    const orderedFlag = String.fromEnvironment('SECURE_KEYBOARD_ORDERED');
    const ordered =
        !kReleaseMode && (orderedFlag == '1' || orderedFlag == 'true');

    List<String> shuffle(String src) {
      final chars = src.split('');
      if (!ordered) chars.shuffle(Random.secure());
      return chars;
    }

    return {
      _Tab.lower: shuffle(_lowercase),
      _Tab.upper: shuffle(_uppercase),
      _Tab.digits: shuffle(_digits),
      _Tab.symbols: shuffle(_symbols),
    };
  }

  // ── Input handling ─────────────────────────────────────────────────────────

  void _onKey(String key) {
    if (_buffer.length >= widget.maxLength) return;
    setState(() => _buffer.add(key));
  }

  void _onDelete() {
    if (_buffer.isEmpty) return;
    setState(() {
      _buffer.last = '\x00';
      _buffer.removeLast();
    });
  }

  void _onConfirm() {
    if (_buffer.isEmpty) return;
    final value = _buffer.join();
    widget.onComplete(value);
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  // Tinta y papel (DIS-7): teclas como hojas con borde fino, la pestaña activa
  // y Confirmar en tinta con letra de papel. Sin degradados, sin sombra por
  // tecla y sin animación al pulsar (la onda de Material basta).

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      color: p.paper,
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHandle(),
            _buildInputDisplay(),
            const SizedBox(height: AppSpace.sm),
            _buildTabBar(),
            const SizedBox(height: AppSpace.xs),
            _buildActiveTabKeys(),
            _buildBottomRow(),
            const SizedBox(height: AppSpace.sm),
          ],
        ),
      ),
    );
  }

  // ── Handle / header ────────────────────────────────────────────────────────

  Widget _buildHandle() {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.xs, AppSpace.xs, 0),
      child: Row(
        children: [
          if (widget.onCancel != null)
            IconButton(
              onPressed: widget.onCancel,
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              icon: Icon(Icons.close, color: p.inkSoft),
            )
          else
            const SizedBox(width: AppSpace.touch),
          Expanded(
            child: Text(
              widget.hintText,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall!.copyWith(color: p.inkSoft),
            ),
          ),
          if (widget.mode == SecureKeyboardMode.password)
            IconButton(
              onPressed: () => setState(() => _showInput = !_showInput),
              tooltip: _showInput
                  ? l10n.detailHideSecret
                  : l10n.detailRevealSecret,
              icon: Icon(
                _showInput
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: p.inkSoft,
              ),
            )
          else
            const SizedBox(width: AppSpace.touch),
        ],
      ),
    );
  }

  // ── Input display ──────────────────────────────────────────────────────────

  Widget _buildInputDisplay() {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final text = _buffer.map((c) {
      if (widget.mode == SecureKeyboardMode.password && !_showInput) {
        return '●';
      }
      return c == '\x00' ? '?' : c;
    }).join();

    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.xs,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.md,
      ),
      decoration: BoxDecoration(
        color: p.inset,
        borderRadius: AppRadius.controlAll,
        border: Border.all(
          color: _buffer.isEmpty ? p.ruleStrong : p.focus,
          width: _buffer.isEmpty ? AppDepth.hairline : AppDepth.focusRing,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buffer.isEmpty
                ? Text(
                    widget.hintText,
                    style: t.bodyLarge!.copyWith(color: p.inkGhost),
                  )
                : Text(
                    text,
                    style: t.titleMedium!.copyWith(
                      color: p.ink,
                      letterSpacing: 2,
                      fontFamily: AppTheme.monoFamily,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
          const SizedBox(width: AppSpace.sm),
          Text(
            '${_buffer.length}/${widget.maxLength}',
            style: t.labelSmall!.copyWith(color: p.inkFaint),
          ),
        ],
      ),
    );
  }

  // ── Tab bar ────────────────────────────────────────────────────────────────

  static const _tabLabels = {
    _Tab.lower: 'a-z',
    _Tab.upper: 'A-Z',
    _Tab.digits: '0-9',
    _Tab.symbols: '!@#',
  };

  Widget _buildTabBar() {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
      child: Row(
        children: _Tab.values.map((tab) {
          final active = tab == _activeTab;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Semantics(
                selected: active,
                button: true,
                child: _Key(
                  height: 40,
                  fill: active ? p.ink : p.sheet,
                  border: active ? p.ink : p.ruleStrong,
                  onTap: () => setState(() => _activeTab = tab),
                  child: Text(
                    _tabLabels[tab]!,
                    style: Theme.of(context).textTheme.labelLarge!.copyWith(
                      color: active ? p.onInk : p.inkSoft,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Key grid for active tab ────────────────────────────────────────────────

  Widget _buildActiveTabKeys() {
    final chars = _layouts[_activeTab]!;
    // Chunk into rows of 10 (or fewer for last row)
    const perRow = 10;
    final rows = <List<String>>[];
    for (var i = 0; i < chars.length; i += perRow) {
      rows.add(chars.sublist(i, (i + perRow).clamp(0, chars.length)));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: rows.map(_buildKeyRow).toList(),
    );
  }

  Widget _buildKeyRow(List<String> chars) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: chars.map(_buildKeyTile).toList(),
      ),
    );
  }

  Widget _buildKeyTile(String char) {
    final p = context.palette;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(2.5),
        child: _Key(
          fill: p.sheet,
          border: p.rule,
          onTap: () => _onKey(char),
          child: Text(
            char,
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
              color: p.ink,
              fontFamily: AppTheme.monoFamily,
            ),
          ),
        ),
      ),
    );
  }

  // ── Bottom action row ──────────────────────────────────────────────────────

  Widget _buildBottomRow() {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final empty = _buffer.isEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.xs, AppSpace.xs, 2),
      child: Row(
        children: [
          // Space bar
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.all(2.5),
              child: _Key(
                fill: p.sheet,
                border: p.rule,
                onTap: () => _onKey(' '),
                child: Text(
                  AppLocalizations.of(context).keyboardSpace,
                  style: t.labelMedium!.copyWith(color: p.inkSoft),
                ),
              ),
            ),
          ),

          // Delete (long-press clears all)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(2.5),
              child: _Key(
                fill: p.inset,
                border: p.rule,
                onTap: _onDelete,
                onLongPress: () => setState(_clearBuffer),
                child: Icon(
                  Icons.backspace_outlined,
                  color: p.ink,
                  size: 20,
                  semanticLabel:
                      MaterialLocalizations.of(context).deleteButtonTooltip,
                ),
              ),
            ),
          ),

          // Confirm
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.all(2.5),
              child: _Key(
                fill: empty ? p.rule : p.ink,
                border: empty ? p.rule : p.ink,
                onTap: empty ? null : _onConfirm,
                child: Text(
                  widget.confirmLabel,
                  style: t.labelLarge!.copyWith(
                    color: empty ? p.inkGhost : p.onInk,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Una tecla: hoja lisa con borde fino y esquinas de 12. La onda de Material
/// es la única respuesta al toque (sin vibración, DEC-5).
class _Key extends StatelessWidget {
  const _Key({
    required this.fill,
    required this.border,
    required this.onTap,
    required this.child,
    this.onLongPress,
    this.height = 46,
  });

  final Color fill;
  final Color border;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.controlAll,
        side: BorderSide(color: border, width: AppDepth.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

enum SecureKeyboardMode { password, text }
