import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../features/credentials/domain/entities/credential.dart';
import '../../features/password_generator/domain/password_generator.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/app_delegates.dart';
import '../widgets/detail_group.dart';
import '../widgets/score_ring.dart';
import '../widgets/secure_keyboard/secure_keyboard.dart';
import '../../theme/reduce_motion.dart';
import '../widgets/kit/kit.dart';

/// Galería del kit de Tinta y papel (DIS-3). Solo para la build debug: se abre
/// con `lib/main_galeria.dart` y no toca la bóveda ni la sesión. Aquí el dueño
/// afina los tonos en la app, con los dos temas y la letra al 200 %. La E2E de
/// E (CAL-1) la monta tal cual con [KitGalleryApp].
///
/// Los textos están en español fijo a propósito: es una herramienta de
/// desarrollo, no una pantalla de la app.
class KitGalleryApp extends StatefulWidget {
  const KitGalleryApp({super.key});

  @override
  State<KitGalleryApp> createState() => _KitGalleryAppState();
}

enum _Platform { mobile, desktop }

class _KitGalleryAppState extends State<KitGalleryApp> {
  ThemeMode _mode = ThemeMode.dark;
  double _scale = 2;
  _Platform _platform = _Platform.desktop;
  bool _still = false;
  bool _contrast = false;

  @override
  Widget build(BuildContext context) {
    final desktop = _platform == _Platform.desktop;
    return MaterialApp(
      title: 'SoloKey · Galería',
      debugShowCheckedModeBanner: false,
      themeMode: _mode,
      theme: AppTheme.light(desktop: desktop, highContrast: _contrast),
      darkTheme: AppTheme.dark(desktop: desktop, highContrast: _contrast),
      // Si el sistema pide más contraste, como en la app (DIS-19).
      highContrastTheme: AppTheme.light(desktop: desktop, highContrast: true),
      highContrastDarkTheme: AppTheme.dark(
        desktop: desktop,
        highContrast: true,
      ),
      // El teclado seguro y las piezas de la v1 leen sus textos de aquí.
      locale: const Locale('es'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) =>
          ReduceMotion(child: child ?? const SizedBox.shrink()),
      home: Builder(
        builder: (context) {
          final mq = MediaQuery.of(context);
          return Scaffold(
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Controls(
                    mode: _mode,
                    scale: _scale,
                    platform: _platform,
                    still: _still,
                    onStill: (v) => setState(() => _still = v),
                    contrast: _contrast,
                    onContrast: (v) => setState(() => _contrast = v),
                    onMode: (m) => setState(() => _mode = m),
                    onScale: (s) => setState(() => _scale = s),
                    onPlatform: (p) => setState(() => _platform = p),
                  ),
                  Expanded(
                    child: MediaQuery(
                      data: mq.copyWith(
                        textScaler: TextScaler.linear(_scale),
                        disableAnimations: _still || mq.disableAnimations,
                        highContrast: _contrast || mq.highContrast,
                      ),
                      child: const _Sections(),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Controles de la galería, siempre al 100 % para poder usarlos.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.mode,
    required this.scale,
    required this.platform,
    required this.still,
    required this.onStill,
    required this.contrast,
    required this.onContrast,
    required this.onMode,
    required this.onScale,
    required this.onPlatform,
  });

  final ThemeMode mode;
  final double scale;
  final _Platform platform;

  /// Como si el sistema pidiera reducir movimiento (DIS-9).
  final bool still;
  final ValueChanged<bool> onStill;

  /// Como si el sistema pidiera más contraste (DIS-19).
  final bool contrast;
  final ValueChanged<bool> onContrast;
  final ValueChanged<ThemeMode> onMode;
  final ValueChanged<double> onScale;
  final ValueChanged<_Platform> onPlatform;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.sheet,
        border: Border(bottom: BorderSide(color: p.rule)),
      ),
      padding: const EdgeInsets.all(AppSpace.md),
      child: Wrap(
        spacing: AppSpace.lg,
        runSpacing: AppSpace.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Galería · Tinta y papel',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
              ButtonSegment(value: ThemeMode.dark, label: Text('Oscuro')),
              ButtonSegment(value: ThemeMode.system, label: Text('Sistema')),
            ],
            selected: {mode},
            onSelectionChanged: (s) => onMode(s.first),
          ),
          SegmentedButton<double>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 1, label: Text('Letra 100 %')),
              ButtonSegment(value: 1.5, label: Text('150 %')),
              ButtonSegment(value: 2, label: Text('200 %')),
            ],
            selected: {scale},
            onSelectionChanged: (s) => onScale(s.first),
          ),
          SegmentedButton<_Platform>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _Platform.mobile, label: Text('Móvil')),
              ButtonSegment(
                value: _Platform.desktop,
                label: Text('Escritorio'),
              ),
            ],
            selected: {platform},
            onSelectionChanged: (s) => onPlatform(s.first),
          ),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Con movimiento')),
              ButtonSegment(value: true, label: Text('Reducido')),
            ],
            selected: {still},
            onSelectionChanged: (s) => onStill(s.first),
          ),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Contraste normal')),
              ButtonSegment(value: true, label: Text('Más contraste')),
            ],
            selected: {contrast},
            onSelectionChanged: (s) => onContrast(s.first),
          ),
        ],
      ),
    );
  }
}

class _Sections extends StatefulWidget {
  const _Sections();

  @override
  State<_Sections> createState() => _SectionsState();
}

class _SectionsState extends State<_Sections> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      child: ListView(
        controller: _scroll,
        padding: const EdgeInsets.all(AppSpace.xl),
        children: const [
          // Lo que el dueño revisa en esta ronda, arriba.
          _Section('Secreto en grupos de 4 (DIS-18)', child: _Groups()),
          _Section('Contraseña en grande (DIS-17)', child: _Large()),
          _Section('Algo falló (DIS-20)', child: _Errors()),
          _Section('Más contraste (DIS-19)', child: _Contrast()),
          _Section('Sin tarjetas (DIS-15)', child: _NoCards()),
          _Section('Generar dentro del campo (DIS-16)', child: _Generate()),
          _Section('Color', child: _Swatches()),
          _Section('Letra', child: _TypeSpecimen()),
          _Section('Botones', child: _Buttons()),
          _Section('Campo secreto', child: _Secrets()),
          _Section('Filas de la bóveda', child: _Rows()),
          _Section('Avisos y estados', child: _Notices()),
          _Section('Confirmar', child: _Confirms()),
          _Section('Hoja inferior', child: _Sheets()),
          _Section('Ajustes', child: _Settings()),
          _Section('Resumen de salud', child: _Health()),
          _Section('Paleta de comandos (Ctrl K)', child: _Commands()),
          _Section('Copiado', child: _Clipboard()),
          _Section('Fuerza de la contraseña', child: _Strength()),
          _Section('Búsqueda y filtros', child: _SearchAndFilters()),
          _Section('Código TOTP', child: _Totp()),
          _Section('Barras del celular', child: _MobileBars()),
          _Section('Escritorio en tres paneles', child: _Desktop()),
          _Section('Sin nada', child: _Empty()),
          _Section('Teclado seguro', child: _Keyboard()),
          _Section('Piezas de la v1 en tokens', child: _V1Pieces()),
          _Section('Logo', child: _Logos()),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, {required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: AppSpace.md),
          child,
        ],
      ),
    );
  }
}

