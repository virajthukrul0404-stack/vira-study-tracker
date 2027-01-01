import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'library.dart';
import 'snapshot.dart';
import 'style.dart';
import 'shelf.dart';
import 'dialogs.dart';

Future<void> openProblem(BuildContext context, String url) async {
  try {
    if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {}
  if (context.mounted) {
    message(
      context,
      'Could not open this link. Edit the problem to check its URL.',
    );
  }
}

class EntryForm extends StatefulWidget {
  final Values initial;
  final bool editing;
  final bool draft;
  final Future<void> Function(Values) save;
  const EntryForm(
    this.initial,
    this.editing,
    this.save, {
    this.draft = false,
    super.key,
  });
  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  late final Values fields = {...widget.initial};
  String get kind => fields['kind']!;
  bool busy = false;
  String? error;
  static const labels = {
    'link': 'Problem link',
    'topic': 'Topic',
    'difficulty': 'Difficulty',
    'subject': 'Subject',
    'notes': 'Notes',
    'earned': 'Score',
    'maximum': 'Out of',
    'room': 'Room or location',
    'progress': 'Progress (%)',
    'weekday': 'Weekday',
    'start': 'Start time',
    'end': 'End time',
  };
  String label(String f) {
    if (f == 'title') {
      return switch (kind) {
        'class' => 'Subject',
        'problem' => 'Problem name',
        'mark' => 'Assessment',
        _ => types[kind]!,
      };
    }
    if (f == 'date') {
      return switch (kind) {
        'assignment' => 'Due date',
        'goal' => 'Target date',
        _ => 'Exam date',
      };
    }
    if (f == 'notes' && kind == 'problem') return 'Approach';
    return labels[f] ?? f;
  }

  Future<void> submit([bool remove = false]) async {
    if (busy) return;
    final data = fields.map((k, v) => MapEntry(k, v.trim()));
    if (remove) {
      if (!await confirm(
            context,
            'Remove ${types[kind]!.toLowerCase()}?',
            widget.initial['title']!,
            'Remove',
          ) ||
          !mounted) {
        return;
      }
      data
        ..clear()
        ..addAll(widget.initial)
        ..['deleted'] = '1';
    } else {
      if (kind == 'problem' && data['link']!.startsWith('www.')) {
        data['link'] = 'https://${data['link']}';
      }
      final issue = widget.draft && data.values.any((v) => v.contains('[?]'))
          ? 'Correct the unclear text marked [?].'
          : recordIssue(data);
      if (issue != null) {
        setState(() => error = issue);
        return;
      }
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.save(data);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = explain(e);
          busy = false;
        });
      }
    }
  }

  Future<void> pick(String field) async {
    final d = DateTime.now();
    if (field == 'date') {
      final value = fields[field]!;
      final selected = await showDatePicker(
        context: context,
        firstDate: DateTime(1900),
        lastDate: DateTime(2200, 12, 31),
        initialDate:
            validDate(value) &&
                value.compareTo('1900-01-01') >= 0 &&
                value.compareTo('2200-12-31') <= 0
            ? DateTime.parse(value)
            : d,
      );
      if (selected != null && mounted) {
        setState(() => fields[field] = localDay(selected));
      }
    } else {
      final parts = fields[field]!.split(':');
      final selected = await showTimePicker(
        context: context,
        initialTime:
            RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(fields[field]!)
            ? TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]))
            : TimeOfDay(hour: field == 'start' ? 9 : 10, minute: 0),
      );
      if (selected != null && mounted) {
        setState(
          () => fields[field] = [
            selected.hour,
            selected.minute,
          ].map((v) => v.toString().padLeft(2, '0')).join(':'),
        );
      }
    }
  }

  Widget field(String f) {
    final value = fields[f]!;
    if (f == 'completed' || f == 'again') {
      final on = f == 'again' ? value == '1' : value != '';
      return CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          f == 'again'
              ? 'Solve again'
              : kind == 'problem'
              ? 'Solved'
              : 'Completed',
        ),
        value: on,
        onChanged: (yes) => setState(
          () => fields[f] = f == 'again'
              ? (yes! ? '1' : '0')
              : (yes! ? localDay(DateTime.now()) : ''),
        ),
      );
    }
    if (f == 'weekday' || f == 'difficulty') {
      final options = f == 'weekday' ? weekdays : difficulties;
      return DropdownButtonFormField<String>(
        initialValue: options.contains(value) ? value : null,
        hint: Text(value.isEmpty ? 'Select' : value),
        isExpanded: true,
        decoration: InputDecoration(labelText: label(f)),
        items: [
          for (final x in f == 'weekday' ? weekdays : difficulties)
            DropdownMenuItem(value: x, child: Text(x)),
        ],
        onChanged: (v) => setState(() => fields[f] = v!),
      );
    }
    if (['date', 'start', 'end'].contains(f)) {
      return InkWell(
        onTap: () => pick(f),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label(f),
            suffixIcon: Icon(
              f == 'date' ? Icons.calendar_today_outlined : Icons.schedule,
              size: 19,
            ),
          ),
          child: Text(value.isEmpty ? 'Select' : value),
        ),
      );
    }
    return TextFormField(
      key: ValueKey(f),
      initialValue: value,
      onChanged: (v) => fields[f] = v,
      minLines: f == 'notes' ? 3 : 1,
      maxLines: f == 'notes' ? 7 : 1,
      keyboardType: ['earned', 'maximum', 'progress'].contains(f)
          ? const TextInputType.numberWithOptions(decimal: true)
          : f == 'link'
          ? TextInputType.url
          : f == 'notes'
          ? TextInputType.multiline
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label(f),
        hintText: f == 'link' ? 'https://…' : null,
        alignLabelWithHint: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      title: Row(
        children: [
          Expanded(
            child: Text(
              '${widget.draft || widget.editing ? "Edit" : "Add"} ${types[kind]!.toLowerCase()}',
              style: type(21, weight: FontWeight.w800),
            ),
          ),
          if (widget.editing && kind == 'problem')
            IconButton(
              tooltip: 'Open problem',
              icon: const Icon(Icons.open_in_new),
              onPressed: () => openProblem(context, widget.initial['link']!),
            ),
          if (widget.editing)
            IconButton(
              tooltip: 'Remove',
              onPressed: busy ? null : () => submit(true),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      content: SizedBox(
        width: 450,
        child: AbsorbPointer(
          absorbing: busy,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final f in recordFields[kind]!)
                Padding(
                  padding: EdgeInsets.only(
                    top: f == 'again' || f == 'completed' ? 0 : 12,
                  ),
                  child: field(f),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(error!, style: type(14, weight: FontWeight.w700)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : () => submit(),
          child: Text(
            busy
                ? 'Saving…'
                : widget.draft
                ? 'Apply'
                : 'Save',
          ),
        ),
      ],
    ),
  );
}
