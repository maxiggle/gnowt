import 'dart:convert';

import 'package:gno_dart/gno_dart.dart';

void main() {
  final publicKey = base64Decode(
    'A+FhNtsXHjLfSJk1lB8FbiL4mGPjc50Kt81J7EKDnJ2y',
  );
  // Examples print their output so readers can run them.
  // ignore: avoid_print
  print('address: ${deriveAddressFromPublicKey(publicKey)}');
}
