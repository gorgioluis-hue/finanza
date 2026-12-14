import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const App());
}

/* ============================ Datos ============================ */
class Store {
  static late SharedPreferences prefs;
  static Map<String, dynamic> d = {};

  static Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('finzas_v1');
    if (raw != null) {
      try {
        d = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {
        d = def();
      }
    } else {
      d = def();
    }
    ensure();
  }

  static Map<String, dynamic> def() => {
        'settings': {'salary': 0, 'lockMins': 2, 'pass': null, 'passSalt': null},
        'incomes': [],
        'expenses': [],
        'loans': [],
        'cards': [],
        'savings': {'goal': 0, 'moves': []},
      };

  static void ensure() {
    d['settings'] ??= {};
    final s = d['settings'] as Map;
    s['salary'] ??= 0;
    s['lockMins'] ??= 2;
    d['incomes'] ??= [];
    d['expenses'] ??= [];
    d['loans'] ??= [];
    d['cards'] ??= [];
    d['savings'] ??= {'goal': 0, 'moves': []};
    (d['savings'] as Map)['moves'] ??= [];
    (d['savings'] as Map)['goal'] ??= 0;
  }

  static Future<void> save() async => prefs.setString('finzas_v1', jsonEncode(d));

  static Map get settings => d['settings'] as Map;
  static List get incomes => d['incomes'] as List;
  static List get expenses => d['expenses'] as List;
  static List get loans => d['loans'] as List;
  static List get cards => d['cards'] as List;
  static Map get savings => d['savings'] as Map;
  static List get moves => savings['moves'] as List;

  static int get salary => gi(settings, 'salary');
  static int get lockMins => gi(settings, 'lockMins');
  static String? get pass => settings['pass'] as String?;

  static String exportJson() {
    final copy = jsonDecode(jsonEncode(d)) as Map<String, dynamic>;
    (copy['settings'] as Map).remove('pass');
    (copy['settings'] as Map).remove('passSalt');
    return const JsonEncoder.withIndent('  ').convert(copy);
  }

  static bool importJson(String text) {
    try {
      final m = jsonDecode(text);
      if (m is! Map) return false;
      d = Map<String, dynamic>.from(m);
      ensure();
      save();
      return true;
    } catch (_) {
      return false;
    }
  }
}

int gi(dynamic m, String k) => ((m[k] ?? 0) as num).toInt();
String gs(dynamic m, String k) => (m[k] ?? '').toString();
String newId() => DateTime.now().microsecondsSinceEpoch.toString();

/* ============================ Utilidades ============================ */
String money(num value) {
  final v = value.round();
  final neg = v < 0;
  final s = v.abs().toString();
  final b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${neg ? '-' : ''}Gs ${b.toString()}';
}

int parseAmount(String t) => int.tryParse(t.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

String _p2(int n) => n.toString().padLeft(2, '0');
String todayIso() {
  final n = DateTime.now();
  return '${n.year}-${_p2(n.month)}-${_p2(n.day)}';
}

String ymNow() {
  final n = DateTime.now();
  return '${n.year}-${_p2(n.month)}';
}

const _meses = ['', 'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
String monthLabel(String ym) {
  final p = ym.split('-');
  return '${_meses[int.parse(p[1])]} ${p[0]}';
}

String shiftMonth(String ym, int delta) {
  final p = ym.split('-');
  var y = int.parse(p[0]);
  var mo = int.parse(p[1]) + delta;
  while (mo > 12) {
    mo -= 12;
    y++;
  }
  while (mo < 1) {
    mo += 12;
    y--;
  }
  return '$y-${_p2(mo)}';
}

String fmtDay(String iso) {
  final p = iso.split('-');
  return p.length < 3 ? iso : '${p[2]}/${p[1]}';
}

String hashPass(String pw, String salt) {
  int h = 0;
  final s = '$salt|$pw';
  for (int i = 0; i < s.length; i++) {
    h = (h * 31 + s.codeUnitAt(i)) & 0x7fffffff;
  }
  for (int r = 0; r < 3000; r++) {
    h = (h * 31 + r) & 0x7fffffff;
  }
  return h.toString();
}

const List<List<Object>> cats = [
  ['Comida', 0xFFE07A5F],
  ['Transporte', 0xFF3D8BBD],
  ['Hogar', 0xFF8A6FB3],
  ['Servicios', 0xFFC0870F],
  ['Salud', 0xFF2F9E8F],
  ['Entretenimiento', 0xFFCF3B53],
  ['Compras', 0xFF6A994E],
  ['Educación', 0xFF4059AD],
  ['Otros', 0xFF7A8A82],
];
Color catColor(String name) {
  for (final c in cats) {
    if (c[0] == name) return Color(c[1] as int);
  }
  return const Color(0xFF7A8A82);
}

/* ============================ App + bloqueo ============================ */
class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  bool _loaded = false;
  bool _locked = false;
  Timer? _idle;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  Future<void> _init() async {
    await Store.init();
    setState(() {
      _loaded = true;
      _locked = Store.pass != null;
    });
    resetIdle();
  }

  @override
  void dispose() {
    _idle?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void resetIdle() {
    _idle?.cancel();
    if (Store.pass == null) return;
    final m = Store.lockMins;
    if (m <= 0) return; // 0 = al salir, -1 = nunca
    _idle = Timer(Duration(minutes: m), _lock);
  }

  void _lock() {
    if (Store.pass != null && !_locked) setState(() => _locked = true);
  }

  void _unlock() {
    setState(() => _locked = false);
    resetIdle();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (Store.pass == null) return;
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final m = Store.lockMins;
      if (m == -1) return;
      if (m == 0) {
        _lock();
      } else {
        final e = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
        if (e.inMinutes >= m) {
          _lock();
        } else {
          resetIdle();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF0F8A5F);
    Widget home;
    if (!_loaded) {
      home = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (_locked) {
      home = LockScreen(onUnlock: _unlock);
    } else {
      home = MainScaffold(onSettingsChanged: resetIdle);
    }
    return MaterialApp(
      title: 'Mis Finanzas',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seed), useMaterial3: true),
      darkTheme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark), useMaterial3: true),
      themeMode: ThemeMode.system,
      home: Listener(onPointerDown: (_) => resetIdle(), child: home),
    );
  }
}

