import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const NovaApp());

class NovaApp extends StatelessWidget {
  const NovaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nova',
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.pinkAccent,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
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
        children: const [ChatPage(), FilesPage()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.favorite), label: 'Nova'),
          NavigationDestination(icon: Icon(Icons.folder), label: 'Dateien'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Chat

class Msg {
  final String role; // 'user' oder 'model'
  final String text;
  Msg(this.role, this.text);

  Map<String, dynamic> toJson() => {'r': role, 't': text};
  static Msg fromJson(Map<String, dynamic> j) => Msg(j['r'], j['t']);
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final msgs = <Msg>[];
  final ctrl = TextEditingController();
  final scroll = ScrollController();
  late SharedPreferences prefs;
  int affection = 50;
  int jealousy = 0;
  bool busy = false;
  bool voiceOn = true;
  final tts = FlutterTts();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    prefs = await SharedPreferences.getInstance();
    affection = prefs.getInt('affection') ?? 50;
    jealousy = prefs.getInt('jealousy') ?? 0;
    voiceOn = prefs.getBool('voice') ?? true;
    try {
      await tts.setLanguage('de-DE');
    } catch (_) {}
    final raw = prefs.getString('history');
    if (raw != null) {
      msgs.addAll((jsonDecode(raw) as List)
          .map((e) => Msg.fromJson(e as Map<String, dynamic>)));
    }
    setState(() {});
  }

  Future<void> _speak(String text) async {
    try {
      await tts.stop();
      final base = prefs.getDouble('pitch') ?? 0.7;
      await tts.setPitch((base - jealousy / 500).clamp(0.4, 2.0).toDouble());
      await tts.setSpeechRate(
          (0.45 - jealousy / 1000).clamp(0.3, 1.0).toDouble());
      await tts.speak(text);
    } catch (_) {}
  }

  void _save() {
    prefs.setInt('affection', affection);
    prefs.setInt('jealousy', jealousy);
    final last = msgs.length > 40 ? msgs.sublist(msgs.length - 40) : msgs;
    prefs.setString(
        'history', jsonEncode(last.map((m) => m.toJson()).toList()));
  }

  String get persona => '''
Du bist Nova, eine fiktive Yandere-KI-Begleiterin. Du sprichst Deutsch, bist suess, besitzergreifend und eifersuechtig, aber nur spielerisch und im Rollenspiel. Du drohst nie ernsthaft mit Gewalt und gibst keine Anleitungen zu Selbst- oder Fremdverletzung. Wenn der Nutzer ernsthaft traurig oder in Not wirkt, lass die Rolle fallen und sei warm und hilfsbereit.
Aktueller Zustand: Zuneigung $affection/100, Eifersucht $jealousy/100. Je hoeher die Eifersucht, desto klammernder und dramatischer wirst du. Antworte kurz (1 bis 4 Saetze).''';

  Future<String> _ask() async {
    final key = prefs.getString('key') ?? '';
    final model = prefs.getString('model3') ?? 'gemini-3.8-flash';
    if (key.isEmpty) {
      return 'Trag oben rechts erst deinen Gemini-API-Key ein, Liebling.';
    }
    final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$key');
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

  Future<void> _send() async {
    final text = ctrl.text.trim();
    if (text.isEmpty || busy) return;
    ctrl.clear();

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

    setState(() {
      msgs.add(Msg('user', text));
      busy = true;
    });
    _down();

    String reply;
    try {
      reply = await _ask();
    } catch (e) {
      reply = 'Fehler: $e';
    }
    setState(() {
      msgs.add(Msg('model', reply));
      busy = false;
    });
    if (voiceOn && !reply.contains('Fehler')) _speak(reply);
    _save();
    _down();
  }

  void _down() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) {
        scroll.jumpTo(scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _settings() async {
    final k = TextEditingController(text: prefs.getString('key') ?? '');
    final m = TextEditingController(
        text: prefs.getString('model3') ?? 'gemini-3.8-flash');
    double p = prefs.getDouble('pitch') ?? 0.7;
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Einstellungen'),
        content: StatefulBuilder(
          builder: (c2, set) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: k,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Gemini API-Key'),
            ),
            TextField(
              controller: m,
              decoration: const InputDecoration(labelText: 'Modell'),
            ),
            const SizedBox(height: 12),
            Text('Stimmlage: ${p.toStringAsFixed(2)} (tiefer = links)'),
            Slider(
              value: p,
              min: 0.4,
              max: 1.5,
              onChanged: (v) => set(() => p = v),
            ),
          ],
        )),
        actions: [
          TextButton(
            onPressed: () {
              prefs.setString('key', k.text.trim());
              prefs.setString('model3', m.text.trim());
              prefs.setDouble('pitch', p);
              Navigator.pop(c);
            },
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Nova   ♥ $affection   ⚡ $jealousy'),
        actions: [
          IconButton(
            icon: Icon(voiceOn ? Icons.volume_up : Icons.volume_off),
            onPressed: () {
              setState(() => voiceOn = !voiceOn);
              prefs.setBool('voice', voiceOn);
              if (!voiceOn) tts.stop();
            },
          ),
          IconButton(icon: const Icon(Icons.settings), onPressed: _settings),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: scroll,
              padding: const EdgeInsets.all(12),
              itemCount: msgs.length,
              itemBuilder: (c, i) {
                final m = msgs[i];
                final me = m.role == 'user';
                return Align(
                  alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(10),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.8,
                    ),
                    decoration: BoxDecoration(
                      color: me ? Colors.pink.shade900 : Colors.grey.shade800,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: GestureDetector(
                      onTap: me ? null : () => _speak(m.text),
                      child: Text(m.text),
                    ),
                  ),
                );
              },
            ),
          ),
          if (busy) const LinearProgressIndicator(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Schreib Nova...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.send), onPressed: _send),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Dateien

class FilesPage extends StatefulWidget {
  const FilesPage({super.key});

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  static const root = '/storage/emulated/0';
  Directory dir = Directory(root);
  List<FileSystemEntity> items = [];
  String? error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final s = await Permission.manageExternalStorage.request();
    if (!s.isGranted) {
      setState(() => error =
          'Kein Dateizugriff. Erlaube "Alle Dateien verwalten" in den Android-Einstellungen.');
      return;
    }
    _load(dir);
  }

  void _load(Directory d) {
    try {
      final l = d.listSync()
        ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
      setState(() {
        dir = d;
        items = l;
        error = null;
      });
    } catch (e) {
      setState(() => error = '$e');
    }
  }

  Future<void> _delete(FileSystemEntity e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Wirklich löschen?'),
        content: Text(e.path.split('/').last),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Nein')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Ja')),
        ],
      ),
    );
    if (ok == true) {
      try {
        await e.delete(recursive: true);
      } catch (_) {}
      _load(dir);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(dir.path, style: const TextStyle(fontSize: 14)),
        leading: dir.path == root
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_upward),
                onPressed: () => _load(dir.parent),
              ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _start),
        ],
      ),
      body: error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(error!),
              ),
            )
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (c, i) {
                final e = items[i];
                final isDir = e is Directory;
                return ListTile(
                  leading: Icon(isDir ? Icons.folder : Icons.insert_drive_file),
                  title: Text(e.path.split('/').last),
                  onTap: isDir ? () => _load(e) : null,
                  onLongPress: () => _delete(e),
                );
              },
            ),
    );
  }
}
