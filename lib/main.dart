import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

const String kAppVersion = '1.0.0';
const String kAdminPin = '7860';
const String kSupportWhatsApp = '923193486810';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const ApnaFoodExpressApp());
}

class ApnaFoodExpressApp extends StatefulWidget {
  const ApnaFoodExpressApp({super.key});

  @override
  State<ApnaFoodExpressApp> createState() => _ApnaFoodExpressAppState();
}

class _ApnaFoodExpressAppState extends State<ApnaFoodExpressApp> {
  bool isUrdu = false;

  void toggleLanguage() {
    setState(() {
      isUrdu = !isUrdu;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Apna Food Express',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF5722),
          primary: const Color(0xFFFF5722),
          secondary: const Color(0xFFD32F2F),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFFF5722),
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 2,
        ),
      ),
      home: AuthGate(isUrdu: isUrdu, onToggleLang: toggleLanguage),
    );
  }
}

// ==================== TRANSLATION HELPER ====================
class Tr {
  static String t(bool ur, String en, String urduText) => ur ? urduText : en;
}

// ==================== DEVICE ID HELPER (ANTI-FRAUD) ====================
Future<String> getUniqueDeviceId() async {
  final deviceInfo = DeviceInfoPlugin();
  try {
    if (Platform.isAndroid) {
      final android = await deviceInfo.androidInfo;
      return android.id;
    }
  } catch (_) {}
  return 'unknown_device_${DateTime.now().millisecondsSinceEpoch}';
}

// ==================== AUTH GATE ====================
class AuthGate extends StatelessWidget {
  final bool isUrdu;
  final VoidCallback onToggleLang;

  const AuthGate({super.key, required this.isUrdu, required this.onToggleLang});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (!snapshot.hasData || snapshot.data == null) {
          return LoginRegisterScreen(
            isUrdu: isUrdu,
            onToggleLang: onToggleLang,
          );
        }
        return RoleRouterScreen(
          uid: snapshot.data!.uid,
          isUrdu: isUrdu,
          onToggleLang: onToggleLang,
        );
      },
    );
  }
}

// ==================== LOGIN & REGISTRATION SCREEN ====================
class LoginRegisterScreen extends StatefulWidget {
  final bool isUrdu;
  final VoidCallback onToggleLang;

  const LoginRegisterScreen({
    super.key,
    required this.isUrdu,
    required this.onToggleLang,
  });

  @override
  State<LoginRegisterScreen> createState() => _LoginRegisterScreenState();
}

class _LoginRegisterScreenState extends State<LoginRegisterScreen> {
  bool isLogin = true;
  bool isLoading = false;
  String selectedRole = 'buyer'; // buyer, seller, rider
  String sellerType = 'Food Point'; // Food Point, Home Chef

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _shopNameCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final _timingsCtrl = TextEditingController(text: '12:00 PM - 11:00 PM');

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _shopNameCtrl.dispose();
    _areaCtrl.dispose();
    _timingsCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text.trim();
    if (email.isEmpty || pass.length < 6) {
      _showMsg(Tr.t(widget.isUrdu, 'Enter valid email & 6+ char password',
          'درست ای میل اور کم از کم 6 ہندسوں کا پاس ورڈ درج کریں'));
      return;
    }

