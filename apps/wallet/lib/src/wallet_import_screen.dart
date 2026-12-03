import 'package:flutter/material.dart';
import 'package:wallet/src/wallet_setup_view_model.dart';

class WalletImportScreen extends StatefulWidget {
  const WalletImportScreen({required this.walletSetup, super.key});

  final WalletSetupViewModel walletSetup;

  @override
  State<WalletImportScreen> createState() => _WalletImportScreenState();
}

class _WalletImportScreenState extends State<WalletImportScreen> {
  final _recoveryPhraseController = TextEditingController();

  @override
  void dispose() {
    _recoveryPhraseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Import wallet')),
    body: ListenableBuilder(
      listenable: widget.walletSetup,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Enter your recovery phrase. Its seed is stored encrypted by '
            "this phone's secure hardware and unlocked with biometrics for "
            'every transaction.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _recoveryPhraseController,
            minLines: 3,
            maxLines: 5,
            autocorrect: false,
            enableSuggestions: false,
            // Keeps the keyboard from learning the words.
            enableIMEPersonalizedLearning: false,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: 'Recovery phrase',
              errorText: widget.walletSetup.importErrorMessage,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: widget.walletSetup.isImporting
                ? null
                : () => widget.walletSetup.importWallet(
                    _recoveryPhraseController.text,
                  ),
            child: widget.walletSetup.isImporting
                ? const Text('Importing…')
                : const Text('Import'),
          ),
        ],
      ),
    ),
  );
}
