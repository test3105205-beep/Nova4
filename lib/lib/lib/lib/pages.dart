part of 'main.dart';

// ---------------------------------------------------------------- Gedächtnis

Future<String?> askText(BuildContext context, String title) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(d), child: const Text('Abbrechen')),
        TextButton(
            onPressed: () => Navigator.pop(d, c.text.trim()),
            child: const Text('OK')),
      ],
    ),
  );
}

class MemoryPage extends StatelessWidget {
  const MemoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Gedächtnis', style: TextStyle(letterSpacing: 2)),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final t = await askText(context, 'Nova soll sich merken …');
          if (t != null && t.isNotEmpty) core.addMemory(t);
        },
        child: const Icon(Icons.add),
      ),
      body: ListenableBuilder(
        listenable: core,
        builder: (context, _) {
          if (core.memories.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Noch nichts gespeichert.\nSag Nova „merk dir …“, dann steht es hier.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54),
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: core.memories.length,
            itemBuilder: (c, i) => Card(
              color: const Color(0xFF14152A),
              child: ListTile(
                title: Text(core.memories[i]),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => core.removeMemory(i),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- Aufgaben

class TasksPage extends StatelessWidget {
  const TasksPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Aufgaben', style: TextStyle(letterSpacing: 2)),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final t = await askText(context, 'Neue Aufgabe');
          if (t != null && t.isNotEmpty) core.addTask(t);
        },
        child: const Icon(Icons.add),
      ),
      body: ListenableBuilder(
        listenable: core,
        builder: (context, _) {
          if (core.tasks.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Keine Aufgaben.\nSag Nova „Aufgabe: …“, dann landet sie hier.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54),
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: core.tasks.length,
            itemBuilder: (c, i) {
              final done = core.tasks[i]['d'] as bool;
              return Card(
                color: const Color(0xFF14152A),
                child: ListTile(
                  leading: Checkbox(
                    value: done,
                    onChanged: (_) => core.toggleTask(i),
                  ),
                  title: Text(
                    core.tasks[i]['t'] as String,
                    style: TextStyle(
                      decoration: done ? TextDecoration.lineThrough : null,
                      color: done ? Colors.white38 : Colors.white,
                    ),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => core.removeTask(i),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- Einstellungen

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final k = TextEditingController(text: core.apiKey);
  late final m = TextEditingController(text: core.model);
  late final v = TextEditingController(text: core.voiceName);
  late double pitch = core.pitch;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Einstellungen', style: TextStyle(letterSpacing: 2)),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: k,
            obscureText: true,
            decoration: const InputDecoration(
                labelText: 'Gemini API-Key', border: OutlineInputBorder()),
            onChanged: (x) => core.prefs.setString('key', x.trim()),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: m,
            decoration: const InputDecoration(
                labelText: 'Chat-Modell', border: OutlineInputBorder()),
            onChanged: (x) => core.prefs.setString('model3', x.trim()),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: v,
            decoration: const InputDecoration(
                labelText: 'Stimme (z. B. Gacrux, Sulafat, Kore)',
                border: OutlineInputBorder()),
            onChanged: (x) => core.prefs.setString('voice_name', x.trim()),
          ),
          SwitchListTile(
            title: const Text('Nova spricht'),
            value: core.voiceOn,
            onChanged: (b) {
              setState(() => core.voiceOn = b);
              core.prefs.setBool('voice', b);
              if (!b) core.stopSpeaking();
            },
          ),
          const SizedBox(height: 8),
          Text('Handy-Stimme (Ersatz), Stimmlage: ${pitch.toStringAsFixed(2)}'),
          Slider(
            value: pitch,
            min: 0.4,
            max: 1.5,
            onChanged: (x) => setState(() => pitch = x),
            onChangeEnd: (x) => core.prefs.setDouble('pitch', x),
          ),
          const Divider(height: 32),
          ListTile(
            leading: const Icon(Icons.shield_outlined),
            title: const Text('Gesperrte Apps'),
            subtitle: Text(
                '${core.blocked.length} ausgewählt – hier schaut Nova nicht zu'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BlockedAppsPage()),
            ).then((_) => setState(() {})),
          ),
          ListTile(
            leading: const Icon(Icons.folder),
            title: const Text('Dateien verwalten'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FilesPage()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.delete_sweep),
            title: const Text('Chatverlauf löschen'),
            onTap: core.clearChat,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Gesperrte Apps

class BlockedAppsPage extends StatefulWidget {
  const BlockedAppsPage({super.key});

  @override
  State<BlockedAppsPage> createState() => _BlockedAppsPageState();
}

class _BlockedAppsPageState extends State<BlockedAppsPage> {
  List<AppInfo> apps = [];
  bool loading = true;
  bool showSystem = false;
  String filter = '';
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final l = List<AppInfo>.of(await InstalledApps.getInstalledApps(
        excludeSystemApps: !showSystem,
        excludeNonLaunchableApps: true,
        withIcon: true,
      ));
      l.sort((a, b) {
        final ba = core.blocked.contains(a.packageName) ? 0 : 1;
        final bb = core.blocked.contains(b.packageName) ? 0 : 1;
        if (ba != bb) return ba - bb;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      setState(() {
        apps = l;
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = '$e';
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = filter.toLowerCase();
    final shown = apps
        .where((a) =>
            q.isEmpty ||
            a.name.toLowerCase().contains(q) ||
            a.packageName.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: ListenableBuilder(
          listenable: core,
          builder: (c, _) => Text('Gesperrte Apps (${core.blocked.length})'),
        ),
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(
              'Bei diesen Apps hört Nova auf, zuzuschauen. Du entscheidest, welche das sind.',
              style: TextStyle(color: Colors.white60),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Suchen …',
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24)),
              ),
              onChanged: (x) => setState(() => filter = x),
            ),
          ),
          SwitchListTile(
            title: const Text('Auch Systemapps anzeigen'),
            value: showSystem,
            onChanged: (b) {
              showSystem = b;
              _load();
            },
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(error!),
                        ),
                      )
                    : ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (c, i) {
                          final a = shown[i];
                          return ListenableBuilder(
                            listenable: core,
                            builder: (c, _) => CheckboxListTile(
                              value: core.blocked.contains(a.packageName),
                              onChanged: (b) =>
                                  core.setBlocked(a.packageName, b ?? false),
                              secondary: a.icon != null
                                  ? Image.memory(a.icon!,
                                      width: 40, height: 40, gaplessPlayback: true)
                                  : const Icon(Icons.android),
                              title: Text(a.name),
                              subtitle: Text(
                                a.packageName,
                                style: const TextStyle(
                                    fontSize: 11, color: Colors.white38),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
