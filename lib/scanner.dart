import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dialogs.dart' show vault, explain;
import 'extract.dart';
import 'style.dart';
import 'youtube.dart';

Future<void> geminiSettings(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _GeminiSettings());

class _GeminiSettings extends StatefulWidget {
  const _GeminiSettings();
  @override
  State<_GeminiSettings> createState() => _GeminiState();
}

class _GeminiState extends State<_GeminiSettings> {
  final keyInput = TextEditingController();
  bool saved = false, hidden = true, busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    check();
  }

  Future<void> check() async {
    try {
      final value = await vault.read(key: geminiKey);
      if (mounted) setState(() => saved = value?.isNotEmpty == true);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Unable to access secure storage. Check site permissions.',
        );
      }
    }
  }

  @override
  void dispose() {
    keyInput.dispose();
    super.dispose();
  }

  Future<void> change(bool remove) async {
    setState(() => busy = true);
    try {
      if (remove) {
        await vault.delete(key: geminiKey);
      } else {
        await vault.write(key: geminiKey, value: keyInput.text.trim());
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Could not update this device’s key.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    insetPadding: const EdgeInsets.all(16),
    title: const Text('Gemini API key'),
    content: SizedBox(
      width: 420,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            saved
                ? 'Saved on this device. Enter a new key to replace it.'
                : 'Use a Gemini API key for book and college scans. The key is stored on this device and excluded from sync and backups.',
            style: type(14, color: context.muted),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: keyInput,
            autocorrect: false,
            enableSuggestions: false,
            obscureText: hidden,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Gemini API key',
              suffixIcon: IconButton(
                tooltip: hidden ? 'Show key' : 'Hide key',
                onPressed: () => setState(() => hidden = !hidden),
                icon: Icon(
                  hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Google AI Studio'),
            onPressed: () async {
              try {
                if (await launchUrl(
                  Uri.parse('https://aistudio.google.com/apikey'),
                  mode: LaunchMode.externalApplication,
                )) {
                  return;
                }
              } catch (_) {}
              if (mounted) {
                setState(
                  () => error =
                      'Visit aistudio.google.com/apikey to create a key.',
                );
              }
            },
          ),
          if (saved)
            TextButton(
              onPressed: busy ? null : () => change(true),
              child: const Text('Remove Gemini key'),
            ),
          if (error != null) Text(error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: busy || keyInput.text.trim().isEmpty
            ? null
            : () => change(false),
        child: const Text('Save key'),
      ),
    ],
  );
}

typedef ScanResult<T> = ({List<ScanPage> photos, List<List<T>> pages});
typedef PagesResult = ScanResult<Line>;
Future<void> previewPage(BuildContext context, ScanPage page, int index) =>
    showDialog<void>(
      context: context,
      builder: (c) => Dialog.fullscreen(
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: 18),
                  Text('Photo $index', style: type(18)),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(c),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Expanded(
                child: InteractiveViewer(
                  maxScale: 8,
                  child: Center(
                    child: Image.memory(page.bytes, fit: BoxFit.contain),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

class Scanner<T> extends StatefulWidget {
  final String name;
  final Future<List<T>> Function(Gemini, ScanPage) extract;
  final bool college;
  const Scanner(this.name, this.extract, {this.college = false, super.key});
  @override
  State<Scanner<T>> createState() => _ScannerState<T>();
}

class _ScannerState<T> extends State<Scanner<T>> {
  final photos = <ScanPage>[];
  final results = <ScanPage, List<T>>{};
  final picker = ImagePicker();
  bool picking = false;
  http.Client? active;
  String? error, status;
  bool get busy => active != null || picking;
  @override
  void dispose() {
    active?.close();
    super.dispose();
  }

  Future<void> pick(bool camera) async {
    setState(() {
      picking = true;
      error = null;
    });
    try {
      final files = <XFile>[];
      if (camera) {
        final f = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 2400,
          maxHeight: 3000,
          imageQuality: 92,
          requestFullMetadata: false,
        );
        if (f != null) files.add(f);
      } else {
        files.addAll(
          await picker.pickMultiImage(
            maxWidth: 2400,
            maxHeight: 3000,
            imageQuality: 92,
            requestFullMetadata: false,
          ),
        );
      }
      for (final f in files) {
        if (!mounted) return;
        final page = ScanPage(await f.readAsBytes());
        if (!mounted) return;
        setState(() => photos.add(page));
      }
    } on Problem catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Could not open the image. Check camera access or choose a JPEG or PNG.',
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> run() async {
    final client = http.Client();
    setState(() {
      active = client;
      error = null;
    });
    int index = 0;
    try {
      final key = await vault.read(key: geminiKey);
      if (key == null || key.trim().isEmpty) {
        throw const Problem(
          'Add your Gemini API key using the key icon above.',
        );
      }
      final api = Gemini(client, key);
      for (final page in photos.toList()) {
        if (!mounted || active != client) return;
        index++;
        setState(() => status = 'Reading photo $index of ${photos.length}…');
        if (results.containsKey(page)) continue;
        final parsed = await widget.extract(api, page);
        if (!mounted || active != client) return;
        results[page] = parsed;
      }
      if (mounted && active == client) {
        Navigator.pop<ScanResult<T>>(context, (
          photos: [...photos],
          pages: [for (final p in photos) results[p]!],
        ));
      }
    } catch (e) {
      if (mounted && active == client) {
        setState(
          () => error = '${index == 0 ? "" : "Photo $index · "}${explain(e)}',
        );
      }
    } finally {
      client.close();
      if (mounted && active == client) {
        setState(() {
          active = null;
          status = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.college ? 'Scan photos' : 'Scan contents'),
      actions: [
        IconButton(
          onPressed: busy ? null : () => geminiSettings(context),
          tooltip: 'Gemini API key',
          icon: const Icon(Icons.key_outlined),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 36),
            children: [
              Text(
                widget.name,
                style: type(23, weight: FontWeight.w800, spacing: -.6),
              ),
              const SizedBox(height: 8),
              Text(
                widget.college
                    ? 'Add your pages in order. Crop out other students’ details and any unrelated personal information. Tap a photo to zoom.'
                    : 'Add each contents page in reading order. Tap a photo to zoom. Use the arrows to reorder.',
                style: type(14, color: context.muted),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (!kIsWeb)
                    FilledButton.icon(
                      onPressed: busy ? null : () => pick(true),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Camera'),
                    ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: busy ? null : () => pick(false),
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: const Text('Add photos'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              for (int i = 0; i < photos.length; i++)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: context.panel(14),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => previewPage(context, photos[i], i + 1),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.memory(
                                  photos[i].bytes,
                                  width: 52,
                                  height: 68,
                                  cacheWidth: 120,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Photo ${i + 1}${results.containsKey(photos[i]) ? " ✓" : ""}',
                                  style: type(14),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Move up',
                        onPressed: busy || i == 0
                            ? null
                            : () => setState(
                                () => photos.insert(i - 1, photos.removeAt(i)),
                              ),
                        icon: const Icon(Icons.arrow_upward_rounded),
                      ),
                      IconButton(
                        tooltip: 'Move down',
                        onPressed: busy || i == photos.length - 1
                            ? null
                            : () => setState(
                                () => photos.insert(i + 1, photos.removeAt(i)),
                              ),
                        icon: const Icon(Icons.arrow_downward_rounded),
                      ),
                      IconButton(
                        tooltip: 'Remove photo',
                        onPressed: busy
                            ? null
                            : () => setState(
                                () => results.remove(photos.removeAt(i)),
                              ),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                widget.college
                    ? 'Extract sends these photos to Google Gemini. One request per photo may count toward your quota. Photos stay out of your library and backups.'
                    : 'Extract sends these photos and their transcripts to Google Gemini. Two requests per photo may count toward your quota. Photos stay out of your library and backups.',
                style: type(13, color: context.muted),
              ),
              const SizedBox(height: 16),
              if (error != null) ...[
                Text(error!, style: type(14, weight: FontWeight.w800)),
                const SizedBox(height: 14),
              ],
              if (status != null) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 10),
                Text(status!),
              ],
              if (active != null)
                TextButton(
                  onPressed: () {
                    active?.close();
                    setState(() {
                      active = null;
                      status = null;
                    });
                  },
                  child: const Text('Stop extraction'),
                )
              else
                FilledButton(
                  onPressed: photos.isEmpty || busy ? null : run,
                  child: Text(
                    results.isEmpty
                        ? 'Extract with Gemini'
                        : 'Continue extraction',
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
