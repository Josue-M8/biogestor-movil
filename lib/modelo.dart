// Modelo matemático del biodigestor (misma matemática que modelo.py de la app de escritorio).
//
// Dos etapas de primer orden con la misma constante k:
//   1) Hidrólisis:     dS/dt = -k S            ->  S(t) = S0 e^(-kt)
//   2) Metanogénesis:  dA/dt = k S - k A       ->  A(t) = k S0 t e^(-kt)
//   Caudal:            q(t) = Y k A(t) = Y k² S0 t e^(-kt)          [L/día]
//   Acumulado:         V(t) = ∫0^t q dτ = Y S0 [1 - e^(-kt)(1 + kt)] [L]
import 'dart:math' as m;

class Residuo {
  final String clave, nombre, nota;
  final double sv, y, k30;
  const Residuo(this.clave, this.nombre, this.sv, this.y, this.k30, this.nota);
}

const residuos = <Residuo>[
  Residuo('comida', 'Restos de comida', 0.20, 600, 0.15, 'Rinde mucho y se degrada rápido'),
  Residuo('estiercol', 'Estiércol de vaca', 0.14, 300, 0.08, 'Estable, pero produce menos gas'),
  Residuo('verduras', 'Cáscaras de fruta y verdura', 0.12, 550, 0.13, 'Mucha agua, buen rendimiento'),
  Residuo('mezcla', 'Estiércol + comida', 0.17, 450, 0.11, 'Co-digestión equilibrada'),
];

Residuo residuoPorClave(String clave) =>
    residuos.firstWhere((r) => r.clave == clave, orElse: () => residuos.first);

const theta = 1.07; // corrección de k por temperatura
const amp = 2.5, per = 7.0; // la temperatura oscila ±2.5 °C en ciclos de 7 días
const rho = 1.15; // densidad del biogás, g/L
const kwhM3 = 6.0; // energía del biogás (~60 % de metano)
const cocinaM3h = 0.3; // consumo de una hornilla doméstica, m³/h
const x90 = 3.8897; // solución de 1 - e^(-x)(1 + x) = 0.9

class Lote {
  Residuo residuo;
  double masa, agua, temp;
  int dias;
  Lote({required this.residuo, this.masa = 4, this.agua = 4, this.temp = 30, this.dias = 30});

  // --- Parámetros que salen de los datos de entrada ---
  double get s0 => masa * residuo.sv;
  double get k => residuo.k30 * m.pow(theta, temp - 30);
  double get y => residuo.y;
  double get vmax => y * s0;
  double get tPico => 1 / k;
  double get t90 => x90 / k;

  // --- Funciones del tiempo ---
  double S(double t) => s0 * m.exp(-k * t);
  double A(double t) => k * s0 * t * m.exp(-k * t);
  double q(double t) => y * k * k * s0 * t * m.exp(-k * t);
  double V(double t) {
    final kt = k * t;
    return vmax * (1 - m.exp(-kt) * (1 + kt));
  }

  double T(double t) => temp + amp * m.sin(2 * m.pi * t / per);
  double tMedia(double t) =>
      t < 1e-6 ? temp : temp + amp * per / (2 * m.pi * t) * (1 - m.cos(2 * m.pi * t / per));
  double biofertilizante(double t) => masa + agua - rho * V(t) / 1000;
  double energiaKwh(double t) => V(t) / 1000 * kwhM3;
}

// =========================================================================
//  Lecturas del sensor e integración numérica
// =========================================================================
class Lectura {
  final double d, q, temp;
  const Lectura(this.d, this.q, this.temp);
}

/// Una lectura por día con ruido de sensor.
List<Lectura> simularLecturas(Lote lote, int semilla) {
  final rnd = m.Random(semilla);
  double gauss() => m.sqrt(-2 * m.log(rnd.nextDouble() + 1e-12)) * m.cos(2 * m.pi * rnd.nextDouble());
  double r1(double x) => (x * 10).roundToDouble() / 10;
  return [
    for (var d = 0; d <= lote.dias; d++)
      Lectura(d.toDouble(), d == 0 ? 0 : r1(m.max(0, lote.q(d.toDouble()) * (1 + 0.07 * gauss()))),
          r1(lote.T(d.toDouble()) + 0.35 * gauss())),
  ];
}

