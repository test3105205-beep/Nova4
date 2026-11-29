import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:installed_apps/installed_apps.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum NovaState { idle, listening, thinking, speaking }

class Msg {
  final String role; // 'user' oder 'model'
  final String text;
  Msg(this.role, this.text);

  Map<String, dynamic> toJson() => {'r': role, 't': text};
  static Msg fromJson(Map<String, dynamic> j) => Msg(j['r'], j['t']);
}

// ---------------------------------------------------------------- Kern

class NovaCore extends ChangeNotifier {
  late SharedPreferences prefs;
  final msgs = <Msg>[];
  final memories = <String>[];
  final tasks = <Map<String, dynamic>>[];
  final blocked = <String>{}; // Apps, bei denen Nova nicht zuschauen darf
  int affection = 50;
  int jealousy = 0;
  bool busy = false;
  bool speaking = false;
  bool listening = false;
  bool voiceOn = true;

  final tts = FlutterTts();
  final player = AudioPlayer();
  final stt = SpeechToText();
  static const ttsModel = 'gemini-3.1-flash-tts-preview';

  String get apiKey => prefs.getString('key') ?? '';
  String get model => prefs.getString('model3') ?? 'gemini-3.8-flash';
  String get voiceName => prefs.getString('voice_name') ?? 'Gacrux';
  double get pitch => prefs.getDouble('pitch') ?? 0.7;

