import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const DcimViewerApp());
}

class DcimViewerApp extends StatelessWidget {
  const DcimViewerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DCIM Viewer',
      theme: ThemeData(
        colorScheme: .fromSeed(seedColor: Colors.teal, brightness: .dark),
      ),
      home: const Scaffold(body: Center(child: Text('DCIM Viewer'))),
    );
  }
}
