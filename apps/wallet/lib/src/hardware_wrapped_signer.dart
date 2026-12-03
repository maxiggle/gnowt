import 'dart:typed_data';

import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';

/// Signs with the seed in [GnowtStore], which asks for biometrics with
/// the given prompt reason on every signature.
class HardwareWrappedSigner implements TransactionSigner {
  HardwareWrappedSigner({
    required this.publicKey,
    required GnowtStore seedStore,
    required String promptReason,
  }) : _seedStore = seedStore,
       _promptReason = promptReason;

  @override
  final Uint8List publicKey;

  final GnowtStore _seedStore;
  final String _promptReason;

  @override
  Future<Uint8List> createSignature(Uint8List signBytes) =>
      _seedStore.useSeed((seed) async {
        final privateKey = derivePrivateKeyFromSeed(seed);
        try {
          return createTransactionSignature(signBytes, privateKey: privateKey);
        } finally {
          privateKey.fillRange(0, privateKey.length, 0);
        }
      }, promptReason: _promptReason);
}
