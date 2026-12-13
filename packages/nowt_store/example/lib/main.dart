import 'package:flutter/material.dart';
import 'package:nowt_store/nowt_store.dart';

void main() {
  runApp(const NowtStoreExampleApp());
}

/// Shows whether a seed is stored on this device.
class NowtStoreExampleApp extends StatelessWidget {
  /// Creates the example app.
  const NowtStoreExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('nowt_store example')),
        body: Center(
          child: FutureBuilder<bool>(
            future: NowtStore().hasStoredSeed(),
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
