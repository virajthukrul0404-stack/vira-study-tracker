import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'library.dart';
import 'style.dart';
import 'dialogs.dart';
import 'cloud.dart';
import 'shelf.dart';
import 'tracker.dart';
import 'gate.dart';
import 'snapshot.dart';

part 'study.dart';
part 'detail.dart';
part 'gate_view.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ViraApp(Library()));
}

class ViraApp extends StatefulWidget {
  final Library db;
  const ViraApp(this.db, {super.key});
  @override
  State<ViraApp> createState() => _ViraAppState();
}

class _ViraAppState extends State<ViraApp> {
  bool light = false;
  @override
  void initState() {
    super.initState();
    widget.db
        .light()
        .then((v) {
          if (mounted) setState(() => light = v);
        })
        .catchError((_) {});
  }

  Future<void> change(bool v) async {
    await widget.db.theme(v);
    if (mounted) setState(() => light = v);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'VIRA',
    debugShowCheckedModeBanner: false,
    theme: appearance(light),
    home: Home(widget.db, light, change),
  );
}

const sections = ['Today', 'Study', 'DSA', 'College', 'Progress', 'Projects'];
const icons = [
  Icons.wb_sunny_outlined,
  Icons.menu_book_rounded,
  Icons.code_rounded,
  Icons.school_outlined,
  Icons.bar_chart_rounded,
  Icons.folder_outlined,
];
const tabs = ['Playlists', 'Books', 'College'];

