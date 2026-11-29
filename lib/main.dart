import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

typedef JsonMap = Map<String, dynamic>;
typedef StringMap = Map<String, String>;
typedef FireQuery = Query<JsonMap>;
typedef FireSnap = QuerySnapshot<JsonMap>;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? startupError;

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };

  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 12));
  } catch (e) {
    startupError = 'Firebase Init Error: $e';
  }

  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState(startupError: startupError)..init(),
      child: const ApnaFoodExpressApp(),
    ),
  );
}

class ApnaFoodExpressApp extends StatelessWidget {
  const ApnaFoodExpressApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Apna Food Express',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF5722),
          primary: const Color(0xFFFF5722),
          secondary: const Color(0xFFFFC107),
        ),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: const RootGate(),
    );
  }
}

class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.currentStartupError != null && state.currentStartupError!.isNotEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Startup Diagnostic')),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'ایپ شروع ہوتے وقت یہ پیغام آیا:',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Text(state.currentStartupError!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () => state.clearStartupErrorAndContinue(),
                child: const Text('پھر بھی آگے بڑھیں (Continue)'),
              ),
            ],
          ),
        ),
      );
    }
    if (state.isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: Color(0xFFFF5722))),
      );
    }
    if (!state.seenOnboarding) {
      return const OnboardingScreen();
    }
    if (state.userRole == null) {
      return const LoginScreen();
    }
    if (state.userRole == 'seller') {
      return const SellerDashboardScreen();
    }
    if (state.userRole == 'rider') {
      return const RiderDashboardScreen();
    }
    return const CustomerMainScreen();
  }
}

class AppState extends ChangeNotifier {
  final String? startupError;
  String? _activeError;

  AppState({this.startupError}) : _activeError = startupError;

  String? get currentStartupError => _activeError;

  void clearStartupErrorAndContinue() {
    _activeError = null;
    notifyListeners();
  }

  bool isLoading = true;
  bool seenOnboarding = false;
  String? userRole;
  String userId = '';
  String userName = '';
  String userPhone = '';
  String userCity = 'Vehari';
  String? filterShopId;

  String bannerText = '🔥 خوش آمدید! وہاڑی اور پورے پاکستان کی بہترین لائیو فوڈ ڈیلز';
  String jazzCashNo = '03238829810';
  String easyPaisaNo = '03151273810';
  String bankDetails = 'Meezan Bank - Muhammad Irshad';

  bool riderOnline = true;
  double walletBalance = 500.0;

  StreamSubscription? _configSub;

  FirebaseFirestore? get _safeDb {
    try {
      if (Firebase.apps.isEmpty) return null;
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      seenOnboarding = prefs.getBool('seenOnboarding') ?? false;
      userRole = prefs.getString('userRole');
      userId = prefs.getString('userId') ?? 'user_${DateTime.now().millisecondsSinceEpoch}';
      userName = prefs.getString('userName') ?? 'Muhammad Irshad';
      userPhone = prefs.getString('userPhone') ?? '03238829810';
      userCity = prefs.getString('userCity') ?? 'Vehari';
      walletBalance = prefs.getDouble('walletBalance') ?? 500.0;

      await prefs.setString('userId', userId);
      _listenToAdminConfig();
    } catch (e) {
      _activeError = (_activeError == null) ? 'Init Error: $e' : '$_activeError\nInit Error: $e';
    }
    isLoading = false;
    notifyListeners();
  }

