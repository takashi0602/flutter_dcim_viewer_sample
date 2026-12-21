import 'package:material_ui/material_ui.dart';

import 'photo_list_page.dart';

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
      home: const PhotoListPage(),
    );
  }
}
