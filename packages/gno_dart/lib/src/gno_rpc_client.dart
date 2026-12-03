import 'dart:convert';
import 'dart:typed_data';

import 'package:gno_dart/src/rpc_exceptions.dart';
import 'package:http/http.dart' as http;

/// The on-chain state of an address that signing needs.
///
/// ```dart
/// final account = await rpcClient.fetchAccount(address);
/// buildSignBytes(
///   transaction,
///   chainId: 'onyx-1',
///   accountNumber: account.accountNumber,
///   sequence: account.sequence,
/// );
/// ```
class Account {
  /// Creates the state of the account at [address].
  const Account({
    required this.address,
    required this.accountNumber,
    required this.sequence,
  });

  /// The account's `g1` address.
  final String address;

  /// Number the chain gave the account when it first received coins.
  final int accountNumber;

  /// Number of transactions the account has had included in blocks, which
  /// the next transaction must sign with.
  final int sequence;
}

/// A transaction the node included in a block without error.
///
/// ```dart
/// final confirmedTransaction = await rpcClient.broadcastTransaction(
///   transactionBytes,
/// );
/// print(confirmedTransaction.blockHeight);
/// ```
class ConfirmedTransaction {
  /// Creates the confirmation of the transaction with [transactionHash].
  const ConfirmedTransaction({
    required this.transactionHash,
    required this.blockHeight,
    required this.gasWanted,
    required this.gasUsed,
  });

  /// SHA-256 hash of the transaction bytes, which identifies it on chain.
  final Uint8List transactionHash;

  /// Height of the block that holds the transaction.
  final int blockHeight;

  /// Most gas the transaction was allowed to use.
  final int gasWanted;

  /// Gas the transaction actually used.
  final int gasUsed;
}

/// An amount of one denomination held by an account.
///
/// Native GNOT is `ugnot`; coins issued by realms have denominations such
/// as `/gno.land/r/demo/foo:token`.
///
/// ```dart
/// final balances = await rpcClient.fetchBalances(address);
/// final ugnotBalance = balances
///     .where((coin) => coin.denomination == 'ugnot')
///     .fold(BigInt.zero, (total, coin) => total + coin.amount);
/// ```
class Coin {
  /// Creates [amount] of [denomination].
  const Coin({required this.denomination, required this.amount});

  /// The coin's denomination, such as `ugnot`.
  final String denomination;

  /// The amount, in the smallest unit of [denomination]. A `BigInt`
  /// because realm-issued coins can exceed 64 bits.
  final BigInt amount;
}

