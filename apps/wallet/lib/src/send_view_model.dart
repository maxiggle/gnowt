import 'package:flutter/foundation.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/src/gnot_amount.dart';
import 'package:wallet/src/hardware_wrapped_signer.dart';
import 'package:wallet/src/onyx_network.dart';

// A g1 address is bech32: g1, 32 data characters and a 6-character checksum.
final _gnoAddressPattern = RegExp(r'^g1[02-9ac-hj-np-z]{38}$');

enum SendStage { editing, reviewing, sending, confirmed }

/// Sending ugnot: fill in, review the preview, approve with biometrics.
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
  final TransactionFee fee = msgSendFee;

  SendStage stage = SendStage.editing;
  String? errorMessage;
  MsgSend? pendingSend;
  ConfirmedTransaction? confirmedTransaction;

  void reviewSend({
    required String recipientAddress,
    required String gnotAmountText,
  }) {
    final trimmedRecipientAddress = recipientAddress.trim();
    final amountInUgnot = parseGnotAmountToUgnot(gnotAmountText);
    if (!_gnoAddressPattern.hasMatch(trimmedRecipientAddress)) {
      errorMessage = 'Enter a gno.land address starting with g1.';
    } else if (amountInUgnot == null) {
      errorMessage = 'Enter an amount in GNOT, such as 1.5.';
    } else {
      errorMessage = null;
      pendingSend = MsgSend(
        fromAddress: senderAddress,
        toAddress: trimmedRecipientAddress,
        amountInUgnot: amountInUgnot,
      );
      stage = SendStage.reviewing;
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

  Future<ConfirmedTransaction> _signAndBroadcast(MsgSend send) async {
    // Fetched before signing so the biometric prompt is the last step.
    final account = await _rpcClient.fetchAccount(senderAddress);
    final signedTransaction = await signTransaction(
      Transaction(messages: [send], fee: fee),
      signer: HardwareWrappedSigner(
        publicKey: publicKey,
        seedStore: _seedStore,
        promptReason: 'Send ${formatUgnotAsGnot(send.amountInUgnot)} GNOT',
      ),
      chainId: onyxChainId,
      accountNumber: account.accountNumber,
      sequence: account.sequence,
    );
    return _rpcClient.broadcastTransaction(
      encodeSignedTransactionToAminoBinary(signedTransaction),
    );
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
  AccountNotFoundException() =>
    'This address has no GNOT on onyx-1 yet. Fund it from the faucet first.',
  TransactionRejectedException(:final errorType) =>
    'onyx-1 rejected the transaction: $errorType',
  RpcRequestException() =>
    'Could not reach onyx-1. Check your connection and try again.',
  _ => 'Not sent: $exception',
};
