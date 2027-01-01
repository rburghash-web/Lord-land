import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'game/engine.dart';
import 'ui/common.dart';
import 'ui/game_screen.dart';

void main() {
  runApp(const LordLandApp());
}

class LordLandApp extends StatelessWidget {
  const LordLandApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lord-land',
      debugShowCheckedModeBanner: false,
      theme: lordLandTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _hasSave = false;

  @override
  void initState() {
    super.initState();
    _refreshSaveState();
  }

  Future<void> _refreshSaveState() async {
    final hasSave = await GameStorage.hasSavedGame();
    if (mounted) setState(() => _hasSave = hasSave);
  }

  Future<void> _openGame(
    GameEngine engine, {
    bool statsRecorded = false,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            GameScreen(engine: engine, statsRecorded: statsRecorded),
      ),
    );
    _refreshSaveState();
  }

  Future<void> _continueGame() async {
    final saved = await GameStorage.loadGame();
    if (saved == null || !mounted) return;
    await _openGame(saved.engine, statsRecorded: saved.statsRecorded);
  }

  void _comingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature قادم في مرحلة لاحقة إن شاء الله')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0B2E4F), Color(0xFF0E4A6E), kNavy],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.star, size: 52, color: kGold),
                  const Text(
                    'Lord-land',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: kGold,
                      fontSize: 42,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1,
                    ),
                  ),
                  const Text(
                    'سيطر على جزر السعودية الكبرى ومناطقها الـ54',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: kSand, fontSize: 17),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'الإصدار 5.0.1 • كل المناطق تبدأ بجندي واحد',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: kSand, fontSize: 13),
                  ),
                  const SizedBox(height: 36),
                  FilledButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('لعبة محلية جديدة'),
                    onPressed: () async {
                      final engine = await Navigator.of(context)
                          .push<GameEngine>(
                            MaterialPageRoute(
                              builder: (_) => const SetupScreen(),
                            ),
                          );
                      if (engine != null && mounted) await _openGame(engine);
                    },
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.restore),
                    label: const Text('استكمال اللعبة'),
                    onPressed: _hasSave ? _continueGame : null,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.public),
                    label: const Text('اللعب أونلاين (قريبًا)'),
                    onPressed: () => _comingSoon('اللعب أونلاين'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.storefront),
                    label: const Text('المتجر (قريبًا)'),
                    onPressed: () => _comingSoon('المتجر'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.bar_chart),
                    label: const Text('الإحصائيات'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const StatsScreen()),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.settings),
                    label: const Text('الإعدادات'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    icon: const Icon(Icons.help_outline),
                    label: const Text('طريقة اللعب'),
                    onPressed: () => showHowToPlay(context),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// New local game setup: AI count, difficulty, and the human's color.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  int _aiCount = 5;
  Difficulty _difficulty = Difficulty.medium;
  int _colorIndex = 0;

  @override
  Widget build(BuildContext context) {
    final colorPool = List<int>.generate(10, (i) => i)..remove(_colorIndex);
    return Scaffold(
      appBar: AppBar(title: const Text('لعبة محلية جديدة')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'الخريطة: 8 جزر كبرى مقسمة إلى 54 منطقة',
              style: TextStyle(color: kSand, fontSize: 16),
            ),
            const SizedBox(height: 24),
            Text(
              'عدد لاعبي الذكاء الاصطناعي: $_aiCount',
              style: const TextStyle(color: kSand, fontSize: 16),
            ),
            Slider(
              value: _aiCount.toDouble(),
              min: 1,
              max: 9,
              divisions: 8,
              label: '$_aiCount',
              activeColor: kGold,
              onChanged: (v) => setState(() => _aiCount = v.round()),
            ),
            const SizedBox(height: 16),
            const Text('الصعوبة', style: TextStyle(color: kSand, fontSize: 16)),
            const SizedBox(height: 8),
            SegmentedButton<Difficulty>(
              segments: [
                for (final d in Difficulty.values)
                  ButtonSegment(value: d, label: Text(d.labelAr)),
              ],
              selected: {_difficulty},
              onSelectionChanged: (s) => setState(() => _difficulty = s.first),
            ),
            const SizedBox(height: 24),
            const Text('لونك', style: TextStyle(color: kSand, fontSize: 16)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < playerColors.length; i++)
                  GestureDetector(
                    onTap: () => setState(() => _colorIndex = i),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: playerColors[i],
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _colorIndex == i ? kGold : Colors.white24,
                          width: _colorIndex == i ? 3.5 : 1,
                        ),
                      ),
                      child: _colorIndex == i
                          ? const Icon(Icons.check, color: Colors.black87)
                          : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            const Text(
              'اللاعبون',
              style: TextStyle(color: kSand, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: _ColorDot(_colorIndex),
                    title: const Text('أنت'),
                    subtitle: Text('لونك: ${playerColorNamesAr[_colorIndex]}'),
                  ),
                  for (var i = 0; i < _aiCount; i++)
                    ListTile(
                      leading: _ColorDot(colorPool[i]),
                      title: Text('ذكاء اصطناعي ${i + 1}'),
                      subtitle: Text(
                        'اللون: ${playerColorNamesAr[colorPool[i]]}',
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              icon: const Icon(Icons.sports_esports),
              label: const Text('ابدأ اللعبة!'),
              onPressed: () {
                final engine = GameEngine.newGame(
                  aiCount: _aiCount,
                  difficulty: _difficulty,
                  humanColorIndex: _colorIndex,
                );
                Navigator.of(context).pop(engine);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot(this.colorIndex);
  final int colorIndex;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: playerColors[colorIndex],
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white24),
      ),
    );
  }
}

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإحصائيات')),
      body: FutureBuilder<Map<String, int>>(
        future: GameStorage.loadStats(),
        builder: (context, snapshot) {
          final stats =
              snapshot.data ??
              {'games': 0, 'wins': 0, 'losses': 0, 'captures': 0};
          final games = stats['games']!;
          final winRate = games == 0
              ? '—'
              : '${(stats['wins']! * 100 / games).round()}٪';
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _statTile('مباريات منتهية', '$games'),
              _statTile('انتصارات', '${stats['wins']}'),
              _statTile('هزائم', '${stats['losses']}'),
              _statTile('نسبة الفوز', winRate),
              _statTile('أقاليم احتللتها (المجموع)', '${stats['captures']}'),
            ],
          );
        },
      ),
    );
  }

  Widget _statTile(String label, String value) {
    return Card(
      child: ListTile(
        title: Text(label),
        trailing: Text(
          value,
          style: const TextStyle(
            color: kGold,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _vibration = true;
  int _aiSpeed = 1;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    GameStorage.loadSettings().then((settings) {
      if (!mounted) return;
      setState(() {
        _vibration = settings.vibration;
        _aiSpeed = settings.aiSpeed;
        _loaded = true;
      });
    });
  }

  void _save() =>
      GameStorage.saveSettings(vibration: _vibration, aiSpeed: _aiSpeed);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator(color: kGold))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                SwitchListTile(
                  title: const Text('الاهتزاز عند اللمس والهجوم'),
                  value: _vibration,
                  activeThumbColor: kGold,
                  onChanged: (v) {
                    setState(() => _vibration = v);
                    _save();
                  },
                ),
                const SizedBox(height: 16),
                const Text(
                  'سرعة لعب الذكاء الاصطناعي',
                  style: TextStyle(color: kSand, fontSize: 16),
                ),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('بطيئة')),
                    ButtonSegment(value: 1, label: Text('عادية')),
                    ButtonSegment(value: 2, label: Text('سريعة')),
                  ],
                  selected: {_aiSpeed},
                  onSelectionChanged: (s) {
                    setState(() => _aiSpeed = s.first);
                    _save();
                  },
                ),
                const SizedBox(height: 32),
                OutlinedButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('تصفير الإحصائيات'),
                  onPressed: () async {
                    await GameStorage.resetStats();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم تصفير الإحصائيات')),
                    );
                  },
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('حذف اللعبة المحفوظة'),
                  onPressed: () async {
                    await GameStorage.clearSavedGame();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم حذف اللعبة المحفوظة')),
                    );
                  },
                ),
              ],
            ),
    );
  }
}