  void _listenToAdminConfig() {
    final db = _safeDb;
    if (db == null) return;
    try {
      _configSub = db.collection('app_config').doc('global').snapshots().listen(
        (doc) {
          if (doc.exists && doc.data() != null) {
            final d = doc.data()!;
            bannerText = d['bannerText'] ?? bannerText;
            jazzCashNo = d['jazzCashNo'] ?? jazzCashNo;
            easyPaisaNo = d['easyPaisaNo'] ?? easyPaisaNo;
            bankDetails = d['bankDetails'] ?? bankDetails;
            notifyListeners();
          }
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _configSub?.cancel();
    super.dispose();
  }

  Future<void> completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('seenOnboarding', true);
    seenOnboarding = true;
    notifyListeners();
  }

  Future<void> login(String role, String name, String phone, String city) async {
    final prefs = await SharedPreferences.getInstance();
    userRole = role;
    userName = name.trim().isEmpty ? 'User' : name.trim();
    userPhone = phone.trim().isEmpty ? '03000000000' : phone.trim();
    userCity = city;
    if (role == 'seller') {
      userId = 'shop_${userPhone.replaceAll(RegExp(r'[^0-9]'), '')}';
    } else if (role == 'rider') {
      userId = 'rider_${userPhone.replaceAll(RegExp(r'[^0-9]'), '')}';
    } else {
      userId = 'cust_${userPhone.replaceAll(RegExp(r'[^0-9]'), '')}';
    }
    await prefs.setString('userRole', role);
    await prefs.setString('userId', userId);
    await prefs.setString('userName', userName);
    await prefs.setString('userPhone', userPhone);
    await prefs.setString('userCity', userCity);
    notifyListeners();
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('userRole');
    userRole = null;
    filterShopId = null;
    notifyListeners();
  }

  void setCity(String city) async {
    userCity = city;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('userCity', city);
    notifyListeners();
  }

  void setShopFilter(String? shopId) {
    filterShopId = shopId;
    notifyListeners();
  }

  Future<void> saveDeal({
    String? docId,
    required String title,
    required String desc,
    required int price,
    required int delivery,
    required String category,
    String? imageBase64,
  }) async {
    final db = _safeDb;
    if (db == null) return;
    final data = <String, dynamic>{
      'title': title,
      'desc': desc,
      'price': price,
      'delivery': delivery,
      'category': category,
      'city': userCity,
      'shopId': userId,
      'shopName': userName,
      'shopPhone': userPhone,
      'imageBase64': imageBase64 ?? '',
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (docId == null) {
      data['createdAt'] = FieldValue.serverTimestamp();
      await db.collection('deals').add(data);
    } else {
      await db.collection('deals').doc(docId).update(data);
    }
  }

  Future<void> deleteDeal(String docId) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('deals').doc(docId).delete();
  }

  Future<void> placeOrder(JsonMap deal, String orderType, int qty, double advancePaid) async {
    final db = _safeDb;
    if (db == null) return;
    final int total = ((deal['price'] ?? 0) as int) * qty + (orderType == 'Home Delivery' ? ((deal['delivery'] ?? 0) as int) : 0);
    await db.collection('orders').add({
      'dealTitle': deal['title'],
      'shopId': deal['shopId'],
      'shopName': deal['shopName'],
      'shopPhone': deal['shopPhone'] ?? '03238829810',
      'customerId': userId,
      'customerName': userName,
      'customerPhone': userPhone,
      'city': userCity,
      'orderType': orderType,
      'qty': qty,
      'total': total,
      'advancePaid': advancePaid,
      'status': 'Preparing',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateAdminConfig(String banner, String jc, String ep, String bank) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('app_config').doc('global').set({
      'bannerText': banner,
      'jazzCashNo': jc,
      'easyPaisaNo': ep,
      'bankDetails': bank,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deductRiderCommission() async {
    walletBalance = (walletBalance - 15).clamp(0, 99999);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('walletBalance', walletBalance);
    notifyListeners();
  }

  Future<void> submitRiderTopup(String tid, double amount) async {
    final db = _safeDb;
    if (db != null) {
      await db.collection('topups').add({
        'riderId': userId,
        'riderName': userName,
        'tid': tid,
        'amount': amount,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    walletBalance += amount;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('walletBalance', walletBalance);
    notifyListeners();
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _ctrl = PageController();
  int _idx = 0;

  final List<StringMap> _pages = [
    {
      'icon': '🍔',
      'title': 'لائیو فوڈ ڈیلز (Live Marketplace)',
      'sub': 'اپنے شہر کے ریسٹورنٹس اور فوڈ پوائنٹس کی تازہ ڈیلز براہِ راست دیکھیں اور آرڈر کریں۔',
    },
    {
      'icon': '🎉',
      'title': 'پارٹی ہال اور ایونٹ بکنگ',
      'sub': 'صرف 30% ایڈوانس ادا کر کے برتھ ڈے، فیملی ڈنر اور پارٹی ہال بک کریں۔',
    },
    {
      'icon': '💬',
      'title': 'براہِ راست چیٹ، وائس نوٹ اور QR',
      'sub': 'دکاندار سے براہِ راست ریٹ طے کریں، وائس میسج بھیجیں یا دکان کا QR کوڈ اسکین کریں۔',
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _ctrl,
                onPageChanged: (v) => setState(() => _idx = v),
                itemCount: _pages.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_pages[i]['icon']!, style: const TextStyle(fontSize: 80)),
                      const SizedBox(height: 24),
                      Text(
                        _pages[i]['title']!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _pages[i]['sub']!,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: Colors.grey[700]),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF5722),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    if (_idx < 2) {
                      _ctrl.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
                    } else {
                      context.read<AppState>().completeOnboarding();
                    }
                  },
                  child: Text(_idx < 2 ? 'آگے بڑھیں (Next)' : 'شروع کریں (Get Started)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String _role = 'customer';
  String _city = 'Vehari';
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Apna Food Express', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: Text('🍲', style: TextStyle(fontSize: 64))),
            const SizedBox(height: 12),
            const Text(
              'لائیو فوڈ مارکیٹ پلیس میں خوش آمدید',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),
            const Text('اپنا کردار منتخب کریں (Select Role):', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'customer', label: Text('کسٹمر'), icon: Icon(Icons.person)),
                ButtonSegment(value: 'seller', label: Text('فوڈ پوائنٹ'), icon: Icon(Icons.store)),
                ButtonSegment(value: 'rider', label: Text('رائیڈر'), icon: Icon(Icons.delivery_dining)),
              ],
              selected: {_role},
              onSelectionChanged: (s) => setState(() => _role = s.first),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: _role == 'seller' ? 'دکان / ریسٹورنٹ کا نام' : 'آپ کا پورا نام',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.badge),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'موبائل نمبر (مثال: 03001234567)',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.phone),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _city,
              decoration: const InputDecoration(
                labelText: 'شہر منتخب کریں (City)',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.location_city),
              ),
              items: ['Vehari', 'Multan', 'Lahore', 'Burewala', 'Mailsi', 'All Cities']
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) => setState(() => _city = v ?? 'Vehari'),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF5722),
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  if (_nameCtrl.text.trim().isEmpty || _phoneCtrl.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('براہِ کرم نام اور موبائل نمبر درج کریں')),
                    );
                    return;
                  }
                  context.read<AppState>().login(_role, _nameCtrl.text, _phoneCtrl.text, _city);
                },
                child: const Text('لاگ ان کریں (Continue)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CustomerMainScreen extends StatefulWidget {
  const CustomerMainScreen({super.key});

  @override
  State<CustomerMainScreen> createState() => _CustomerMainScreenState();
}

class _CustomerMainScreenState extends State<CustomerMainScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final screens = [
      const CustomerHomeScreen(),
      const PreOrderChatListScreen(),
      const OrderTrackerScreen(),
      const AiAssistantScreen(),
    ];

    return Scaffold(
      body: screens[_tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.restaurant_menu), label: 'ڈیلز'),
          NavigationDestination(icon: Icon(Icons.chat), label: 'لائیو چیٹ'),
          NavigationDestination(icon: Icon(Icons.receipt_long), label: 'آرڈرز'),
          NavigationDestination(icon: Icon(Icons.smart_toy), label: 'AI مددگار'),
        ],
      ),
    );
  }
}

