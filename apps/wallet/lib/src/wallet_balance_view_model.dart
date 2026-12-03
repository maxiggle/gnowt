import 'package:flutter/foundation.dart';
import 'package:gno_dart/gno_dart.dart';

/// The GNOT an address holds on the network, refreshed on request.
class WalletBalanceViewModel extends ChangeNotifier {
  WalletBalanceViewModel({
    required GnoRpcClient rpcClient,
    required this.address,
  }) : _rpcClient = rpcClient;

  final GnoRpcClient _rpcClient;
  final String address;

  /// Null until the first refresh succeeds.
  int? balanceInUgnot;
  String? errorMessage;

  Future<void> refreshBalance() async {
    try {
      final balances = await _rpcClient.fetchBalances(address);
      balanceInUgnot = balances
          .where((coin) => coin.denomination == 'ugnot')
          .fold(BigInt.zero, (total, coin) => total + coin.amount)
          .toInt();
      errorMessage = null;
    } on RpcRequestException {
      errorMessage = 'Could not reach onyx-1 to read the balance.';
    }
    notifyListeners();
  }
}
