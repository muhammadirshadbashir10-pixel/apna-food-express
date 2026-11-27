import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

const String kAppVersion = '1.0.0';
const String kAdminPin = '7860';
const String kSupportWhatsApp = '923193486810';
const String kAppShareLink =
    'https://github.com/muhammadirshadbashir10-pixel/apna-food-express';

// Official Payment Accounts
const String kJazzCashNumber = '03238829810';
const String kJazzCashTitle = 'Muhammad Irshad';
const String kEasyPaisaNumber = '03151273810';
const String kEasyPaisaTitle = 'Bashir Ahmad';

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
        scaffoldBackgroundColor: const Color(0xFFF6F7FB),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFFF5722),
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          elevation: 2,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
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

// ==================== NORMALIZE PHONE HELPER ====================
String normalizePhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('92') && digits.length == 12) {
    return '0${digits.substring(2)}';
  }
  return digits;
}

// ==================== SAFE AVATAR WIDGET ====================
Widget buildUserAvatar(Map<String, dynamic> userData,
    {double radius = 24, IconData fallbackIcon = Icons.person}) {
  final dp = userData['dpBase64']?.toString() ?? '';
  if (dp.isNotEmpty) {
    try {
      return CircleAvatar(
        radius: radius,
        backgroundColor: Colors.orange.shade100,
        backgroundImage: MemoryImage(base64Decode(dp)),
      );
    } catch (_) {}
  }
  return CircleAvatar(
    radius: radius,
    backgroundColor: const Color(0xFFFF5722),
    child: Icon(fallbackIcon, color: Colors.white, size: radius * 1.1),
  );
}

// ==================== DEVICE ID HELPER (ANTI-FRAUD) ====================
Future<String> getUniqueDeviceId() async {
  final deviceInfo = DeviceInfoPlugin();
  try {
    if (Platform.isAndroid) {
      final android = await deviceInfo.androidInfo;
      if (android.id.isNotEmpty) return android.id;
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
  String selectedRole = 'buyer';
  String sellerType = 'Food Point';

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
        final cleanPhone = normalizePhone(_phoneCtrl.text.trim());
        if (_nameCtrl.text.trim().isEmpty || cleanPhone.length < 10) {
          throw Exception(Tr.t(
              widget.isUrdu,
              'Valid Name and 11-digit WhatsApp number required',
              'پورا نام اور درست 11 ہندسوں کا واٹس ایپ نمبر لکھنا ضروری ہے'));
        }

        final deviceId = await getUniqueDeviceId();

        if (selectedRole == 'seller' || selectedRole == 'rider') {
          final phoneQuery = await FirebaseFirestore.instance
              .collection('users')
              .where('phone', isEqualTo: cleanPhone)
              .where('role', whereIn: ['seller', 'rider']).get();

          if (phoneQuery.docs.isNotEmpty) {
            throw Exception(Tr.t(
              widget.isUrdu,
              'A Seller/Rider account already exists on this phone number. Please login.',
              'اس موبائل نمبر پر پہلے سے ایک سیلر یا رائیڈر اکاؤنٹ موجود ہے، براہ کرم لاگ ان کریں۔',
            ));
          }

          final deviceTrialDoc = await FirebaseFirestore.instance
              .collection('used_trials')
              .doc(deviceId)
              .get();

          if (deviceTrialDoc.exists) {
            throw Exception(Tr.t(
              widget.isUrdu,
              'Only one Seller/Rider account is allowed per mobile device.',
              'ایک موبائل فون پر صرف ایک ہی سیلر یا رائیڈر اکاؤنٹ بنانے کی اجازت ہے۔',
            ));
          }
        }

        final cred = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(email: email, password: pass);
        final uid = cred.user!.uid;

        final bool isPartner =
            (selectedRole == 'seller' || selectedRole == 'rider');
        final double initialWallet = isPartner ? 500.0 : 0.0;

        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'uid': uid,
          'name': _nameCtrl.text.trim(),
          'phone': cleanPhone,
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
          'isApproved': true,
          'isBlocked': false,
          'isOpen': true,
          'completedOrders': 0,
          'dpBase64': '',
          'lat': 0.0,
          'lng': 0.0,
          'createdAt': FieldValue.serverTimestamp(),
        });

        if (isPartner) {
          await FirebaseFirestore.instance
              .collection('used_trials')
              .doc(deviceId)
              .set({
            'uid': uid,
            'phone': cleanPhone,
            'role': selectedRole,
            'grantedAt': FieldValue.serverTimestamp(),
          });
        }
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
        title: const Text('Apna Food Express',
            style: TextStyle(fontWeight: FontWeight.bold)),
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
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.orange.withValues(alpha: 0.2),
                    blurRadius: 12,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset(
                  'assets/icon/app_icon.png',
                  height: 75,
                  width: 75,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.fastfood,
                    size: 70,
                    color: Color(0xFFFF5722),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              Tr.t(ur, 'Fast Local Food & Home Kitchens',
                  'گھر بیٹھے تازہ کھانا، ہوم شیف اور تیز رفتار ڈیلیوری'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
                      'Instant Activation + Rs. 500 Free Trial Balance (1 Account per Phone/Device)!',
                      'فوری ایکٹیویشن + 500 روپے فری ٹرائل بیلنس (فی نمبر اور موبائل صرف 1 اکاؤنٹ)!',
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
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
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
            if (userSnap.connectionState == ConnectionState.waiting ||
                !userSnap.hasData) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            if (!userSnap.data!.exists) {
              return Scaffold(
                appBar: AppBar(title: const Text('Apna Food Express')),
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.account_circle,
                            size: 70, color: Color(0xFFFF5722)),
                        const SizedBox(height: 12),
                        Text(
                          Tr.t(
                            isUrdu,
                            'Tap below to complete your profile setup.',
                            'اپنی پروفائل مکمل کرنے کے لیے نیچے بٹن دبائیں۔',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 15),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFF5722),
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () async {
                            final currentUser =
                                FirebaseAuth.instance.currentUser;
                            await FirebaseFirestore.instance
                                .collection('users')
                                .doc(uid)
                                .set({
                              'uid': uid,
                              'name': currentUser?.email?.split('@').first ??
                                  'Food Point',
                              'phone': '03000000000',
                              'email': currentUser?.email ?? '',
                              'role': 'seller',
                              'sellerType': 'Food Point',
                              'shopName':
                                  currentUser?.email?.split('@').first ??
                                      'My Food Point',
                              'area': 'Chak No. 10/WB, Vehari',
                              'timings': '12:00 PM - 11:00 PM',
                              'walletBalance': 500.0,
                              'deviceId': await getUniqueDeviceId(),
                              'isApproved': true,
                              'isBlocked': false,
                              'isOpen': true,
                              'completedOrders': 0,
                              'dpBase64': '',
                              'lat': 0.0,
                              'lng': 0.0,
                              'createdAt': FieldValue.serverTimestamp(),
                            });
                          },
                          child: Text(Tr.t(isUrdu, 'Activate Profile',
                              'پروفائل فعال کریں')),
                        ),
                        TextButton(
                          onPressed: () => FirebaseAuth.instance.signOut(),
                          child: Text(Tr.t(isUrdu, 'Back to Login',
                              'لاگ ان اسکرین پر واپس جائیں')),
                        ),
                      ],
                    ),
                  ),
                ),
              );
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

