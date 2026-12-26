// BioGestor móvil: monitoreo de biogás y biofertilizante con cálculo integral.
// Cada tarjeta abre "Ver fórmula": el cálculo con los datos que puso el usuario.
import 'dart:async';
import 'dart:math' as m;

import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'graficas.dart';
import 'modelo.dart';
import 'tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(BioGestorApp(prefs: prefs));
}

class BioGestorApp extends StatefulWidget {
  final SharedPreferences prefs;
  const BioGestorApp({super.key, required this.prefs});

  @override
  State<BioGestorApp> createState() => _BioGestorAppState();
}

class _BioGestorAppState extends State<BioGestorApp> {
  late final SharedPreferences prefs = widget.prefs;
  late final Lote lote = Lote(
    residuo: residuoPorClave(prefs.getString('residuo') ?? 'comida'),
    masa: prefs.getDouble('masa') ?? 4,
    agua: prefs.getDouble('agua') ?? 4,
    temp: prefs.getDouble('temp') ?? 30,
    dias: prefs.getInt('dias') ?? 30,
  );
  late double t = m.min(prefs.getDouble('t') ?? 18, lote.dias.toDouble());
  late bool oscuro = prefs.getBool('oscuro') ?? true;
  int semilla = 7;
  late List<Lectura> lecturas = simularLecturas(lote, semilla);
  int pestana = 0;
  Timer? reproductor;

  void guardar() {
    prefs
      ..setString('residuo', lote.residuo.clave)
      ..setDouble('masa', lote.masa)
      ..setDouble('agua', lote.agua)
      ..setDouble('temp', lote.temp)
      ..setInt('dias', lote.dias)
      ..setDouble('t', t)
      ..setBool('oscuro', oscuro);
  }

  void cambioCarga(void Function() cambio) {
    setState(() {
      cambio();
      t = m.min(t, lote.dias.toDouble());
      lecturas = simularLecturas(lote, semilla);
    });
    guardar();
  }

  void ponerDia(double nuevo) {
    setState(() => t = (nuevo * 10).roundToDouble() / 10);
  }

  void alternarPlay() {
    if (reproductor != null) {
      pararPlay();
      return;
    }
    if (t >= lote.dias - 0.05) t = 0;
    var antes = DateTime.now();
    reproductor = Timer.periodic(const Duration(milliseconds: 40), (_) {
      final ahora = DateTime.now();
      final nt = t + ahora.difference(antes).inMilliseconds / 1000 * lote.dias / 8; // todo el lote en ~8 s
      antes = ahora;
      if (nt >= lote.dias) {
        ponerDia(lote.dias.toDouble());
        pararPlay();
      } else {
        ponerDia(nt);
      }
    });
    setState(() {});
  }

  void pararPlay() {
    reproductor?.cancel();
    reproductor = null;
    guardar();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    reproductor?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = oscuro ? Paleta.oscura : Paleta.clara;
    return MaterialApp(
      title: 'BioGestor',
      debugShowCheckedModeBanner: false,
      theme: temaDe(p, oscuro ? Brightness.dark : Brightness.light),
      home: Builder(builder: (context) => _inicio(context)),
    );
  }

