import 'dart:math' as m;

import 'package:flutter/material.dart';

import 'modelo.dart';
import 'tema.dart';

const _ml = 40.0, _mr = 12.0, _mt = 22.0, _mb = 28.0; // márgenes del área de dibujo

/// Escala "bonita" para los ejes: pasos de 1, 2, 5 o 10 × 10^n.
({double top, double paso}) escala(double max, [int n = 4]) {
  if (max <= 0) max = 1;
  final raw = max / n;
  final p = m.pow(10, (m.log(raw) / m.ln10).floor()).toDouble();
  final r = raw / p;
  final paso = (r < 1.5 ? 1 : r < 3 ? 2 : r < 7 ? 5 : 10) * p;
  return (top: (max / paso - 1e-9).ceil() * paso, paso: paso);
}

/// Convierte la posición del dedo en un día t de la gráfica.
double diaDesdeX(double x, double ancho, double dias) =>
    ((x - _ml) / (ancho - _ml - _mr) * dias).clamp(0, dias).toDouble();

abstract class _Grafica extends CustomPainter {
  final Paleta p;
  _Grafica(this.p);

  late double w, h, xMax, yTop;
  double sx(double v) => _ml + v / xMax * (w - _ml - _mr);
  double sy(double v) => _mt + (1 - v / yTop) * (h - _mt - _mb);

  void ejes(Canvas c, Size size, double xMax, double yMax, String unidad) {
    w = size.width;
    h = size.height;
    this.xMax = xMax;
    final ey = escala(yMax), ex = escala(xMax, w < 330 ? 4 : 6);
    yTop = ey.top;
    final grid = Paint()
      ..color = p.borde
      ..strokeWidth = 1;
    for (var v = 0.0; v <= ey.top + ey.paso / 2; v += ey.paso) {
      c.drawLine(Offset(_ml, sy(v)), Offset(w - _mr, sy(v)), grid);
      texto(c, _num(v), Offset(_ml - 6, sy(v)), alinear: 1, centrarY: true);
    }
    for (var v = 0.0; v <= xMax + 1e-9; v += ex.paso) {
      texto(c, _num(v), Offset(sx(v), h - _mb + 6), alinear: 0.5);
    }
    texto(c, 'días', Offset(w - _mr, h - 12), alinear: 1);
    texto(c, unidad, const Offset(0, 0));
  }