// ==================== EDIT PROFILE & DP SCREEN ====================
class EditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  final bool isUrdu;

  const EditProfileScreen({
    super.key,
    required this.userData,
    required this.isUrdu,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late TextEditingController _nameCtrl;
  late TextEditingController _shopNameCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _areaCtrl;
  late TextEditingController _timingsCtrl;
  late String _sellerType;
  late String _dpBase64;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.userData['name'] ?? '');
    _shopNameCtrl =
        TextEditingController(text: widget.userData['shopName'] ?? '');
    _phoneCtrl = TextEditingController(text: widget.userData['phone'] ?? '');
    _areaCtrl = TextEditingController(text: widget.userData['area'] ?? '');
    _timingsCtrl = TextEditingController(
        text: widget.userData['timings'] ?? '12:00 PM - 11:00 PM');
    _sellerType = widget.userData['sellerType']?.toString().isNotEmpty == true
        ? widget.userData['sellerType']
        : 'Food Point';
    _dpBase64 = widget.userData['dpBase64']?.toString() ?? '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _shopNameCtrl.dispose();
    _phoneCtrl.dispose();
    _areaCtrl.dispose();
    _timingsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickProfilePhoto() async {
    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 400,
        imageQuality: 60,
      );
      if (file != null) {
        final bytes = await file.readAsBytes();
        setState(() {
          _dpBase64 = base64Encode(bytes);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Photo error: $e')),
        );
      }
    }
  }

  Future<void> _saveProfile() async {
    setState(() => _saving = true);
    try {
      final role = widget.userData['role'] ?? 'buyer';
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userData['uid'])
          .update({
        'name': _nameCtrl.text.trim(),
        'phone': normalizePhone(_phoneCtrl.text.trim()),
        'area': _areaCtrl.text.trim(),
        'dpBase64': _dpBase64,
        if (role == 'seller') ...{
          'shopName': _shopNameCtrl.text.trim(),
          'sellerType': _sellerType,
          'timings': _timingsCtrl.text.trim(),
        }
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green,
            content: Text(Tr.t(widget.isUrdu, 'Profile updated successfully!',
                'پروفائل کامیابی سے محفوظ ہو گئی!')),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ur = widget.isUrdu;
    final role = widget.userData['role'] ?? 'buyer';

    return Scaffold(
      appBar: AppBar(
        title: Text(Tr.t(ur, 'My Profile & Settings', 'میری پروفائل اور سیٹنگز')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 58,
                  backgroundColor: Colors.orange.shade100,
                  backgroundImage: _dpBase64.isNotEmpty
                      ? MemoryImage(base64Decode(_dpBase64))
                      : null,
                  child: _dpBase64.isEmpty
                      ? const Icon(Icons.person,
                          size: 58, color: Color(0xFFFF5722))
                      : null,
                ),
                FloatingActionButton.small(
                  onPressed: _pickProfilePhoto,
                  backgroundColor: const Color(0xFFFF5722),
                  foregroundColor: Colors.white,
                  child: const Icon(Icons.camera_alt),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _pickProfilePhoto,
              icon: const Icon(Icons.photo_library),
              label: Text(Tr.t(
                  ur,
                  role == 'seller'
                      ? 'Upload Food Point / Kitchen Photo'
                      : 'Change Profile Picture (DP)',
                  role == 'seller'
                      ? 'فوڈ پوائنٹ یا کچن کی تصویر / لوگو لگائیں'
                      : 'اپنی پروفائل تصویر (DP) تبدیل کریں')),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: Tr.t(ur, 'Full Name', 'پورا نام'),
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.person),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: Tr.t(ur, 'WhatsApp Number', 'واٹس ایپ نمبر'),
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.phone),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _areaCtrl,
              decoration: InputDecoration(
                labelText: Tr.t(ur, 'Village / Area / Address', 'علاقہ / پتہ'),
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.location_on),
              ),
            ),
            if (role == 'seller') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _shopNameCtrl,
                decoration: InputDecoration(
                  labelText: Tr.t(ur, 'Food Point / Kitchen Name',
                      'فوڈ پوائنٹ یا کچن کا نام'),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.storefront),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _sellerType,
                decoration: InputDecoration(
                  labelText: Tr.t(ur, 'Category', 'کچن کی قسم'),
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(
                      value: 'Food Point',
                      child: Text(Tr.t(
                          ur, 'Restaurant / Food Point', 'فوڈ پوائنٹ / ہوٹل'))),
                  DropdownMenuItem(
                      value: 'Home Chef',
                      child: Text(Tr.t(ur, 'Home Chef (Ghar ka Khana)',
                          'ہوم شیف (گھر کا کھانا)'))),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _sellerType = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _timingsCtrl,
                decoration: InputDecoration(
                  labelText: Tr.t(ur, 'Opening Timings', 'اوقاتِ کار'),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.access_time),
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF5722),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _saving ? null : _saveProfile,
                icon: const Icon(Icons.save),
                label: _saving
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(
                        Tr.t(ur, 'Save Changes', 'تبدیلیاں محفوظ کریں'),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== SMS-VERIFIED AUTO WALLET RECHARGE ====================
class WalletRechargeScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  final bool isUrdu;

  const WalletRechargeScreen({
    super.key,
    required this.userData,
    required this.isUrdu,
  });

  @override
  State<WalletRechargeScreen> createState() => _WalletRechargeScreenState();
}

class _WalletRechargeScreenState extends State<WalletRechargeScreen> {
  String _method = 'JazzCash';
  final _amountCtrl = TextEditingController(text: '1000');
  final _tidCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _tidCtrl.dispose();
    super.dispose();
  }

  void _copyNumber(String number, String label) {
    Clipboard.setData(ClipboardData(text: number));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(Tr.t(widget.isUrdu, '$label Number Copied: $number',
            '$label نمبر کاپی ہو گیا: $number')),
      ),
    );
  }

  Future<void> _verifySmsAndRecharge() async {
    final cleanTid = _tidCtrl.text.trim().replaceAll(RegExp(r'\s+'), '');
    final enteredAmount = double.tryParse(_amountCtrl.text.trim()) ?? 0;

    if (enteredAmount < 200 || enteredAmount > 50000) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(Tr.t(
              widget.isUrdu,
              'Enter valid amount between Rs. 200 and Rs. 50,000',
              'براہ کرم 200 سے 50,000 روپے کے درمیان درست رقم لکھیں')),
        ),
      );
      return;
    }

    if (cleanTid.length < 8 || !RegExp(r'^[0-9]+$').hasMatch(cleanTid)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(Tr.t(
              widget.isUrdu,
              'Enter valid numeric Transaction ID (TID) from official SMS',
              'براہ کرم آفیشل میسج میں آنے والی درست ہندسوں والی TID درج کریں')),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      // 1. Check if TID was already used in recharge_requests
      final reqDocRef = FirebaseFirestore.instance
          .collection('recharge_requests')
          .doc(cleanTid);
      final existingReq = await reqDocRef.get();
      if (existingReq.exists) {
        throw Exception(Tr.t(
          widget.isUrdu,
          'This Transaction ID (TID) has already been used or submitted!',
          'یہ ٹرانزیکشن آئی ڈی (TID) پہلے ہی استعمال یا جمع ہو چکی ہے!',
        ));
      }

      // 2. Check incoming_sms collection synced by Admin's SMS-to-Firebase Forwarder
      final smsDocRef =
          FirebaseFirestore.instance.collection('incoming_sms').doc(cleanTid);
      final smsSnap = await smsDocRef.get();

      if (smsSnap.exists) {
        final smsData = smsSnap.data() as Map<String, dynamic>;
        final bool alreadyClaimed = smsData['claimed'] == true;
        if (alreadyClaimed) {
          throw Exception(Tr.t(
            widget.isUrdu,
            'This SMS payment has already been claimed.',
            'اس میسج کی رقم پہلے ہی وصول کی جا چکی ہے۔',
          ));
        }

        // Use verified SMS amount if recorded, otherwise enteredAmount
        final double verifiedAmt = (smsData['amount'] ?? enteredAmount)
                    .toDouble() >
                0
            ? (smsData['amount'] ?? enteredAmount).toDouble()
            : enteredAmount;

        await smsDocRef.update({
          'claimed': true,
          'claimedBy': widget.userData['uid'],
          'claimedAt': FieldValue.serverTimestamp(),
        });

        await reqDocRef.set({
          'tid': cleanTid,
          'userId': widget.userData['uid'],
          'userName': widget.userData['shopName']?.toString().isNotEmpty == true
              ? widget.userData['shopName']
              : widget.userData['name'],
          'userPhone': widget.userData['phone'] ?? '',
          'role': widget.userData['role'] ?? 'seller',
          'method': _method,
          'amount': verifiedAmt,
          'status': 'sms_verified',
          'createdAt': FieldValue.serverTimestamp(),
        });

        await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.userData['uid'])
            .update({
          'walletBalance': FieldValue.increment(verifiedAmt),
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.green.shade700,
              content: Text(Tr.t(
                  widget.isUrdu,
                  'SMS Verified! Rs. ${verifiedAmt.toStringAsFixed(0)} added automatically.',
                  'SMS تصدیق مکمل! ${verifiedAmt.toStringAsFixed(0)} روپے خودکار والٹ میں جمع ہو گئے۔')),
            ),
          );
          Navigator.pop(context);
        }
      } else {
        // 3. SMS not yet synced or unverified -> Queue as pending for Admin verification (no fake credit!)
        await reqDocRef.set({
          'tid': cleanTid,
          'userId': widget.userData['uid'],
          'userName': widget.userData['shopName']?.toString().isNotEmpty == true
              ? widget.userData['shopName']
              : widget.userData['name'],
          'userPhone': widget.userData['phone'] ?? '',
          'role': widget.userData['role'] ?? 'seller',
          'method': _method,
          'amount': enteredAmount,
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.orange.shade800,
              duration: const Duration(seconds: 5),
              content: Text(Tr.t(
                  widget.isUrdu,
                  'TID submitted for verification! Balance will be added once payment SMS matches.',
                  'TID تصدیق کے لیے جمع ہو گئی ہے! ادائیگی SMS میچ ہوتے ہی بیلنس شامل ہو جائے گا۔')),
            ),
          );
          Navigator.pop(context);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text(e.toString().replaceAll('Exception:', '').trim()),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ur = widget.isUrdu;
    final wallet = (widget.userData['walletBalance'] ?? 0).toDouble();

    return Scaffold(
      appBar: AppBar(
        title: Text(Tr.t(ur, 'Wallet Recharge (SMS Verified)',
            'والٹ ریچارج (SMS تصدیق شدہ)')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF5722), Color(0xFFD32F2F)],
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    Tr.t(ur, 'Current Wallet Balance', 'موجودہ والٹ بیلنس'),
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  Text(
                    'Rs. ${wallet.toStringAsFixed(0)}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              Tr.t(
                  ur,
                  'Step 1: Send Payment to JazzCash or EasyPaisa',
                  'مرحلہ 1: نیچے دیے گئے جیز کیش یا ایزی پیسہ نمبر پر رقم بھیجیں'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 10),
            Card(
              color: Colors.red.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: Colors.red.shade700, width: 1.5),
              ),
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                leading: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.red.shade800,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'Jazz\nCash',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.amber,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      height: 1.1,
                    ),
                  ),
                ),
                title: Text(
                  'JazzCash • $kJazzCashTitle',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, color: Colors.red.shade900),
                ),
                subtitle: const Text(
                  kJazzCashNumber,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                      letterSpacing: 0.8),
                ),
                trailing: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () => _copyNumber(kJazzCashNumber, 'JazzCash'),
                  icon: const Icon(Icons.copy, size: 16),
                  label: Text(Tr.t(ur, 'Copy', 'کاپی')),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              color: Colors.green.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: Colors.green.shade700, width: 1.5),
              ),
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                leading: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.green.shade700,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'easy\npaisa',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      height: 1.1,
                    ),
                  ),
                ),
                title: Text(
                  'EasyPaisa • $kEasyPaisaTitle',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.green.shade900),
                ),
                subtitle: const Text(
                  kEasyPaisaNumber,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                      letterSpacing: 0.8),
                ),
                trailing: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () => _copyNumber(kEasyPaisaNumber, 'EasyPaisa'),
                  icon: const Icon(Icons.copy, size: 16),
                  label: Text(Tr.t(ur, 'Copy', 'کاپی')),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              Tr.t(
                  ur,
                  'Step 2: Enter Official SMS TID Below',
                  'مرحلہ 2: آفیشل ادائیگی میسج میں آنے والی TID نیچے درج کریں'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: ['500', '1000', '1500', '2000', '3000'].map((preset) {
                return ActionChip(
                  label: Text('Rs. $preset',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () => setState(() => _amountCtrl.text = preset),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _method,
              decoration: InputDecoration(
                labelText: Tr.t(ur, 'Sent To Account', 'کس اکاؤنٹ پر رقم بھیجی؟'),
                border: const OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                    value: 'JazzCash',
                    child: Text('JazzCash (03238829810 - Muhammad Irshad)')),
                DropdownMenuItem(
                    value: 'EasyPaisa',
                    child: Text('EasyPaisa (03151273810 - Bashir Ahmad)')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _method = v);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: Tr.t(ur, 'Amount Sent (Rs.)', 'بھیجی گئی رقم (روپے)'),
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.payments),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _tidCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: Tr.t(ur, 'Transaction ID (TID)',
                    'ٹرانزیکشن آئی ڈی (TID نمبر)'),
                hintText: 'e.g. 12345678901',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.verified_user),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _submitting ? null : _verifySmsAndRecharge,
                icon: const Icon(Icons.sms),
                label: _submitting
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(
                        Tr.t(ur, 'Verify SMS TID & Recharge',
                            'SMS TID تصدیق کریں اور ریچارج کریں'),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ),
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
                  'Your account has been suspended due to policy violation or invalid TID.',
                  'پالیسی کی خلاف ورزی، جھوٹے آرڈر یا غلط TID کی وجہ سے آپ کا اکاؤنٹ بند کر دیا گیا ہے۔',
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

// ==================== SHARE APP & INVITE PARTNER HELPER ====================
Future<void> shareAppInvite(bool isUrdu) async {
  final msg = Tr.t(
    isUrdu,
    'Order fresh local food & homemade meals or register your Food Point / Home Chef on Apna Food Express with Rs. 500 Free Trial Balance! Download now: $kAppShareLink',
    'گھر بیٹھے تازہ کھانا منگوائیں یا اپنا فوڈ پوائنٹ / ہوم شیف مفت رجسٹر کر کے 500 روپے فری ٹرائل بیلنس حاصل کریں! ابھی Apna Food Express ڈاؤن لوڈ کریں: $kAppShareLink',
  );
  await launchUrl(
    Uri.parse('https://wa.me/?text=${Uri.encodeComponent(msg)}'),
    mode: LaunchMode.externalApplication,
  );
}

// ==================== COMMON DRAWER ====================
Drawer buildAppDrawer(BuildContext context, Map<String, dynamic> userData,
    bool isUrdu, VoidCallback onToggleLang) {
  final role = userData['role'] ?? 'buyer';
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
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          accountEmail: Text(
              '${role.toString().toUpperCase()} • ${userData['area'] ?? ''}'),
          currentAccountPicture: buildUserAvatar(userData, radius: 34),
        ),
        ListTile(
          leading: const Icon(Icons.account_circle, color: Color(0xFFFF5722)),
          title: Text(Tr.t(isUrdu, 'Edit Profile & DP Photo',
              'پروفائل اور تصویر (DP) تبدیل کریں')),
          onTap: () {
            Navigator.pop(context);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    EditProfileScreen(userData: userData, isUrdu: isUrdu),
              ),
            );
          },
        ),
        if (role == 'seller' || role == 'rider')
          ListTile(
            leading:
                const Icon(Icons.account_balance_wallet, color: Colors.green),
            title: Text(Tr.t(isUrdu, 'Wallet Recharge (SMS TID)',
                'والٹ ریچارج (SMS TID)')),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      WalletRechargeScreen(userData: userData, isUrdu: isUrdu),
                ),
              );
            },
          ),
        ListTile(
          leading: const Icon(Icons.share, color: Colors.teal),
          title: Text(Tr.t(isUrdu, 'Invite Restaurants & Share App',
              'فوڈ پوائنٹس کو دعوت دیں اور ایپ شیئر کریں')),
          onTap: () {
            Navigator.pop(context);
            shareAppInvite(isUrdu);
          },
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

// ==================== 1. BUYER HOME SCREEN (WITH DAILY STATUSES) ====================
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
          title: const Text('Apna Food Express',
              style: TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              icon: const Icon(Icons.share),
              tooltip: 'Share App',
              onPressed: () => shareAppInvite(ur),
            ),
            IconButton(
              icon: const Icon(Icons.account_circle),
              tooltip: 'My Profile',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EditProfileScreen(
                      userData: widget.userData, isUrdu: ur),
                ),
              ),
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
                  text: Tr.t(ur, 'My Orders & Chat', 'میرے آرڈرز اور چیٹ')),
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

  Widget _buildDailyStatusesBar(bool ur) {
    return StreamBuilder<QuerySnapshot>(
      stream:
          FirebaseFirestore.instance.collection('daily_statuses').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const SizedBox.shrink();
        }
        final statuses = snapshot.data!.docs;
        return Container(
          height: 108,
          padding: const EdgeInsets.only(top: 8, left: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                Tr.t(ur, 'Today\'s Special Statuses', 'آج کے خاص اسٹیٹس اور ڈیلز'),
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: statuses.length,
                  itemBuilder: (context, i) {
                    final st = statuses[i].data() as Map<String, dynamic>;
                    final imgB64 = st['imageBase64']?.toString() ?? '';
                    return GestureDetector(
                      onTap: () {
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(st['shopName'] ?? 'Daily Special'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (imgB64.isNotEmpty)
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.memory(
                                      base64Decode(imgB64),
                                      height: 220,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                const SizedBox(height: 10),
                                Text(
                                  st['caption'] ?? '',
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: Text(Tr.t(ur, 'Close', 'بند کریں')),
                              ),
                            ],
                          ),
                        );
                      },
                      child: Container(
                        width: 74,
                        margin: const EdgeInsets.only(right: 10),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: const Color(0xFFFF5722), width: 2.5),
                              ),
                              child: CircleAvatar(
                                radius: 24,
                                backgroundImage: imgB64.isNotEmpty
                                    ? MemoryImage(base64Decode(imgB64))
                                    : null,
                                child: imgB64.isEmpty
                                    ? const Icon(Icons.local_fire_department,
                                        color: Color(0xFFFF5722))
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              st['shopName'] ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildKitchensTab(bool ur) {
    return Column(
      children: [
        _buildDailyStatusesBar(ur),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        Tr.t(
                          ur,
                          'No active food points yet. Invite your favorite hotel!',
                          'ابھی کوئی فعال فوڈ پوائنٹ دستیاب نہیں ہے۔ اپنے پسندیدہ ہوٹل کو دعوت دیں!',
                        ),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        onPressed: () => shareAppInvite(ur),
                        icon: const Icon(Icons.share),
                        label: Text(
                            Tr.t(ur, 'Invite Food Point', 'فوڈ پوائنٹ کو بلائیں')),
                      ),
                    ],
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
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(12),
                      leading: buildUserAvatar(
                        seller,
                        radius: 28,
                        fallbackIcon: seller['sellerType'] == 'Home Chef'
                            ? Icons.home_work
                            : Icons.storefront,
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
                              '${seller['shopName']} (${seller['area']}) کا تازہ مینیو دیکھیں اور گھر بیٹھے آرڈر کریں! ابھی Apna Food Express ڈاؤن لوڈ کریں: $kAppShareLink');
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
                    if (ord['riderName']?.toString().isNotEmpty == true)
                      Text('Rider: ${ord['riderName']}'),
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
                                  width: 58,
                                  height: 58,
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
                          'shopArea': seller['area'] ?? '',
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
    final double wallet = (userData['walletBalance'] ?? 0).toDouble();
    final bool isOpen = userData['isOpen'] ?? true;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    EditProfileScreen(userData: userData, isUrdu: isUrdu),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                buildUserAvatar(userData, radius: 16),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    userData['shopName'] ?? 'Seller Panel',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.edit, size: 16),
              ],
            ),
          ),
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
                  text: Tr.t(isUrdu, 'Orders', 'آرڈرز')),
              Tab(
                  icon: const Icon(Icons.restaurant),
                  text: Tr.t(isUrdu, 'My Menu', 'میرا مینیو')),
              Tab(
                  icon: const Icon(Icons.local_fire_department),
                  text: Tr.t(isUrdu, 'Daily Status', 'ڈیلی اسٹیٹس')),
            ],
          ),
        ),
        drawer: buildAppDrawer(context, userData, isUrdu, onToggleLang),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              color: wallet >= 20 ? Colors.green.shade50 : Colors.red.shade50,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${Tr.t(isUrdu, 'Wallet:', 'والٹ بیلنس:')} Rs. ${wallet.toStringAsFixed(0)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      Text(
                        wallet >= 20
                            ? Tr.t(isUrdu, 'Shop Active & Live',
                                'دکان فعال اور لائیو ہے')
                            : Tr.t(isUrdu, 'Low Balance! Recharge to show shop',
                                'بیلنس کم ہے! دکان دکھانے کے لیے ریچارج کریں'),
                        style: TextStyle(
                            color: wallet >= 20
                                ? Colors.green.shade800
                                : Colors.red.shade800,
                            fontSize: 12,
                            fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => WalletRechargeScreen(
                              userData: userData, isUrdu: isUrdu),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_card, size: 18),
                    label: Text(Tr.t(isUrdu, 'Recharge', 'ریچارج')),
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildSellerOrders(context),
                  _buildSellerMenu(context),
                  _buildDailyStatusTab(context),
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
              final imgB64 = item['imageBase64']?.toString() ?? '';
              return Card(
                child: ListTile(
                  leading: imgB64.isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            base64Decode(imgB64),
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                          ),
                        )
                      : const Icon(Icons.fastfood, color: Color(0xFFFF5722)),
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
                    labelText: Tr.t(isUrdu, 'Dish Name *', 'ڈش کا نام *'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: Tr.t(isUrdu, 'Price (Rs.) *', 'قیمت (روپے) *'),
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
                if (base64Image.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(
                        base64Decode(base64Image),
                        height: 110,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: base64Image.isEmpty
                        ? Colors.orange.shade100
                        : Colors.green.shade100,
                    foregroundColor: Colors.black87,
                  ),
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
                  icon: const Icon(Icons.camera_alt),
                  label: Text(
                    base64Image.isEmpty
                        ? Tr.t(isUrdu, 'Select Real Food Photo (Required) *',
                            'کھانے کی اصل تصویر لگائیں (لازمی) *')
                        : Tr.t(isUrdu, 'Change Food Photo ✓',
                            'تصویر لگ گئی (تبدیل کریں) ✓'),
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
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF5722),
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty ||
                    priceCtrl.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(Tr.t(
                          isUrdu,
                          'Please enter dish name and price!',
                          'براہ کرم ڈش کا نام اور قیمت درج کریں!')),
                    ),
                  );
                  return;
                }
                if (base64Image.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: Colors.red,
                      content: Text(Tr.t(
                          isUrdu,
                          'Real food photo is mandatory! Please select a photo first.',
                          'کھانے کی اصل تصویر لگانا لازمی ہے! تصویر لگائے بغیر ڈش محفوظ نہیں ہوگی۔')),
                    ),
                  );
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
              child: Text(Tr.t(isUrdu, 'Save Dish', 'محفوظ کریں')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyStatusTab(BuildContext context) {
    final captionCtrl = TextEditingController();
    String statusImg = '';

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: StatefulBuilder(
                builder: (ctx, setSt) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Tr.t(isUrdu, 'Post Today\'s Special Offer / Status',
                          'آج کی خاص ڈیل یا تازہ کھانے کا اسٹیٹس لگائیں'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: captionCtrl,
                      decoration: InputDecoration(
                        labelText: Tr.t(
                            isUrdu,
                            'Offer Details (e.g. Fresh Chicken Biryani Rs. 250)',
                            'تفصیل لکھیں (مثلاً گرما گرم چکن بریانی صرف 250 روپے)'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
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
                              setSt(() => statusImg = base64Encode(bytes));
                            }
                          },
                          icon: const Icon(Icons.photo),
                          label: Text(statusImg.isEmpty
                              ? Tr.t(isUrdu, 'Pick Photo *', 'تصویر منتخب کریں *')
                              : Tr.t(isUrdu, 'Photo Ready ✓', 'تصویر تیار ✓')),
                        ),
                        const Spacer(),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFF5722),
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () async {
                            if (captionCtrl.text.trim().isEmpty ||
                                statusImg.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(Tr.t(
                                      isUrdu,
                                      'Both photo and offer text are required!',
                                      'اسٹیٹس لگانے کے لیے تصویر اور تفصیل دونوں ضروری ہیں!')),
                                ),
                              );
                              return;
                            }
                            await FirebaseFirestore.instance
                                .collection('daily_statuses')
                                .doc(userData['uid'])
                                .set({
                              'sellerId': userData['uid'],
                              'shopName':
                                  userData['shopName'] ?? userData['name'],
                              'caption': captionCtrl.text.trim(),
                              'imageBase64': statusImg,
                              'updatedAt': FieldValue.serverTimestamp(),
                            });
                            captionCtrl.clear();
                            setSt(() => statusImg = '');
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  backgroundColor: Colors.green,
                                  content: Text(Tr.t(
                                      isUrdu,
                                      'Daily Status Published!',
                                      'آپ کا ڈیلی اسٹیٹس لائیو ہو گیا ہے!')),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.send),
                          label: Text(Tr.t(isUrdu, 'Post Status', 'اسٹیٹس لگائیں')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== 3. DELIVERY RIDER DASHBOARD (FULL) ====================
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
    final double wallet = (userData['walletBalance'] ?? 0).toDouble();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    EditProfileScreen(userData: userData, isUrdu: isUrdu),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                buildUserAvatar(userData,
                    radius: 16, fallbackIcon: Icons.delivery_dining),
                const SizedBox(width: 8),
                Text(Tr.t(isUrdu, 'Rider Panel', 'رائیڈر پینل'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          bottom: TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(
                  icon: const Icon(Icons.delivery_dining),
                  text: Tr.t(isUrdu, 'Available Jobs', 'نئی ڈیلیوریز')),
              Tab(
                  icon: const Icon(Icons.route),
                  text: Tr.t(isUrdu, 'My Active Rides', 'میری ڈیلیوریز')),
            ],
          ),
        ),
        drawer: buildAppDrawer(context, userData, isUrdu, onToggleLang),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              color: Colors.blue.shade50,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${Tr.t(isUrdu, 'Rider Wallet:', 'رائیڈر بیلنس:')} Rs. ${wallet.toStringAsFixed(0)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => WalletRechargeScreen(
                            userData: userData, isUrdu: isUrdu),
                      ),
                    ),
                    icon: const Icon(Icons.add_card, size: 18),
                    label: Text(Tr.t(isUrdu, 'Recharge', 'ریچارج')),
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildAvailableJobs(context, wallet),
                  _buildMyActiveRides(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvailableJobs(BuildContext context, double wallet) {
    if (wallet < 15) {
      return Center(
        child: Text(Tr.t(
            isUrdu,
            'Low wallet balance (Rs. 15 required per delivery). Please recharge.',
            'بیلنس کم ہے (فی ڈیلیوری 15 روپے درکار ہیں)۔ براہ کرم ریچارج کریں۔')),
      );
    }
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('orders')
          .where('orderType', isEqualTo: 'Home Delivery')
          .where('status', isEqualTo: 'accepted')
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final jobs = snapshot.data!.docs;
        if (jobs.isEmpty) {
          return Center(
            child: Text(Tr.t(isUrdu, 'No new deliveries waiting right now.',
                'اس وقت کوئی نئی ڈیلیوری دستیاب نہیں ہے۔')),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: jobs.length,
          itemBuilder: (context, i) {
            final ord = jobs[i].data() as Map<String, dynamic>;
            final orderId = jobs[i].id;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pickup: ${ord['shopName']} (${ord['shopArea'] ?? ''})',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    Text(
                        '${Tr.t(isUrdu, 'Drop Landmark:', 'ڈیلیوری نشانی:')} ${ord['landmark']}'),
                    Text(
                        '${Tr.t(isUrdu, 'Collect Cash:', 'نقد وصولی:')} Rs. ${ord['totalPrice']}'),
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF5722),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        await FirebaseFirestore.instance
                            .collection('orders')
                            .doc(orderId)
                            .update({
                          'status': 'on_way',
                          'riderId': userData['uid'],
                          'riderName': userData['name'],
                          'riderPhone': userData['phone'] ?? '',
                        });
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(userData['uid'])
                            .update({
                          'walletBalance': FieldValue.increment(-15),
                        });
                      },
                      icon: const Icon(Icons.motorcycle),
                      label: Text(Tr.t(
                          isUrdu, 'Accept & Pick Delivery', 'ڈیلیوری اٹھائیں')),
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

  Widget _buildMyActiveRides(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('orders')
          .where('riderId', isEqualTo: userData['uid'])
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rides = snapshot.data!.docs;
        if (rides.isEmpty) {
          return Center(
            child: Text(Tr.t(isUrdu, 'No active rides yet.',
                'ابھی تک آپ نے کوئی ڈیلیوری نہیں اٹھائی۔')),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: rides.length,
          itemBuilder: (context, i) {
            final ord = rides[i].data() as Map<String, dynamic>;
            final orderId = rides[i].id;
            final status = ord['status'] ?? 'on_way';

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
                          '${ord['shopName']} -> ${ord['buyerName']}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        Chip(label: Text(status.toUpperCase())),
                      ],
                    ),
                    Text('Landmark: ${ord['landmark']}'),
                    Text('Cash to Collect: Rs. ${ord['totalPrice']}'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        if ((ord['buyerLat'] ?? 0) != 0)
                          OutlinedButton.icon(
                            onPressed: () async {
                              final url =
                                  'https://www.google.com/maps/search/?api=1&query=${ord['buyerLat']},${ord['buyerLng']}';
                              await launchUrl(Uri.parse(url),
                                  mode: LaunchMode.externalApplication);
                            },
                            icon: const Icon(Icons.map, size: 16),
                            label: Text(Tr.t(isUrdu, 'Map', 'نقشہ')),
                          ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await launchUrl(
                                Uri.parse('tel:${ord['buyerPhone']}'));
                          },
                          icon: const Icon(Icons.call, size: 16),
                          label: Text(Tr.t(isUrdu, 'Call Buyer', 'کسٹمر کال')),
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
                                      'Rider: ${userData['name']}',
                                  isUrdu: isUrdu,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.chat, size: 16),
                          label: Text(Tr.t(isUrdu, 'Chat', 'چیٹ')),
                        ),
                        if (status == 'on_way')
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () async {
                              await FirebaseFirestore.instance
                                  .collection('orders')
                                  .doc(orderId)
                                  .update({'status': 'delivered'});
                              await FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(ord['buyerId'])
                                  .update({
                                'completedOrders': FieldValue.increment(1),
                              });
                            },
                            child: Text(
                                Tr.t(isUrdu, 'Mark Delivered', 'ڈیلیور ہو گیا')),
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
        title: Text(Tr.t(widget.isUrdu, 'Order Inbox & Chat', 'آرڈر ان باکس چیٹ')),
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
                if (msgs.isEmpty) {
                  return Center(
                    child: Text(Tr.t(
                        widget.isUrdu,
                        'No messages yet. Say Salam!',
                        'ابھی کوئی پیغام نہیں۔ بات شروع کریں!')),
                  );
                }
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
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Auto-Pilot Admin Panel'),
          backgroundColor: Colors.deepPurple,
          bottom: const TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(icon: Icon(Icons.people), text: 'Users & Shops'),
              Tab(icon: Icon(Icons.sms), text: 'TID Recharges'),
            ],
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: verCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Live App Version (Update Alert)',
                        border: OutlineInputBorder(),
                        isDense: true,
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
              child: TabBarView(
                children: [
                  _buildUsersTab(),
                  _buildRechargeLogsTab(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUsersTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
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
            final blocked = u['isBlocked'] ?? false;

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: ListTile(
                leading: buildUserAvatar(u, radius: 22),
                title: Text(
                    '${u['shopName']?.toString().isNotEmpty == true ? u['shopName'] : u['name']} ($role)'),
                subtitle: Text(
                    'Phone: ${u['phone']} • Wallet: Rs. ${(u['walletBalance'] ?? 0).toStringAsFixed(0)}'),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    if (role != 'buyer')
                      IconButton(
                        icon: const Icon(Icons.add_circle, color: Colors.blue),
                        tooltip: '+500 Wallet',
                        onPressed: () => FirebaseFirestore.instance
                            .collection('users')
                            .doc(uid)
                            .update(
                                {'walletBalance': FieldValue.increment(500)}),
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
    );
  }

  Widget _buildRechargeLogsTab(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('recharge_requests')
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final reqs = snapshot.data!.docs;
        if (reqs.isEmpty) {
          return const Center(child: Text('No TID requests yet.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: reqs.length,
          itemBuilder: (context, i) {
            final r = reqs[i].data() as Map<String, dynamic>;
            final reqId = reqs[i].id;
            final status = r['status'] ?? 'pending';
            final double amt = (r['amount'] ?? 0).toDouble();

            return Card(
              child: ListTile(
                title: Text(
                    '${r['userName']} • Rs. ${amt.toStringAsFixed(0)} (${r['method']})'),
                subtitle: Text(
                    'TID: ${r['tid']} • Phone: ${r['userPhone']}\nStatus: ${status.toUpperCase()}'),
                isThreeLine: true,
                trailing: status == 'pending'
                    ? ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () async {
                          await FirebaseFirestore.instance
                              .collection('users')
                              .doc(r['userId'])
                              .update({
                            'walletBalance': FieldValue.increment(amt),
                          });
                          await FirebaseFirestore.instance
                              .collection('recharge_requests')
                              .doc(reqId)
                              .update({'status': 'admin_approved'});
                        },
                        child: const Text('Approve'),
                      )
                    : status != 'reversed'
                        ? TextButton(
                            onPressed: () async {
                              await FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(r['userId'])
                                  .update({
                                'walletBalance': FieldValue.increment(-amt),
                              });
                              await FirebaseFirestore.instance
                                  .collection('recharge_requests')
                                  .doc(reqId)
                                  .update({'status': 'reversed'});
                            },
                            child: const Text('Reverse',
                                style: TextStyle(color: Colors.red)),
                          )
                        : const Icon(Icons.block, color: Colors.red),
              ),
            );
          },
        );
      },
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
                        '• Fake orders, refusal after preparation, or invalid TID leads to automatic account suspension.\n'
                        '• GPS location is used strictly to deliver active orders accurately.',
                        '• Apna Food Express صارفین کو مقامی فوڈ پوائنٹس، ہوم شیف اور آزاد ڈیلیوری رائیڈرز سے جوڑتا ہے۔\n'
                        '• کھانے کے معیار اور اصل تصاویر کی ذمہ داری متعلقہ دکاندار یا ہوم شیف پر عائد ہوتی ہے۔\n'
                        '• جھوٹے آرڈر، تیاری کے بعد انکار یا جعلی TID درج کرنے پر اکاؤنٹ خودکار بلاک کر دیا جاتا ہے۔\n'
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
