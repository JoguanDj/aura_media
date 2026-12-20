import 'package:material_ui/material_ui.dart';

class AuraRadii {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 26;
}

/// Paleta de colores de una piel (skin) con estilo glassmorphism.
class SkinPalette {
  const SkinPalette({
    required this.id,
    required this.name,
    required this.tagline,
    required this.bg,
    required this.bgTop,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.primary,
    required this.secondary,
    required this.amber,
    required this.green,
    required this.rose,
  });
  final String id;
  final String name;
  final String tagline;
  final Color bg;
  final Color bgTop;
  final Color surface;
  final Color surface2;
  final Color surface3;
  final Color primary;
  final Color secondary;
  final Color amber;
  final Color green;
  final Color rose;
}

/// Pieles disponibles. La primera es la predeterminada (Aura Wave).
const List<SkinPalette> skinPalettes = <SkinPalette>[
  SkinPalette(
    id: 'wave',
    name: 'Aura Wave',
    tagline: 'Teal e índigo (original)',
    bg: Color(0xFF080B11),
    bgTop: Color(0xFF0F1520),
    surface: Color(0xFF121926),
    surface2: Color(0xFF182131),
    surface3: Color(0xFF1E2A3D),
    primary: Color(0xFF35DCC8),
    secondary: Color(0xFF7A86FF),
    amber: Color(0xFFF2B45C),
    green: Color(0xFF8DDA72),
    rose: Color(0xFFFF7A9C),
  ),
  SkinPalette(
    id: 'sunset',
    name: 'Atardecer',
    tagline: 'Ámbar y coral',
    bg: Color(0xFF120A0E),
    bgTop: Color(0xFF1A1016),
    surface: Color(0xFF1E141A),
    surface2: Color(0xFF271B23),
    surface3: Color(0xFF31232C),
    primary: Color(0xFFF5A85C),
    secondary: Color(0xFFFF7A9C),
    amber: Color(0xFFF2D06C),
    green: Color(0xFF9BD97A),
    rose: Color(0xFFFF9EB5),
  ),
  SkinPalette(
    id: 'violet',
    name: 'Violeta',
    tagline: 'Violeta y rosa',
    bg: Color(0xFF0B0913),
    bgTop: Color(0xFF121022),
    surface: Color(0xFF16132B),
    surface2: Color(0xFF1E1A38),
    surface3: Color(0xFF272247),
    primary: Color(0xFFA78BFA),
    secondary: Color(0xFFF472B6),
    amber: Color(0xFFFBBF74),
    green: Color(0xFF6EE7B7),
    rose: Color(0xFFFB7185),
  ),
  SkinPalette(
    id: 'emerald',
    name: 'Esmeralda',
    tagline: 'Verde y lima',
    bg: Color(0xFF07110D),
    bgTop: Color(0xFF0D1A15),
    surface: Color(0xFF101C18),
    surface2: Color(0xFF16251F),
    surface3: Color(0xFF1D3029),
    primary: Color(0xFF34D399),
    secondary: Color(0xFFA3E635),
    amber: Color(0xFFFBBF24),
    green: Color(0xFF8DDA72),
    rose: Color(0xFFFB7185),
  ),
  SkinPalette(
    id: 'glacier',
    name: 'Glaciar',
    tagline: 'Azul hielo',
    bg: Color(0xFF070D16),
    bgTop: Color(0xFF0D1522),
    surface: Color(0xFF101827),
    surface2: Color(0xFF16202F),
    surface3: Color(0xFF1D2A3D),
    primary: Color(0xFF7DD3FC),
    secondary: Color(0xFF818CF8),
    amber: Color(0xFFFCD34D),
    green: Color(0xFF6EE7B7),
    rose: Color(0xFFFDA4AF),
  ),
  SkinPalette(
    id: 'rose',
    name: 'Rosa',
    tagline: 'Rosa y durazno',
    bg: Color(0xFF140A11),
    bgTop: Color(0xFF1D1019),
    surface: Color(0xFF241520),
    surface2: Color(0xFF2E1B28),
    surface3: Color(0xFF3A2332),
    primary: Color(0xFFFF7A9C),
    secondary: Color(0xFFFFB86B),
    amber: Color(0xFFFFD08A),
    green: Color(0xFF86EFAC),
    rose: Color(0xFFFF9EB5),
  ),
];

/// Se incrementa al cambiar la piel para reconstruir el tema de Material.
final ValueNotifier<int> skinRevision = ValueNotifier<int>(0);

class AuraColors {
  // Neutros: iguales en todas las pieles (fondo oscuro, texto claro).
  static const Color line = Color(0x14FFFFFF);
  static const Color lineStrong = Color(0x2EFFFFFF);
  static const Color text = Color(0xFFF5F7FB);
  static const Color muted = Color(0xFFA7B3C5);
  static const Color muted2 = Color(0xFF7D8AA0);

  // Dinámicos: los reemplaza la piel activa mediante [applySkin].
  static Color bg = const Color(0xFF080B11);
  static Color bgTop = const Color(0xFF0F1520);
  static Color surface = const Color(0xFF121926);
  static Color surface2 = const Color(0xFF182131);
  static Color surface3 = const Color(0xFF1E2A3D);

  static Color teal = const Color(0xFF35DCC8);
  static Color indigo = const Color(0xFF7A86FF);
  static Color amber = const Color(0xFFF2B45C);
  static Color green = const Color(0xFF8DDA72);
  static Color rose = const Color(0xFFFF7A9C);