  // =========================================================================
  //  Estructura
  // =========================================================================
  Widget _inicio(BuildContext context) {
    final p = Paleta.de(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/logo.png', width: 34, height: 34)),
          const SizedBox(width: 10),
          Text.rich(TextSpan(children: [
            TextSpan(text: 'Bio', style: TextStyle(color: oscuro ? const Color(0xFF22A06B) : const Color(0xFF15803D))),
            TextSpan(text: 'Gestor', style: TextStyle(color: oscuro ? const Color(0xFF3B82F6) : const Color(0xFF2563EB))),
          ]), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ]),
        actions: [
          IconButton(
            tooltip: oscuro ? 'Modo claro' : 'Modo oscuro',
            icon: Icon(oscuro ? Icons.light_mode_outlined : Icons.dark_mode_outlined, color: p.texto),
            onPressed: () {
              setState(() => oscuro = !oscuro);
              guardar();
            },
          ),
        ],
      ),
      body: SafeArea(
        child: [_panel, _sensor, _calculo][pestana](context),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: pestana,
        onDestinationSelected: (i) => setState(() => pestana = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.local_fire_department_outlined), label: 'Panel'),
          NavigationDestination(icon: Icon(Icons.sensors), label: 'Sensor'),
          NavigationDestination(icon: Icon(Icons.functions), label: 'Cómo se calcula'),
        ],
      ),
    );
  }

  // =========================================================================
  //  Pestaña PANEL
  // =========================================================================
  Widget _panel(BuildContext context) {
    final p = Paleta.de(context);
    final v = lote.V(t), pct = v / lote.vmax;
    final listo = t >= lote.t90;
    final horasCocina = v / 1000 / cocinaM3h;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _tarjetaCarga(context),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
                color: (listo ? p.amarillo : p.acento).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(99)),
            child: Text('●  ${listo ? 'Listo para vaciar' : 'Digestión activa'} · día ${t.toStringAsFixed(0)} de ${lote.dias}',
                style: TextStyle(color: listo ? p.amarillo : p.acento, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ),
        const SizedBox(height: 12),
        // --- Biogás acumulado: la integral ---
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.llama, width: 1.2)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _etiqueta(p, 'BIOGÁS ACUMULADO'),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(v.toStringAsFixed(1),
                    style: TextStyle(fontSize: 44, height: 1, fontWeight: FontWeight.w800, color: p.llama)),
                Padding(padding: const EdgeInsets.only(left: 6, bottom: 4),
                    child: Text('L', style: TextStyle(fontSize: 18, color: p.tenue))),
                const Spacer(),
                Math.tex(r'\int_0^{' '${t.toStringAsFixed(1)}' r'} q(t)\,dt',
                    textStyle: TextStyle(fontSize: 20, color: p.texto)),
              ]),
              const SizedBox(height: 8),
              Text('${(pct * 100).toStringAsFixed(0)} % de los ${lote.vmax.toStringAsFixed(0)} L que puede dar esta carga',
                  style: TextStyle(color: p.tenue, fontSize: 13)),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(value: pct.clamp(0, 1), minHeight: 7, color: p.llama, backgroundColor: p.card),
              ),
              const SizedBox(height: 12),
              Row(children: [
                _mini(p, '${lote.energiaKwh(t).toStringAsFixed(2)} kWh', 'de energía'),
                const SizedBox(width: 24),
                _mini(p, horasCocina < 1 ? '${(horasCocina * 60).toStringAsFixed(0)} min' : '${horasCocina.toStringAsFixed(1)} h',
                    'de cocina a gas'),
                const Spacer(),
                _botonFormula(context, 'acumulado'),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        // --- Gráfica del caudal con el área ---
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text('Producción diaria q(t)', style: TextStyle(fontWeight: FontWeight.w700, color: p.texto)),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 4, top: 2, bottom: 8),
                child: Text('El área sombreada es el biogás acumulado. Toca o arrastra para cambiar el día.',
                    style: TextStyle(color: p.tenue, fontSize: 12)),
              ),
              LayoutBuilder(builder: (context, c) {
                void tocar(Offset o) {
                  pararPlay();
                  ponerDia(diaDesdeX(o.dx, c.maxWidth, lote.dias.toDouble()));
                }
                return GestureDetector(
                  onTapDown: (d) => tocar(d.localPosition),
                  onHorizontalDragUpdate: (d) => tocar(d.localPosition),
                  onHorizontalDragEnd: (_) => guardar(),
                  child: CustomPaint(size: Size(c.maxWidth, 230), painter: GraficaCaudal(p, lote, t, lecturas)),
                );
              }),
              Row(children: [
                IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: p.llama, foregroundColor: Colors.white),
                  icon: Icon(reproductor != null ? Icons.pause : Icons.play_arrow),
                  tooltip: reproductor != null ? 'Pausar' : 'Reproducir el lote',
                  onPressed: alternarPlay,
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(activeTrackColor: p.llama, thumbColor: p.llama),
                    child: Slider(
                      value: t, min: 0, max: lote.dias.toDouble(),
                      onChanged: (x) {
                        pararPlay();
                        ponerDia(x);
                      },
                      onChangeEnd: (_) => guardar(),
                    ),
                  ),
                ),
                Text('Día ${t.toStringAsFixed(1)}',
                    style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: p.llama)),
                const SizedBox(width: 4),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        // --- Indicadores ---
        Row(children: [
          Expanded(child: _kpi(context, 'PRODUCCIÓN DEL DÍA', lote.q(t).toStringAsFixed(1), 'L/día',
              t < lote.tPico ? 'subiendo · máximo el día ${lote.tPico.toStringAsFixed(1)}' : 'bajando · máximo el día ${lote.tPico.toStringAsFixed(1)}',
              p.texto, 'caudal')),
          const SizedBox(width: 12),
          Expanded(child: _kpi(context, 'RESIDUO POR DEGRADAR', (lote.S(t) / lote.s0 * 100).toStringAsFixed(0), '%',
              '${lote.S(t).toStringAsFixed(3)} de ${lote.s0.toStringAsFixed(2)} kg', p.tierra, 'hidrolisis')),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _kpi(context, 'BIOFERTILIZANTE', lote.biofertilizante(t).toStringAsFixed(2), 'kg',
              'biol y biosol · ${(rho * v).toStringAsFixed(0)} g salieron como gas', p.tierra, 'biofertilizante')),
          const SizedBox(width: 12),
          Expanded(child: _kpiTemperatura(context)),
        ]),
        const SizedBox(height: 12),
        // --- Acumulado ---
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text('Biogás acumulado V(t)', style: TextStyle(fontWeight: FontWeight.w700, color: p.texto)),
              ),
              LayoutBuilder(builder: (context, c) =>
                  CustomPaint(size: Size(c.maxWidth, 200), painter: GraficaAcumulado(p, lote, t))),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        _recomendacion(context),
      ],
    );
  }

  Widget _etiqueta(Paleta p, String s) => Text(s,
      style: TextStyle(fontSize: 11, letterSpacing: 0.8, fontWeight: FontWeight.w700, color: p.tenue));

  Widget _mini(Paleta p, String valor, String texto) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(valor, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: p.texto)),
        Text(texto, style: TextStyle(fontSize: 11, color: p.tenue)),
      ]);

  Widget _botonFormula(BuildContext context, String clave, [String texto = 'Ver fórmula']) {
    final p = Paleta.de(context);
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.acento,
        side: BorderSide(color: p.acento.withValues(alpha: 0.6)),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        visualDensity: VisualDensity.compact,
      ),
      icon: const Icon(Icons.functions, size: 18),
      label: Text(texto),
      onPressed: () => verFormula(context, clave),
    );
  }

  Widget _kpi(BuildContext context, String titulo, String valor, String unidad, String sub, Color color, String clave) {
    final p = Paleta.de(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => verFormula(context, clave),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _etiqueta(p, titulo),
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Flexible(child: Text(valor, style: TextStyle(fontSize: 26, height: 1, fontWeight: FontWeight.w800, color: color))),
              Padding(padding: const EdgeInsets.only(left: 4, bottom: 2),
                  child: Text(unidad, style: TextStyle(fontSize: 12, color: p.tenue))),
            ]),
            const SizedBox(height: 6),
            Text(sub, style: TextStyle(fontSize: 11.5, color: p.tenue), maxLines: 2),
            const SizedBox(height: 8),
            Row(children: [
              Icon(Icons.functions, size: 15, color: p.acento),
              const SizedBox(width: 4),
              Text('Ver fórmula', style: TextStyle(color: p.acento, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _kpiTemperatura(BuildContext context) {
    final p = Paleta.de(context);
    final tm = lote.tMedia(t);
    final (color, texto) = tm >= 30 && tm <= 38
        ? (p.acento, 'rango ideal')
        : tm >= 25
            ? (p.amarillo, 'aceptable')
            : (p.rojo, 'baja: las bacterias van lento');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => verFormula(context, 'temperatura'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _etiqueta(p, 'TEMPERATURA MEDIA'),
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(tm.toStringAsFixed(1), style: TextStyle(fontSize: 26, height: 1, fontWeight: FontWeight.w800, color: color)),
              Padding(padding: const EdgeInsets.only(left: 4, bottom: 2),
                  child: Text('°C', style: TextStyle(fontSize: 12, color: p.tenue))),
            ]),
            const SizedBox(height: 6),
            CustomPaint(size: const Size(double.infinity, 26), painter: GraficaTemperatura(p, lote, t)),
            const SizedBox(height: 4),
            Text(texto, style: TextStyle(fontSize: 11.5, color: color), maxLines: 2),
            const SizedBox(height: 6),
            Row(children: [
              Icon(Icons.functions, size: 15, color: p.acento),
              const SizedBox(width: 4),
              Text('Ver fórmula', style: TextStyle(color: p.acento, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _recomendacion(BuildContext context) {
    final p = Paleta.de(context);
    final alcanza = lote.t90 <= lote.dias;
    final dia = lote.t90.ceil();
    return Card(
      color: p.card,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _etiqueta(p, 'RECOMENDACIÓN'),
          const SizedBox(height: 6),
          Text(alcanza ? 'Vaciar el día $dia' : 'Alargar a $dia días',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: p.amarillo)),
          const SizedBox(height: 6),
          Text(
            alcanza
                ? 'Ese día el lote llega al 90 % del biogás posible (${(0.9 * lote.vmax).toStringAsFixed(0)} L). Después la '
                    'producción baja a ${lote.q(lote.t90).toStringAsFixed(1)} L/día y conviene sacar el biol y recargar.'
                : 'Con ${lote.dias} días solo se obtiene el ${(lote.V(lote.dias.toDouble()) / lote.vmax * 100).toStringAsFixed(0)} % '
                    'del biogás posible. Para llegar al 90 % hacen falta $dia días o una temperatura más alta.',
            style: TextStyle(color: p.texto, height: 1.4),
          ),
          const SizedBox(height: 10),
          _botonFormula(context, 'maximo', 'Ver cálculo'),
        ]),
      ),
    );
  }

  // --- Carga del lote ---
  Widget _tarjetaCarga(BuildContext context) {
    final p = Paleta.de(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => editarCarga(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(color: p.numero, borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.compost, color: p.acento),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${lote.masa.toStringAsFixed(1)} kg de ${lote.residuo.nombre.toLowerCase()}',
                    style: TextStyle(fontWeight: FontWeight.w700, color: p.texto)),
                const SizedBox(height: 2),
                Text('${lote.agua.toStringAsFixed(1)} L de agua · ${lote.temp.toStringAsFixed(1)} °C · ${lote.dias} días',
                    style: TextStyle(color: p.tenue, fontSize: 12.5)),
              ]),
            ),
            Icon(Icons.tune, color: p.acento),
          ]),
        ),
      ),
    );
  }

  void editarCarga(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(builder: (context, actualizar) {
        final p = Paleta.de(context);
        void cambio(void Function() fn) {
          cambioCarga(fn);
          actualizar(() {});
        }

        Widget deslizador(String titulo, double valor, double min, double max, double paso, String texto,
            void Function(double) poner) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Text(titulo, style: TextStyle(fontWeight: FontWeight.w700, color: p.texto)),
                const Spacer(),
                Text(texto, style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: p.acento)),
              ]),
            ),
            Slider(
              value: valor, min: min, max: max, divisions: ((max - min) / paso).round(),
              onChanged: (x) => cambio(() => poner(x)),
            ),
          ]);
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Carga del biodigestor', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.texto)),
              const SizedBox(height: 12),
              Text('Residuo orgánico', style: TextStyle(fontWeight: FontWeight.w700, color: p.texto)),
              const SizedBox(height: 6),
              for (final r in residuos)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => cambio(() => lote.residuo = r),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: lote.residuo == r ? p.acento.withValues(alpha: 0.12) : p.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: lote.residuo == r ? p.acento : p.borde),
                      ),
                      child: Row(children: [
                        Icon(lote.residuo == r ? Icons.radio_button_checked : Icons.radio_button_off,
                            color: lote.residuo == r ? p.acento : p.tenue, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(r.nombre, style: TextStyle(fontWeight: FontWeight.w600, color: p.texto)),
                            Text('${r.nota} · ${r.y.toStringAsFixed(0)} L/kg SV',
                                style: TextStyle(fontSize: 12, color: p.tenue)),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
              deslizador('Masa del residuo', lote.masa, 1, 100, 0.5, '${lote.masa.toStringAsFixed(1)} kg',
                  (x) => lote.masa = x),
              deslizador('Agua añadida', lote.agua, 0, 200, 0.5, '${lote.agua.toStringAsFixed(1)} L', (x) => lote.agua = x),
              Text(_proporcion(), style: TextStyle(fontSize: 12, color: p.tenue)),
              deslizador('Temperatura del bidón', lote.temp, 18, 40, 0.5, '${lote.temp.toStringAsFixed(1)} °C',
                  (x) => lote.temp = x),
              deslizador('Duración del lote', lote.dias.toDouble(), 10, 60, 1, '${lote.dias} días',
                  (x) => lote.dias = x.round()),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  'S₀ = ${lote.masa.toStringAsFixed(1)} × ${lote.residuo.sv.toStringAsFixed(2)} = ${lote.s0.toStringAsFixed(3)} kg SV\n'
                  'k  = ${lote.k.toStringAsFixed(4)} por día\n'
                  'Máximo posible = ${lote.vmax.toStringAsFixed(1)} L',
                  style: TextStyle(fontFamily: 'monospace', color: p.texto, height: 1.5),
                ),
              ),
              const SizedBox(height: 10),
              _botonFormula(context, 'materia', 'Ver cómo se obtuvo'),
            ]),
          ),
        );
      }),
    );
  }

  String _proporcion() {
    final r = lote.agua / lote.masa;
    return 'Residuo : agua = 1 : ${r.toStringAsFixed(1)} · ${r < 0.8 ? 'mezcla muy espesa' : r > 3 ? 'muy diluida' : 'adecuada'}';
  }

  // =========================================================================
  //  Pestaña SENSOR
  // =========================================================================
  Widget _sensor(BuildContext context) {
    final p = Paleta.de(context);
    final xs = [for (final l in lecturas) l.d], qs = [for (final l in lecturas) l.q];
    final ts = [for (final l in lecturas) l.temp];
    final exacto = lote.V(xs.last) - lote.V(xs.first);
    final tr = trapecio(xs, qs);
    final si = simpson(xs, qs);
    String err(double x) => '${(x - exacto) / exacto * 100 >= 0 ? '+' : ''}${((x - exacto) / exacto * 100).toStringAsFixed(2)} % frente al modelo';
    final tmed = trapecio(xs, ts) / (xs.last - xs.first);

    Widget metodo(String titulo, String valor, String sub, Color color, String clave) => Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => verFormula(context, clave),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _etiqueta(p, titulo),
                    const SizedBox(height: 4),
                    Text(valor, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color)),
                    Text(sub, style: TextStyle(fontSize: 12, color: p.tenue)),
                  ]),
                ),
                Icon(Icons.functions, color: p.acento),
              ]),
            ),
          ),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Text('El sensor no mide el biogás total, solo el caudal de cada día. La app suma el área bajo las '
            'lecturas para obtener el volumen acumulado: la integral aproximada.',
            style: TextStyle(color: p.tenue, height: 1.4)),
        const SizedBox(height: 12),
        metodo('MODELO · INTEGRAL EXACTA', '${exacto.toStringAsFixed(1)} L',
            '∫ de ${xs.first.toStringAsFixed(0)} a ${xs.last.toStringAsFixed(0)} de q(t) dt', p.llama, 'acumulado'),
        const SizedBox(height: 10),
        metodo('LECTURAS · REGLA DEL TRAPECIO', '${tr.toStringAsFixed(1)} L', '${xs.length - 1} trapecios · ${err(tr)}',
            p.acento, 'trapecio'),
        const SizedBox(height: 10),
        metodo('LECTURAS · REGLA DE SIMPSON', si == null ? '—' : '${si.v.toStringAsFixed(1)} L',
            si == null ? 'necesita lecturas igualmente espaciadas' : '${si.nn} subintervalos · ${err(si.v)}',
            p.acento, 'simpson'),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text('Área bajo las lecturas: suma de trapecios',
                    style: TextStyle(fontWeight: FontWeight.w700, color: p.texto)),
              ),
              LayoutBuilder(builder: (context, c) =>
                  CustomPaint(size: Size(c.maxWidth, 230), painter: GraficaSensor(p, lote, lecturas))),
              const SizedBox(height: 8),
              Wrap(spacing: 14, runSpacing: 4, children: [
                _leyenda(p, p.acento.withValues(alpha: 0.3), 'Trapecio de cada día'),
                _leyenda(p, p.acento, 'Lectura del sensor', redondo: true),
                _leyenda(p, p.llama, 'Modelo q(t)', linea: true),
              ]),
              const SizedBox(height: 8),
              Text('Temperatura media según el sensor: (1/${(xs.last - xs.first).toStringAsFixed(0)})·∫T(t)dt = '
                  '${tmed.toStringAsFixed(2)} °C · modelo: ${lote.tMedia(xs.last).toStringAsFixed(2)} °C',
                  style: TextStyle(color: p.tierra, fontSize: 12)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF047857), foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(46)),
          icon: const Icon(Icons.refresh),
          label: const Text('Simular nuevas lecturas'),
          onPressed: () => setState(() {
            semilla++;
            lecturas = simularLecturas(lote, semilla);
          }),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(children: [
                for (final (txt, flex) in [('Día', 2), ('Caudal L/día', 4), ('Temp. °C', 3)])
                  Expanded(flex: flex, child: Text(txt, textAlign: TextAlign.right,
                      style: TextStyle(color: p.acento, fontWeight: FontWeight.w700, fontSize: 12))),
              ]),
            ),
            Divider(height: 1, color: p.borde),
            for (final l in lecturas)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                child: Row(children: [
                  for (final (txt, flex) in [(l.d.toStringAsFixed(0), 2), (l.q.toStringAsFixed(1), 4), (l.temp.toStringAsFixed(1), 3)])
                    Expanded(flex: flex, child: Text(txt, textAlign: TextAlign.right,
                        style: TextStyle(fontFamily: 'monospace', color: p.texto, fontSize: 13))),
                ]),
              ),
            const SizedBox(height: 8),
          ]),
        ),
      ],
    );
  }

  Widget _leyenda(Paleta p, Color c, String texto, {bool redondo = false, bool linea = false}) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14, height: linea ? 2 : 10,
            decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(redondo ? 5 : 2)),
          ),
          const SizedBox(width: 6),
          Text(texto, style: TextStyle(fontSize: 12, color: p.tenue)),
        ],
      );

  // =========================================================================
  //  Pestaña CÓMO SE CALCULA
  // =========================================================================
  Widget _calculo(BuildContext context) {
    final p = Paleta.de(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('De los residuos al biogás, paso a paso',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.texto)),
              const SizedBox(height: 4),
              Text('${lote.masa.toStringAsFixed(1)} kg de ${lote.residuo.nombre.toLowerCase()} · '
                  '${lote.temp.toStringAsFixed(1)} °C · ${lote.dias} días',
                  style: TextStyle(color: p.tenue, fontSize: 12.5)),
              const SizedBox(height: 6),
              Row(children: [
                Text('Día t = ${t.toStringAsFixed(1)}',
                    style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: p.llama)),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(activeTrackColor: p.llama, thumbColor: p.llama),
                    child: Slider(value: t, min: 0, max: lote.dias.toDouble(), onChanged: ponerDia,
                        onChangeEnd: (_) => guardar()),
                  ),
                ),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < ordenPasos.length; i++) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: BloquePaso(paso(ordenPasos[i], lote, t, lecturas), numero: i + 1),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  // =========================================================================
  //  Hoja "Ver fórmula"
  // =========================================================================
  void verFormula(BuildContext context, String clave) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.95,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          children: [BloquePaso(paso(clave, lote, t, lecturas))],
        ),
      ),
    );
  }
}

