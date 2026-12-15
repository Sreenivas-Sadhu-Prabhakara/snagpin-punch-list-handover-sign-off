import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/image_vault.dart';
import 'data/snag_repository.dart';
import 'data/snag_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the device will not give the app its own storage, the app still opens
  // and still shows what it can - it just refuses to record anything and says
  // so on every screen, rather than taking a walkthrough that will be lost.
  RegisterRepository repository;
  try {
    repository = RegisterRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = RegisterRepository.unavailable();
  }

  runApp(
    SnagPinApp(store: SnagStore(repository), vault: await ImageVault.open()),
  );
}

class SnagPinApp extends StatefulWidget {
  const SnagPinApp({required this.store, required this.vault, super.key});

  final SnagStore store;
  final ImageVault vault;

  @override
  State<SnagPinApp> createState() => _SnagPinAppState();
}

class _SnagPinAppState extends State<SnagPinApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      notifier: widget.store,
      child: VaultScope(
        vault: widget.vault,
        child: MaterialApp(
          title: 'SnagPin',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          home: const HomeScreen(),
        ),
      ),
    );
  }
}