    setState(() => isLoading = true);
    try {
      if (isLogin) {
        await FirebaseAuth.instance
            .signInWithEmailAndPassword(email: email, password: pass);
      } else {
        if (_nameCtrl.text.trim().isEmpty || _phoneCtrl.text.trim().isEmpty) {
          throw Exception(Tr.t(
              widget.isUrdu,
              'Name and WhatsApp number required',
              'نام اور واٹس ایپ نمبر لکھنا ضروری ہے'));
        }

        final deviceId = await getUniqueDeviceId();
        bool trialAlreadyUsed = false;

        if (selectedRole == 'seller' || selectedRole == 'rider') {
          final existingDevice = await FirebaseFirestore.instance
              .collection('used_trials')
              .doc(deviceId)
              .get();
          trialAlreadyUsed = existingDevice.exists;
        }

        final cred = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(email: email, password: pass);
        final uid = cred.user!.uid;

        double initialWallet = 0.0;
        if ((selectedRole == 'seller' || selectedRole == 'rider') &&
            !trialAlreadyUsed) {
          initialWallet = 500.0;
          await FirebaseFirestore.instance
              .collection('used_trials')
              .doc(deviceId)
              .set({
            'uid': uid,
            'role': selectedRole,
            'grantedAt': FieldValue.serverTimestamp(),
          });
        }

        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'uid': uid,
          'name': _nameCtrl.text.trim(),
          'phone': _phoneCtrl.text.trim(),
          'email': email,
          'role': selectedRole,
          'sellerType': selectedRole == 'seller' ? sellerType : '',
          'shopName': selectedRole == 'seller'
              ? (_shopNameCtrl.text.trim().isEmpty
                  ? _nameCtrl.text.trim()
                  : _shopNameCtrl.text.trim())
              : '',
          'area': _areaCtrl.text.trim().isEmpty
              ? 'Chak No. 10/WB, Vehari'
              : _areaCtrl.text.trim(),
          'timings': _timingsCtrl.text.trim(),
          'walletBalance': initialWallet,
          'deviceId': deviceId,
          'isApproved': selectedRole == 'buyer',
          'isBlocked': false,
          'isOpen': true,
          'completedOrders': 0,
          'dpBase64': '',
          'lat': 0.0,
          'lng': 0.0,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      _showMsg(e.toString().replaceAll('Exception:', '').trim());
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void _showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final ur = widget.isUrdu;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Apna Food Express'),
        actions: [
          TextButton.icon(
            onPressed: widget.onToggleLang,
            icon: const Icon(Icons.language, color: Colors.white),
            label: Text(
              ur ? 'English' : 'اردو',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'assets/icon/app_icon.png',
                height: 90,
                width: 90,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.fastfood,
                  size: 80,
                  color: Color(0xFFFF5722),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              Tr.t(ur, 'Fast Local Food & Home Kitchens',
                  'گھر بیٹھے تازہ کھانا، ہوم شیف اور تیز رفتار ڈیلیوری'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 18),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                    value: true, label: Text(Tr.t(ur, 'Login', 'لاگ ان'))),
                ButtonSegment(
                    value: false,
                    label: Text(Tr.t(ur, 'Create Account', 'نیا اکاؤنٹ'))),
              ],
              selected: {isLogin},
              onSelectionChanged: (s) => setState(() => isLogin = s.first),
            ),
            const SizedBox(height: 16),
            if (!isLogin) ...[
              Text(
                Tr.t(ur, 'Select Your Role:', 'اپنا کردار منتخب کریں:'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(Tr.t(ur, 'Customer', 'خریدار')),
                    selected: selectedRole == 'buyer',
                    onSelected: (_) => setState(() => selectedRole = 'buyer'),
                  ),
                  ChoiceChip(
                    label: Text(Tr.t(
                        ur, 'Food Point / Home Chef', 'دکاندار / ہوم شیف')),
                    selected: selectedRole == 'seller',
                    onSelected: (_) => setState(() => selectedRole = 'seller'),
                  ),
                  ChoiceChip(
                    label: Text(Tr.t(ur, 'Delivery Rider', 'ڈیلیوری رائیڈر')),
                    selected: selectedRole == 'rider',
                    onSelected: (_) => setState(() => selectedRole = 'rider'),
                  ),
                ],
              ),
              if (selectedRole == 'seller' || selectedRole == 'rider')
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.green),
                  ),
                  child: Text(
                    Tr.t(
                      ur,
                      'Welcome Offer: Rs. 500 Free Trial Wallet Credit (1 per device)!',
                      'خوش آمدید آفر: 500 روپے فری ٹرائل بیلنس (ہر موبائل پر ایک بار)!',
                    ),
                    style: TextStyle(
                        color: Colors.green.shade900,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: Tr.t(ur, 'Full Name', 'پورا نام'),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.person),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: Tr.t(ur, 'WhatsApp Number (03xx...)',
                      'واٹس ایپ نمبر (03xx...)'),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.phone),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _areaCtrl,
                decoration: InputDecoration(
                  labelText: Tr.t(ur, 'Village / Town / Area',
                      'گاؤں / اڈا / علاقہ (مثلاً چک 10/WB)'),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.location_city),
                ),
              ),
              if (selectedRole == 'seller') ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: sellerType,
                  decoration: InputDecoration(
                    labelText: Tr.t(ur, 'Kitchen Category', 'کچن کی قسم'),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(
                        value: 'Food Point',
                        child: Text(Tr.t(ur, 'Restaurant / Food Point',
                            'فوڈ پوائنٹ / ہوٹل'))),
                    DropdownMenuItem(
                        value: 'Home Chef',
                        child: Text(Tr.t(ur, 'Home Chef (Ghar ka Khana)',
                            'ہوم شیف (گھر کا کھانا)'))),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => sellerType = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _shopNameCtrl,
                  decoration: InputDecoration(
                    labelText: Tr.t(ur, 'Food Point / Kitchen Name',
                        'فوڈ پوائنٹ یا کچن کا نام'),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.storefront),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _timingsCtrl,
                  decoration: InputDecoration(
                    labelText: Tr.t(ur, 'Kitchen Timings',
                        'کچن کھلنے اور بند ہونے کا وقت'),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.access_time),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: Tr.t(ur, 'Email Address', 'ای میل ایڈریس'),
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.email),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passCtrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: Tr.t(
                    ur, 'Password (6+ chars)', 'پاس ورڈ (کم از کم 6 ہندسے)'),
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.lock),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF5722),
                  foregroundColor: Colors.white,
                ),
                onPressed: isLoading ? null : _submit,
                child: isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(
                        isLogin
                            ? Tr.t(ur, 'Login Now', 'لاگ ان کریں')
                            : Tr.t(ur, 'Register Now', 'اکاؤنٹ بنائیں'),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => AboutCreatorScreen(isUrdu: ur)),
              ),
              icon: const Icon(Icons.info_outline),
              label: Text(Tr.t(ur, 'About Creator & App Policy',
                  'بانی کا تعارف اور ایپ پالیسی')),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== ROLE ROUTER & VERSION CHECK ====================
class RoleRouterScreen extends StatelessWidget {
  final String uid;
  final bool isUrdu;
  final VoidCallback onToggleLang;

  const RoleRouterScreen({
    super.key,
    required this.uid,
    required this.isUrdu,
    required this.onToggleLang,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('settings')
          .doc('app_config')
          .snapshots(),
      builder: (context, configSnap) {
        String latestVersion = kAppVersion;
        if (configSnap.hasData && configSnap.data!.exists) {
          final data = configSnap.data!.data() as Map<String, dynamic>;
          latestVersion = data['latestVersion'] ?? kAppVersion;
        }

        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(uid)
              .snapshots(),
          builder: (context, userSnap) {
            if (!userSnap.hasData) {
              return const Scaffold(
                  body: Center(child: CircularProgressIndicator()));
            }
            if (!userSnap.data!.exists) {
              FirebaseAuth.instance.signOut();
              return const SizedBox.shrink();
            }

            final userData = userSnap.data!.data() as Map<String, dynamic>;
            if (userData['isBlocked'] == true) {
              return BlockedAccountScreen(isUrdu: isUrdu);
            }

            final role = userData['role'] ?? 'buyer';
            Widget homeScreen;
            if (role == 'seller') {
              homeScreen = SellerDashboardScreen(
                userData: userData,
                isUrdu: isUrdu,
                onToggleLang: onToggleLang,
              );
            } else if (role == 'rider') {
              homeScreen = RiderDashboardScreen(
                userData: userData,
                isUrdu: isUrdu,
                onToggleLang: onToggleLang,
              );
            } else {
              homeScreen = BuyerHomeScreen(
                userData: userData,
                isUrdu: isUrdu,
                onToggleLang: onToggleLang,
              );
            }

            if (latestVersion != kAppVersion) {
              return Column(
                children: [
                  MaterialBanner(
                    backgroundColor: Colors.amber.shade100,
                    content: Text(
                      Tr.t(
                        isUrdu,
                        'New Update ($latestVersion) is available for Apna Food Express!',
                        'Apna Food Express کا نیا ورژن ($latestVersion) آ گیا ہے، ابھی اپ ڈیٹ کریں!',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () async {
                          final uri = Uri.parse(
                              'https://wa.me/$kSupportWhatsApp?text=Send%20Latest%20Apna%20Food%20Express%20Update');
                          await launchUrl(uri,
                              mode: LaunchMode.externalApplication);
                        },
                        child: Text(Tr.t(isUrdu, 'Update', 'اپ ڈیٹ')),
                      ),
                    ],
                  ),
                  Expanded(child: homeScreen),
                ],
              );
            }
            return homeScreen;
          },
        );
      },
    );
  }
}

