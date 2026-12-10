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
   shows the GNOT balance and the address, with a button that copies the
   address to share it. Fund it from the onyx-1 faucet.
2. Send GNOT: enter a `g1` address and an amount, then tap Review. The app
   checks the address checksum and that the node serves onyx-1, then
   simulates the send to estimate its fee at the current gas price. The
   preview appears only if the simulation succeeds and the balance covers
   the amount plus the fee; otherwise the app shows why the send would
   fail. Approve with Face ID or a fingerprint. The app shows the
   transaction hash, block and gas used once a block includes the
   transaction, or the hash alone if none does within 30 seconds.
3. Send from a vault: if the wallet's address owns a vault in the
   [vault realm](../../contracts/vault/README.md) on onyx-1
   (`gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1`), Send
   calls the vault's `Withdraw` in place of a `MsgSend`, so the realm
   enforces the daily limit on chain. When you tap Review, the app reads the
   vault's `BalanceInUgnot` and `RemainingDailyLimitInUgnot` and refuses, before
   any simulation or signature, an amount above either one. The error
   names the most you can send. The wallet pays only the fee and the vault
   pays the amount. The preview shows the realm call, and how much of the
   daily limit is left after the send. If the vault refuses a send after
   the preview, for example after a send from another phone, the app shows
   a plain-language reason in place of the realm's error text. The app has
   no vault screen: open a vault and approve larger withdrawals with
   gnokey, as the vault README shows.

Known limits:

- The recovery phrase is a Dart `String` while it is in the import field,
  since a text field can hold nothing else. Only the seed derived from it is
  kept, in bytes that are zeroed after use.
- On iOS, storing and unlocking a seed needs a physical iPhone: the
  simulator cannot create a Secure Enclave key bound to biometrics. An
  Android emulator with an enrolled fingerprint can run the flow, though its
  keystore is not backed by real hardware.

## Testing

```bash
flutter test                    # view models
flutter test integration_test   # end-to-end flow on a device
```