// ── Color ───────────────────────────────────────────────────────────────────

class _Swatches extends StatelessWidget {
  const _Swatches();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tokens = <(String, String, Color)>[
      ('paper', 'Papel: fondo', p.paper),
      ('sheet', 'Hoja: tarjetas', p.sheet),
      ('raised', 'Elevada: diálogos', p.raised),
      ('inset', 'Hundida: campos', p.inset),
      ('ink', 'Tinta: texto y principal', p.ink),
      ('inkSoft', 'Tinta suave', p.inkSoft),
      ('inkFaint', 'Tinta tenue', p.inkFaint),
      ('inkGhost', 'Deshabilitado', p.inkGhost),
      ('rule', 'Borde', p.rule),
      ('ruleSoft', 'Borde suave', p.ruleSoft),
      ('ruleStrong', 'Borde de control', p.ruleStrong),
      ('breach', 'Comprometida', p.breach),
      ('breachWash', 'Fondo comprometida', p.breachWash),
      ('weak', 'Débil', p.weak),
      ('weakWash', 'Fondo débil', p.weakWash),
      ('sound', 'Sana', p.sound),
      ('soundWash', 'Fondo sana', p.soundWash),
    ];
    return Wrap(
      spacing: AppSpace.md,
      runSpacing: AppSpace.md,
      children: [
        for (final (name, role, color) in tokens)
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(180),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 56,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: AppRadius.controlAll,
                    border: Border.all(color: p.rule),
                  ),
                ),
                const SizedBox(height: AppSpace.xs),
                Text(role, style: Theme.of(context).textTheme.labelLarge),
                Text(
                  '$name  ${_hex(color)}',
                  style: AppTheme.mono(Theme.of(context).textTheme.labelMedium),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

// ── Letra ───────────────────────────────────────────────────────────────────

class _TypeSpecimen extends StatelessWidget {
  const _TypeSpecimen();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final styles = <(String, TextStyle?)>[
      ('Titular', t.headlineMedium),
      ('Título', t.titleLarge),
      ('Subtítulo', t.titleMedium),
      ('Cuerpo', t.bodyMedium),
      ('Ayuda', t.bodySmall),
      ('Etiqueta', t.labelMedium),
    ];
    return SizedBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (name, style) in styles)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: Text('$name · Contraseña de la bóveda', style: style),
            ),
          const Divider(height: AppSpace.xl),
          Text(
            'Mono, para secretos: Il1| O0o 5S 8B',
            style: AppTheme.mono(t.titleMedium),
          ),
          const SizedBox(height: AppSpace.sm),
          Text.rich(
            TextSpan(
              children: secretSpans(
                'Tr0mpet4-Az#l_2026',
                AppTheme.mono(t.titleLarge),
              ),
            ),
          ),
          Text(
            'Números más gruesos y símbolos en medio, sin otro color.',
            style: t.bodySmall,
          ),
        ],
      ),
    );
  }
}

// ── Botones ─────────────────────────────────────────────────────────────────

class _Buttons extends StatelessWidget {
  const _Buttons();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpace.md,
      runSpacing: AppSpace.md,
      children: [
        PaperButton(label: 'Guardar', icon: Icons.check, onPressed: () {}),
        PaperButton.secondary(label: 'Importar', onPressed: () {}),
        PaperButton.quiet(label: 'Cancelar', onPressed: () {}),
        PaperButton.destructive(
          label: 'Borrar para siempre',
          icon: Icons.delete_outline,
          onPressed: () {},
        ),
        const PaperButton(label: 'Deshabilitado', onPressed: null),
        PaperButton(label: 'Guardando', busy: true, onPressed: () {}),
        PaperButton(
          label: 'Botón que ocupa todo el ancho con un texto largo',
          expand: true,
          onPressed: () {},
        ),
      ],
    );
  }
}

// ── Campo secreto ───────────────────────────────────────────────────────────

class _Secrets extends StatefulWidget {
  const _Secrets();

  @override
  State<_Secrets> createState() => _SecretsState();
}

class _SecretsState extends State<_Secrets> {
  final _c = SecretTextController(text: 'Tr0mpet4-Az#l_2026');
  bool _shown = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SecretField(
          controller: _c,
          label: 'Contraseña',
          helper: 'Prueba a mostrarla: cambia el peso, no el color.',
          revealTooltip: 'Mostrar contraseña',
          hideTooltip: 'Ocultar contraseña',
          copyTooltip: 'Copiar contraseña',
          onCopy: () => Clipboard.setData(ClipboardData(text: _c.text)),
        ),
        const SizedBox(height: AppSpace.lg),
        const TextField(
          decoration: InputDecoration(
            labelText: 'Usuario',
            hintText: 'nombre@correo.com',
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        const TextField(
          decoration: InputDecoration(
            labelText: 'Con error',
            errorText: 'Este campo no puede quedar vacío',
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        PaperSection(
          title: 'Detalle (solo lectura)',
          trailing: PaperButton.quiet(
            label: _shown ? 'Ocultar' : 'Mostrar',
            onPressed: () => setState(() => _shown = !_shown),
          ),
          child: SecretText(value: _c.text, revealed: _shown),
        ),
      ],
    );
  }
}

// ── Generar dentro del campo (DIS-16) ──────────────────────────────────────

/// Cómo queda el campo de contraseña del formulario: Generar junto al ojo, la
/// fuerza debajo, y el largo (8 a 256) y los tipos de letra a la vista.
class _Generate extends StatefulWidget {
  const _Generate();

  @override
  State<_Generate> createState() => _GenerateState();
}

class _GenerateState extends State<_Generate> {
  final _c = SecretTextController();
  var _config = const PasswordConfig();
  String? _last;

