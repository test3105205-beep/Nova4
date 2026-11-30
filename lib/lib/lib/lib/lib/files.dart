part of 'main.dart';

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