/* ============================ Pantalla de bloqueo ============================ */
class LockScreen extends StatefulWidget {
  final VoidCallback onUnlock;
  const LockScreen({super.key, required this.onUnlock});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _c = TextEditingController();
  String _err = '';

  void _try() {
    final salt = gs(Store.settings, 'passSalt');
    if (hashPass(_c.text, salt) == Store.pass) {
      widget.onUnlock();
    } else {
      setState(() {
        _err = 'Clave incorrecta';
        _c.clear();
      });
    }
  }

  void _forgot() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Olvidaste tu clave?'),
        content: const Text('Por seguridad no se puede recuperar. Podés copiar una copia de tus datos y reiniciar la app para poner una clave nueva.'),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: Store.exportJson()));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Datos copiados al portapapeles')));
            },
            child: const Text('Copiar mis datos'),
          ),
          TextButton(
            onPressed: () async {
              Store.d = Store.def();
              await Store.save();
              Navigator.pop(ctx);
              widget.onUnlock();
            },
            child: const Text('Reiniciar sin clave'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(18)),
                child: Icon(Icons.lock_rounded, color: cs.onPrimary, size: 32),
              ),
              const SizedBox(height: 16),
              Text('Mis Finanzas', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              const Text('Ingresá tu clave para entrar'),
              const SizedBox(height: 18),
              TextField(
                controller: _c,
                obscureText: true,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                autofocus: true,
                decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Clave'),
                onSubmitted: (_) => _try(),
              ),
              const SizedBox(height: 8),
              Text(_err, style: TextStyle(color: cs.error, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              SizedBox(width: double.infinity, child: FilledButton(onPressed: _try, child: const Text('Entrar'))),
              TextButton(onPressed: _forgot, child: const Text('¿Olvidaste tu clave?')),
            ],
          ),
        ),
      ),
    );
  }
}

/* ============================ Pantalla principal ============================ */
class MainScaffold extends StatefulWidget {
  final VoidCallback onSettingsChanged;
  const MainScaffold({super.key, required this.onSettingsChanged});
  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int tab = 0;
  String month = ymNow();

  void refresh() => setState(() {});

  // ---- cálculos ----
  int sumIncomes(String m) => Store.incomes.where((i) => gs(i, 'date').startsWith(m)).fold(0, (s, i) => s + gi(i, 'amount'));
  int ingresos(String m) => Store.salary + sumIncomes(m);
  int gastos(String m) => Store.expenses.where((e) => gs(e, 'date').startsWith(m)).fold(0, (s, e) => s + gi(e, 'amount'));
  int cuotas() => Store.loans.where((l) => gi(l, 'paid') < gi(l, 'total')).fold(0, (s, l) => s + gi(l, 'installment'));
  int sobra(String m) => ingresos(m) - gastos(m) - cuotas();
  int ahorros() => Store.moves.fold(0, (s, mv) => s + (gs(mv, 'type') == 'dep' ? 1 : -1) * gi(mv, 'amount'));
  int deudaPrest() => Store.loans.fold(0, (s, l) => s + gi(l, 'installment') * ((gi(l, 'total') - gi(l, 'paid')).clamp(0, 1 << 31)));
  int tcUsado() => Store.cards.fold(0, (s, c) => s + gi(c, 'balance'));
  int tcLimite() => Store.cards.fold(0, (s, c) => s + gi(c, 'limit'));

