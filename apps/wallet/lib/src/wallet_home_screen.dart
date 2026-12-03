import 'package:flutter/material.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/src/send_screen.dart';
import 'package:wallet/src/send_view_model.dart';
import 'package:wallet/src/wallet_setup_view_model.dart';

class WalletHomeScreen extends StatelessWidget {
  const WalletHomeScreen({
    required this.walletSetup,
    required this.seedStore,
    required this.rpcClient,
    super.key,
  });

  final WalletSetupViewModel walletSetup;
  final GnowtStore seedStore;
  final GnoRpcClient rpcClient;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('gnowt')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Your address', style: Theme.of(context).textTheme.labelLarge),
        SelectableText(walletSetup.address!),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => _openSendScreen(context),
          child: const Text('Send GNOT'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => _confirmWalletRemoval(context),
          child: const Text('Remove wallet from this phone'),
        ),
      ],
    ),
  );

  void _openSendScreen(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SendScreen(
        sendViewModel: SendViewModel(
          publicKey: walletSetup.publicKey!,
          seedStore: seedStore,
          rpcClient: rpcClient,
        ),
      ),
    ),
  );

  Future<void> _confirmWalletRemoval(BuildContext context) async {
    final isRemovalConfirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove wallet?'),
        content: const Text(
          'Its funds can only be recovered with your recovery phrase.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (isRemovalConfirmed ?? false) await walletSetup.removeWallet();
  }
}