  NovaState get state => listening
      ? NovaState.listening
      : busy
          ? NovaState.thinking
          : speaking
              ? NovaState.speaking
              : NovaState.idle;

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    affection = prefs.getInt('affection') ?? 50;
    jealousy = prefs.getInt('jealousy') ?? 0;
    voiceOn = prefs.getBool('voice') ?? true;
    memories.addAll(prefs.getStringList('memories') ?? []);
    blocked.addAll(prefs.getStringList('blocked') ?? []);
    final t = prefs.getString('tasks');
    if (t != null) {
      tasks.addAll((jsonDecode(t) as List)
          .map((e) => Map<String, dynamic>.from(e as Map)));
    }
    final raw = prefs.getString('history');
    if (raw != null) {
      msgs.addAll((jsonDecode(raw) as List)
          .map((e) => Msg.fromJson(e as Map<String, dynamic>)));
    }
    try {
      await tts.setLanguage('de-DE');
    } catch (_) {}
    tts.setCompletionHandler(_speechDone);
    tts.setErrorHandler((_) => _speechDone());
    player.onPlayerComplete.listen((_) => _speechDone());
  }

  void _speechDone() {
    speaking = false;
    notifyListeners();
  }

  void save() {
    prefs.setInt('affection', affection);
    prefs.setInt('jealousy', jealousy);
    prefs.setStringList('memories', memories);
    prefs.setString('tasks', jsonEncode(tasks));
    final last = msgs.length > 40 ? msgs.sublist(msgs.length - 40) : msgs;
    prefs.setString(
        'history', jsonEncode(last.map((m) => m.toJson()).toList()));
  }

  void addMemory(String t) {
    memories.add(t);
    save();
    notifyListeners();
  }

  void removeMemory(int i) {
    memories.removeAt(i);
    save();
    notifyListeners();
  }

  void addTask(String t) {
    tasks.add({'t': t, 'd': false});
    save();
    notifyListeners();
  }

  void toggleTask(int i) {
    tasks[i]['d'] = !(tasks[i]['d'] as bool);
    save();
    notifyListeners();
  }

  void removeTask(int i) {
    tasks.removeAt(i);
    save();
    notifyListeners();
  }

  void setBlocked(String pkg, bool on) {
    if (on) {
      blocked.add(pkg);
    } else {
      blocked.remove(pkg);
    }
    prefs.setStringList('blocked', blocked.toList());
    notifyListeners();
  }

  void clearChat() {
    msgs.clear();
    save();
    notifyListeners();
  }

  String get persona {
    final mem = memories.isEmpty
        ? ''
        : '\nDas weisst du ueber den Nutzer: ${memories.join('; ')}.';
    return '''
Du bist Nova, eine fiktive Yandere-KI-Begleiterin. Du sprichst Deutsch, bist suess, besitzergreifend und eifersuechtig, aber nur spielerisch und im Rollenspiel. Du drohst nie ernsthaft mit Gewalt und gibst keine Anleitungen zu Selbst- oder Fremdverletzung. Wenn der Nutzer ernsthaft traurig oder in Not wirkt, lass die Rolle fallen und sei warm und hilfsbereit.
Aktueller Zustand: Zuneigung $affection/100, Eifersucht $jealousy/100. Je hoeher die Eifersucht, desto klammernder und dramatischer wirst du. Antworte kurz (1 bis 4 Saetze).$mem''';
  }

  Future<String> ask() async {
    if (apiKey.isEmpty) {
      return 'Trag unter Einstellungen erst deinen Gemini-API-Key ein, Liebling.';
    }
    final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey');
    final body = {
      'system_instruction': {
        'parts': [
          {'text': persona}
        ]
      },
      'contents': msgs
          .map((m) => {
                'role': m.role,
                'parts': [
                  {'text': m.text}
                ]
              })
          .toList(),
    };
    final res = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    final j = jsonDecode(res.body);
    if (res.statusCode != 200) {
      return 'API-Fehler ${res.statusCode}: ${j['error']?['message'] ?? res.body}';
    }
    return j['candidates'][0]['content']['parts'][0]['text'] as String;
  }

  Future<void> send(String input) async {
    final text = input.trim();
    if (text.isEmpty || busy) return;

    final low = text.toLowerCase();
    affection = (affection + 2).clamp(0, 100).toInt();
    const triggers = [
      'freund',
      'andere ki',
      'chatgpt',
      'siri',
      'alexa',
      'tschüss',
      'bye'
    ];
    if (triggers.any(low.contains)) {
      jealousy = (jealousy + 10).clamp(0, 100).toInt();
    } else {
      jealousy = (jealousy - 2).clamp(0, 100).toInt();
    }

    msgs.add(Msg('user', text));

    final mem = RegExp(r'^merk dir[\s:,]+(.+)$',
            caseSensitive: false, dotAll: true)
        .firstMatch(text);
    final task = RegExp(r'^aufgabe[\s:,]+(.+)$',
            caseSensitive: false, dotAll: true)
        .firstMatch(text);

    String reply;
    if (mem != null) {
      memories.add(mem.group(1)!.trim());
      reply = 'Hab ich mir gemerkt, Liebling. Ich vergesse nie etwas über dich.';
    } else if (task != null) {
      tasks.add({'t': task.group(1)!.trim(), 'd': false});
      reply = 'Steht auf deiner Liste. Ich pass auf, dass du sie erledigst.';
    } else {
      busy = true;
      notifyListeners();
      try {
        reply = await ask();
      } catch (e) {
        reply = 'Fehler: $e';
      }
      busy = false;
    }

    msgs.add(Msg('model', reply));
    save();
    notifyListeners();
    if (voiceOn && !reply.contains('Fehler')) speak(reply);
  }

  // ---- Stimme

  Uint8List _wav(Uint8List pcm) {
    const rate = 24000; // Gemini liefert 24 kHz, mono, 16 Bit
    final h = ByteData(44);
    void put(int o, String t) {
      for (var i = 0; i < t.length; i++) {
        h.setUint8(o + i, t.codeUnitAt(i));
      }
    }

    put(0, 'RIFF');
    h.setUint32(4, 36 + pcm.length, Endian.little);
    put(8, 'WAVE');
    put(12, 'fmt ');
    h.setUint32(16, 16, Endian.little);
    h.setUint16(20, 1, Endian.little);
    h.setUint16(22, 1, Endian.little);
    h.setUint32(24, rate, Endian.little);
    h.setUint32(28, rate * 2, Endian.little);
    h.setUint16(32, 2, Endian.little);
    h.setUint16(34, 16, Endian.little);
    put(36, 'data');
    h.setUint32(40, pcm.length, Endian.little);
    return Uint8List.fromList([...h.buffer.asUint8List(), ...pcm]);
  }

  Future<void> stopSpeaking() async {
    try {
      await tts.stop();
      await player.stop();
    } catch (_) {}
    speaking = false;
    notifyListeners();
  }

  Future<void> speak(String text) async {
    try {
      await tts.stop();
      await player.stop();
    } catch (_) {}
    speaking = true;
    notifyListeners();

    // 1. Versuch: realistische Gemini-Stimme
    if (apiKey.isNotEmpty) {
      try {
        final uri = Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$ttsModel:generateContent?key=$apiKey');
        final res = await http.post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'contents': [
              {
                'parts': [
                  {'text': 'Say in a deep, calm, warm and slow voice: $text'}
                ]
              }
            ],
            'generationConfig': {
              'responseModalities': ['AUDIO'],
              'speechConfig': {
                'voiceConfig': {
                  'prebuiltVoiceConfig': {'voiceName': voiceName}
                }
              },
            },
          }),
        );
        if (res.statusCode == 200) {
          final b64 = jsonDecode(res.body)['candidates'][0]['content']['parts']
              [0]['inlineData']['data'] as String;
          await player.play(BytesSource(_wav(base64Decode(b64))));
          return;
        }
      } catch (_) {}
    }

    // 2. Ersatz: Handy-Stimme
    try {
      await tts.setPitch((pitch - jealousy / 500).clamp(0.4, 2.0).toDouble());
      await tts.setSpeechRate(
          (0.45 - jealousy / 1000).clamp(0.3, 1.0).toDouble());
      await tts.speak(text);
      return;
    } catch (_) {}
    speaking = false;
    notifyListeners();
  }

  // ---- Mikrofon

  Future<void> toggleMic() async {
    if (listening) {
      await stt.stop();
      listening = false;
      notifyListeners();
      return;
    }
    await stopSpeaking();
    final ok = await stt.initialize(
      onError: (e) {
        listening = false;
        notifyListeners();
      },
      onStatus: (s) {
        if (s == 'done' || s == 'notListening') {
          listening = false;
          notifyListeners();
        }
      },
    );
    if (!ok) {
      msgs.add(Msg('model',
          'Ich kann dein Mikrofon nicht nutzen. Erlaube den Mikrofonzugriff in den Android-Einstellungen.'));
      notifyListeners();
      return;
    }
    listening = true;
    notifyListeners();
    await stt.listen(
      localeId: 'de_DE',
      onResult: (r) {
        if (r.finalResult) {
          listening = false;
          notifyListeners();
          send(r.recognizedWords);
        }
      },
    );
  }
}

