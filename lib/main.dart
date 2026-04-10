import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'dart:async';
import 'dart:math';
import 'dart:convert';
import 'package:http/http.dart' as http;

List<Map<String, dynamic>> allQuestions = [];

Future<void> loadQuestions() async {
  final jsonString = await rootBundle.loadString('assets/questions.json');
  final List<dynamic> data = json.decode(jsonString);
  allQuestions = data.cast<Map<String, dynamic>>();
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadQuestions();
  runApp(const MyApp());
}

// ---------------------------------------------------------------------------
// Score service – persists via local Flask server, falls back to in-memory
// ---------------------------------------------------------------------------
const String _serverUrl = 'http://localhost:8765';

Future<List<Map<String, dynamic>>> fetchScores() async {
  try {
    final res = await http.get(Uri.parse('$_serverUrl/scores')).timeout(const Duration(seconds: 3));
    if (res.statusCode == 200) {
      final List<dynamic> data = json.decode(res.body);
      return data.cast<Map<String, dynamic>>();
    }
  } catch (_) {}
  return _memoryScores;
}

Future<void> submitScore(String name, int score) async {
  _memoryScores.add({'name': name, 'score': score});
  _memoryScores.sort((a, b) => b['score'].compareTo(a['score']));
  try {
    await http.post(
      Uri.parse('$_serverUrl/scores'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({'name': name, 'score': score}),
    ).timeout(const Duration(seconds: 3));
  } catch (_) {}
}

final List<Map<String, dynamic>> _memoryScores = [];


// ---------------------------------------------------------------------------
// App
// ---------------------------------------------------------------------------
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Quiz of the Week',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6C63FF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const WelcomeScreen(),
    );
  }
}

// ---------------------------------------------------------------------------
// Welcome Screen
// ---------------------------------------------------------------------------
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _GradientBg(
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.quiz_rounded, size: 80, color: Color(0xFF6C63FF)),
                const SizedBox(height: 20),
                const Text('Quiz of the Week',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 1.2)),
                const SizedBox(height: 8),
                Text('${allQuestions.length} questions — 10 random each round',
                    style: TextStyle(fontSize: 13, color: Colors.white.withOpacity(0.5))),
                const SizedBox(height: 50),
                _MenuButton(
                  icon: Icons.play_arrow_rounded,
                  label: 'Play',
                  color: const Color(0xFF6C63FF),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NameEntryScreen())),
                ),
                const SizedBox(height: 16),
                _MenuButton(
                  icon: Icons.leaderboard_rounded,
                  label: 'Scoreboard',
                  color: const Color(0xFF0F3460),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScoreBoardScreen())),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Name Entry Screen
// ---------------------------------------------------------------------------
class NameEntryScreen extends StatefulWidget {
  const NameEntryScreen({super.key});

  @override
  State<NameEntryScreen> createState() => _NameEntryScreenState();
}

class _NameEntryScreenState extends State<NameEntryScreen> {
  final TextEditingController _ctrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _GradientBg(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.person_rounded, size: 60, color: Color(0xFF6C63FF)),
                  const SizedBox(height: 20),
                  const Text("What's your name?",
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white)),
                  const SizedBox(height: 30),
                  TextField(
                    controller: _ctrl,
                    style: const TextStyle(color: Colors.white, fontSize: 18),
                    textAlign: TextAlign.center,
                    decoration: InputDecoration(
                      hintText: 'Enter your name',
                      hintStyle: TextStyle(color: Colors.white.withOpacity(0.4)),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.08),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(color: Color(0xFF6C63FF), width: 2)),
                    ),
                    onSubmitted: (_) => _go(context),
                  ),
                  const SizedBox(height: 30),
                  _MenuButton(icon: Icons.arrow_forward_rounded, label: "Let's Go!", color: const Color(0xFF6C63FF), onTap: () => _go(context)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _go(BuildContext context) {
    final name = _ctrl.text.trim();
    if (name.isNotEmpty) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => QuizPage(playerName: name)));
    }
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }
}

