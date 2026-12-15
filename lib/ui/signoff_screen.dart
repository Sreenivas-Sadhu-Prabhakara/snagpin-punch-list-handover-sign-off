import 'package:flutter/material.dart';

import '../domain/closure_report.dart';
import '../domain/records.dart';
import '../domain/signature.dart';
import 'app_scope.dart';
import 'signature_pad.dart';
import 'theme.dart';
import 'widgets.dart';

/// Captures the handover sign-off.
///
/// The screen shows, above the signing box, exactly what is still outstanding
/// and exactly what a drawn signature does and does not show. A client signing
/// here has been told both; the sign-off record keeps the words they ticked.
class SignOffScreen extends StatefulWidget {
  const SignOffScreen({super.key});

  @override
  State<SignOffScreen> createState() => _SignOffScreenState();
}

class _SignOffScreenState extends State<SignOffScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _role = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final GlobalKey<SignaturePadState> _pad = GlobalKey<SignaturePadState>();
  CapturedSignature _signature = const CapturedSignature.empty();
  bool _acknowledged = false;
  String? _refusal;

  @override
  void dispose() {
    _name.dispose();
    _role.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final store = StoreScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final outcome = await store.recordSignOff(
      signerName: _name.text,
      signerRole: _role.text,
      signature: _signature,
      note: _note.text,
    );
    if (!outcome.ok) {
      setState(() => _refusal = outcome.refusal);
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Sign-off recorded as record ${outcome.record!.seq}. It cannot be '
          'edited or removed.',
        ),
      ),
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final report = store.report();
    final outstanding = report.blockers
        .where((b) => b.kind != BlockerKind.noSignOff)
        .toList(growable: false);
    final canSubmit =
        _acknowledged &&
        !_signature.isEmpty &&
        _name.text.trim().isNotEmpty &&
        _role.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Handover sign-off')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (_refusal != null)
              AlarmBanner(title: 'Not recorded', body: _refusal!),
            if (report.isDraft)
              AlarmBanner(
                title: 'DRAFT - sign-off is refused',
                body: report.signOffRefusedBecause ?? '',
              ),
            if (outstanding.isEmpty)
              const AlarmBanner(
                tone: AlarmTone.good,
                title: 'Nothing outstanding',
                body: 'Every area has a recorded inspection and every snag '
                    'raised has been re-inspected and closed.',
              )
            else
              AlarmBanner(
                title: '${outstanding.length} item(s) outstanding',
                body:
                    '${outstanding.map((b) => b.message).join('\n\n')}\n\n'
                    'A client may still sign with these listed. The signature '
                    'does not close them: the closure report will say SIGNED '
                    'WITH ITEMS OUTSTANDING and list every one.',
              ),
            SectionHeading(
              'Who is signing',
              note: 'The name and role are typed by whoever is operating this '
                  'device. SnagPin does not check either of them.',
            ),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _role,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Role they are signing in',
                hintText: 'Owner, owner\'s representative, architect',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Anything the signer wants recorded (optional)',
              ),
            ),
            const SectionHeading('Signature'),
            SignaturePad(
              key: _pad,
              onChanged: (signature) =>
                  setState(() => _signature = signature),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () {
                _pad.currentState?.clear();
                setState(() => _signature = const CapturedSignature.empty());
              },
              icon: const Icon(Icons.backspace_outlined),
              label: const Text('Clear the box'),
            ),
            const SizedBox(height: 20),
            CheckboxListTile(
              value: _acknowledged,
              onChanged: (value) =>
                  setState(() => _acknowledged = value ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Read to the signer and ticked by them'),
              subtitle: const Text(HandoverSignedOff.acknowledgementText),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: canSubmit ? _submit : null,
              icon: const Icon(Icons.lock_outline),
              label: const Text('Record the sign-off'),
            ),
            const SizedBox(height: 8),
            Text(
              'Once recorded it cannot be edited or removed. A later change of '
              'mind is recorded as a new record, after it.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
