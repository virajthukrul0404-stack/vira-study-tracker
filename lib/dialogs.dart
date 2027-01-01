import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'style.dart';
import 'youtube.dart';
import 'scanner.dart' show geminiSettings;

const vault = FlutterSecureStorage();
const keyName = 'youtube-v3';
String explain(Object e) => e is Problem
    ? e.message
    : 'Could not save locally. Check device storage and try again.';

class Settings extends StatefulWidget {
  final bool light;
  final Future<void> Function(bool) onSwitch;
  const Settings(this.light, this.onSwitch, {super.key});
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  final input = TextEditingController();
  late bool light = widget.light;
  bool? hasKey;
  bool busy = false, hidden = true;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final value = await vault.read(key: keyName);
      if (mounted) setState(() => hasKey = value != null && value.isNotEmpty);
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              'Key storage unavailable. Use HTTPS or localhost and allow site data.',
        );
      }
    }
  }

  Future<void> save(bool clear) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (clear) {
        await vault.delete(key: keyName);
      } else {
        await vault.write(key: keyName, value: input.text.trim());
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error =
              'Unable to update your key. Check secure storage permissions.';
        });
      }
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Settings'),
        Text(
          'VIRA  1.6.0  ·  Build 16',
          style: type(13, weight: FontWeight.w800),
        ),
      ],
    ),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: busy ? null : () => Navigator.pop(context, false),
            icon: const Icon(Icons.cloud_outlined),
            label: const Text('Sync & backup'),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: light,
            title: const Text('Light theme'),
            onChanged: (v) async {
              try {
                await widget.onSwitch(v);
                if (mounted) setState(() => light = v);
              } catch (e) {
                if (mounted) setState(() => error = explain(e));
              }
            },
          ),
          const SizedBox(height: 14),
          const Divider(),
          TextButton.icon(
            onPressed: busy ? null : () => geminiSettings(context),
            icon: const Icon(Icons.document_scanner_outlined),
            label: const Text('Gemini API key'),
          ),
          const Divider(),
          const SizedBox(height: 22),
          Text('YouTube Data API v3', style: type(16, weight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
            hasKey == true
                ? 'Key saved on this device. Enter a new key to replace it.'
                : 'Your key stays on this device and is used only for YouTube requests.',
            style: type(13, color: context.muted),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: input,
            obscureText: hidden,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'API key',
              suffixIcon: IconButton(
                tooltip: hidden ? 'Show key' : 'Hide key',
                icon: Icon(
                  hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => hidden = !hidden),
              ),
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Open Google Cloud'),
            onPressed: () async {
              try {
                if (await launchUrl(
                  Uri.parse(
                    'https://console.cloud.google.com/apis/library/youtube.googleapis.com',
                  ),
                  mode: LaunchMode.externalApplication,
                )) {
                  return;
                }
              } catch (_) {}
              if (mounted) {
                setState(
                  () => error =
                      'Open console.cloud.google.com and enable YouTube Data API v3.',
                );
              }
            },
          ),
          if (hasKey == true)
            TextButton(
              onPressed: busy ? null : () => save(true),
              child: const Text('Remove saved key'),
            ),
          if (error != null) Text(error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Close'),
      ),
      FilledButton(
        onPressed: busy || input.text.trim().isEmpty ? null : () => save(false),
        child: const Text('Save key'),
      ),
    ],
  );
}

class ImportDialog extends StatefulWidget {
  final String? id;
  final Future<void> Function(Import) commit;
  final Future<void> Function() settings;
  final Future<void> Function(String)? check;
  const ImportDialog(
    this.id,
    this.commit,
    this.settings, {
    super.key,
    this.check,
  });
  @override
  State<ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<ImportDialog> {
  final input = TextEditingController();
  final client = http.Client();
  bool busy = false, committing = false;
  int count = 0;
  String? error;
  @override
  void dispose() {
    client.close();
    input.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      count = 0;
      error = null;
    });
    try {
      final id = widget.id ?? playlistId(input.text);
      if (widget.id == null) await widget.check?.call(id);
      if (!mounted) return;
      String? key;
      try {
        key = await vault.read(key: keyName);
      } catch (_) {
        throw const Problem(
          'Key storage is unavailable. Use HTTPS or localhost and allow site data.',
        );
      }
      if (!mounted) return;
      Map<String, String> identity = const {};
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          identity =
              await const MethodChannel(
                'vira_study/identity',
              ).invokeMapMethod<String, String>('headers') ??
              const {};
        } on PlatformException {
          throw const Problem(
            'Could not read the app signing certificate. Reinstall the signed update over the current app.',
          );
        }
      }
      if (!mounted) return;
      final data = await Youtube(client, key ?? '', androidIdentity: identity)
          .fetch(id, (n) {
            if (mounted) setState(() => count = n);
          });
      if (!mounted) return;
      setState(() => committing = true);
      await widget.commit(data);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          committing = false;
          error = explain(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !committing,
    child: AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(widget.id == null ? 'Add playlist' : 'Refresh playlist'),
      scrollable: true,
      content: SizedBox(
        width: 430,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.id == null) ...[
              Text(
                'Paste a public or unlisted YouTube playlist link.',
                style: type(14, color: context.muted),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: input,
                enabled: !busy,
                autofocus: true,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Playlist link',
                  hintText: 'youtube.com/playlist?list=…',
                ),
                onSubmitted: (_) => submit(),
              ),
            ] else
              const Text(
                'Keep your dates and notes. Lectures removed from YouTube move to the archive.',
              ),
            const SizedBox(height: 14),
            if (busy) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 10),
              Text(
                committing
                    ? 'Saving $count lectures…'
                    : 'Loading lectures · $count',
              ),
            ],
            if (error != null) Text(error!),
            if (!busy)
              TextButton.icon(
                onPressed: widget.settings,
                icon: const Icon(Icons.key_outlined, size: 18),
                label: const Text('API key settings'),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: committing ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(widget.id == null ? 'Import' : 'Refresh'),
        ),
      ],
    ),
  );
}

Future<String?> editNote(
  BuildContext context,
  String current,
  bool locked,
  String label,
) async {
  var value = current;
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(label),
      content: SizedBox(
        width: 460,
        child: TextFormField(
          initialValue: current,
          minLines: 4,
          maxLines: 10,
          readOnly: locked,
          autofocus: !locked,
          onChanged: (v) => value = v,
          decoration: InputDecoration(
            hintText: locked ? 'No notes' : 'Write a note…',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text(locked ? 'Close' : 'Cancel'),
        ),
        if (!locked)
          FilledButton(
            onPressed: () => Navigator.pop(c, value.trim()),
            child: const Text('Save'),
          ),
      ],
    ),
  );
}
