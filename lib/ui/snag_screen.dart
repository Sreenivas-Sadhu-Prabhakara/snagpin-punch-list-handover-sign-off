import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/records.dart';
import '../domain/register.dart';
import 'app_scope.dart';
import 'area_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// One snag, its whole trail, and the transitions available from where it is.
///
/// There is no edit button and no delete button on this screen, and there is
/// no code path behind one. A mistake is corrected by recording what is now
/// true; the original stays where it was written.
class SnagScreen extends StatelessWidget {
  const SnagScreen({required this.snagId, super.key});

  final String snagId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final snag = store.register.snags[snagId];
    if (snag == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Snag not found')),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: AlarmBanner(
            title: 'This snag is not in the register',
            body: 'It was never raised, or the stored register is damaged. '
                'Nothing has been removed by this app.',
          ),
        ),
      );
    }
    final areaName = store.register.areas[snag.areaId]?.name ?? 'unknown area';
    final vault = VaultScope.of(context);
    final missingPhotos = snag.photoFiles
        .where((name) => vault.fileFor(name) == null)
        .length;

    return Scaffold(
      appBar: AppBar(title: Text(snag.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (store.readOnlyReason != null)
              AlarmBanner(
                title: 'Nothing is being recorded',
                body: store.readOnlyReason!,
              ),
            if (snag.state.awaitingVerification)
              const AlarmBanner(
                title: 'Fixed, but not re-inspected',
                tone: AlarmTone.unverified,
                body: 'A trade has said this is done. Until somebody goes back '
                    'and records a re-inspection, it is not closed and the '
                    'closure report will list it as outstanding.',
              ),
            Row(
              children: [
                StateChip(state: snag.state),
                const SizedBox(width: 10),
                Text(snag.severity.label),
                const SizedBox(width: 10),
                Expanded(child: Text(areaName)),
              ],
            ),
            const SizedBox(height: 10),
            Text(snag.state.meaning),
            if (snag.historyLine.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                snag.historyLine,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppTheme.stateInk(
                    SnagState.open,
                    Theme.of(context).colorScheme,
                  ),
                ),
              ),
            ],
            if (snag.raised.detail.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(snag.raised.detail),
            ],
            if (snag.trade.isNotEmpty || snag.assignee.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'With: ${[
                  if (snag.trade.isNotEmpty) snag.trade,
                  if (snag.assignee.isNotEmpty) snag.assignee,
                ].join(' - ')}',
              ),
            ],
            if (snag.photoFiles.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                '${snag.photoFiles.length} photograph(s) held in the app '
                'folder on this device'
                '${missingPhotos == 0 ? '' : ', $missingPhotos of them no longer on disk'}'
                '.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            SectionHeading(
              'Trail (${snag.trail.length} records)',
              note: 'Every transition, in the order it was written. Nothing '
                  'here can be edited, removed or back-dated.',
            ),
            ...snag.trail.map((record) => TrailTile(record: record)),
            SectionHeading('What can happen next'),
            ..._actions(context, store.isReadOnly, snag),
          ],
        ),
      ),
    );
  }

  List<Widget> _actions(BuildContext context, bool readOnly, Snag snag) {
    Widget button(String label, IconData icon, VoidCallback action) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OutlinedButton.icon(
        onPressed: readOnly ? null : action,
        icon: Icon(icon),
        label: Text(label),
      ),
    );

    return [
      if (snag.state != SnagState.closed)
        button(
          'Assign to a trade',
          Icons.engineering_outlined,
          () => _assign(context, snag),
        ),
      if (snag.state != SnagState.closed && !snag.state.awaitingVerification)
        button(
          'The trade says it is fixed',
          Icons.build_outlined,
          () => _markFixed(context, snag),
        ),
      if (snag.state.awaitingVerification)
        button(
          'Record a re-inspection',
          Icons.fact_check_outlined,
          () => _reinspect(context, snag),
        ),
      if (snag.state == SnagState.closed)
        button(
          'It has come back - reopen',
          Icons.replay_outlined,
          () => _reopen(context, snag),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          'There is no way to edit or delete a snag. If something recorded '
          'here is wrong, record what is now true: the trail keeps both.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ];
  }

  Future<void> _assign(BuildContext context, Snag snag) async {
    final trade = TextEditingController(text: snag.trade);
    final person = TextEditingController(text: snag.assignee);
    final note = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _SheetFrame(
        title: 'Assign "${snag.title}"',
        blurb: 'Trades are named differently on every site, so this is free '
            'text rather than a list that would be wrong somewhere.',
        children: [
          TextField(
            controller: trade,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Trade',
              hintText: 'Plumbing, electrical, painting',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: person,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Person or firm (optional)',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(sheetContext).pop(true),
            child: const Text('Assign'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await StoreScope.read(context).assignSnag(
      snagId: snag.id,
      trade: trade.text,
      assignee: person.text,
      note: note.text,
    );
  }

  Future<void> _markFixed(BuildContext context, Snag snag) async {
    final result = await showModalBottomSheet<_EvidenceInput>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _EvidenceSheet(
        title: 'Mark "${snag.title}" fixed',
        blurb: 'This records that the trade says it is done. It does NOT '
            'close the snag: somebody still has to go back and re-inspect it, '
            'and until they do the closure report lists it as outstanding.',
        whoLabel: 'Who says it is fixed',
        dateLabel: 'Date the work was done, as stated',
        confirmLabel: 'Record it as fixed, awaiting re-inspection',
        defaultWho: snag.assignee.isNotEmpty ? snag.assignee : snag.trade,
      ),
    );
    if (result == null || !context.mounted) return;
    await StoreScope.read(context).markSnagFixed(
      snagId: snag.id,
      by: result.who,
      note: result.note,
      photoFile: result.photoFile,
      assertedFixedOn: result.assertedDate,
    );
  }

  Future<void> _reinspect(BuildContext context, Snag snag) async {
    final store = StoreScope.read(context);
    final result = await showModalBottomSheet<_EvidenceInput>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _EvidenceSheet(
        title: 'Re-inspect "${snag.title}"',
        blurb: 'Say what you found. A failed re-inspection stays in the trail '
            'for ever, including when it fails again.',
        whoLabel: 'Who re-inspected it',
        dateLabel: 'Date of the re-inspection, as stated',
        confirmLabel: 'Passed - close this snag',
        rejectLabel: 'Failed - back to the trade',
        defaultWho: store.settings.defaultInspector,
      ),
    );
    if (result == null || !context.mounted) return;
    await store.reinspectSnag(
      snagId: snag.id,
      passed: result.passed,
      inspector: result.who,
      note: result.note,
      photoFile: result.photoFile,
      assertedInspectedOn: result.assertedDate,
    );
  }

  Future<void> _reopen(BuildContext context, Snag snag) async {
    final by = TextEditingController(
      text: StoreScope.read(context).settings.defaultInspector,
    );
    final reason = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _SheetFrame(
        title: 'Reopen "${snag.title}"',
        blurb: 'The close stays in the trail. This is recorded after it, so '
            'the history reads: closed, then reopened.',
        children: [
          TextField(
            controller: by,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Who is reopening it'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: reason,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Why'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(sheetContext).pop(true),
            child: const Text('Reopen'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await StoreScope.read(context).reopenSnag(
      snagId: snag.id,
      by: by.text,
      reason: reason.text,
    );
  }
}

/// Opens the raise-a-snag sheet, optionally with a pin already placed.
Future<void> raiseSnagSheet(
  BuildContext context, {
  required String areaId,
  PlanPin? pin,
}) async {
  final store = StoreScope.read(context);
  final result = await showModalBottomSheet<_RaiseInput>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _RaiseSheet(
      pin: pin,
      defaultRaisedBy: store.settings.defaultInspector,
    ),
  );
  if (result == null || !context.mounted) return;
  await store.raiseSnag(
    areaId: areaId,
    title: result.title,
    detail: result.detail,
    raisedBy: result.raisedBy,
    severity: result.severity,
    pin: pin,
    photoFile: result.photoFile,
    assertedObservedOn: result.assertedDate,
  );
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({
    required this.title,
    required this.blurb,
    required this.children,
  });

  final String title;
  final String blurb;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(blurb, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

/// Picks a photograph and reports plainly when it could not be kept.
class PhotoField extends StatelessWidget {
  const PhotoField({
    required this.photoFile,
    required this.onChanged,
    super.key,
  });

  final String? photoFile;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final vault = VaultScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final stored = await vault.pickAndStore(ImageSource.camera);
                  if (stored == null) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text(
                          'No photograph was kept. Nothing has been attached.',
                        ),
                      ),
                    );
                    return;
                  }
                  onChanged(stored);
                },
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(photoFile == null ? 'Photo' : 'Replace photo'),
              ),
            ),
            if (photoFile != null) ...[
              const SizedBox(width: 12),
              TextButton(
                onPressed: () => onChanged(null),
                child: const Text('Remove'),
              ),
            ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            photoFile == null
                ? 'Optional. Photographs stay in this app\'s private folder on '
                      'this device and are never uploaded.'
                : 'Attached. The filename is a hash of the image, so it names '
                      'nobody and nothing.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _RaiseInput {
  const _RaiseInput({
    required this.title,
    required this.detail,
    required this.raisedBy,
    required this.severity,
    required this.photoFile,
    required this.assertedDate,
  });

  final String title;
  final String detail;
  final String raisedBy;
  final SnagSeverity severity;
  final String? photoFile;
  final DateTime? assertedDate;
}

class _RaiseSheet extends StatefulWidget {
  const _RaiseSheet({required this.pin, required this.defaultRaisedBy});

  final PlanPin? pin;
  final String defaultRaisedBy;

  @override
  State<_RaiseSheet> createState() => _RaiseSheetState();
}

class _RaiseSheetState extends State<_RaiseSheet> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _detail = TextEditingController();
  late final TextEditingController _raisedBy = TextEditingController(
    text: widget.defaultRaisedBy,
  );
  SnagSeverity _severity = SnagSeverity.minor;
  String? _photoFile;
  DateTime? _assertedDate;

  @override
  void dispose() {
    _title.dispose();
    _detail.dispose();
    _raisedBy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      title: 'Raise a snag',
      blurb: widget.pin == null
          ? 'Raised against the whole area. Attach a plan to the area to pin '
                'snags to a point on it.'
          : 'Pinned at ${widget.pin!.x}, ${widget.pin!.y} of '
                '${PlanPin.scale} on the area plan.',
      children: [
        TextField(
          controller: _title,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'What is wrong',
            hintText: 'Chipped tile at the threshold',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _detail,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Detail (optional)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _raisedBy,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Raised by'),
        ),
        const SizedBox(height: 16),
        Text(
          'How bad it is, in your words',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 6),
        SegmentedButton<SnagSeverity>(
          segments: [
            for (final severity in SnagSeverity.values)
              ButtonSegment<SnagSeverity>(
                value: severity,
                label: Text(severity.label),
              ),
          ],
          selected: {_severity},
          onSelectionChanged: (selection) =>
              setState(() => _severity = selection.first),
        ),
        const SizedBox(height: 4),
        Text(
          'A label you choose. It is not a classification from any standard '
          'and the app attaches no rule to it.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        PhotoField(
          photoFile: _photoFile,
          onChanged: (value) => setState(() => _photoFile = value),
        ),
        const SizedBox(height: 12),
        AssertedDateField(
          label: 'Date it was seen, as stated',
          value: _assertedDate,
          onChanged: (value) => setState(() => _assertedDate = value),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _title.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(
                  _RaiseInput(
                    title: _title.text,
                    detail: _detail.text,
                    raisedBy: _raisedBy.text,
                    severity: _severity,
                    photoFile: _photoFile,
                    assertedDate: _assertedDate,
                  ),
                ),
          child: const Text('Raise it'),
        ),
      ],
    );
  }
}