  static LinearGradient brand = const LinearGradient(
    colors: <Color>[Color(0xFF35DCC8), Color(0xFF7A86FF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient aurora = LinearGradient(
    colors: <Color>[Color(0xFF1A6B73), Color(0xFF2D3F8F), Color(0xFF141A26)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Aplica una piel: reemplaza los colores dinámicos, el degradado de marca,
  /// los tonos de navegación y avisa para reconstruir el tema.
  static void applySkin(SkinPalette s) {
    bg = s.bg;
    bgTop = s.bgTop;
    surface = s.surface;
    surface2 = s.surface2;
    surface3 = s.surface3;
    teal = s.primary;
    indigo = s.secondary;
    amber = s.amber;
    green = s.green;
    rose = s.rose;
    brand = LinearGradient(
      colors: <Color>[s.primary, s.secondary],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
    auraSections = <AuraSection>[
      AuraSection(label: 'Inicio', icon: Icons.home_rounded, hue: teal, description: 'Tu centro multimedia'),
      AuraSection(label: 'Biblioteca', icon: Icons.library_music_rounded, hue: indigo, description: 'Tu audio, organizado'),
      AuraSection(label: 'Cola', icon: Icons.downloading_rounded, hue: amber, description: 'Descargas y conversiones'),
      AuraSection(label: 'Ajustes', icon: Icons.tune_rounded, hue: green, description: 'Preferencias'),
    ];
    skinRevision.value++;
  }
}

class AuraSection {
  const AuraSection({
    required this.label,
    required this.icon,
    required this.hue,
    required this.description,
  });
  final String label;
  final IconData icon;
  final Color hue;
  final String description;
}

List<AuraSection> auraSections = <AuraSection>[
  AuraSection(label: 'Inicio', icon: Icons.home_rounded, hue: AuraColors.teal, description: 'Tu centro multimedia'),
  AuraSection(label: 'Biblioteca', icon: Icons.library_music_rounded, hue: AuraColors.indigo, description: 'Tu audio, organizado'),
  AuraSection(label: 'Cola', icon: Icons.downloading_rounded, hue: AuraColors.amber, description: 'Descargas y conversiones'),
  AuraSection(label: 'Ajustes', icon: Icons.tune_rounded, hue: AuraColors.green, description: 'Preferencias'),
];

ThemeData buildAuraTheme() {
  final ColorScheme scheme = ColorScheme.dark(
    primary: AuraColors.teal,
    onPrimary: const Color(0xFF06201C),
    secondary: AuraColors.indigo,
    onSecondary: Colors.white,
    surface: AuraColors.surface,
    onSurface: AuraColors.text,
    error: AuraColors.rose,
    onError: Colors.white,
    outline: AuraColors.lineStrong,
  );

  final TextTheme base = ThemeData.dark(useMaterial3: true).textTheme.apply(
    fontFamily: 'Sora',
  );
  TextStyle t(TextStyle? s, {Color? color, FontWeight? weight, double? size, double? height, double? ls}) {
    final TextStyle v = s ?? const TextStyle();
    return v.copyWith(color: color, fontWeight: weight, fontSize: size, height: height, letterSpacing: ls);
  }

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AuraColors.bg,
    canvasColor: AuraColors.bg,
    textTheme: base.copyWith(
      headlineLarge: t(base.headlineLarge, color: AuraColors.text, weight: FontWeight.w800, size: 40, height: 1.05, ls: -1.2),
      headlineMedium: t(base.headlineMedium, color: AuraColors.text, weight: FontWeight.w700, size: 30, height: 1.1, ls: -0.8),
      titleLarge: t(base.titleLarge, color: AuraColors.text, weight: FontWeight.w700, size: 20, height: 1.2, ls: -0.3),
      titleMedium: t(base.titleMedium, color: AuraColors.text, weight: FontWeight.w600, size: 15, height: 1.2),
      bodyLarge: t(base.bodyLarge, color: AuraColors.text, weight: FontWeight.w400, size: 14, height: 1.5),
      bodyMedium: t(base.bodyMedium, color: AuraColors.muted, weight: FontWeight.w400, size: 13, height: 1.5),
      bodySmall: t(base.bodySmall, color: AuraColors.muted2, weight: FontWeight.w500, size: 11, height: 1.4),
      labelLarge: t(base.labelLarge, color: AuraColors.text, weight: FontWeight.w600, size: 13),
    ),
    appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, elevation: 0, surfaceTintColor: Colors.transparent, centerTitle: false),
    dividerColor: AuraColors.line,
    tooltipTheme: TooltipThemeData(
      waitDuration: Duration.zero,
      decoration: BoxDecoration(color: AuraColors.surface3, borderRadius: BorderRadius.circular(8), border: Border.all(color: AuraColors.lineStrong)),
      textStyle: const TextStyle(color: AuraColors.text, fontSize: 11, fontWeight: FontWeight.w500),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(36, 36)),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10)))),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
        shadowColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        foregroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.disabled)) return AuraColors.muted2;
          if (states.contains(WidgetState.hovered) || states.contains(WidgetState.pressed) || states.contains(WidgetState.focused)) return AuraColors.text;
          return AuraColors.muted;
        }),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) => states.contains(WidgetState.hovered) ? AuraColors.text : AuraColors.muted),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        elevation: const WidgetStatePropertyAll(0),
        minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18, vertical: 10)),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12)))),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
      ),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 3,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
      activeTrackColor: AuraColors.teal,
      inactiveTrackColor: const Color(0xFF2A3342),
      thumbColor: AuraColors.text,
      overlayColor: AuraColors.teal.withValues(alpha: 0.13),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(4),
      radius: const Radius.circular(99),
      thumbVisibility: const WidgetStatePropertyAll(false),
      trackVisibility: const WidgetStatePropertyAll(false),
      thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.dragged) || states.contains(WidgetState.hovered)) return const Color(0x59FFFFFF);
        return const Color(0x22FFFFFF);
      }),
    ),
  );
}