class Home extends StatefulWidget {
  final Library db;
  final bool light;
  final Future<void> Function(bool) change;
  const Home(this.db, this.light, this.change, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Library get db => widget.db;
  late final cloud = CloudSession(db);
  int section = 1, tab = 0, filter = 0;
  bool ready = false, failed = false;
  List<Playlist> lists = [];
  Playlist? current;
  List<Lecture> lectures = [];
  final ScrollController scroll = ScrollController();
  int revision = 0;
  int shelfVersion = 0;
  String? focusedItem;
  final Set<String> pending = {};
  ShelfOrder shelfOrder = ShelfOrder.basic;
  Future<void> restoreSort() async {
    try {
      final key = await db.preference('playlistOrder');
      if (mounted && key != null) {
        setState(
          () => shelfOrder =
              ShelfOrder.values.where((m) => m.name == key).firstOrNull ??
              ShelfOrder.basic,
        );
      }
    } catch (_) {}
  }

  Future<void> sortOptions() async {
    final value = await showModalBottomSheet<ShelfOrder>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text('Sort playlists'),
              subtitle: Text('Counts exclude archived lectures.'),
            ),
            for (final option in ShelfOrder.values)
              ListTile(
                title: Text(option.label),
                trailing: shelfOrder == option ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(c, option),
              ),
          ],
        ),
      ),
    );
    if (value == null || !mounted) return;
    setState(() => shelfOrder = value);
    try {
      await db.put('playlistOrder', value.name);
    } catch (_) {
      notify('Sorted for this session. Could not remember this choice.');
    }
  }

  Future<void> guide() async {
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => GateGuide(lists)),
    );
    if (id != null && mounted) {
      changeFilter(0);
      await reload(id);
    }
  }

  @override
  void initState() {
    super.initState();
    reload();
    restoreSort();
  }

  @override
  void dispose() {
    cloud.drive?.client.close();
    scroll.dispose();
    super.dispose();
  }

  Future<void> reload([String? id]) async {
    final token = ++revision;
    try {
      final result = await db.lists();
      final selected = result.where((p) => p.id == id).firstOrNull;
      final items = selected == null ? <Lecture>[] : await db.rows(selected.id);
      if (!mounted || token != revision) return;
      setState(() {
        lists = result;
        current = selected;
        lectures = courseFor(selected?.title ?? '')?.reverse == true
            ? items.reversed.toList()
            : items;
        ready = true;
        failed = false;
      });
    } catch (e) {
      if (mounted && token == revision) setState(() => failed = true);
    }
  }

  void navigate(int index, {int? sub}) {
    revision++;
    setState(() {
      section = index;
      tab = sub ?? (index == 1 ? tab : 0);
      current = null;
      focusedItem = null;
      filter = 0;
    });
    if (section == 1 && tab == 0) reload();
  }

  void changeFilter(int target) {
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      focusedItem = null;
      filter = target;
    });
  }

  Future<void> openList(String key) async {
    final ids = key.split('/');
    navigate(1, sub: 0);
    await reload(ids.first);
    if (!mounted || current?.id != ids.first || ids.length < 2) return;
    final row = lectures.where((l) => l.video.itemId == ids.last).firstOrNull;
    if (row != null) {
      setState(() {
        filter = row.archived ? 3 : 0;
        focusedItem = ids.last;
      });
    }
  }

  Future<void> search() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Search')),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 940),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: TrackerPage(db, -1, openList),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (result != null) {
      await openList(result);
    } else {
      setState(() => shelfVersion++);
      await reload(current?.id);
    }
  }

  void notify(String message, [Future<void> Function()? undo]) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.removeCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        width: MediaQuery.sizeOf(context).width > 650 ? 440 : null,
        content: Text(message),
        duration: Duration(seconds: undo == null ? 4 : 6),
        action: undo == null
            ? null
            : SnackBarAction(
                label: 'Undo',
                onPressed: () async {
                  try {
                    await undo();
                  } catch (e) {
                    notify(explain(e));
                  }
                },
              ),
      ),
    );
  }

  Future<void> settings() async {
    final openSync = await showDialog<bool>(
      context: context,
      builder: (_) => Settings(widget.light, widget.change),
    );
    if (mounted && openSync == false) await syncPanel();
  }

  Future<void> syncPanel() async {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CloudPanel(cloud),
    );
    if (mounted) {
      shelfVersion++;
      await reload(current?.id);
    }
  }

  Future<void> importPlaylist([String? existing]) async {
    final id = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ImportDialog(
        existing,
        existing == null ? db.addPlaylist : db.refreshPlaylist,
        settings,
        check: db.checkNewPlaylist,
      ),
    );
    if (id == null || !mounted) return;
    changeFilter(0);
    await reload(id);
    if (mounted && current?.id == id) {
      notify(
        '${current!.total} lectures · ${existing == null ? 'Playlist imported' : 'Playlist refreshed'}',
      );
    }
  }

  Future<void> toggleLock(Playlist p) async {
    try {
      await db.lock(p.id, !p.locked);
      await reload(current?.id);
      notify(p.locked ? 'Playlist unlocked' : 'Playlist locked', () async {
        await db.lock(p.id, p.locked);
        await reload(current?.id);
      });
    } catch (e) {
      notify(explain(e));
    }
  }

  Future<void> remove(Playlist p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove playlist?'),
        content: const Text(
          'Remove it from your library. Importing the same link later restores your notes and ticks.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await db.remove(p.id, true);
      await reload();
      filter = 0;
      notify('Playlist removed', () async {
        await db.remove(p.id, false);
        await reload(current?.id);
      });
    } catch (e) {
      notify(explain(e));
    }
  }

  Future<void> note(Playlist p, [Lecture? row]) async {
    final previous = row?.notes ?? p.notes;
    final value = await editNote(
      context,
      previous,
      p.locked,
      row == null ? 'Playlist notes' : 'Lecture ${row.video.number} notes',
    );
    if (value == null || previous == value || !mounted) return;
    Future<void> save(String text) async {
      await db.note(
        p.id,
        row?.video.itemId,
        text,
        expected: text == value ? previous : value,
      );
      await reload(current?.id);
    }

    try {
      await save(value);
      notify('Notes saved', () => save(previous));
    } catch (e) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: const Text('Note not saved'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(explain(e)),
              const SizedBox(height: 12),
              const Text('Copy your draft before closing.'),
              const SizedBox(height: 8),
              SelectableText(value),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await Clipboard.setData(ClipboardData(text: value));
                  if (c.mounted) Navigator.pop(c);
                } catch (_) {
                  if (c.mounted) {
                    notify('Select the draft text to copy it manually.');
                  }
                }
              },
              child: const Text('Copy draft'),
            ),
          ],
        ),
      );
      if (mounted) await reload(current?.id);
    }
  }

  Future<void> toggle(Playlist p, Lecture row) async {
    final item = row.video.itemId;
    if (!pending.add(item)) return;
    final previous = row.completed;
    final value = previous == null ? localDay(DateTime.now()) : null;
    try {
      await db.tick(p.id, item, value, expected: (previous,));
      if (!mounted) return;
      if (current?.id == p.id && lectures.contains(row)) {
        row.completed = value;
        setState(() {});
      } else {
        await reload(current?.id);
      }
      notify(
        value == null
            ? 'Marked incomplete'
            : 'Lecture ${row.video.number} completed',
        () async {
          await db.tick(p.id, item, previous, expected: (value,));
          await reload(current?.id);
        },
      );
    } catch (e) {
      notify(explain(e));
      if (mounted) await reload(current?.id);
    } finally {
      pending.remove(item);
    }
  }

  Future<void> watch(Playlist p, Lecture row) async {
    if (row.video.videoId.isEmpty) {
      notify('This video is unavailable on YouTube.');
      return;
    }
    final uri = Uri.https('www.youtube.com', '/watch', {
      'v': row.video.videoId,
      'list': p.id,
      'index': '${row.video.number}',
    });
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    notify('Could not open YouTube. Check your browser or YouTube app.');
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 860;
    final compact = MediaQuery.sizeOf(context).width < 550;
    final short = !wide && MediaQuery.sizeOf(context).height < 480;
    final inlineHeader = short && !compact;
    final isStudy = section == 1;
    final detail = isStudy && current != null;
    final addPlaylist = isStudy && !detail && tab == 0 && lists.isNotEmpty
        ? FilledButton.icon(
            onPressed: () => importPlaylist(),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add playlist'),
          )
        : null;
    final inset = wide
        ? 48.0
        : compact
        ? 20.0
        : 32.0;
    final page = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!wide) ...[
          Padding(
            padding: EdgeInsets.only(
              left: inset,
              right: inset - 12,
              top: 6,
              bottom: 6,
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(fit: BoxFit.scaleDown, child: Brand()),
                  ),
                ),
                if (inlineHeader && addPlaylist != null) addPlaylist,
                IconButton(
                  tooltip: 'Search everything',
                  onPressed: search,
                  icon: const Icon(Icons.search),
                ),
                IconButton(
                  tooltip: 'Sync & backup',
                  onPressed: syncPanel,
                  icon: const Icon(Icons.cloud_outlined),
                ),
                IconButton(
                  tooltip: 'Settings',
                  onPressed: settings,
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            ),
          ),
          const Divider(),
        ],
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: inset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: wide
                          ? 44
                          : short
                          ? 0
                          : 10,
                    ),
                    if (!detail) ...[
                      if (!inlineHeader)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                sections[section],
                                style: type(
                                  wide
                                      ? 38
                                      : short
                                      ? 22
                                      : 30,
                                  weight: FontWeight.w800,
                                  spacing: -1.3,
                                ),
                              ),
                            ),
                            ?addPlaylist,
                          ],
                        ),
                      if (isStudy) ...[
                        SizedBox(height: short ? 0 : 6),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (int i = 0; i < tabs.length; i++)
                                Padding(
                                  padding: EdgeInsets.only(
                                    right: compact ? 18 : 28,
                                  ),
                                  child: InkWell(
                                    onTap: () => navigate(1, sub: i),
                                    child: Container(
                                      constraints: const BoxConstraints(
                                        minWidth: 52,
                                        minHeight: 52,
                                      ),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        border: Border(
                                          bottom: BorderSide(
                                            width: 2,
                                            color: tab == i
                                                ? context.cs.primary
                                                : Colors.transparent,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        tabs[i],
                                        style: type(
                                          15,
                                          color: tab == i
                                              ? context.cs.primary
                                              : context.muted,
                                          weight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const Divider(),
                      ],
                    ],
                    Expanded(
                      child: !isStudy
                          ? section != 5
                                ? TrackerPage(
                                    db,
                                    section,
                                    openList,
                                    key: ValueKey((section, shelfVersion)),
                                  )
                                : Center(
                                    child: Text(
                                      'Coming soon',
                                      style: type(18, color: context.muted),
                                    ),
                                  )
                          : failed
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'Cannot open local storage. Allow site data and check available space.',
                                  ),
                                  TextButton(
                                    onPressed: () => reload(current?.id),
                                    child: const Text('Retry'),
                                  ),
                                ],
                              ),
                            )
                          : !ready
                          ? const Center(child: CircularProgressIndicator())
                          : tab != 0
                          ? Shelf(
                              db,
                              tab == 1,
                              key: ValueKey((tab, shelfVersion)),
                            )
                          : detail
                          ? detailView(current!, compact)
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: TextButton.icon(
                                          onPressed: guide,
                                          icon: const Icon(
                                            Icons.route_outlined,
                                            size: 19,
                                          ),
                                          label: const Text('GATE CS plan'),
                                        ),
                                      ),
                                    ),
                                    TextButton.icon(
                                      onPressed: sortOptions,
                                      icon: const Icon(Icons.sort),
                                      label: const Text('Sort'),
                                    ),
                                  ],
                                ),
                                Expanded(child: libraryView(compact)),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: widget.light
          ? SystemUiOverlayStyle.dark
          : SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: !detail,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && detail) navigate(1);
        },
        child: Scaffold(
          body: SafeArea(
            bottom: wide,
            child: Row(
              children: [
                if (wide) ...[
                  sidebar(),
                  VerticalDivider(width: 1, thickness: 1, color: context.line),
                ],
                Expanded(child: page),
              ],
            ),
          ),
          bottomNavigationBar: wide ? null : bottom(),
        ),
      ),
    );
  }

  Widget sidebar() => Container(
    width: 230,
    color: context.cs.surfaceContainer,
    padding: const EdgeInsets.fromLTRB(16, 38, 16, 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 16, bottom: 40),
          child: Brand(),
        ),
        Expanded(
          child: ListView(
            children: [
              for (int i = 0; i < sections.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    tileColor: Colors.transparent,
                    selected: section == i,
                    textColor: context.muted,
                    iconColor: context.muted,
                    titleTextStyle: type(15, weight: FontWeight.w700),
                    leading: Icon(icons[i], size: 21),
                    title: Text(sections[i]),
                    onTap: () => navigate(i),
                  ).highlight(section == i, context),
                ),
            ],
          ),
        ),
        const Divider(),
        const SizedBox(height: 10),
        Material(
          color: Colors.transparent,
          child: ListTile(
            leading: const Icon(Icons.search),
            title: const Text('Search'),
            onTap: search,
          ),
        ),
        Material(
          color: Colors.transparent,
          child: ListTile(
            leading: const Icon(Icons.cloud_outlined, size: 21),
            title: const Text('Sync & backup'),
            onTap: syncPanel,
          ),
        ),
        Material(
          color: Colors.transparent,
          child: ListTile(
            leading: const Icon(Icons.settings_outlined, size: 21),
            title: const Text('Settings'),
            onTap: settings,
          ),
        ),
      ],
    ),
  );

  Widget bottom() => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: context.line)),
    ),
    child: SafeArea(
      top: false,
      child: Row(
        children: [
          for (int i = 0; i < sections.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => navigate(i),
                child: Semantics(
                  selected: i == section,
                  button: true,
                  child: SizedBox(
                    height: MediaQuery.sizeOf(context).height < 480 ? 52 : 68,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          icons[i],
                          color: section == i
                              ? context.cs.primary
                              : context.muted,
                          size: 22,
                        ),
                        const SizedBox(height: 5),
                        FittedBox(
                          child: Text(
                            sections[i],
                            style: type(
                              11,
                              color: section == i
                                  ? context.cs.primary
                                  : context.muted,
                              weight: section == i
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

extension on Widget {
  Widget highlight(bool selected, BuildContext context) => Material(
    borderRadius: BorderRadius.circular(11),
    color: selected ? context.cs.secondaryContainer : Colors.transparent,
    child: this,
  );
}
