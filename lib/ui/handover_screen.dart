import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data/report_export.dart';
import '../domain/chain.dart';
import '../domain/closure_report.dart';
import '../domain/dates.dart';
import '../domain/project.dart';
import '../domain/signature.dart';
import 'app_scope.dart';
import 'signature_pad.dart';
import 'signoff_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// The handover tab: where the job stands, what is outstanding, and the
/// closure report.
class HandoverPanel extends StatelessWidget {
  const HandoverPanel({required this.report, super.key});

  final ClosureReport report;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final signOff = report.signOff;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (report.isDraft)
          AlarmBanner(
            title: 'DRAFT - not for issue',
            body: report.signOffRefusedBecause ?? '',
          ),
        AlarmBanner(
          title: report.status.headline,
          tone: switch (report.status) {
            HandoverStatus.signedAndClear => AlarmTone.good,
            HandoverStatus.readyForSignOff => AlarmTone.good,
            HandoverStatus.signedWithOutstandingItems => AlarmTone.bad,
            HandoverStatus.notReady => AlarmTone.bad,
          },
          body: report.verdict,
        ),
        SectionHeading(
          'Outstanding items (${report.blockers.length})',
          note: 'Everything that keeps this handover from being complete.',
        ),
        if (report.blockers.isEmpty)
          const NothingRecorded(
            'Nothing outstanding at the time this was produced.',
          )
        else
          ...report.blockers.map(
            (blocker) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2, right: 8),
                    child: Icon(Icons.error_outline, size: 20),
                  ),
                  Expanded(child: Text(blocker.message)),
                ],
              ),
            ),
          ),
        SectionHeading(
          'Inspection coverage',
          note: ClosureReport.coverageCaveat,
        ),
        ...report.coverage.map(
          (coverage) => CoverageTile(coverage: coverage),
        ),
        SectionHeading('Defect liability'),
        Text(store.settings.defectLiability.reportLine),
        const SizedBox(height: 8),
        Text(
          DefectLiability.explanation,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        SectionHeading('Register integrity'),
        Text(report.chainCheck.summary),
        const SizedBox(height: 8),
        Text(
          ChainCheck.limits,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        SectionHeading('Sign-off'),
        if (signOff == null)
          Text(
            'No sign-off has been recorded. '
            '${CapturedSignature.whatItProves}',
            style: Theme.of(context).textTheme.bodyMedium,
          )
        else ...[
          Text('${signOff.body.signerName} (${signOff.body.signerRole})'),
          const SizedBox(height: 4),
          Text(
            'Drawn on this device at '
            '${readableDateTime(signOff.signedAtDeviceClock)}. Record '
            '${signOff.record.seq}.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          SignatureView(signature: signOff.body.signature),
          const SizedBox(height: 8),
          Text(
            CapturedSignature.whatItProves,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: store.isReadOnly || report.isDraft
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SignOffScreen(),
                  ),
                ),
          icon: const Icon(Icons.draw_outlined),
          label: Text(
            signOff == null
                ? 'Capture the client sign-off'
                : 'Capture another sign-off',
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _share(context),
          icon: const Icon(Icons.ios_share),
          label: const Text('Share the closure report'),
        ),
        const SizedBox(height: 8),
        Text(
          'The report goes out as a single HTML file with nothing linked from '
          'it: open it in any browser and print it or save it as PDF. It is '
          'laid out for A4. Photographs stay on this device and are named, not '
          'attached.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _share(BuildContext context) async {
    final store = StoreScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final html = store.reportHtml();
    final path = await ReportExport.write(html);
    if (path == null) {
      await Clipboard.setData(ClipboardData(text: html));
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'This device would not let SnagPin write the file, so the report '
            'has been copied to the clipboard instead.',
          ),
        ),
      );
      return;
    }
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path, mimeType: 'text/html')],
          subject: store.settings.projectName.isEmpty
              ? 'Handover closure report'
              : 'Handover closure report - ${store.settings.projectName}',
        ),
      );
    } on Object {
      await Clipboard.setData(ClipboardData(text: html));
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'No app took the file. The report has been copied to the '
            'clipboard instead.',
          ),
        ),
      );
    }
  }
}