// ==================== BLOCKED ACCOUNT SCREEN ====================
class BlockedAccountScreen extends StatelessWidget {
  final bool isUrdu;
  const BlockedAccountScreen({super.key, required this.isUrdu});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Apna Food Express')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.block, size: 80, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                Tr.t(
                  isUrdu,
                  'Your account has been suspended due to policy violation or refused order.',
                  'پالیسی کی خلاف ورزی یا تیار آرڈر لینے سے انکار کی وجہ سے آپ کا اکاؤنٹ عارضی طور پر بند کر دیا گیا ہے۔',
                ),
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () async {
                  final uri = Uri.parse(
                      'https://wa.me/$kSupportWhatsApp?text=Help%20Unblock%20My%20Apna%20Food%20Express%20Account');
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
                icon: const Icon(Icons.support_agent),
                label: Text(Tr.t(isUrdu, 'Contact Admin on WhatsApp',
                    'ایڈمن سے واٹس ایپ پر رابطہ کریں')),
              ),
              TextButton(
                onPressed: () => FirebaseAuth.instance.signOut(),
                child: Text(Tr.t(isUrdu, 'Logout', 'لاگ آؤٹ')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== COMMON DRAWER WITH ADMIN & CREATOR ====================
Drawer buildAppDrawer(BuildContext context, Map<String, dynamic> userData,
    bool isUrdu, VoidCallback onToggleLang) {
  return Drawer(
    child: ListView(
      padding: EdgeInsets.zero,
      children: [
        UserAccountsDrawerHeader(
          decoration: const BoxDecoration(color: Color(0xFFFF5722)),
          accountName: Text(
            userData['shopName']?.toString().isNotEmpty == true
                ? userData['shopName']
                : (userData['name'] ?? 'User'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          accountEmail: Text(
              '${userData['role'].toString().toUpperCase()} • ${userData['area'] ?? ''}'),
          currentAccountPicture: CircleAvatar(
            backgroundColor: Colors.white,
            child: ClipOval(
              child: Image.asset(
                'assets/icon/app_icon.png',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.person, color: Color(0xFFFF5722)),
              ),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.language),
          title: Text(
              Tr.t(isUrdu, 'Switch to Urdu (اردو)', 'انگریزی زبان (English)')),
          onTap: () {
            Navigator.pop(context);
            onToggleLang();
          },
        ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(Tr.t(isUrdu, 'About Creator & Policy',
              'بانی کا تعارف اور ایپ پالیسی')),
          onTap: () {
            Navigator.pop(context);
            Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => AboutCreatorScreen(isUrdu: isUrdu)),
            );
          },
        ),
        ListTile(
          leading:
              const Icon(Icons.admin_panel_settings, color: Colors.deepPurple),
          title:
              Text(Tr.t(isUrdu, 'Admin Auto-Pilot Panel', 'ایڈمن کنٹرول پینل')),
          onTap: () {
            Navigator.pop(context);
            _promptAdminPin(context, isUrdu);
          },
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout, color: Colors.red),
          title: Text(Tr.t(isUrdu, 'Logout', 'لاگ آؤٹ')),
          onTap: () => FirebaseAuth.instance.signOut(),
        ),
      ],
    ),
  );
}

void _promptAdminPin(BuildContext context, bool isUrdu) {
  final pinCtrl = TextEditingController();
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(Tr.t(isUrdu, 'Enter Admin PIN', 'ایڈمن خفیہ کوڈ درج کریں')),
      content: TextField(
        controller: pinCtrl,
        obscureText: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          hintText: '****',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(Tr.t(isUrdu, 'Cancel', 'منسوخ')),
        ),
        ElevatedButton(
          onPressed: () {
            if (pinCtrl.text.trim() == kAdminPin) {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => AdminAutoPilotScreen(isUrdu: isUrdu)),
              );
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(Tr.t(isUrdu, 'Wrong PIN', 'غلط کوڈ'))),
              );
            }
          },
          child: Text(Tr.t(isUrdu, 'Open', 'کھولیں')),
        ),
      ],
    ),
  );
}

// ==================== 1. BUYER HOME SCREEN ====================
class BuyerHomeScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  final bool isUrdu;
  final VoidCallback onToggleLang;

  const BuyerHomeScreen({
    super.key,
    required this.userData,
    required this.isUrdu,
    required this.onToggleLang,
  });

  @override
  State<BuyerHomeScreen> createState() => _BuyerHomeScreenState();
}

class _BuyerHomeScreenState extends State<BuyerHomeScreen> {
  String filterCategory = 'All';