  @override
  void initState() {
    super.initState();
    _c.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _generate() {
    _last = PasswordGenerator.generate(_config);
    _c.text = _last!;
  }

  /// Si el campo sigue con lo generado, una opción nueva vuelve a generar.
  void _option(PasswordConfig next) {
    _config = next;
    if (_last != null && _c.text == _last) {
      _generate();
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    const words = ['', 'Débil', 'Regular', 'Buena', 'Fuerte'];
    final level = PasswordGenerator.evaluate(_c.text).index;
    final sets = <(String, bool, PasswordConfig Function(bool))>[
      ('A-Z', _config.useUppercase, (v) => _config.copyWith(useUppercase: v)),
      ('a-z', _config.useLowercase, (v) => _config.copyWith(useLowercase: v)),
      ('0-9', _config.useNumbers, (v) => _config.copyWith(useNumbers: v)),
      ('!@#', _config.useSymbols, (v) => _config.copyWith(useSymbols: v)),
    ];
    final onCount = sets.where((s) => s.$2).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SecretField(
          controller: _c,
          label: 'Contraseña',
          revealTooltip: 'Mostrar contraseña',
          hideTooltip: 'Ocultar contraseña',
          generateTooltip: 'Generar una contraseña',
          onGenerate: _generate,
          copyTooltip: 'Copiar contraseña',
          onCopy: () => Clipboard.setData(ClipboardData(text: _c.text)),
        ),
        if (_c.text.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          StrengthMeter(level: level, label: words[level]),
        ],
        const SizedBox(height: AppSpace.lg),
        LengthField(
          label: 'Largo',
          value: _config.length,
          hint: 'Desliza de 8 a 64 o escribe hasta 256',
          onChanged: (n) => _option(_config.copyWith(length: n)),
        ),
        const SizedBox(height: AppSpace.md),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final s in sets)
              FilterPill(
                label: s.$1,
                selected: s.$2,
                // Siempre queda al menos un tipo de letra encendido.
                onTap: s.$2 && onCount == 1
                    ? () {}
                    : () => _option(s.$3(!s.$2)),
              ),
          ],
        ),
      ],
    );
  }
}

// ── Sin tarjetas (DIS-15, ADR-0014) ─────────────────────────────────────────

/// La forma elegida por el dueño ("Título y línea", 2026-11-30): secciones con
/// título y línea fina, avisos con raya del color al margen y el código entre
/// dos líneas. Nada de cajas: superficie solo para lo que se superpone.
class _NoCards extends StatelessWidget {
  const _NoCards();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    const code = '7KQF 2M9X H4TR P8WD';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Notice(
          tone: SafetyTone.breach,
          title: 'Esta contraseña aparece en una filtración',
          message: 'Cámbiala en el sitio y luego guárdala aquí.',
          action: PaperButton.quiet(
            label: 'Cambiar contraseña',
            onPressed: () {},
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        const PaperSection(
          title: 'Acceso',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(decoration: InputDecoration(labelText: 'Usuario')),
              SizedBox(height: AppSpace.lg),
              SecretField(
                label: 'Contraseña',
                revealTooltip: 'Mostrar contraseña',
                hideTooltip: 'Ocultar contraseña',
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        PaperSection(
          title: 'Código de recuperación',
          trailing: PaperButton.quiet(label: 'Ver de nuevo', onPressed: () {}),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Guárdalo fuera del equipo. Sin él no hay forma de abrir la '
                'bóveda si olvidas la contraseña maestra.',
                style: t.bodyMedium,
              ),
              const SizedBox(height: AppSpace.md),
              SecretBlock(
                value: code,
                copyTooltip: 'Copiar el código',
                onCopy: () =>
                    Clipboard.setData(const ClipboardData(text: code)),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        PaperSection(
          title: 'Salud de la bóveda',
          trailing: const StatePill(label: 'Sana', tone: SafetyTone.sound),
          child: Text(
            '128 credenciales revisadas. Ninguna aparece en filtraciones '
            'conocidas.',
            style: t.bodyMedium,
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        const PaperSection(
          title: 'Bloqueo',
          child: Notice(
            title: 'La bóveda se bloquea sola a los 5 minutos',
            message: 'Puedes cambiarlo en Ajustes.',
          ),
        ),
      ],
    );
  }
}

// ── Filas ───────────────────────────────────────────────────────────────────

Future<void> _noop() async {}

class _Rows extends StatefulWidget {
  const _Rows();

  @override
  State<_Rows> createState() => _RowsState();
}

class _RowsState extends State<_Rows> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    const user = QuickCopy(
      tooltip: 'Copiar usuario',
      icon: Icons.person_outline,
      onCopy: _noop,
    );
    const pass = QuickCopy(tooltip: 'Copiar contraseña', onCopy: _noop);
    const code = QuickCopy(
      tooltip: 'Copiar código',
      icon: Icons.pin_outlined,
      onCopy: _noop,
    );
    final rows = <Widget>[
      CredentialRow(
        icon: credentialTypeIcon(CredentialType.password),
        title: 'Banco Nacional',
        subtitle: 'angel.ezequiel',
        favorite: true,
        favoriteLabel: 'Favorita',
        copies: const [user, pass],
      ),
      CredentialRow(
        icon: credentialTypeIcon(CredentialType.password),
        title: 'Correo personal con un nombre muy largo que no cabe',
        subtitle: 'una.direccion.de.correo.muy.larga@ejemplo.com.mx',
        status: const StatePill(label: 'Comprometida', tone: SafetyTone.breach),
        copies: const [user, pass],
      ),
      CredentialRow(
        icon: credentialTypeIcon(CredentialType.password),
        title: 'Tienda en línea',
        subtitle: 'compras',
        status: const StatePill(label: 'Repetida', tone: SafetyTone.weak),
        copies: const [user, pass],
      ),
      CredentialRow(
        icon: credentialTypeIcon(CredentialType.totp),
        title: 'GitHub',
        subtitle: 'Código de 6 dígitos',
        copies: const [code],
      ),
      CredentialRow(
        icon: credentialTypeIcon(CredentialType.sshKey),
        title: 'Servidor de casa',
        subtitle: 'ed25519',
        copies: const [pass],
      ),
      CredentialRow(
        icon: credentialTypeIcon(CredentialType.apiKey),
        title: 'API del clima',
        copies: const [pass],
      ),
      CredentialRow(
        icon: credentialTypeIcon(CredentialType.secureNote),
        title: 'Notas del seguro',
      ),
      CredentialRow(
        icon: credentialTypeIcon(CredentialType.passkey),
        title: 'Llave de acceso (respaldo)',
        subtitle: 'ejemplo.com',
      ),
    ];
    return SizedBox(
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(color: context.palette.ruleSoft),
            _selectable(i, rows[i] as CredentialRow),
          ],
        ],
      ),
    );
  }

  Widget _selectable(int i, CredentialRow r) => CredentialRow(
    icon: r.icon,
    title: r.title,
    subtitle: r.subtitle,
    status: r.status,
    copies: r.copies,
    favorite: r.favorite,
    favoriteLabel: r.favoriteLabel,
    selected: i == _selected,
    onTap: () => setState(() => _selected = i),
  );
}

