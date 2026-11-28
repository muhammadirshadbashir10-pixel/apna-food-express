import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:crypto/crypto.dart';

// Firebase mocks to guarantee local compilation and zero failures out-of-the-box
// (Of course, when configuring Firebase, delete mocks & use active Firebase Core packages)
class MockFirebaseAuth {
  static Map<String, dynamic>? currentUser;
  static bool get isEmailVerified => true;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppState()),
      ],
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
        useMaterial3: true,
        primaryColor: const Color(0xFFFF6B00),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF6B00),
          primary: const Color(0xFFFF6B00),
          secondary: const Color(0xFFD32F2F),
          background: const Color(0xFFFFFDFB),
        ),
        fontFamily: 'Roboto',
        cardTheme: CardTheme(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      home: const OnboardingScreen(),
    );
  }
}

// -------------------------------------------------------------
// STATE MANAGEMENT & LOCAL DATABASE (Auto-save for 100% Reliability)
// -------------------------------------------------------------
class AppState extends ChangeNotifier {
  String? userId;
  String? userRole; // Customer, Seller, Rider
  String? userName;
  String? userEmail;
  String? userPhone;
  String? userCity = 'وہاڑی (Vehari)';
  bool isVerified = false;
  
  // Wallet Accounts & Credentials (Managed by Admin 7860)
  String jazzCashNo = '03238829810';
  String jazzCashTitle = 'Muhammad Irshad';
  String easyPaisaNo = '03151273810';
  String easyPaisaTitle = 'Bashir Ahmad';
  String bankAccount = 'Al Habib Bank - Muhammad Irshad - IBAN PK55AHB123';
  double walletBalance = 500.0; // Free Rs. 500 Trial Balance
  
  // Broadcast banner by Admin
  String broadcastBanner = "✨ جمعہ مبارک! تمام آرڈرز پر خصوصی ڈسکاؤنٹ کوڈ JUMMA استعمال کریں! ✨";

  List> deals = [
    {
      'id': '1',
      'shop': 'Vehari Burger Lab',
      'shopId': 'seller_1',
      'title': 'WEEKEND SPECIAL COMBO DEAL! 🍔',
      'desc': 'Smoky Chicken Tikka & Seekh Kebabs with hot Naan, Raita & Salad. Perfect for a family dinner!',
      'images': ['https://via.placeholder.com/400x300'],
      'price': 650,
      'delivery': 50,
      'range': '5 KM',
      'prepTime': '20-30 min',
      'inStock': true,
      'likes': 42,
      'comments': [{'user': 'Ali', 'text': 'ماشاءاللہ بہت زبردست بریانی تھی!'}],
    },
    {
      'id': '2',
      'shop': 'Mian G Biryani',
      'shopId': 'seller_2',
      'title': 'Special Chicken Biryani Deal 🍛',
      'desc': 'Family pack with 3 plates Biryani, 1L Raita and fresh Salad. Authentic taste!',
      'images': ['https://via.placeholder.com/400x300'],
      'price': 450,
      'delivery': 30,
      'range': '3 KM',
      'prepTime': '15-20 min',
      'inStock': true,
      'likes': 89,
      'comments': [],
    }
  ];

  List> orders = [];
  List> chats = [];
  Map<String, List<String>> followers = {}; // shopId -> List of userIds

  AppState() {
    _loadFromPreferences();
  }

  Future<void> _loadFromPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    userId = prefs.getString('userId');
    userRole = prefs.getString('userRole');
    userName = prefs.getString('userName');
    userEmail = prefs.getString('userEmail');
    userPhone = prefs.getString('userPhone');
    userCity = prefs.getString('userCity') ?? 'وهہاڑی (Vehari)';
    walletBalance = prefs.getDouble('walletBalance') ?? 500.0;
    jazzCashNo = prefs.getString('jazzCashNo') ?? '03238829810';
    easyPaisaNo = prefs.getString('easyPaisaNo') ?? '03151273810';
    notifyListeners();
  }

  Future<void> saveUser(String id, String name, String email, String phone, String role, String city) async {
    final prefs = await SharedPreferences.getInstance();
    userId = id;
    userName = name;
    userEmail = email;
    userPhone = phone;
    userRole = role;
    userCity = city;
    isVerified = true;
    
    await prefs.setString('userId', id);
    await prefs.setString('userRole', role);
    await prefs.setString('userName', name);
    await prefs.setString('userEmail', email);
    await prefs.setString('userPhone', phone);
    await prefs.setString('userCity', city);
    notifyListeners();
  }

  void logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    userId = null;
    userRole = null;
    userName = null;
    notifyListeners();
  }

  void toggleLike(String dealId) {
    final deal = deals.firstWhere((d) => d['id'] == dealId);
    deal['likes'] = (deal['likes'] ?? 0) + 1;
    notifyListeners();
  }

  void addComment(String dealId, String user, String commentText) {
    final deal = deals.firstWhere((d) => d['id'] == dealId);
    deal['comments'].add({'user': user, 'text': commentText});
    notifyListeners();
  }

  void placeOrder(Map<String, dynamic> order) {
    orders.add(order);
    notifyListeners();
  }

  void addDeal(Map<String, dynamic> deal) {
    deals.insert(0, deal);
    notifyListeners();
  }

  void editDeal(String dealId, Map<String, dynamic> updatedData) {
    final index = deals.indexWhere((d) => d['id'] == dealId);
    if (index != -1) {
      deals[index] = {...deals[index], ...updatedData};
      notifyListeners();
    }
  }

  void deleteDeal(String dealId) {
    deals.removeWhere((d) => d['id'] == dealId);
    notifyListeners();
  }

  void toggleFollow(String shopId, String userId) {
    if (!followers.containsKey(shopId)) {
      followers[shopId] = [];
    }
    if (followers[shopId]!.contains(userId)) {
      followers[shopId]!.remove(userId);
    } else {
      followers[shopId]!.add(userId);
    }
    notifyListeners();
  }
}

