import 'package:flutter/widgets.dart';

import '../data/image_vault.dart';
import '../data/snag_store.dart';

/// Hands the register down the widget tree and rebuilds the screens above it
/// when a record is appended.
///
/// An [InheritedNotifier] instead of a state-management package: the app has
/// one piece of shared state, and a dependency that has to be justified in the
/// README should buy more than this.
class StoreScope extends InheritedNotifier<SnagStore> {
  const StoreScope({
    required SnagStore super.notifier,
    required super.child,
    super.key,
  });

  static SnagStore of(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<StoreScope>()
        ?.notifier;
    assert(store != null, 'No StoreScope above this widget');
    return store!;
  }

  /// For callbacks that only need to act, not rebuild.
  static SnagStore read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<StoreScope>();
    assert(scope?.notifier != null, 'No StoreScope above this widget');
    return scope!.notifier!;
  }
}

/// The private image folder. Not a notifier: it never changes once opened.
class VaultScope extends InheritedWidget {
  const VaultScope({required this.vault, required super.child, super.key});

  final ImageVault vault;

  static ImageVault of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<VaultScope>();
    assert(scope != null, 'No VaultScope above this widget');
    return scope!.vault;
  }

  @override
  bool updateShouldNotify(VaultScope oldWidget) => vault != oldWidget.vault;
}