  Future<bool> _confirm(String msg) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar'),
        content: Text(msg),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
        ],
      ),
    );
    return r ?? false;
  }

  Future<String?> _pickDate(String current) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(current) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return null;
    return '${picked.year}-${_p2(picked.month)}-${_p2(picked.day)}';
  }

  // ---- UI helpers ----
  Widget _hero(String label, String value, {Color? color, String? sub}) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: color)),
            if (sub != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(sub, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12))),
          ],
        ),
      ),
    );
  }

  Widget _tile(String label, String value, {Color? color}) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 3),
            Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String t, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(t, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          if (trailing != null) trailing,
        ]),
      );

  Widget _monthNav() => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(onPressed: () => setState(() => month = shiftMonth(month, -1)), icon: const Icon(Icons.chevron_left)),
          SizedBox(width: 170, child: Text(monthLabel(month), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          IconButton(onPressed: () => setState(() => month = shiftMonth(month, 1)), icon: const Icon(Icons.chevron_right)),
        ],
      );

  Widget _emptyHint(String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 10),
        child: Center(child: Text(t, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
      );

  // ---- páginas ----
  Widget _pageResumen() {
    final cs = Theme.of(context).colorScheme;
    final sob = sobra(month);
    final incs = Store.incomes.where((i) => gs(i, 'date').startsWith(month)).toList()
      ..sort((a, b) => gs(b, 'date').compareTo(gs(a, 'date')));
    final Map<String, int> byCat = {};
    for (final e in Store.expenses.where((e) => gs(e, 'date').startsWith(month))) {
      byCat[gs(e, 'category')] = (byCat[gs(e, 'category')] ?? 0) + gi(e, 'amount');
    }
    final catList = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxCat = catList.isEmpty ? 1 : catList.first.value;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _monthNav(),
        _hero('Te sobra este mes', money(sob),
            color: sob >= 0 ? Colors.green.shade600 : cs.error,
            sub: 'Ingresos ${money(ingresos(month))}   −   Gastos ${money(gastos(month))}   −   Cuotas ${money(cuotas())}'),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _tile('Ingresos', money(ingresos(month)), color: Colors.green.shade600)),
          const SizedBox(width: 10),
          Expanded(child: _tile('Gastos', money(gastos(month)), color: cs.error)),
          const SizedBox(width: 10),
          Expanded(child: _tile('Cuotas/mes', money(cuotas()))),
        ]),
        const SizedBox(height: 6),
        Card(
          child: ListTile(
            title: const Text('Salario mensual'),
            subtitle: Text(money(Store.salary), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            trailing: FilledButton.tonal(onPressed: _editSalario, child: const Text('Editar')),
          ),
        ),
        _sectionTitle('Otros ingresos', trailing: TextButton.icon(onPressed: _addIngreso, icon: const Icon(Icons.add, size: 18), label: const Text('Agregar'))),
        if (incs.isEmpty)
          _emptyHint('Ingresos que no son fijos (ventas, changas, bonos). Tocá "Agregar".')
        else
          ...incs.map((i) => Card(
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: Colors.green.shade600, child: const Icon(Icons.add, color: Colors.white)),
                  title: Text(gs(i, 'concept').isEmpty ? 'Ingreso' : gs(i, 'concept')),
                  subtitle: Text(fmtDay(gs(i, 'date'))),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('+${money(gi(i, 'amount'))}', style: TextStyle(color: Colors.green.shade600, fontWeight: FontWeight.bold)),
                    IconButton(
                        onPressed: () async {
                          if (await _confirm('¿Eliminar este ingreso?')) {
                            Store.incomes.removeWhere((x) => x['id'] == i['id']);
                            await Store.save();
                            refresh();
                          }
                        },
                        icon: const Icon(Icons.delete_outline)),
                  ]),
                ),
              )),
        _sectionTitle('Ahorros', trailing: TextButton.icon(onPressed: _addAhorro, icon: const Icon(Icons.add, size: 18), label: const Text('Apartar'))),
        Card(
          child: ListTile(
            title: const Text('Ahorros acumulados'),
            subtitle: Text(money(ahorros()), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.green.shade600)),
          ),
        ),
        _sectionTitle('Deudas'),
        Row(children: [
          Expanded(child: _tile('Préstamos (falta)', money(deudaPrest()), color: cs.error)),
          const SizedBox(width: 10),
          Expanded(child: _tile('Tarjetas (usado)', money(tcUsado()), color: cs.error)),
        ]),
        _sectionTitle('Gastos por categoría', trailing: Text(money(gastos(month)), style: TextStyle(color: cs.onSurfaceVariant))),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: catList.isEmpty
                ? _emptyHint('Sin gastos este mes.')
                : Column(
                    children: catList
                        .map((e) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(children: [
                                SizedBox(width: 96, child: Text(e.key, overflow: TextOverflow.ellipsis)),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(99),
                                    child: LinearProgressIndicator(
                                      value: (e.value / maxCat).clamp(0.05, 1.0),
                                      minHeight: 9,
                                      backgroundColor: cs.surfaceContainerHighest,
                                      color: catColor(e.key),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(money(e.value), style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                              ]),
                            ))
                        .toList(),
                  ),
          ),
        ),
        const SizedBox(height: 80),
      ],
    );
  }

  Widget _pageGastos() {
    final cs = Theme.of(context).colorScheme;
    final list = Store.expenses.where((e) => gs(e, 'date').startsWith(month)).toList()
      ..sort((a, b) => gs(b, 'date').compareTo(gs(a, 'date')));
    final tot = list.fold<int>(0, (s, e) => s + gi(e, 'amount'));
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _monthNav(),
        _hero('Gastos de ${monthLabel(month)}', money(tot), color: cs.error, sub: '${list.length} movimiento(s)'),
        const SizedBox(height: 6),
        if (list.isEmpty)
          _emptyHint('Tocá el botón + para registrar tu primer gasto.')
        else
          ...list.map((e) => Card(
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: catColor(gs(e, 'category')), child: Text(gs(e, 'category').substring(0, 1), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                  title: Text(gs(e, 'note').isEmpty ? gs(e, 'category') : gs(e, 'note')),
                  subtitle: Text('${gs(e, 'category')} · ${fmtDay(gs(e, 'date'))}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('-${money(gi(e, 'amount'))}', style: TextStyle(color: cs.error, fontWeight: FontWeight.bold)),
                    IconButton(
                        onPressed: () async {
                          if (await _confirm('¿Eliminar este gasto?')) {
                            Store.expenses.removeWhere((x) => x['id'] == e['id']);
                            await Store.save();
                            refresh();
                          }
                        },
                        icon: const Icon(Icons.delete_outline)),
                  ]),
                ),
              )),
        const SizedBox(height: 80),
      ],
    );
  }

  Widget _pagePrestamos() {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _hero('Total que te falta pagar', money(deudaPrest()), color: cs.error, sub: '${Store.loans.length} préstamo(s)'),
        const SizedBox(height: 6),
        if (Store.loans.isEmpty)
          _emptyHint('Tocá + para registrar un préstamo.')
        else
          ...Store.loans.map((l) {
            final paid = gi(l, 'paid'), total = gi(l, 'total'), inst = gi(l, 'installment');
            final rest = (total - paid).clamp(0, 1 << 31);
            final done = rest == 0;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(gs(l, 'name'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                    IconButton(
                        onPressed: () async {
                          if (await _confirm('¿Eliminar este préstamo?')) {
                            Store.loans.removeWhere((x) => x['id'] == l['id']);
                            await Store.save();
                            refresh();
                          }
                        },
                        icon: const Icon(Icons.delete_outline)),
                  ]),
                  Text('Cuota ${money(inst)} · $paid/$total pagadas', style: TextStyle(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: total == 0 ? 0 : paid / total, minHeight: 8, backgroundColor: cs.surfaceContainerHighest, color: done ? Colors.green.shade600 : cs.primary),
                  ),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('Pagado ${money(inst * paid)}', style: TextStyle(color: Colors.green.shade600, fontWeight: FontWeight.w600)),
                    Text('Falta ${money(inst * rest)}', style: TextStyle(color: cs.error, fontWeight: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    if (done)
                      Text('✓ Préstamo pagado', style: TextStyle(color: Colors.green.shade600, fontWeight: FontWeight.bold))
                    else
                      FilledButton(
                          onPressed: () async {
                            l['paid'] = paid + 1;
                            await Store.save();
                            refresh();
                          },
                          child: const Text('Pagar cuota')),
                    const SizedBox(width: 8),
                    if (paid > 0)
                      OutlinedButton(
                          onPressed: () async {
                            l['paid'] = paid - 1;
                            await Store.save();
                            refresh();
                          },
                          child: const Text('Deshacer')),
                  ]),
                ]),
              ),
            );
          }),
        const SizedBox(height: 80),
      ],
    );
  }

  Widget _pageTarjetas() {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(children: [
          Expanded(child: _tile('Deuda total', money(tcUsado()), color: cs.error)),
          const SizedBox(width: 10),
          Expanded(child: _tile('Disponible', money(tcLimite() - tcUsado()), color: Colors.green.shade600)),
        ]),
        const SizedBox(height: 6),
        if (Store.cards.isEmpty)
          _emptyHint('Tocá + para agregar una tarjeta de crédito.')
        else
          ...Store.cards.map((c) {
            final used = gi(c, 'balance'), lim = gi(c, 'limit');
            final pct = lim == 0 ? 0.0 : (used / lim).clamp(0.0, 1.0);
            final col = pct >= .8 ? cs.error : (pct >= .5 ? Colors.orange.shade700 : Colors.green.shade600);
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(gs(c, 'name'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                    IconButton(
                        onPressed: () async {
                          if (await _confirm('¿Eliminar esta tarjeta?')) {
                            Store.cards.removeWhere((x) => x['id'] == c['id']);
                            await Store.save();
                            refresh();
                          }
                        },
                        icon: const Icon(Icons.delete_outline)),
                  ]),
                  Text('Límite ${money(lim)}', style: TextStyle(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 10),
                  ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: pct, minHeight: 8, backgroundColor: cs.surfaceContainerHighest, color: col)),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('Usado ${money(used)}', style: TextStyle(color: cs.error, fontWeight: FontWeight.w600)),
                    Text('Disponible ${money(lim - used)}', style: TextStyle(color: Colors.green.shade600, fontWeight: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    FilledButton(onPressed: () => _cardMov(c, true), child: const Text('+ Consumo')),
                    const SizedBox(width: 8),
                    OutlinedButton(onPressed: () => _cardMov(c, false), child: const Text('Pago')),
                  ]),
                ]),
              ),
            );
          }),
        const SizedBox(height: 80),
      ],
    );
  }

  Widget _pageAhorros() {
    final cs = Theme.of(context).colorScheme;
    final bal = ahorros();
    final goal = gi(Store.savings, 'goal');
    final mv = List.from(Store.moves)..sort((a, b) => gs(b, 'date').compareTo(gs(a, 'date')));
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Ahorros acumulados', style: TextStyle(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(money(bal), style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.green.shade600)),
              if (goal > 0) ...[
                const SizedBox(height: 8),
                Text('Meta: ${money(goal)} · ${((bal / goal) * 100).clamp(0, 100).toStringAsFixed(0)}%', style: TextStyle(color: cs.onSurfaceVariant)),
                const SizedBox(height: 8),
                ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: (bal / goal).clamp(0.0, 1.0), minHeight: 8, backgroundColor: cs.surfaceContainerHighest)),
              ],
              const SizedBox(height: 14),
              Row(children: [
                FilledButton(onPressed: _addAhorro, child: const Text('Apartar / Retirar')),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: _setMeta, child: const Text('Meta')),
              ]),
            ]),
          ),
        ),
        _sectionTitle('Movimientos'),
        if (mv.isEmpty)
          _emptyHint('Aún no apartaste dinero. Tocá + para empezar.')
        else
          ...mv.map((m) {
            final dep = gs(m, 'type') == 'dep';
            return Card(
              child: ListTile(
                leading: CircleAvatar(backgroundColor: dep ? Colors.green.shade600 : cs.error, child: Icon(dep ? Icons.add : Icons.remove, color: Colors.white)),
                title: Text(dep ? 'Depósito' : 'Retiro'),
                subtitle: Text('${fmtDay(gs(m, 'date'))}${gs(m, 'note').isEmpty ? '' : ' · ${gs(m, 'note')}'}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('${dep ? '+' : '-'}${money(gi(m, 'amount'))}', style: TextStyle(color: dep ? Colors.green.shade600 : cs.error, fontWeight: FontWeight.bold)),
                  IconButton(
                      onPressed: () async {
                        if (await _confirm('¿Eliminar este movimiento?')) {
                          Store.moves.removeWhere((x) => x['id'] == m['id']);
                          await Store.save();
                          refresh();
                        }
                      },
                      icon: const Icon(Icons.delete_outline)),
                ]),
              ),
            );
          }),
        const SizedBox(height: 80),
      ],
    );
  }

  // ---- formularios ----
  Future<Map?> _formSheet(String title, List<Widget> Function(void Function(void Function()) setM) fields, Map Function() onSave) async {
    return showModalBottomSheet<Map>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 14),
              ...fields(setM),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  final r = onSave();
                  if (r.isNotEmpty) Navigator.pop(ctx, r);
                },
                child: const Text('Guardar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _dec(String l) => InputDecoration(labelText: l, border: const OutlineInputBorder());

  Future<void> _addGasto() async {
    final amtC = TextEditingController();
    final noteC = TextEditingController();
    String cat = cats.first[0] as String;
    String date = todayIso();
    final r = await _formSheet('Nuevo gasto', (setM) => [
          DropdownButtonFormField<String>(
            value: cat,
            decoration: _dec('Categoría'),
            items: cats.map((c) => DropdownMenuItem(value: c[0] as String, child: Text(c[0] as String))).toList(),
            onChanged: (v) { if (v != null) setM(() => cat = v); },
          ),
          const SizedBox(height: 12),
          TextField(controller: amtC, keyboardType: TextInputType.number, decoration: _dec('Monto (Gs)')),
          const SizedBox(height: 4),
          ListTile(contentPadding: EdgeInsets.zero, title: const Text('Fecha'), subtitle: Text(date), trailing: const Icon(Icons.calendar_today), onTap: () async { final d = await _pickDate(date); if (d != null) setM(() => date = d); }),
          TextField(controller: noteC, decoration: _dec('Nota (opcional)')),
        ], () {
      final amt = parseAmount(amtC.text);
      if (amt <= 0) return {};
      return {'id': newId(), 'date': date, 'category': cat, 'amount': amt, 'note': noteC.text.trim()};
    });
    if (r != null) {
      Store.expenses.add(r);
      await Store.save();
      refresh();
    }
  }

  Future<void> _addIngreso() async {
    final conC = TextEditingController();
    final amtC = TextEditingController();
    String date = todayIso();
    final r = await _formSheet('Otro ingreso', (setM) => [
          TextField(controller: conC, decoration: _dec('Concepto (ej: changa, venta)')),
          const SizedBox(height: 12),
          TextField(controller: amtC, keyboardType: TextInputType.number, decoration: _dec('Monto (Gs)')),
          ListTile(contentPadding: EdgeInsets.zero, title: const Text('Fecha'), subtitle: Text(date), trailing: const Icon(Icons.calendar_today), onTap: () async { final d = await _pickDate(date); if (d != null) setM(() => date = d); }),
        ], () {
      final amt = parseAmount(amtC.text);
      if (amt <= 0) return {};
      return {'id': newId(), 'date': date, 'concept': conC.text.trim().isEmpty ? 'Ingreso' : conC.text.trim(), 'amount': amt};
    });
    if (r != null) {
      Store.incomes.add(r);
      await Store.save();
      refresh();
    }
  }

  Future<void> _addPrestamo() async {
    final nameC = TextEditingController();
    final instC = TextEditingController();
    final totC = TextEditingController();
    final paidC = TextEditingController(text: '0');
    final r = await _formSheet('Nuevo préstamo', (setM) => [
          TextField(controller: nameC, decoration: _dec('Nombre (ej: Préstamo del carro)')),
          const SizedBox(height: 12),
          TextField(controller: instC, keyboardType: TextInputType.number, decoration: _dec('Monto de cada cuota (Gs)')),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(controller: totC, keyboardType: TextInputType.number, decoration: _dec('Nº de cuotas'))),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: paidC, keyboardType: TextInputType.number, decoration: _dec('Ya pagadas'))),
          ]),
        ], () {
      final name = nameC.text.trim();
      final inst = parseAmount(instC.text);
      final total = parseAmount(totC.text);
      var paid = parseAmount(paidC.text);
      if (name.isEmpty || inst <= 0 || total <= 0) return {};
      if (paid > total) paid = total;
      return {'id': newId(), 'name': name, 'installment': inst, 'total': total, 'paid': paid};
    });
    if (r != null) {
      Store.loans.add(r);
      await Store.save();
      refresh();
    }
  }

  Future<void> _addTarjeta() async {
    final nameC = TextEditingController();
    final limC = TextEditingController();
    final balC = TextEditingController(text: '0');
    final r = await _formSheet('Nueva tarjeta', (setM) => [
          TextField(controller: nameC, decoration: _dec('Nombre (ej: Visa Banco X)')),
          const SizedBox(height: 12),
          TextField(controller: limC, keyboardType: TextInputType.number, decoration: _dec('Límite de crédito (Gs)')),
          const SizedBox(height: 12),
          TextField(controller: balC, keyboardType: TextInputType.number, decoration: _dec('Saldo usado actual (Gs)')),
        ], () {
      final name = nameC.text.trim();
      final lim = parseAmount(limC.text);
      if (name.isEmpty || lim <= 0) return {};
      return {'id': newId(), 'name': name, 'limit': lim, 'balance': parseAmount(balC.text)};
    });
    if (r != null) {
      Store.cards.add(r);
      await Store.save();
      refresh();
    }
  }

  Future<void> _cardMov(Map card, bool consumo) async {
    final amtC = TextEditingController();
    final r = await _formSheet(consumo ? 'Consumo · ${gs(card, 'name')}' : 'Pago · ${gs(card, 'name')}', (setM) => [
          Text('Usado: ${money(gi(card, 'balance'))}  ·  Disponible: ${money(gi(card, 'limit') - gi(card, 'balance'))}'),
          const SizedBox(height: 12),
          TextField(controller: amtC, keyboardType: TextInputType.number, decoration: _dec(consumo ? 'Monto del consumo (Gs)' : 'Monto del pago (Gs)')),
        ], () {
      final amt = parseAmount(amtC.text);
      if (amt <= 0) return {};
      return {'amt': amt};
    });
    if (r != null) {
      final nb = gi(card, 'balance') + (consumo ? r['amt'] as int : -(r['amt'] as int));
      card['balance'] = nb < 0 ? 0 : nb;
      await Store.save();
      refresh();
    }
  }

  Future<void> _addAhorro() async {
    final amtC = TextEditingController();
    final noteC = TextEditingController();
    String type = 'dep';
    String date = todayIso();
    final r = await _formSheet('Movimiento de ahorro', (setM) => [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'dep', label: Text('Apartar')),
              ButtonSegment(value: 'ret', label: Text('Retirar')),
            ],
            selected: {type},
            onSelectionChanged: (s) => setM(() => type = s.first),
          ),
          const SizedBox(height: 12),
          TextField(controller: amtC, keyboardType: TextInputType.number, decoration: _dec('Monto (Gs)')),
          ListTile(contentPadding: EdgeInsets.zero, title: const Text('Fecha'), subtitle: Text(date), trailing: const Icon(Icons.calendar_today), onTap: () async { final d = await _pickDate(date); if (d != null) setM(() => date = d); }),
          TextField(controller: noteC, decoration: _dec('Nota (opcional)')),
        ], () {
      final amt = parseAmount(amtC.text);
      if (amt <= 0) return {};
      return {'id': newId(), 'date': date, 'type': type, 'amount': amt, 'note': noteC.text.trim()};
    });
    if (r != null) {
      Store.moves.add(r);
      await Store.save();
      refresh();
    }
  }

  Future<void> _editSalario() async {
    final c = TextEditingController(text: Store.salary == 0 ? '' : Store.salary.toString());
    final r = await _formSheet('Salario mensual', (setM) => [
          TextField(controller: c, keyboardType: TextInputType.number, decoration: _dec('Monto del salario (Gs)')),
        ], () => {'v': parseAmount(c.text)});
    if (r != null) {
      Store.settings['salary'] = r['v'];
      await Store.save();
      refresh();
    }
  }

  Future<void> _setMeta() async {
    final c = TextEditingController(text: gi(Store.savings, 'goal') == 0 ? '' : gi(Store.savings, 'goal').toString());
    final r = await _formSheet('Meta de ahorro', (setM) => [
          TextField(controller: c, keyboardType: TextInputType.number, decoration: _dec('Cuánto querés ahorrar (Gs)')),
        ], () => {'v': parseAmount(c.text)});
    if (r != null) {
      Store.savings['goal'] = r['v'];
      await Store.save();
      refresh();
    }
  }

  void _fab() {
    if (tab == 1) _addGasto();
    else if (tab == 2) _addPrestamo();
    else if (tab == 3) _addTarjeta();
    else if (tab == 4) _addAhorro();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [_pageResumen(), _pageGastos(), _pagePrestamos(), _pageTarjetas(), _pageAhorros()];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis Finanzas'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage()));
              widget.onSettingsChanged();
              refresh();
            },
          ),
        ],
      ),
      body: SafeArea(child: IndexedStack(index: tab, children: pages)),
      floatingActionButton: (tab >= 1 && tab <= 4) ? FloatingActionButton(onPressed: _fab, child: const Icon(Icons.add)) : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Resumen'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Gastos'),
          NavigationDestination(icon: Icon(Icons.account_balance_outlined), selectedIcon: Icon(Icons.account_balance), label: 'Préstamos'),
          NavigationDestination(icon: Icon(Icons.credit_card_outlined), selectedIcon: Icon(Icons.credit_card), label: 'Tarjetas'),
          NavigationDestination(icon: Icon(Icons.savings_outlined), selectedIcon: Icon(Icons.savings), label: 'Ahorros'),
        ],
      ),
    );
  }
}