// ── Tarjeta ─────────────────────────────────────────────────────────────────

// ── Avisos ──────────────────────────────────────────────────────────────────

class _Notices extends StatelessWidget {
  const _Notices();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Notice(
          tone: SafetyTone.breach,
          title: '3 contraseñas aparecen en una filtración',
          message: 'Cámbialas cuanto antes en esos sitios.',
          action: PaperButton.quiet(label: 'Ver cuáles', onPressed: () {}),
        ),
        const SizedBox(height: AppSpace.md),
        const Notice(
          tone: SafetyTone.weak,
          title: '5 contraseñas se repiten',
          message: 'Si una se filtra, las demás quedan expuestas.',
        ),
        const SizedBox(height: AppSpace.md),
        const Notice(
          tone: SafetyTone.sound,
          title: 'Sincronizado hace un momento',
        ),
        const SizedBox(height: AppSpace.md),
        const Notice(
          title: 'La bóveda se bloquea sola a los 5 minutos',
          message: 'Puedes cambiarlo en Ajustes.',
        ),
        const SizedBox(height: AppSpace.lg),
        const Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            StatePill(label: 'Comprometida', tone: SafetyTone.breach),
            StatePill(label: 'Débil', tone: SafetyTone.weak),
            StatePill(label: 'Por vencer', tone: SafetyTone.weak),
            StatePill(label: 'Sana', tone: SafetyTone.sound),
            StatePill(label: 'Sin revisar'),
          ],
        ),
      ],
    );
  }
}

// ── Confirmar (DIS-6) ───────────────────────────────────────────────────────

class _Confirms extends StatelessWidget {
  const _Confirms();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.md,
          children: [
            PaperButton.secondary(
              label: 'Abrir: cerrar sesión',
              onPressed: () => showPaperConfirm(
                context,
                title: '¿Cerrar la sesión en este equipo?',
                message: 'Tendrás que escribir tu contraseña maestra otra vez.',
                confirmLabel: 'Cerrar sesión',
                cancelLabel: 'Cancelar',
                icon: Icons.lock_outline,
              ),
            ),
            PaperButton.secondary(
              label: 'Abrir: borrar',
              onPressed: () => showPaperConfirm(
                context,
                title: '¿Borrar "Banco Nacional" para siempre?',
                message:
                    'No se puede deshacer. Se borra también de tus '
                    'otros equipos al sincronizar.',
                confirmLabel: 'Borrar para siempre',
                cancelLabel: 'Cancelar',
                destructive: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        // El diálogo tal cual, sin abrirlo, para compararlo de un vistazo.
        const IgnorePointer(
          child: PaperConfirm(
            title: '¿Borrar "Banco Nacional" para siempre?',
            message: 'No se puede deshacer.',
            confirmLabel: 'Borrar para siempre',
            cancelLabel: 'Cancelar',
            destructive: true,
          ),
        ),
      ],
    );
  }
}

// ── Hoja inferior (DIS-10) ──────────────────────────────────────────────────

List<SheetAction> _folderActions(
  BuildContext context, {
  bool favorite = false,
}) {
  void done(String what) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(what)));
  return [
    SheetAction(
      label: favorite ? 'Quitar de favoritas' : 'Marcar como favorita',
      icon: favorite ? Icons.star : Icons.star_outline,
      onSelected: () => done('Favorita'),
    ),
    SheetAction(
      label: 'Cambiar el nombre',
      icon: Icons.edit_outlined,
      onSelected: () => done('Cambiar el nombre'),
    ),
    SheetAction(
      label: 'Mover a otra carpeta',
      icon: Icons.drive_file_move_outline,
      detail: 'Hoy en Trabajo / Clientes',
      onSelected: () => done('Mover'),
    ),
    SheetAction(
      label: 'Borrar la carpeta',
      icon: Icons.delete_outline,
      detail: 'Sus credenciales pasan a la bóveda, no se borran',
      destructive: true,
      onSelected: () => done('Borrar'),
    ),
  ];
}

class _Sheets extends StatefulWidget {
  const _Sheets();

  @override
  State<_Sheets> createState() => _SheetsState();
}

class _SheetsState extends State<_Sheets> {
  String _lock = '5 minutos';

