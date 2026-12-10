import 'package:flutter/foundation.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/src/hardware_wrapped_signer.dart';
import 'package:wallet/src/hex_encoding.dart';
import 'package:wallet/src/onyx_network.dart';

enum SendStage { editing, estimating, reviewing, sending, confirmed }

/// A checked send waiting for the user's approval: what the preview shows
/// and the message the signature commits to.
class PendingSend {
  const PendingSend({
    required this.recipientAddress,
    required this.amountInUgnot,
    required this.message,
    this.remainingDailyLimitInUgnot,
  });

  final String recipientAddress;
  final int amountInUgnot;

  /// A `MsgSend` from the wallet, or a `MsgCall` of the vault's `Withdraw`.
  final TransactionMessage message;

  /// What the vault's daily limit has left before this send; null when the
  /// wallet has no vault.
  final int? remainingDailyLimitInUgnot;

  bool get isFromVault => remainingDailyLimitInUgnot != null;
}

/// Sending ugnot: fill in, review the preview with its estimated fee,
/// approve with biometrics.
///
/// A wallet with a vault in [vaultPackagePath] sends from the vault through
/// its `Withdraw`, so the realm enforces the daily limit on chain.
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
  PendingSend? pendingSend;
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
      stage = SendStage.estimating;
      errorMessage = null;
      notifyListeners();
      try {
        pendingSend = await _checkSend(
          recipientAddress: trimmedRecipientAddress,
          amountInUgnot: amountInUgnot,
        );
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

  // Everything that can fail is checked here, before the preview, so the
  // biometric prompt is the last step and no gas is spent on a send the
  // chain or the vault would refuse.
  Future<PendingSend> _checkSend({
    required String recipientAddress,
    required int amountInUgnot,
  }) async {
    final nodeStatus = await _rpcClient.fetchNodeStatus();
    if (nodeStatus.chainId != onyxChainId) {
      throw _WrongNetworkException(nodeStatus.chainId);
    }
    await _rpcClient.fetchAccount(senderAddress);
    final walletBalanceInUgnot = await _fetchWalletBalanceInUgnot();
    final vault = await _fetchVault();
    final PendingSend send;
    if (vault == null) {
      _ensureWalletCovers(amountInUgnot, walletBalanceInUgnot);
      send = PendingSend(
        recipientAddress: recipientAddress,
        amountInUgnot: amountInUgnot,
        message: MsgSend(
          fromAddress: senderAddress,
          toAddress: recipientAddress,
          amountInUgnot: amountInUgnot,
        ),
      );
    } else {
      if (amountInUgnot > vault.balanceInUgnot) {
        throw _VaultBalanceTooLowException(vault.balanceInUgnot);
      }
      if (amountInUgnot > vault.remainingDailyLimitInUgnot) {
        throw _DailyLimitExceededException(vault.remainingDailyLimitInUgnot);
      }
      send = PendingSend(
        recipientAddress: recipientAddress,
        amountInUgnot: amountInUgnot,
        remainingDailyLimitInUgnot: vault.remainingDailyLimitInUgnot,
        message: MsgCall(
          callerAddress: senderAddress,
          packagePath: vaultPackagePath,
          functionName: 'Withdraw',
          arguments: [recipientAddress, '$amountInUgnot'],
        ),
      );
    }
    fee = await _rpcClient.estimateTransactionFee(
      [send.message],
      publicKey: publicKey,
    );
    // The vault pays the amount; the wallet pays only the fee.
    _ensureWalletCovers(
      (send.isFromVault ? 0 : amountInUgnot) + fee!.gasFeeInUgnot,
      walletBalanceInUgnot,
    );
    return send;
  }

  Future<int> _fetchWalletBalanceInUgnot() async {
    final balances = await _rpcClient.fetchBalances(senderAddress);
    return balances
        .where((coin) => coin.denomination == 'ugnot')
        .fold(BigInt.zero, (total, coin) => total + coin.amount)
        .toInt();
  }

  /// Returns null when the wallet has no vault.
  Future<_Vault?> _fetchVault() async {
    try {
      final [balanceResult, remainingDailyLimitResult] = await Future.wait([
        _rpcClient.evaluateRealmExpression(
          vaultPackagePath,
          'BalanceInUgnot("$senderAddress")',
        ),
        _rpcClient.evaluateRealmExpression(
          vaultPackagePath,
          'RemainingDailyLimitInUgnot("$senderAddress")',
        ),
      ]);
      return _Vault(
        balanceInUgnot: _readInt64Result(balanceResult),
        remainingDailyLimitInUgnot: _readInt64Result(remainingDailyLimitResult),
      );
    } on QueryRejectedException catch (exception) {
      if (exception.isRealmPanic && exception.reason == _vaultNotFoundReason) {
        return null;
      }
      rethrow;
    }
  }

  Future<ConfirmedTransaction> _signAndBroadcast(PendingSend send) async {
    final account = await _rpcClient.fetchAccount(senderAddress);
    final amountInGnot = formatUgnotAsGnot(send.amountInUgnot);
    final signedTransaction = await signTransaction(
      Transaction(messages: [send.message], fee: fee!),
      signer: HardwareWrappedSigner(
        publicKey: publicKey,
        seedStore: _seedStore,
        promptReason: send.isFromVault
            ? 'Send $amountInGnot GNOT from your vault'
            : 'Send $amountInGnot GNOT',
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

void _ensureWalletCovers(int neededInUgnot, int walletBalanceInUgnot) {
  if (walletBalanceInUgnot < neededInUgnot) {
    throw _InsufficientFundsException(
      balanceInUgnot: walletBalanceInUgnot,
      neededInUgnot: neededInUgnot,
    );
  }
}

// vm/qeval writes an int64 result as its value and type, such as
// "(5000000 int64)".
final _int64ResultPattern = RegExp(r'^\((-?\d+) int64\)$');

int _readInt64Result(String result) =>
    int.parse(_int64ResultPattern.firstMatch(result.trim())!.group(1)!);

// The vault realm's panic messages, from contracts/vault/errors.gno.
const _vaultNotFoundReason = 'vault: this address has no vault';
const _vaultBalanceTooLowReason = 'vault: balance is too low';
const _dailyLimitExceededReason =
    'vault: amount is above what the daily limit allows; '
    'request a guardian-approved withdrawal';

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
  _VaultBalanceTooLowException(:final balanceInUgnot) =>
    'Not sent: your vault holds ${formatUgnotAsGnot(balanceInUgnot)} GNOT.',
  _DailyLimitExceededException(:final remainingDailyLimitInUgnot)
      when remainingDailyLimitInUgnot == 0 =>
    "Not sent: you have used your vault's daily limit. You can send again "
        'once earlier sends are more than 24 hours old.',
  _DailyLimitExceededException(:final remainingDailyLimitInUgnot) =>
    "Not sent: your vault's daily limit lets you send up to "
        '${formatUgnotAsGnot(remainingDailyLimitInUgnot)} GNOT right now.',
  AccountNotFoundException() =>
    'This address has no GNOT on onyx-1 yet. Fund it from the faucet first.',
  TransactionSimulationFailedException(:final isRealmPanic, :final reason) =>
    _describeVaultRefusal(isRealmPanic: isRealmPanic, reason: reason) ??
        'Not sent: onyx-1 would refuse this send. Check the address and '
            'amount, then try again.',
  TransactionConfirmationTimeoutException(:final transactionHash) =>
    'Submitted, but no block has included it yet. Before sending again, '
        'look up transaction ${encodeHexUppercase(transactionHash)}.',
  // The vault's balance or limit can change between the preview and the
  // approval, such as after a send from another phone.
  TransactionRejectedException(:final isRealmPanic, :final reason) =>
    _describeVaultRefusal(isRealmPanic: isRealmPanic, reason: reason) ??
        'Not sent: onyx-1 rejected the transaction.',
  RpcRequestException() =>
    'Could not reach onyx-1. Check your connection and try again.',
  _ => 'Not sent: something went wrong. Try again.',
};

String? _describeVaultRefusal({
  required bool isRealmPanic,
  required String reason,
}) {
  if (!isRealmPanic) return null;
  return switch (reason) {
    _dailyLimitExceededReason =>
      'Not sent: this is more than your vault allows in 24 hours. Send a '
          'smaller amount, or wait for earlier sends to age past 24 hours.',
    _vaultBalanceTooLowReason =>
      'Not sent: your vault no longer holds enough GNOT for this send.',
    _ => 'Not sent: your vault refused this send.',
  };
}

class _Vault {
  const _Vault({
    required this.balanceInUgnot,
    required this.remainingDailyLimitInUgnot,
  });

  final int balanceInUgnot;
  final int remainingDailyLimitInUgnot;
}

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

class _VaultBalanceTooLowException implements Exception {
  const _VaultBalanceTooLowException(this.balanceInUgnot);

  final int balanceInUgnot;
}

class _DailyLimitExceededException implements Exception {
  const _DailyLimitExceededException(this.remainingDailyLimitInUgnot);

  final int remainingDailyLimitInUgnot;
}
