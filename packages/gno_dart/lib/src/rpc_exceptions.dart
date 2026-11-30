/// Thrown when the node cannot be reached or answers with an HTTP error or a
/// JSON-RPC error instead of a result.
///
/// ```dart
/// try {
///   await rpcClient.fetchAccount(address);
/// } on RpcRequestException catch (exception) {
///   print(exception.message);
/// }
/// ```
class RpcRequestException implements Exception {
  /// Creates the exception, describing what went wrong in [message].
  const RpcRequestException(this.message);

  /// What went wrong, as reported by the HTTP client or the node.
  final String message;

  @override
  String toString() => 'RpcRequestException: $message';
}

/// Thrown when an address has never received coins, so the chain has no
/// account for it yet.
///
/// ```dart
/// try {
///   await rpcClient.fetchAccount(address);
/// } on AccountNotFoundException catch (exception) {
///   print('${exception.address} has no account yet');
/// }
/// ```
class AccountNotFoundException implements Exception {
  /// Creates the exception for [address].
  const AccountNotFoundException(this.address);

  /// The address that has no account.
  final String address;

  @override
  String toString() => 'AccountNotFoundException: no account for $address';
}

/// Thrown when the node answers a query with an error, such as
/// `/std.InvalidAddressError`.
///
/// ```dart
/// try {
///   await rpcClient.fetchAccount('not-an-address');
/// } on QueryRejectedException catch (exception) {
///   print(exception.errorType); // /std.InvalidAddressError
/// }
/// ```
class QueryRejectedException implements Exception {
  /// Creates the exception for an [errorType] the node reported, with its
  /// [log].
  const QueryRejectedException({required this.errorType, required this.log});

  /// The amino type of the error, such as `/std.InvalidAddressError`.
  final String errorType;

  /// The node's explanation, including its stack trace.
  final String log;

  @override
  String toString() => 'QueryRejectedException: $errorType';
}

/// Thrown when the node rejects a broadcast transaction.
///
/// A transaction rejected before a block ([isIncludedInBlock] false) left
/// the account untouched. One that failed inside a block still paid its fee
/// and used its sequence, so the next transaction needs a fresh sequence.
///
/// ```dart
/// try {
///   await rpcClient.broadcastTransaction(transactionBytes);
/// } on TransactionRejectedException catch (exception) {
///   print(exception.errorType); // for example /std.OutOfGasError
/// }
/// ```
class TransactionRejectedException implements Exception {
  /// Creates the exception for an [errorType] the node reported, with its
  /// [log].
  const TransactionRejectedException({
    required this.errorType,
    required this.log,
    required this.isIncludedInBlock,
    this.blockHeight,
  });

  /// The amino type of the error, such as `/std.OutOfGasError` or
  /// `/std.UnauthorizedError`.
  final String errorType;

  /// The node's explanation, including its stack trace.
  final String log;

  /// Whether the transaction made it into a block, paying its fee and using
  /// its sequence, before it failed.
  final bool isIncludedInBlock;

  /// Height of the block that holds the failed transaction, when
  /// [isIncludedInBlock] is true.
  final int? blockHeight;

  @override
  String toString() =>
      'TransactionRejectedException: $errorType'
      '${isIncludedInBlock ? ' in block $blockHeight' : ''}';
}