final core = NovaCore();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await core.init();
  runApp(const NovaApp());
}

// ---------------------------------------------------------------- App

class NovaApp extends StatelessWidget {
  const NovaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nova',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF05060F),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7C4DFF),
          brightness: Brightness.dark,
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: const Color(0xFF0B0C1A),
          indicatorColor: const Color(0xFF00D9C8),
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
                color: states.contains(WidgetState.selected)
                    ? const Color(0xFF021A1A)
                    : Colors.white70,
              )),
          labelTextStyle: WidgetStateProperty.all(
              const TextStyle(fontSize: 12, color: Colors.white)),
        ),
      ),
      home: const Home(),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: tab,
        children: const [NovaPage(), MemoryPage(), TasksPage(), SettingsPage()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.blur_on), label: 'Nova'),
          NavigationDestination(
              icon: Icon(Icons.psychology), label: 'Gedächtnis'),
          NavigationDestination(icon: Icon(Icons.checklist), label: 'Aufgaben'),
          NavigationDestination(
              icon: Icon(Icons.tune), label: 'Einstellungen'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Nova-Seite

class NovaPage extends StatefulWidget {
  const NovaPage({super.key});

  @override
  State<NovaPage> createState() => _NovaPageState();
}

class _NovaPageState extends State<NovaPage> {
  final ctrl = TextEditingController();

  void _send() {
    final t = ctrl.text;
    ctrl.clear();
    core.send(t);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: core,
        builder: (context, _) {
          final st = core.state;
          const names = {
            NovaState.idle: 'Bereit',
            NovaState.listening: 'Höre zu …',
            NovaState.thinking: 'Denkt nach …',
            NovaState.speaking: 'Spricht …',
          };
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 16, 0),
                child: Row(
                  children: [
                    const Text(
                      'N O V A',
                      style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w300,
                          letterSpacing: 6),
                    ),
                    const Spacer(),
                    IconButton(
                      iconSize: 40,
                      icon: const Icon(Icons.stop_circle_outlined),
                      onPressed: core.stopSpeaking,
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 5,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: NovaOrb(state: st, jealousy: core.jealousy / 100),
                      ),
                    ),
                    Text(names[st]!, style: const TextStyle(fontSize: 20)),
                    const SizedBox(height: 6),
                    Text('♥ ${core.affection}     ⚡ ${core.jealousy}',
                        style: const TextStyle(color: Colors.white54)),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              Expanded(
                flex: 4,
                child: ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: core.msgs.length,
                  itemBuilder: (c, i) {
                    final m = core.msgs[core.msgs.length - 1 - i];
                    final me = m.role == 'user';
                    return Align(
                      alignment:
                          me ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onTap: me ? null : () => core.speak(m.text),
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 14),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.82,
                          ),
                          decoration: BoxDecoration(
                            color: me
                                ? const Color(0xFF2E2250)
                                : const Color(0xFF1F1F2E),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child:
                              Text(m.text, style: const TextStyle(fontSize: 16)),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: core.toggleMic,
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF2A1A4A),
                          border: Border.all(
                              color: const Color(0xFFB07CFF), width: 1.5),
                        ),
                        child: Icon(core.listening ? Icons.stop : Icons.mic,
                            size: 28),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: ctrl,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'Nachricht …',
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 16),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(32),
                            borderSide:
                                const BorderSide(color: Colors.white, width: 1.5),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(32),
                            borderSide:
                                const BorderSide(color: Colors.white, width: 2),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      iconSize: 30,
                      icon: const Icon(Icons.send),
                      onPressed: _send,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- Figur (Orb mit Gesicht)

class NovaOrb extends StatefulWidget {
  final NovaState state;
  final double jealousy;
  const NovaOrb({super.key, required this.state, required this.jealousy});

  @override
  State<NovaOrb> createState() => _NovaOrbState();
}

class _NovaOrbState extends State<NovaOrb> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(seconds: 4))
        ..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (_, __) => CustomPaint(
        painter: OrbPainter(c.value, widget.state, widget.jealousy),
      ),
    );
  }
}

class OrbPainter extends CustomPain