  String _num(double v) => v >= 1000 ? v.toStringAsFixed(0) : (v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1));

  void texto(Canvas c, String s, Offset o,
      {double alinear = 0, bool centrarY = false, Color? color, double tam = 10.5, FontWeight peso = FontWeight.w400}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: color ?? p.tenue, fontSize: tam, fontWeight: peso)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(o.dx - tp.width * alinear, centrarY ? o.dy - tp.height / 2 : o.dy));
  }

  Path curva(double Function(double) fn, double a, double b, [int n = 160]) {
    final path = Path();
    for (var i = 0; i <= n; i++) {
      final t = a + (b - a) * i / n;
      i == 0 ? path.moveTo(sx(t), sy(fn(t))) : path.lineTo(sx(t), sy(fn(t)));
    }
    return path;
  }

  Path area(double Function(double) fn, double a, double b) => curva(fn, a, b, 120)
    ..lineTo(sx(b), sy(0))
    ..lineTo(sx(a), sy(0))
    ..close();

  void discontinua(Canvas c, Offset a, Offset b, Paint paint, [double largo = 5, double hueco = 4]) {
    final d = b - a, total = d.distance, u = d / total;
    for (var s = 0.0; s < total; s += largo + hueco) {
      c.drawLine(a + u * s, a + u * m.min(s + largo, total), paint);
    }
  }

  void perilla(Canvas c, Offset o, Color color) {
    c.drawCircle(o, 7, Paint()..color = p.panel);
    c.drawCircle(o, 5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

/// Caudal q(t) con el área de 0 a t sombreada: esa área es la integral.
class GraficaCaudal extends _Grafica {
  final Lote lote;
  final double t;
  final List<Lectura> lecturas;
  GraficaCaudal(super.p, this.lote, this.t, this.lecturas);

  @override
  void paint(Canvas c, Size size) {
    final D = lote.dias.toDouble();
    var qMax = lote.q(m.min(lote.tPico, D));
    for (final l in lecturas) {
      if (l.d <= D) qMax = m.max(qMax, l.q);
    }
    ejes(c, size, D, qMax * 1.12, 'L/día');
    if (t > 0) c.drawPath(area(lote.q, 0, t), Paint()..color = p.llama.withValues(alpha: 0.28));
    c.drawPath(curva(lote.q, 0, D, 200), Paint()
      ..color = p.llama
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4);
    final pt = Paint()..color = p.tenue.withValues(alpha: 0.75);
    for (final l in lecturas) {
      if (l.d <= D) c.drawCircle(Offset(sx(l.d), sy(l.q)), 2, pt);
    }
    if (t > D * 0.15) {
      final x = t * 0.5;
      texto(c, '∫₀ᵗ q dt = ${lote.V(t).toStringAsFixed(1)} L', Offset(sx(x), sy(lote.q(x) * 0.38)),
          alinear: 0.5, color: p.texto, tam: 12, peso: FontWeight.w700);
    }
    discontinua(c, Offset(sx(t), _mt), Offset(sx(t), sy(0)), Paint()
      ..color = p.texto.withValues(alpha: 0.45)
      ..strokeWidth = 1);
    perilla(c, Offset(sx(t), sy(lote.q(t))), p.llama);
  }
}

/// Biogás acumulado V(t) con su límite V∞ y el día del 90 %.
class GraficaAcumulado extends _Grafica {
  final Lote lote;
  final double t;
  GraficaAcumulado(super.p, this.lote, this.t);

  @override
  void paint(Canvas c, Size size) {
    final D = lote.dias.toDouble();
    ejes(c, size, D, lote.vmax * 1.1, 'litros');
    c.drawPath(area(lote.V, 0, t), Paint()..color = p.acento.withValues(alpha: 0.15));
    final asint = Paint()
      ..color = p.acento
      ..strokeWidth = 1.2;
    discontinua(c, Offset(_ml, sy(lote.vmax)), Offset(w - _mr, sy(lote.vmax)), asint, 6, 5);
    texto(c, 'límite ∫₀^∞ q dt = ${lote.vmax.toStringAsFixed(0)} L', Offset(_ml + 6, sy(lote.vmax) - 15),
        color: p.acento, tam: 10.5);
    if (lote.t90 <= D) {
      discontinua(c, Offset(sx(lote.t90), sy(lote.vmax * 0.9)), Offset(sx(lote.t90), sy(0)), Paint()
        ..color = p.amarillo
        ..strokeWidth = 1.2, 3, 4);
      texto(c, '90 % · día ${lote.t90.toStringAsFixed(1)}', Offset(sx(lote.t90) - 4, sy(lote.vmax * 0.42)),
          alinear: 1, color: p.amarillo, tam: 10);
    }
    c.drawPath(curva(lote.V, 0, D), Paint()
      ..color = p.acento
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4);
    perilla(c, Offset(sx(t), sy(lote.V(t))), p.acento);
  }
}

/// Lecturas del sensor con los trapecios que suman el área.
class GraficaSensor extends _Grafica {
  final Lote lote;
  final List<Lectura> lecturas;
  GraficaSensor(super.p, this.lote, this.lecturas);

  @override
  void paint(Canvas c, Size size) {
    if (lecturas.length < 2) return;
    final D = lecturas.last.d;
    final qMax = m.max(lecturas.map((l) => l.q).reduce(m.max), lote.q(m.min(lote.tPico, D)));
    ejes(c, size, D, qMax * 1.1, 'L/día');
    final borde = Paint()
      ..color = p.acento.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (var i = 1; i < lecturas.length; i++) {
      final a = lecturas[i - 1], b = lecturas[i];
      final tr = Path()
        ..moveTo(sx(a.d), sy(0))
        ..lineTo(sx(a.d), sy(a.q))
        ..lineTo(sx(b.d), sy(b.q))
        ..lineTo(sx(b.d), sy(0))
        ..close();
      c.drawPath(tr, Paint()..color = p.acento.withValues(alpha: i.isOdd ? 0.24 : 0.12));
      c.drawPath(tr, borde);
    }
    final modelo = Paint()
      ..color = p.llama
      ..strokeWidth = 1.8;
    var prev = Offset(sx(0), sy(lote.q(0)));
    for (var i = 1; i <= 120; i++) {
      final t = D * i / 120;
      final o = Offset(sx(t), sy(lote.q(t)));
      if (i.isOdd) c.drawLine(prev, o, modelo);
      prev = o;
    }
    for (final l in lecturas) {
      c.drawCircle(Offset(sx(l.d), sy(l.q)), 2.6, Paint()..color = p.acento);
    }
  }
}

/// Mini gráfica de la temperatura con su promedio.
class GraficaTemperatura extends CustomPainter {
  final Paleta p;
  final Lote lote;
  final double t;
  GraficaTemperatura(this.p, this.lote, this.t);

  @override
  void paint(Canvas c, Size s) {
    final lo = lote.temp - amp - 0.5, hi = lote.temp + amp + 0.5, D = lote.dias.toDouble();
    double sx(double v) => v / D * s.width;
    double sy(double v) => (1 - (v - lo) / (hi - lo)) * s.height;
    final path = Path();
    for (var i = 0; i <= 120; i++) {
      final x = D * i / 120;
      i == 0 ? path.moveTo(sx(x), sy(lote.T(x))) : path.lineTo(sx(x), sy(lote.T(x)));
    }
    final tb = lote.tMedia(t);
    c.drawLine(Offset(0, sy(tb)), Offset(s.width, sy(tb)), Paint()
      ..color = p.tierra.withValues(alpha: 0.5)
      ..strokeWidth = 1);
    c.drawPath(path, Paint()
      ..color = p.tierra
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6);
    c.drawCircle(Offset(sx(t), sy(lote.T(t))), 3.5, Paint()..color = p.tierra);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}