// ---------------------------------------------------------------------------
// Quiz Page
// ---------------------------------------------------------------------------
class QuizPage extends StatefulWidget {
  final String playerName;
  const QuizPage({super.key, required this.playerName});

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> with SingleTickerProviderStateMixin {
  late List<Map<String, dynamic>> _questions;
  int _currentIndex = 0;
  int _score = 0;
  Timer? _timer;
  int _timerSeconds = 15;
  String? _selectedAnswer;
  bool _answered = false;
  late AnimationController _timerController;

  static const int _totalQ = 10;
  static const int _qTime = 15;

  @override
  void initState() {
    super.initState();
    final shuffled = List<Map<String, dynamic>>.from(allQuestions)..shuffle(Random());
    _questions = shuffled.take(_totalQ).toList();
    _timerController = AnimationController(vsync: this, duration: Duration(seconds: _qTime))..forward();
    _startTimer();
  }

  void _startTimer() {
    _timerSeconds = _qTime;
    _timerController.reset();
    _timerController.forward();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {
        if (_timerSeconds > 0) { _timerSeconds--; } else { _timeUp(); }
      });
    });
  }

  void _timeUp() {
    if (!_answered) {
      setState(() => _answered = true);
      _timer?.cancel();
      Future.delayed(const Duration(milliseconds: 800), _next);
    }
  }

  void _select(String key) {
    if (_answered) return;
    _timer?.cancel();
    setState(() {
      _selectedAnswer = key;
      _answered = true;
      if (_questions[_currentIndex]['correct_answer'] == key) _score++;
    });
    Future.delayed(const Duration(milliseconds: 1200), _next);
  }

  void _next() {
    if (!mounted) return;
    if (_currentIndex < _questions.length - 1) {
      setState(() { _currentIndex++; _selectedAnswer = null; _answered = false; });
      _startTimer();
    } else {
      submitScore(widget.playerName, _score);
      Navigator.pushReplacement(context, MaterialPageRoute(
        builder: (_) => ResultScreen(playerName: widget.playerName, score: _score, total: _totalQ),
      ));
    }
  }

  Color _btnColor(String key) {
    if (!_answered) return const Color(0xFF1E2A4A);
    if (key == _questions[_currentIndex]['correct_answer']) return const Color(0xFF2D6A4F);
    if (key == _selectedAnswer) return const Color(0xFF9B2226);
    return const Color(0xFF1E2A4A);
  }

  Color _btnBorder(String key) {
    if (!_answered) return const Color(0xFF6C63FF).withOpacity(0.35);
    if (key == _questions[_currentIndex]['correct_answer']) return const Color(0xFF52B788);
    if (key == _selectedAnswer) return const Color(0xFFE63946);
    return Colors.transparent;
  }

  @override
  void dispose() { _timer?.cancel(); _timerController.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final q = _questions[_currentIndex];
    final options = q['options'] as Map<String, dynamic>;
    final timerColor = _timerSeconds > 5 ? const Color(0xFF6C63FF) : const Color(0xFFE63946);

    return Scaffold(
      body: _GradientBg(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Q ${_currentIndex + 1} / $_totalQ', style: const TextStyle(color: Colors.white60, fontSize: 14)),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6C63FF).withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF6C63FF).withOpacity(0.4)),
                      ),
                      child: Row(children: [
                        const Icon(Icons.star_rounded, color: Color(0xFFFFD700), size: 16),
                        const SizedBox(width: 4),
                        Text('$_score', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ]),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (_currentIndex + 1) / _totalQ,
                    backgroundColor: Colors.white12,
                    valueColor: const AlwaysStoppedAnimation(Color(0xFF6C63FF)),
                    minHeight: 6,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF6C63FF).withOpacity(0.3)),
                ),
                child: Text(q['type'] as String, style: const TextStyle(color: Color(0xFFB39DDB), fontSize: 12)),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Center(
                    child: Text(q['question'] as String,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white, height: 1.4),
                        textAlign: TextAlign.center),
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: _timerController,
                builder: (_, __) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(children: [
                    Text('$_timerSeconds',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: timerColor)),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: 1 - _timerController.value,
                        backgroundColor: Colors.white12,
                        valueColor: AlwaysStoppedAnimation(timerColor),
                        minHeight: 6,
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: GridView.count(
                  shrinkWrap: true,
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.4,
                  physics: const NeverScrollableScrollPhysics(),
                  children: options.entries.map((e) {
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      decoration: BoxDecoration(
                        color: _btnColor(e.key),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _btnBorder(e.key), width: 2),
                      ),
                      child: InkWell(
                        onTap: () => _select(e.key),
                        borderRadius: BorderRadius.circular(14),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(e.value as String,
                                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                                textAlign: TextAlign.center),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Result Screen
// ---------------------------------------------------------------------------
class ResultScreen extends StatelessWidget {
  final String playerName;
  final int score;
  final int total;
  const ResultScreen({super.key, required this.playerName, required this.score, required this.total});

  String get _message {
    final p = score / total;
    if (p == 1.0) return 'Perfect score! 🏆';
    if (p >= 0.8) return 'Excellent work! 🎉';
    if (p >= 0.6) return 'Well done! 👍';
    if (p >= 0.4) return 'Good effort! 💪';
    return 'Keep practising! 📚';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _GradientBg(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(playerName, style: const TextStyle(fontSize: 22, color: Colors.white70)),
                const SizedBox(height: 12),
                Text('$score / $total',
                    style: const TextStyle(fontSize: 64, fontWeight: FontWeight.bold, color: Color(0xFF6C63FF))),
                const SizedBox(height: 8),
                Text(_message, style: const TextStyle(fontSize: 20, color: Colors.white)),
                const SizedBox(height: 40),
                _MenuButton(
                  icon: Icons.replay_rounded, label: 'Play Again', color: const Color(0xFF6C63FF),
                  onTap: () => Navigator.pushAndRemoveUntil(
                      context, MaterialPageRoute(builder: (_) => const NameEntryScreen()), (r) => false),
                ),
                const SizedBox(height: 16),
                _MenuButton(
                  icon: Icons.leaderboard_rounded, label: 'Scoreboard', color: const Color(0xFF0F3460),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScoreBoardScreen())),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Scoreboard Screen
// ---------------------------------------------------------------------------
class ScoreBoardScreen extends StatefulWidget {
  const ScoreBoardScreen({super.key});

  @override
  State<ScoreBoardScreen> createState() => _ScoreBoardScreenState();
}

class _ScoreBoardScreenState extends State<ScoreBoardScreen> {
  List<Map<String, dynamic>> _scores = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final scores = await fetchScores();
    setState(() { _scores = scores; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _GradientBg(
        child: SafeArea(
          child: Column(children: [
            const SizedBox(height: 20),
            const Icon(Icons.leaderboard_rounded, size: 50, color: Color(0xFFFFD700)),
            const SizedBox(height: 10),
            const Text('Scoreboard', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 20),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFF6C63FF)))
                  : _scores.isEmpty
                      ? Center(child: Text('No scores yet.\nPlay a game to get on the board!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 16)))
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          itemCount: _scores.length,
                          itemBuilder: (ctx, i) {
                            final e = _scores[i];
                            final medal = i == 0 ? '🥇' : i == 1 ? '🥈' : i == 2 ? '🥉' : '${i + 1}.';
                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.06),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.white.withOpacity(0.1)),
                              ),
                              child: Row(children: [
                                Text(medal, style: const TextStyle(fontSize: 22)),
                                const SizedBox(width: 14),
                                Expanded(child: Text(e['name'] as String,
                                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600))),
                                Text('${e['score']} / 10',
                                    style: const TextStyle(color: Color(0xFF6C63FF), fontSize: 16, fontWeight: FontWeight.bold)),
                              ]),
                            );
                          },
                        ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: _MenuButton(
                icon: Icons.home_rounded, label: 'Home', color: const Color(0xFF6C63FF),
                onTap: () => Navigator.pushAndRemoveUntil(
                    context, MaterialPageRoute(builder: (_) => const WelcomeScreen()), (r) => false),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared widgets
// ---------------------------------------------------------------------------
class _GradientBg extends StatelessWidget {
  final Widget child;
  const _GradientBg({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)],
        ),
      ),
      child: child,
    );
  }
}

class _MenuButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _MenuButton({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220, height: 56,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 4,
        ),
      ),
    );
  }
}
