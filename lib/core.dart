part of 'main.dart';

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
