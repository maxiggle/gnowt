import 'package:flutter_test/flutter_test.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/src/send_view_model.dart';
import 'package:wallet/src/wallet_setup_view_model.dart';

import 'fakes.dart';
import 'fixtures/test_account.dart';

const _recipientAddress = 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj';

void main() {
  late FakeGnowtStore seedStore;
  late FakeGnoRpcClient rpcClient;
  late SendViewModel sendViewModel;

  setUp(() async {
    seedStore = FakeGnowtStore();
    rpcClient = FakeGnoRpcClient();
    final walletSetup = WalletSetupViewModel(
      seedStore: seedStore,
      publicKeyStorage: FakePublicKeyStorage(),
    );
    await walletSetup.importWallet(testMnemonic);
    seedStore.promptReasons.clear();
    sendViewModel = SendViewModel(
      publicKey: walletSetup.publicKey!,
      seedStore: seedStore,
      rpcClient: rpcClient,
    );
  });

  test('reviewSend builds the MsgSend to preview with its fee', () async {
    await sendViewModel.reviewSend(
      recipientAddress: ' $_recipientAddress ',
      gnotAmountText: '1.5',
    );

    expect(sendViewModel.stage, SendStage.reviewing);
    expect(sendViewModel.pendingSend!.fromAddress, testAddress);
    expect(sendViewModel.pendingSend!.toAddress, _recipientAddress);
    expect(sendViewModel.pendingSend!.amountInUgnot, 1500000);
    expect(sendViewModel.fee!.gasFeeInUgnot, 1078);
  });

  test('reviewSend rejects an address that is not g1 bech32', () async {
    await sendViewModel.reviewSend(
      recipientAddress: 'g1notanaddress',
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, isNotNull);
  });

  test('reviewSend rejects an address with one mistyped character', () async {
    await sendViewModel.reviewSend(
      recipientAddress: 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlk',
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('typos'));
  });

  test('reviewSend rejects an amount it cannot parse', () async {
    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1,5',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, isNotNull);
  });

  test('reviewSend rejects a zero amount', () async {
    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '0',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, isNotNull);
  });

  test('approveAndSend prompts once, then broadcasts with the fee', () async {
    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1.5',
    );

    await sendViewModel.approveAndSend();

    expect(seedStore.promptReasons, ['Send 1.5 GNOT']);
    expect(rpcClient.submittedTransactions, hasLength(1));
    expect(
      String.fromCharCodes(rpcClient.submittedTransactions.single),
      contains('1078ugnot'),
    );
    expect(sendViewModel.stage, SendStage.confirmed);
    expect(sendViewModel.confirmedTransaction!.blockHeight, 1234);
  });

  test(
    'approveAndSend broadcasts nothing when the prompt is cancelled',
    () async {
      await sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      );
      seedStore.nextPromptFailure = const BiometricCancelledException();

      await sendViewModel.approveAndSend();

      expect(rpcClient.submittedTransactions, isEmpty);
      expect(sendViewModel.stage, SendStage.reviewing);
      expect(sendViewModel.errorMessage, isNotNull);
    },
  );

  test('reviewSend stops at an unfunded account', () async {
    rpcClient.account = null;

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('faucet'));
  });

  test('reviewSend stops when the node serves another chain', () async {
    rpcClient.chainId = 'test11';

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('test11'));
  });

  test('reviewSend stops without funds for amount and fee', () async {
    rpcClient.balances = [
      Coin(denomination: 'ugnot', amount: BigInt.from(1000500)),
    ];

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('needs 1.001078 GNOT'));
    expect(sendViewModel.errorMessage, contains('holds 1.0005 GNOT'));
  });

  test('reviewSend stops when the simulation fails', () async {
    rpcClient.simulationFailure = const TransactionSimulationFailedException(
      errorType: '/std.InsufficientCoinsError',
      log:
          'Msg Traces:\n    0  /gnoroot/tm2/pkg/std/errors.go:110 - '
          'insufficient account funds; 88999999ugnot < 999000000000ugnot',
    );

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('insufficient account funds'));
  });

  test(
    'approveAndSend shows the hash when no block confirms it in time',
    () async {
      rpcClient.isConfirmationSlow = true;
      await sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      );

      await sendViewModel.approveAndSend();

      expect(rpcClient.submittedTransactions, hasLength(1));
      expect(sendViewModel.stage, SendStage.reviewing);
      expect(sendViewModel.errorMessage, contains('AB01'));
    },
  );
}
