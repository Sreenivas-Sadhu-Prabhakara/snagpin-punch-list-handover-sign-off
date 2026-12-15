import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/dates.dart';
import '../domain/records.dart';
import '../domain/register.dart';
import 'app_scope.dart';
import 'snag_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// One area: its plan, the pins on it, its inspection history and its snags.
class AreaScreen extends StatelessWidget {
  const AreaScreen({required this.areaId, super.key});

  final String areaId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final area = store.register.areas[areaId];
    if (area == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Area not found')),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: AlarmBanner(
            title: 'This area is not in the register',
            body: 'It was never added, or the stored register is damaged. '
                'Nothing has been removed by this app.',
          ),
        ),
      );
    }
    final snags = store.register.snagsInArea(areaId);
    final pinned = snags
        .where((snag) => snag.raised.pin != null)
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(title: Text(area.name)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (store.readOnlyReason != null)
              AlarmBanner(
                title: 'Nothing is being recorded',
                body: store.readOnlyReason!,
              ),
            if (!area.wasInspected)
              const AlarmBanner(
                title: 'Not inspected',
                body: 'No inspection of this area has been recorded. Raising '
                    'snags is not the same as inspecting: the closure report '
                    'will say NOT INSPECTED until somebody records a '
                    'walkthrough here.',
              ),
            _PlanSection(area: area, pinned: pinned),
            SectionHeading(
              'Inspections (${area.inspections.length})',
              note: 'Each one says somebody walked this area and looked. This '
                  'is what the closure report counts as coverage.',
            ),
            if (area.inspections.isEmpty)
              const NothingRecorded('No inspection of this area recorded.')
            else
              ...area.inspections.map(
                (record) => TrailTile(record: record),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: store.isReadOnly
                  ? null
                  : () => _recordInspection(context, area),
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Record an inspection of this area'),
            ),
            SectionHeading('Snags here (${snags.length})'),
            if (snags.isEmpty)
              const NothingRecorded(
                'No snags recorded in this area. That means nothing was '
                'written down, not that the area is free of defects.',
              )
            else
              ...snags.map(
                (snag) => SnagTile(
                  snag: snag,
                  areaName: area.name,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SnagScreen(snagId: snag.id),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: store.isReadOnly
                  ? null
                  : () => raiseSnagSheet(context, areaId: areaId),
              icon: const Icon(Icons.add_alert_outlined),
              label: const Text('Raise a snag in this area'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _recordInspection(BuildContext context, Area area) async {
    final store = StoreScope.read(context);
    final result = await showModalBottomSheet<_InspectionInput>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _InspectionSheet(
        areaName: area.name,
        defaultInspector: store.settings.defaultInspector,
      ),
    );
    if (result == null || !context.mounted) return;
    await store.recordAreaInspection(
      areaId: area.id,
      inspector: result.inspector,
      note: result.note,
      assertedInspectedOn: result.assertedDate,
    );
  }
}

class _PlanSection extends StatelessWidget {
  const _PlanSection({required this.area, required this.pinned});

  final Area area;
  final List<Snag> pinned;

  Future<void> _attach(BuildContext context, ImageSource source) async {
    final vault = VaultScope.of(context);
    final store = StoreScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!vault.isAvailable) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'This device gave SnagPin no private folder, so plans and photos '
            'cannot be kept here.',
          ),
        ),
      );
      return;
    }
    final stored = await vault.pickAndStore(source);
    if (stored == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('No plan was attached. Nothing has been recorded.'),
        ),
      );
      return;
    }
    await store.attachPlan(areaId: area.id, imageFile: stored);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final vault = VaultScope.of(context);
    final planName = area.planImageFile;
    final file = planName == null ? null : vault.fileFor(planName);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(
          'Floor plan or photo',
          note: planName == null
              ? 'Attach one to pin snags to a point. Snags can still be raised '
                    'against the whole area without a plan.'
              : 'Tap the plan to pin a new snag. Tap a pin to open it.',
        ),
        if (planName != null && file == null)
          const AlarmBanner(
            title: 'The attached plan is missing',
            body: 'A plan was attached but its file is no longer in the app '
                'folder. The pins are still recorded; the image behind them '
                'is gone. Attach it again.',
          ),
        if (file != null)
          _PinnablePlan(
            file: file,
            pinned: pinned,
            onPin: store.isReadOnly
                ? null
                : (pin) => raiseSnagSheet(
                    context,
                    areaId: area.id,
                    pin: pin,
                  ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: store.isReadOnly
                    ? null
                    : () => _attach(context, ImageSource.gallery),
                icon: const Icon(Icons.image_outlined),
                label: Text(planName == null ? 'Attach a plan' : 'Replace'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: store.isReadOnly
                    ? null
                    : () => _attach(context, ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Photograph'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PinnablePlan extends StatelessWidget {
  const _PinnablePlan({
    required this.file,
    required this.pinned,
    required this.onPin,
  });

  final File file;
  final List<Snag> pinned;
  final void Function(PlanPin pin)? onPin;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          onTapUp: onPin == null
              ? null
              : (details) {
                  final box = context.findRenderObject() as RenderBox?;
                  if (box == null) return;
                  final size = box.size;
                  onPin!(
                    PlanPin(
                      (details.localPosition.dx / size.width * PlanPin.scale)
                          .round()
                          .clamp(0, PlanPin.scale),
                      (details.localPosition.dy / size.height * PlanPin.scale)
                          .round()
                          .clamp(0, PlanPin.scale),
                    ),
                  );
                },
          child: Stack(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width),
                child: Image.file(
                  file,
                  width: width,
                  fit: BoxFit.fitWidth,
                  errorBuilder: (_, _, _) => const AlarmBanner(
                    title: 'The plan could not be shown',
                    body: 'The file is there but could not be decoded. The '
                        'pins are still recorded.',
                  ),
                ),
              ),
              for (final snag in pinned)
                Positioned(
                  left: snag.raised.pin!.x / PlanPin.scale * width - 16,
                  top: snag.raised.pin!.y / PlanPin.scale * width - 16,
                  child: Tooltip(
                    message: '${snag.title} - ${snag.state.label}',
                    child: Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppTheme.stateInk(snag.state, scheme),
                          width: 3,
                        ),
                      ),
                      child: Icon(
                        snag.state == SnagState.closed
                            ? Icons.check
                            : Icons.priority_high,
                        size: 18,
                        color: AppTheme.stateInk(snag.state, scheme),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _InspectionInput {
  const _InspectionInput(this.inspector, this.note, this.assertedDate);

  final String inspector;
  final String note;
  final DateTime? assertedDate;
}

class _InspectionSheet extends StatefulWidget {
  const _InspectionSheet({
    required this.areaName,
    required this.defaultInspector,
  });

  final String areaName;
  final String defaultInspector;

  @override
  State<_InspectionSheet> createState() => _InspectionSheetState();
}

class _InspectionSheetState extends State<_InspectionSheet> {
  late final TextEditingController _inspector = TextEditingController(
    text: widget.defaultInspector,
  );
  final TextEditingController _note = TextEditingController();
  DateTime? _assertedDate;

  @override
  void dispose() {
    _inspector.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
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
          Text(
            'Record an inspection of ${widget.areaName}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'This says somebody walked this area and looked at it. It is a '
            'different record from a snag, and it is the only thing the '
            'closure report counts as coverage.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _inspector,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Who inspected it',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
            ),
          ),
          const SizedBox(height: 12),
          AssertedDateField(
            label: 'Date of the walkthrough, as stated',
            value: _assertedDate,
            onChanged: (value) => setState(() => _assertedDate = value),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _inspector.text.trim().isEmpty
                ? null
                : () => Navigator.of(context).pop(
                    _InspectionInput(
                      _inspector.text,
                      _note.text,
                      _assertedDate,
                    ),
                  ),
            child: const Text('Record it'),
          ),
        ],
      ),
    );
  }
}

/// A date the person asserts, kept visibly apart from the device clock.
class AssertedDateField extends StatelessWidget {
  const AssertedDateField({
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: value ?? today,
              firstDate: DateTime(today.year - 10),
              // A date in the future cannot be a date something was observed
              // or done, so it cannot be picked.
              lastDate: today,
            );
            if (picked != null) onChanged(dateOnly(picked));
          },
          icon: const Icon(Icons.event_outlined),
          label: Text(
            value == null ? '$label: not stated' : '$label: ${readableDate(value!)}',
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Optional, and it is a claim, not a fact. The time the record was '
            'written comes from the device clock and cannot be changed.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
