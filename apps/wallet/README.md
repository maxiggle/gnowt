# wallet

The gnowt Flutter app for iOS and Android: a gno.land wallet whose key is
protected by the phone's secure hardware.

It joins the two packages: `gnowt_store` unwraps the seed after a biometric
approval, and `gno_dart` builds, signs and broadcasts the transaction. Before
every biometric prompt the app shows a readable preview of the transaction
(realm, function, arguments, amount, fee). No blind signing.

Identifiers: `app.gnowt.xyz` (iOS bundle ID and Android application ID).

## Usage

The app talks to onyx-1 at `https://rpc.onyx.testnets.gno.land:443`.

1. Import a wallet by typing its 12 to 24-word recovery phrase. The app
   rejects a misspelled word or a failed BIP-39 checksum, derives the gnokey
   address `m/44'/118'/0'/0/0`, stores the seed with `gnowt_store`, and
   shows the address and GNOT balance. Fund it from the onyx-1 faucet.
2. Send GNOT: enter a `g1` address and an amount, check the preview, then
   approve with Face ID or a fingerprint. Before the prompt, the app checks
   the address checksum, that the node serves onyx-1, and that the balance
   covers the amount plus the fee. It shows the transaction hash, block and
   gas used once a block includes the transaction, or the hash alone if
   none does within 30 seconds.

Known limits:

- The recovery phrase is a Dart `String` while it is in the import field,
  since a text field can hold nothing else. Only the seed derived from it is
  kept, in bytes that are zeroed after use.
- Every `MsgSend` uses a fixed fee of 1 GNOT for up to 2,000,000 gas until
  `gno_dart` can simulate gas.
- On iOS, storing and unlocking a seed needs a physical iPhone: the
  simulator cannot create a Secure Enclave key bound to biometrics. An
  Android emulator with an enrolled fingerprint can run the flow, though its
  keystore is not backed by real hardware.

## Testing

```bash
flutter test                    # view models
flutter test integration_test   # end-to-end flow on a device
```
