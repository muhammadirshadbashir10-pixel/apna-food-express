import 'package:flutter/material.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ApnaFoodExpressTestApp());
}

class ApnaFoodExpressTestApp extends StatelessWidget {
  const ApnaFoodExpressTestApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Apna Food Express',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFFF5722)),
        useMaterial3: true,
      ),
      home: const SafeStartScreen(),
    );
  }
}

class SafeStartScreen extends StatefulWidget {
  const SafeStartScreen({super.key});

  @override
  State<SafeStartScreen> createState() => _SafeStartScreenState();
}

class _SafeStartScreenState extends State<SafeStartScreen> {
  String _selectedRole = 'کسٹمر';
  String _selectedCity = 'Vehari';
  int _counter = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Apna Food Express', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFFFF5722),
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ایپ محفوظ طریقے سے کھل گئی ہے!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.green),
            ),
            const SizedBox(height: 12),
            const Text(
              'اگر یہ اسکرین موبائل پر بیک نہیں ہو رہی تو اس کا مطلب ہے کہ ایپ کا بنیادی بلڈ چل رہا ہے اور اب ہم اس میں فیچرز محفوظ طریقے سے شامل کر سکتے ہیں۔',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'کسٹمر', label: Text('کسٹمر')),
                ButtonSegment(value: 'فوڈ پوائنٹ', label: Text('فوڈ پوائنٹ')),
                ButtonSegment(value: 'رائیڈر', label: Text('رائیڈر')),
              ],
              selected: {_selectedRole},
              onSelectionChanged: (s) => setState(() => _selectedRole = s.first),
            ),
            const SizedBox(height: 16),
            Text('منتخب کردار: $_selectedRole | شہر: $_selectedCity', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF5722),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () {
                setState(() {
                  _counter++;
                  _selectedCity = _selectedCity == 'Vehari' ? 'Multan' : 'Vehari';
                });
              },
              child: Text('ٹیسٹ بٹن دبائیں ($_counter)'),
            ),
          ],
        ),
      ),
    );
  }
}