  static const _locks = ['1 minuto', '5 minutos', '15 minutos', 'Nunca'];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.md,
          children: [
            PaperButton.secondary(
              label: 'Abrir: acciones de carpeta',
              onPressed: () => showPaperActions(
                context,
                title: 'Clientes',
                actions: _folderActions(context),
              ),
            ),
            PaperButton.secondary(
              label: 'Abrir: elegir un valor',
              onPressed: () => showPaperActions(
                context,
                title: 'Bloquear la bóveda',
                message: 'Después de este tiempo sin usarla.',
                actions: [
                  for (final l in _locks)
                    SheetAction(
                      label: l,
                      icon: Icons.lock_clock_outlined,
                      selected: l == _lock,
                      onSelected: () => setState(() => _lock = l),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        // La hoja tal cual, sin abrirla, para verla con la letra de la galería.
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: PaperSheet.maxWidth),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: p.raised,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadius.sheet),
                ),
                border: Border.all(color: p.rule),
              ),
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpace.lg),
                child: IgnorePointer(
                  child: PaperSheet(
                    title: 'Clientes',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final a in _folderActions(context, favorite: true))
                          SheetActionTile(action: a, onTap: () {}),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Ajustes (DIS-11) ────────────────────────────────────────────────────────

class _Settings extends StatefulWidget {
  const _Settings();

  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  bool _hello = true;
  bool _hibp = false;
  String _theme = 'system';
  int _lock = 5;
  int _wipe = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingGroup(
          title: 'Acceso',
          footnote: 'Se aplica solo en este equipo.',
          children: [
            SettingToggle(
              icon: Icons.fingerprint,
              label: 'Desbloquear con Windows Hello',
              detail: 'Tu contraseña maestra sigue sirviendo.',
              value: _hello,
              onChanged: (v) => setState(() => _hello = v),
            ),
            SettingChoice<int>(
              icon: Icons.lock_clock_outlined,
              label: 'Bloquear la bóveda',
              detail: 'Después de este tiempo sin usarla.',
              value: _lock,
              options: const [
                SettingOption(1, '1 minuto'),
                SettingOption(5, '5 minutos'),
                SettingOption(15, '15 minutos'),
                SettingOption(60, '1 hora'),
                SettingOption(
                  0,
                  'Nunca',
                  detail: 'Solo si nadie más usa el equipo',
                ),
              ],
              onChanged: (v) => setState(() => _lock = v),
            ),
            SettingChoice<int>(
              icon: Icons.delete_sweep_outlined,
              label: 'Borrar tras intentos fallidos',
              value: _wipe,
              options: const [
                SettingOption(0, 'Nunca'),
                SettingOption(10, 'A los 10 intentos'),
                SettingOption(20, 'A los 20 intentos'),
              ],
              onChanged: (v) => setState(() => _wipe = v),
            ),
            const SettingToggle(
              icon: Icons.keyboard_outlined,
              label: 'Teclado seguro',
              detail: 'Deshabilitado: así se ve una fila que no se puede usar.',
              value: false,
              onChanged: null,
            ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        SettingGroup(
          title: 'Apariencia',
          children: [
            SettingOptions<String>(
              icon: Icons.contrast,
              label: 'Tema',
              value: _theme,
              options: const [
                SettingOption(
                  'light',
                  'Claro',
                  icon: Icons.light_mode_outlined,
                ),
                SettingOption('dark', 'Oscuro', icon: Icons.dark_mode_outlined),
                SettingOption(
                  'system',
                  'Como el sistema',
                  icon: Icons.computer_outlined,
                ),
              ],
              onChanged: (v) => setState(() => _theme = v),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        SettingGroup(
          title: 'Datos',
          children: [
            SettingLink(
              icon: Icons.sync,
              label: 'Sincronizar',
              value: '2 equipos',
              onTap: () {},
            ),
            SettingToggle(
              icon: Icons.travel_explore,
              label: 'Revisar filtraciones (HIBP)',
              detail: 'Manda solo el inicio del hash, nunca la contraseña.',
              value: _hibp,
              onChanged: (v) => setState(() => _hibp = v),
            ),
            SettingLink(
              icon: Icons.download_outlined,
              label: 'Importar y exportar',
              detail: 'Bitwarden, 1Password, CSV',
              onTap: () {},
            ),
            SettingLink(
              icon: Icons.delete_forever_outlined,
              label: 'Borrar la bóveda de este equipo',
              destructive: true,
              onTap: () {},
            ),
          ],
        ),
      ],
    );
  }
}

// ── Resumen de salud (DIS-12) ───────────────────────────────────────────────

class _Health extends StatefulWidget {
  const _Health();

  @override
  State<_Health> createState() => _HealthState();
}

class _HealthState extends State<_Health> {
  String? _filter;

  HealthCount _count(String label, int n, SafetyTone tone, {IconData? icon}) =>
      HealthCount(
        label: label,
        count: n,
        tone: tone,
        icon: icon,
        selected: _filter == label,
        onTap: () => setState(() => _filter = _filter == label ? null : label),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HealthSummary(
          title: 'Salud de la bóveda',
          score: 62,
          scoreLabel: 'Puntaje 62 de 100',
          verdict: 'Cambia primero las 3 comprometidas.',
          footnote: 'Revisado hace un momento · con filtraciones (HIBP)',
          counts: [
            _count('Comprometidas', 3, SafetyTone.breach),
            _count('Débiles', 5, SafetyTone.weak),
            _count(
              'Repetidas',
              2,
              SafetyTone.weak,
              icon: Icons.content_copy_outlined,
            ),
            _count('Sanas', 41, SafetyTone.sound),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        const HealthSummary(
          title: 'Salud de la bóveda',
          score: 96,
          scoreLabel: 'Puntaje 96 de 100',
          verdict: 'Todo en orden.',
          counts: [
            HealthCount(
              label: 'Comprometidas',
              count: 0,
              tone: SafetyTone.breach,
            ),
            HealthCount(label: 'Débiles', count: 0, tone: SafetyTone.weak),
            HealthCount(label: 'Sanas', count: 51, tone: SafetyTone.sound),
          ],
        ),
      ],
    );
  }
}

// ── Paleta Ctrl+K (DIS-13) ──────────────────────────────────────────────────

Widget _commandPanel(BuildContext context, {bool autofocus = true}) {
  void run(String what) {
    if (autofocus) Navigator.of(context).pop();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(what)));
  }

  return CommandPanel(
    autofocus: autofocus,
    hint: 'Busca una credencial o una acción',
    clearTooltip: 'Borrar',
    emptyTitle: 'Nada con esa búsqueda',
    emptyMessage: 'Prueba con el sitio o el usuario.',
    moveLabel: 'Moverse',
    runLabel: 'Abrir',
    closeLabel: 'Cerrar',
    groups: [
      CommandGroup(
        title: 'Acciones',
        items: [
          CommandItem(
            label: 'Nueva credencial',
            icon: Icons.add,
            shortcut: 'Ctrl N',
            keywords: 'crear agregar new',
            onRun: () => run('Nueva credencial'),
          ),
          CommandItem(
            label: 'Generar una contraseña',
            icon: Icons.password,
            shortcut: 'Ctrl G',
            keywords: 'generador generator',
            onRun: () => run('Generador'),
          ),
          CommandItem(
            label: 'Ir a Seguridad',
            icon: Icons.shield_outlined,
            keywords: 'auditoria audit',
            onRun: () => run('Seguridad'),
          ),
          CommandItem(
            label: 'Bloquear la bóveda',
            icon: Icons.lock_outline,
            shortcut: 'Ctrl L',
            keywords: 'lock cerrar',
            onRun: () => run('Bloquear'),
          ),
        ],
      ),
      CommandGroup(
        title: 'Credenciales',
        limit: 6,
        items: [
          for (final (name, user, type) in const [
            ('Banco Nacional', 'ana@correo.mx', CredentialType.password),
            ('Correo personal', 'ana@correo.mx', CredentialType.password),
            ('GitHub', 'ana-dev', CredentialType.totp),
            ('Servidor de casa', 'ana@192.168.1.20', CredentialType.sshKey),
            ('Contraseña del router', 'admin', CredentialType.password),
            (
              'Notas del seguro médico',
              'Póliza 4471',
              CredentialType.secureNote,
            ),
            ('API de pagos', 'producción', CredentialType.apiKey),
          ])
            CommandItem(
              label: name,
              detail: user,
              icon: credentialTypeIcon(type),
              onRun: () => run(name),
            ),
        ],
      ),
    ],
  );
}

class _Commands extends StatelessWidget {
  const _Commands();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: PaperButton.secondary(
            label: 'Abrir: paleta de comandos',
            onPressed: () =>
                showCommandPanel<void>(context, builder: _commandPanel),
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        // Tal cual, sin abrirla: se escribe y se navega con el teclado aquí
        // mismo, con la letra de la galería.
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: CommandPanel.maxWidth,
              maxHeight: 560,
            ),
            child: Builder(
              builder: (context) => _commandPanel(context, autofocus: false),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Copiado (DIS-6) ─────────────────────────────────────────────────────────

String _copied(int s) => 'Contraseña copiada · se borra en $s s';

class _Clipboard extends StatelessWidget {
  const _Clipboard();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PaperButton.secondary(
          label: 'Copiar (abajo sale el aviso)',
          icon: Icons.content_copy_outlined,
          onPressed: () {
            ScaffoldMessenger.of(context)
              ..clearSnackBars()
              ..showSnackBar(
                clipboardSnackBar(message: _copied, seconds: 30),
                snackBarAnimationStyle: AppMotion.style(context),
              );
          },
        ),
        const SizedBox(height: AppSpace.lg),
        // El aviso quieto sobre tinta, como se ve dentro del SnackBar.
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.md,
          ),
          decoration: BoxDecoration(
            color: p.ink,
            borderRadius: AppRadius.controlAll,
          ),
          child: const ClipboardNotice(message: _copied, seconds: 30),
        ),
      ],
    );
  }
}

