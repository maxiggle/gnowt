import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallet/src/onyx_network.dart';
import 'package:wallet/src/public_key_storage.dart';
import 'package:wallet/src/wallet_home_screen.dart';
import 'package:wallet/src/wallet_import_screen.dart';
import 'package:wallet/src/wallet_setup_view_model.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final seedStore = GnowtStore();
  final rpcClient = GnoRpcClient(onyxRpcUrl);
  final walletSetup = WalletSetupViewModel(
    seedStore: seedStore,
    publicKeyStorage: PublicKeyStorage(SharedPreferencesAsync()),
    rpcClient: rpcClient,
  );
  runApp(
    GnowtWalletApp(
      walletSetup: walletSetup,
      seedStore: seedStore,
      rpcClient: rpcClient,
    ),
  );
  unawaited(walletSetup.loadWallet());
}

class GnowtWalletApp extends StatelessWidget {
  const GnowtWalletApp({
    required this.walletSetup,
    required this.seedStore,
    required this.rpcClient,
    super.key,
  });

  final WalletSetupViewModel walletSetup;
  final GnowtStore seedStore;
  final GnoRpcClient rpcClient;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'gnowt',
    theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.teal)),
    home: ListenableBuilder(
      listenable: walletSetup,
      builder: (context, _) {
        if (walletSetup.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (walletSetup.publicKey == null) {
          return WalletImportScreen(walletSetup: walletSetup);
        }
        return WalletHomeScreen(
          walletSetup: walletSetup,
          seedStore: seedStore,
          rpcClient: rpcClient,
        );
      },
    ),
  );
}
