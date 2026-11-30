import 'package:flutter/material.dart';
import 'package:gnowt_store/gnowt_store.dart';

void main() {
  runApp(const GnowtStoreExampleApp());
}

/// Shows whether a seed is stored on this device.
class GnowtStoreExampleApp extends StatelessWidget {
  /// Creates the example app.
  const GnowtStoreExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('gnowt_store example')),
        body: Center(
          child: FutureBuilder<bool>(
            future: GnowtStore().hasStoredSeed(),
            builder: (context, snapshot) => Text(switch (snapshot) {
              AsyncSnapshot(hasError: true) => 'Error: ${snapshot.error}',
              AsyncSnapshot(data: true) => 'A seed is stored',
              AsyncSnapshot(data: false) => 'No seed stored',
              _ => 'Checking…',
            }),
          ),
        ),
      ),
    );
  }
}
