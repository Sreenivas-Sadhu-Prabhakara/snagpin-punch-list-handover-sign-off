import 'package:flutter/material.dart';

import '../domain/closure_report.dart';
import '../domain/register.dart';
import 'app_scope.dart';
import 'area_screen.dart';
import 'handover_screen.dart';
import 'settings_screen.dart';
import 'snag_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// The shell: areas, snags, handover.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final report = store.report();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          store.settings.projectName.isEmpty
              ? 'SnagPin'
              : store.settings.projectName,
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SettingsScreen(),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (store.readOnlyReason != null)
              AlarmBanner(
                title: 'Nothing is being recorded',
                body: store.readOnlyReason!,
              ),
            if (store.saveError != null)
              AlarmBanner(
                title: 'The last record was not saved',
                body: store.saveError!,
              ),
            if (store.register.replayProblems.isNotEmpty)
              AlarmBanner(
                title: 'The register did not replay cleanly',
                body: store.register.replayProblems.join('\n'),
              ),
            switch (_tab) {
              0 => _AreasTab(report: report),
              1 => _SnagsTab(register: store.register),
              _ => HandoverPanel(report: report),
            },
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view),
            label: 'Areas',
          ),
          NavigationDestination(
            icon: Icon(Icons.push_pin_outlined),
            selectedIcon: Icon(Icons.push_pin),
            label: 'Snags',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_turned_in_outlined),
            selectedIcon: Icon(Icons.assignment_turned_in),
            label: 'Handover',
          ),
        ],
      ),
    );
  }
}

class _AreasTab extends StatelessWidget {
  const _AreasTab({required this.report});

  final ClosureReport report;

  Future<void> _addArea(BuildContext context) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add an area'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Area name',
            hintText: 'Unit 302 bedroom 1',
          ),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    await StoreScope.read(context).addArea(name);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(
          'Inspection coverage',
          note:
              '${report.inspectedAreaCount} of ${report.areaCount} areas have '
              'a recorded inspection. An area nobody has walked is reported as '
              'NOT INSPECTED, whether or not snags were raised in it.',
        ),
        if (report.coverage.isEmpty)
          const NothingRecorded(
            'No areas yet. Add the rooms, floors or units this walkthrough '
            'covers. Until an area exists, nothing can be inspected or pinned.',
          )
        else
          ...report.coverage.map(
            (coverage) => CoverageTile(
              coverage: coverage,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AreaScreen(areaId: coverage.area.id),
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: store.isReadOnly ? null : () => _addArea(context),
          icon: const Icon(Icons.add),
          label: const Text('Add an area'),
        ),
      ],
    );
  }
}

class _SnagsTab extends StatelessWidget {
  const _SnagsTab({required this.register});

  final Register register;

  List<Snag> _sorted(List<Snag> snags) {
    final ordered = [...snags];
    ordered.sort((a, b) {
      final severity = b.severity.index.compareTo(a.severity.index);
      if (severity != 0) return severity;
      return a.raisedAt.compareTo(b.raisedAt);
    });
    return ordered;
  }

  Widget _group(BuildContext context, String title, String note, List<Snag> snags) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading('$title (${snags.length})', note: note),
        if (snags.isEmpty)
          NothingRecorded('No snags in this state.')
        else
          ..._sorted(snags).map(
            (snag) => SnagTile(
              snag: snag,
              areaName: register.areas[snag.areaId]?.name ?? 'unknown area',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SnagScreen(snagId: snag.id),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (register.snagList.isEmpty) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeading('Snags'),
          NothingRecorded(
            'No snags have been raised. That says nothing about the property: '
            'see the Areas tab for which areas anybody has actually walked.',
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _group(
          context,
          'Awaiting re-inspection',
          'A trade has said these are done. Nobody has been back to look, so '
              'they are NOT closed.',
          register.awaitingReinspection,
        ),
        _group(
          context,
          'Open',
          'Raised, assigned, failed re-inspection or reopened.',
          register.openSnags,
        ),
        _group(
          context,
          'Closed',
          'Re-inspected and passed.',
          register.closedSnags,
        ),
      ],
    );
  }
}