double trapecio(List<double> xs, List<double> ys) {
  var s = 0.0;
  for (var i = 1; i < xs.length; i++) {
    s += (xs[i] - xs[i - 1]) * (ys[i] + ys[i - 1]) / 2;
  }
  return s;
}

class ResultadoSimpson {
  final double v, h, s4, s2;
  final int n, nn;
  const ResultadoSimpson(this.v, this.h, this.n, this.nn, this.s4, this.s2);
}

/// Simpson 1/3. Si el número de intervalos es impar, el último va con trapecio.
ResultadoSimpson? simpson(List<double> xs, List<double> ys) {
  final n = xs.length - 1;
  if (n < 2) return null;
  final h = xs[1] - xs[0];
  for (var i = 1; i <= n; i++) {
    if (((xs[i] - xs[i - 1]) - h).abs() > 1e-9) return null;
  }
  final nn = n.isEven ? n : n - 1;
  var s4 = 0.0, s2 = 0.0;
  for (var i = 1; i < nn; i++) {
    if (i.isOdd) {
      s4 += ys[i];
    } else {
      s2 += ys[i];
    }
  }
  var v = h / 3 * (ys[0] + 4 * s4 + 2 * s2 + ys[nn]);
  if (nn < n) v += h * (ys[n] + ys[n - 1]) / 2;
  return ResultadoSimpson(v, h, n, nn, s4, s2);
}

// =========================================================================
//  Fórmulas con los datos del usuario (TeX)
// =========================================================================
class Paso {
  final String titulo, tipo, explicacion, resultado;
  final List<String> formulas;
  final List<(String, String)> datos;
  const Paso(this.titulo, this.tipo, this.explicacion, this.formulas, this.datos, this.resultado);
}

const ordenPasos = [
  'materia', 'hidrolisis', 'intermedios', 'caudal', 'acumulado',
  'maximo', 'trapecio', 'simpson', 'temperatura', 'biofertilizante',
];

String f(num x, [int d = 2]) => x.toStringAsFixed(d);

/// Reemplaza `<<nombre>>` por su valor. Así las llaves de TeX no chocan con Dart.
List<String> llenar(List<String> plantillas, Map<String, String> valores) => [
      for (var p in plantillas) valores.entries.fold(p, (acc, e) => acc.replaceAll('<<${e.key}>>', e.value)),
    ];

