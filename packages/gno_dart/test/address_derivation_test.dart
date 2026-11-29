import 'dart:convert';
import 'dart:typed_data';

import 'package:gno_dart/gno_dart.dart';
import 'package:test/test.dart';

// Expected addresses come from gnokey v1.8.0 for the public gnodev test1
// mnemonic (TEST ONLY) at derivation index 0 and 1. The two keys cover both
// compressed public key prefixes, 0x03 and 0x02.
void main() {
  group('deriveAddressFromPublicKey', () {
    test('matches gnokey for test1 at index 0', () {
      final publicKey = base64Decode(
        'A+FhNtsXHjLfSJk1lB8FbiL4mGPjc50Kt81J7EKDnJ2y',
      );

      expect(
        deriveAddressFromPublicKey(publicKey),
        'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
      );
    });

    test('matches gnokey for test1 at index 1', () {
      final publicKey = base64Decode(
        'AgRVZeBhCNiXMgeopMseJTFgTUwWKdw1TibC+g1lyO3E',
      );

      expect(
        deriveAddressFromPublicKey(publicKey),
        'g1kcdd3n0d472g2p5l8svyg9t0wq6h5857nq992f',
      );
    });

    test('rejects an uncompressed public key', () {
      final uncompressedPublicKey = Uint8List(65)..[0] = 0x04;

      expect(
        () => deriveAddressFromPublicKey(uncompressedPublicKey),
        throwsA(isA<InvalidPublicKeyException>()),
      );
    });

    test('rejects a 33-byte key without a compressed prefix', () {
      final publicKeyWithWrongPrefix = Uint8List(33)..[0] = 0x04;

      expect(
        () => deriveAddressFromPublicKey(publicKeyWithWrongPrefix),
        throwsA(isA<InvalidPublicKeyException>()),
      );
    });
  });
}
