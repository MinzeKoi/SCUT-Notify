import 'package:flutter/material.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SCUT-Notify',
      home: Scaffold(
        appBar: AppBar(title: const Text('SCUT-Notify')),
        body: const Center(child: Text('项目初始化完成')),
      ),
    );
  }
}
