import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'login_android.dart'
    if (dart.library.js_interop) 'login_web.dart'
    as login;
import 'drive.dart';
import 'library.dart';
import 'snapshot.dart';
import 'sync.dart';
import 'style.dart';
import 'youtube.dart';

class CloudSession {
  final Library db;
  final Future<(String, String)> Function(String, String?) authorize;
  final http.Client Function() client;
  CloudSession(
    this.db, {
    this.authorize = login.authorize,
    http.Client Function()? client,
  }) : client = client ?? http.Client.new;
  Drive? drive;
  String? _token;
  bool remembered = false;
  static const key = 'googleSession.v1';

  Future<bool> resume() async {
    final raw = await db.preference(key);
    remembered = raw != null && raw.isNotEmpty;
    if (!remembered) return false;
    final saved = jsonDecode(raw!) as Map;
    await connect(saved['id'], saved: saved['grant'], owner: saved['owner']);
    return true;
  }

  Future<void> connect(String clientId, {String? saved, String? owner}) async {
    if (!RegExp(
      r'^[0-9]+-[A-Za-z0-9_-]+\.apps\.googleusercontent\.com$',
    ).hasMatch(clientId)) {
      throw const Problem(
        'Enter the Web application client ID ending in .apps.googleusercontent.com. Never enter the client secret.',
      );
    }
    final (token, grant) = await authorize(clientId, saved);
    final next = Drive(client(), token);
    try {
      await next.identify();
      await db.transaction(() async {
        final linked = await db.preference('owner');
        if ((linked != null && linked != next.owner) ||
            (owner != null && owner != next.owner)) {
          throw const Problem(
            'This library is linked to another Google account. Choose the account you first synced with.',
          );
        }
        if (saved != null) {
          final current = await db.preference(key);
          if (current == null ||
              current.isEmpty ||
              jsonDecode(current)['grant'] != saved) {
            throw expired;
          }
        }
        await db.put('clientId', clientId);
        await db.put(
          key,
          grant.isEmpty
              ? ''
              : jsonEncode({
                  'id': clientId,
                  'owner': next.owner,
                  'grant': grant,
                }),
        );
      });
      remembered = grant.isNotEmpty;
      drive?.client.close();
      drive = next;
      _token = token;
    } catch (e) {
      next.client.close();
      if (e == expired) await login.clear(token);
      rethrow;
    }
  }

  Future<void> sync(Resolver resolve) async {
    if (remembered && (await db.preference(key) ?? '').isEmpty) {
      await drop();
      throw expired;
    }
    try {
      await SyncEngine(db, drive!).run(resolve);
    } on Problem catch (e) {
      if (e != expired) rethrow;
      await drop();
      if (!await resume()) throw expired;
      try {
        await SyncEngine(db, drive!).run(resolve);
      } on Problem catch (second) {
        if (second == expired) await drop();
        rethrow;
      }
    }
  }

  Future<void> drop() async {
    final token = _token;
    drive?.client.close();
    drive = null;
    _token = null;
    if (token != null) await login.clear(token);
  }

  Future<void> disconnect() async {
    await db.put(key, '');
    remembered = false;
    final token = _token;
    drive?.client.close();
    drive = null;
    _token = null;
    try {
      await login.logout(token ?? '');
    } catch (_) {}
  }
}

class CloudPanel extends StatefulWidget {
  final CloudSession session;
  const CloudPanel(this.session, {super.key});
  @override
  State<CloudPanel> createState() => _CloudPanelState();
}

