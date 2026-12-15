/// A signature drawn with a finger or stylus on the device, stored as the
/// strokes that were drawn.
///
/// Read [CapturedSignature.whatItProves] before using this anywhere. It is the
/// single most over-claimed thing in handover software and this app does not
/// claim it.
library;

/// One point of one stroke, in a 1000 x 500 box.
///
/// Integers, not floats: the signature goes into a hash chain, and a binary
/// float that round-trips through JSON differently on another device would
/// break the chain for no reason.
class SignaturePoint {
  const SignaturePoint(this.x, this.y);

  final int x;
  final int y;

  Map<String, Object?> toJson() => {'x': x, 'y': y};

  static SignaturePoint fromJson(Object? json) {
    if (json is! Map) throw const FormatException('signature point is not an object');
    final x = json['x'];
    final y = json['y'];
    if (x is! int || y is! int) {
      throw const FormatException('signature point has non-integer coordinates');
    }
    return SignaturePoint(x, y);
  }
}

/// The strokes of one signature.
class CapturedSignature {
  const CapturedSignature(this.strokes);

  const CapturedSignature.empty() : strokes = const [];

  /// Each stroke is one pen-down to pen-up.
  final List<List<SignaturePoint>> strokes;

  /// The box the coordinates are in. The signing pad is held at this 2:1
  /// shape on every device, so a signature drawn on a tablet and one drawn on
  /// a phone store the same way and print the same way.
  static const int boxWidth = 1000;
  static const int boxHeight = 500;

  bool get isEmpty => strokes.every((stroke) => stroke.isEmpty);

  int get pointCount =>
      strokes.fold(0, (total, stroke) => total + stroke.length);

  /// The honest statement. Shown next to every captured signature, printed on
  /// the closure report, and repeated in the README and the docs page.
  ///
  /// Nowhere in this app may a drawn signature be described as verified,
  /// authenticated, or binding in law. A test enforces the exact phrases.
  static const String whatItProves =
      'A signature drawn here shows that someone drew it on this device at '
      'the recorded time. It does not check who they are. SnagPin has no way '
      'to confirm the signer is the person named, that they had authority to '
      'sign, or that they read what they signed. The name, role and time '
      'beside the signature are what the person operating the device entered. '
      'If identity matters, keep whatever your contract requires as well: a '
      'wet-ink copy, photo identification, or a witness.';

  Map<String, Object?> toJson() => {
    'boxWidth': boxWidth,
    'boxHeight': boxHeight,
    'strokes': [
      for (final stroke in strokes) [for (final point in stroke) point.toJson()],
    ],
  };

  static CapturedSignature fromJson(Object? json) {
    if (json == null) return const CapturedSignature.empty();
    if (json is! Map) throw const FormatException('signature is not an object');
    final strokes = json['strokes'];
    if (strokes is! List) throw const FormatException('signature has no strokes');
    return CapturedSignature([
      for (final stroke in strokes)
        if (stroke is List)
          [for (final point in stroke) SignaturePoint.fromJson(point)]
        else
          throw const FormatException('signature stroke is not a list'),
    ]);
  }

  /// Part of the hashed canonical form of a sign-off record, so the drawing
  /// cannot be swapped for another one without breaking the chain.
  String canonicalV1() {
    final buf = StringBuffer('box:${boxWidth}x$boxHeight');
    for (final stroke in strokes) {
      buf.write(';');
      buf.write(stroke.map((p) => '${p.x},${p.y}').join(' '));
    }
    return buf.toString();
  }
}
