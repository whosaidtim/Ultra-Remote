import 'package:material_ui/material_ui.dart';

/// Einstiegspunkt der App „Ultra Remote“.
void main() {
  runApp(const UltraRemoteApp());
}

/// Platzhalter-Grundgerüst der App. Wird in den nächsten Schritten ausgebaut.
class UltraRemoteApp extends StatelessWidget {
  const UltraRemoteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ultra Remote',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3F51B5)),
      ),
      home: const Scaffold(
        body: Center(child: Text('Ultra Remote')),
      ),
    );
  }
}
