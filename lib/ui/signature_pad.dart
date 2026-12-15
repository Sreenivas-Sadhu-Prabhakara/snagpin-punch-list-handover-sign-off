import 'package:flutter/material.dart';

import '../domain/signature.dart';

/// The box the client draws in.
///
/// Held at the 2:1 shape the stored coordinate box uses, so a signature drawn
/// on a phone and one drawn on a tablet are stored and printed identically.
///
/// The caption under it is not decoration: it is the honest account of what
/// the drawing shows, and it is on screen while the person signs, not buried
/// in a help page.
class SignaturePad extends StatefulWidget {
  const SignaturePad({required this.onChanged, super.key});

  final ValueChanged<CapturedSignature> onChanged;

  @override
  State<SignaturePad> createState() => SignaturePadState();
}

class SignaturePadState extends State<SignaturePad> {
  final List<List<SignaturePoint>> _strokes = [];

  void clear() {
    setState(_strokes.clear);
    widget.onChanged(const CapturedSignature.empty());
  }

  SignaturePoint _toBox(Offset local, Size size) {
    final x = (local.dx / size.width * CapturedSignature.boxWidth).round();
    final y = (local.dy / size.height * CapturedSignature.boxHeight).round();
    return SignaturePoint(
      x.clamp(0, CapturedSignature.boxWidth),
      y.clamp(0, CapturedSignature.boxHeight),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio:
              CapturedSignature.boxWidth / CapturedSignature.boxHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  border: Border.all(color: scheme.outline),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (details) => setState(() {
                    _strokes.add([_toBox(details.localPosition, size)]);
                  }),
                  onPanUpdate: (details) => setState(() {
                    if (_strokes.isEmpty) _strokes.add([]);
                    _strokes.last.add(_toBox(details.localPosition, size));
                  }),
                  onPanEnd: (_) =>
                      widget.onChanged(CapturedSignature(_copyStrokes())),
                  child: CustomPaint(
                    painter: _SignaturePainter(
                      strokes: _strokes,
                      ink: scheme.onSurface,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Text(
          CapturedSignature.whatItProves,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  List<List<SignaturePoint>> _copyStrokes() => [
    for (final stroke in _strokes) List<SignaturePoint>.unmodifiable(stroke),
  ];
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter({required this.strokes, required this.ink});

  final List<List<SignaturePoint>> strokes;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint()
      ..color = ink
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final scaleX = size.width / CapturedSignature.boxWidth;
    final scaleY = size.height / CapturedSignature.boxHeight;
    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      final path = Path()
        ..moveTo(stroke.first.x * scaleX, stroke.first.y * scaleY);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.x * scaleX, point.y * scaleY);
      }
      canvas.drawPath(path, brush);
    }
  }

  @override
  bool shouldRepaint(_SignaturePainter oldDelegate) => true;
}

/// Draws a stored signature, for the trail and the report preview.
class SignatureView extends StatelessWidget {
  const SignatureView({required this.signature, super.key});

  final CapturedSignature signature;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (signature.isEmpty) {
      return Text(
        'No signature was drawn.',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return AspectRatio(
      aspectRatio: CapturedSignature.boxWidth / CapturedSignature.boxHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: scheme.outline),
          borderRadius: BorderRadius.circular(12),
        ),
        child: CustomPaint(
          painter: _SignaturePainter(
            strokes: signature.strokes,
            ink: scheme.onSurface,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}