/// Reads from and broadcasts to a gno.land node over its JSON-RPC API.
///
/// ```dart
/// final rpcClient = GnoRpcClient(Uri.parse('https://rpc.gno.land:443'));
/// try {
///   final account = await rpcClient.fetchAccount(address);
///   // build and sign with account.accountNumber and account.sequence
///   await rpcClient.broadcastTransaction(transactionBytes);
/// } finally {
///   rpcClient.close();
/// }
/// ```
class GnoRpcClient {
  /// Creates a client for the node at [rpcUrl]. Pass [httpClient] to reuse
  /// a client or to answer requests in tests.
  GnoRpcClient(this.rpcUrl, {http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  /// URL of the node's JSON-RPC endpoint.
  final Uri rpcUrl;

  final http.Client _httpClient;

  /// Fetches the account number and sequence of [address].
  ///
  /// Throws [AccountNotFoundException] if the address has never received
  /// coins, [QueryRejectedException] if the node rejects the query, and
  /// [RpcRequestException] if the request fails.
  Future<Account> fetchAccount(String address) async {
    final accountJsonBytes = await _queryApplication('auth/accounts/$address');
    final accountJson = accountJsonBytes == null
        ? null
        : jsonDecode(utf8.decode(accountJsonBytes));
    if (accountJson == null) throw AccountNotFoundException(address);

    final baseAccount = _readJsonObject(
      accountJson as Map<String, Object?>,
      'BaseAccount',
    );
    return Account(
      address: baseAccount['address']! as String,
      accountNumber: int.parse(baseAccount['account_number']! as String),
      sequence: int.parse(baseAccount['sequence']! as String),
    );
  }

  /// Fetches every coin [address] holds. An address that has never
  /// received coins holds none, so this returns an empty list rather than
  /// throwing.
  ///
  /// ```dart
  /// for (final coin in await rpcClient.fetchBalances(address)) {
  ///   print('${coin.amount} ${coin.denomination}');
  /// }
  /// ```
  ///
  /// Throws [QueryRejectedException] if the node rejects the query, for
  /// example for a malformed address, and [RpcRequestException] if the
  /// request fails.
  Future<List<Coin>> fetchBalances(String address) async {
    final balancesJsonBytes = await _queryApplication(
      'bank/balances/$address',
    );
    final balancesText = balancesJsonBytes == null
        ? ''
        : jsonDecode(utf8.decode(balancesJsonBytes)) as String;
    if (balancesText.isEmpty) return const [];
    return [
      for (final coinText in balancesText.split(',')) _parseCoin(coinText),
    ];
  }

  /// Broadcasts [transactionBytes], a signed transaction in amino binary,
  /// and waits until it is included in a block.
  ///
  /// Throws [TransactionRejectedException] if the node rejects the
  /// transaction, before or inside a block, and [RpcRequestException] if the
  /// request fails.
  Future<ConfirmedTransaction> broadcastTransaction(
    Uint8List transactionBytes,
  ) async {
    final broadcastResult = await _callRpcMethod('broadcast_tx_commit', {
      'tx': base64.encode(transactionBytes),
    });
    final blockHeight = int.parse(broadcastResult['height']! as String);

    _throwIfTransactionPhaseFailed(
      _readJsonObject(broadcastResult, 'check_tx'),
      isIncludedInBlock: false,
    );
    final deliverTransaction = _readJsonObject(broadcastResult, 'deliver_tx');
    _throwIfTransactionPhaseFailed(
      deliverTransaction,
      isIncludedInBlock: true,
      blockHeight: blockHeight,
    );

    return ConfirmedTransaction(
      transactionHash: base64.decode(broadcastResult['hash']! as String),
      blockHeight: blockHeight,
      gasWanted: int.parse(deliverTransaction['GasWanted']! as String),
      gasUsed: int.parse(deliverTransaction['GasUsed']! as String),
    );
  }

  /// Closes the underlying HTTP client, including one passed in.
  void close() => _httpClient.close();

  // Runs an abci_query and returns its Data, or null if it has none.
  Future<Uint8List?> _queryApplication(String path, {String data = ''}) async {
    final queryResult = await _callRpcMethod('abci_query', {
      'path': path,
      'data': base64.encode(utf8.encode(data)),
    });
    final responseBase = _readJsonObject(
      _readJsonObject(queryResult, 'response'),
      'ResponseBase',
    );
    final error = responseBase['Error'] as Map<String, Object?>?;
    if (error != null) {
      throw QueryRejectedException(
        errorType: error['@type']! as String,
        log: responseBase['Log']! as String,
      );
    }
    final dataBase64 = responseBase['Data'] as String?;
    return dataBase64 == null ? null : base64.decode(dataBase64);
  }

  Future<Map<String, Object?>> _callRpcMethod(
    String method,
    Map<String, Object?> parameters,
  ) async {
    final http.Response response;
    try {
      response = await _httpClient.post(
        rpcUrl,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': method,
          'params': parameters,
        }),
      );
    } on http.ClientException catch (exception) {
      throw RpcRequestException(exception.message);
    }
    if (response.statusCode != 200) {
      throw RpcRequestException(
        'HTTP ${response.statusCode} from $rpcUrl: ${response.body}',
      );
    }

    final responseJson = jsonDecode(response.body) as Map<String, Object?>;
    final error = responseJson['error'] as Map<String, Object?>?;
    if (error != null) {
      throw RpcRequestException('${error['message']}: ${error['data']}');
    }
    return _readJsonObject(responseJson, 'result');
  }
}

// check_tx and deliver_tx each carry their own ResponseBase; an error in
// either means the transaction failed.
void _throwIfTransactionPhaseFailed(
  Map<String, Object?> transactionPhase, {
  required bool isIncludedInBlock,
  int? blockHeight,
}) {
  final responseBase = _readJsonObject(transactionPhase, 'ResponseBase');
  final error = responseBase['Error'] as Map<String, Object?>?;
  if (error == null) return;
  throw TransactionRejectedException(
    errorType: error['@type']! as String,
    log: responseBase['Log']! as String,
    isIncludedInBlock: isIncludedInBlock,
    blockHeight: isIncludedInBlock ? blockHeight : null,
  );
}

// A coin is written as its amount followed directly by its denomination,
// such as 425239300ugnot.
Coin _parseCoin(String coinText) {
  final match = RegExp(r'^(\d+)(.+)$').firstMatch(coinText)!;
  return Coin(
    denomination: match.group(2)!,
    amount: BigInt.parse(match.group(1)!),
  );
}

Map<String, Object?> _readJsonObject(Map<String, Object?> json, String key) =>
    json[key]! as Map<String, Object?>;
