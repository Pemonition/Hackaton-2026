import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const HackathonClientApp());
}

class HackathonClientApp extends StatelessWidget {
  const HackathonClientApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hackathon Client',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: const Scaffold(
        body: Center(child: Text('Flutter client scaffold')),
      ),
    );
  }
}
