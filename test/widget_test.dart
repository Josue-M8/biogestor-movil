import 'package:flutter_test/flutter_test.dart';

import 'package:biogestor/modelo.dart';

void main() {
  // Mismo ejemplo de las capturas de la app de escritorio: 20 kg de comida a 32 °C.
  final lote = Lote(residuo: residuoPorClave('comida'), masa: 20, agua: 20, temp: 32, dias: 30);

  test('parámetros de entrada', () {
    expect(lote.s0, closeTo(4.0, 1e-9));
    expect(lote.k, closeTo(0.1717, 1e-4));
    expect(lote.vmax, closeTo(2400, 1e-9));
    expect(lote.t90, closeTo(22.65, 0.01));
  });

  test('integral por partes: V(15)', () {
    expect(lote.V(15), closeTo(1747.08, 0.01));
  });

  test('la fórmula cerrada coincide con integrar q(t) numéricamente', () {
    final xs = [for (var i = 0; i <= 3000; i++) i * 15 / 3000];
    final ys = [for (final x in xs) lote.q(x)];
    expect(simpson(xs, ys)!.v, closeTo(lote.V(15), 1e-6));
    expect(trapecio(xs, ys), closeTo(lote.V(15), 0.01));
  });

  test('las fórmulas llevan los datos del usuario', () {
    final p = paso('materia', lote, 15, simularLecturas(lote, 7));
    expect(p.formulas[1], contains('20.0'));
    expect(p.formulas.every((f) => !f.contains('<<')), isTrue);
  });
}
