import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/src/wallet_setup_view_model.dart';

import 'fakes.dart';
import 'fixtures/test_account.dart';

void main() {
  late FakeGnowtStore seedStore;
  late FakePublicKeyStorage publicKeyStorage;
  late WalletSetupViewModel walletSetup;

  setUp(() {
    seedStore = FakeGnowtStore();
    publicKeyStorage = FakePublicKeyStorage();
    walletSetup = WalletSetupViewModel(
      seedStore: seedStore,
      publicKeyStorage: publicKeyStorage,
    );
  });

  test('importWallet stores the seed and shows the gnokey address', () async {
    await walletSetup.importWallet('  ${testMnemonic.toUpperCase()}\n');

    expect(walletSetup.address, testAddress);
    expect(walletSetup.importErrorMessage, isNull);
    expect(seedStore.storedSeed, hasLength(64));
    expect(publicKeyStorage.savedPublicKey, walletSetup.publicKey);
  });

  test('importWallet rejects a phrase with a missing word', () async {
    await walletSetup.importWallet(
      testMnemonic.split(' ').skip(1).join(' '),
    );

    expect(walletSetup.importErrorMessage, isNotNull);
    expect(walletSetup.publicKey, isNull);
    expect(seedStore.promptReasons, isEmpty);
  });

  test('importWallet names a misspelled word', () async {
    final words = testMnemonic.split(' ')..[4] = 'drafts';

    await walletSetup.importWallet(words.join(' '));

    expect(walletSetup.importErrorMessage, contains('Word 5'));
    expect(walletSetup.publicKey, isNull);
    expect(seedStore.promptReasons, isEmpty);
  });

  test('importWallet rejects swapped words by their checksum', () async {
    final words = testMnemonic.split(' ');
    final swappedWords = [words[1], words[0], ...words.skip(2)];

    await walletSetup.importWallet(swappedWords.join(' '));

    expect(walletSetup.importErrorMessage, contains('swapped'));
    expect(walletSetup.publicKey, isNull);
    expect(seedStore.promptReasons, isEmpty);
  });

  test('importWallet keeps no wallet when the prompt is cancelled', () async {
    seedStore.nextPromptFailure = const BiometricCancelledException();

    await walletSetup.importWallet(testMnemonic);

    expect(walletSetup.importErrorMessage, isNotNull);
    expect(walletSetup.publicKey, isNull);
    expect(publicKeyStorage.savedPublicKey, isNull);
    expect(walletSetup.isImporting, isFalse);
  });

  test('loadWallet ignores a public key whose seed is gone', () async {
    publicKeyStorage.savedPublicKey = Uint8List(33);

    await walletSetup.loadWallet();

    expect(walletSetup.isLoading, isFalse);
    expect(walletSetup.publicKey, isNull);
  });

  test('removeWallet wipes the seed and the public key', () async {
    await walletSetup.importWallet(testMnemonic);

    await walletSetup.removeWallet();

    expect(seedStore.storedSeed, isNull);
    expect(publicKeyStorage.savedPublicKey, isNull);
    expect(walletSetup.publicKey, isNull);
  });
}