// ── Fuerza (DIS-6) ──────────────────────────────────────────────────────────

class _Strength extends StatelessWidget {
  const _Strength();

  @override
  Widget build(BuildContext context) {
    const levels = ['Vacía', 'Débil', 'Regular', 'Buena', 'Fuerte'];
    final t = Theme.of(context).textTheme;
    return SizedBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < levels.length; i++) ...[
            if (i == 0) Text('Vacía (no se ve la palabra)', style: t.bodySmall),
            StrengthMeter(level: i, label: levels[i]),
            if (i < levels.length - 1) const SizedBox(height: AppSpace.lg),
          ],
        ],
      ),
    );
  }
}

// ── Búsqueda y filtros ──────────────────────────────────────────────────────

class _SearchAndFilters extends StatefulWidget {
  const _SearchAndFilters();

  @override
  State<_SearchAndFilters> createState() => _SearchAndFiltersState();
}

class _SearchAndFiltersState extends State<_SearchAndFilters> {
  int _filter = 0;

  @override
  Widget build(BuildContext context) {
    const filters = <(String, IconData?)>[
      ('Todo', null),
      ('Favoritas', Icons.star_outline),
      ('Contraseñas', Icons.key_outlined),
      ('Códigos', Icons.timer_outlined),
      ('Trabajo', Icons.folder_outlined),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SearchField(
          hint: 'Buscar en la bóveda',
          clearTooltip: 'Borrar búsqueda',
          shortcutHint: 'Ctrl K',
        ),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: AppSpace.sm,
          children: [
            for (var i = 0; i < filters.length; i++)
              FilterPill(
                label: filters[i].$1,
                icon: filters[i].$2,
                selected: i == _filter,
                onTap: () => setState(() => _filter = i),
              ),
          ],
        ),
        const SectionLabel('Trabajo › Clientes › Norte'),
      ],
    );
  }
}

// ── TOTP ────────────────────────────────────────────────────────────────────

class _Totp extends StatefulWidget {
  const _Totp();

  @override
  State<_Totp> createState() => _TotpState();
}

class _TotpState extends State<_Totp> {
  late final Timer _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = 30 - DateTime.now().second % 30;
    return SizedBox(
      child: Wrap(
        spacing: AppSpace.xxl,
        runSpacing: AppSpace.lg,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TotpCode(code: '492019', secondsLeft: left),
          TotpCode(code: '492019', secondsLeft: left, large: false),
        ],
      ),
    );
  }
}

// ── Barras ──────────────────────────────────────────────────────────────────

class _MobileBars extends StatefulWidget {
  const _MobileBars();

  @override
  State<_MobileBars> createState() => _MobileBarsState();
}