class _EvidenceInput {
  const _EvidenceInput({
    required this.who,
    required this.note,
    required this.photoFile,
    required this.assertedDate,
    required this.passed,
  });

  final String who;
  final String note;
  final String? photoFile;
  final DateTime? assertedDate;
  final bool passed;
}

/// Shared by "marked fixed" and "re-inspected". When [rejectLabel] is given
/// the sheet offers two outcomes and has no default: the person has to say
/// whether it passed or failed.
class _EvidenceSheet extends StatefulWidget {
  const _EvidenceSheet({
    required this.title,
    required this.blurb,
    required this.whoLabel,
    required this.dateLabel,
    required this.confirmLabel,
    required this.defaultWho,
    this.rejectLabel,
  });

  final String title;
  final String blurb;
  final String whoLabel;
  final String dateLabel;
  final String confirmLabel;
  final String? rejectLabel;
  final String defaultWho;

  @override
  State<_EvidenceSheet> createState() => _EvidenceSheetState();
}

class _EvidenceSheetState extends State<_EvidenceSheet> {
  late final TextEditingController _who = TextEditingController(
    text: widget.defaultWho,
  );
  final TextEditingController _note = TextEditingController();
  String? _photoFile;
  DateTime? _assertedDate;

  @override
  void dispose() {
    _who.dispose();
    _note.dispose();
    super.dispose();
  }

  void _finish(bool passed) => Navigator.of(context).pop(
    _EvidenceInput(
      who: _who.text,
      note: _note.text,
      photoFile: _photoFile,
      assertedDate: _assertedDate,
      passed: passed,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final needsName = _who.text.trim().isEmpty;
    return _SheetFrame(
      title: widget.title,
      blurb: widget.blurb,
      children: [
        TextField(
          controller: _who,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: widget.whoLabel),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'What you found'),
        ),
        const SizedBox(height: 16),
        PhotoField(
          photoFile: _photoFile,
          onChanged: (value) => setState(() => _photoFile = value),
        ),
        const SizedBox(height: 12),
        AssertedDateField(
          label: widget.dateLabel,
          value: _assertedDate,
          onChanged: (value) => setState(() => _assertedDate = value),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: needsName ? null : () => _finish(true),
          child: Text(widget.confirmLabel),
        ),
        if (widget.rejectLabel != null) ...[
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: needsName ? null : () => _finish(false),
            child: Text(widget.rejectLabel!),
          ),
        ],
      ],
    );
  }
}
