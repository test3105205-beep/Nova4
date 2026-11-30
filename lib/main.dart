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

part 'core.dart';
part 'orb.dart';
part 'pages.dart';
part 'files.dart';

enum NovaState { idle, listening, thinking, speaking }

class Msg {
  final String role; // 'user' oder 'model'
  final String text;
  Msg(this.role, this.text);

  Map<String, dynamic> toJson() => {'r': role, 't': text};
  static Msg fromJson(Map<String, dynamic> j) => Msg(j['r'], j['t']);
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
