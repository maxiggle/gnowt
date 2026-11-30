import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:gnowt_store/gnowt_store_exceptions.dart';
import 'package:gnowt_store/gnowt_store_platform_interface.dart';

/// An implementation of [GnowtStorePlatform] that uses method channels.
///
/// The native side reports failures as `PlatformException`s whose codes
/// this class turns into typed exceptions.
class MethodChannelGnowtStore extends GnowtStorePlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('gnowt_store');

  @override
  Future<bool> hasStoredSeed() async =>
      (await _invokeNativeMethod<bool>('hasStoredSeed'))!;

  @override
  Future<void> storeSeed(Uint8List seed, {required String promptReason}) =>
      _invokeNativeMethod<void>('storeSeed', {
        'seed': seed,
        'promptReason': promptReason,
      });

  @override
  Future<Uint8List> readSeed({required String promptReason}) async =>
      (await _invokeNativeMethod<Uint8List>('readSeed', {
        'promptReason': promptReason,
      }))!;

  @override
  Future<void> wipeSeed() => _invokeNativeMethod<void>('wipeSeed');

  Future<T?> _invokeNativeMethod<T>(
    String method, [
    Map<String, Object>? arguments,
  ]) async {
    try {
      return await methodChannel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (exception) {
      throw switch (exception.code) {
        'biometricCancelled' => const BiometricCancelledException(),
        'biometricUnavailable' => const BiometricUnavailableException(),
        'seedInvalidated' => const SeedInvalidatedException(),
        'seedNotFound' => const SeedNotFoundException(),
        'seedAlreadyStored' => const SeedAlreadyStoredException(),
        _ => exception,
      };
    }
  }
}