class _MobileBarsState extends State<_MobileBars> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return Center(
      child: Container(
        width: 400,
        height: 560 + (scale - 1) * 120,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: AppRadius.cardAll,
          border: Border.all(color: p.ruleStrong),
        ),
        child: Scaffold(
          appBar: PaperTopBar(
            title: 'Bóveda',
            textScale: scale,
            automaticallyImplyLeading: false,
            actions: [
              IconButton(
                tooltip: 'Nueva credencial',
                icon: const Icon(Icons.add),
                onPressed: () {},
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(AppSpace.md),
            children: [
              const SearchField(
                hint: 'Buscar',
                clearTooltip: 'Borrar búsqueda',
              ),
              const SizedBox(height: AppSpace.sm),
              CredentialRow(
                icon: credentialTypeIcon(CredentialType.password),
                title: 'Banco Nacional',
                subtitle: 'angel.ezequiel',
                copies: const [
                  QuickCopy(tooltip: 'Copiar contraseña', onCopy: _noop),
                ],
              ),
            ],
          ),
          bottomNavigationBar: PaperBottomBar(
            index: _tab,
            onSelect: (i) => setState(() => _tab = i),
            destinations: const [
              BarDestination(
                icon: Icons.lock_outline,
                selectedIcon: Icons.lock,
                label: 'Bóveda',
              ),
              BarDestination(
                icon: Icons.shield_outlined,
                selectedIcon: Icons.shield,
                label: 'Seguridad',
              ),
              BarDestination(
                icon: Icons.settings_outlined,
                selectedIcon: Icons.settings,
                label: 'Ajustes',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Escritorio ──────────────────────────────────────────────────────────────

class _Desktop extends StatefulWidget {
  const _Desktop();

  @override
  State<_Desktop> createState() => _DesktopState();
}

class _DesktopState extends State<_Desktop> {
  int _nav = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    const navs = <(IconData, String, int?, String)>[
      (Icons.lock_outline, 'Bóveda', 128, 'Ctrl 1'),
      (Icons.star_outline, 'Favoritas', 12, 'Ctrl 2'),
      (Icons.shield_outlined, 'Seguridad', null, 'Ctrl 3'),
      (Icons.settings_outlined, 'Ajustes', null, 'Ctrl ,'),
    ];
    return Container(
      height: 520 + (scale - 1) * 160,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: p.ruleStrong),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: 1100 + (scale - 1) * 300,
          child: DesktopPanes(
            navWidth: 248 + (scale - 1) * 100,
            listWidth: 360 + (scale - 1) * 120,
            nav: ListView(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
              children: [
                for (var i = 0; i < navs.length; i++)
                  NavItem(
                    icon: navs[i].$1,
                    label: navs[i].$2,
                    count: navs[i].$3,
                    shortcut: navs[i].$4,
                    selected: i == _nav,
                    onTap: () => setState(() => _nav = i),
                  ),
              ],
            ),
            list: ListView(
              padding: const EdgeInsets.all(AppSpace.md),
              children: [
                const SearchField(
                  hint: 'Buscar',
                  clearTooltip: 'Borrar búsqueda',
                  shortcutHint: 'Ctrl K',
                ),
                const SizedBox(height: AppSpace.sm),
                CredentialRow(
                  icon: credentialTypeIcon(CredentialType.password),
                  title: 'Banco Nacional',
                  subtitle: 'angel.ezequiel',
                  selected: true,
                  copies: const [
                    QuickCopy(tooltip: 'Copiar contraseña', onCopy: _noop),
                  ],
                ),
                CredentialRow(
                  icon: credentialTypeIcon(CredentialType.totp),
                  title: 'GitHub',
                  copies: const [
                    QuickCopy(tooltip: 'Copiar código', onCopy: _noop),
                  ],
                ),
              ],
            ),
            detail: ListView(
              padding: const EdgeInsets.all(AppSpace.xl),
              children: [
                Text('Banco Nacional', style: t.headlineSmall),
                const SizedBox(height: AppSpace.lg),
                SizedBox(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Usuario', style: t.labelMedium),
                      Text('angel.ezequiel', style: t.bodyLarge),
                      const SizedBox(height: AppSpace.md),
                      Text('Contraseña', style: t.labelMedium),
                      const SecretText(
                        value: 'Tr0mpet4-Az#l_2026',
                        revealed: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Vacío ───────────────────────────────────────────────────────────────────

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      child: EmptyNote(
        icon: Icons.search_off_outlined,
        title: 'Nada coincide con "banco"',
        message: 'Prueba con otra palabra o quita los filtros.',
        action: PaperButton.secondary(
          label: 'Quitar filtros',
          onPressed: () {},
        ),
      ),
    );
  }
}

// ── Teclado seguro (DIS-7) ──────────────────────────────────────────────────

class _Keyboard extends StatelessWidget {
  const _Keyboard();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: ClipRRect(
          borderRadius: AppRadius.cardAll,
          child: DecoratedBox(
            decoration: AppDepth.card(context.palette),
            child: SecureKeyboard(
              onComplete: (_) {},
              onCancel: () {},
              hintText: 'Contraseña maestra',
            ),
          ),
        ),
      ),
    );
  }
}

// ── Piezas de la v1 (DIS-7) ─────────────────────────────────────────────────
// Las que las pantallas de la v1 todavía usan, ya en tokens: así se ven
// mientras C rehace cada pantalla con el kit.

class _V1Pieces extends StatelessWidget {
  const _V1Pieces();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(text: 'Detalle'),
        DetailGroup(
          children: [
            KvRow(
              label: 'Usuario',
              value: 'angel.ezequiel',
              icon: Icons.person_outline,
            ),
            KvRow(
              label: 'Sitio',
              value: 'https://banco-nacional.ejemplo.com.mx/acceso',
              icon: Icons.link,
            ),
            KvRow(
              label: 'Notas',
              value:
                  'Cuenta de nómina. La tarjeta física se renueva en '
                  'marzo; el token se pide en sucursal.',
              multiline: true,
            ),
          ],
        ),
        SizedBox(height: AppSpace.lg),
        Wrap(
          spacing: AppSpace.lg,
          runSpacing: AppSpace.md,
          children: [
            ScoreRing(score: 92),
            ScoreRing(score: 64),
            ScoreRing(score: 31),
          ],
        ),
      ],
    );
  }
}

// ── Logo (DIS-4) ────────────────────────────────────────────────────────────

class _Logos extends StatelessWidget {
  const _Logos();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpace.md,
      runSpacing: AppSpace.md,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _LogoGround(ground: AppPalette.light.paper),
        _LogoGround(ground: AppPalette.dark.paper),
        const SoloKeyMark(size: 64),
      ],
    );
  }
}

/// El icono a 128, 48, 32 y 16 sobre un fondo fijo (claro u oscuro), como en
/// un lanzador o la barra de tareas.
class _LogoGround extends StatelessWidget {
  const _LogoGround({required this.ground});

  final Color ground;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ground,
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: context.palette.rule),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final s in const [128.0, 48.0, 32.0, 16.0]) ...[
              SoloKeyAppIcon(size: s),
              if (s != 16) const SizedBox(width: AppSpace.lg),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Grupos de cuatro (DIS-18) ───────────────────────────────────────────────

/// El secreto revelado en grupos de cuatro, de 24, de 64 y una frase (que no
/// se agrupa). Copiar y pegar abajo comprueba que lo copiado no trae huecos.
class _Groups extends StatefulWidget {
  const _Groups();

  @override
  State<_Groups> createState() => _GroupsState();
}

class _GroupsState extends State<_Groups> {
  static const _short = 'Tr0mpet4-Az#l_2026kQ!x9W';
  static const _long =
      'h7#Qe2!vLp9@Xr4^Tz8&Mb3*Ns6%Kd1+Wf5=Gj0~Yc2?Ua7Io9lO0Il1|S5s8B3e';
  static const _phrase = 'caballo bateria grapa correcta';
  final _field = SecretTextController(text: _short);
  final _paste = TextEditingController();
  String? _copied;

  @override
  void initState() {
    super.initState();
    _paste.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _field.dispose();
    _paste.dispose();
    super.dispose();
  }

  Future<bool> _copy(String v) async {
    await Clipboard.setData(ClipboardData(text: v));
    setState(() => _copied = v);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.palette;
    Widget sample(String title, String value) => PaperSection(
      title: title,
      trailing: CopyButton(tooltip: 'Copiar', onCopy: () => _copy(value)),
      child: SecretText(value: value, revealed: true, style: t.titleLarge),
    );

    final pasted = _paste.text;
    final same = _copied != null && pasted == _copied;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sample('24 caracteres', _short),
        const SizedBox(height: AppSpace.lg),
        sample('64 caracteres', _long),
        const SizedBox(height: AppSpace.lg),
        sample('Una frase: no se agrupa, ya trae sus espacios', _phrase),
        const SizedBox(height: AppSpace.lg),
        SecretField(
          controller: _field,
          label: 'Campo (toca el ojo para verla agrupada)',
          revealTooltip: 'Mostrar contraseña',
          hideTooltip: 'Ocultar contraseña',
          copyTooltip: 'Copiar contraseña',
          onCopy: () => _copy(_field.text),
        ),
        const SizedBox(height: AppSpace.lg),
        TextField(
          controller: _paste,
          style: AppTheme.mono(t.bodyLarge),
          decoration: const InputDecoration(
            labelText: 'Pega aquí lo copiado',
            helperText: 'Debe quedar igual, sin espacios entre los grupos.',
          ),
        ),
        if (pasted.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          Text(
            same
                ? 'Igual a lo copiado: ${pasted.length} caracteres, sin huecos.'
                : 'No es igual a lo último que copiaste.',
            style: t.bodyMedium!.copyWith(color: same ? p.sound : p.breach),
          ),
        ],
      ],
    );
  }
}