class _CloudPanelState extends State<CloudPanel> {
  final input = TextEditingController();
  CloudSession get session => widget.session;
  Library get db => session.db;
  bool busy = false, ready = false, canRecover = false;
  String? last, status, error;
  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    await load();
    if (!mounted || !ready || session.drive != null) return;
    try {
      if ((await db.preference(CloudSession.key) ?? '').isEmpty ||
          !mounted ||
          busy) {
        return;
      }
      await run('Restoring Google access', () async {
        await session.resume();
        return null;
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Could not read the saved sign-in.');
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final id = await db.preference('clientId');
      final date = await db.preference('lastSync');
      final undo = await db.preference('recovery');
      if (!mounted) return;
      setState(() {
        if (!ready) {
          input.text =
              id ?? const String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
        }
        ready = true;
        last = date;
        canRecover = undo != null;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Local storage unavailable. Check available space and site permissions.',
        );
      }
    }
  }

  Future<void> run(String label, Future<String?> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      status = label;
      error = null;
    });
    try {
      final result = await task();
      await load();
      if (mounted) setState(() => status = result);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is Problem
              ? e.message
              : '$label failed. Check local storage, account setup and connectivity, then try again.';
          status = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> resolve(Conflict c) async {
    if (!mounted) return null;
    final name = switch (c.field) {
      'notes' => 'Notes',
      'completed' => 'Completion date',
      'deleted' => 'Removal and edits',
      'video' => 'Lecture details',
      'parent' => 'Place under',
      'rank' => 'Item order',
      _ => 'Changes to ${c.field}',
    };
    Widget option(BuildContext ctx, String title, String value) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: ctx.cs.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.pop(ctx, value),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: type(13, color: ctx.muted)),
                const SizedBox(height: 5),
                Text(c.display(value), style: type(15)),
              ],
            ),
          ),
        ),
      ),
    );
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        insetPadding: const EdgeInsets.all(16),
        title: const Text('Choose a version'),
        scrollable: true,
        content: SizedBox(
          width: 450,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: type(13, color: ctx.muted)),
              Text(c.label, style: type(16)),
              if (c.field == 'deleted')
                const Text(
                  'One copy was removed while the other was edited. Removal hides the item and keeps its history.',
                ),
              option(ctx, 'Current copy', c.here),
              option(ctx, 'Incoming from Drive', c.there),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel sync'),
          ),
          if (c.field == 'notes' && c.here.isNotEmpty && c.there.isNotEmpty)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, '${c.here}\n\n${c.there}'),
              child: const Text('Keep both'),
            ),
        ],
      ),
    );
  }

  Future<String?> export() async {
    final data = backup(await db.snapshot());
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp('[^0-9]'),
      '',
    );
    final uri = await FilePicker.saveFile(
      fileName: 'VIRA-$stamp.json',
      mimeType: 'application/json',
      bytes: utf8.encode(data),
    );
    if (kIsWeb) return 'Backup requested. Check your browser downloads.';
    return uri == null ? 'Export cancelled.' : 'Backup saved.';
  }

  Future<String?> restore({bool undo = false}) async {
    String text;
    if (undo) {
      text = (await db.preference('recovery')) ?? '';
    } else {
      final file = await FilePicker.pickFile();
      if (file == null) return 'Restore cancelled.';
      if ((await file.length() ?? 0) > maxBytes) {
        throw const Problem('Choose a VIRA JSON backup under 32 MB.');
      }
      try {
        text = utf8.decode(await file.readAsBytes());
      } catch (_) {
        throw badFile;
      }
    }
    final rows = fromBackup(text);
    final version = jsonDecode(text)['version'] as int;
    final legacy = version == 2;
    final before = await db.snapshot();
    if (!mounted) return null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(
          undo ? 'Return to previous library?' : 'Restore this backup?',
        ),
        content: Text(
          'Current library · ${summary(before)}\n\nSelected copy · ${summary(rows)}\n\n${legacy ? "Books and subjects are preserved. " : ""}${version < 4 ? "DSA, college records, goals and workouts are preserved. " : ""}${version < 5 && !undo ? "Saved coding totals are preserved. " : ""}Restoring replaces included sections and hides missing items. A recovery copy stays on this device. Drive changes only when you sync.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (ok != true) return 'Restore cancelled.';
    await db.restore(
      before,
      rows,
      preserveOutlines: legacy,
      preserveRecords: version < 4,
      preserveCoding: version < 5 && !undo,
    );
    return 'Restored on this device. Sync when you are ready.';
  }

  @override
  Widget build(BuildContext context) {
    final d = session.drive;
    final date = DateTime.tryParse(last ?? '')?.toLocal();
    final local = MaterialLocalizations.of(context);
    final when = date == null
        ? 'Never'
        : '${local.formatShortDate(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
    final disabled = busy || !ready;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(14),
        title: Text(
          'Sync & backup',
          style: type(24, weight: FontWeight.w800, spacing: -.6),
        ),
        content: SizedBox(
          width: 460,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: context.cs.surface,
                  border: Border.all(color: context.line),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(
                      d == null
                          ? Icons.cloud_outlined
                          : Icons.cloud_done_outlined,
                      size: 26,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d?.account ?? 'On this device',
                            style: type(15, weight: FontWeight.w800),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Last synced · $when',
                            style: type(13, color: context.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (d == null) ...[
                Text(
                  'Use the same Google account on both devices. Only VIRA’s hidden Drive folder is requested.',
                  style: type(13, color: context.muted),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: input,
                  enabled: !disabled,
                  keyboardType: TextInputType.url,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Web OAuth client ID',
                    hintText: '…apps.googleusercontent.com',
                    helperText: 'Use the web client ID on Android too.',
                    helperMaxLines: 2,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: disabled
                      ? null
                      : () => run('Google sign-in', () async {
                          await session.connect(input.text.trim());
                          return session.remembered
                              ? 'Connected. VIRA will remember this account on this device.'
                              : 'Connected for this session only. Google did not provide renewable access.';
                        }),
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: const Text('Sign in with Google'),
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: disabled
                      ? null
                      : () => run('Sync', () async {
                          await session.sync(resolve);
                          return 'Sync complete. Your changes are saved.';
                        }),
                  icon: const Icon(Icons.sync),
                  label: const Text('Sync now'),
                ),
              ],
              if (d != null || session.remembered) ...[
                if (d == null)
                  TextButton(
                    onPressed: disabled
                        ? null
                        : () => run('Restoring Google access', () async {
                            await session.resume();
                            return null;
                          }),
                    child: const Text('Retry saved sign-in'),
                  ),
                TextButton(
                  onPressed: disabled
                      ? null
                      : () => run('Sign out', () async {
                          await session.disconnect();
                          return 'Signed out on this device.';
                        }),
                  child: const Text('Sign out'),
                ),
              ],
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 14),
              Text('Local backups', style: type(16, weight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                'Includes notes and archived items. API keys and sign-in details stay out of the file.',
                style: type(13, color: context.muted),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: disabled ? null : () => run('Export', export),
                    icon: const Icon(Icons.file_download_outlined, size: 19),
                    label: const Text('Export'),
                  ),
                  TextButton.icon(
                    onPressed: disabled
                        ? null
                        : () => run('Restore', () => restore()),
                    icon: const Icon(Icons.restore, size: 19),
                    label: const Text('Restore'),
                  ),
                  if (canRecover)
                    TextButton(
                      onPressed: disabled
                          ? null
                          : () => run('Recovery', () => restore(undo: true)),
                      child: const Text('Undo last restore'),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          if (busy) const LinearProgressIndicator(),
          if (status != null || error != null)
            SizedBox(
              width: 460,
              child: Text(
                error ?? (busy ? '$status…' : status!),
                style: type(13),
              ),
            ),
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
