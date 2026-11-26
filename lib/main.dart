import 'package:flutter/material.dart';

void main() {
  runApp(const SafeSmsApp());
}

/// Root widget. Placeholder until A3 adds the theme and screens.
class SafeSmsApp extends StatelessWidget {
  /// Creates the app.
  const SafeSmsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'SafeSMS',
      home: Scaffold(body: Center(child: Text('SafeSMS'))),
    );
  }
}