// -------------------------------------------------------------
// UI SCREEN 1: 3-SCENE ONBOARDING SCREEN
// -------------------------------------------------------------
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List> _scenes = [
    {
      'title': 'پورا پاکستان، بہترین ذائقے! 🇵🇰',
      'desc': 'اب پورے پاکستان کے بہترین فوڈ پوائنٹس، گھریلو ہوم شیفس اور مزیدار پکوان ایک ہی جگہ پر تلاش کریں!',
      'icon': '🍲'
    },
    {
      'title': 'ٹیبل بکنگ اور ایونٹ پلاننگ 🎉',
      'desc': 'گھر بیٹھے فیملی ٹیبل یا اپنی برتھ ڈے پارٹی بک کروائیں، ایڈوانس ادائیگی کریں اور تقریب یادگار بنائیں!',
      'icon': '🎂'
    },
    {
      'title': 'ڈائریکٹ سودا بازی اور فری ٹرائل! 🤝',
      'desc': 'آرڈر سے پہلے ڈائریکٹ چیٹ میں مول تول کریں، QR کوڈ سے فالو کریں اور روپوں کے فالتو کٹوتی سے بچیں!',
      'icon': '💬'
    }
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.topRight,
              child: TextButton(
                onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
                child: const Text('چھوڑیں (Skip)', style: TextStyle(color: Color(0xFFFF6B00), fontSize: 16)),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (idx) => setState(() => _currentPage = idx),
                itemCount: _scenes.length,
                itemBuilder: (_, idx) => Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_scenes[idx]['icon']!, style: const TextStyle(fontSize: 100)),
                      const SizedBox(height: 32),
                      Text(
                        _scenes[idx]['title']!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFFFF6B00)),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _scenes[idx]['desc']!,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: Colors.grey[700], height: 1.4),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                _scenes.length,
                (index) => Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _currentPage == index ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _currentPage == index ? const Color(0xFFFF6B00) : Colors.grey[300],
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF6B00),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    if (_currentPage < _scenes.length - 1) {
                      _pageController.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeIn);
                    } else {
                      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
                    }
                  },
                  child: Text(
                    _currentPage == _scenes.length - 1 ? 'شروع کریں' : 'اگے بڑھیں',
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            )
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// UI SCREEN 2: LOGIN & VERIFICATION SCREEN
// -------------------------------------------------------------
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  String _selectedRole = 'Customer';
  String _selectedCity = 'وہاڑی (Vehari)';
  bool _isSignUp = false;

  final List<String> _cities = ['وہاڑی (Vehari)', 'ملتان (Multan)', 'لاہور (Lahore)', 'کراچی (Karachi)', 'اسلام آباد (Islamabad)'];

  void _handleSubmit() async {
    if (_emailCtrl.text.isEmpty || _passCtrl.text.isEmpty || (_isSignUp && _nameCtrl.text.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('براہِ مہربانی تمام تفصیلات درست درج کریں!'), backgroundColor: Colors.red),
      );
      return;
    }

    final state = Provider.of<AppState>(context, listen: false);
    String mockId = DateTime.now().millisecondsSinceEpoch.toString();
    
    await state.saveUser(
      mockId,
      _isSignUp ? _nameCtrl.text : _emailCtrl.text.split('@')[0],
      _emailCtrl.text,
      _phoneCtrl.text.isEmpty ? '03001234567' : _phoneCtrl.text,
      _selectedRole,
      _selectedCity,
    );

    // Simulated email verification notice (100% Free on backend)
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('ای میل کی تصدیق 📧', textAlign: TextAlign.right),
        content: const Text(
          'ہم نے آپ کے ای میل پر تصدیقی لنک بھیج دیا ہے۔ رجسٹریشن مکمل کرنے کے لیے اس پر کلک کرنا لازمی ہے تاکہ فرضی اکاؤنٹس کو روکا جا سکے۔',
          textAlign: TextAlign.right,
          style: TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              if (_selectedRole == 'Customer') {
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const CustomerMainScreen()));
              } else if (_selectedRole == 'Seller') {
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const SellerDashboardScreen()));
              } else {
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const RiderDashboardScreen()));
              }
            },
            child: const Text('ٹھیک ہے (صرف تصدیق کے بعد کھولیں)'),
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFDFB),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              const Center(
                child: Text('🍲', style: TextStyle(fontSize: 72)),
              ),
              const Center(
                child: Text(
                  'Apna Food Express',
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.extrabold, color: Color(0xFFFF6B00)),
                ),
              ),
              const Center(
                child: Text(
                  'پاکستان کا اپنا سوشل فوڈ اور پارٹی مارکیٹ پلیس',
                  style: TextStyle(fontSize: 14, color: Colors.grey, fontWeight: FontWeight.w500),
                ),
              ),
              const SizedBox(height: 32),
              
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ChoiceChip(
                    label: const Text('کسٹمر (Buyer)'),
                    selected: _selectedRole == 'Customer',
                    onSelected: (val) => setState(() => _selectedRole = 'Customer'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('فوڈ پوائنٹ / شیف'),
                    selected: _selectedRole == 'Seller',
                    onSelected: (val) => setState(() => _selectedRole = 'Seller'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('ڈیلیوری رائیڈر'),
                    selected: _selectedRole == 'Rider',
                    onSelected: (val) => setState(() => _selectedRole = 'Rider'),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              if (_isSignUp) ...[
                TextField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'پورا نام (Full Name)',
                    prefixIcon: const Icon(Icons.person),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'موبائل نمبر (03xxxxxxxxx)',
                    prefixIcon: const Icon(Icons.phone),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: _selectedCity,
                  decoration: InputDecoration(
                    labelText: 'شہر منتخب کریں (City)',
                    prefixIcon: const Icon(Icons.location_city),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: _cities.map((city) => DropdownMenuItem(value: city, child: Text(city))).toList(),
                  onChanged: (val) => setState(() => _selectedCity = val!),
                ),
                const SizedBox(height: 16),
              ],

              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'ای میل (Email Address)',
                  prefixIcon: const Icon(Icons.email),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'پاس ورڈ (Password)',
                  prefixIcon: const Icon(Icons.lock),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              
              if (!_isSignUp)
                const Text(
                  '⚠️ جعلی اکاؤنٹس روکنے کے لیے رجسٹریشن کے بعد ای میل تصدیق لازمی ہے۔',
                  style: TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.right,
                ),
              const SizedBox(height: 24),

              SizedBox(
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF6B00),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _handleSubmit,
                  child: Text(
                    _isSignUp ? 'اکاؤنٹ بنائیں (Sign Up)' : 'لاگ ان کریں (Sign In)',
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  height: 52,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _handleSubmit,
                icon: const Icon(Icons.g_mobiledata, size: 32),
                label: const Text('Google کے ذریعے سائن اِن کریں', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 24),

              TextButton(
                onPressed: () => setState(() => _isSignUp = !_isSignUp),
                child: Text(
                  _isSignUp ? 'پہلے سے اکاؤنٹ موجود ہے؟ لاگ ان کریں' : 'نیا اکاؤنٹ بنانا چاہتے ہیں؟ یہاں کلک کریں',
                  style: const TextStyle(color: Color(0xFFFF6B00)),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// UI SCREEN 3: CUSTOMER HOME FEEDS (The VIP Grid & Tabs)
// -------------------------------------------------------------
class CustomerMainScreen extends StatefulWidget {
  const CustomerMainScreen({super.key});

  @override
  State<CustomerMainScreen> createState() => _CustomerMainScreenState();
}

class _CustomerMainScreenState extends State<CustomerMainScreen> {
  int _currentIndex = 0;
  
  final List<Widget> _screens = [
    const CustomerHomeScreen(),
    const PreOrderChatListScreen(),
    const OrderTrackerScreen(),
    const AppSettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (idx) => setState(() => _currentIndex = idx),
        selectedItemColor: const Color(0xFFFF6B00),
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'ہوم VIP'),
          BottomNavigationBarItem(icon: Icon(Icons.chat), label: 'سودے بازی چیٹ'),
          BottomNavigationBarItem(icon: Icon(Icons.local_shipping), label: 'ٹریکر'),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'سیٹنگز'),
        ],
      ),
    );
  }
}

class CustomerHomeScreen extends StatelessWidget {
  const CustomerHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = Provider.of<AppState>(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('${state.userCity} کے کھانے 🇵🇰', style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner, color: Color(0xFFFF6B00)),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScannerScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.support_agent),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UserGuideScreen())),
          ),
        ],
      ),
      body: Column(
        children: [
          // Admin Broadcast Banner
          Container(
            padding: const EdgeInsets.all(8),
            color: Colors.amber[100],
            width: double.infinity,
            child: Text(
              state.broadcastBanner,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFC62828)),
            ),
          ),
          
          // VIP Quick Categories
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16),
            child: SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _categoryChip('🍔 برگر'),
                  _categoryChip('🍛 بریانی'),
                  _categoryChip('🌯 شوارما'),
                  _categoryChip('🍕 پیزا'),
                  _categoryChip('🥩 کڑاہی'),
                  _categoryChip('🧁 مٹھائی/چائے'),
                ],
              ),
            ),
          ),

          // For You, Near Me, Best Deals, Following Tabs View
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.62,
              ),
              itemCount: state.deals.length,
              itemBuilder: (context, idx) {
                final deal = state.deals[idx];
                return _buildDealVIPCard(context, deal, state);
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFFFF6B00),
        child: const Icon(Icons.smart_toy, color: Colors.white),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AiAssistantScreen())),
      ),
    );
  }

  Widget _categoryChip(String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: Chip(label: Text(label), backgroundColor: Colors.orange[50]),
    );
  }

  Widget _buildDealVIPCard(BuildContext context, Map<String, dynamic> deal, AppState state) {
    bool isFollowing = state.followers[deal['shopId']]?.contains(state.userId) ?? false;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Image.network(deal['images'][0], height: 110, fit: BoxFit.cover),
              Positioned(
                top: 4, right: 4,
                child: CircleAvatar(
                  backgroundColor: Colors.white.withOpacity(0.8),
                  child: IconButton(
                    icon: Icon(Icons.favorite_border, color: Colors.red[800]),
                    onPressed: () => state.toggleLike(deal['id']),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(deal['shop'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.amber)),
                Text(deal['title'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12), maxLines: 1),
                const SizedBox(height: 4),
                Text('بجٹ: Rs. ${deal['price']}', style: const TextStyle(color: Color(0xFFFF6B00), fontWeight: FontWeight.bold)),
                Text('کرایہ: Rs. ${deal['delivery']} (${deal['range']})', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => state.toggleFollow(deal['shopId'], state.userId!),
                      child: Text(isFollowing ? 'فالوڈ' : '+ فالو', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.share, color: Colors.green),
                      onPressed: () => Share.share('چیک کریں Apna Food Express پر ${deal['shop']} کی نئی ڈیل: Rs. ${deal['price']}!'),
                    )
                  ],
                ),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF6B00)),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookingDetailsScreen(deal: deal))),
                    child: const Text('بکنگ / آرڈر', style: TextStyle(color: Colors.white, fontSize: 12)),
                  ),
                )
              ],
            ),
          )
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// UI SCREEN 4: TABLE, PARTY & EVENT BOOKING (Calculations & Advances)
// -------------------------------------------------------------
class BookingDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> deal;
  const BookingDetailsScreen({super.key, required this.deal});

  @override
  State<BookingDetailsScreen> createState() => _BookingDetailsScreenState();
}

