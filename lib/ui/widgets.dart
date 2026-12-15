import 'package:flutter/material.dart';

import '../domain/chain.dart';
import '../domain/closure_report.dart';
import '../domain/dates.dart';
import '../domain/records.dart';
import '../domain/register.dart';
import 'theme.dart';

/// A snag's state, in words and in colour. The words come first: the app never
/// relies on a reader telling two colours apart.
class StateChip extends StatelessWidget {
  const StateChip({required this.state, super.key});

  final SnagState state;

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.stateInk(state, Theme.of(context).colorScheme);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: ink, width: 1.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        state.label,
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(color: ink, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// One snag in a list.
class SnagTile extends StatelessWidget {
  const SnagTile({
    required this.snag,
    required this.areaName,
    required this.onTap,
    super.key,
  });

  final Snag snag;
  final String areaName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final history = snag.historyLine;
    return ListTile(
      onTap: onTap,
      title: Text(snag.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          Text('$areaName  -  ${snag.severity.label}'),
          if (history.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                history,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 6),
          StateChip(state: snag.state),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      isThreeLine: true,
    );
  }
}

/// One line of a snag's trail. Shows the recording time and, separately and
/// clearly labelled, any date the person asserted.
class TrailTile extends StatelessWidget {
  const TrailTile({required this.record, super.key});

  final ChainedRecord record;

  @override
  Widget build(BuildContext context) {
    final body = record.body;
    final asserted = switch (body) {
      SnagRaised(:final assertedObservedOn) => assertedObservedOn,
      SnagMarkedFixed(:final assertedFixedOn) => assertedFixedOn,
      SnagReinspected(:final assertedInspectedOn) => assertedInspectedOn,
      AreaInspected(:final assertedInspectedOn) => assertedInspectedOn,
      _ => null,
    };
    final note = switch (body) {
      SnagAssigned(:final note) => note,
      SnagMarkedFixed(:final note) => note,
      SnagReinspected(:final note) => note,
      SnagReopened(:final reason) => reason,
      AreaInspected(:final note) => note,
      _ => '',
    };
    final small = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 36,
                child: Text(
                  '${record.seq}',
                  style: small?.copyWith(fontFeatures: const []),
                ),
              ),
              Expanded(
                child: Text(
                  body.trailLine,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
          if (note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 36, top: 2),
              child: Text(note, style: small),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 36, top: 4),
            child: Text(
              'Recorded by the device clock: '
              '${readableDateTime(record.recordedAt)}'
              '${asserted == null ? '' : '   -   date stated by the person: ${readableDate(asserted)}'}',
              style: small,
            ),
          ),
        ],
      ),
    );
  }
}

/// The inspection coverage of one area, stated the way the closure report
/// states it. Same sentence in both places on purpose.
class CoverageTile extends StatelessWidget {
  const CoverageTile({required this.coverage, this.onTap, super.key});

  final AreaCoverage coverage;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = coverage.wasInspected
        ? scheme.onSurfaceVariant
        : AppTheme.stateInk(SnagState.open, scheme);
    return ListTile(
      onTap: onTap,
      title: Text(coverage.area.name),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          coverage.statement,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: ink),
        ),
      ),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      isThreeLine: true,
    );
  }
}

/// A labelled section heading inside a scrolling screen.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.text, {this.note, super.key});

  final String text;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: Theme.of(context).textTheme.titleMedium),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                note!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

/// Shown instead of an empty list. Never says "all clear": an empty list in
/// this app means nothing was recorded, which is a different thing.
class NothingRecorded extends StatelessWidget {
  const NothingRecorded(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
    );
  }
}