// ── Contraseña en grande (DIS-17) ───────────────────────────────────────────

const _names = SecretCharNames(
  upper: 'mayúscula',
  lower: 'minúscula',
  digit: 'número',
  symbol: 'símbolo',
  space: 'espacio',
);

final _groups = SecretGroupLabels(
  open: 'De a un grupo',
  previous: 'Anterior',
  next: 'Siguiente',
  done: 'Listo',
  close: 'Cerrar',
  position: (g, n) => 'Grupo $g de $n',
);

/// La hoja con cada carácter grande y numerado, y la misma pieza en línea
/// (como iría en el panel de detalle del escritorio).
class _Large extends StatelessWidget {
  const _Large();

  static const _value = 'Tr0mPet4-Az#l 2026kO!xSW';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.md,
          children: [
            PaperButton.secondary(
              label: 'Ver en grande (24)',
              icon: Icons.text_increase,
              onPressed: () => showSecretLarge(
                context,
                value: _value,
                names: _names,
                groups: _groups,
                title: 'Banco Nacional',
                message:
                    '24 caracteres. Los números van más gruesos; la flecha marca '
                    'las mayúsculas que se parecen a su minúscula.',
              ),
            ),
            PaperButton.secondary(
              label: 'Ver en grande (64)',
              icon: Icons.text_increase,
              onPressed: () => showSecretLarge(
                context,
                value: _GroupsState._long,
                names: _names,
                groups: _groups,
                title: 'Wifi de la casa',
                message: '64 caracteres.',
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        const PaperSection(
          title: 'En línea (panel de detalle)',
          child: SecretLarge(value: _value, names: _names),
        ),
      ],
    );
  }
}

// ── Algo falló (DIS-20) ─────────────────────────────────────────────────────

/// Los tres casos de C: la sincronización, una importación y la consulta de
/// filtraciones. "Volver a intentar" espera 2 s y falla otra vez (o sale bien
/// al tercer intento en la primera), para ver el botón ocupado.
class _Errors extends StatefulWidget {
  const _Errors();

  @override
  State<_Errors> createState() => _ErrorsState();
}

class _ErrorsState extends State<_Errors> {
  var _syncTries = 0;

  Future<void> _wait() => Future<void>.delayed(const Duration(seconds: 2));

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_syncTries < 2)
          ErrorNote(
            icon: Icons.sync_problem,
            title: 'No se pudo sincronizar con tu computadora',
            message: _syncTries == 0
                ? 'Revisa que los dos equipos estén en la misma wifi y que '
                      'SoloKey esté abierta en la computadora.'
                : 'Sigue sin responder. Revisa la wifi de los dos equipos.',
            retryLabel: 'Volver a intentar',
            onRetry: () async {
              await _wait();
              setState(() => _syncTries++);
            },
          )
        else
          Notice(
            tone: SafetyTone.sound,
            title: 'Sincronizado hace un momento',
            action: PaperButton.quiet(
              label: 'Volver a ver el error',
              onPressed: () => setState(() => _syncTries = 0),
            ),
          ),
        const SizedBox(height: AppSpace.lg),
        ErrorNote(
          icon: Icons.file_open_outlined,
          title: 'No se pudo leer el archivo',
          message:
              'No parece una exportación de otro gestor. Prueba con el '
              'archivo CSV que te dio tu gestor anterior.',
          retryLabel: 'Elegir otro archivo',
          onRetry: _wait,
        ),
        const SizedBox(height: AppSpace.lg),
        ErrorNote(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudo revisar si hay filtraciones',
          message:
              'Hace falta internet para esta revisión. Tus contraseñas no '
              'salen del equipo.',
          retryLabel: 'Volver a intentar',
          onRetry: _wait,
        ),
        const SizedBox(height: AppSpace.lg),
        const ErrorNote(
          title: 'Sin botón: no hay nada que volver a intentar',
          message: 'La copia de seguridad está dañada y no se puede abrir.',
          tone: SafetyTone.breach,
        ),
      ],
    );
  }
}

// ── Más contraste (DIS-19) ──────────────────────────────────────────────────

/// Lo mismo con la paleta normal y con la de más contraste, lado a lado, en el
/// tema de ahora. En la app no hay botón: lo pide el sistema.
class _Contrast extends StatelessWidget {
  const _Contrast();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final desktop = Theme.of(context).visualDensity != VisualDensity.standard;
    ThemeData theme(bool hc) => dark
        ? AppTheme.dark(desktop: desktop, highContrast: hc)
        : AppTheme.light(desktop: desktop, highContrast: hc);
    return Wrap(
      spacing: AppSpace.xl,
      runSpacing: AppSpace.xl,
      children: [
        for (final hc in [false, true])
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Theme(
              data: theme(hc),
              child: _ContrastSample(title: hc ? 'Más contraste' : 'Normal'),
            ),
          ),
      ],
    );
  }
}

class _ContrastSample extends StatelessWidget {
  const _ContrastSample({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return ColoredBox(
      color: p.paper,
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PaperSection(
              title: title,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Banco Nacional', style: t.titleMedium),
                  Text(
                    'angel.ezequiel (tinta suave)',
                    style: t.bodyMedium!.copyWith(color: p.inkSoft),
                  ),
                  Text(
                    'Cambiada hace 3 meses (tinta tenue)',
                    style: t.bodySmall!.copyWith(color: p.inkFaint),
                  ),
                  Divider(height: AppSpace.xl, color: p.rule),
                  const TextField(
                    decoration: InputDecoration(
                      labelText: 'Usuario',
                      hintText: 'nombre@correo.com',
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  PaperButton.secondary(label: 'Importar', onPressed: () {}),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