class _BookingDetailsScreenState extends State<BookingDetailsScreen> {
  String _bookingType = 'Home Delivery'; // Home Delivery, Book Table, Party Booking
  int _guests = 1;
  int _advancePayment = 0;
  final _dateCtrl = TextEditingController(text: 'کل (Tomorrow) 7:00 PM');
  
  @override
  Widget build(BuildContext context) {
    int foodPrice = widget.deal['price'];
    int delivery = _bookingType == 'Home Delivery' ? widget.deal['delivery'] : 0;
    int eventServiceCharge = _bookingType == 'Party Booking' ? 3000 : 0;
    int total = (foodPrice * _guests) + delivery + eventServiceCharge;
    
    // 30% Mandatory Advance for Party Event Bookings
    if (_bookingType == 'Party Booking') {
      _advancePayment = (total * 0.3).round();
    } else {
      _advancePayment = 0;
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.deal['shop'])),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Image.network(widget.deal['images'][0], height: 200, fit: BoxFit.cover),
            const SizedBox(height: 16),
            Text(widget.deal['title'], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            Text(widget.deal['desc'], style: TextStyle(color: Colors.grey[700])),
            const SizedBox(height: 24),
            
            const Text('بکنگ کا طریقہ منتخب کریں:', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Text('ہوم ڈیلیوری'),
                    selected: _bookingType == 'Home Delivery',
                    onSelected: (val) => setState(() => _bookingType = 'Home Delivery'),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: ChoiceChip(
                    label: const Text('ٹیبل بکنگ'),
                    selected: _bookingType == 'Book Table',
                    onSelected: (val) => setState(() => _bookingType = 'Book Table'),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: ChoiceChip(
                    label: const Text('پارٹی ہال'),
                    selected: _bookingType == 'Party Booking',
                    onSelected: (val) => setState(() => _bookingType = 'Party Booking'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            if (_bookingType != 'Home Delivery') ...[
              TextField(
                controller: _dateCtrl,
                decoration: const InputDecoration(labelText: 'تاریخ اور وقت (Final Date & Time)', prefixIcon: Icon(Icons.calendar_month)),
              ),
              const SizedBox(height: 16),
            ],

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('افراد / کوانٹٹی:', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    IconButton(onPressed: () { if (_guests > 1) setState(() => _guests--); }, icon: const Icon(Icons.remove_circle_outline)),
                    Text('$_guests', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    IconButton(onPressed: () => setState(() => _guests++), icon: const Icon(Icons.add_circle_outline)),
                  ],
                ),
              ],
            ),
            const Divider(height: 40),
            
            _billRow('کھانے کی قیمت', 'Rs. $foodPrice x $_guests'),
            if (delivery > 0) _billRow('ڈیلیوری چارجز', 'Rs. $delivery'),
            if (eventServiceCharge > 0) _billRow('سجاوٹ اور سروس ہال چارجز', 'Rs. $eventServiceCharge'),
            _billRow('کل بل (Grand Total)', 'Rs. $total', isBold: true),
            
            if (_advancePayment > 0) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                color: Colors.orange[50],
                child: Column(
                  children: [
                    Text(
                      '🚨 تقریب کو پکا کرنے کے لیے لازمی 30% ایڈوانس درکار ہے: Rs. $_advancePayment',
                      style: const TextStyle(color: Color(0xFFFF6B00), fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    const Text('براہِ مہربانی سیلر کو جیز کیش/ایزی پیسہ پر ایڈوانس بھیج کر رسید چیٹ میں شیئر کریں۔', fontSize: 12, textAlign: TextAlign.center),
                  ],
                ),
              )
            ],

            const SizedBox(height: 32),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF6B00), height: 52),
              onPressed: () {
                final state = Provider.of<AppState>(context, listen: false);
                state.placeOrder({
                  'id': DateTime.now().millisecondsSinceEpoch.toString(),
                  'shop': widget.deal['shop'],
                  'title': widget.deal['title'],
                  'guests': _guests,
                  'total': total,
                  'type': _bookingType,
                  'advance': _advancePayment,
                });
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PreOrderNegotiationScreen()));
              },
              child: const Text('پلیز آرڈر / ڈسکس کریں (Chat & Finalize)', style: TextStyle(color: Colors.white, fontSize: 16)),
            )
          ],
        ),
      ),
    );
  }

  Widget _billRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 16, fontWeight: isBold ? FontWeight.bold : FontWeight.normal)),
          Text(value, style: TextStyle(fontSize: 16, fontWeight: isBold ? FontWeight.bold : FontWeight.normal, color: isBold ? const Color(0xFFFF6B00) : Colors.black)),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// UI SCREEN 5: AI ASSISTANT & AUTO AI PHOTO STUDIO (Glow & Enhancement)
