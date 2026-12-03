import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/src/public_key_storage.dart';

const _recoveryPhraseWordCounts = {12, 24};

/// Whether this phone holds a wallet, and importing or removing one.
class WalletSetupViewModel extends ChangeNotifier {
  WalletSetupViewModel({
    required GnowtStore seedStore,
    required PublicKeyStorage publicKeyStorage,
  }) : _seedStore = seedStore,
       _publicKeyStorage = publicKeyStorage;

  final GnowtStore _seedStore;
  final PublicKeyStorage _publicKeyStorage;

  bool isLoading = true;
  bool isImporting = false;
  String? importErrorMessage;

  /// Null while no usable wallet is on this phone.
  Uint8List? publicKey;

  String? get address =>
      publicKey == null ? null : deriveAddressFromPublicKey(publicKey!);

  Future<void> loadWallet() async {
    final storedPublicKey = await _publicKeyStorage.loadPublicKey();
    final hasStoredSeed = await _seedStore.hasStoredSeed();
    publicKey = hasStoredSeed ? storedPublicKey : null;
    isLoading = false;
    notifyListeners();
  }

  /// Derives the wallet from [recoveryPhrase] and stores its seed behind
  /// biometrics. The phrase is a `String` only because a text field can
  /// hold nothing else; its bytes and the seed are zeroed here.
  Future<void> importWallet(String recoveryPhrase) async {
    final words = recoveryPhrase.trim().toLowerCase().split(RegExp(r'\s+'));
    if (!_recoveryPhraseWordCounts.contains(words.length)) {
      importErrorMessage = 'Enter all 12 or 24 words of your recovery phrase.';
      notifyListeners();
      return;
    }
    isImporting = true;
    importErrorMessage = null;
    notifyListeners();

    final mnemonicBytes = Uint8List.fromList(utf8.encode(words.join(' ')));
    final seed = deriveSeedFromMnemonic(mnemonicBytes);
    mnemonicBytes.fillRange(0, mnemonicBytes.length, 0);
    try {
      final importedPublicKey = _derivePublicKeyFromSeed(seed);
      // Import is only offered without a usable wallet, so a seed found
      // here is left over from an interrupted import.
      await _seedStore.wipeSeed();
      await _seedStore.storeSeed(seed, promptReason: 'Protect your wallet');
      await _publicKeyStorage.savePublicKey(importedPublicKey);
      publicKey = importedPublicKey;
    } on BiometricCancelledException {
      importErrorMessage = 'Approve with biometrics to protect your wallet.';
    } on BiometricUnavailableException {
      importErrorMessage =
          'Set up a screen lock and Face ID or a fingerprint first.';
    } finally {
      seed.fillRange(0, seed.length, 0);
      isImporting = false;
      notifyListeners();
    }
  }

  Future<void> removeWallet() async {
    await _seedStore.wipeSeed();
    await _publicKeyStorage.deletePublicKey();
    publicKey = null;
    notifyListeners();
  }

  Uint8List _derivePublicKeyFromSeed(Uint8List seed) {
    final privateKey = derivePrivateKeyFromSeed(seed);
    try {
      return derivePublicKeyFromPrivateKey(privateKey);
    } finally {
      privateKey.fillRange(0, privateKey.length, 0);
    }
  }
}
