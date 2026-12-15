import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/chain.dart';
import '../domain/dates.dart';
import '../domain/project.dart';
import 'app_scope.dart';
import 'area_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// Project details, the defect-liability parameters, and the integrity check.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final SnagStoreControllers _fields;
  ChainCheck? _lastCheck;

  @override
  void initState() {
    super.initState();
    _fields = SnagStoreControllers(StoreScope.read(context).settings);
  }

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final liability = store.settings.defectLiability;
    final check = _lastCheck;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (store.readOnlyReason != null)
              AlarmBanner(
                title: 'Nothing is being recorded',
                body: store.readOnlyReason!,
              ),
            const SectionHeading(
              'This job',
              note: 'Printed at the head of the closure report. A sign-off '
                  'pins a digest of these, so changing them after a client has '
                  'signed is reported on the report itself.',
            ),
            TextField(
              controller: _fields.project,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Project'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _fields.contractor,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Contractor handing over',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _fields.client,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Client'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _fields.inspector,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Usual inspector (pre-fills the forms)',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: store.isReadOnly
                  ? null
                  : () => store.updateSettings(
                      store.settings.copyWith(
                        projectName: _fields.project.text.trim(),
                        contractorName: _fields.contractor.text.trim(),
                        clientName: _fields.client.text.trim(),
                        defaultInspector: _fields.inspector.text.trim(),
                      ),
                    ),
              child: const Text('Save the job details'),
            ),

            SectionHeading(
              'Defect-liability period - ${DefectLiability.label}',
              note: DefectLiability.explanation,
            ),
            if (!liability.isStated)
              const AlarmBanner(
                title: 'Not confirmed',
                tone: AlarmTone.unverified,
                body: 'Until a period is entered and confirmed against the '
                    'contract, every closure report is stamped DRAFT and '
                    'sign-off is refused.',
              ),
            TextField(
              controller: _fields.months,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Period in whole months, as the contract says',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _fields.clause,
              decoration: const InputDecoration(
                labelText: 'Where the contract says so',
                hintText: 'Clause 14.3, Annexure B',
              ),
            ),
            const SizedBox(height: 12),
            AssertedDateField(
              label: 'The period runs from',
              value: liability.startsOn,
              onChanged: (value) => store.updateSettings(
                store.settings.copyWith(
                  defectLiability: liability.copyWith(
                    startsOn: value,
                    clearStartsOn: value == null,
                    confirmedAgainstContract: false,
                  ),
                ),
              ),
            ),
            if (liability.endsOn != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'On the figures entered, the period would end on '
                  '${readableDate(liability.endsOn!)}. That is arithmetic on '
                  'your numbers, not advice.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: liability.confirmedAgainstContract,
              onChanged: store.isReadOnly
                  ? null
                  : (value) {
                      final months = int.tryParse(_fields.months.text.trim());
                      store.updateSettings(
                        store.settings.copyWith(
                          defectLiability: liability.copyWith(
                            months: months,
                            clearMonths: months == null,
                            contractReference: _fields.clause.text.trim(),
                            confirmedAgainstContract: value ?? false,
                          ),
                        ),
                      );
                    },
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text(
                'I have read these figures off the contract for this job',
              ),
              subtitle: const Text(
                'Ticking this is what lifts the DRAFT stamp. SnagPin cannot '
                'check the contract; only you can.',
              ),
            ),

            const SectionHeading(
              'Register integrity',
              note: 'Re-walks every record and re-hashes it.',
            ),
            if (check != null)
              AlarmBanner(
                title: check.intact ? 'Intact' : 'Check this',
                tone: check.intact ? AlarmTone.good : AlarmTone.bad,
                body: check.summary,
              ),
            Text(
              ChainCheck.limits,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => setState(() => _lastCheck = store.verify()),
              icon: const Icon(Icons.verified_outlined),
              label: const Text('Verify the whole register'),
            ),

            const SectionHeading(
              'Where the data is',
              note: 'Everything is on this device. There is no account, no '
                  'server and no sync, and the app makes no network calls at '
                  'all. Anyone who can unlock this device, or who can read an '
                  'unencrypted backup of it, can read the register and the '
                  'photographs.',
            ),
            if (store.rawOnFailure != null)
              OutlinedButton.icon(
                onPressed: () => _shareRaw(context, store.rawOnFailure!),
                icon: const Icon(Icons.bug_report_outlined),
                label: const Text('Export the store that would not load'),
              ),
            Text(
              'There is no "clear everything" button. This register is the '
              'evidence in a defect dispute, and software that can erase it in '
              'one tap is software that will. Remove the app, or the device '
              'backup, if you need the data gone.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareRaw(BuildContext context, String raw) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await SharePlus.instance.share(
        ShareParams(text: raw, subject: 'SnagPin store that would not load'),
      );
    } on Object {
      await Clipboard.setData(ClipboardData(text: raw));
      messenger.showSnackBar(
        const SnackBar(content: Text('Copied to the clipboard instead.')),
      );
    }
  }
}

/// The text controllers for the settings form.
class SnagStoreControllers {
  SnagStoreControllers(ProjectSettings settings)
    : project = TextEditingController(text: settings.projectName),
      contractor = TextEditingController(text: settings.contractorName),
      client = TextEditingController(text: settings.clientName),
      inspector = TextEditingController(text: settings.defaultInspector),
      months = TextEditingController(
        text: settings.defectLiability.months?.toString() ?? '',
      ),
      clause = TextEditingController(
        text: settings.defectLiability.contractReference,
      );

  final TextEditingController project;
  final TextEditingController contractor;
  final TextEditingController client;
  final TextEditingController inspector;
  final TextEditingController months;
  final TextEditingController clause;

  void dispose() {
    project.dispose();
    contractor.dispose();
    client.dispose();
    inspector.dispose();
    months.dispose();
    clause.dispose();
  }
}