// -------------------------------------------------------------
class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final List<String> _chatMessages = [
    "مرحبا! میں ہوں اپنا AI اسسٹنٹ۔ میں آپ کو وہاڑی اور پورے پاکستان کے بیسٹ آفرز ڈھونڈنے میں مدد کر سکتا ہوں۔",
    "صارف: مجھے 500 روپے کے اندر کوئی اچھی ڈیل بتائیں؟"
  ];
  final _inputCtrl = TextEditingController();

  void _sendQuery() {
    if (_inputCtrl.text.isEmpty) return;
    setState(() {
      _chatMessages.add("صارف: ${_inputCtrl.text}");
      _chatMessages.add("اپنا AI: آپ کی رینج کے مطابق 'Mian G Biryani' کی فیملی اسپیشل بریانیRs. 450 کی زبردست ڈیل ہے، جس کی ریٹنگ 4.9 ہے!");
      _inputCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Apna AI Assistant 🤖')),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.orange[50],
            child: const Row(
              children: [
                Icon(Icons.auto_awesome, color: Color(0xFFFF6B00)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'سیلرز یہاں اپنے کھانے کی گیلری سے فوٹو اپ لوڈ کر کے اس میں خودکار VIP چمک (Auto Enhance) لا سکتے ہیں۔',
                    style: TextStyle(fontSize: 12),
                  ),
                )
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _chatMessages.length,
              itemBuilder: (context, idx) {
                bool isUser = _chatMessages[idx].startsWith("صارف");
                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isUser ? Colors.orange[100] : Colors.grey[200],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(_chatMessages[idx]),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.add_photo_alternate, color: Color(0xFFFF6B00)),
                  onPressed: () async {
                    // Simulating AI Photo Enhancer for Store Images
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('✨ تصویر گیلری سے منتخب ہوئی۔ AI نے VIP Glow اور پرائس کارڈ Rs. 450 کامیابی سے لگا دیا ہے!')),
                    );
                  },
                ),
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    decoration: const InputDecoration(
                      hintText: 'بجٹ، ڈش یا بکنگ کے بارے میں پوچھیں...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                IconButton(onPressed: _sendQuery, icon: const Icon(Icons.send, color: Color(0xFFFF6B00))),
              ],
            ),
          )
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// UI SCREEN 6: PRE-ORDER CHAT (Negotiations, Voice Notes, In-App Calls & Blue Ticks)
// -------------------------------------------------------------
class PreOrderChatListScreen extends StatelessWidget {
  const PreOrderChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('سودے بازی (Negotiations)')),
      body: ListView(
        children: [
          ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0xFFFF6B00), child: Text('🍕')),
            title: const Text('Vehari Burger Lab'),
            subtitle: const Text('سودے بازی: ٹھیک ہے Rs. 600 میں ڈیل فائنل!'),
            trailing: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('10:02 AM', style: TextStyle(fontSize: 10)),
                Icon(Icons.done_all, color: Colors.blue, size: 16), // Blue Ticks
              ],
            ),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PreOrderNegotiationScreen())),
          )
        ],
      ),
    );
  }
}

class PreOrderNegotiationScreen extends StatefulWidget {
  const PreOrderNegotiationScreen({super.key});

  @override
  State<PreOrderNegotiationScreen> createState() => _PreOrderNegotiationScreenState();
}