  @override
  Widget build(BuildContext context) {
    final ur = widget.isUrdu;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Apna Food Express'),
          actions: [
            IconButton(
              icon: const Icon(Icons.language),
              onPressed: widget.onToggleLang,
              tooltip: 'Language',
            ),
          ],
          bottom: TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(
                  icon: const Icon(Icons.restaurant_menu),
                  text: Tr.t(
                      ur, 'Kitchens & Deals', 'فوڈ پوائنٹس اور ہوم شیف')),
              Tab(
                  icon: const Icon(Icons.receipt_long),
                  text: Tr.t(ur, 'My Orders', 'میرے آرڈرز')),
            ],
          ),
        ),
        drawer:
            buildAppDrawer(context, widget.userData, ur, widget.onToggleLang),
        body: TabBarView(
          children: [
            _buildKitchensTab(ur),
            _buildMyOrdersTab(ur),
          ],
        ),
      ),
    );
  }

  Widget _buildKitchensTab(bool ur) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              ChoiceChip(
                label: Text(Tr.t(ur, 'All', 'تمام')),
                selected: filterCategory == 'All',
                onSelected: (_) => setState(() => filterCategory = 'All'),
              ),
              ChoiceChip(
                label: Text(Tr.t(ur, 'Food Points', 'فوڈ پوائنٹس')),
                selected: filterCategory == 'Food Point',
                onSelected: (_) =>
                    setState(() => filterCategory = 'Food Point'),
              ),
              ChoiceChip(
                label: Text(Tr.t(ur, 'Home Chefs', 'ہوم شیف')),
                selected: filterCategory == 'Home Chef',
                onSelected: (_) =>
                    setState(() => filterCategory = 'Home Chef'),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .where('role', isEqualTo: 'seller')
                .where('isApproved', isEqualTo: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final sellers = snapshot.data!.docs.where((doc) {
                final d = doc.data() as Map<String, dynamic>;
                if (d['isBlocked'] == true) return false;
                if ((d['walletBalance'] ?? 0) < 20) return false;
                if (filterCategory != 'All' &&
                    d['sellerType'] != filterCategory) {
                  return false;
                }
                return true;
              }).toList();

              if (sellers.isEmpty) {
                return Center(
                  child: Text(
                    Tr.t(
                      ur,
                      'No active food points yet. Check back soon!',
                      'ابھی کوئی فعال فوڈ پوائنٹ دستیاب نہیں ہے۔',
                    ),
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: sellers.length,
                itemBuilder: (context, i) {
                  final seller = sellers[i].data() as Map<String, dynamic>;
                  final bool isOpen = seller['isOpen'] ?? true;
                  return Card(
                    elevation: 3,
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(12),
                      leading: CircleAvatar(
                        radius: 28,
                        backgroundColor: const Color(0xFFFF5722),
                        child: Icon(
                          seller['sellerType'] == 'Home Chef'
                              ? Icons.home_work
                              : Icons.storefront,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                      title: Text(
                        seller['shopName'] ?? 'Food Point',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${seller['sellerType']} • ${seller['area']}'),
                          Text(
                            'Time: ${seller['timings'] ?? 'Open'}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: isOpen
                                  ? Colors.green.shade100
                                  : Colors.red.shade100,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isOpen
                                  ? Tr.t(ur, 'OPEN NOW', 'ابھی کھلا ہے')
                                  : Tr.t(ur, 'CLOSED', 'بند ہے'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isOpen
                                    ? Colors.green.shade900
                                    : Colors.red.shade900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.share, color: Colors.green),
                        onPressed: () async {
                          final text = Uri.encodeComponent(
                              '${seller['shopName']} (${seller['area']}) کا تازہ مینیو دیکھیں اور گھر بیٹھے آرڈر کریں! ابھی Apna Food Express ڈاؤن لوڈ کریں۔');
                          await launchUrl(
                              Uri.parse('https://wa.me/?text=$text'),
                              mode: LaunchMode.externalApplication);
                        },
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SellerMenuStoreScreen(
                              seller: seller,
                              buyer: widget.userData,
                              isUrdu: ur,
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMyOrdersTab(bool ur) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('orders')
          .where('buyerId', isEqualTo: widget.userData['uid'])
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final orders = snapshot.data!.docs;
        if (orders.isEmpty) {
          return Center(
            child: Text(Tr.t(ur, 'No orders placed yet.',
                'ابھی تک کوئی آرڈر نہیں کیا گیا۔')),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: orders.length,
          itemBuilder: (context, i) {
            final ord = orders[i].data() as Map<String, dynamic>;
            final orderId = orders[i].id;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          ord['shopName'] ?? '',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Chip(
                          label: Text(
                            ord['status'].toString().toUpperCase(),
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    Text('${ord['itemName']} (x${ord['qty']})'),
                    Text(
                        '${Tr.t(ur, 'Order Type:', 'آرڈر کی قسم:')} ${ord['orderType']}'),
                    Text(
                        '${Tr.t(ur, 'Total:', 'کل بل:')} Rs. ${ord['totalPrice']}'),
                    if (ord['scheduledTime']?.toString().isNotEmpty == true)
                      Text('Time: ${ord['scheduledTime']}'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => OrderChatScreen(
                                  orderId: orderId,
                                  currentUserId: widget.userData['uid'],
                                  currentUserName: widget.userData['name'],
                                  isUrdu: ur,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.chat, size: 18),
                          label: Text(Tr.t(ur, 'Order Chat', 'چیٹ کریں')),
                        ),
                        const SizedBox(width: 8),
                        if (ord['status'] != 'pending')
                          OutlinedButton.icon(
                            onPressed: () async {
                              final phone = ord['sellerPhone'] ?? '';
                              await launchUrl(Uri.parse('tel:$phone'));
                            },
                            icon: const Icon(Icons.call, size: 18),
                            label: Text(Tr.t(ur, 'Call', 'کال')),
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
    );
  }
}

// ==================== SELLER MENU & BOOKING SCREEN ====================
class SellerMenuStoreScreen extends StatelessWidget {
  final Map<String, dynamic> seller;
  final Map<String, dynamic> buyer;
  final bool isUrdu;

  const SellerMenuStoreScreen({
    super.key,
    required this.seller,
    required this.buyer,
    required this.isUrdu,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(seller['shopName'] ?? 'Menu'),
        actions: [
          IconButton(
            icon: const Icon(Icons.table_restaurant),
            tooltip: Tr.t(isUrdu, 'Book Table / Family Package',
                'فیملی ٹیبل یا پیکیج بک کریں'),
            onPressed: () => _openOrderDialog(
              context,
              itemName: 'Family Table / Event Booking',
              unitPrice: 1000,
              isTableBooking: true,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: Colors.orange.shade50,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    Tr.t(
                      isUrdu,
                      'Want to reserve a family table or event package?',
                      'فیملی ٹیبل یا دعوت پیکیج بک کرنا چاہتے ہیں؟',
                    ),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => _openOrderDialog(
                    context,
                    itemName: 'Family Table / Event Booking',
                    unitPrice: 1000,
                    isTableBooking: true,
                  ),
                  icon: const Icon(Icons.event_seat),
                  label: Text(Tr.t(isUrdu, 'Book Table', 'ٹیبل بکنگ')),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('menu_items')
                  .where('sellerId', isEqualTo: seller['uid'])
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snapshot.data!.docs;
                if (items.isEmpty) {
                  return Center(
                    child: Text(Tr.t(isUrdu, 'No menu items added yet.',
                        'اس کچن نے ابھی کوئی ڈش شامل نہیں کی۔')),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final item = items[i].data() as Map<String, dynamic>;
                    final imgB64 = item['imageBase64']?.toString() ?? '';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: imgB64.isNotEmpty
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  base64Decode(imgB64),
                                  width: 55,
                                  height: 55,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : const CircleAvatar(
                                backgroundColor: Color(0xFFFF5722),
                                child:
                                    Icon(Icons.fastfood, color: Colors.white),
                              ),
                        title: Text(
                          item['name'] ?? '',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                            '${item['description'] ?? ''}\nRs. ${item['price']}'),
                        isThreeLine: true,
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFF5722),
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => _openOrderDialog(
                            context,
                            itemName: item['name'],
                            unitPrice: (item['price'] ?? 0).toDouble(),
                            isTableBooking: false,
                          ),
                          child: Text(Tr.t(isUrdu, 'Order', 'آرڈر')),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _openOrderDialog(
    BuildContext context, {
    required String itemName,
    required double unitPrice,
    required bool isTableBooking,
  }) {
    int qty = 1;
    String orderType = isTableBooking ? 'Table Booking' : 'Home Delivery';
    final landmarkCtrl = TextEditingController();
    final timeCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    double? lat;
    double? lng;
    bool gettingGps = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final total = unitPrice * qty;
          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    itemName,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  if (!isTableBooking)
                    DropdownButtonFormField<String>(
                      initialValue: orderType,
                      decoration: InputDecoration(
                        labelText:
                            Tr.t(isUrdu, 'Delivery Mode', 'آرڈر کا طریقہ'),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem(
                            value: 'Home Delivery',
                            child: Text(Tr.t(
                                isUrdu, 'Home Delivery', 'گھر پر ڈیلیوری'))),
                        DropdownMenuItem(
                            value: 'Self Pickup',
                            child: Text(Tr.t(isUrdu, 'Self Pickup (Dukan se)',
                                'خود دکان سے لینا'))),
                      ],
                      onChanged: (v) {
                        if (v != null) setModalState(() => orderType = v);
                      },
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(Tr.t(isUrdu, 'Quantity / Persons:', 'تعداد / افراد:')),
                      IconButton(
                        icon: const Icon(Icons.remove_circle),
                        onPressed: qty > 1
                            ? () => setModalState(() => qty--)
                            : null,
                      ),
                      Text('$qty',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                      IconButton(
                        icon: const Icon(Icons.add_circle),
                        onPressed: () => setModalState(() => qty++),
                      ),
                      const Spacer(),
                      Text(
                        'Rs. ${total.toStringAsFixed(0)}',
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFFF5722)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: landmarkCtrl,
                    decoration: InputDecoration(
                      labelText: Tr.t(
                        isUrdu,
                        'Nearby Landmark (Required for Delivery)',
                        'قریبی مشہور جگہ / نشانی (مثلاً مین مسجد یا ڈیرہ کے پاس)',
                      ),
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.pin_drop),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: timeCtrl,
                    decoration: InputDecoration(
                      labelText: Tr.t(
                        isUrdu,
                        'Preferred Time (Optional - e.g. 7:30 PM)',
                        'مخصوص وقت (اختیاری - مثلاً شام 7:30 بجے)',
                      ),
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.schedule),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: noteCtrl,
                    decoration: InputDecoration(
                      labelText: Tr.t(isUrdu, 'Special Instructions',
                          'خصوصی ہدایت (مرچ مصالحہ وغیرہ)'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: gettingGps
                        ? null
                        : () async {
                            setModalState(() => gettingGps = true);
                            try {
                              LocationPermission perm =
                                  await Geolocator.checkPermission();
                              if (perm == LocationPermission.denied) {
                                perm = await Geolocator.requestPermission();
                              }
                              final pos = await Geolocator.getCurrentPosition();
                              setModalState(() {
                                lat = pos.latitude;
                                lng = pos.longitude;
                              });
                            } catch (_) {}
                            setModalState(() => gettingGps = false);
                          },
                    icon: const Icon(Icons.my_location),
                    label: Text(
                      lat != null
                          ? Tr.t(isUrdu, 'GPS Location Attached',
                              'لائیو GPS لوکیشن لگ گئی')
                          : Tr.t(isUrdu, 'Attach Live GPS Location',
                              'موجودہ GPS لوکیشن ساتھ لگائیں'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF5722),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        final int completed = buyer['completedOrders'] ?? 0;
                        if (completed < 2 && total > 1500) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                Tr.t(
                                  isUrdu,
                                  'New buyers have a Rs. 1,500 limit for first 2 COD orders.',
                                  'نئے صارفین کے پہلے 2 آرڈرز کی زیادہ سے زیادہ حد 1,500 روپے ہے۔',
                                ),
                              ),
                            ),
                          );
                          return;
                        }
                        if (orderType == 'Home Delivery' &&
                            landmarkCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(Tr.t(
                                  isUrdu,
                                  'Please enter a nearby landmark!',
                                  'براہ کرم قریبی مشہور جگہ یا نشانی ضرور لکھیں!')),
                            ),
                          );
                          return;
                        }

                        await FirebaseFirestore.instance
                            .collection('orders')
                            .add({
                          'buyerId': buyer['uid'],
                          'buyerName': buyer['name'],
                          'buyerPhone': buyer['phone'],
                          'sellerId': seller['uid'],
                          'shopName': seller['shopName'],
                          'sellerPhone': seller['phone'],
                          'riderId': '',
                          'riderName': '',
                          'itemName': itemName,
                          'qty': qty,
                          'totalPrice': total,
                          'orderType': orderType,
                          'landmark': landmarkCtrl.text.trim(),
                          'scheduledTime': timeCtrl.text.trim(),
                          'note': noteCtrl.text.trim(),
                          'buyerLat': lat ?? 0.0,
                          'buyerLng': lng ?? 0.0,
                          'status': 'pending',
                          'createdAt': FieldValue.serverTimestamp(),
                        });

                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(Tr.t(
                                  isUrdu,
                                  'Order sent to kitchen!',
                                  'آپ کا آرڈر کچن کو بھیج دیا گیا ہے!')),
                            ),
                          );
                        }
                      },
                      child: Text(
                        Tr.t(isUrdu, 'Confirm Order (Cash on Delivery)',
                            'آرڈر کنفرم کریں (کیش آن ڈیلیوری)'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ==================== 2. SELLER / HOME CHEF DASHBOARD ====================
class SellerDashboardScreen extends StatelessWidget {
  final Map<String, dynamic> userData;
  final bool isUrdu;
  final VoidCallback onToggleLang;

  const SellerDashboardScreen({
    super.key,
    required this.userData,
    required this.isUrdu,
    required this.onToggleLang,
  });

  @override
  Widget build(BuildContext context) {
    final bool isApproved = userData['isApproved'] ?? false;
    final double wallet = (userData['walletBalance'] ?? 0).toDouble();
    final bool isOpen = userData['isOpen'] ?? true;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(userData['shopName'] ?? 'Seller Panel'),
          actions: [
            Switch(
              value: isOpen,
              activeThumbColor: Colors.greenAccent,
              onChanged: (val) {
                FirebaseFirestore.instance
                    .collection('users')
                    .doc(userData['uid'])
                    .update({'isOpen': val});
              },
            ),
          ],
          bottom: TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(
                  icon: const Icon(Icons.notifications_active),
                  text: Tr.t(isUrdu, 'Incoming Orders', 'آنے والے آرڈرز')),
              Tab(
                  icon: const Icon(Icons.restaurant),
                  text: Tr.t(isUrdu, 'My Menu', 'میرا مینیو')),
            ],
          ),
        ),
        drawer: buildAppDrawer(context, userData, isUrdu, onToggleLang),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: isApproved ? Colors.green.shade50 : Colors.amber.shade100,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${Tr.t(isUrdu, 'Wallet:', 'والٹ بیلنس:')} Rs. ${wallet.toStringAsFixed(0)}',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  if (!isApproved)
                    Text(
                      Tr.t(isUrdu, 'Pending Admin Approval',
                          'ایڈمن کی منظوری کا انتظار ہے'),
                      style: TextStyle(
                          color: Colors.red.shade800,
                          fontWeight: FontWeight.bold),
                    )
                  else
                    ElevatedButton.icon(
                      onPressed: () async {
                        final uri = Uri.parse(
                            'https://wa.me/$kSupportWhatsApp?text=Recharge%20Wallet%20for%20${userData['shopName']}');
                        await launchUrl(uri,
                            mode: LaunchMode.externalApplication);
                      },
                      icon: const Icon(Icons.add_card, size: 18),
                      label: Text(Tr.t(isUrdu, 'Top Up', 'ریچارج')),
                    ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildSellerOrders(context),
                  _buildSellerMenu(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSellerOrders(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('orders')
          .where('sellerId', isEqualTo: userData['uid'])
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final orders = snapshot.data!.docs;
        if (orders.isEmpty) {
          return Center(
            child: Text(Tr.t(isUrdu, 'No orders received yet.',
                'ابھی کوئی آرڈر موصول نہیں ہوا۔')),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: orders.length,
          itemBuilder: (context, i) {
            final ord = orders[i].data() as Map<String, dynamic>;
            final orderId = orders[i].id;
            final status = ord['status'] ?? 'pending';

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${ord['itemName']} (x${ord['qty']})',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Chip(label: Text(status.toUpperCase())),
                      ],
                    ),
                    Text(
                        '${Tr.t(isUrdu, 'Buyer:', 'خریدار:')} ${ord['buyerName']}'),
                    Text(
                        '${Tr.t(isUrdu, 'Landmark:', 'نشانی:')} ${ord['landmark']}'),
                    Text('Rs. ${ord['totalPrice']} (${ord['orderType']})'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (status == 'pending')
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                foregroundColor: Colors.white),
                            onPressed: () async {
                              final double total =
                                  (ord['totalPrice'] ?? 0).toDouble();
                              final double fee = (total * 0.05).clamp(10, 200);
                              await FirebaseFirestore.instance
                                  .collection('orders')
                                  .doc(orderId)
                                  .update({'status': 'accepted'});
                              await FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(userData['uid'])
                                  .update({
                                'walletBalance': FieldValue.increment(-fee),
                              });
                            },
                            child:
                                Text(Tr.t(isUrdu, 'Accept Order', 'قبول کریں')),
                          ),
                        if (status == 'accepted')
                          ElevatedButton(
                            onPressed: () {
                              FirebaseFirestore.instance
                                  .collection('orders')
                                  .doc(orderId)
                                  .update({'status': 'delivered'});
                              FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(ord['buyerId'])
                                  .update({
                                'completedOrders': FieldValue.increment(1),
                              });
                            },
                            child: Text(
                                Tr.t(isUrdu, 'Mark Delivered', 'مکمل ہو گیا')),
                          ),
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => OrderChatScreen(
                                  orderId: orderId,
                                  currentUserId: userData['uid'],
                                  currentUserName:
                                      userData['shopName'] ?? userData['name'],
                                  isUrdu: isUrdu,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.chat, size: 16),
                          label: Text(Tr.t(isUrdu, 'Chat', 'چیٹ')),
                        ),
                        if (status != 'pending')
                          OutlinedButton.icon(
                            onPressed: () async {
                              await launchUrl(
                                  Uri.parse('tel:${ord['buyerPhone']}'));
                            },
                            icon: const Icon(Icons.call, size: 16),
                            label: Text(Tr.t(isUrdu, 'Call', 'کال')),
                          ),
                        if (status == 'accepted' || status == 'on_way')
                          TextButton(
                            onPressed: () {
                              FirebaseFirestore.instance
                                  .collection('orders')
                                  .doc(orderId)
                                  .update({'status': 'refused'});
                              FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(ord['buyerId'])
                                  .update({'isBlocked': true});
                            },
                            child: Text(
                              Tr.t(isUrdu, 'Report Fake Order',
                                  'جھوٹا آرڈر رپورٹ'),
                              style: const TextStyle(color: Colors.red),
                            ),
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
    );
  }

  Widget _buildSellerMenu(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addMenuItemDialog(context),
        icon: const Icon(Icons.add),
        label: Text(Tr.t(isUrdu, 'Add Dish', 'نئی ڈش شامل کریں')),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('menu_items')
            .where('sellerId', isEqualTo: userData['uid'])
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data!.docs;
          if (items.isEmpty) {
            return Center(
              child: Text(Tr.t(isUrdu, 'Tap + to add your food items!',
                  'اپنے کھانے شامل کرنے کے لیے نیچے بٹن دبائیں!')),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final item = items[i].data() as Map<String, dynamic>;
              return Card(
                child: ListTile(
                  title: Text(item['name'] ?? ''),
                  subtitle: Text('Rs. ${item['price']}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () => FirebaseFirestore.instance
                        .collection('menu_items')
                        .doc(items[i].id)
                        .delete(),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _addMenuItemDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String base64Image = '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialog) => AlertDialog(
          title: Text(Tr.t(isUrdu, 'Add New Food Item', 'نئی ڈش شامل کریں')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: Tr.t(isUrdu, 'Dish Name', 'ڈش کا نام'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: Tr.t(isUrdu, 'Price (Rs.)', 'قیمت (روپے)'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  decoration: InputDecoration(
                    labelText: Tr.t(isUrdu, 'Short Details', 'مختصر تفصیل'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picker = ImagePicker();
                    final XFile? file = await picker.pickImage(
                      source: ImageSource.gallery,
                      maxWidth: 450,
                      imageQuality: 55,
                    );
                    if (file != null) {
                      final bytes = await file.readAsBytes();
                      setStateDialog(() {
                        base64Image = base64Encode(bytes);
                      });
                    }
                  },
                  icon: const Icon(Icons.photo),
                  label: Text(
                    base64Image.isEmpty
                        ? Tr.t(
                            isUrdu, 'Pick Food Photo', 'کھانے کی تصویر لگائیں')
                        : Tr.t(
                            isUrdu, 'Photo Selected', 'تصویر منتخب ہو گئی'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(Tr.t(isUrdu, 'Cancel', 'منسوخ')),
            ),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty ||
                    priceCtrl.text.trim().isEmpty) {
                  return;
                }
                await FirebaseFirestore.instance.collection('menu_items').add({
                  'sellerId': userData['uid'],
                  'shopName': userData['shopName'],
                  'name': nameCtrl.text.trim(),
                  'price': double.tryParse(priceCtrl.text.trim()) ?? 0,
                  'description': descCtrl.text.trim(),
                  'imageBase64': base64Image,
                  'createdAt': FieldValue.serverTimestamp(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(Tr.t(isUrdu, 'Save', 'محفوظ کریں')),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== 3. DELIVERY RIDER DASHBOARD ====================
class RiderDashboardScreen extends StatelessWidget {
  final Map<String, dynamic> userData;
  final bool isUrdu;
  final VoidCallback onToggleLang;

  const RiderDashboardScreen({
    super.key,
    required this.userData,
    required this.isUrdu,
    required this.onToggleLang,
  });

  @override
  Widget build(BuildContext context) {
    final bool isApproved = userData['isApproved'] ?? false;
    final double wallet = (userData['walletBalance'] ?? 0).toDouble();

    return Scaffold(
      appBar: AppBar(
        title: Text(Tr.t(isUrdu, 'Rider Panel', 'ڈیلیوری رائیڈر پینل')),
      ),
      drawer: buildAppDrawer(context, userData, isUrdu, onToggleLang),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: Colors.blue.shade50,
            child: Text(
              '${Tr.t(isUrdu, 'Rider Wallet:', 'رائیڈر بیلنس:')} Rs. ${wallet.toStringAsFixed(0)} ${isApproved ? '• Active' : '• Pending Admin Approval'}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            child: !isApproved
                ? Center(
                    child: Text(Tr.t(
                        isUrdu,
                        'Your rider account is waiting for Admin approval.',
                        'آپ کا رائیڈر اکاؤنٹ ایڈمن کی منظوری کا منتظر ہے۔')),
                  )
                : StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('orders')
                        .where('orderType', isEqualTo: 'Home Delivery')
                        .where('status', whereIn: ['accepted', 'on_way'])
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final jobs = snapshot.data!.docs;
                      if (jobs.isEmpty) {
                        return Center(
                          child: Text(Tr.t(
                              isUrdu,
                              'No active deliveries right now.',
                              'اس وقت کوئی ڈیلیوری آرڈر دستیاب نہیں۔')),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: jobs.length,
                        itemBuilder: (context, i) {
                          final ord = jobs[i].data() as Map<String, dynamic>;
                          final orderId = jobs[i].id;
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${ord['shopName']} -> ${ord['buyerName']}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16),
                                  ),
                                  Text(
                                      '${Tr.t(isUrdu, 'Landmark:', 'نشانی:')} ${ord['landmark']}'),
                                  Text('Collect Cash: Rs. ${ord['totalPrice']}'),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      if (ord['status'] == 'accepted')
                                        ElevatedButton(
                                          onPressed: () async {
                                            await FirebaseFirestore.instance
                                                .collection('orders')
                                                .doc(orderId)
                                                .update({
                                              'status': 'on_way',
                                              'riderId': userData['uid'],
                                              'riderName': userData['name'],
                                            });
                                            await FirebaseFirestore.instance
                                                .collection('users')
                                                .doc(userData['uid'])
                                                .update({
                                              'walletBalance':
                                                  FieldValue.increment(-15),
                                            });
                                          },
                                          child: Text(Tr.t(isUrdu,
                                              'Pick Delivery', 'ڈیلیوری لیں')),
                                        ),
                                      if ((ord['buyerLat'] ?? 0) != 0)
                                        OutlinedButton.icon(
                                          onPressed: () async {
                                            final url =
                                                'https://www.google.com/maps/search/?api=1&query=${ord['buyerLat']},${ord['buyerLng']}';
                                            await launchUrl(Uri.parse(url),
                                                mode: LaunchMode
                                                    .externalApplication);
                                          },
                                          icon: const Icon(Icons.map),
                                          label: Text(Tr.t(isUrdu, 'Open Map',
                                              'نقشہ کھولیں')),
                                        ),
                                      OutlinedButton.icon(
                                        onPressed: () async {
                                          await launchUrl(Uri.parse(
                                              'tel:${ord['buyerPhone']}'));
                                        },
                                        icon: const Icon(Icons.call),
                                        label:
                                            Text(Tr.t(isUrdu, 'Call', 'کال')),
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
        ],
      ),
    );
  }
}

// ==================== ORDER CHAT SCREEN ====================
class OrderChatScreen extends StatefulWidget {
  final String orderId;
  final String currentUserId;
  final String currentUserName;
  final bool isUrdu;

  const OrderChatScreen({
    super.key,
    required this.orderId,
    required this.currentUserId,
    required this.currentUserName,
    required this.isUrdu,
  });

  @override
  State<OrderChatScreen> createState() => _OrderChatScreenState();
}

class _OrderChatScreenState extends State<OrderChatScreen> {
  final _msgCtrl = TextEditingController();

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  void _send() {
    final txt = _msgCtrl.text.trim();
    if (txt.isEmpty) return;
    _msgCtrl.clear();
    FirebaseFirestore.instance
        .collection('orders')
        .doc(widget.orderId)
        .collection('messages')
        .add({
      'senderId': widget.currentUserId,
      'senderName': widget.currentUserName,
      'text': txt,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(Tr.t(widget.isUrdu, 'Order Chat', 'آرڈر چیٹ')),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('orders')
                  .doc(widget.orderId)
                  .collection('messages')
                  .orderBy('timestamp', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final msgs = snapshot.data!.docs;
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: msgs.length,
                  itemBuilder: (context, i) {
                    final m = msgs[i].data() as Map<String, dynamic>;
                    final isMe = m['senderId'] == widget.currentUserId;
                    return Align(
                      alignment:
                          isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isMe
                              ? const Color(0xFFFF5722)
                              : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m['senderName'] ?? '',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isMe ? Colors.white70 : Colors.black54,
                              ),
                            ),
                            Text(
                              m['text'] ?? '',
                              style: TextStyle(
                                  color: isMe ? Colors.white : Colors.black87),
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
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    decoration: InputDecoration(
                      hintText: Tr.t(
                          widget.isUrdu, 'Write message...', 'پیغام لکھیں...'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _send,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== ADMIN AUTO-PILOT DASHBOARD ====================
class AdminAutoPilotScreen extends StatelessWidget {
  final bool isUrdu;
  const AdminAutoPilotScreen({super.key, required this.isUrdu});

  @override
  Widget build(BuildContext context) {
    final verCtrl = TextEditingController(text: kAppVersion);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Auto-Pilot Admin Panel'),
        backgroundColor: Colors.deepPurple,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: verCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Live App Version (Update Alert)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    FirebaseFirestore.instance
                        .collection('settings')
                        .doc('app_config')
                        .set({'latestVersion': verCtrl.text.trim()});
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Version Updated!')),
                    );
                  },
                  child: const Text('Push'),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream:
                  FirebaseFirestore.instance.collection('users').snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final users = snapshot.data!.docs;
                return ListView.builder(
                  itemCount: users.length,
                  itemBuilder: (context, i) {
                    final u = users[i].data() as Map<String, dynamic>;
                    final uid = users[i].id;
                    final role = u['role'] ?? 'buyer';
                    final approved = u['isApproved'] ?? false;
                    final blocked = u['isBlocked'] ?? false;

                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: ListTile(
                        title: Text(
                            '${u['shopName']?.toString().isNotEmpty == true ? u['shopName'] : u['name']} ($role)'),
                        subtitle: Text(
                            'Phone: ${u['phone']} • Wallet: Rs. ${(u['walletBalance'] ?? 0).toStringAsFixed(0)}'),
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            if (role != 'buyer' && !approved)
                              IconButton(
                                icon: const Icon(Icons.check_circle,
                                    color: Colors.green),
                                tooltip: 'Approve',
                                onPressed: () => FirebaseFirestore.instance
                                    .collection('users')
                                    .doc(uid)
                                    .update({'isApproved': true}),
                              ),
                            if (role != 'buyer')
                              IconButton(
                                icon: const Icon(Icons.add_circle,
                                    color: Colors.blue),
                                tooltip: '+500 Wallet',
                                onPressed: () => FirebaseFirestore.instance
                                    .collection('users')
                                    .doc(uid)
                                    .update({
                                  'walletBalance': FieldValue.increment(500)
                                }),
                              ),
                            IconButton(
                              icon: Icon(
                                blocked ? Icons.lock_open : Icons.block,
                                color: blocked ? Colors.green : Colors.red,
                              ),
                              tooltip: blocked ? 'Unblock' : 'Block',
                              onPressed: () => FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(uid)
                                  .update({'isBlocked': !blocked}),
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
        ],
      ),
    );
  }
}

// ==================== ABOUT CREATOR & POLICY SCREEN ====================
class AboutCreatorScreen extends StatelessWidget {
  final bool isUrdu;
  const AboutCreatorScreen({super.key, required this.isUrdu});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(Tr.t(
            isUrdu, 'About Creator & Policy', 'بانی کا تعارف اور پالیسی')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                'assets/icon/app_icon.png',
                height: 100,
                width: 100,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.fastfood,
                  size: 90,
                  color: Color(0xFFFF5722),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Apna Food Express',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const Text('Version $kAppVersion'),
            const Divider(height: 28),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Tr.t(isUrdu, 'Founder & Developer', 'بانی و ڈیولپر'),
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFFF5722)),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Muhammad Irshad (S/O Bashir Ahmed Noul)',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                        'Chak No. 10/WB, Tehsil & District Vehari, Punjab, Pakistan'),
                    const SizedBox(height: 4),
                    const Text('Brand: MB Digital Shop & Irshad Editor'),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () async {
                        await launchUrl(
                          Uri.parse('https://wa.me/$kSupportWhatsApp'),
                          mode: LaunchMode.externalApplication,
                        );
                      },
                      icon: const Icon(Icons.chat),
                      label: const Text('WhatsApp Support: 0319-3486810'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Tr.t(isUrdu, 'Terms & Privacy Policy',
                          'شرائطِ استعمال اور پرائیویسی پالیسی'),
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFFF5722)),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      Tr.t(
                        isUrdu,
                        '• Apna Food Express connects customers with local food points, home chefs, and independent riders.\n'
                        '• Vendors are solely responsible for food hygiene and original menu photos.\n'
                        '• Fake orders or refusal after preparation leads to automatic account suspension.\n'
                        '• GPS location is used strictly to deliver active orders accurately.',
                        '• Apna Food Express صارفین کو مقامی فوڈ پوائنٹس، ہوم شیف اور آزاد ڈیلیوری رائیڈرز سے جوڑتا ہے۔\n'
                        '• کھانے کے معیار اور اصل تصاویر کی ذمہ داری متعلقہ دکاندار یا ہوم شیف پر عائد ہوتی ہے۔\n'
                        '• جھوٹے آرڈر یا تیاری کے بعد آرڈر لینے سے انکار پر اکاؤنٹ خودکار بلاک کر دیا جاتا ہے۔\n'
                        '• صارف کی GPS لوکیشن صرف درست ڈیلیوری پہنچانے کے لیے استعمال ہوتی ہے۔',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}