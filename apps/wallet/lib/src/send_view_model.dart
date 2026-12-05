import 'package:flutter/foundation.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/src/hardware_wrapped_signer.dart';
import 'package:wallet/src/hex_encoding.dart';
import 'package:wallet/src/onyx_network.dart';

enum SendStage { editing, estimating, reviewing, sending, confirmed }

/// Sending ugnot: fill in, review the preview with its estimated fee,
/// approve with biometrics.
class SendViewModel extends ChangeNotifier {
  SendViewModel({
    required this.publicKey,
    required GnowtStore seedStore,
    required GnoRpcClient rpcClient,
  }) : _seedStore = seedStore,
       _rpcClient = rpcClient;

  final Uint8List publicKey;
  final GnowtStore _seedStore;
  final GnoRpcClient _rpcClient;

  late final String senderAddress = deriveAddressFromPublicKey(publicKey);

  SendStage stage = SendStage.editing;
  String? errorMessage;
  MsgSend? pendingSend;
  TransactionFee? fee;
  ConfirmedTransaction? confirmedTransaction;

  /// Checks the send and estimates its fee, so the preview shows only a
  /// send the chain would accept.
  Future<void> reviewSend({
    required String recipientAddress,
    required String gnotAmountText,
  }) async {
    final trimmedRecipientAddress = recipientAddress.trim();
    final amountInUgnot = parseGnotAmountToUgnot(gnotAmountText);
    if (!isValidAddress(trimmedRecipientAddress)) {
      errorMessage =
          'That is not a valid gno.land address. Check it for typos.';
    } else if (amountInUgnot == null || amountInUgnot == 0) {
      errorMessage = 'Enter an amount in GNOT, such as 1.5.';
    } else {
      final send = MsgSend(
        fromAddress: senderAddress,
        toAddress: trimmedRecipientAddress,
        amountInUgnot: amountInUgnot,
      );
      stage = SendStage.estimating;
      errorMessage = null;
      notifyListeners();
      try {
        fee = await _estimateCheckedFee(send);
        pendingSend = send;
        stage = SendStage.reviewing;
      } on Exception catch (exception) {
        errorMessage = _describeSendFailure(exception);
        stage = SendStage.editing;
      }
    }
    notifyListeners();
  }

  void editSend() {
    stage = SendStage.editing;
    errorMessage = null;
    notifyListeners();
  }

  /// Signs the reviewed send after a biometric prompt and broadcasts it.
  Future<void> approveAndSend() async {
    final send = pendingSend!;
    stage = SendStage.sending;
    errorMessage = null;
    notifyListeners();
    try {
      confirmedTransaction = await _signAndBroadcast(send);
      stage = SendStage.confirmed;
    } on Exception catch (exception) {
      errorMessage = _describeSendFailure(exception);
      stage = SendStage.reviewing;
    }
    notifyListeners();
  }

  Future<void> _ensureFundsCover(int neededInUgnot) async {
    final balances = await _rpcClient.fetchBalances(senderAddress);
    final balanceInUgnot = balances
        .where((coin) => coin.denomination == 'ugnot')
        .fold(BigInt.zero, (total, coin) => total + coin.amount);
    if (balanceInUgnot < BigInt.from(neededInUgnot)) {
      throw _InsufficientFundsException(
        balanceInUgnot: balanceInUgnot.toInt(),
        neededInUgnot: neededInUgnot,
      );
    }
  }

  // Everything that can fail is checked here, before the preview, so the
  // biometric prompt is the last step.
  Future<TransactionFee> _estimateCheckedFee(MsgSend send) async {
    final nodeStatus = await _rpcClient.fetchNodeStatus();
    if (nodeStatus.chainId != onyxChainId) {
      throw _WrongNetworkException(nodeStatus.chainId);
    }
    await _rpcClient.fetchAccount(senderAddress);
    final estimatedFee = await _rpcClient.estimateTransactionFee(
      [send],
      publicKey: publicKey,
    );
    await _ensureFundsCover(send.amountInUgnot + estimatedFee.gasFeeInUgnot);
    return estimatedFee;
  }

  Future<ConfirmedTransaction> _signAndBroadcast(MsgSend send) async {
    final account = await _rpcClient.fetchAccount(senderAddress);
    final signedTransaction = await signTransaction(
      Transaction(messages: [send], fee: fee!),
      signer: HardwareWrappedSigner(
        publicKey: publicKey,
        seedStore: _seedStore,
        promptReason: 'Send ${formatUgnotAsGnot(send.amountInUgnot)} GNOT',
      ),
      chainId: onyxChainId,
      accountNumber: account.accountNumber,
      sequence: account.sequence,
    );
    final transactionHash = await _rpcClient.submitTransaction(
      encodeSignedTransactionToAminoBinary(signedTransaction),
    );
    return _rpcClient.waitForTransaction(transactionHash);
  }
}

String _describeSendFailure(Exception exception) => switch (exception) {
  BiometricCancelledException() =>
    'Not sent: the biometric approval was cancelled.',
  BiometricUnavailableException() =>
    'Not sent: set up a screen lock and Face ID or a fingerprint first.',
  SeedInvalidatedException() =>
    'Your biometrics changed, so this phone can no longer unlock the wallet. '
        'Remove it and import your recovery phrase again.',
  _WrongNetworkException(:final chainId) =>
    'Not sent: the node serves $chainId, not $onyxChainId.',
  _InsufficientFundsException(:final balanceInUgnot, :final neededInUgnot) =>
    'Not sent: this needs ${formatUgnotAsGnot(neededInUgnot)} GNOT with the '
        'fee, and the wallet holds ${formatUgnotAsGnot(balanceInUgnot)} GNOT.',
  AccountNotFoundException() =>
    'This address has no GNOT on onyx-1 yet. Fund it from the faucet first.',
  TransactionSimulationFailedException(:final reason) =>
    'Not sent: onyx-1 would reject it: $reason',
  TransactionConfirmationTimeoutException(:final transactionHash) =>
    'Submitted, but no block has included it yet. Before sending again, '
        'look up transaction ${encodeHexUppercase(transactionHash)}.',
  TransactionRejectedException(:final errorType) =>
    'onyx-1 rejected the transaction: $errorType',
  RpcRequestException() =>
    'Could not reach onyx-1. Check your connection and try again.',
  _ => 'Not sent: $exception',
};

// A signature commits to one chain, so signing for the wrong one is useless.
class _WrongNetworkException implements Exception {
  const _WrongNetworkException(this.chainId);

  final String chainId;
}

class _InsufficientFundsException implements Exception {
  const _InsufficientFundsException({
    required this.balanceInUgnot,
    required this.neededInUgnot,
  });

  final int balanceInUgnot;
  final int neededInUgnot;
}