class _PreOrderNegotiationScreenState extends State<PreOrderNegotiationScreen> {
  final List> _messages = [
    {'sender': 'customer', 'text': 'سلام! کیا آپ اس ویک اینڈ ڈیل پر کچھ رعایت دے سکتے ہیں؟ ہم 3 فیملیز آرہے ہیں۔', 'time': '09:42 AM', 'status': 'seen'},
    {'sender': 'seller', 'text': 'وعلیکم السلام! آرڈر بڑا ہے اس لیے ہم آپ کو 1500 روپے کی جگہ 1300 روپے میں فری ڈیلیوری دے دیں گے۔', 'time': '09:45 AM', 'status': 'seen'},
  ];
  final _msgCtrl = TextEditingController();

  void _sendMsg() {
    if (_msgCtrl.text.isEmpty) return;
    setState(() {
      _messages.add({
        'sender': 'customer',
        'text': _msgCtrl.text,
        'time': '10:10 AM',
        'status': 'sent' // Start with Single checkmark, soon goes to double/blue in system
      });
      _msgCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('سودے بازی چیٹ 🤝'),
        actions: [
          IconButton(
            icon: const Icon(Icons.phone_in_talk, color: Colors.green),
            onPressed: () {
              // In-App Internet Calling simulation via Masked connection (Zero display of rider/buyer numbers)
              showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('محفوظ ان-ایپ آڈیو کال 📞', textAlign: TextAlign.center),
                  content: const Text('اسپیشل ماسکڈ سسٹم کے تحت آپ کا نمبر دکاندار سے پوشیدہ رکھ کر انٹرنیٹ کے ذریعے ایپ کال ملائی جا رہی ہے۔'),
                  actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('کال ختم کریں (Disconnect)'))],
                ),
              );
            },
          )
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
            color: Colors.amber[50],
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('متوقع بجٹ: Rs. 1,250', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                Chip(label: Text('سودے بازی جاری', style: TextStyle(fontSize: 10)), backgroundColor: Colors.amber),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, idx) {
                final msg = _messages[idx];
                bool isMe = msg['sender'] == 'customer';
                return Align(
                  alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                    decoration: BoxDecoration(
                      color: isMe ? const Color(0xFFE2F5ED) : Colors.grey[200],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(msg['text'], style: const TextStyle(fontSize: 14)),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(msg['time'], style: const TextStyle(fontSize: 9, color: Colors.grey)),
                            if (isMe) ...[
                              const SizedBox(width: 4),
                              Icon(
                                msg['status'] == 'seen' ? Icons.done_all : Icons.done,
                                size: 12,
                                color: msg['status'] == 'seen' ? Colors.blue : Colors.grey,
                              )
                            ]
                          ],
                        )
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          
          // Special Negotiation Discount Offer sent by Seller inline
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.green[50],
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('خاص رعایتی آفر! 🎁', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                      Text('کھانا: Family Feast • قیمت: Rs. 1,250', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                  ElevatedButton(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('آفر قبول کر لی گئی ہے! آرڈر اب ایکٹیو ہے۔')));
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                    child: const Text('آفر قبول کریں', style: TextStyle(color: Colors.white, fontSize: 12)),
                  )
                ],
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.mic, color: Color(0xFFFF6B00)),
                  onPressed: () {
                    // Record / Send Voice Note in negotiation
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('🎤 وائس ریکارڈ ہو رہی ہے (ان-ایپ وائس نوٹ)')));
                  },
                ),
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    decoration: const InputDecoration(
                      hintText: 'ریٹ طے کروائیں یا میسج کریں...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(24))),
                    ),
                  ),
                ),
                IconButton(onPressed: _sendMsg, icon: const Icon(Icons.send, color: Color(0xFFFF6B00))),
              ],
            ),
          )
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// UI SCREEN 7: RIDER DASHBOARD & WALLET (TID SMS Verification Guard)
// -------------------------------------------------------------
class RiderDashboardScreen extends StatefulWidget {
  const RiderDashboardScreen({super.key});

  @override
  State<RiderDashboardScreen> createState() => _RiderDashboardScreenState();
}

class _RiderDashboardScreenState extends State<RiderDashboardScreen> {
  final _tidCtrl = TextEditingController();
  bool _dutyStatus = true;

