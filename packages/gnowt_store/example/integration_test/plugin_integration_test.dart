import 'package:flutter_test/flutter_test.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('no seed is stored after a wipe', (tester) async {
    final store = GnowtStore();

    await store.wipeSeed();

    expect(await store.hasStoredSeed(), isFalse);
  });
}
