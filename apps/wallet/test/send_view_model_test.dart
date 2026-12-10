import 'package:flutter_test/flutter_test.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/src/onyx_network.dart';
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
    final message = sendViewModel.pendingSend!.message as MsgSend;
    expect(message.fromAddress, testAddress);
    expect(message.toAddress, _recipientAddress);
    expect(message.amountInUgnot, 1500000);
    expect(sendViewModel.pendingSend!.isFromVault, isFalse);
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
    expect(sendViewModel.errorMessage, contains('onyx-1 would refuse'));
    expect(sendViewModel.errorMessage, isNot(contains('ugnot')));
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

  group('with a vault', () {
    setUp(() {
      rpcClient.vault = (
        balanceInUgnot: 10000000,
        remainingDailyLimitInUgnot: 2000000,
      );
    });

    test('reviewSend previews a Withdraw from the vault', () async {
      await sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1.5',
      );

      expect(sendViewModel.stage, SendStage.reviewing);
      final send = sendViewModel.pendingSend!;
      expect(send.isFromVault, isTrue);
      expect(send.remainingDailyLimitInUgnot, 2000000);
      final call = send.message as MsgCall;
      expect(call.callerAddress, testAddress);
      expect(call.packagePath, vaultPackagePath);
      expect(call.functionName, 'Withdraw');
      expect(call.arguments, [_recipientAddress, '1500000']);
    });

    test('reviewSend stops above the daily limit without simulating', () async {
      await sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '2.000001',
      );

      expect(sendViewModel.stage, SendStage.editing);
      expect(sendViewModel.errorMessage, contains('up to 2 GNOT right now'));
      expect(rpcClient.simulatedMessages, isEmpty);
    });

    test('reviewSend stops once the daily limit is used up', () async {
      rpcClient.vault = (
        balanceInUgnot: 10000000,
        remainingDailyLimitInUgnot: 0,
      );

      await sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '0.1',
      );

      expect(sendViewModel.stage, SendStage.editing);
      expect(sendViewModel.errorMessage, contains('used your vault'));
      expect(rpcClient.simulatedMessages, isEmpty);
    });

    test(
      'reviewSend stops above the vault balance without simulating',
      () async {
        rpcClient.vault = (
          balanceInUgnot: 500000,
          remainingDailyLimitInUgnot: 2000000,
        );

        await sendViewModel.reviewSend(
          recipientAddress: _recipientAddress,
          gnotAmountText: '1',
        );

        expect(sendViewModel.stage, SendStage.editing);
        expect(sendViewModel.errorMessage, contains('vault holds 0.5 GNOT'));
        expect(rpcClient.simulatedMessages, isEmpty);
      },
    );

    test('reviewSend needs the wallet to cover only the fee', () async {
      rpcClient.balances = [
        Coin(denomination: 'ugnot', amount: BigInt.from(1078)),
      ];

      await sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1.5',
      );

      expect(sendViewModel.stage, SendStage.reviewing);
    });

    test('reviewSend stops when the wallet cannot pay the fee', () async {
      rpcClient.balances = [
        Coin(denomination: 'ugnot', amount: BigInt.from(1077)),
      ];

      await sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1.5',
      );

      expect(sendViewModel.stage, SendStage.editing);
      expect(sendViewModel.errorMessage, contains('needs 0.001078 GNOT'));
    });

    test('approveAndSend names the vault in the prompt', () async {
      await sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1.5',
      );

      await sendViewModel.approveAndSend();

      expect(seedStore.promptReasons, ['Send 1.5 GNOT from your vault']);
      expect(rpcClient.submittedTransactions, hasLength(1));
      expect(sendViewModel.stage, SendStage.confirmed);
    });

    test('a vault refusal reads without the realm message', () async {
      rpcClient.simulationFailure = const TransactionSimulationFailedException(
        errorType: '/vm.VMError',
        log:
            'Msg Traces:\n    0  /gnoroot/tm2/pkg/errors/errors.go:103 - '
            'VM panic: vault: amount is above what the daily limit allows; '
            'request a guardian-approved withdrawal',
      );

      await sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      );

      expect(sendViewModel.stage, SendStage.editing);
      expect(sendViewModel.errorMessage, contains('allows in 24 hours'));
      expect(sendViewModel.errorMessage, isNot(contains('vault:')));
    });
  });
}