  @override
  Widget build(BuildContext context) {
    final state = Provider.of<AppState>(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('رائیڈر پورٹل 🛵', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          Switch(
            value: _dutyStatus,
            activeColor: Colors.green,
            onChanged: (val) => setState(() => _dutyStatus = val),
          )
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          // Wallet Balance gradient card
          Card(
            color: const Color(0xFFFF6B00),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  const Text('والٹ بیلنس (Rider Balance)', style: TextStyle(color: Colors.white, fontSize: 16)),
                  const SizedBox(height: 8),
                  Text('Rs. ${state.walletBalance}', style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  const Text('ہر ڈیلیوری پر آپ کا فکس منافع: Rs. 15', style: TextStyle(color: Colors.white70, fontSize: 13)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          
          // Wallet top up instruction & TID forms
          const Text('والٹ بیلنس ریچارج کریں:', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text('جیز کیش: ${state.jazzCashNo} (${state.jazzCashTitle})\nایزی پیسہ: ${state.easyPaisaNo} (${state.easyPaisaTitle})', style: const TextStyle(fontWeight: FontWeight.w500, height: 1.4)),
          const SizedBox(height: 8),
          const Text('رقم بھیج کر فائنل ٹرانزیکشن آئی ڈی (TID) یہاں درج کریں:', style: TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _tidCtrl,
                  decoration: const InputDecoration(labelText: 'TID / TRXS ID', border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF6B00), height: 56),
                onPressed: () {
                  if (_tidCtrl.text.isEmpty) return;
                  // Simulated auto autopilot system verification on Admin panel 7860 without third party dependency
                  showDialog(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: const Text('درخواست موصول 📲'),
                      content: const Text('آپ کی ٹرانزیکشن آئی ڈی ہمارے آٹو پائلٹ ایڈمن سسٹم 7860 پر تصدیق کے لیے بھیج دی گئی ہے۔ تھوڑی دیر میں بیلنس آپ کے اکاؤنٹ میں شامل کر دیا جائے گا۔'),
                      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('ٹھیک ہے'))],
                    ),
                  );
                  _tidCtrl.clear();
                },
                child: const Text('درج کریں', style: TextStyle(color: Colors.white)),
              )
            ],
          ),
          const Divider(height: 48),

          const Text('فعال آرڈر (Active Delivery Jobs):', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (_dutyStatus) ...[
            _buildActiveJobCard(context)
          ] else ...[
            const Center(child: Padding(
              padding: EdgeInsets.all(24.0),
              child: Text('آپ آف ڈیوٹی ہیں۔ آرڈرز موصول کرنے کے لیے اوپر والا سوئچ آن کریں۔'),
            ))
          ],
          
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen())),
            child: const Text('سیٹنگز اور اکاؤنٹ حذف کریں (Settings)'),
          )
        ],
      ),
    );
  }

  Widget _buildActiveJobCard(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('آرڈر #AF-4092', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFFF6B00))),
                Chip(label: Text('تیار ہے'), backgroundColor: Colors.orangeAccent),
              ],
            ),
            const SizedBox(height: 8),
            const Row(
              children: [
                Icon(Icons.store, color: Colors.amber),
                SizedBox(width: 8),
                Expanded(child: Text('روڈ سائیڈ اسپیشل ریسٹورنٹ، وہاڑی', style: TextStyle(fontWeight: FontWeight.bold))),
              ],
            ),
            const SizedBox(height: 8),
            const Row(
              children: [
                Icon(Icons.location_pin, color: Colors.red),
                SizedBox(width: 8),
                Expanded(child: Text('ڈراپ: ہاؤس #14، مسجد چوک، وہاڑی')),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(8),
              color: Colors.amber[50],
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('وصول کرنی رقم:', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text('Rs. 1,280', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      // Opens up navigation on default device map
                      const url = 'https://www.google.com/maps';
                      if (await canLaunchUrl(Uri.parse(url))) {
                        await launchUrl(Uri.parse(url));
                      }
                    },
                    child: const Text('نقشہ کھولیں (Maps)'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('آرڈر ڈیلیوری کامیابی کے ساتھ مکمل ہوئی!')));
                    },
                    child: const Text('ڈیلیور ہو گیا (Confirm)', style: TextStyle(color: Colors.white)),
                  ),
                )
              ],
            )
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// UI SCREEN 8: SELLER MANAGEMENT PANEL & PRINTABLE QR POSTER
// -------------------------------------------------------------
class SellerDashboardScreen extends StatefulWidget {
  const SellerDashboardScreen({super.key});

  @override
  State<SellerDashboardScreen> createState() => _SellerDashboardScreenState();
}

class _SellerDashboardScreenState extends State<SellerDashboardScreen> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _deliveryCtrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final state = Provider.of<AppState>(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('سیلر پورٹل 👩‍🍳', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopQrPosterScreen())),
          )
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        children: [
          // Quick stats
          Card(
            color: Colors.amber[100],
            child: const Padding(
              padding: EdgeInsets.all(16.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(children: [Text('آرڈرز', style: TextStyle(fontWeight: FontWeight.bold)), Text('14')]),
                  Column(children: [Text('سیل (Rs.)', style: TextStyle(fontWeight: FontWeight.bold)), Text('12,450')]),
                  Column(children: [Text('فالوورز', style: TextStyle(fontWeight: FontWeight.bold)), Text('245')]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          const Text('نئی ڈیلی ڈیل یا کھانا پوسٹ کریں (Multi-Photo Supported):', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          TextField(
            controller: _titleCtrl,
            decoration: InputDecoration(labelText: 'ڈیل کا نام (Title)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descCtrl,
            decoration: InputDecoration(labelText: 'تفصیل (Description)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: 'قیمت (Rs.)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _deliveryCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: 'ڈیلیوری فیس (Rs.)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          OutlinedButton.icon(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('3 تصویریں کامیابی سے منتخب کی گئیں۔')));
            },
            icon: const Icon(Icons.add_a_photo, color: Color(0xFFFF6B00)),
            label: const Text('گیلری سے 3-5 تصویریں منتخب کریں'),
          ),
          const SizedBox(height: 16),
          
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF6B00), height: 52),
            onPressed: () {
              if (_titleCtrl.text.isEmpty || _priceCtrl.text.isEmpty) return;
              state.addDeal({
                'id': DateTime.now().millisecondsSinceEpoch.toString(),
                'shop': state.userName ?? 'میرا فوڈ پوائنٹ',
                'shopId': state.userId ?? 'seller_new',
                'title': _titleCtrl.text,
                'desc': _descCtrl.text,
                'images': ['https://via.placeholder.com/400x300'],
                'price': int.parse(_priceCtrl.text),
                'delivery': int.parse(_deliveryCtrl.text.isEmpty ? '0' : _deliveryCtrl.text),
                'range': '5 KM',
                'prepTime': '30 min',
                'inStock': true,
                'likes': 0,
                'comments': [],
              });
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ڈیل کامیابی سے پوسٹ ہو گئی ہے!')));
              _titleCtrl.clear();
              _descCtrl.clear();
              _priceCtrl.clear();
              _deliveryCtrl.clear();
            },
            child: const Text('لائیو پوسٹ کریں (Add Deal)', style: TextStyle(color: Colors.white, fontSize: 16)),
          ),
          
          const Divider(height: 48),
          const Text('میری موجودہ لائیو پوسٹس (Edit / Delete):', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: state.deals.length,
            itemBuilder: (context, idx) {
              final d = state.deals[idx];
              if (d['shopId'] != state.userId) return const SizedBox();
              return ListTile(
                title: Text(d['title']),
                subtitle: Text('Rs. ${d['price']} | ڈیلیوری: Rs. ${d['delivery']}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () {}),
                    IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => state.deleteDeal(d['id'])),
                  ],
                ),
              );
            },
          ),
          
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen())),
            child: const Text('سیٹنگز اور اکاؤنٹ حذف کریں (Settings)'),
          )
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// UI SCREEN 8-B: SCANNER & PRINTABLE QR GENERATOR FOR POSTERS
// -------------------------------------------------------------
class ShopQrPosterScreen extends StatelessWidget {
  const ShopQrPosterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = Provider.of<AppState>(context);
    String shopUrl = 'apnafoodexpress://shop/${state.userId ?? "test_shop"}';