Paso paso(String clave, Lote L, double t, List<Lectura> lecturas) {
  final r = L.residuo;
  final kt = L.k * t;
  final v = <String, String>{
    'm': f(L.masa, 1), 'ma': f(L.agua, 1), 'sv': f(r.sv), 'S0': f(L.s0, 3), 'k30': f(r.k30),
    'dT': f(L.temp - 30, 1), 'k': f(L.k, 4), 'Tm': f(L.temp, 1), 't': f(t, 1), 'kt': f(kt, 3),
    'Y': f(r.y, 0), 'Vmax': f(L.vmax, 1), 'coef': f(L.y * L.k * L.k * L.s0, 3), 'tpk': f(L.tPico),
    't90': f(L.t90, 1), 'St': f(L.S(t), 4), 'At': f(L.A(t), 4), 'qt': f(L.q(t)), 'Vt': f(L.V(t)),
    'Tb': f(L.tMedia(t)), 'Mb': f(L.biofertilizante(t), 3), 'E': f(L.energiaKwh(t), 3),
    'ekt': f(m.exp(-kt) * (1 + kt), 4),
  };

  switch (clave) {
    case 'materia':
      return Paso(
        'Materia orgánica que se puede convertir en gas',
        'Datos de entrada',
        'Solo los sólidos volátiles (SV) del residuo se vuelven biogás: se multiplica la masa por su '
            'fracción de SV. La temperatura fija qué tan rápido trabajan las bacterias (constante k).',
        llenar([
          r'S_0 = m \cdot f_{SV}',
          r'S_0 = <<m>>\ \text{kg} \times <<sv>> = <<S0>>\ \text{kg SV}',
          r'k = k_{30}\,\theta^{\,T-30} = <<k30>> \cdot 1.07^{\,<<dT>>} = <<k>>\ \text{día}^{-1}',
        ], v),
        [('Residuo', r.nombre), ('Masa del residuo, m', '${v['m']} kg'), ('Fracción de SV, f_SV', v['sv']!),
         ('Temperatura, T', '${v['Tm']} °C'), ('k a 30 °C', '${v['k30']} por día'), ('θ', '1.07')],
        'S₀ = ${v['S0']} kg  ·  k = ${v['k']} por día',
      );
    case 'hidrolisis':
      return Paso(
        'Etapa 1: las bacterias descomponen el residuo',
        'EDO · variables separables',
        'La velocidad con que se degrada el residuo es proporcional a lo que queda. Se separan las '
            'variables y se integra a ambos lados.',
        llenar([
          r'\dfrac{dS}{dt} = -k\,S',
          r'\int_{S_0}^{S} \dfrac{dS}{S} = -\int_0^t k\,dt',
          r'\ln\dfrac{S}{S_0} = -kt \;\Rightarrow\; S(t) = S_0\,e^{-kt}',
          r'S(<<t>>) = <<S0>>\,e^{-<<k>> \cdot <<t>>} = <<St>>\ \text{kg}',
        ], v),
        [('S₀', '${v['S0']} kg'), ('k', '${v['k']} por día'), ('Día, t', v['t']!)],
        'Queda el ${f(L.S(t) / L.s0 * 100, 1)} % del residuo (${v['St']} kg)',
      );
    case 'intermedios':
      return Paso(
        'Etapa 2: los productos intermedios se vuelven biogás',
        'EDO lineal · factor integrante',
        'Lo que se degrada pasa a ácidos intermedios A(t), que a su vez se convierten en gas. '
            'Es una EDO lineal de primer orden.',
        llenar([
          r'\dfrac{dA}{dt} + k\,A = k\,S_0\,e^{-kt}',
          r'\mu(t) = e^{\int k\,dt} = e^{kt}',
          r'\dfrac{d}{dt}\left(A\,e^{kt}\right) = k\,S_0 \;\Rightarrow\; A\,e^{kt} = k\,S_0\,t + C',
          r'A(0) = 0 \Rightarrow C = 0 \;\Rightarrow\; A(t) = k\,S_0\,t\,e^{-kt}',
          r'A(<<t>>) = <<k>> \cdot <<S0>> \cdot <<t>> \cdot e^{-<<kt>>} = <<At>>\ \text{kg}',
        ], v),
        [('S₀', '${v['S0']} kg'), ('k', '${v['k']} por día'), ('Día, t', v['t']!)],
        'A(${v['t']}) = ${v['At']} kg en proceso',
      );
    case 'caudal':
      return Paso(
        'Caudal de biogás q(t)',
        'Función a integrar · derivada',
        'Cada kilo de intermedios que reacciona da Y = ${v['Y']} L de biogás. El caudal sube, llega a un '
            "máximo cuando q'(t) = 0 y luego baja.",
        llenar([
          r'q(t) = Y\,k\,A(t) = Y\,k^2\,S_0\;t\,e^{-kt}',
          r'q(t) = <<coef>>\;t\,e^{-<<k>>t}\ \ \text{L/día}',
          r"q'(t) = Y k^2 S_0\,e^{-kt}(1 - kt) = 0",
          r't_{max} = \dfrac{1}{k} = <<tpk>>\ \text{días}',
          r'q(<<t>>) = <<coef>> \cdot <<t>> \cdot e^{-<<kt>>} = <<qt>>\ \text{L/día}',
        ], v),
        [('Rendimiento, Y', '${v['Y']} L/kg SV'), ('k', '${v['k']} por día'), ('S₀', '${v['S0']} kg'),
         ('Día, t', v['t']!)],
        'q(${v['t']}) = ${v['qt']} L/día · máximo el día ${v['tpk']}',
      );
    case 'acumulado':
      return Paso(
        'Biogás acumulado: el área bajo q(t)',
        'Integral definida · por partes',
        'El volumen producido hasta el día t es la integral del caudal. Se resuelve por partes con '
            'u = τ y dv = e^(−kτ) dτ.',
        llenar([
          r'V(t) = \int_0^t q(\tau)\,d\tau = Y k^2 S_0 \int_0^t \tau\,e^{-k\tau}\,d\tau',
          r'u = \tau,\ dv = e^{-k\tau}d\tau \;\Rightarrow\; du = d\tau,\ v = -\tfrac{1}{k}e^{-k\tau}',
          r'\int_0^t \tau\,e^{-k\tau}d\tau = \left[-\dfrac{\tau\,e^{-k\tau}}{k}\right]_0^t + \dfrac{1}{k}\int_0^t e^{-k\tau}d\tau',
          r'\int_0^t \tau\,e^{-k\tau}d\tau = \dfrac{1 - e^{-kt}(1 + kt)}{k^2}',
          r'V(t) = Y\,S_0\left[1 - e^{-kt}(1 + kt)\right]',
          r'V(<<t>>) = <<Vmax>>\left[1 - e^{-<<kt>>}(1 + <<kt>>)\right]',
          r'V(<<t>>) = <<Vmax>>\,(1 - <<ekt>>) = <<Vt>>\ \text{L}',
        ], v),
        [('Y · S₀', '${v['Y']} × ${v['S0']} = ${v['Vmax']} L'), ('k', '${v['k']} por día'), ('Día, t', v['t']!),
         ('k · t', v['kt']!)],
        'V(${v['t']}) = ${v['Vt']} L (${f(L.V(t) / L.vmax * 100, 0)} % del máximo)',
      );
    case 'maximo':
      return Paso(
        'Lo máximo que puede dar la carga y cuándo recargar',
        'Integral impropia',
        'Si el biodigestor funcionara para siempre, el área total bajo la curva es finita. Con ese límite '
            'se calcula el día en que se llega al 90 % y conviene recargar.',
        llenar([
          r'V_\infty = \int_0^\infty q(t)\,dt = \lim_{b\to\infty} Y S_0\left[1 - e^{-kb}(1 + kb)\right]',
          r'V_\infty = Y\,S_0 = <<Y>> \times <<S0>> = <<Vmax>>\ \text{L}',
          r'V(t) = 0.9\,V_\infty \;\Rightarrow\; e^{-kt}(1 + kt) = 0.1 \;\Rightarrow\; kt \approx 3.890',
          r't_{90} = \dfrac{3.890}{<<k>>} = <<t90>>\ \text{días}',
        ], v),
        [('Y', '${v['Y']} L/kg SV'), ('S₀', '${v['S0']} kg'), ('k', '${v['k']} por día'),
         ('Duración del lote', '${L.dias} días')],
        'Máximo ${v['Vmax']} L · el 90 % llega el día ${v['t90']}',
      );
  }

  final xs = [for (final p in lecturas) p.d];
  final qs = [for (final p in lecturas) p.q];
  final exacto = xs.length > 1 ? L.V(xs.last) - L.V(xs.first) : 0.0;
  double error(double x) => exacto == 0 ? 0 : (x - exacto) / exacto * 100;

  switch (clave) {
    case 'trapecio':
      final tr = xs.length > 1 ? trapecio(xs, qs) : 0.0;
      final h = xs.length > 1 ? xs[1] - xs[0] : 1.0;
      final suma = qs.length > 2 ? qs.sublist(1, qs.length - 1).reduce((a, b) => a + b) : 0.0;
      return Paso(
        'Biogás acumulado con las lecturas del sensor',
        'Integración numérica · trapecio',
        'El sensor da el caudal cada ${f(h, 0)} día(s), no una fórmula. La integral se aproxima sumando '
            'el área de ${xs.length - 1} trapecios.',
        llenar([
          r'V \approx \dfrac{h}{2}\left[q_0 + 2\sum_{i=1}^{n-1} q_i + q_n\right]',
          r'V \approx \dfrac{<<h>>}{2}\left[<<q0>> + 2\,(<<suma>>) + <<qn>>\right]',
          r'V \approx <<tr>>\ \text{L}',
          r'\text{Error} = \dfrac{<<tr>> - <<ex>>}{<<ex>>} \times 100 = <<err>>\ \%',
        ], {...v, 'h': f(h, 0), 'q0': f(qs.first, 1), 'qn': f(qs.last, 1), 'suma': f(suma, 1), 'tr': f(tr),
            'ex': f(exacto), 'err': f(error(tr))}),
        [('Lecturas', '${xs.length}'), ('Paso h', '${f(h, 0)} día'), ('Suma intermedias', f(suma, 1)),
         ('Integral exacta', '${f(exacto)} L')],
        'Trapecio: ${f(tr)} L · error ${f(error(tr))} %',
      );
    case 'simpson':
      final si = simpson(xs, qs);
      if (si == null) {
        return const Paso('Biogás acumulado con la regla de Simpson', 'Integración numérica · Simpson',
            'Simpson necesita al menos 3 lecturas igualmente espaciadas en el tiempo.',
            [r'V \approx \dfrac{h}{3}\left[q_0 + 4\sum_{\text{impar}} q_i + 2\sum_{\text{par}} q_i + q_n\right]'],
            [], 'No se puede aplicar con estas lecturas');
      }
      final extra = si.nn < si.n ? r' + \text{trapecio final}' : '';
      return Paso(
        'Biogás acumulado con la regla de Simpson',
        'Integración numérica · Simpson',
        'Simpson une las lecturas de tres en tres con parábolas, por eso suele acercarse más al valor real '
            'que los trapecios.${si.nn < si.n ? ' Como el número de intervalos es impar, el último se suma con un trapecio.' : ''}',
        llenar([
          r'V \approx \dfrac{h}{3}\left[q_0 + 4\sum_{\text{impar}} q_i + 2\sum_{\text{par}} q_i + q_n\right]',
          r'V \approx \dfrac{<<h>>}{3}\left[<<q0>> + 4\,(<<s4>>) + 2\,(<<s2>>) + <<qn>>\right]<<extra>>',
          r'V \approx <<si>>\ \text{L}',
          r'\text{Error} = \dfrac{<<si>> - <<ex>>}{<<ex>>} \times 100 = <<err>>\ \%',
        ], {...v, 'h': f(si.h, 0), 'q0': f(qs.first, 1), 'qn': f(qs[si.nn], 1), 's4': f(si.s4, 1),
            's2': f(si.s2, 1), 'extra': extra, 'si': f(si.v), 'ex': f(exacto), 'err': f(error(si.v))}),
        [('Subintervalos', '${si.nn}'), ('Paso h', '${f(si.h, 0)} día'), ('Suma impares', f(si.s4, 1)),
         ('Suma pares', f(si.s2, 1)), ('Integral exacta', '${f(exacto)} L')],
        'Simpson: ${f(si.v)} L · error ${f(error(si.v))} %',
      );
    case 'temperatura':
      return Paso(
        'Temperatura promedio del lote',
        'Valor medio de una función',
        'La temperatura cambia con el clima. Su promedio real no es la media de dos lecturas, sino el valor '
            'medio de T(t): la integral dividida entre el tiempo.',
        llenar([
          r'T(\tau) = <<Tm>> + 2.5\,\sin\left(\dfrac{2\pi\,\tau}{7}\right)',
          r'\bar{T} = \dfrac{1}{t}\int_0^t T(\tau)\,d\tau',
          r'\bar{T} = T_m + \dfrac{2.5 \cdot 7}{2\pi\,t}\left[1 - \cos\left(\dfrac{2\pi\,t}{7}\right)\right]',
          if (t > 0)
            r'\bar{T} = <<Tm>> + \dfrac{17.5}{2\pi \cdot <<t>>}\left[1 - \cos\left(\dfrac{2\pi \cdot <<t>>}{7}\right)\right]',
          if (t > 0) r'\bar{T} = <<Tb>>\ ^\circ\text{C}',
        ], v),
        [('Temperatura puesta, Tm', '${v['Tm']} °C'), ('Oscilación', '±2.5 °C cada 7 días'), ('Día, t', v['t']!)],
        'T̄ = ${v['Tb']} °C',
      );
    case 'biofertilizante':
      return Paso(
        'Biofertilizante que queda y energía obtenida',
        'Balance de masa con la integral V(t)',
        'Lo que no sale como gas queda en el bidón como biol (líquido) y biosol (sólido). La masa del gas '
            'se obtiene de la integral V(t).',
        llenar([
          r'M_{bio}(t) = (m + m_{agua}) - \rho\,V(t)',
          r'M_{bio}(<<t>>) = (<<m>> + <<ma>>) - 0.00115 \times <<Vt>>',
          r'M_{bio}(<<t>>) = <<Mb>>\ \text{kg}',
          r'E = 6\ \tfrac{\text{kWh}}{\text{m}^3} \times \dfrac{<<Vt>>}{1000} = <<E>>\ \text{kWh}',
        ], v),
        [('Masa del residuo', '${v['m']} kg'), ('Agua añadida', '${v['ma']} L'),
         ('Densidad del biogás, ρ', '0.00115 kg/L'), ('Biogás V(t)', '${v['Vt']} L')],
        '${v['Mb']} kg de biofertilizante · ${v['E']} kWh',
      );
  }
  throw ArgumentError(clave);
}