/// Un cálculo: tipo, título, explicación, fórmulas, datos usados y resultado.
class BloquePaso extends StatelessWidget {
  final Paso paso;
  final int? numero;
  const BloquePaso(this.paso, {super.key, this.numero});

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (numero != null) ...[
          Container(
            width: 30, height: 30, alignment: Alignment.center,
            decoration: BoxDecoration(color: p.numero, borderRadius: BorderRadius.circular(8)),
            child: Text('$numero', style: TextStyle(color: p.acento, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(paso.tipo.toUpperCase(),
                style: TextStyle(color: p.llama, fontSize: 11, letterSpacing: 0.8, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(paso.titulo, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.texto)),
          ]),
        ),
      ]),
      const SizedBox(height: 8),
      Text(paso.explicacion, style: TextStyle(color: p.tenue, height: 1.4, fontSize: 13.5)),
      const SizedBox(height: 10),
      for (final f in paso.formulas)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Math.tex(f,
                textStyle: TextStyle(fontSize: 17, color: p.texto),
                onErrorFallback: (e) => Text(f, style: TextStyle(color: p.rojo, fontSize: 12))),
          ),
        ),
      if (paso.datos.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Datos que usaste', style: TextStyle(color: p.tenue, fontWeight: FontWeight.w700, fontSize: 12.5)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (nombre, valor) in paso.datos)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.borde)),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '$nombre: ', style: TextStyle(color: p.tenue, fontSize: 12)),
                TextSpan(text: valor, style: TextStyle(color: p.amarillo, fontSize: 12, fontWeight: FontWeight.w700)),
              ])),
            ),
        ]),
      ],
      const SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: p.acento.withValues(alpha: 0.1),
          border: Border(left: BorderSide(color: p.acento, width: 3)),
        ),
        child: Text('Resultado: ${paso.resultado}',
            style: TextStyle(color: p.acento, fontWeight: FontWeight.w700, fontSize: 14)),
      ),
    ]);
  }
}