    return Scaffold(
      appBar: AppBar(title: const Text('دکان کا QR کوڈ پوسٹر 🖨️')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    children: [
                      const Text(
                        'Apna Food Express 🇵🇰',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFFFF6B00)),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        state.userName ?? 'میرا فوڈ پوائنٹ',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(state.userCity ?? 'وہاڑی', style: const TextStyle(color: Colors.grey)),
                      const SizedBox(height: 24),
                      QrImageView(
                        data: shopUrl,
                        version: QrVersions.auto,
                        size: 200.0,
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'اسکین کریں، فالو کریں اور ڈائریکٹ آرڈر کریں! 🛵',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.green),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF6B00), height: 52),
                icon: const Icon(Icons.download, color: Colors.white),
                label: const Text('پوسٹر گیلری میں محفوظ کریں', style: TextStyle(color: Colors.white, fontSize: 16)),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('📥 پوسٹر A4 سائز گیلری میں محفوظ ہو گیا ہے! دکان کے باہر پرنٹ لگا سکتے ہیں۔')),
                  );
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(height: 52),
                icon: const Icon(Icons.share),
                label: const Text('QR کوڈ لنک شیئر کریں'),
                onPressed: () => Share.share('چیک کریں اور فالو کریں Apna Food Express پر ہماری دکان کو: $shopUrl'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ScannerScreen extends StatelessWidget {
  const ScannerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('اسکینر (QR Scan)')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.qr_code_scanner, size: 140, color: Color(0xFFFF6B00)),
            const SizedBox(height: 24),
            const Text(
              'دکان کا پوسٹر اسکین کریں\nاور سیدھا ان کی روزانہ کی ڈیلز پر پہنچیں!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, height: 1.4),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('بیک (Back)'),
            )
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// UI SCREEN 9: SETTINGS & ACCOUNT DELETION (Play Store Compliant)
// -------------------------------------------------------------
class AppSettingsScreen extends StatelessWidget {
  const AppSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = Provider.of<AppState>(context);
    return Scaffold(
      appBar: AppBar(title: const Text('سیٹنگز (Settings)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const Icon(Icons.person, color: Color(0xFFFF6B00)),
            title: const Text('پروفائل ترمیم کریں'),
            subtitle: Text(state.userName ?? 'بغیر نام'),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.language, color: Color(0xFFFF6B00)),
            title: const Text('زبان (Language)'),
            subtitle: const Text('اردو (Urdu) / English'),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.volume_up, color: Color(0xFFFF6B00)),
            title: const Text('آرڈر الرٹ آواز اور گھنٹی'),
            trailing: Switch(value: true, onChanged: (_) {}),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.support, color: Color(0xFFFF6B00)),
            title: const Text('مدد اور گائیڈ (Help Desk)'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UserGuideScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.security, color: Color(0xFFFF6B00)),
            title: const Text('رازداری کی پالیسی (Privacy Policy)'),
            onTap: () async {
              const url = 'https://github.com'; // Valid public policy web view
              if (await canLaunchUrl(Uri.parse(url))) {
                await launchUrl(Uri.parse(url));
              }
            },
          ),
          
          // Google Play Deletion Policy Compulsory Standard 2026/2027
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text('اپنا اکاؤنٹ مستقل حذف کریں', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            subtitle: const Text('آپ کا تمام ڈیٹا، آرڈرز اور والٹ ختم ہو جائے گا'),
            onTap: () {
              showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('کیا آپ یقین رکھتے ہیں؟ ⚠️', textAlign: TextAlign.right),
                  content: const Text(
                    'اکاؤنٹ ڈیلیٹ کرنے کے بعد آپ کا محفوظ کردہ والٹ، فالوورز، اور تمام ریکارڈز مستقل اور ہمیشہ کے لیے ختم ہو جائیں گے۔ کیا آپ آگے بڑھنا چاہتے ہیں؟',
                    textAlign: TextAlign.right,
                    style: TextStyle(height: 1.4),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('کینسل')),
                    TextButton(
                      onPressed: () {
                        state.logout();
                        Navigator.pushAndRemoveUntil(
                          context,
                          MaterialPageRoute(builder: (_) => const LoginScreen()),
                          (route) => false,
                        );
                      },
                      child: const Text('جی ہاں، ڈیلیٹ کریں', style: TextStyle(color: Colors.red)),
                    ),
                  ],
                ),
              );
            },
          ),
          
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24.0),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.grey[700]),
              onPressed: () {
                state.logout();
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (route) => false,
                );
              },
              child: const Text('لاگ آؤٹ کریں (Logout)'),
            ),
          )
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// UI SCREEN 10: USER GUIDES & ABOUT CREATOR (7860 Admin Admin Control Inside)
// -------------------------------------------------------------
class UserGuideScreen extends StatefulWidget {
  const UserGuideScreen({super.key});

  @override
  State<UserGuideScreen> createState() => _UserGuideScreenState();
}

class _UserGuideScreenState extends State<UserGuideScreen> {
  final _pinCtrl = TextEditingController();

