import 'package:flutter/material.dart';

/// Colores de la app (los mismos de la versión de escritorio), en modo oscuro y claro.
@immutable
class Paleta extends ThemeExtension<Paleta> {
  final Color bg, panel, card, borde, texto, tenue, acento, llama, tierra, amarillo, rojo, numero;
  const Paleta({
    required this.bg, required this.panel, required this.card, required this.borde, required this.texto,
    required this.tenue, required this.acento, required this.llama, required this.tierra,
    required this.amarillo, required this.rojo, required this.numero,
  });

  static const oscura = Paleta(
    bg: Color(0xFF0E1512), panel: Color(0xFF151F1A), card: Color(0xFF1C2922), borde: Color(0xFF2B3B32),
    texto: Color(0xFFE3EBE6), tenue: Color(0xFF93A59A), acento: Color(0xFF34D399), llama: Color(0xFF60A5FA),
    tierra: Color(0xFFD6A35C), amarillo: Color(0xFFF59E0B), rojo: Color(0xFFF87171), numero: Color(0xFF134E3A),
  );
  static const clara = Paleta(
    bg: Color(0xFFE9EFEA), panel: Color(0xFFFFFFFF), card: Color(0xFFF1F5F2), borde: Color(0xFFCFDAD2),
    texto: Color(0xFF14201A), tenue: Color(0xFF56665C), acento: Color(0xFF047857), llama: Color(0xFF2563EB),
    tierra: Color(0xFF92602A), amarillo: Color(0xFFB45309), rojo: Color(0xFFDC2626), numero: Color(0xFFD1FAE5),
  );

  static Paleta de(BuildContext context) => Theme.of(context).extension<Paleta>()!;

  @override
  Paleta copyWith() => this;

  @override
  Paleta lerp(ThemeExtension<Paleta>? other, double t) => t < 0.5 ? this : (other as Paleta);
}

ThemeData temaDe(Paleta p, Brightness brillo) {
  final base = ColorScheme.fromSeed(seedColor: const Color(0xFF047857), brightness: brillo);
  return ThemeData(
    useMaterial3: true,
    brightness: brillo,
    scaffoldBackgroundColor: p.bg,
    colorScheme: base.copyWith(primary: p.acento, surface: p.panel, onSurface: p.texto, secondary: p.llama),
    extensions: [p],
    appBarTheme: AppBarTheme(backgroundColor: p.bg, foregroundColor: p.texto, elevation: 0,
        scrolledUnderElevation: 0),
    cardTheme: CardThemeData(
      color: p.panel,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.borde)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.panel,
      indicatorColor: p.acento.withValues(alpha: 0.18),
      labelTextStyle: WidgetStatePropertyAll(TextStyle(color: p.texto, fontSize: 12, fontWeight: FontWeight.w600)),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? p.acento : p.tenue)),
    ),
    sliderTheme: SliderThemeData(activeTrackColor: p.acento, thumbColor: p.acento, inactiveTrackColor: p.borde),
    dividerColor: p.borde,
  );
}