/* ============================ Ajustes ============================ */
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Future<void> _setPass() async {
    final has = Store.pass != null;
    final curC = TextEditingController();
    final n1 = TextEditingController();
    final n2 = TextEditingController();
    String err = '';
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(has ? 'Cambiar clave' : 'Poner clave', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 14),
            if (has) ...[
              TextField(controller: curC, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Clave actual', border: OutlineInputBorder())),
              const SizedBox(height: 12),
            ],
            TextField(controller: n1, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Nueva clave (mín. 4)', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: n2, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Repetir clave', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            Text(err, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                if (has && hashPass(curC.text, gs(Store.settings, 'passSalt')) != Store.pass) {
                  setM(() => err = 'Clave actual incorrecta');
                  return;
                }
                if (n1.text.length < 4) {
                  setM(() => err = 'Mínimo 4 caracteres');
                  return;
                }
                if (n1.text != n2.text) {
                  setM(() => err = 'No coinciden');
                  return;
                }
                final salt = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
                Store.settings['passSalt'] = salt;
                Store.settings['pass'] = hashPass(n1.text, salt);
                await Store.save();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Guardar clave'),
            ),
            if (has) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () async {
                  if (hashPass(curC.text, gs(Store.settings, 'passSalt')) != Store.pass) {
                    setM(() => err = 'Clave actual incorrecta (escribila arriba)');
                    return;
                  }
                  Store.settings.remove('pass');
                  Store.settings.remove('passSalt');
                  await Store.save();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Quitar clave'),
              ),
            ],
          ]),
        ),
      ),
    );
    setState(() {});
  }

  void _restore() {
    final c = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restaurar copia'),
        content: TextField(controller: c, maxLines: 6, decoration: const InputDecoration(hintText: 'Pegá acá tu copia (texto JSON)', border: OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final ok = Store.importJson(c.text);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'Datos restaurados' : 'La copia no es válida')));
              setState(() {});
            },
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPass = Store.pass != null;
    final salC = TextEditingController(text: Store.salary == 0 ? '' : Store.salary.toString());
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Salario mensual', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                TextField(controller: salC, keyboardType: TextInputType.number, decoration: const InputDecoration(border: OutlineInputBorder(), prefixText: 'Gs ')),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () async {
                    Store.settings['salary'] = parseAmount(salC.text);
                    await Store.save();
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Salario guardado')));
                  },
                  child: const Text('Guardar salario'),
                ),
              ]),
            ),
          ),
          const Padding(padding: EdgeInsets.fromLTRB(4, 16, 4, 6), child: Text('Seguridad', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          Card(
            child: Column(children: [
              ListTile(
                leading: Icon(hasPass ? Icons.lock : Icons.lock_open),
                title: Text(hasPass ? 'La app pide clave al abrir' : 'Poner clave'),
                subtitle: Text(hasPass ? 'Tocá para cambiarla o quitarla' : 'Nadie podrá ver tus finanzas sin la clave'),
                onTap: _setPass,
              ),
              if (hasPass)
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Bloqueo automático'),
                  trailing: DropdownButton<int>(
                    value: Store.lockMins,
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('Al salir')),
                      DropdownMenuItem(value: 1, child: Text('1 min')),
                      DropdownMenuItem(value: 2, child: Text('2 min')),
                      DropdownMenuItem(value: 5, child: Text('5 min')),
                      DropdownMenuItem(value: 15, child: Text('15 min')),
                      DropdownMenuItem(value: -1, child: Text('Nunca')),
                    ],
                    onChanged: (v) async {
                      if (v == null) return;
                      Store.settings['lockMins'] = v;
                      await Store.save();
                      setState(() {});
                    },
                  ),
                ),
            ]),
          ),
          const Padding(padding: EdgeInsets.fromLTRB(4, 16, 4, 6), child: Text('Tus datos', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Copiar copia de seguridad'),
                subtitle: const Text('Copia tus datos (JSON) para pegar en una nota'),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: Store.exportJson()));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copia en el portapapeles')));
                },
              ),
              ListTile(leading: const Icon(Icons.restore), title: const Text('Restaurar copia'), onTap: _restore),
              ListTile(
                leading: Icon(Icons.delete_forever, color: Theme.of(context).colorScheme.error),
                title: Text('Borrar todos los datos', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Borrar todo'),
                      content: const Text('Antes se copiará una copia al portapapeles. Luego se borrará todo. ¿Continuar?'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Borrar')),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await Clipboard.setData(ClipboardData(text: Store.exportJson()));
                    Store.d = Store.def();
                    await Store.save();
                    setState(() {});
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Datos borrados (copia en el portapapeles)')));
                  }
                },
              ),
            ]),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