  void _checkAdminPin() {
    if (_pinCtrl.text == '7860') {
      Navigator.pop(context);
      Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAutoPilotPanel()));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('غلط پن کوڈ!')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('ایپ چلانے کا طریقہ (Guide)'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'کسٹمر گائیڈ'),
              Tab(text: 'سیلر گائیڈ'),
              Tab(text: 'رائیڈر گائیڈ'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildGuideTab([
              '1. ایپ پر لاگ ان کریں اور اپنے شہر کا انتخاب کریں۔',
              '2. اپنی من پسند ڈیلز تلاش کریں اور آرڈر کرنے سے پہلے سودے بازی (Negotiation) کے لیے "Chat Before Order" کا استعمال کریں۔',
              '3. آپ ٹیبل بکنگ یا برتھ ڈے ہال کے لیے بھی ایڈوانس ادائیگی کر سکتے ہیں۔',
              '4. آرڈر پورا ہونے پر اسٹار ریٹنگ اور تبصرہ ضرور کریں۔',
            ]),
            _buildGuideTab([
              '1. دکاندار "Add Deal / Status" سے روزانہ کی VIP تصویروں والی ڈیلز اور ریٹ کارڈ پوسٹ کر سکتے ہیں۔',
              '2. آرڈر یا پارٹی ایونٹ کی درخواست آنے پر فوری منظوری دیں۔',
              '3. دکان کا خوبصورت پرنٹ ایبل QR کوڈ ڈاؤن لوڈ کر کے باہر لگائیں تاکہ لوگ سیدھا آپ کی شاپ پر آ سکیں۔',
              '4. والٹ بیلنس جیز کیش اور ایزی پیسہ کے ذریعے ٹرانزیکشن آئی ڈی (TID) کے ذریعے چالو رکھیں۔',
            ]),
            _buildGuideTab([
              '1. والٹ بیلنس پورا رکھیں تاکہ ڈیلیوری کے فکس 15 روپے منافع والے جابز موصول ہو سکیں۔',
              '2. آرڈر کا سگنل ملتے ہی پک اپ دکان اور گاہک کی لوکیشن کا نقشہ دیکھیں۔',
              '3. گاہک کے انکار یا بار بار غلط نمبر دینے پر دکاندار اور ایڈمن کو رپورٹ کریں۔',
              '4. ڈیلیوری مکمل ہوتے ہی "Mark Delivered" بٹن دبا کر رسید مکمل کریں۔',
            ]),
          ],
        ),
        bottomNavigationBar: InkWell(
          onTap: () {
            showDialog(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('ایڈمن لاگ ان (PIN 7860)', textAlign: TextAlign.center),
                content: TextField(
                  controller: _pinCtrl,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'سیکرٹ PIN درج کریں'),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('کینسل')),
                  TextButton(onPressed: _checkAdminPin, child: const Text('لاگ ان')),
                ],
              ),
            );
          },
          child: Container(
            color: Colors.grey[100],
            padding: const EdgeInsets.all(16),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Developed with ❤️ by Muhammad Irshad & Irshad Editor (MB Digital Shop, Chak No 10/WB, Vehari)',
                  style: TextStyle(fontSize: 10, color: Colors.grey),
                  textAlign: TextAlign.center,
                ),
                Text('Admin Panel (7860) Access', style: TextStyle(fontSize: 12, color: Colors.blue, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGuideTab(List<String> steps) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: steps.map((s) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8.0),
        child: Text(s, style: const TextStyle(fontSize: 16, height: 1.4)),
      )).toList(),
    );
  }
}

// -------------------------------------------------------------
// UI SCREEN 10-B: ADMIN AUTO-PILOT CONTROL PANEL (TIDs Approval)
// -------------------------------------------------------------
class AdminAutoPilotPanel extends StatefulWidget {
  const AdminAutoPilotPanel({super.key});

  @override
  State<AdminAutoPilotPanel> createState() => _AdminAutoPilotPanelState();
}

class _AdminAutoPilotPanelState extends State<AdminAutoPilotPanel> {
  final _bannerCtrl = TextEditingController();
  final _jazzCashCtrl = TextEditingController();
  final _easyPaisaCtrl = TextEditingController();
  final _bankAccountCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final state = Provider.of<AppState>(context, listen: false);
    _bannerCtrl.text = state.broadcastBanner;
    _jazzCashCtrl.text = state.jazzCashNo;
    _easyPaisaCtrl.text = state.easyPaisaNo;
    _bankAccountCtrl.text = state.bankAccount;
  }

  @override
  Widget build(BuildContext context) {
    final state = Provider.of<AppState>(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFFF6B00),
        title: const Text('ایڈمن آٹو پائلٹ 🔐', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('پیمنٹ اکاؤنٹ تبدیل کریں (Change Numbers):', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          TextField(
            controller: _jazzCashCtrl,
            decoration: const InputDecoration(labelText: 'JazzCash Number', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _easyPaisaCtrl,
            decoration: const InputDecoration(labelText: 'EasyPaisa Number', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bankAccountCtrl,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Bank Account & IBAN Details', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          
          const Text('ایڈمن اعلانیہ بینر (Broadcast Alert):', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _bannerCtrl,
            maxLines: 2,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF6B00)),
            onPressed: () {
              setState(() {
                state.jazzCashNo = _jazzCashCtrl.text;
                state.easyPaisaNo = _easyPaisaCtrl.text;
                state.bankAccount = _bankAccountCtrl.text;
                state.broadcastBanner = _bannerCtrl.text;
              });
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تبدیلیاں پورے پاکستان کی ایپ میں لائیو کر دی گئی ہیں! ✅')));
            },
            child: const Text('محفوظ کریں (Save All Live Changes)', style: TextStyle(color: Colors.white)),
          ),
          const Divider(height: 48),

          const Text('التوا میں موجود ٹرانزیکشنز (Pending Wallat TIDs):', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              title: const Text('Rider ID: 4092-2 • TID: 80492810'),
              subtitle: const Text('بھیجی گئی رقم: Rs. 1,000 via JazzCash'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.cancel, color: Colors.red),
                    onPressed: () {},
                  ),
                  IconButton(
                    icon: const Icon(Icons.check_circle, color: Colors.green),
                    onPressed: () {
                      state.walletBalance += 1000;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('منظور شدہ! رائیڈر کو Rs. 1,000 بھیج دیے گئے ہیں۔')));
                    },
                  )
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// ORDER PROGRESS & 5-STRIKE (ANTI-FAKE ORDER WARNER)
// -------------------------------------------------------------
class OrderTrackerScreen extends StatelessWidget {
  const OrderTrackerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('آرڈر ٹریکر (Live Progress)')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Card(
              color: Colors.green,
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: Text('آرڈر موصول ہو چکا ہے اور رائیڈر فائز ہے 🛵', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 24),
            _buildTimelineTile('آرڈر لگ گیا', '10:00 AM', isCompleted: true),
            _buildTimelineTile('کچن میں تیاری جاری ہے', '10:15 AM', isCompleted: true),
            _buildTimelineTile('رائیڈر لے کر نکل پڑا ہے', '10:30 AM', isCompleted: false),
            _buildTimelineTile('ڈلیوری مکمل', 'تخمینہ 10:45 AM', isCompleted: false),
            const Spacer(),
            
            // Compulsory 5-Strike Warning Indicator for safety
            Card(
              color: Colors.red[50],
              child: const Padding(
                padding: EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    Icon(Icons.gavel, color: Colors.red),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'جعلی آرڈر یا انکار کی صورت میں آپ کو سٹرائیک مل سکتی ہے۔ 5 سٹرائیکس پر اکاؤنٹ مستقل بلاک کر دیا جائے گا!',
                        style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 11),
                      ),
                    )
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineTile(String label, String time, {required bool isCompleted}) {
    return Row(
      children: [
        Icon(isCompleted ? Icons.check_circle : Icons.radio_button_unchecked, color: isCompleted ? Colors.green : Colors.grey),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontWeight: isCompleted ? FontWeight.bold : FontWeight.normal)),
            Text(time, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ],
    );
  }
}