class CustomerHomeScreen extends StatelessWidget {
  const CustomerHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final FireQuery query = FirebaseFirestore.instance
        .collection('deals')
        .orderBy('createdAt', descending: true);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Apna Food Express', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            Text('شہر: ${state.userCity}', style: const TextStyle(fontSize: 12, color: Colors.deepOrange)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'QR کوڈ اسکین کریں',
            icon: const Icon(Icons.qr_code_scanner, color: Colors.deepOrange),
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const ScannerScreen()));
            },
          ),
          IconButton(
            tooltip: 'سیٹنگز / مدد',
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen()));
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: Colors.amber[100],
            child: Text(
              state.bannerText,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['Vehari', 'Multan', 'Lahore', 'Burewala', 'Mailsi', 'All Cities'].map((c) {
                        final selected = state.userCity == c;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(c),
                            selected: selected,
                            onSelected: (_) {
                              state.setShopFilter(null);
                              state.setCity(c);
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (state.filterShopId != null)
            Container(
              color: Colors.green[50],
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.qr_code, size: 18, color: Colors.green),
                  const SizedBox(width: 8),
                  Expanded(child: Text('فلٹر شدہ دکان: ${state.filterShopId}', style: const TextStyle(fontWeight: FontWeight.bold))),
                  TextButton(
                    onPressed: () => state.setShopFilter(null),
                    child: const Text('سب دکھائیں'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: StreamBuilder<FireSnap>(
              stream: query.snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('سرور سے رابطہ نہیں ہو سکا: ${snapshot.error}'));
                }
                final allDocs = snapshot.data?.docs ?? [];
                final filteredDocs = allDocs.where((doc) {
                  final d = doc.data();
                  if (state.filterShopId != null && state.filterShopId!.isNotEmpty) {
                    return d['shopId'] == state.filterShopId;
                  }
                  if (state.userCity != 'All Cities') {
                    return (d['city'] ?? 'Vehari') == state.userCity;
                  }
                  return true;
                }).toList();

                if (filteredDocs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('🍽️', style: TextStyle(fontSize: 54)),
                          const SizedBox(height: 12),
                          Text(
                            '${state.userCity} میں ابھی کوئی لائیو ڈیل پوسٹ نہیں ہوئی۔\nAll Cities منتخب کریں یا فوڈ پوائنٹ بن کر پہلی ڈیل پوسٹ کریں!',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey[700], fontSize: 15),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: filteredDocs.length,
                  itemBuilder: (context, i) {
                    final doc = filteredDocs[i];
                    final d = doc.data();
                    return _buildLiveDealCard(context, doc.id, d);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveDealCard(BuildContext context, String docId, JsonMap d) {
    final String imgB64 = (d['imageBase64'] ?? '').toString();
    Uint8List? imageBytes;
    if (imgB64.isNotEmpty) {
      try {
        imageBytes = base64Decode(imgB64);
      } catch (_) {}
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => BookingDetailsScreen(dealId: docId, deal: d)),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (imageBytes != null)
              Image.memory(imageBytes, height: 185, width: double.infinity, fit: BoxFit.cover)
            else
              Container(
                height: 130,
                width: double.infinity,
                color: Colors.deepOrange[50],
                child: const Center(child: Text('🍔🍕', style: TextStyle(fontSize: 48))),
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          d['title'] ?? 'Special Deal',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green[700],
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Rs. ${d['price']}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(d['desc'] ?? '', style: TextStyle(color: Colors.grey[700])),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(Icons.store, size: 16, color: Colors.deepOrange),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${d['shopName'] ?? 'Food Point'} (${d['city'] ?? ''})',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                      Text(
                        'ڈیلیوری: Rs. ${d['delivery'] ?? 0}',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BookingDetailsScreen extends StatefulWidget {
  final String dealId;
  final JsonMap deal;

  const BookingDetailsScreen({super.key, required this.dealId, required this.deal});

  @override
  State<BookingDetailsScreen> createState() => _BookingDetailsScreenState();
}

class _BookingDetailsScreenState extends State<BookingDetailsScreen> {
  String _orderType = 'Home Delivery';
  int _qty = 1;
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final int price = (widget.deal['price'] ?? 0) as int;
    final int delivery = _orderType == 'Home Delivery' ? ((widget.deal['delivery'] ?? 0) as int) : 0;
    final int total = (price * _qty) + delivery;
    final double advance = _orderType == 'Party Booking' ? (total * 0.30) : 0.0;

    return Scaffold(
      appBar: AppBar(title: Text(widget.deal['title'] ?? 'ڈیل کی تفصیل')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: Colors.orange[50],
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.deal['title'] ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Text('فوڈ پوائنٹ: ${widget.deal['shopName'] ?? ''}'),
                    Text('فی ڈیل قیمت: Rs. $price'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('آرڈر کی قسم منتخب کریں:', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'Home Delivery', label: Text('ہوم ڈیلیوری')),
                ButtonSegment(value: 'Table Booking', label: Text('ٹیبل بکنگ')),
                ButtonSegment(value: 'Party Booking', label: Text('پارٹی ہال')),
              ],
              selected: {_orderType},
              onSelectionChanged: (s) => setState(() => _orderType = s.first),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('تعداد (Quantity):', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    IconButton(
                      onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text('$_qty', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    IconButton(
                      onPressed: () => setState(() => _qty++),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 28),
            Text('کل بل (Total Bill): Rs. $total', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            if (_orderType == 'Party Booking') ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.amber[100], borderRadius: BorderRadius.circular(10)),
                child: Text(
                  'پارٹی ہال بکنگ کے لیے 30% ایڈوانس: Rs. ${advance.toStringAsFixed(0)}\nایڈوانس نمبر: JazzCash ${state.jazzCashNo} / EasyPaisa ${state.easyPaisaNo}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
            const SizedBox(height: 20),
            OutlinedButton.icon(
              icon: const Icon(Icons.chat_bubble_outline),
              label: const Text('دکاندار سے لائیو چیٹ / ریٹ طے کریں (Live Chat & Voice)'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () {
                final shopId = (widget.deal['shopId'] ?? 'shop_default').toString();
                final chatRoomId = '${state.userId}_$shopId';
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PreOrderNegotiationScreen(
                      chatRoomId: chatRoomId,
                      otherUserId: shopId,
                      otherUserName: (widget.deal['shopName'] ?? 'Food Point').toString(),
                      otherUserPhone: (widget.deal['shopPhone'] ?? state.jazzCashNo).toString(),
                      dealTitle: (widget.deal['title'] ?? '').toString(),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF5722),
                  foregroundColor: Colors.white,
                ),
                onPressed: _submitting
                    ? null
                    : () async {
                        setState(() => _submitting = true);
                        await state.placeOrder(widget.deal, _orderType, _qty, advance);
                        if (!mounted) return;
                        setState(() => _submitting = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('✅ آپ کا آرڈر لائیو سرور پر بھیج دیا گیا ہے!')),
                        );
                        Navigator.pop(context);
                      },
                child: Text(_submitting ? 'بھیجا جا رہا ہے...' : 'آرڈر کنفرم کریں (Confirm Order)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PreOrderChatListScreen extends StatelessWidget {
  const PreOrderChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('لائیو چیٹ ان باکس (Live Chats)')),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance
            .collection('chats')
            .where('participants', arrayContains: state.userId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'ابھی کوئی لائیو چیٹ شروع نہیں ہوئی۔\nکسی بھی ڈیل میں جا کر "دکاندار سے لائیو چیٹ" دبائیں۔',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: Colors.grey),
                ),
              ),
            );
          }

          return ListView.separated(
            itemCount: docs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final doc = docs[i];
              final d = doc.data();
              final bool isCustomer = state.userRole == 'customer';
              final String title = isCustomer
                  ? (d['shopName'] ?? 'Food Point')
                  : (d['customerName'] ?? 'Customer');
              final String phone = isCustomer
                  ? (d['shopPhone'] ?? state.jazzCashNo)
                  : (d['customerPhone'] ?? '');

              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.deepOrange,
                  child: Text(title.isNotEmpty ? title[0].toUpperCase() : 'U', style: const TextStyle(color: Colors.white)),
                ),
                title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(d['lastMessage'] ?? 'نئی گفتگو', maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PreOrderNegotiationScreen(
                        chatRoomId: doc.id,
                        otherUserId: isCustomer ? (d['shopId'] ?? '') : (d['customerId'] ?? ''),
                        otherUserName: title,
                        otherUserPhone: phone,
                        dealTitle: d['dealTitle'] ?? '',
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class PreOrderNegotiationScreen extends StatefulWidget {
  final String chatRoomId;
  final String otherUserId;
  final String otherUserName;
  final String otherUserPhone;
  final String dealTitle;

  const PreOrderNegotiationScreen({
    super.key,
    required this.chatRoomId,
    required this.otherUserId,
    required this.otherUserName,
    required this.otherUserPhone,
    required this.dealTitle,
  });

  @override
  State<PreOrderNegotiationScreen> createState() => _PreOrderNegotiationScreenState();
}

class _PreOrderNegotiationScreenState extends State<PreOrderNegotiationScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  bool _isRecording = false;
  String? _playingMsgId;

  @override
  void initState() {
    super.initState();
    _initChatRoom();
  }

  Future<void> _initChatRoom() async {
    final state = context.read<AppState>();
    final roomRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatRoomId);
    final snap = await roomRef.get();
    if (!snap.exists) {
      await roomRef.set({
        'participants': [state.userId, widget.otherUserId],
        'customerId': state.userRole == 'customer' ? state.userId : widget.otherUserId,
        'customerName': state.userRole == 'customer' ? state.userName : widget.otherUserName,
        'customerPhone': state.userRole == 'customer' ? state.userPhone : widget.otherUserPhone,
        'shopId': state.userRole == 'seller' ? state.userId : widget.otherUserId,
        'shopName': state.userRole == 'seller' ? state.userName : widget.otherUserName,
        'shopPhone': state.userRole == 'seller' ? state.userPhone : widget.otherUserPhone,
        'dealTitle': widget.dealTitle,
        'lastMessage': 'گفتگو شروع ہوئی',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> _sendTextMessage() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();
    final state = context.read<AppState>();
    final roomRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatRoomId);

    await roomRef.collection('messages').add({
      'senderId': state.userId,
      'senderName': state.userName,
      'type': 'text',
      'text': text,
      'status': 'delivered',
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await roomRef.set({
      'lastMessage': text,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _toggleVoiceRecording() async {
    final state = context.read<AppState>();
    if (!_isRecording) {
      if (await _recorder.hasPermission()) {
        final dir = await getTemporaryDirectory();
        final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000), path: path);
        setState(() => _isRecording = true);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('مائیکروفون کی اجازت درکار ہے')),
        );
      }
    } else {
      final path = await _recorder.stop();
      setState(() => _isRecording = false);
      if (path != null) {
        final bytes = await File(path).readAsBytes();
        final b64Audio = base64Encode(bytes);
        final roomRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatRoomId);

        await roomRef.collection('messages').add({
          'senderId': state.userId,
          'senderName': state.userName,
          'type': 'voice',
          'audioBase64': b64Audio,
          'status': 'delivered',
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        });

        await roomRef.set({
          'lastMessage': '🎤 وائس میسج (Voice Note)',
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    }
  }

  Future<void> _playVoice(String msgId, String b64) async {
    try {
      if (_playingMsgId == msgId) {
        await _player.stop();
        setState(() => _playingMsgId = null);
        return;
      }
      final bytes = base64Decode(b64);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/play_$msgId.m4a');
      await file.writeAsBytes(bytes);
      setState(() => _playingMsgId = msgId);
      await _player.play(DeviceFileSource(file.path));
      _player.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _playingMsgId = null);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('آڈیو چلانے میں خرابی: $e')));
    }
  }

  Future<void> _makeDirectCall() async {
    final uri = Uri.parse('tel:${widget.otherUserPhone}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final messagesRef = FirebaseFirestore.instance
        .collection('chats')
        .doc(widget.chatRoomId)
        .collection('messages')
        .orderBy('createdAt', descending: false);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.otherUserName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(
              widget.dealTitle.isNotEmpty ? widget.dealTitle : 'آن لائن چیٹ',
              style: const TextStyle(fontSize: 11, color: Colors.green),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'براہِ راست کال کریں',
            icon: const Icon(Icons.call, color: Colors.green),
            onPressed: _makeDirectCall,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<FireSnap>(
              stream: messagesRef.snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data!.docs;

                for (final doc in docs) {
                  final data = doc.data();
                  if (data['senderId'] != state.userId && data['isRead'] == false) {
                    doc.reference.update({'isRead': true, 'status': 'read'});
                  }
                }

                if (docs.isEmpty) {
                  return const Center(
                    child: Text('سلام لکھیں یا مائیک دبا کر وائس میسج بھیجیں!'),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (context, i) {
                    final doc = docs[i];
                    final m = doc.data();
                    final bool isMe = m['senderId'] == state.userId;
                    final bool isPending = doc.metadata.hasPendingWrites;
                    final bool isRead = m['isRead'] == true;

                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                        decoration: BoxDecoration(
                          color: isMe ? const Color(0xFFFFE0B2) : Colors.grey[200],
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (m['type'] == 'voice')
                              InkWell(
                                onTap: () => _playVoice(doc.id, m['audioBase64'] ?? ''),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _playingMsgId == doc.id ? Icons.stop_circle : Icons.play_circle_fill,
                                      color: Colors.deepOrange,
                                      size: 30,
                                    ),
                                    const SizedBox(width: 8),
                                    const Text('وائس پیغام سنیں', style: TextStyle(fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              )
                            else
                              Text(m['text'] ?? '', style: const TextStyle(fontSize: 15)),
                            const SizedBox(height: 4),
                            if (isMe)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    isRead ? 'پڑھ لیا' : (isPending ? 'بھیجا جا رہا ہے' : 'ڈیلیور'),
                                    style: TextStyle(fontSize: 10, color: Colors.grey[700]),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    isPending ? Icons.done : Icons.done_all,
                                    size: 16,
                                    color: isRead ? Colors.blue : Colors.grey[600],
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            color: Colors.white,
            child: Row(
              children: [
                GestureDetector(
                  onTap: _toggleVoiceRecording,
                  child: CircleAvatar(
                    backgroundColor: _isRecording ? Colors.red : Colors.deepOrange[100],
                    child: Icon(
                      _isRecording ? Icons.stop : Icons.mic,
                      color: _isRecording ? Colors.white : Colors.deepOrange,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    decoration: InputDecoration(
                      hintText: _isRecording ? 'ریکارڈنگ جاری ہے... روکنے کے لیے دبائیں' : 'پیغام لکھیں...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  backgroundColor: const Color(0xFFFF5722),
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white),
                    onPressed: _sendTextMessage,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  bool _scanned = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('دکان کا QR کوڈ اسکین کریں')),
      body: MobileScanner(
        onDetect: (capture) {
          if (_scanned) return;
          for (final barcode in capture.barcodes) {
            final raw = barcode.rawValue ?? '';
            if (raw.isNotEmpty) {
              _scanned = true;
              final shopId = raw.replaceFirst('apnafoodexpress://shop/', '');
              context.read<AppState>().setShopFilter(shopId);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('✅ دکان مل گئی: $shopId')),
              );
              Navigator.pop(context);
              break;
            }
          }
        },
      ),
    );
  }
}

class OrderTrackerScreen extends StatelessWidget {
  const OrderTrackerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('میرے لائیو آرڈرز (My Orders)')),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .where('customerId', isEqualTo: state.userId)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('ابھی تک کوئی آرڈر نہیں لگایا گیا۔'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final o = docs[i].data();
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(backgroundColor: Colors.deepOrange, child: Icon(Icons.fastfood, color: Colors.white)),
                  title: Text('${o['dealTitle']} (x${o['qty']})', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${o['shopName']} • ${o['orderType']}\nکل بل: Rs. ${o['total']}'),
                  trailing: Chip(label: Text(o['status'] ?? 'Preparing')),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class AiAssistantScreen extends StatelessWidget {
  const AiAssistantScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI فوڈ اسسٹنٹ (500 روپے بجٹ)')),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance
            .collection('deals')
            .where('price', isLessThanOrEqualTo: 500)
            .snapshots(),
        builder: (context, snapshot) {
          final docs = snapshot.data?.docs ?? [];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: Colors.orange[50],
                child: const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    '🤖 السلام علیکم! میں نے آپ کے لیے 500 روپے یا اس سے کم قیمت والی تمام لائیو ڈیلز تلاش کر لی ہیں:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (docs.isEmpty)
                const Text('اس وقت 500 روپے سے کم کوئی لائیو ڈیل موجود نہیں۔')
              else
                ...docs.map((doc) {
                  final d = doc.data();
                  return Card(
                    child: ListTile(
                      title: Text(d['title'] ?? ''),
                      subtitle: Text('${d['shopName']} (${d['city']})'),
                      trailing: Text('Rs. ${d['price']}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => BookingDetailsScreen(dealId: doc.id, deal: d)),
                        );
                      },
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}

class SellerDashboardScreen extends StatefulWidget {
  const SellerDashboardScreen({super.key});

  @override
  State<SellerDashboardScreen> createState() => _SellerDashboardScreenState();
}

class _SellerDashboardScreenState extends State<SellerDashboardScreen> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _deliveryCtrl = TextEditingController(text: '50');
  String? _selectedImageBase64;
  String? _editingDocId;
  bool _saving = false;

  Future<void> _pickGalleryImage() async {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 700,
      maxHeight: 700,
      imageQuality: 55,
    );
    if (file != null) {
      final bytes = await file.readAsBytes();
      setState(() {
        _selectedImageBase64 = base64Encode(bytes);
      });
    }
  }

  void _startEdit(String docId, JsonMap d) {
    setState(() {
      _editingDocId = docId;
      _titleCtrl.text = (d['title'] ?? '').toString();
      _descCtrl.text = (d['desc'] ?? '').toString();
      _priceCtrl.text = (d['price'] ?? '').toString();
      _deliveryCtrl.text = (d['delivery'] ?? '50').toString();
      _selectedImageBase64 = (d['imageBase64'] ?? '').toString().isEmpty ? null : d['imageBase64'];
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: Text('سیلر پورٹل: ${state.userName}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: [
          IconButton(
            tooltip: 'کسٹمر چیٹ ان باکس',
            icon: const Icon(Icons.chat, color: Colors.deepOrange),
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const PreOrderChatListScreen()));
            },
          ),
          IconButton(
            tooltip: 'دکان کا QR پوسٹر',
            icon: const Icon(Icons.qr_code),
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopQrPosterScreen()));
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: Colors.amber[100],
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  '🌐 آپ کی پوسٹ کی گئی ہر ڈیل فوراً ${state.userCity} اور تمام شہروں کے کسٹمرز کے موبائل پر لائیو نظر آئے گی۔',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _editingDocId == null ? 'نئی لائیو ڈیل پوسٹ کریں:' : 'ڈیل میں تبدیلی کریں (Edit Deal):',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickGalleryImage,
              child: Container(
                height: 150,
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.deepOrange),
                ),
                child: _selectedImageBase64 != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(base64Decode(_selectedImageBase64!), fit: BoxFit.cover, width: double.infinity),
                      )
                    : const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_photo_alternate, size: 42, color: Colors.deepOrange),
                          SizedBox(height: 6),
                          Text('گیلری سے کھانے کی اصلی تصویر منتخب کریں', style: TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(labelText: 'ڈیل کا نام (مثال: 2 زنگر برگر + فرائز)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descCtrl,
              decoration: const InputDecoration(labelText: 'تفصیل (مثال: فری کولڈرنک کے ساتھ)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _priceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'قیمت (Rs.)', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _deliveryCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'ڈیلیوری چارجز', border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
                onPressed: _saving
                    ? null
                    : () async {
                        if (_titleCtrl.text.trim().isEmpty || _priceCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('ڈیل کا نام اور قیمت لکھنا ضروری ہے')),
                          );
                          return;
                        }
                        setState(() => _saving = true);
                        await state.saveDeal(
                          docId: _editingDocId,
                          title: _titleCtrl.text.trim(),
                          desc: _descCtrl.text.trim(),
                          price: int.tryParse(_priceCtrl.text.trim()) ?? 300,
                          delivery: int.tryParse(_deliveryCtrl.text.trim()) ?? 50,
                          category: 'Fast Food',
                          imageBase64: _selectedImageBase64,
                        );
                        _titleCtrl.clear();
                        _descCtrl.clear();
                        _priceCtrl.clear();
                        setState(() {
                          _selectedImageBase64 = null;
                          _editingDocId = null;
                          _saving = false;
                        });
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('✅ ڈیل لائیو پبلش ہو گئی! اب سب صارفین کو نظر آئے گی۔')),
                        );
                      },
                child: Text(
                  _saving ? 'اپ لوڈ ہو رہا ہے...' : (_editingDocId == null ? 'لائیو پوسٹ کریں (Publish Live)' : 'تبدیلی محفوظ کریں (Update)'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const Divider(height: 36),
            const Text('میری موجودہ لائیو پوسٹس (Edit / Delete):', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            StreamBuilder<FireSnap>(
              stream: FirebaseFirestore.instance
                  .collection('deals')
                  .where('shopId', isEqualTo: state.userId)
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snapshot.data!.docs;
                if (docs.isEmpty) {
                  return const Text('آپ نے ابھی تک کوئی ڈیل پوسٹ نہیں کی۔');
                }
                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final doc = docs[i];
                    final d = doc.data();
                    return Card(
                      child: ListTile(
                        title: Text(d['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('Rs. ${d['price']} | ڈیلیوری: Rs. ${d['delivery']}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit, color: Colors.blue),
                              onPressed: () => _startEdit(doc.id, d),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => state.deleteDeal(doc.id),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen()));
              },
              child: const Text('سیٹنگز اور لاگ آؤٹ (Settings)'),
            ),
          ],
        ),
      ),
    );
  }
}

class ShopQrPosterScreen extends StatelessWidget {
  const ShopQrPosterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final String qrData = 'apnafoodexpress://shop/${state.userId}';

    return Scaffold(
      appBar: AppBar(title: const Text('دکان کا QR کوڈ پوسٹر')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 4,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(state.userName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  const Text('اسکین کریں اور ہماری لائیو ڈیلز دیکھیں'),
                  const SizedBox(height: 20),
                  QrImageView(data: qrData, version: QrVersions.auto, size: 220),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.share),
                    label: const Text('پوسٹر لنک شیئر کریں'),
                    onPressed: () {
                      Share.share('ہماری لائیو فوڈ ڈیلز دیکھنے کے لیے Apna Food Express پر سرچ کریں: ${state.userName} ($qrData)');
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RiderDashboardScreen extends StatefulWidget {
  const RiderDashboardScreen({super.key});

  @override
  State<RiderDashboardScreen> createState() => _RiderDashboardScreenState();
}

class _RiderDashboardScreenState extends State<RiderDashboardScreen> {
  final _tidCtrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('رائیڈر پورٹل (Rider Dashboard)'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen())),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: Colors.green[50],
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('والٹ بیلنس: Rs. ${state.walletBalance.toStringAsFixed(0)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Text('کمیشن بیلنس ریچارج: JazzCash ${state.jazzCashNo}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tidCtrl,
                    decoration: const InputDecoration(labelText: 'TID / TRX ID درج کریں', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    if (_tidCtrl.text.trim().isEmpty) return;
                    await state.submitRiderTopup(_tidCtrl.text.trim(), 500);
                    _tidCtrl.clear();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ 500 روپے بیلنس شامل کر دیا گیا')));
                  },
                  child: const Text('جمع کریں'),
                ),
              ],
            ),
            const Divider(height: 30),
            const Text('لائیو ڈیلیوری آرڈرز:', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            StreamBuilder<FireSnap>(
              stream: FirebaseFirestore.instance.collection('orders').snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snapshot.data!.docs;
                if (docs.isEmpty) return const Text('اس وقت کوئی نیا آرڈر موجود نہیں۔');
                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final doc = docs[i];
                    final o = doc.data();
                    return Card(
                      child: ListTile(
                        title: Text('${o['dealTitle']} - Rs. ${o['total']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('دکان: ${o['shopName']} → کسٹمر: ${o['customerName']} (${o['customerPhone']})'),
                        trailing: ElevatedButton(
                          onPressed: () async {
                            await doc.reference.update({'status': 'Delivered'});
                            await state.deductRiderCommission();
                          },
                          child: const Text('مکمل'),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class AppSettingsScreen extends StatelessWidget {
  const AppSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('سیٹنگز (Settings)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const Icon(Icons.person),
            title: Text(state.userName),
            subtitle: Text('${state.userPhone} • ${state.userCity}'),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('Help Desk / Guide & Admin'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UserGuideScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('لاگ آؤٹ کریں (Switch Role / Logout)', style: TextStyle(color: Colors.red)),
            onTap: () async {
              await state.logout();
              if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
            },
          ),
        ],
      ),
    );
  }
}

class UserGuideScreen extends StatelessWidget {
  const UserGuideScreen({super.key});

  void _openAdminPrompt(BuildContext context) {
    final pinCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Admin Access'),
        content: TextField(
          controller: pinCtrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Enter Admin PIN'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (pinCtrl.text.trim() == '7860') {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAutoPilotPanel()));
              }
            },
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('رہنمائی (User Guide)')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('• کسٹمرز لائیو فوڈ ڈیلز دیکھ سکتے ہیں، چیٹ کر سکتے ہیں اور آرڈر لگا سکتے ہیں۔\n• فوڈ پوائنٹس اپنی ڈیلز اور تصاویر پوسٹ کر کے پورے شہر کو دکھا سکتے ہیں۔\n• QR اسکینر سے دکان کا مینو فوری کھلتا ہے۔'),
            const Spacer(),
            GestureDetector(
              onTap: () => _openAdminPrompt(context),
              child: Container(
                padding: const EdgeInsets.all(14),
                color: Colors.grey[200],
                child: const Text('Apna Food Express v1.0 • Powered by Irshad Editor', textAlign: TextAlign.center),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AdminAutoPilotPanel extends StatefulWidget {
  const AdminAutoPilotPanel({super.key});

  @override
  State<AdminAutoPilotPanel> createState() => _AdminAutoPilotPanelState();
}

class _AdminAutoPilotPanelState extends State<AdminAutoPilotPanel> {
  late TextEditingController _bannerCtrl;
  late TextEditingController _jcCtrl;
  late TextEditingController _epCtrl;
  late TextEditingController _bankCtrl;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    _bannerCtrl = TextEditingController(text: s.bannerText);
    _jcCtrl = TextEditingController(text: s.jazzCashNo);
    _epCtrl = TextEditingController(text: s.easyPaisaNo);
    _bankCtrl = TextEditingController(text: s.bankDetails);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Auto-Pilot (Live Sync)')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: _bannerCtrl, decoration: const InputDecoration(labelText: 'Live Home Banner', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: _jcCtrl, decoration: const InputDecoration(labelText: 'JazzCash Number', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: _epCtrl, decoration: const InputDecoration(labelText: 'EasyPaisa Number', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: _bankCtrl, decoration: const InputDecoration(labelText: 'Bank Details', border: OutlineInputBorder())),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.deepOrange, foregroundColor: Colors.white, padding: const EdgeInsets.all(16)),
              onPressed: () async {
                await state.updateAdminConfig(_bannerCtrl.text, _jcCtrl.text, _epCtrl.text, _bankCtrl.text);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ تمام تبدیلیوں کو لائیو اپ ڈیٹ کر دیا گیا!')));
              },
              child: const Text('Save & Push Live to All Users'),
            ),
          ],
        ),
      ),
    );
  }
}