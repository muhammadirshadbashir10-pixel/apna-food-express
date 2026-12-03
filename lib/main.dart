import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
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

const String kCurrentAppVersion = '1.0.0';
final FlutterLocalNotificationsPlugin kLocalNotifications = FlutterLocalNotificationsPlugin();
final GlobalKey<NavigatorState> kRootNavigatorKey = GlobalKey<NavigatorState>();

const List<String> kPakistanCities = [
  'Vehari',
  'Burewala',
  'Mailsi',
  'Multan',
  'Bahawalpur',
  'Jhang',
  'Mandi Bahauddin',
  'Lahore',
  'Islamabad',
  'Rawalpindi',
  'Karachi',
  'Faisalabad',
  'Sahiwal',
  'Khanewal',
  'Lodhran',
  'Bahawalnagar',
  'Rahim Yar Khan',
  'Dera Ghazi Khan',
  'Pakpattan',
  'Okara',
  'Kasur',
  'Sheikhupura',
  'Gujranwala',
  'Sialkot',
  'Gujrat',
  'Sargodha',
  'Jhelum',
  'Chiniot',
  'Toba Tek Singh',
  'Muzaffargarh',
  'Rajanpur',
  'Layyah',
  'Bhakkar',
  'Mianwali',
  'Attock',
  'Chakwal',
  'Hyderabad',
  'Sukkur',
  'Peshawar',
  'Mardan',
  'Abbottabad',
  'Quetta',
  'All Cities',
];

const List<String> kPopularAddas = [
  'Adda Baki Morr (اڈا بکی موڑ)',
  'Machhiwal (ماچھی وال)',
  'Chak No 10/WB (چک نمبر 10/WB)',
  'General Bus Stand Chowk',
  'College Chowk / Club Road',
  'Gaggo Mandi (گگو منڈی)',
  'Luddan (لڈن)',
  'Karampur (کرم پور)',
  'Tibba Sultanpur (ٹبہ سلطان پور)',
  'Main Bazaar / City Center',
];

const Map<String, Color> kChatWallpaperPresets = {
  'Classic Cream': Color(0xFFFFF8EE),
  'Pure White': Color(0xFFFFFFFF),
  'Mint Breeze': Color(0xFFE8F5E9),
  'Sky Soft': Color(0xFFE3F2FD),
  'Midnight Dark': Color(0xFF121212),
};

const Map<String, Color> kChatTickColorPresets = {
  'Sky Blue': Colors.blue,
  'Emerald Green': Colors.teal,
  'Royal Purple': Colors.purple,
  'Flame Orange': Colors.deepOrange,
};

bool containsBlockedExternalContact(String text) {
  final lower = text.toLowerCase();
  if (lower.contains('whatsapp') || lower.contains('wa.me') || lower.contains('telegram')) {
    return true;
  }
  final digitsOnly = text.replaceAll(RegExp(r'[^0-9]'), '');
  if (digitsOnly.length >= 7) {
    return true;
  }
  if (RegExp(r'(\+92|0092|03\d{2})').hasMatch(lower)) {
    return true;
  }
  return false;
}

String formatTimestampReadable(dynamic ts) {
  if (ts == null) return 'ابھی / Just now';
  DateTime? dt;
  if (ts is Timestamp) {
    dt = ts.toDate();
  } else if (ts is DateTime) {
    dt = ts;
  }
  if (dt == null) return '';
  final int h24 = dt.hour;
  final String ampm = h24 >= 12 ? 'PM' : 'AM';
  final int h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  final String min = dt.minute.toString().padLeft(2, '0');
  return '${dt.day}/${dt.month}/${dt.year} • $h12:$min $ampm';
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
}

Future<void> _initSystemNotifications() async {
  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  const initSettings = InitializationSettings(android: androidInit);
  await kLocalNotifications.initialize(initSettings);

  final androidPlugin = kLocalNotifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await androidPlugin?.requestNotificationsPermission();
}

Future<void> showSystemBarNotification(String title, String body) async {
  try {
    const androidDetails = AndroidNotificationDetails(
      'apna_food_alerts_v1',
      'Apna Food Express Alerts',
      channelDescription: 'Live Orders, Messages & Admin Broadcasts',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );
    const details = NotificationDetails(android: androidDetails);
    await kLocalNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      details,
    );
  } catch (_) {}
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? startupError;

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };

  try {
    await _initSystemNotifications();
    await Firebase.initializeApp().timeout(const Duration(seconds: 12));
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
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
    final state = context.watch<AppState>();
    return MaterialApp(
      navigatorKey: kRootNavigatorKey,
      title: 'Apna Food Express',
      debugShowCheckedModeBanner: false,
      themeMode: state.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF5722),
          primary: const Color(0xFFFF5722),
          secondary: const Color(0xFFFFC107),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0E0E10),
        cardColor: const Color(0xFF1A1A1E),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF5722),
          primary: const Color(0xFFFF5722),
          secondary: const Color(0xFFFFC107),
          brightness: Brightness.dark,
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
              Text(state.currentStartupError!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => state.clearStartupErrorAndContinue(),
                child: Text(state.tr('پھر بھی آگے بڑھیں', 'Continue Anyway')),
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
    if (state.forceUpdateRequired && state.latestAppVersion != kCurrentAppVersion) {
      return const AppUpdateNoticeScreen();
    }
    if (!state.seenOnboarding) {
      return const OnboardingScreen();
    }
    if (state.userRole == null) {
      return const LoginScreen();
    }
    if (state.deviceLocked || state.fakeOrderStrikes >= 5 || state.isSuspended) {
      return const SecurityLockScreen();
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

class CartItem {
  final String dealId;
  final JsonMap deal;
  final String variantLabel;
  final int unitPrice;
  int qty;

  CartItem({
    required this.dealId,
    required this.deal,
    required this.variantLabel,
    required this.unitPrice,
    this.qty = 1,
  });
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

  bool isUrdu = true;
  bool isDarkMode = false;
  String chatWallpaperKey = 'Classic Cream';
  String chatTickColorKey = 'Sky Blue';
  String tr(String ur, String en) => isUrdu ? ur : en;

  bool isLoading = true;
  bool seenOnboarding = false;
  String? userRole;
  String userId = '';
  String userName = '';
  String userGender = 'Male';
  String userEmail = '';
  bool emailVerified = false;
  String userPhone = '';
  String userCity = 'Vehari';
  String savedCustomerAddress = '';
  String customerDpBase64 = '';
  int loyaltyPoints = 0;

  String deviceId = '';
  String fcmToken = '';
  bool deviceLocked = false;
  bool isSuspended = false;
  int fakeOrderStrikes = 0;
  final Set<String> suspendedShopIds = {};

  String searchQuery = '';
  String selectedCategory = 'All';
  int maxBudgetFilter = 0;
  String? filterShopId;
  List<String> followedShops = [];
  List<String> savedDealIds = [];
  List<String> likedDealIds = [];
  final List<CartItem> cart = [];

  String? liveTopAlertTitle;
  String? liveTopAlertBody;
  final Set<String> _alertedNotifIds = {};
  bool _initialNotifLoaded = false;

  String adminSecretPin = '7860';
  String bannerText = '🔥 خوش آمدید! وہاڑی، بورے والا، بہاولپور، جھنگ اور پورے پاکستان کی بہترین ڈیلز';
  String adminJazzCashNo = '03193486810';
  String adminEasyPaisaNo = '03238829810';
  String adminBankDetails = 'Meezan Bank - Muhammad Irshad';
  double riderCommissionPerOrder = 20.0;
  double sellerCommissionPercent = 5.0;
  double defaultFreeTrialBalance = 500.0;
  int pointsPerCompletedOrder = 15;
  double totalAdminCommissionEarned = 0.0;
  String latestAppVersion = '1.0.0';
  bool forceUpdateRequired = false;
  String updateNoteText = 'نیا ورژن دستیاب ہے! بہتر رفتار اور نئے فیچرز کے لیے ایپ اپ ڈیٹ کریں۔';
  Map<String, int> promoCodes = {'APNA50': 50, 'VIP100': 100};

  double sellerWalletBalance = 500.0;
  bool sellerBusyMode = false;
  bool sellerVerifiedBadge = false;
  String shopOpenTime = '10:00 AM';
  String shopCloseTime = '11:30 PM';
  int minOrderAmount = 250;
  double deliveryRangeKm = 8.0;
  String shopBio = 'تازہ اور معیاری پاکستانی کھانے، فاسٹ فوڈ اور فیملی ڈیلز!';
  String shopAddaHub = 'Adda Baki Morr (اڈا بکی موڑ)';
  String shopBazaarStreet = 'مین بازار، وہاڑی';
  String shopLandmark = 'نزد جنرل بس اسٹینڈ';
  String shopMapLink = '';
  String sellerJazzCashNo = '';
  String sellerEasyPaisaNo = '';
  String sellerBankDetails = '';
  String shopLogoBase64 = '';
  String shopCoverBase64 = '';

  bool riderOnline = true;
  double riderWalletBalance = 500.0;

  StreamSubscription? _configSub;
  StreamSubscription? _userSub;
  StreamSubscription? _notifAlertSub;
  StreamSubscription? _suspendedSellersSub;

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
      isUrdu = prefs.getBool('isUrdu') ?? true;
      isDarkMode = prefs.getBool('isDarkMode') ?? false;
      chatWallpaperKey = prefs.getString('chatWallpaperKey') ?? 'Classic Cream';
      chatTickColorKey = prefs.getString('chatTickColorKey') ?? 'Sky Blue';
      seenOnboarding = prefs.getBool('seenOnboarding') ?? false;
      userRole = prefs.getString('userRole');
      userId = prefs.getString('userId') ?? '';
      userName = prefs.getString('userName') ?? '';
      userGender = prefs.getString('userGender') ?? 'Male';
      userEmail = prefs.getString('userEmail') ?? '';
      emailVerified = prefs.getBool('emailVerified') ?? false;
      userPhone = prefs.getString('userPhone') ?? '';
      userCity = prefs.getString('userCity') ?? 'Vehari';
      savedCustomerAddress = prefs.getString('savedCustomerAddress') ?? '';
      customerDpBase64 = prefs.getString('customerDpBase64') ?? '';
      loyaltyPoints = prefs.getInt('loyaltyPoints') ?? 0;

      deviceId = prefs.getString('deviceId') ?? 'DEV-${Random().nextInt(900000) + 100000}';
      deviceLocked = prefs.getBool('deviceLocked') ?? false;
      fakeOrderStrikes = prefs.getInt('fakeOrderStrikes') ?? 0;

      sellerWalletBalance = prefs.getDouble('sellerWalletBalance') ?? 500.0;
      riderWalletBalance = prefs.getDouble('riderWalletBalance') ?? 500.0;
      riderOnline = prefs.getBool('riderOnline') ?? true;
      followedShops = prefs.getStringList('followedShops') ?? [];
      savedDealIds = prefs.getStringList('savedDealIds') ?? [];
      likedDealIds = prefs.getStringList('likedDealIds') ?? [];

      sellerBusyMode = prefs.getBool('sellerBusyMode') ?? false;
      shopOpenTime = prefs.getString('shopOpenTime') ?? '10:00 AM';
      shopCloseTime = prefs.getString('shopCloseTime') ?? '11:30 PM';
      minOrderAmount = prefs.getInt('minOrderAmount') ?? 250;
      deliveryRangeKm = prefs.getDouble('deliveryRangeKm') ?? 8.0;
      shopBio = prefs.getString('shopBio') ?? shopBio;
      shopAddaHub = prefs.getString('shopAddaHub') ?? shopAddaHub;
      shopBazaarStreet = prefs.getString('shopBazaarStreet') ?? shopBazaarStreet;
      shopLandmark = prefs.getString('shopLandmark') ?? shopLandmark;
      shopMapLink = prefs.getString('shopMapLink') ?? '';
      sellerJazzCashNo = prefs.getString('sellerJazzCashNo') ?? '';
      sellerEasyPaisaNo = prefs.getString('sellerEasyPaisaNo') ?? '';
      sellerBankDetails = prefs.getString('sellerBankDetails') ?? '';
      shopLogoBase64 = prefs.getString('shopLogoBase64') ?? '';
      shopCoverBase64 = prefs.getString('shopCoverBase64') ?? '';

      await prefs.setString('deviceId', deviceId);
      await _setupPushMessaging();
      _listenToAdminConfig();
      _listenToSuspendedSellers();
      if (userId.isNotEmpty) {
        _listenToCurrentUserDoc(userId);
        _listenForLiveAlerts(userId);
      }
    } catch (e) {
      _activeError = (_activeError == null) ? 'Init Error: $e' : '$_activeError\nInit Error: $e';
    }
    isLoading = false;
    notifyListeners();
  }

  void _listenToSuspendedSellers() {
    final db = _safeDb;
    if (db == null) return;
    _suspendedSellersSub?.cancel();
    _suspendedSellersSub = db
        .collection('users')
        .where('role', isEqualTo: 'seller')
        .where('isSuspended', isEqualTo: true)
        .snapshots()
        .listen(
      (snap) {
        suspendedShopIds
          ..clear()
          ..addAll(snap.docs.map((d) => d.id));
        notifyListeners();
      },
      onError: (_) {},
    );
  }

  Future<void> toggleDarkMode(bool dark) async {
    isDarkMode = dark;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isDarkMode', isDarkMode);
    notifyListeners();
  }

  Future<void> updateChatStyle(String wallpaperKey, String tickColorKey) async {
    chatWallpaperKey = wallpaperKey;
    chatTickColorKey = tickColorKey;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('chatWallpaperKey', chatWallpaperKey);
    await prefs.setString('chatTickColorKey', chatTickColorKey);
    notifyListeners();
  }Future<void> _setupPushMessaging() async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        fcmToken = token;
        final db = _safeDb;
        if (db != null && userId.isNotEmpty) {
          await db.collection('users').doc(userId).set({'fcmToken': token}, SetOptions(merge: true));
        }
      }
      FirebaseMessaging.onMessage.listen((RemoteMessage msg) {
        if (msg.notification != null) {
          final t = msg.notification!.title ?? 'Apna Food Express';
          final b = msg.notification!.body ?? '';
          triggerTopAlert(t, b);
          showSystemBarNotification(t, b);
        }
      });
    } catch (_) {}
  }

  void triggerTopAlert(String title, String body) {
    liveTopAlertTitle = title;
    liveTopAlertBody = body;
    SystemSound.play(SystemSoundType.alert);
    notifyListeners();
    Future.delayed(const Duration(seconds: 6), () {
      if (liveTopAlertTitle == title) {
        liveTopAlertTitle = null;
        liveTopAlertBody = null;
        notifyListeners();
      }
    });
  }

  void dismissTopAlert() {
    liveTopAlertTitle = null;
    liveTopAlertBody = null;
    notifyListeners();
  }

  void _listenForLiveAlerts(String uid) {
    final db = _safeDb;
    if (db == null || uid.isEmpty) return;
    _notifAlertSub?.cancel();
    _initialNotifLoaded = false;
    _alertedNotifIds.clear();

    _notifAlertSub = db
        .collection('notifications')
        .where('toUserId', whereIn: [uid, 'ALL_USERS'])
        .snapshots()
        .listen(
      (snap) {
        for (final doc in snap.docs) {
          final d = doc.data();
          final bool unread = d['isRead'] != true;
          if (!_initialNotifLoaded) {
            _alertedNotifIds.add(doc.id);
          } else if (unread && !_alertedNotifIds.contains(doc.id)) {
            _alertedNotifIds.add(doc.id);
            final title = (d['title'] ?? '🔔 نیا الرٹ').toString();
            final body = (d['body'] ?? '').toString();
            triggerTopAlert(title, body);
            showSystemBarNotification(title, body);
          }
        }
        _initialNotifLoaded = true;
      },
      onError: (_) {},
    );
  }

  Future<void> markNotificationRead(String notifId) async {
    final db = _safeDb;
    if (db == null || notifId.isEmpty) return;
    try {
      await db.collection('notifications').doc(notifId).update({
        'isRead': true,
        'seenAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  Future<void> toggleLanguage(bool urduSelected) async {
    isUrdu = urduSelected;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isUrdu', isUrdu);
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
            adminSecretPin = (d['adminPin'] ?? '7860').toString();
            bannerText = (d['bannerText'] ?? bannerText).toString();
            adminJazzCashNo = (d['jazzCashNo'] ?? adminJazzCashNo).toString();
            adminEasyPaisaNo = (d['easyPaisaNo'] ?? adminEasyPaisaNo).toString();
            adminBankDetails = (d['bankDetails'] ?? adminBankDetails).toString();
            riderCommissionPerOrder = ((d['riderCommissionPerOrder'] ?? 20.0) as num).toDouble();
            sellerCommissionPercent = ((d['sellerCommissionPercent'] ?? 5.0) as num).toDouble();
            defaultFreeTrialBalance = ((d['defaultFreeTrialBalance'] ?? 500.0) as num).toDouble();
            pointsPerCompletedOrder = ((d['pointsPerOrder'] ?? 15) as num).toInt();
            totalAdminCommissionEarned = ((d['totalAdminCommissionEarned'] ?? 0.0) as num).toDouble();
            latestAppVersion = (d['latestAppVersion'] ?? '1.0.0').toString();
            forceUpdateRequired = d['forceUpdateRequired'] == true;
            updateNoteText = (d['updateNoteText'] ?? updateNoteText).toString();
            if (d['promoCodes'] is Map) {
              final rawMap = Map<String, dynamic>.from(d['promoCodes']);
              promoCodes = rawMap.map((k, v) => MapEntry(k, (v as num).toInt()));
            }
            notifyListeners();
          }
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  void _listenToCurrentUserDoc(String uid) {
    final db = _safeDb;
    if (db == null || uid.isEmpty) return;
    _userSub?.cancel();
    _userSub = db.collection('users').doc(uid).snapshots().listen(
      (doc) async {
        if (doc.exists && doc.data() != null) {
          final u = doc.data()!;
          isSuspended = u['isSuspended'] == true;
          sellerVerifiedBadge = u['isVerifiedBadge'] == true;
          if (u['loyaltyPoints'] != null) {
            loyaltyPoints = ((u['loyaltyPoints']) as num).toInt();
          }
          if (u['walletBalance'] != null) {
            final w = (u['walletBalance'] as num).toDouble();
            if (userRole == 'seller') sellerWalletBalance = w;
            if (userRole == 'rider') riderWalletBalance = w;
          }
          if (u['shopLogoBase64'] != null) shopLogoBase64 = u['shopLogoBase64'];
          if (u['shopCoverBase64'] != null) shopCoverBase64 = u['shopCoverBase64'];
          if (u['customerDpBase64'] != null) customerDpBase64 = u['customerDpBase64'];
          if (u['savedAddress'] != null) savedCustomerAddress = u['savedAddress'];
          if (u['shopAddaHub'] != null) shopAddaHub = u['shopAddaHub'];
          if (u['shopBazaarStreet'] != null) shopBazaarStreet = u['shopBazaarStreet'];
          if (u['shopLandmark'] != null) shopLandmark = u['shopLandmark'];
          if (u['shopMapLink'] != null) shopMapLink = u['shopMapLink'];
          if (u['sellerJazzCashNo'] != null) sellerJazzCashNo = u['sellerJazzCashNo'];
          if (u['sellerEasyPaisaNo'] != null) sellerEasyPaisaNo = u['sellerEasyPaisaNo'];
          if (u['sellerBankDetails'] != null) sellerBankDetails = u['sellerBankDetails'];
          notifyListeners();
        }
      },
      onError: (_) {},
    );
  }

  @override
  void dispose() {
    _configSub?.cancel();
    _userSub?.cancel();
    _notifAlertSub?.cancel();
    _suspendedSellersSub?.cancel();
    super.dispose();
  }

  Future<void> completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('seenOnboarding', true);
    seenOnboarding = true;
    notifyListeners();
  }

  Future<String?> registerOrLoginAccount({
    required bool isNewRegistration,
    required String role,
    required String name,
    required String gender,
    required String email,
    required String password,
    required String phone,
    required String city,
  }) async {
    final db = _safeDb;
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final String uid = '${role}_$cleanPhone';
    final String cleanEmail = email.trim().toLowerCase();

    if (db != null) {
      try {
        final docRef = db.collection('users').doc(uid);
        final snap = await docRef.get();

        if (!isNewRegistration) {
          if (!snap.exists || snap.data() == null) {
            return tr('یہ اکاؤنٹ رجسٹرڈ نہیں ہے، پہلے نیا اکاؤنٹ بنائیں!', 'Account not found! Please register first.');
          }
          final data = snap.data()!;
          if (data['isSuspended'] == true) {
            return tr('آپ کا اکاؤنٹ ایڈمن کی طرف سے معطل کر دیا گیا ہے۔', 'Your account is suspended by Admin.');
          }
          final savedPass = (data['password'] ?? '').toString();
          final savedEmail = (data['email'] ?? '').toString().toLowerCase();
          if (savedPass.isNotEmpty && savedPass != password.trim()) {
            return tr('پاس ورڈ غلط ہے، درست پاس ورڈ درج کریں!', 'Incorrect password!');
          }
          if (cleanEmail.isNotEmpty && savedEmail.isNotEmpty && savedEmail != cleanEmail) {
            return tr('یہ Gmail اس نمبر کے ساتھ رجسٹرڈ نہیں ہے۔', 'Gmail does not match this phone number.');
          }
          userName = (data['name'] ?? name).toString();
          userGender = (data['gender'] ?? 'Male').toString();
          userEmail = savedEmail.isNotEmpty ? savedEmail : cleanEmail;
          userCity = (data['city'] ?? city).toString();
          savedCustomerAddress = (data['savedAddress'] ?? '').toString();
          customerDpBase64 = (data['customerDpBase64'] ?? '').toString();
          loyaltyPoints = ((data['loyaltyPoints'] ?? 0) as num).toInt();
          emailVerified = data['emailVerified'] == true;
          final w = ((data['walletBalance'] ?? defaultFreeTrialBalance) as num).toDouble();
          if (role == 'seller') sellerWalletBalance = w;
          if (role == 'rider') riderWalletBalance = w;
          if (fcmToken.isNotEmpty) {
            await docRef.set({'fcmToken': fcmToken}, SetOptions(merge: true));
          }
        } else {
          if (snap.exists && snap.data() != null) {
            return tr('یہ نمبر پہلے سے رجسٹرڈ ہے! اوپر "Login" ٹیب سے لاگ ان کریں۔', 'Already registered! Switch to Login tab.');
          }
          userName = name.trim();
          userGender = gender;
          userEmail = cleanEmail;
          userCity = city;
          emailVerified = true;
          loyaltyPoints = 20;
          sellerWalletBalance = role == 'seller' ? defaultFreeTrialBalance : 0.0;
          riderWalletBalance = role == 'rider' ? defaultFreeTrialBalance : 0.0;
          sellerJazzCashNo = '';
          sellerEasyPaisaNo = '';
          sellerBankDetails = '';

          await docRef.set({
            'userId': uid,
            'role': role,
            'name': userName,
            'gender': gender,
            'email': userEmail,
            'password': password.trim(),
            'phone': cleanPhone,
            'city': userCity,
            'savedAddress': '',
            'customerDpBase64': '',
            'loyaltyPoints': 20,
            'emailVerified': true,
            'isSuspended': false,
            'isVerifiedBadge': false,
            'followersCount': 0,
            'walletBalance': role == 'customer' ? 0.0 : defaultFreeTrialBalance,
            'shopBio': shopBio,
            'shopAddaHub': shopAddaHub,
            'shopBazaarStreet': shopBazaarStreet,
            'shopLandmark': shopLandmark,
            'shopMapLink': '',
            'sellerJazzCashNo': '',
            'sellerEasyPaisaNo': '',
            'sellerBankDetails': '',
            'openTime': shopOpenTime,
            'closeTime': shopCloseTime,
            'deviceId': deviceId,
            'fcmToken': fcmToken,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      } catch (e) {
        return 'Server Error: $e';
      }
    } else {
      userName = name.trim().isEmpty ? 'User $cleanPhone' : name.trim();
      userGender = gender;
      userEmail = cleanEmail;
      userCity = city;
      emailVerified = true;
    }

    final prefs = await SharedPreferences.getInstance();
    userRole = role;
    userId = uid;
    userPhone = cleanPhone;

    await prefs.setString('userRole', role);
    await prefs.setString('userId', userId);
    await prefs.setString('userName', userName);
    await prefs.setString('userGender', userGender);
    await prefs.setString('userEmail', userEmail);
    await prefs.setBool('emailVerified', emailVerified);
    await prefs.setString('userPhone', userPhone);
    await prefs.setString('userCity', userCity);
    await prefs.setString('savedCustomerAddress', savedCustomerAddress);
    await prefs.setString('customerDpBase64', customerDpBase64);
    await prefs.setInt('loyaltyPoints', loyaltyPoints);
    await prefs.setDouble('sellerWalletBalance', sellerWalletBalance);
    await prefs.setDouble('riderWalletBalance', riderWalletBalance);

    _listenToCurrentUserDoc(userId);
    _listenForLiveAlerts(userId);
    notifyListeners();
    return null;
  }

  Future<void> updateCustomerProfile({
    required String name,
    required String gender,
    required String city,
    required String address,
    String? newDpB64,
  }) async {
    userName = name.trim().isEmpty ? userName : name.trim();
    userGender = gender;
    userCity = city;
    savedCustomerAddress = address.trim();
    if (newDpB64 != null) customerDpBase64 = newDpB64;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('userName', userName);
    await prefs.setString('userGender', userGender);
    await prefs.setString('userCity', userCity);
    await prefs.setString('savedCustomerAddress', savedCustomerAddress);
    await prefs.setString('customerDpBase64', customerDpBase64);

    final db = _safeDb;
    if (db != null && userId.isNotEmpty) {
      await db.collection('users').doc(userId).set({
        'name': userName,
        'gender': userGender,
        'city': userCity,
        'savedAddress': savedCustomerAddress,
        'customerDpBase64': customerDpBase64,
      }, SetOptions(merge: true));
    }
    notifyListeners();
  }

  Future<void> logout() async {
    _userSub?.cancel();
    _notifAlertSub?.cancel();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('userRole');
    userRole = null;
    filterShopId = null;
    cart.clear();
    notifyListeners();
  }

  Future<void> deleteMyAccount() async {
    final db = _safeDb;
    if (db != null && userId.isNotEmpty) {
      try {
        await db.collection('users').doc(userId).delete();
        final deals = await db.collection('deals').where('shopId', isEqualTo: userId).get();
        for (final d in deals.docs) {
          await d.reference.delete();
        }
      } catch (_) {}
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    userRole = null;
    seenOnboarding = false;
    cart.clear();
    followedShops.clear();
    savedDealIds.clear();
    notifyListeners();
  }

  Future<void> addFakeOrderStrike() async {
    fakeOrderStrikes++;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('fakeOrderStrikes', fakeOrderStrikes);
    if (fakeOrderStrikes >= 5) {
      deviceLocked = true;
      await prefs.setBool('deviceLocked', true);
    }
    notifyListeners();
  }

  Future<void> unlockDeviceByAdmin() async {
    fakeOrderStrikes = 0;
    deviceLocked = false;
    isSuspended = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('fakeOrderStrikes', 0);
    await prefs.setBool('deviceLocked', false);
    notifyListeners();
  }

  void setSearchQuery(String q) {
    searchQuery = q;
    notifyListeners();
  }

  void setCategory(String cat) {
    selectedCategory = cat;
    notifyListeners();
  }

  void setBudgetFilter(int budget) {
    maxBudgetFilter = budget;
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

  bool isFollowing(String shopId) => followedShops.contains(shopId);

  Future<void> toggleFollow(String shopId) async {
    if (shopId.isEmpty) return;
    final db = _safeDb;
    final bool already = followedShops.contains(shopId);
    if (already) {
      followedShops.remove(shopId);
    } else {
      followedShops.add(shopId);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('followedShops', followedShops);
    if (db != null) {
      try {
        await db.collection('users').doc(shopId).set({
          'followersCount': FieldValue.increment(already ? -1 : 1),
        }, SetOptions(merge: true));
        if (!already && userId.isNotEmpty) {
          await pushNotification(shopId, '❤️ نیا فالور!', '$userName نے آپ کے فوڈ پوائنٹ کو فالو کر لیا ہے۔');
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  bool isSaved(String dealId) => savedDealIds.contains(dealId);

  Future<void> toggleSaveDeal(String dealId) async {
    if (savedDealIds.contains(dealId)) {
      savedDealIds.remove(dealId);
    } else {
      savedDealIds.add(dealId);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('savedDealIds', savedDealIds);
    notifyListeners();
  }

  bool isLiked(String dealId) => likedDealIds.contains(dealId);

  Future<void> toggleLikeDeal(String dealId) async {
    final db = _safeDb;
    final bool already = likedDealIds.contains(dealId);
    if (already) {
      likedDealIds.remove(dealId);
    } else {
      likedDealIds.add(dealId);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('likedDealIds', likedDealIds);
    if (db != null) {
      try {
        await db.collection('deals').doc(dealId).update({
          'likes': FieldValue.increment(already ? -1 : 1),
        });
      } catch (_) {}
    }
    notifyListeners();
  }

  String addToCart(String dealId, JsonMap deal, {String variantLabel = 'Standard', int? customPrice}) {
    if (deal['inStock'] == false) {
      return tr('⚠️ یہ ڈش ابھی آؤٹ آف اسٹاک (Sold Out) ہے۔', '⚠️ This dish is currently Sold Out.');
    }
    if (deal['isBusy'] == true) {
      return tr('⚠️ یہ فوڈ پوائنٹ ابھی مصروف (Busy) ہے۔', '⚠️ This food point is currently Busy.');
    }
    final newShopId = (deal['shopId'] ?? '').toString();
    if (cart.isNotEmpty) {
      final currentShopId = (cart.first.deal['shopId'] ?? '').toString();
      if (currentShopId != newShopId) {
        return tr('ایک وقت میں صرف ایک ہی دکان کے آئٹمز کارٹ میں شامل ہو سکتے ہیں!', 'Only items from one shop can be added at a time!');
      }
    }
    final int price = customPrice ?? ((deal['price'] ?? 0) as num).toInt();
    final existingIdx = cart.indexWhere((c) => c.dealId == dealId && c.variantLabel == variantLabel);
    if (existingIdx >= 0) {
      cart[existingIdx].qty++;
    } else {
      cart.add(CartItem(dealId: dealId, deal: deal, variantLabel: variantLabel, unitPrice: price, qty: 1));
    }
    notifyListeners();
    return tr('✅ آئٹم کارٹ میں شامل ہو گیا!', '✅ Item added to cart!');
  }

  void updateCartQty(int index, int delta) {
    if (index < 0 || index >= cart.length) return;
    cart[index].qty += delta;
    if (cart[index].qty <= 0) {
      cart.removeAt(index);
    }
    notifyListeners();
  }

  void clearCart() {
    cart.clear();
    notifyListeners();
  }

  Future<void> rateDealAndRider(String dealId, String orderId, double newRating, String reviewText) async {
    final db = _safeDb;
    if (db == null) return;
    if (dealId.isNotEmpty) {
      final ref = db.collection('deals').doc(dealId);
      final snap = await ref.get();
      if (snap.exists && snap.data() != null) {
        final d = snap.data()!;
        final double oldRating = ((d['rating'] ?? 4.8) as num).toDouble();
        final int count = ((d['ratingCount'] ?? 1) as num).toInt();
        final double updated = ((oldRating * count) + newRating) / (count + 1);
        await ref.update({
          'rating': double.parse(updated.toStringAsFixed(1)),
          'ratingCount': count + 1,
        });
        if (reviewText.trim().isNotEmpty) {
          await ref.collection('comments').add({
            'userName': userName,
            'text': '⭐ ${newRating.toStringAsFixed(1)}: ${reviewText.trim()}',
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      }
    }
    if (orderId.isNotEmpty) {
      await db.collection('orders').doc(orderId).update({'isRated': true, 'orderRating': newRating});
    }
  }

  Future<void> addComment(String docId, String text) async {
    final db = _safeDb;
    if (db == null || text.trim().isEmpty) return;
    await db.collection('deals').doc(docId).collection('comments').add({
      'userName': userName,
      'userId': userId,
      'text': text.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> reportContent(String targetType, String targetId, String reason, {String? imageB64}) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('reports').add({
      'reportedBy': userId,
      'reporterName': userName,
      'targetType': targetType,
      'targetId': targetId,
      'reason': reason,
      'imageBase64': imageB64 ?? '',
      'status': 'Open',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> pushNotification(String toUserId, String title, String body) async {
    final db = _safeDb;
    if (db == null || toUserId.isEmpty) return;
    await db.collection('notifications').add({
      'toUserId': toUserId,
      'title': title,
      'body': body,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> sendDirectMessageToUser({
    required String targetUid,
    required String title,
    required String message,
  }) async {
    if (targetUid.trim().isEmpty || message.trim().isEmpty) return;
    await pushNotification(
      targetUid.trim(),
      title.trim().isEmpty ? '⚠️ ایڈمن کی طرف سے اہم پیغام' : title.trim(),
      message.trim(),
    );
  }

  Future<void> updateFullSellerProfile({
    required bool busy,
    required String openTime,
    required String closeTime,
    required int minOrder,
    required double rangeKm,
    required String bio,
    required String addaHub,
    required String bazaarStreet,
    required String landmark,
    required String mapLink,
    required String ownJazzCash,
    required String ownEasyPaisa,
    required String ownBankDetails,
    String? newLogoB64,
    String? newCoverB64,
  }) async {
    sellerBusyMode = busy;
    shopOpenTime = openTime;
    shopCloseTime = closeTime;
    minOrderAmount = minOrder;
    deliveryRangeKm = rangeKm;
    shopBio = bio;
    shopAddaHub = addaHub;
    shopBazaarStreet = bazaarStreet;
    shopLandmark = landmark;
    shopMapLink = mapLink;
    sellerJazzCashNo = ownJazzCash;
    sellerEasyPaisaNo = ownEasyPaisa;
    sellerBankDetails = ownBankDetails;
    if (newLogoB64 != null) shopLogoBase64 = newLogoB64;
    if (newCoverB64 != null) shopCoverBase64 = newCoverB64;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sellerBusyMode', busy);
    await prefs.setString('shopOpenTime', openTime);
    await prefs.setString('shopCloseTime', closeTime);
    await prefs.setInt('minOrderAmount', minOrder);
    await prefs.setDouble('deliveryRangeKm', rangeKm);
    await prefs.setString('shopBio', bio);
    await prefs.setString('shopAddaHub', addaHub);
    await prefs.setString('shopBazaarStreet', bazaarStreet);
    await prefs.setString('shopLandmark', landmark);
    await prefs.setString('shopMapLink', mapLink);
    await prefs.setString('sellerJazzCashNo', ownJazzCash);
    await prefs.setString('sellerEasyPaisaNo', ownEasyPaisa);
    await prefs.setString('sellerBankDetails', ownBankDetails);
    await prefs.setString('shopLogoBase64', shopLogoBase64);
    await prefs.setString('shopCoverBase64', shopCoverBase64);

    final db = _safeDb;
    if (db != null && userId.isNotEmpty) {
      await db.collection('users').doc(userId).set({
        'shopBio': bio,
        'shopAddaHub': addaHub,
        'shopBazaarStreet': bazaarStreet,
        'shopLandmark': landmark,
        'shopMapLink': mapLink,
        'sellerJazzCashNo': ownJazzCash,
        'sellerEasyPaisaNo': ownEasyPaisa,
        'sellerBankDetails': ownBankDetails,
        'openTime': openTime,
        'closeTime': closeTime,
        'shopLogoBase64': shopLogoBase64,
        'shopCoverBase64': shopCoverBase64,
      }, SetOptions(merge: true));
    }
    notifyListeners();
  }

  Future<void> saveDeal({
    String? docId,
    required String title,
    required String desc,
    required int price,
    required int originalPrice,
    required int delivery,
    required String category,
    required List<String> imagesBase64,
    List<JsonMap> variants = const [],
    bool isPinned = false,
    bool inStock = true,
    bool isLimitedOffer = false,
  }) async {
    final db = _safeDb;
    if (db == null) return;
    final data = <String, dynamic>{
      'title': title,
      'desc': desc,
      'price': price,
      'originalPrice': originalPrice > price ? originalPrice : price,
      'delivery': delivery,
      'category': category,
      'city': userCity,
      'shopId': userId,
      'shopName': userName,
      'shopLogoBase64': shopLogoBase64,
      'shopAddaHub': shopAddaHub,
      'shopBazaarStreet': shopBazaarStreet,
      'shopLandmark': shopLandmark,
      'shopMapLink': shopMapLink,
      'sellerJazzCashNo': sellerJazzCashNo,
      'sellerEasyPaisaNo': sellerEasyPaisaNo,
      'sellerBankDetails': sellerBankDetails,
      'isVerifiedBadge': sellerVerifiedBadge,
      'imagesBase64': imagesBase64,
      'imageBase64': imagesBase64.isNotEmpty ? imagesBase64.first : '',
      'variants': variants,
      'isPinned': isPinned,
      'inStock': inStock,
      'isBusy': sellerBusyMode,
      'isLimitedOffer': isLimitedOffer,
      'openTime': shopOpenTime,
      'closeTime': shopCloseTime,
      'minOrder': minOrderAmount,
      'rangeKm': deliveryRangeKm,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (docId == null) {
      data['rating'] = 4.9;
      data['ratingCount'] = 1;
      data['likes'] = 0;
      data['createdAt'] = FieldValue.serverTimestamp();
      await db.collection('deals').add(data);
    } else {
      await db.collection('deals').doc(docId).update(data);
    }
  }

  Future<void> toggleDealStockOrPin(String docId, {bool? inStock, bool? isPinned}) async {
    final db = _safeDb;
    if (db == null) return;
    final upd = <String, dynamic>{};
    if (inStock != null) upd['inStock'] = inStock;
    if (isPinned != null) upd['isPinned'] = isPinned;
    if (upd.isNotEmpty) {
      await db.collection('deals').doc(docId).update(upd);
    }
  }

  Future<void> deleteDeal(String docId) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('deals').doc(docId).delete();
  }

  Future<StringMap> placeOrder({
    required JsonMap deal,
    required String orderType,
    String paymentMethod = 'Cash on Delivery (COD)',
    required int qty,
    required int subtotal,
    required int deliveryFee,
    required int riderTip,
    required int discount,
    required int pointsUsed,
    required int total,
    required double advancePaid,
    required String address,
    required String notes,
    String? slipBase64,
  }) async {
    final db = _safeDb;
    if (db == null) return {'pickupOtp': '1111', 'deliveryOtp': '2222'};
    final String pickupOtp = (Random().nextInt(9000) + 1000).toString();
    final String deliveryOtp = (Random().nextInt(9000) + 1000).toString();
    final double adminCut = (total * (sellerCommissionPercent / 100.0));
    final shopId = (deal['shopId'] ?? '').toString();
    final String fullResolvedAddress = address.trim().isNotEmpty
        ? '${address.trim()} ($userCity)'
        : (savedCustomerAddress.trim().isNotEmpty ? '${savedCustomerAddress.trim()} ($userCity)' : userCity);

    await db.collection('orders').add({
      'dealId': deal['dealId'] ?? '',
      'dealTitle': deal['title'],
      'shopId': shopId,
      'shopName': deal['shopName'],
      'shopAddress': '${deal['shopAddaHub'] ?? ''} • ${deal['shopBazaarStreet'] ?? ''} ${deal['shopLandmark'] ?? ''}',
      'customerId': userId,
      'customerName': userName,
      'customerPhone': userPhone,
      'city': userCity,
      'orderType': orderType,
      'paymentMethod': paymentMethod,
      'qty': qty,
      'subtotal': subtotal,
      'deliveryFee': deliveryFee,
      'riderTip': riderTip,
      'discount': discount,
      'pointsUsed': pointsUsed,
      'total': total,
      'advancePaid': advancePaid,
      'sellerCommission': adminCut,
      'commissionDeducted': false,
      'address': fullResolvedAddress,
      'notes': notes,
      'slipBase64': slipBase64 ?? '',
      'pickupOtp': pickupOtp,
      'deliveryOtp': deliveryOtp,
      'prepMinutes': 120,
      'status': 'Placed',
      'isRated': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    if (pointsUsed > 0 && userId.isNotEmpty) {
      loyaltyPoints = (loyaltyPoints - pointsUsed).clamp(0, 999999);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('loyaltyPoints', loyaltyPoints);
      await db.collection('users').doc(userId).set({'loyaltyPoints': loyaltyPoints}, SetOptions(merge: true));
    }

    await pushNotification(
      shopId,
      '🔔 نیا آرڈر موصول ہوا! ($paymentMethod)',
      '$userName نے ${deal['title']} (x$qty) کا آرڈر لگایا ہے — کل بل Rs. $total | پتا: $fullResolvedAddress | Pickup OTP: $pickupOtp',
    );
    notifyListeners();
    return {'pickupOtp': pickupOtp, 'deliveryOtp': deliveryOtp};
  }

  Future<void> _deductCommissionOnceOnDelivery(String orderId, JsonMap orderData, {bool includeRiderCommission = false}) async {
    final db = _safeDb;
    if (db == null) return;
    if ((orderData['status'] ?? '').toString() == 'Cancelled') return;
    if (orderData['commissionDeducted'] == true) return;

    final double totalOrderRs = ((orderData['total'] ?? 0) as num).toDouble();
    final double savedCut = ((orderData['sellerCommission'] ?? 0) as num).toDouble();
    final double sellerCut = savedCut > 0 ? savedCut : (totalOrderRs * (sellerCommissionPercent / 100.0));
    final String shopId = (orderData['shopId'] ?? '').toString();
    final String custId = (orderData['customerId'] ?? '').toString();
    final double riderCut = includeRiderCommission ? riderCommissionPerOrder : 0.0;
    final double totalAdminAdd = sellerCut + riderCut;

    await db.collection('orders').doc(orderId).update({
      'status': 'Delivered',
      'commissionDeducted': true,
      'deliveredAt': FieldValue.serverTimestamp(),
    });

    if (shopId.isNotEmpty && sellerCut > 0) {
      await db.collection('users').doc(shopId).set({
        'walletBalance': FieldValue.increment(-sellerCut),
      }, SetOptions(merge: true));
      if (userId == shopId) {
        sellerWalletBalance = sellerWalletBalance - sellerCut;
      }
    }

    if (includeRiderCommission && userId.isNotEmpty) {
      riderWalletBalance = riderWalletBalance - riderCommissionPerOrder;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('riderWalletBalance', riderWalletBalance);
      await db.collection('users').doc(userId).set({'walletBalance': riderWalletBalance}, SetOptions(merge: true));
    }

    if (custId.isNotEmpty && pointsPerCompletedOrder > 0) {
      await db.collection('users').doc(custId).set({
        'loyaltyPoints': FieldValue.increment(pointsPerCompletedOrder),
      }, SetOptions(merge: true));
    }

    if (totalAdminAdd > 0) {
      await db.collection('app_config').doc('global').set({
        'totalAdminCommissionEarned': FieldValue.increment(totalAdminAdd),
      }, SetOptions(merge: true));
    }
    notifyListeners();
  }

  Future<void> checkAndAutoSettleExpiredOrders(List<QueryDocumentSnapshot<JsonMap>> orders) async {
    final now = DateTime.now();
    for (final doc in orders) {
      final o = doc.data();
      final status = (o['status'] ?? 'Placed').toString();
      if (status == 'Cancelled' || status == 'Delivered') continue;
      if (o['commissionDeducted'] == true) continue;

      Timestamp? refTs;
      if (o['statusUpdatedAt'] is Timestamp) {
        refTs = o['statusUpdatedAt'] as Timestamp;
      } else if (o['createdAt'] is Timestamp) {
        refTs = o['createdAt'] as Timestamp;
      }
      if (refTs != null) {
        final elapsedHours = now.difference(refTs.toDate()).inMinutes / 60.0;
        if (elapsedHours >= 2.0) {
          await _deductCommissionOnceOnDelivery(doc.id, o, includeRiderCommission: false);
        }
      }
    }
  }

  Future<void> updateOrderStatusWithPrepTime(
    String orderId,
    String newStatus,
    JsonMap orderData, {
    int prepMinutes = 120,
  }) async {
    final db = _safeDb;
    if (db == null) return;
    final String customerId = (orderData['customerId'] ?? '').toString();
    final String dealTitle = (orderData['dealTitle'] ?? '').toString();

    if (newStatus == 'Delivered') {
      await _deductCommissionOnceOnDelivery(orderId, orderData, includeRiderCommission: false);
      await pushNotification(
        customerId,
        '✅ آرڈر مکمل ہو گیا! (+$pointsPerCompletedOrder لائلٹی پوائنٹس)',
        'آپ کا آرڈر ($dealTitle) مکمل ہو گیا ہے اور آپ کو $pointsPerCompletedOrder لائلٹی پوائنٹس ملے ہیں۔',
      );
      return;
    }

    await db.collection('orders').doc(orderId).update({
      'status': newStatus,
      'prepMinutes': prepMinutes,
      'statusUpdatedAt': FieldValue.serverTimestamp(),
    });
    final String timeNote = newStatus == 'Preparing' ? ' (متوقع وقت: $prepMinutes منٹ)' : '';
    await pushNotification(
      customerId,
      '📦 آرڈر اپ ڈیٹ: $newStatus',
      'آپ کا آرڈر ($dealTitle) اب "$newStatus" مرحلے میں ہے$timeNote۔',
    );
  }

  Future<void> cancelOrderByCustomer(String orderId, String shopId, String dealTitle, {String cancelReason = 'Customer Cancelled'}) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('orders').doc(orderId).update({
      'status': 'Cancelled',
      'commissionDeducted': false,
      'cancelReason': cancelReason,
    });
    await addFakeOrderStrike();
    await pushNotification(
      shopId,
      '❌ آرڈر منسوخ',
      '$userName نے آرڈر ($dealTitle) منسوخ کر دیا۔ وجہ: $cancelReason',
    );
  }

  Future<void> submitWalletTopupRequest({
    required String tid,
    required double amount,
    required String method,
  }) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('topup_requests').add({
      'userId': userId,
      'userName': userName,
      'role': userRole,
      'tid': tid.trim(),
      'amount': amount,
      'method': method,
      'status': 'Pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> approveOrRejectTopup(String reqId, JsonMap reqData, bool approve) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('topup_requests').doc(reqId).update({
      'status': approve ? 'Approved' : 'Rejected',
      'processedAt': FieldValue.serverTimestamp(),
    });
    final targetUid = (reqData['userId'] ?? '').toString();
    final double amt = ((reqData['amount'] ?? 0) as num).toDouble();
    if (approve && targetUid.isNotEmpty) {
      await db.collection('users').doc(targetUid).set({
        'walletBalance': FieldValue.increment(amt),
      }, SetOptions(merge: true));
      await pushNotification(targetUid, '✅ ریچارج منظور ہو گیا!', 'آپ کے والٹ میں Rs. ${amt.toStringAsFixed(0)} شامل کر دیے گئے ہیں۔');
    } else if (!approve && targetUid.isNotEmpty) {
      await pushNotification(targetUid, '❌ ریچارج مسترد', 'آپ کی بھیجی گئی TID کی تصدیق نہیں ہو سکی۔');
    }
  }

  Future<void> updateAdminConfig({
    required String newPin,
    required String banner,
    required String jc,
    required String ep,
    required String bank,
    required double riderComm,
    required double sellerCommPct,
    required double freeTrialAmt,
    required int loyaltyPtsPerOrder,
    required String appVer,
    required bool forceUpdate,
    required String updateMsg,
    bool sendGlobalNotification = false,
  }) async {
    final db = _safeDb;
    if (db == null) return;
    final cleanPin = newPin.trim().length >= 4 ? newPin.trim() : adminSecretPin;
    await db.collection('app_config').doc('global').set({
      'adminPin': cleanPin,
      'bannerText': banner,
      'jazzCashNo': jc.trim(),
      'easyPaisaNo': ep.trim(),
      'bankDetails': bank.trim(),
      'riderCommissionPerOrder': riderComm,
      'sellerCommissionPercent': sellerCommPct,
      'defaultFreeTrialBalance': freeTrialAmt,
      'pointsPerOrder': loyaltyPtsPerOrder,
      'latestAppVersion': appVer.trim().isEmpty ? kCurrentAppVersion : appVer.trim(),
      'forceUpdateRequired': forceUpdate,
      'updateNoteText': updateMsg,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    if (sendGlobalNotification) {
      final String fullAnnouncement = '${banner.trim()}\n💳 JazzCash: ${jc.trim()} | EasyPaisa: ${ep.trim()} | Bank: ${bank.trim()}';
      await db.collection('notifications').add({
        'toUserId': 'ALL_USERS',
        'title': '📢 Apna Food Express اعلان و بینک تفصیلات',
        'body': fullAnnouncement,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> addPromoCodeByAdmin(String code, int discountRs) async {
    final db = _safeDb;
    if (db == null || code.trim().isEmpty) return;
    final cleanCode = code.trim().toUpperCase();
    promoCodes[cleanCode] = discountRs;
    await db.collection('app_config').doc('global').set({
      'promoCodes': promoCodes,
    }, SetOptions(merge: true));
    notifyListeners();
  }

  Future<void> toggleUserBadgeOrSuspend(String targetUid, {bool? verifiedBadge, bool? suspend}) async {
    final db = _safeDb;
    if (db == null) return;
    final upd = <String, dynamic>{};
    if (verifiedBadge != null) upd['isVerifiedBadge'] = verifiedBadge;
    if (suspend != null) upd['isSuspended'] = suspend;
    if (upd.isNotEmpty) {
      await db.collection('users').doc(targetUid).set(upd, SetOptions(merge: true));
    }
  }

  Future<void> setRiderOnline(bool val) async {
    riderOnline = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('riderOnline', val);
    notifyListeners();
  }

  Future<void> completeRiderDeliveryWithDualOtp(String orderId, JsonMap orderData) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('orders').doc(orderId).update({
      'riderId': userId,
      'riderName': userName,
    });
    await _deductCommissionOnceOnDelivery(orderId, orderData, includeRiderCommission: true);
    final String custId = (orderData['customerId'] ?? '').toString();
    await pushNotification(
      custId,
      '✅ آرڈر ڈیلیور ہو گیا! (+$pointsPerCompletedOrder لائلٹی پوائنٹس)',
      'آپ کا آرڈر (${orderData['dealTitle']}) کامیابی سے ڈیلیور ہو گیا ہے اور آپ کو $pointsPerCompletedOrder لائلٹی پوائنٹس ملے ہیں۔',
    );
  }
}// ============================================================================
// APP UPDATE NOTICE, ONBOARDING, CLOUD VERIFIED LOGIN (WITH GENDER) & LOCK
// ============================================================================

class AppUpdateNoticeScreen extends StatelessWidget {
  const AppUpdateNoticeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('نئی اپ ڈیٹ دستیاب ہے', 'New Update Available'))),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.system_update, size: 80, color: Color(0xFFFF5722)),
            const SizedBox(height: 16),
            Text(
              'Apna Food Express v${state.latestAppVersion}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Text(state.updateNoteText, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 24),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white, padding: const EdgeInsets.all(14)),
              onPressed: () async {
                final uri = Uri.parse('https://play.google.com/store');
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              child: Text(state.tr('ابھی اپ ڈیٹ کریں', 'Update Now'), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final List<StringMap> pages = [
      {
        'icon': '🍔',
        'title': state.tr('خالص اردو اور انگلش میں لائیو فوڈ ایپ', 'Pure Urdu & English Live Food App'),
        'sub': state.tr('وہاڑی، بورے والا، بہاولپور، جھنگ اور پورے پاکستان کے بہترین کھانے اور لائیو ڈیلز!', 'Best food across Vehari, Burewala, Bahawalpur, Jhang & Pakistan!'),
      },
      {
        'icon': '🎉',
        'title': state.tr('4 آرڈر طریقے، لائلٹی پوائنٹس اور ہال بکنگ', '4 Order Modes, Loyalty Coins & Hall Booking'),
        'sub': state.tr('ہر آرڈر پر لائلٹی پوائنٹس کمائیں، ہاف/فل سائز چنیں اور 30% ایڈوانس سے ہال بک کریں۔', 'Earn loyalty points on orders, pick Half/Full sizes & book halls with 30% advance.'),
      },
      {
        'icon': '🔒',
        'title': state.tr('مکمل پرائیویسی، نائٹ موڈ، چیٹ اور ڈوئل OTP', 'Full Privacy, Night Mode, Chat & Dual OTP'),
        'sub': state.tr('ڈے اور نائٹ موڈ، وال پیپر چیٹ، وائس نوٹ اور محفوظ ڈیلیوری پائیں۔', 'Enjoy Day & Night mode, custom chat wallpapers, voice notes & safe delivery.'),
      },
    ];

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            icon: Icon(state.isDarkMode ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => state.toggleDarkMode(!state.isDarkMode),
          ),
          TextButton.icon(
            icon: const Icon(Icons.language),
            label: Text(state.isUrdu ? 'English' : 'اردو'),
            onPressed: () => state.toggleLanguage(!state.isUrdu),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _ctrl,
                onPageChanged: (v) => setState(() => _idx = v),
                itemCount: pages.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(pages[i]['icon']!, style: const TextStyle(fontSize: 76)),
                      const SizedBox(height: 20),
                      Text(pages[i]['title']!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 14),
                      Text(pages[i]['sub']!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Colors.grey)),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
                  onPressed: () {
                    if (_idx < 2) {
                      _ctrl.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
                    } else {
                      state.completeOnboarding();
                    }
                  },
                  child: Text(_idx < 2 ? state.tr('آگے بڑھیں', 'Next') : state.tr('شروع کریں', 'Get Started'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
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
  bool _isNewRegister = true;
  String _role = 'customer';
  String _gender = 'Male';
  String _city = 'Vehari';
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _busy = false;

  Future<void> _handleAuth() async {
    final state = context.read<AppState>();
    final phone = _phoneCtrl.text.trim();
    if (phone.length != 11 || !phone.startsWith('03')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.tr('⚠️ درست 11 ہندسوں کا موبائل نمبر درج کریں (03XXXXXXXXX)', '⚠️ Enter valid 11-digit phone (03XXXXXXXXX)'))),
      );
      return;
    }
    if (_emailCtrl.text.trim().isEmpty || !_emailCtrl.text.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.tr('⚠️ درست Gmail / Email درج کریں', '⚠️ Enter a valid Gmail / Email'))),
      );
      return;
    }
    if (_passCtrl.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.tr('⚠️ کم از کم 4 ہندسوں کا پاس ورڈ درج کریں', '⚠️ Password must be at least 4 characters'))),
      );
      return;
    }
    if (_isNewRegister && _nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.tr('⚠️ اپنا یا دکان کا نام درج کریں', '⚠️ Please enter your name or shop name'))),
      );
      return;
    }

    setState(() => _busy = true);
    final err = await state.registerOrLoginAccount(
      isNewRegistration: _isNewRegister,
      role: _role,
      name: _nameCtrl.text,
      gender: _gender,
      email: _emailCtrl.text,
      password: _passCtrl.text,
      phone: phone,
      city: _city,
    );
    if (!mounted) return;
    setState(() => _busy = false);

    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Apna Food Express', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFFF5722))),
        actions: [
          IconButton(
            icon: Icon(state.isDarkMode ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => state.toggleDarkMode(!state.isDarkMode),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              avatar: const Icon(Icons.language, size: 16),
              label: Text(state.isUrdu ? 'English' : 'اردو'),
              onPressed: () => state.toggleLanguage(!state.isUrdu),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: true, label: Text(state.tr('نیا اکاؤنٹ (Register)', 'Create Account'))),
                  ButtonSegment(value: false, label: Text(state.tr('پہلے سے رجسٹرڈ (Login)', 'Verified Login'))),
                ],
                selected: {_isNewRegister},
                onSelectionChanged: (s) => setState(() => _isNewRegister = s.first),
              ),
              const SizedBox(height: 14),
              Text(state.tr('اپنا کردار منتخب کریں:', 'Select Your Role:'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'customer', label: Text(state.tr('کسٹمر', 'Customer')), icon: const Icon(Icons.person)),
                  ButtonSegment(value: 'seller', label: Text(state.tr('فوڈ پوائنٹ', 'Food Point')), icon: const Icon(Icons.store)),
                  ButtonSegment(value: 'rider', label: Text(state.tr('رائیڈر', 'Rider')), icon: const Icon(Icons.delivery_dining)),
                ],
                selected: {_role},
                onSelectionChanged: (s) => setState(() => _role = s.first),
              ),
              const SizedBox(height: 12),
              if (_isNewRegister) ...[
                DropdownButtonFormField<String>(
                  value: kPakistanCities.contains(_city) ? _city : 'Vehari',
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: state.tr('شہر منتخب کریں', 'Select City'),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.location_city, color: Colors.green),
                  ),
                  items: kPakistanCities.map((c) => DropdownMenuItem(value: c, child: Text('🇵🇰 $c'))).toList(),
                  onChanged: (v) => setState(() => _city = v ?? 'Vehari'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    labelText: _role == 'seller' ? state.tr('فوڈ پوائنٹ / دکان کا نام', 'Food Point / Shop Name') : state.tr('آپ کا پورا نام', 'Full Name'),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.badge),
                  ),
                ),
                const SizedBox(height: 10),
                Text(state.tr('جنس منتخب کریں (Gender):', 'Select Gender:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 4),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'Male', label: Text(state.tr('مرد (Male)', 'Male'))),
                    ButtonSegment(value: 'Female', label: Text(state.tr('خاتون (Female)', 'Female'))),
                    ButtonSegment(value: 'Custom', label: Text(state.tr('کسٹم (Custom)', 'Custom'))),
                  ],
                  selected: {_gender},
                  onSelectionChanged: (s) => setState(() => _gender = s.first),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _phoneCtrl,
                maxLength: 11,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: state.tr('11 ہندسوں کا موبائل نمبر (03XXXXXXXXX)', '11-Digit Phone (03XXXXXXXXX)'),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.phone_android),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: state.tr('رجسٹرڈ Gmail / Email', 'Verified Gmail / Email'),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.email),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _passCtrl,
                obscureText: _obscurePass,
                decoration: InputDecoration(
                  labelText: state.tr('پاس ورڈ (Password)', 'Password'),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.lock),
                  suffixIcon: IconButton(
                    icon: Icon(_obscurePass ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _obscurePass = !_obscurePass),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
                  onPressed: _busy ? null : _handleAuth,
                  child: Text(
                    _busy ? '...' : (_isNewRegister ? state.tr('اکاؤنٹ رجسٹر کریں', 'Register Verified Account') : state.tr('لاگ ان کریں', 'Login Now')),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SecurityLockScreen extends StatelessWidget {
  const SecurityLockScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final pinCtrl = TextEditingController();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('سیکیورٹی لاک', 'Security Lock'))),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_person, size: 70, color: Colors.red),
            const SizedBox(height: 14),
            Text(
              state.isSuspended
                  ? state.tr('آپ کا اکاؤنٹ ایڈمن کی طرف سے معطل ہے۔', 'Your account is suspended by Admin.')
                  : state.tr('5 فیک/منسوخ آرڈر اسٹرائیکس کی وجہ سے ڈیوائس لاک ہے۔', 'Device locked due to 5 fake/cancelled order strikes.'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.red),
            ),
            const SizedBox(height: 16),
            TextField(controller: pinCtrl, keyboardType: TextInputType.number, obscureText: true, decoration: const InputDecoration(labelText: 'Enter Admin PIN', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () {
                if (pinCtrl.text.trim() == state.adminSecretPin) state.unlockDeviceByAdmin();
              },
              child: const Text('Unlock'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// CUSTOMER MAIN SHELL & AI FOOD FINDER
// ============================================================================

class CustomerMainScreen extends StatefulWidget {
  const CustomerMainScreen({super.key});

  @override
  State<CustomerMainScreen> createState() => _CustomerMainScreenState();
}

class _CustomerMainScreenState extends State<CustomerMainScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final screens = [
      const CustomerHomeScreen(),
      const PreOrderChatListScreen(),
      const OrderTrackerScreen(),
      const CartScreen(),
      const CustomerAiFoodFinderScreen(),
      const CustomerProfileScreen(),
    ];

    return Scaffold(
      body: Column(
        children: [
          if (state.liveTopAlertTitle != null)
            Material(
              color: Colors.green[800],
              child: SafeArea(
                bottom: false,
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.notifications_active, color: Colors.amber),
                  title: Text(state.liveTopAlertTitle!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: Text(state.liveTopAlertBody ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11)),
                  trailing: IconButton(icon: const Icon(Icons.close, color: Colors.white, size: 18), onPressed: state.dismissTopAlert),
                ),
              ),
            ),
          Expanded(child: screens[_tab]),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance
                .collection('orders')
                .where('customerId', isEqualTo: state.userId)
                .where('status', whereIn: ['Placed', 'Preparing', 'On the Way'])
                .snapshots(),
            builder: (_, snap) {
              final activeDocs = snap.data?.docs ?? [];
              if (activeDocs.isEmpty || _tab == 2) return const SizedBox.shrink();
              final latest = activeDocs.first.data();
              return InkWell(
                onTap: () => setState(() => _tab = 2),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  color: const Color(0xFFFF5722),
                  child: Row(
                    children: [
                      const Icon(Icons.delivery_dining, color: Colors.white),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '🛵 ${latest['dealTitle']} — ${latest['status']}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(state.tr('ٹریک کریں ↗', 'Track ↗'), style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12)),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home), label: state.tr('ہوم', 'Home')),
          NavigationDestination(icon: const Icon(Icons.chat), label: state.tr('چیٹ', 'Chat')),
          NavigationDestination(icon: const Icon(Icons.receipt_long), label: state.tr('آرڈرز', 'Orders')),
          NavigationDestination(
            icon: Badge(isLabelVisible: state.cart.isNotEmpty, label: Text('${state.cart.length}'), child: const Icon(Icons.shopping_cart)),
            label: state.tr('کارٹ', 'Cart'),
          ),
          NavigationDestination(icon: const Icon(Icons.psychology), label: state.tr('AI فائنڈر', 'AI Finder')),
          NavigationDestination(icon: const Icon(Icons.person), label: state.tr('پروفائل', 'Profile')),
        ],
      ),
    );
  }
}

class CustomerAiFoodFinderScreen extends StatefulWidget {
  const CustomerAiFoodFinderScreen({super.key});

  @override
  State<CustomerAiFoodFinderScreen> createState() => _CustomerAiFoodFinderScreenState();
}

class _CustomerAiFoodFinderScreenState extends State<CustomerAiFoodFinderScreen> {
  final _aiScriptCtrl = TextEditingController();
  int _aiBudget = 500;
  String _scriptKeyword = '';

  void _runAiFoodScript() {
    final raw = _aiScriptCtrl.text.trim();
    if (raw.isEmpty) return;
    final numMatch = RegExp(r'\d+').firstMatch(raw);
    int parsedBudget = _aiBudget;
    if (numMatch != null) {
      final val = int.tryParse(numMatch.group(0) ?? '') ?? 0;
      if (val >= 50) parsedBudget = val;
    }
    final cleanedWords = raw
        .replaceAll(RegExp(r'\d+'), '')
        .replaceAll(RegExp(r'(مجھے|روپے|میں|تک|چاہیے|کا|کی|کے|والا|ڈیل|for|rs|pkr|under|budget|need|want)', caseSensitive: false), '')
        .trim();

    setState(() {
      _aiBudget = parsedBudget;
      _scriptKeyword = cleanedWords.toLowerCase();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('🧠 AI اسمارٹ فوڈ فائنڈر', '🧠 AI Smart Food Finder'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(state.tr('اپنا بجٹ اور کھانے کی فرمائش لکھیں:', 'Write your budget & food craving:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _aiScriptCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: state.tr('مثلاً: مجھے 700 روپے میں زنگر برگر یا بریانی چاہیے...', 'e.g. I want Burger or Biryani under 700 Rs...'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
                    icon: const Icon(Icons.search),
                    label: Text(state.tr('AI اسکرپٹ سے ڈیلز تلاش کریں', 'Find Deals via AI Script')),
                    onPressed: _runAiFoodScript,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [300, 500, 1000, 2000].map((b) => ChoiceChip(
                      label: Text('≤ Rs. $b'),
                      selected: _aiBudget == b,
                      onSelected: (_) => setState(() {
                        _aiBudget = b;
                        _scriptKeyword = '';
                      }),
                    )).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('deals').where('price', isLessThanOrEqualTo: _aiBudget).snapshots(),
            builder: (_, snap) {
              final all = (snap.data?.docs ?? []).where((doc) {
                final d = doc.data();
                final sid = (d['shopId'] ?? '').toString();
                if (state.suspendedShopIds.contains(sid)) return false;
                if (state.userCity == 'All Cities') return true;
                return (d['city'] ?? '').toString().toLowerCase() == state.userCity.toLowerCase();
              }).toList();
              final docs = _scriptKeyword.isEmpty
                  ? all
                  : all.where((doc) {
                      final d = doc.data();
                      final hay = '${d['title']} ${d['category']} ${d['desc']} ${d['shopAddaHub'] ?? ''}'.toLowerCase();
                      return _scriptKeyword.split(' ').any((w) => w.length > 2 && hay.contains(w));
                    }).toList();

              if (docs.isEmpty) {
                return Center(child: Text(state.tr('${state.userCity} میں اس بجٹ میں ابھی کوئی ڈیل نہیں ہے۔', 'No deals in ${state.userCity} under this budget.')));
              }

              return Column(
                children: docs.map((doc) {
                  final d = doc.data();
                  return Card(
                    child: ListTile(
                      title: Text(d['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${d['shopName']} • ${d['shopAddaHub'] ?? d['city']}'),
                      trailing: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookingDetailsScreen(dealId: doc.id, deal: d))),
                        child: Text('Rs.${d['price']}'),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// SELLER PHOTO STUDIO SCREEN
// ============================================================================

class SellerPhotoStudioScreen extends StatefulWidget {
  const SellerPhotoStudioScreen({super.key});

  @override
  State<SellerPhotoStudioScreen> createState() => _SellerPhotoStudioScreenState();
}

class _SellerPhotoStudioScreenState extends State<SellerPhotoStudioScreen> {
  String? _studioImageB64;
  bool _vipGlowEnabled = true;
  final _tagPriceCtrl = TextEditingController(text: '450');
  final _dishNameCtrl = TextEditingController();
  String _generatedDesc = '';

  Future<void> _pickStudioPhoto() async {
    final picker = ImagePicker();
    final XFile? f = await picker.pickImage(source: ImageSource.gallery, maxWidth: 650, imageQuality: 55);
    if (f != null) {
      final b = await f.readAsBytes();
      setState(() => _studioImageB64 = base64Encode(b));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('📸 سیلر فوٹو اسٹوڈیو', '📸 Seller Photo Studio'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 3,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: _pickStudioPhoto,
                    child: Stack(
                      children: [
                        Container(
                          height: 175,
                          width: double.infinity,
                          decoration: BoxDecoration(color: Colors.grey.withOpacity(0.15), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.deepOrange)),
                          child: _studioImageB64 != null
                              ? ColorFiltered(
                                  colorFilter: _vipGlowEnabled
                                      ? const ColorFilter.mode(Color(0x22FF9800), BlendMode.screen)
                                      : const ColorFilter.mode(Colors.transparent, BlendMode.multiply),
                                  child: Image.memory(base64Decode(_studioImageB64!), fit: BoxFit.cover),
                                )
                              : Center(child: Text(state.tr('گیلری سے ڈش کی تصویر چنیں', 'Tap to Select Food Photo'))),
                        ),
                        Positioned(
                          bottom: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(color: const Color(0xFFFF5722), borderRadius: BorderRadius.circular(8)),
                            child: Text('Rs. ${_tagPriceCtrl.text}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('✨ VIP Food Glow'),
                    value: _vipGlowEnabled,
                    onChanged: (v) => setState(() => _vipGlowEnabled = v),
                  ),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: _dishNameCtrl, decoration: InputDecoration(labelText: state.tr('ڈش کا نام', 'Dish Name'), border: const OutlineInputBorder(), isDense: true))),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 90,
                        child: TextField(controller: _tagPriceCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Rs.', border: OutlineInputBorder(), isDense: true)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.auto_fix_high),
                    label: Text(state.tr('ڈیل ڈسکرپشن تیار کریں', 'Generate Deal Description')),
                    onPressed: () {
                      final dish = _dishNameCtrl.text.trim().isEmpty ? 'Special Platter' : _dishNameCtrl.text.trim();
                      setState(() {
                        _generatedDesc = '🔥 VIP OFFER: تازہ اور گرما گرم $dish اب صرف Rs. ${_tagPriceCtrl.text} میں! (${state.shopAddaHub}, ${state.userCity})';
                      });
                    },
                  ),
                  if (_generatedDesc.isNotEmpty)
                    Container(margin: const EdgeInsets.only(top: 10), padding: const EdgeInsets.all(10), color: Colors.amber.withOpacity(0.18), child: SelectableText(_generatedDesc)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// CUSTOMER PROFILE & STRICT CITY + SUSPENDED-FILTERED HOME FEED
// ============================================================================

class CustomerProfileScreen extends StatelessWidget {
  const CustomerProfileScreen({super.key});

  void _openEditCustomerDialog(BuildContext context) {
    final state = context.read<AppState>();
    final nameCtrl = TextEditingController(text: state.userName);
    final addrCtrl = TextEditingController(text: state.savedCustomerAddress);
    String gender = state.userGender;
    String city = state.userCity;
    String? newDp;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(state.tr('👤 پروفائل اور DP ایڈٹ کریں', '👤 Edit Customer Profile & DP')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.camera_alt),
                  label: Text(newDp == null ? state.tr('نئی DP تصویر چنیں', 'Select Profile Photo (DP)') : '✅ DP Selected'),
                  onPressed: () async {
                    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 400, imageQuality: 60);
                    if (f != null) {
                      final b = await f.readAsBytes();
                      setSt(() => newDp = base64Encode(b));
                    }
                  },
                ),
                const SizedBox(height: 8),
                TextField(controller: nameCtrl, decoration: InputDecoration(labelText: state.tr('آپ کا نام', 'Your Name'))),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: ['Male', 'Female', 'Custom'].contains(gender) ? gender : 'Male',
                  decoration: InputDecoration(labelText: state.tr('جنس (Gender)', 'Gender')),
                  items: ['Male', 'Female', 'Custom'].map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                  onChanged: (v) => setSt(() => gender = v ?? 'Male'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: kPakistanCities.contains(city) ? city : 'Vehari',
                  isExpanded: true,
                  decoration: InputDecoration(labelText: state.tr('شہر', 'City')),
                  items: kPakistanCities.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) => setSt(() => city = v ?? 'Vehari'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: addrCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(labelText: state.tr('مستقل گھر / اڈا / چک ڈیلیوری پتہ', 'Saved Home / Adda / Chak Address')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                await state.updateCustomerProfile(
                  name: nameCtrl.text,
                  gender: gender,
                  city: city,
                  address: addrCtrl.text,
                  newDpB64: newDp,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(state.tr('محفوظ کریں', 'Save')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    Uint8List? dpBytes;
    if (state.customerDpBase64.isNotEmpty) {
      try {
        dpBytes = base64Decode(state.customerDpBase64);
      } catch (_) {}
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(state.tr('👤 میری کسٹمر پروفائل', '👤 My Customer Profile')),
        actions: [
          IconButton(icon: const Icon(Icons.settings), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen()))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 3,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 44,
                    backgroundColor: const Color(0xFFFF5722),
                    backgroundImage: dpBytes != null ? MemoryImage(dpBytes) : null,
                    child: dpBytes == null ? const Icon(Icons.person, size: 48, color: Colors.white) : null,
                  ),
                  const SizedBox(height: 10),
                  Text(state.userName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  Text('${state.userGender} • 📍 ${state.userCity}', style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w600)),
                  if (state.savedCustomerAddress.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('🏠 ${state.savedCustomerAddress}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
                    ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
                    icon: const Icon(Icons.edit),
                    label: Text(state.tr('پروفائل، DP اور گھر کا پتہ ایڈٹ کریں', 'Edit Profile, DP & Home Address')),
                    onPressed: () => _openEditCustomerDialog(context),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        const Text('🪙', style: TextStyle(fontSize: 24)),
                        Text('${state.loyaltyPoints}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                        Text(state.tr('لائلٹی پوائنٹس', 'Loyalty Coins'), style: const TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Card(
                  child: InkWell(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SavedDealsScreen())),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          const Text('❤️', style: TextStyle(fontSize: 24)),
                          Text('${state.savedDealIds.length}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.red)),
                          Text(state.tr('پسندیدہ ڈیلز', 'Saved Deals'), style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        const Text('🏪', style: TextStyle(fontSize: 24)),
                        Text('${state.followedShops.length}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.green)),
                        Text(state.tr('فالو شدہ دکانیں', 'Following'), style: const TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(state.isDarkMode ? Icons.dark_mode : Icons.light_mode, color: Colors.amber),
                  title: Text(state.isDarkMode ? state.tr('🌙 نائٹ موڈ آن ہے (ڈے موڈ کے لیے آف کریں)', '🌙 Night Mode ON (Off for Day Mode)') : state.tr('☀️ ڈے موڈ آن ہے (نائٹ موڈ کے لیے آن کریں)', '☀️ Day Mode ON (On for Night Mode)')),
                  value: state.isDarkMode,
                  onChanged: state.toggleDarkMode,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.language, color: Colors.deepOrange),
                  title: Text(state.isUrdu ? 'زبان: خالص اردو (English کے لیے آف کریں)' : 'Language: Pure English (Turn on for Urdu)'),
                  value: state.isUrdu,
                  onChanged: state.toggleLanguage,
                ),
                ListTile(
                  leading: const Icon(Icons.settings, color: Colors.blue),
                  title: Text(state.tr('مکمل ایپ سیٹنگز اور شرائط', 'All App Settings, Terms & Creator')),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen())),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final FireQuery query = FirebaseFirestore.instance.collection('deals').orderBy('createdAt', descending: true);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Apna Food Express', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              Text('📍 ${state.userCity} • 🪙 ${state.loyaltyPoints} pts', style: const TextStyle(fontSize: 11, color: Colors.deepOrange)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: state.isDarkMode ? 'Day Mode' : 'Night Mode',
              icon: Icon(state.isDarkMode ? Icons.light_mode : Icons.dark_mode),
              onPressed: () => state.toggleDarkMode(!state.isDarkMode),
            ),
            IconButton(
              icon: const Icon(Icons.favorite, color: Colors.red),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SavedDealsScreen())),
            ),
            StreamBuilder<FireSnap>(
              stream: FirebaseFirestore.instance
                  .collection('notifications')
                  .where('toUserId', whereIn: [state.userId, 'ALL_USERS'])
                  .where('isRead', isEqualTo: false)
                  .snapshots(),
              builder: (_, nSnap) {
                final count = nSnap.data?.docs.length ?? 0;
                return IconButton(
                  icon: Badge(isLabelVisible: count > 0, label: Text('$count'), child: const Icon(Icons.notifications_active, color: Colors.amber)),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen())),
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            labelColor: const Color(0xFFFF5722),
            indicatorColor: const Color(0xFFFF5722),
            labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            tabs: [
              Tab(text: state.tr('⭐ آپ کے لیے', '⭐ For You')),
              Tab(text: state.tr('📍 قریبی ڈیلز', '📍 Near Me')),
              Tab(text: state.tr('🔥 سستی ڈیلز', '🔥 Best Deals')),
              Tab(text: state.tr('❤️ فالو شدہ', '❤️ Following')),
            ],
          ),
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: Colors.amber.withOpacity(0.25),
              child: Text(state.bannerText, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12), textAlign: TextAlign.center),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: state.setSearchQuery,
                      decoration: InputDecoration(
                        hintText: state.tr('اڈا، چوک، ڈش یا فوڈ پوائنٹ تلاش کریں...', 'Search Adda, Chowk, dish or food point...'),
                        prefixIcon: const Icon(Icons.search, size: 20),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  DropdownButton<int>(
                    value: state.maxBudgetFilter,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('All Rs.')),
                      DropdownMenuItem(value: 300, child: Text('≤ 300')),
                      DropdownMenuItem(value: 500, child: Text('≤ 500')),
                      DropdownMenuItem(value: 1000, child: Text('≤ 1000')),
                    ],
                    onChanged: (v) => state.setBudgetFilter(v ?? 0),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  {'id': 'All', 'label': '🍽️ All'},
                  {'id': 'Fast Food', 'label': '🍔 Burger'},
                  {'id': 'Pizza', 'label': '🍕 Pizza'},
                  {'id': 'Biryani', 'label': '🍛 Biryani'},
                  {'id': 'BBQ', 'label': '🍢 BBQ'},
                  {'id': 'Party Deal', 'label': '🎉 Party'},
                ].map((c) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(c['label']!, style: const TextStyle(fontSize: 11)),
                      selected: state.selectedCategory == c['id'],
                      onSelected: (_) => state.setCategory(c['id']!),
                    ),
                  );
                }).toList(),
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
                    return Center(child: Text(state.tr('انٹرنیٹ کنکشن چیک کریں۔', 'Check internet connection.')));
                  }
                  final allDocs = snapshot.data?.docs ?? [];

                  final cityStrictDocs = allDocs.where((doc) {
                    final d = doc.data();
                    final sid = (d['shopId'] ?? '').toString();
                    if (state.suspendedShopIds.contains(sid)) return false;
                    if (state.userCity == 'All Cities') return true;
                    return (d['city'] ?? '').toString().toLowerCase() == state.userCity.toLowerCase();
                  }).toList();

                  final Map<String, JsonMap> uniqueShopStories = {};
                  for (final doc in cityStrictDocs) {
                    final d = doc.data();
                    final sid = (d['shopId'] ?? '').toString();
                    if (sid.isNotEmpty && !uniqueShopStories.containsKey(sid)) {
                      uniqueShopStories[sid] = d;
                    }
                  }
                  final storyList = uniqueShopStories.entries.toList();

                  final filtered = cityStrictDocs.where((doc) {
                    final d = doc.data();
                    if (state.filterShopId != null && state.filterShopId!.isNotEmpty && d['shopId'] != state.filterShopId) return false;
                    if (state.selectedCategory != 'All' && (d['category'] ?? 'Fast Food') != state.selectedCategory) return false;
                    final int price = ((d['price'] ?? 0) as num).toInt();
                    if (state.maxBudgetFilter > 0 && price > state.maxBudgetFilter) return false;
                    if (state.searchQuery.trim().isNotEmpty) {
                      final q = state.searchQuery.toLowerCase();
                      final t = (d['title'] ?? '').toString().toLowerCase();
                      final s = (d['shopName'] ?? '').toString().toLowerCase();
                      final a = (d['shopAddaHub'] ?? '').toString().toLowerCase();
                      final b = (d['shopBazaarStreet'] ?? '').toString().toLowerCase();
                      if (!t.contains(q) && !s.contains(q) && !a.contains(q) && !b.contains(q)) return false;
                    }
                    return true;
                  }).toList();

                  final forYou = List<QueryDocumentSnapshot<JsonMap>>.from(filtered)
                    ..sort((a, b) {
                      final pA = (a.data()['isPinned'] == true) ? 1 : 0;
                      final pB = (b.data()['isPinned'] == true) ? 1 : 0;
                      if (pA != pB) return pB.compareTo(pA);
                      final rA = ((a.data()['rating'] ?? 4.5) as num).toDouble();
                      final rB = ((b.data()['rating'] ?? 4.5) as num).toDouble();
                      return rB.compareTo(rA);
                    });

                  final nearMe = filtered;
                  final bestDeals = List<QueryDocumentSnapshot<JsonMap>>.from(filtered)
                    ..sort((a, b) => (((a.data()['price'] ?? 9999) as num).toInt()).compareTo(((b.data()['price'] ?? 9999) as num).toInt()));
                  final following = filtered.where((doc) => state.followedShops.contains((doc.data()['shopId'] ?? '').toString())).toList();

                  return Column(
                    children: [
                      if (storyList.isNotEmpty)
                        SizedBox(
                          height: 76,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            itemCount: storyList.length,
                            itemBuilder: (_, i) {
                              final entry = storyList[i];
                              final d = entry.value;
                              final logoB64 = (d['shopLogoBase64'] ?? d['imageBase64'] ?? '').toString();
                              Uint8List? b;
                              if (logoB64.isNotEmpty) {
                                try {
                                  b = base64Decode(logoB64);
                                } catch (_) {}
                              }
                              return Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: InkWell(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => PublicShopProfileScreen(
                                        shopId: entry.key,
                                        shopName: (d['shopName'] ?? 'Food Point').toString(),
                                        shopCity: (d['city'] ?? state.userCity).toString(),
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(2),
                                        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Colors.deepOrange, Colors.amber])),
                                        child: CircleAvatar(
                                          radius: 22,
                                          backgroundColor: Colors.orange[100],
                                          backgroundImage: b != null ? MemoryImage(b) : null,
                                          child: b == null ? const Icon(Icons.store, color: Colors.deepOrange) : null,
                                        ),
                                      ),
                                      SizedBox(
                                        width: 58,
                                        child: Text(d['shopName'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10)),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _buildFeedContainer(context, forYou),
                            _buildFeedContainer(context, nearMe),
                            _buildFeedContainer(context, bestDeals),
                            _buildFeedContainer(context, following),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeedContainer(BuildContext context, List<QueryDocumentSnapshot<JsonMap>> docs) {
    final state = context.watch<AppState>();
    if (docs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            state.tr(
              '${state.userCity} میں ابھی کوئی فعال ڈیل موجود نہیں۔',
              'No active deals available in ${state.userCity} yet.',
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(10),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.62,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: docs.length,
      itemBuilder: (context, i) => VipDealGridCard(docId: docs[i].id, deal: docs[i].data()),
    );
  }
}

class VipDealGridCard extends StatelessWidget {
  final String docId;
  final JsonMap deal;

  const VipDealGridCard({super.key, required this.docId, required this.deal});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final String shopId = (deal['shopId'] ?? '').toString();
    final bool following = state.isFollowing(shopId);
    final bool saved = state.isSaved(docId);
    final bool inStock = deal['inStock'] != false;
    final bool isBusy = deal['isBusy'] == true;
    final bool verified = deal['isVerifiedBadge'] == true;
    final double rating = ((deal['rating'] ?? 4.9) as num).toDouble();
    final int price = ((deal['price'] ?? 0) as num).toInt();
    final int origPrice = ((deal['originalPrice'] ?? price) as num).toInt();
    final int saveRs = origPrice > price ? (origPrice - price) : 0;
    final String addaText = (deal['shopAddaHub'] ?? '').toString();

    final String imgB64 = (deal['imageBase64'] ?? '').toString();
    Uint8List? bytes;
    if (imgB64.isNotEmpty) {
      try {
        bytes = base64Decode(imgB64);
      } catch (_) {}
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookingDetailsScreen(dealId: docId, deal: deal))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                if (bytes != null)
                  Image.memory(bytes, height: 112, width: double.infinity, fit: BoxFit.cover)
                else
                  Container(height: 112, width: double.infinity, color: Colors.orange.withOpacity(0.2), child: const Center(child: Text('🍔', style: TextStyle(fontSize: 38)))),
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(10)),
                    child: Text('⭐ $rating', style: const TextStyle(color: Colors.amber, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: InkWell(
                    onTap: () => state.toggleSaveDeal(docId),
                    child: CircleAvatar(
                      radius: 13,
                      backgroundColor: Colors.white,
                      child: Icon(saved ? Icons.favorite : Icons.favorite_border, size: 15, color: Colors.red),
                    ),
                  ),
                ),
                if (saveRs > 0)
                  Positioned(
                    bottom: 4,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(6)),
                      child: Text('Save Rs.$saveRs', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                    ),
                  ),
                if (!inStock || isBusy)
                  Positioned(
                    bottom: 4,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(6)),
                      child: Text(!inStock ? 'Sold Out' : 'Busy', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                    ),
                  ),
              ],
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(deal['title'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PublicShopProfileScreen(
                            shopId: shopId,
                            shopName: (deal['shopName'] ?? 'Food Point').toString(),
                            shopCity: (deal['city'] ?? state.userCity).toString(),
                          ),
                        ),
                      ),
                      child: Text(
                        '${deal['shopName']} ${verified ? "✅" : ""} • ${addaText.isNotEmpty ? addaText : deal['city']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Colors.deepOrange, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text('Rs. $price', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 13)),
                        if (origPrice > price) ...[
                          const SizedBox(width: 4),
                          Text('Rs.$origPrice', style: const TextStyle(decoration: TextDecoration.lineThrough, fontSize: 10, color: Colors.grey)),
                        ],
                      ],
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => state.toggleFollow(shopId),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              decoration: BoxDecoration(
                                color: following ? Colors.deepOrange.withOpacity(0.15) : Colors.grey.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                following ? state.tr('فالو شدہ', 'Following') : state.tr('+ فالو', '+ Follow'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.deepOrange),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () {
                            final msg = state.addToCart(docId, deal);
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 1)));
                          },
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(color: const Color(0xFFFF5722), borderRadius: BorderRadius.circular(6)),
                            child: const Icon(Icons.add_shopping_cart, size: 14, color: Colors.white),
                          ),
                        ),
                      ],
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

class PublicShopProfileScreen extends StatelessWidget {
  final String shopId;
  final String shopName;
  final String shopCity;

  const PublicShopProfileScreen({
    super.key,
    required this.shopId,
    required this.shopName,
    required this.shopCity,
  });

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(shopName)),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance.collection('deals').where('shopId', isEqualTo: shopId).snapshots(),
        builder: (_, dSnap) {
          final dealDocs = dSnap.data?.docs ?? [];
          int totalLikes = 0;
          for (final doc in dealDocs) {
            totalLikes += ((doc.data()['likes'] ?? 0) as num).toInt();
          }

          return ListView(
            children: [
              StreamBuilder<DocumentSnapshot<JsonMap>>(
                stream: FirebaseFirestore.instance.collection('users').doc(shopId).snapshots(),
                builder: (_, uSnap) {
                  final u = uSnap.data?.data() ?? {};
                  final int followersCount = ((u['followersCount'] ?? 0) as num).toInt();
                  final String logoB64 = (u['shopLogoBase64'] ?? '').toString();
                  final String coverB64 = (u['shopCoverBase64'] ?? '').toString();
                  final String bio = (u['shopBio'] ?? 'تازہ اور معیاری کھانے دستیاب ہیں!').toString();
                  final String adda = (u['shopAddaHub'] ?? '').toString();
                  final String bazaar = (u['shopBazaarStreet'] ?? '').toString();
                  final String landmark = (u['shopLandmark'] ?? '').toString();
                  final String mapLink = (u['shopMapLink'] ?? '').toString();
                  final bool verified = u['isVerifiedBadge'] == true;

                  Uint8List? logoBytes;
                  Uint8List? coverBytes;
                  if (logoB64.isNotEmpty) {
                    try {
                      logoBytes = base64Decode(logoB64);
                    } catch (_) {}
                  }
                  if (coverB64.isNotEmpty) {
                    try {
                      coverBytes = base64Decode(coverB64);
                    } catch (_) {}
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            height: 135,
                            width: double.infinity,
                            color: Colors.deepOrange[300],
                            child: coverBytes != null
                                ? Image.memory(coverBytes, fit: BoxFit.cover)
                                : const Center(child: Text('🍲 Apna Food Express Partner', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18))),
                          ),
                          Positioned(
                            bottom: -34,
                            left: 16,
                            child: CircleAvatar(
                              radius: 40,
                              backgroundColor: Colors.white,
                              child: CircleAvatar(
                                radius: 37,
                                backgroundColor: const Color(0xFFFF5722),
                                backgroundImage: logoBytes != null ? MemoryImage(logoBytes) : null,
                                child: logoBytes == null ? const Icon(Icons.store, size: 36, color: Colors.white) : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 40),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '$shopName ${verified ? "✅" : ""}',
                                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: state.isFollowing(shopId) ? Colors.grey[300] : const Color(0xFFFF5722),
                                    foregroundColor: state.isFollowing(shopId) ? Colors.black : Colors.white,
                                  ),
                                  onPressed: () => state.toggleFollow(shopId),
                                  child: Text(state.isFollowing(shopId) ? state.tr('فالو شدہ', 'Following') : state.tr('+ فالو کریں', '+ Follow')),
                                ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceAround,
                                children: [
                                  Column(children: [Text('$followersCount', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.deepOrange)), Text(state.tr('فالورز', 'Followers'), style: const TextStyle(fontSize: 11, color: Colors.grey))]),
                                  Column(children: [Text('${dealDocs.length}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)), Text(state.tr('ڈیلز', 'Deals'), style: const TextStyle(fontSize: 11, color: Colors.grey))]),
                                  Column(children: [Text('$totalLikes', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.red)), Text(state.tr('لائیکس', 'Likes'), style: const TextStyle(fontSize: 11, color: Colors.grey))]),
                                  Column(children: [const Text('4.9 ⭐', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)), Text(state.tr('ریٹنگ', 'Rating'), style: const TextStyle(fontSize: 11, color: Colors.grey))]),
                                ],
                              ),
                            ),
                            Text('📍 $shopCity • ${u['openTime'] ?? '10:00 AM'} - ${u['closeTime'] ?? '11:30 PM'}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w600)),
                            if (adda.isNotEmpty) Text('🚏 قریبی اڈا: $adda', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                            if (bazaar.isNotEmpty || landmark.isNotEmpty)
                              Text('🏪 $bazaar ($landmark)', style: const TextStyle(fontSize: 13)),
                            const SizedBox(height: 6),
                            Text(bio, style: const TextStyle(fontSize: 13.5)),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.chat, size: 16),
                                  label: Text(state.tr('لائیو چیٹ / ریٹ آفر', 'Live Chat / Offer')),
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => PreOrderNegotiationScreen(
                                        chatRoomId: '${state.userId}_$shopId',
                                        otherUserId: shopId,
                                        otherUserName: shopName,
                                        dealTitle: 'Shop Inquiry',
                                      ),
                                    ),
                                  ),
                                ),
                                if (mapLink.isNotEmpty)
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.map, size: 16, color: Colors.blue),
                                    label: Text(state.tr('گوگل میپ لوکیشن', 'Google Maps')),
                                    onPressed: () async {
                                      final uri = Uri.parse(mapLink);
                                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              const Divider(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(state.tr('🍽️ اس فوڈ پوائنٹ کی تمام ڈیلز:', '🍽️ All Food Point Deals:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              if (dealDocs.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(state.tr('اس دکان کی ابھی کوئی ڈیل پوسٹ نہیں ہوئی۔', 'No deals posted by this shop yet.')),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(10),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.62,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: dealDocs.length,
                  itemBuilder: (context, i) => VipDealGridCard(docId: dealDocs[i].id, deal: dealDocs[i].data()),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================================
// SAVED DEALS, CART & BOOKING
// ============================================================================

class SavedDealsScreen extends StatelessWidget {
  const SavedDealsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('❤️ پسندیدہ ڈیلز', '❤️ Saved Deals'))),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance.collection('deals').snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.docs.where((d) => state.savedDealIds.contains(d.id) && !state.suspendedShopIds.contains((d.data()['shopId'] ?? '').toString())).toList();
          if (docs.isEmpty) {
            return Center(child: Text(state.tr('آپ نے ابھی کسی ڈیل پر دل نہیں دبایا۔', 'No saved deals yet.')));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final doc = docs[i];
              final d = doc.data();
              return Card(
                child: ListTile(
                  title: Text(d['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${d['shopName']} • Rs. ${d['price']}'),
                  trailing: IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => state.toggleSaveDeal(doc.id)),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookingDetailsScreen(dealId: doc.id, deal: d))),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _promoCtrl = TextEditingController();
  late TextEditingController _addrCtrl;
  String _paymentMethod = 'Cash on Delivery (COD)';
  int _discount = 0;
  int _riderTip = 0;
  bool _useLoyaltyPoints = false;

  @override
  void initState() {
    super.initState();
    _addrCtrl = TextEditingController(text: context.read<AppState>().savedCustomerAddress);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    int subtotal = 0;
    for (final item in state.cart) {
      subtotal += item.unitPrice * item.qty;
    }
    final int delivery = state.cart.isEmpty ? 0 : (((state.cart.first.deal['delivery'] ?? 50) as num).toInt());
    final int pointsDiscount = (_useLoyaltyPoints && state.loyaltyPoints >= 20)
        ? state.loyaltyPoints.clamp(0, subtotal)
        : 0;
    final int total = (subtotal + delivery + _riderTip - _discount - pointsDiscount).clamp(0, 999999);

    return Scaffold(
      appBar: AppBar(title: Text(state.tr('🛒 میرا کارٹ', '🛒 My Cart'))),
      body: state.cart.isEmpty
          ? Center(child: Text(state.tr('کارٹ خالی ہے! ہوم فیڈ سے ڈیلز شامل کریں۔', 'Cart is empty! Add deals from Home feed.')))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('${state.tr('فوڈ پوائنٹ:', 'Food Point:')} ${state.cart.first.deal['shopName']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const Divider(),
                ...List.generate(state.cart.length, (i) {
                  final item = state.cart[i];
                  return ListTile(
                    title: Text('${item.deal['title']} (${item.variantLabel})'),
                    subtitle: Text('Rs. ${item.unitPrice} x ${item.qty}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(icon: const Icon(Icons.remove_circle), onPressed: () => state.updateCartQty(i, -1)),
                        Text('${item.qty}'),
                        IconButton(icon: const Icon(Icons.add_circle), onPressed: () => state.updateCartQty(i, 1)),
                      ],
                    ),
                  );
                }),
                const Divider(),
                Text(state.tr('💳 ادائیگی کا طریقہ منتخب کریں:', '💳 Select Payment Method:'), style: const TextStyle(fontWeight: FontWeight.bold)),
                Wrap(
                  spacing: 6,
                  children: ['Cash on Delivery (COD)', 'JazzCash / EasyPaisa / Bank'].map((m) {
                    return ChoiceChip(
                      label: Text(m, style: const TextStyle(fontSize: 11.5)),
                      selected: _paymentMethod == m,
                      onSelected: (_) => setState(() => _paymentMethod = m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                if (state.loyaltyPoints >= 20)
                  SwitchListTile(
                    title: Text(state.tr('🪙 لائلٹی پوائنٹس استعمال کریں (${state.loyaltyPoints} pts = Rs. ${state.loyaltyPoints} رعایت)', '🪙 Use Loyalty Coins (${state.loyaltyPoints} pts)')),
                    value: _useLoyaltyPoints,
                    onChanged: (v) => setState(() => _useLoyaltyPoints = v),
                  ),
                Text(state.tr('🛵 رائیڈر ٹپ / انعام (اختیاری):', '🛵 Rider Tip (Optional):'), style: const TextStyle(fontWeight: FontWeight.bold)),
                Wrap(
                  spacing: 8,
                  children: [0, 20, 50, 100].map((t) {
                    return ChoiceChip(
                      label: Text(t == 0 ? 'None' : '+Rs. $t'),
                      selected: _riderTip == t,
                      onSelected: (_) => setState(() => _riderTip = t),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _promoCtrl,
                        decoration: InputDecoration(labelText: state.tr('پرومو کوڈ (APNA50)', 'Promo Code (APNA50)'), border: const OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        final code = _promoCtrl.text.trim().toUpperCase();
                        setState(() => _discount = state.promoCodes[code] ?? 0);
                      },
                      child: Text(state.tr('لاگو کریں', 'Apply')),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _addrCtrl,
                  decoration: InputDecoration(labelText: state.tr('مکمل ڈیلیوری ایڈریس (گھر / اڈا / چک)', 'Complete Delivery Address (Home / Adda / Chak)'), border: const OutlineInputBorder()),
                ),
                const SizedBox(height: 14),
                Text('Subtotal: Rs. $subtotal | Delivery: Rs. $delivery | Tip: Rs. $_riderTip | Discount: Rs. ${_discount + pointsDiscount}'),
                Text('${state.tr('کل قابلِ ادا رقم:', 'Total Payable:')} Rs. $total', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.green)),
                const SizedBox(height: 14),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white, padding: const EdgeInsets.all(15)),
                  onPressed: () async {
                    final combinedTitle = state.cart.map((e) => '${e.deal['title']} [${e.variantLabel}] (x${e.qty})').join(', ');
                    final firstDeal = Map<String, dynamic>.from(state.cart.first.deal);
                    firstDeal['title'] = combinedTitle;
                    final otps = await state.placeOrder(
                      deal: firstDeal,
                      orderType: 'Home Delivery',
                      paymentMethod: _paymentMethod,
                      qty: 1,
                      subtotal: subtotal,
                      deliveryFee: delivery,
                      riderTip: _riderTip,
                      discount: _discount,
                      pointsUsed: pointsDiscount,
                      total: total,
                      advancePaid: 0,
                      address: _addrCtrl.text.trim(),
                      notes: 'Cart Multi-Item Order',
                    );
                    state.clearCart();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('✅ آرڈر لگ گیا! Delivery OTP: ${otps['deliveryOtp']}')),
                    );
                  },
                  child: Text(state.tr('آرڈر کنفرم کریں', 'Confirm Order'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ),
              ],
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
  String _paymentMethod = 'Cash on Delivery (COD)';
  int _qty = 1;
  int _selectedVariantIdx = 0;
  String _eventType = 'Birthday Party';
  int _guests = 25;
  DateTime _eventDate = DateTime.now().add(const Duration(days: 1));
  bool _balloonDecor = true;
  bool _ledLighting = true;
  bool _stageMusic = false;
  late TextEditingController _addressCtrl;
  final _notesCtrl = TextEditingController();
  final _promoCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();
  int _discount = 0;
  int _riderTip = 0;
  bool _useLoyaltyPoints = false;
  String? _slipBase64;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _addressCtrl = TextEditingController(text: context.read<AppState>().savedCustomerAddress);
  }

  Future<void> _pickPaymentSlip() async {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(source: ImageSource.gallery, maxWidth: 650, imageQuality: 55);
    if (file != null) {
      final bytes = await file.readAsBytes();
      setState(() => _slipBase64 = base64Encode(bytes));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final bool isSoldOut = widget.deal['inStock'] == false;
    final bool isBusy = widget.deal['isBusy'] == true;
    final int basePrice = ((widget.deal['price'] ?? 0) as num).toInt();
    final int origPrice = ((widget.deal['originalPrice'] ?? basePrice) as num).toInt();

    final List<JsonMap> variants = [
      {'label': 'Standard', 'price': basePrice},
      if (widget.deal['variants'] is List)
        ...(widget.deal['variants'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
    ];
    if (_selectedVariantIdx >= variants.length) _selectedVariantIdx = 0;
    final String activeVariantLabel = (variants[_selectedVariantIdx]['label'] ?? 'Standard').toString();
    final int activeUnitPrice = ((variants[_selectedVariantIdx]['price'] ?? basePrice) as num).toInt();

    final int delivery = _orderType == 'Home Delivery' ? ((widget.deal['delivery'] ?? 50) as num).toInt() : 0;

    int decorCost = 0;
    if (_orderType == 'Birthday / Event Hall') {
      if (_balloonDecor) decorCost += 2500;
      if (_ledLighting) decorCost += 2500;
      if (_stageMusic) decorCost += 5000;
    }

    final int subtotal = (activeUnitPrice * _qty) + decorCost;
    final int pointsDiscount = (_useLoyaltyPoints && state.loyaltyPoints >= 20)
        ? state.loyaltyPoints.clamp(0, subtotal)
        : 0;
    final int total = (subtotal + delivery + _riderTip - _discount - pointsDiscount).clamp(0, 999999);
    final double advance = _orderType == 'Birthday / Event Hall' ? (total * 0.30) : 0.0;
    final String shopId = (widget.deal['shopId'] ?? '').toString();

    final String sellerJc = (widget.deal['sellerJazzCashNo'] ?? '').toString();
    final String sellerEp = (widget.deal['sellerEasyPaisaNo'] ?? '').toString();
    final String sellerBank = (widget.deal['sellerBankDetails'] ?? '').toString();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.deal['title'] ?? ''),
        actions: [
          IconButton(
            icon: Icon(state.isLiked(widget.dealId) ? Icons.thumb_up : Icons.thumb_up_outlined, color: Colors.blue),
            onPressed: () => state.toggleLikeDeal(widget.dealId),
          ),
          IconButton(
            icon: const Icon(Icons.share, color: Colors.green),
            onPressed: () {
              Share.share('🔥 Apna Food Express: ${widget.deal['title']} صرف Rs. $activeUnitPrice میں! (${widget.deal['shopName']}, ${widget.deal['city']})');
            },
          ),
          IconButton(
            icon: const Icon(Icons.flag_outlined, color: Colors.red),
            onPressed: () => state.reportContent('deal', widget.dealId, 'Reported deal'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isSoldOut || isBusy)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.red.withOpacity(0.15), borderRadius: BorderRadius.circular(10)),
                child: Text(
                  isSoldOut
                      ? state.tr('⚠️ یہ ڈش ابھی Sold Out ہے، نیا آرڈر فی الحال بند ہے۔', '⚠️ This dish is currently Sold Out.')
                      : state.tr('⚠️ یہ فوڈ پوائنٹ ابھی Busy Mode میں ہے۔', '⚠️ This food point is currently Busy.'),
                  style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                ),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.deal['title'] ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PublicShopProfileScreen(
                            shopId: shopId,
                            shopName: (widget.deal['shopName'] ?? 'Food Point').toString(),
                            shopCity: (widget.deal['city'] ?? state.userCity).toString(),
                          ),
                        ),
                      ),
                      child: Text(
                        '🏪 ${widget.deal['shopName']} (${widget.deal['city']}) — پروفائل دیکھیں ↗',
                        style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.bold, decoration: TextDecoration.underline),
                      ),
                    ),
                    if ((widget.deal['shopAddaHub'] ?? '').toString().isNotEmpty)
                      Text('🚏 اڈا: ${widget.deal['shopAddaHub']}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                    if ((widget.deal['shopBazaarStreet'] ?? '').toString().isNotEmpty)
                      Text('📍 ${widget.deal['shopBazaarStreet']} (${widget.deal['shopLandmark'] ?? ''})', style: const TextStyle(fontSize: 12)),
                    Text('💰 Rs. $activeUnitPrice (اصل قیمت: Rs. $origPrice) • ڈیلیوری: Rs. ${widget.deal['delivery'] ?? 50}'),
                  ],
                ),
              ),
            ),
            if (variants.length > 1) ...[
              const SizedBox(height: 10),
              Text(state.tr('سائز / پلیٹ منتخب کریں (Select Size):', 'Select Size / Plate:'), style: const TextStyle(fontWeight: FontWeight.bold)),
              Wrap(
                spacing: 6,
                children: List.generate(variants.length, (idx) {
                  final v = variants[idx];
                  return ChoiceChip(
                    label: Text('${v['label']} (Rs. ${v['price']})'),
                    selected: _selectedVariantIdx == idx,
                    onSelected: (_) => setState(() => _selectedVariantIdx = idx),
                  );
                }),
              ),
            ],
            const SizedBox(height: 12),
            Text(state.tr('4 آرڈر طریقے منتخب کریں:', 'Select Order Mode:'), style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: ['Home Delivery', 'Self-Pickup', 'Book Table', 'Birthday / Event Hall'].map((t) {
                return ChoiceChip(
                  label: Text(t, style: const TextStyle(fontSize: 12)),
                  selected: _orderType == t,
                  onSelected: (_) => setState(() => _orderType = t),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Text(state.tr('💳 ادائیگی کا طریقہ:', '💳 Payment Method:'), style: const TextStyle(fontWeight: FontWeight.bold)),
            Wrap(
              spacing: 6,
              children: ['Cash on Delivery (COD)', 'JazzCash / EasyPaisa / Bank'].map((m) {
                return ChoiceChip(
                  label: Text(m, style: const TextStyle(fontSize: 11.5)),
                  selected: _paymentMethod == m,
                  onSelected: (_) => setState(() => _paymentMethod = m),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(state.tr('تعداد (Quantity):', 'Quantity:'), style: const TextStyle(fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    IconButton(onPressed: _qty > 1 ? () => setState(() => _qty--) : null, icon: const Icon(Icons.remove_circle)),
                    Text('$_qty', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    IconButton(onPressed: () => setState(() => _qty++), icon: const Icon(Icons.add_circle)),
                  ],
                ),
              ],
            ),
            if (_orderType == 'Home Delivery') ...[
              Text(state.tr('🛵 رائیڈر ٹپ / انعام:', '🛵 Rider Tip:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Wrap(
                spacing: 6,
                children: [0, 20, 50, 100].map((t) {
                  return ChoiceChip(
                    label: Text(t == 0 ? 'None' : '+Rs.$t', style: const TextStyle(fontSize: 11)),
                    selected: _riderTip == t,
                    onSelected: (_) => setState(() => _riderTip = t),
                  );
                }).toList(),
              ),
            ],
            if (_orderType == 'Birthday / Event Hall') ...[
              const Divider(),
              Text(state.tr('🎉 ایونٹ اور ڈیکوریشن کی تفصیل:', '🎉 Event & Decoration Options:'), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _eventType,
                decoration: const InputDecoration(labelText: 'Event Type', border: OutlineInputBorder()),
                items: ['Birthday Party', 'Family Dinner', 'Anniversary', 'Mehndi / Gathering']
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (v) => setState(() => _eventType = v ?? 'Birthday Party'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: Text('Guests: $_guests', style: const TextStyle(fontWeight: FontWeight.bold))),
                  IconButton(onPressed: _guests > 10 ? () => setState(() => _guests -= 5) : null, icon: const Icon(Icons.remove)),
                  IconButton(onPressed: () => setState(() => _guests += 5), icon: const Icon(Icons.add)),
                  TextButton.icon(
                    icon: const Icon(Icons.calendar_today, size: 16),
                    label: Text('${_eventDate.day}/${_eventDate.month}/${_eventDate.year}'),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _eventDate,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) setState(() => _eventDate = picked);
                    },
                  ),
                ],
              ),
              CheckboxListTile(title: const Text('Basic Balloon Decor (+Rs. 2,500)'), value: _balloonDecor, onChanged: (v) => setState(() => _balloonDecor = v ?? false)),
              CheckboxListTile(title: const Text('Theme LED Lighting (+Rs. 2,500)'), value: _ledLighting, onChanged: (v) => setState(() => _ledLighting = v ?? false)),
              CheckboxListTile(title: const Text('Stage Setup & Music (+Rs. 5,000)'), value: _stageMusic, onChanged: (v) => setState(() => _stageMusic = v ?? false)),
              OutlinedButton.icon(
                icon: const Icon(Icons.upload_file),
                label: Text(_slipBase64 == null ? state.tr('30% ایڈوانس سلِپ اپ لوڈ کریں', 'Upload 30% Advance Slip') : '✅ Slip Selected'),
                onPressed: _pickPaymentSlip,
              ),
            ],
            if (state.loyaltyPoints >= 20)
              SwitchListTile(
                title: Text(state.tr('🪙 لائلٹی پوائنٹس استعمال کریں (${state.loyaltyPoints} pts)', '🪙 Redeem Loyalty Points (${state.loyaltyPoints} pts)')),
                value: _useLoyaltyPoints,
                onChanged: (v) => setState(() => _useLoyaltyPoints = v),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _promoCtrl,
                    decoration: InputDecoration(labelText: state.tr('پرومو کوڈ', 'Promo Code'), border: const OutlineInputBorder(), isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    final code = _promoCtrl.text.trim().toUpperCase();
                    setState(() => _discount = state.promoCodes[code] ?? 0);
                  },
                  child: Text(state.tr('لاگو', 'Apply')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _addressCtrl,
              decoration: InputDecoration(labelText: state.tr('مکمل پتا (چک / گلی / اڈا)', 'Complete Address (Chak / Street / Adda)'), border: const OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesCtrl,
              decoration: InputDecoration(labelText: state.tr('خاص ہدایات', 'Special Instructions'), border: const OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.deepOrange.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Subtotal: Rs. $subtotal | Delivery: Rs. $delivery | Tip: Rs. $_riderTip | Discount: Rs. ${_discount + pointsDiscount}'),
                  Text('${state.tr('کل بل:', 'Total Bill:')} Rs. $total', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                  if (_orderType == 'Birthday / Event Hall' || _orderType == 'Book Table' || _paymentMethod != 'Cash on Delivery (COD)')
                    Text(
                      '${_orderType == 'Birthday / Event Hall' ? "30% Advance: Rs. ${advance.toStringAsFixed(0)}\n" : ""}'
                      '${sellerJc.isNotEmpty ? "📲 JazzCash: $sellerJc  " : ""}'
                      '${sellerEp.isNotEmpty ? "| EasyPaisa: $sellerEp\n" : ""}'
                      '${sellerBank.isNotEmpty ? "🏦 Bank: $sellerBank" : ""}',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 12),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.handshake, color: Colors.deepOrange),
              label: Text(state.tr('دکاندار کو اپنا ریٹ آفر بھیجیں / لائیو چیٹ', 'Send Rate Offer / Live Chat')),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PreOrderNegotiationScreen(
                      chatRoomId: '${state.userId}_$shopId',
                      otherUserId: shopId,
                      otherUserName: (widget.deal['shopName'] ?? 'Food Point').toString(),
                      dealTitle: '${widget.deal['title']} ($activeVariantLabel)',
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
                onPressed: (_submitting || isSoldOut || isBusy)
                    ? null
                    : () async {
                        setState(() => _submitting = true);
                        final dCopy = Map<String, dynamic>.from(widget.deal);
                        dCopy['dealId'] = widget.dealId;
                        dCopy['title'] = '${widget.deal['title']} [$activeVariantLabel]';
                        final extraNote = _orderType == 'Birthday / Event Hall'
                            ? '$_eventType ($_guests Guests, ${_eventDate.day}/${_eventDate.month}) • ${_notesCtrl.text}'
                            : _notesCtrl.text;
                        final otps = await state.placeOrder(
                          deal: dCopy,
                          orderType: _orderType,
                          paymentMethod: _paymentMethod,
                          qty: _qty,
                          subtotal: subtotal,
                          deliveryFee: delivery,
                          riderTip: _riderTip,
                          discount: _discount,
                          pointsUsed: pointsDiscount,
                          total: total,
                          advancePaid: advance,
                          address: _addressCtrl.text.trim(),
                          notes: extraNote,
                          slipBase64: _slipBase64,
                        );
                        if (!mounted) return;
                        setState(() => _submitting = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('✅ آرڈر کنفرم! Delivery OTP: ${otps['deliveryOtp']}')),
                        );
                        Navigator.pop(context);
                      },
                child: Text(_submitting ? '...' : state.tr('آرڈر کنفرم کریں اور OTP لیں', 'Confirm Order & Get OTP'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            const Divider(height: 28),
            Text(state.tr('💬 لائیو کمنٹس:', '💬 Live Comments:'), style: const TextStyle(fontWeight: FontWeight.bold)),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _commentCtrl,
                    decoration: InputDecoration(hintText: state.tr('کمنٹ لکھیں...', 'Write a comment...'), border: const OutlineInputBorder(), isDense: true),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send, color: Colors.deepOrange),
                  onPressed: () {
                    state.addComment(widget.dealId, _commentCtrl.text);
                    _commentCtrl.clear();
                  },
                ),
              ],
            ),
            StreamBuilder<FireSnap>(
              stream: FirebaseFirestore.instance.collection('deals').doc(widget.dealId).collection('comments').orderBy('createdAt', descending: true).snapshots(),
              builder: (_, snap) {
                final cDocs = snap.data?.docs ?? [];
                return Column(
                  children: cDocs.map((c) {
                    final cd = c.data();
                    return ListTile(
                      dense: true,
                      title: Text(cd['userName'] ?? 'User', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${cd['text'] ?? ''}\n🕒 ${formatTimestampReadable(cd['createdAt'])}'),
                      isThreeLine: true,
                      trailing: IconButton(
                        icon: const Icon(Icons.flag, size: 16, color: Colors.grey),
                        onPressed: () => state.reportContent('comment', c.id, cd['text'] ?? ''),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// ORDER TRACKER
// ============================================================================

class OrderTrackerScreen extends StatelessWidget {
  const OrderTrackerScreen({super.key});

  void _showPostDeliveryRating(BuildContext context, String orderId, String dealId) {
    double rating = 5.0;
    final revCtrl = TextEditingController();
    final state = context.read<AppState>();
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(state.tr('⭐ کھانے اور رائیڈر کی ریٹنگ دیں', '⭐ Rate Food & Delivery')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Slider(
                value: rating,
                min: 1,
                max: 5,
                divisions: 8,
                label: '$rating ⭐',
                onChanged: (v) => setSt(() => rating = v),
              ),
              TextField(
                controller: revCtrl,
                decoration: InputDecoration(labelText: state.tr('اپنا تجربہ لکھیں', 'Write your review')),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                await state.rateDealAndRider(dealId, orderId, rating, revCtrl.text);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(state.tr('جمع کریں', 'Submit')),
            ),
          ],
        ),
      ),
    );
  }

  void _openCancelReasonDialog(BuildContext context, String orderId, String shopId, String dealTitle) {
    final state = context.read<AppState>();
    String selectedReason = 'غلطی سے آرڈر لگ گیا (Ordered by mistake)';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(state.tr('❌ آرڈر منسوخ کرنے کی وجہ چنیں', '❌ Select Cancellation Reason')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              'غلطی سے آرڈر لگ گیا (Ordered by mistake)',
              'پتہ تبدیل کرنا ہے (Need to change address)',
              'دیر ہو رہی ہے (Taking too long)',
              'اب ضرورت نہیں رہی (No longer needed)',
            ].map((r) => RadioListTile<String>(
              title: Text(r, style: const TextStyle(fontSize: 13)),
              value: r,
              groupValue: selectedReason,
              onChanged: (v) => setSt(() => selectedReason = v ?? selectedReason),
            )).toList(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Back')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
              onPressed: () async {
                Navigator.pop(ctx);
                await state.cancelOrderByCustomer(orderId, shopId, dealTitle, cancelReason: selectedReason);
              },
              child: Text(state.tr('آرڈر منسوخ کریں', 'Confirm Cancel')),
            ),
          ],
        ),
      ),
    );
  }

  void _openRefundDisputeDialog(BuildContext context, String orderId, String dealTitle) {
    final reasonCtrl = TextEditingController();
    final state = context.read<AppState>();
    String? proofB64;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(state.tr('⚠️ شکایت / ریفنڈ کلیم', '⚠️ Report Issue / Refund Claim')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: reasonCtrl,
                maxLines: 3,
                decoration: InputDecoration(labelText: state.tr('مسئلہ بیان کریں (غلط آئٹم / دیر / کوالٹی)', 'Describe issue (Wrong item / Late / Quality)')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.camera_alt),
                label: Text(proofB64 == null ? state.tr('ثبوت کی تصویر لگائیں', 'Attach Photo Proof') : '✅ Photo Attached'),
                onPressed: () async {
                  final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, imageQuality: 55);
                  if (f != null) {
                    final b = await f.readAsBytes();
                    setSt(() => proofB64 = base64Encode(b));
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
              onPressed: () async {
                if (reasonCtrl.text.trim().isEmpty) return;
                await state.reportContent('refund_claim', orderId, '$dealTitle: ${reasonCtrl.text.trim()}', imageB64: proofB64);
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(state.tr('✅ آپ کی شکایت ایڈمن کو بھیج دی گئی ہے!', '✅ Dispute sent to Admin!'))),
                  );
                }
              },
              child: Text(state.tr('بھیجیں', 'Submit Claim')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('📦 میرے لائیو آرڈرز', '📦 My Live Orders'))),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance.collection('orders').where('customerId', isEqualTo: state.userId).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = List<QueryDocumentSnapshot<JsonMap>>.from(snapshot.data!.docs)
            ..sort((a, b) {
              final tA = a.data()['createdAt'] is Timestamp ? (a.data()['createdAt'] as Timestamp).millisecondsSinceEpoch : 0;
              final tB = b.data()['createdAt'] is Timestamp ? (b.data()['createdAt'] as Timestamp).millisecondsSinceEpoch : 0;
              return tB.compareTo(tA);
            });
          if (docs.isEmpty) return Center(child: Text(state.tr('ابھی تک کوئی آرڈر نہیں لگایا گیا۔', 'No orders placed yet.')));

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final doc = docs[i];
              final o = doc.data();
              final String status = (o['status'] ?? 'Placed').toString();
              final String timeStr = formatTimestampReadable(o['createdAt']);
              int step = 0;
              if (status == 'Preparing') step = 1;
              if (status == 'On the Way') step = 2;
              if (status == 'Delivered') step = 3;

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('${o['dealTitle']} (x${o['qty']})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                          Chip(label: Text(status)),
                        ],
                      ),
                      Text('🕒 $timeStr', style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                      Text('🏪 ${o['shopName']} • Total: Rs. ${o['total']} (${o['paymentMethod'] ?? 'COD'})'),
                      Text('📍 ${o['address'] ?? ''}', style: const TextStyle(fontSize: 12)),
                      if (status == 'Preparing' || status == 'On the Way')
                        Text('⏱️ متوقع تیاری و ڈیلیوری وقت: ${o['prepMinutes'] ?? 120} منٹ', style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 12)),
                      Text('🔐 Delivery OTP: ${o['deliveryOtp'] ?? '1234'}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                      const SizedBox(height: 8),
                      if (status != 'Cancelled')
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: ['Placed', 'Preparing', 'On the Way', 'Delivered'].asMap().entries.map((e) {
                            final active = e.key <= step;
                            return Column(
                              children: [
                                Icon(active ? Icons.check_circle : Icons.radio_button_unchecked, color: active ? Colors.green : Colors.grey, size: 18),
                                Text(e.value, style: TextStyle(fontSize: 10, color: active ? Colors.green : Colors.grey)),
                              ],
                            );
                          }).toList(),
                        ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (status == 'Delivered' && o['isRated'] != true)
                            ElevatedButton.icon(
                              icon: const Icon(Icons.star, size: 16),
                              label: Text(state.tr('ریٹنگ دیں', 'Rate Order')),
                              onPressed: () => _showPostDeliveryRating(context, doc.id, (o['dealId'] ?? '').toString()),
                            ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.refresh, size: 16),
                            label: Text(state.tr('دوبارہ آرڈر', 'Reorder')),
                            onPressed: () async {
                              await state.placeOrder(
                                deal: {
                                  'dealId': o['dealId'] ?? '',
                                  'title': o['dealTitle'],
                                  'shopId': o['shopId'],
                                  'shopName': o['shopName'],
                                  'price': o['total'],
                                  'delivery': 0,
                                },
                                orderType: o['orderType'] ?? 'Home Delivery',
                                paymentMethod: (o['paymentMethod'] ?? 'Cash on Delivery (COD)').toString(),
                                qty: 1,
                                subtotal: ((o['total'] ?? 0) as num).toInt(),
                                deliveryFee: 0,
                                riderTip: 0,
                                discount: 0,
                                pointsUsed: 0,
                                total: ((o['total'] ?? 0) as num).toInt(),
                                advancePaid: 0,
                                address: (o['address'] ?? state.userCity).toString(),
                                notes: '1-Tap Reorder',
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ دوبارہ آرڈر لگ گیا!')));
                            },
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.share, size: 16, color: Colors.green),
                            label: const Text('WhatsApp رسید'),
                            onPressed: () {
                              Share.share('🧾 Apna Food Express Invoice\nItem: ${o['dealTitle']}\nShop: ${o['shopName']}\nTotal: Rs. ${o['total']}\nTime: $timeStr\nStatus: $status\nOTP: ${o['deliveryOtp']}');
                            },
                          ),
                          if (status == 'Delivered')
                            TextButton.icon(
                              icon: const Icon(Icons.report_problem, size: 16, color: Colors.red),
                              label: Text(state.tr('شکایت / ریفنڈ', 'Refund Claim'), style: const TextStyle(color: Colors.red)),
                              onPressed: () => _openRefundDisputeDialog(context, doc.id, (o['dealTitle'] ?? '').toString()),
                            ),
                          if (status == 'Placed')
                            TextButton(
                              onPressed: () => _openCancelReasonDialog(context, doc.id, (o['shopId'] ?? '').toString(), (o['dealTitle'] ?? '').toString()),
                              child: Text(state.tr('آرڈر منسوخ', 'Cancel'), style: const TextStyle(color: Colors.red)),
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
    );
  }
}

// ============================================================================
// CHAT THREADS, ANTI-BYPASS NUMBER LOCK (PRE-ORDER), WALLPAPER & TICK COLORS
// ============================================================================

class PreOrderChatListScreen extends StatelessWidget {
  const PreOrderChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('💬 الگ الگ لائیو چیٹ تھریڈز', '💬 Separate Live Chat Threads'))),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance.collection('chats').where('participants', arrayContains: state.userId).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = List<QueryDocumentSnapshot<JsonMap>>.from(snapshot.data!.docs)
            ..sort((a, b) {
              final tA = a.data()['updatedAt'] is Timestamp ? (a.data()['updatedAt'] as Timestamp).millisecondsSinceEpoch : 0;
              final tB = b.data()['updatedAt'] is Timestamp ? (b.data()['updatedAt'] as Timestamp).millisecondsSinceEpoch : 0;
              return tB.compareTo(tA);
            });
          if (docs.isEmpty) {
            return Center(child: Text(state.tr('ابھی کسی دکان یا کسٹمر سے چیٹ شروع نہیں ہوئی۔', 'No chat threads yet.')));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(10),
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final doc = docs[i];
              final d = doc.data();
              final bool isCustomer = state.userRole == 'customer';
              final String threadTitle = isCustomer ? (d['shopName'] ?? 'Food Point') : (d['customerName'] ?? 'Customer');
              final bool hasUnread = d['lastSenderId'] != null && d['lastSenderId'] != state.userId && d['hasUnread'] == true;
              final String timeStr = formatTimestampReadable(d['updatedAt']);

              return Card(
                elevation: 2,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isCustomer ? Colors.deepOrange : Colors.blue,
                    child: Icon(isCustomer ? Icons.store : Icons.person, color: Colors.white),
                  ),
                  title: Row(
                    children: [
                      Expanded(child: Text(threadTitle, style: const TextStyle(fontWeight: FontWeight.bold))),
                      if (hasUnread)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(10)),
                          child: const Text('New', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                    ],
                  ),
                  subtitle: Text('${d['dealTitle'] ?? ''}\n${d['lastMessage'] ?? ''}\n🕒 $timeStr', maxLines: 3, overflow: TextOverflow.ellipsis),
                  isThreeLine: true,
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {
                    doc.reference.update({'hasUnread': false});
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PreOrderNegotiationScreen(
                          chatRoomId: doc.id,
                          otherUserId: isCustomer ? (d['shopId'] ?? '') : (d['customerId'] ?? ''),
                          otherUserName: threadTitle,
                          dealTitle: d['dealTitle'] ?? '',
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
    );
  }
}

class PreOrderNegotiationScreen extends StatefulWidget {
  final String chatRoomId;
  final String otherUserId;
  final String otherUserName;
  final String dealTitle;

  const PreOrderNegotiationScreen({
    super.key,
    required this.chatRoomId,
    required this.otherUserId,
    required this.otherUserName,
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
  bool _isPaused = false;
  String? _currentRecPath;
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
        'shopId': state.userRole == 'seller' ? state.userId : widget.otherUserId,
        'shopName': state.userRole == 'seller' ? state.userName : widget.otherUserName,
        'dealTitle': widget.dealTitle,
        'lastMessage': 'گفتگو شروع ہوئی',
        'lastSenderId': state.userId,
        'hasUnread': false,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  void _openChatAppearanceDialog() {
    final state = context.read<AppState>();
    String selWallpaper = state.chatWallpaperKey;
    String selTick = state.chatTickColorKey;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(state.tr('🎨 چیٹ وال پیپر اور ٹک کلر سیٹنگز', '🎨 Chat Wallpaper & Tick Color')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(state.tr('چیٹ وال پیپر منتخب کریں:', 'Select Chat Wallpaper:'), style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: kChatWallpaperPresets.entries.map((e) {
                    return ChoiceChip(
                      avatar: CircleAvatar(backgroundColor: e.value, radius: 8),
                      label: Text(e.key, style: const TextStyle(fontSize: 11)),
                      selected: selWallpaper == e.key,
                      onSelected: (_) => setSt(() => selWallpaper = e.key),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text(state.tr('ڈبل ٹک (✓✓) کا رنگ منتخب کریں:', 'Select Double Tick (✓✓) Color:'), style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: kChatTickColorPresets.entries.map((e) {
                    return ChoiceChip(
                      avatar: Icon(Icons.done_all, color: e.value, size: 16),
                      label: Text(e.key, style: const TextStyle(fontSize: 11)),
                      selected: selTick == e.key,
                      onSelected: (_) => setSt(() => selTick = e.key),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                await state.updateChatStyle(selWallpaper, selTick);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(state.tr('محفوظ کریں', 'Apply Style')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendTextMessage({String? customText, bool hasConfirmedOrder = false}) async {
    final text = (customText ?? _msgCtrl.text).trim();
    if (text.isEmpty) return;
    final state = context.read<AppState>();

    if (!hasConfirmedOrder && containsBlockedExternalContact(text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red[800],
          duration: const Duration(seconds: 4),
          content: Text(
            state.tr(
              '⚠️ آرڈر کنفرم ہونے سے پہلے موبائل نمبر یا واٹس ایپ شیئر کرنا ممنوع ہے! آرڈر لگانے کے بعد نمبر شیئر ہو سکے گا۔',
              '⚠️ Sharing phone numbers or WhatsApp before order confirmation is blocked! You can share contact after confirming an order.',
            ),
          ),
        ),
      );
      return;
    }

    if (customText == null) _msgCtrl.clear();
    final roomRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatRoomId);

    await roomRef.collection('messages').add({
      'senderId': state.userId,
      'senderName': state.userName,
      'type': 'text',
      'text': text,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await roomRef.set({
      'lastMessage': text,
      'lastSenderId': state.userId,
      'hasUnread': true,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await state.pushNotification(widget.otherUserId, '💬 نیا پیغام از ${state.userName}', text);
  }

  void _openCustomRateOfferDialog({bool isCounter = false}) {
    final state = context.read<AppState>();
    final itemCtrl = TextEditingController(text: widget.dealTitle);
    final qtyCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController();
    final noteCtrl = TextEditingController(text: state.savedCustomerAddress);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isCounter ? state.tr('🔄 جوابی ریٹ پیشکش بھیجیں', '🔄 Send Counter Offer') : state.tr('🤝 کسٹم ریٹ ریکویسٹ بھیجیں', '🤝 Send Custom Rate Request')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: itemCtrl, decoration: InputDecoration(labelText: state.tr('آئٹم / ڈیل کا نام', 'Item / Deal Name'))),
              TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: state.tr('تعداد (Quantity)', 'Quantity'))),
              TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: state.tr('آپ کا مجوزہ کل ریٹ (Rs.)', 'Your Proposed Total Price (Rs.)'))),
              TextField(controller: noteCtrl, decoration: InputDecoration(labelText: state.tr('تفصیل / ڈلیوری پتہ', 'Details / Delivery Address'))),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
            onPressed: () async {
              final offerPrice = int.tryParse(priceCtrl.text.trim()) ?? 0;
              if (offerPrice <= 0) return;
              Navigator.pop(ctx);
              final roomRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatRoomId);
              await roomRef.collection('messages').add({
                'senderId': state.userId,
                'senderName': state.userName,
                'type': 'offer',
                'offerTitle': itemCtrl.text.trim(),
                'offerQty': int.tryParse(qtyCtrl.text.trim()) ?? 1,
                'offerPrice': offerPrice,
                'offerNote': noteCtrl.text.trim(),
                'offerStatus': 'Pending',
                'isRead': false,
                'createdAt': FieldValue.serverTimestamp(),
              });
              await roomRef.set({
                'lastMessage': '🤝 ریٹ آفر: Rs. $offerPrice',
                'lastSenderId': state.userId,
                'hasUnread': true,
                'updatedAt': FieldValue.serverTimestamp(),
              }, SetOptions(merge: true));
              await state.pushNotification(widget.otherUserId, '🤝 نئی ریٹ آفر موصول ہوئی!', '${state.userName} نے ${itemCtrl.text} کے لیے Rs. $offerPrice کی پیشکش بھیجی ہے۔');
            },
            child: Text(state.tr('پیشکش بھیجیں', 'Send Offer')),
          ),
        ],
      ),
    );
  }

  Future<void> _respondToOffer(String msgId, JsonMap msgData, String decision) async {
    final state = context.read<AppState>();
    final roomRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatRoomId);
    await roomRef.collection('messages').doc(msgId).update({'offerStatus': decision});

    if (decision == 'Accepted') {
      final int p = ((msgData['offerPrice'] ?? 0) as num).toInt();
      final int q = ((msgData['offerQty'] ?? 1) as num).toInt();
      final String title = (msgData['offerTitle'] ?? widget.dealTitle).toString();

      await FirebaseFirestore.instance.collection('orders').add({
        'dealTitle': '$title (Custom Offer)',
        'shopId': state.userRole == 'seller' ? state.userId : widget.otherUserId,
        'shopName': state.userRole == 'seller' ? state.userName : widget.otherUserName,
        'customerId': state.userRole == 'customer' ? state.userId : widget.otherUserId,
        'customerName': state.userRole == 'customer' ? state.userName : widget.otherUserName,
        'customerPhone': state.userPhone,
        'city': state.userCity,
        'orderType': 'Custom Offer Order',
        'paymentMethod': 'Cash on Delivery (COD)',
        'qty': q,
        'subtotal': p,
        'deliveryFee': 0,
        'riderTip': 0,
        'discount': 0,
        'pointsUsed': 0,
        'total': p,
        'advancePaid': 0,
        'sellerCommission': p * (state.sellerCommissionPercent / 100.0),
        'commissionDeducted': false,
        'address': (msgData['offerNote'] ?? state.userCity).toString(),
        'notes': 'Accepted via Chat Offer',
        'pickupOtp': (Random().nextInt(9000) + 1000).toString(),
        'deliveryOtp': (Random().nextInt(9000) + 1000).toString(),
        'prepMinutes': 120,
        'status': 'Placed',
        'createdAt': FieldValue.serverTimestamp(),
      });

      await _sendTextMessage(
        customText: '✅ پیشکش منظور کر لی گئی! آرڈر کنفرم ہو گیا ہے، اب ڈیلیوری کے لیے رابطہ کر سکتے ہیں۔',
        hasConfirmedOrder: true,
      );
    } else {
      await _sendTextMessage(customText: '❌ معذرت، یہ ریٹ منظور نہیں ہو سکا۔', hasConfirmedOrder: false);
    }
  }

  Future<void> _startRecording() async {
    if (await _recorder.hasPermission()) {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000), path: path);
      setState(() {
        _isRecording = true;
        _isPaused = false;
        _currentRecPath = path;
      });
    }
  }

  Future<void> _pauseOrResumeRecording() async {
    if (!_isRecording) return;
    if (_isPaused) {
      await _recorder.resume();
      setState(() => _isPaused = false);
    } else {
      await _recorder.pause();
      setState(() => _isPaused = true);
    }
  }

  Future<void> _deleteRecording() async {
    if (!_isRecording) return;
    await _recorder.stop();
    if (_currentRecPath != null) {
      try {
        final f = File(_currentRecPath!);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    setState(() {
      _isRecording = false;
      _isPaused = false;
      _currentRecPath = null;
    });
  }

  Future<void> _sendRecording() async {
    if (!_isRecording) return;
    final state = context.read<AppState>();
    final path = await _recorder.stop();
    setState(() {
      _isRecording = false;
      _isPaused = false;
      _currentRecPath = null;
    });
    if (path != null) {
      final bytes = await File(path).readAsBytes();
      final roomRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatRoomId);
      await roomRef.collection('messages').add({
        'senderId': state.userId,
        'senderName': state.userName,
        'type': 'voice',
        'audioBase64': base64Encode(bytes),
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await roomRef.set({
        'lastMessage': '🎤 وائس میسج',
        'lastSenderId': state.userId,
        'hasUnread': true,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await state.pushNotification(widget.otherUserId, '🎤 نیا وائس میسج از ${state.userName}', 'آپ کو ایک نیا وائس نوٹ موصول ہوا ہے۔');
    }
  }

  Future<void> _playVoice(String msgId, String b64) async {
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
    final messagesRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatRoomId).collection('messages').orderBy('createdAt');
    final Color bgWallpaper = state.isDarkMode
        ? const Color(0xFF121212)
        : (kChatWallpaperPresets[state.chatWallpaperKey] ?? const Color(0xFFFFF8EE));
    final Color tickActiveColor = kChatTickColorPresets[state.chatTickColorKey] ?? Colors.blue;
    final String custId = state.userRole == 'customer' ? state.userId : widget.otherUserId;
    final String shopId = state.userRole == 'seller' ? state.userId : widget.otherUserId;

    return StreamBuilder<FireSnap>(
      stream: FirebaseFirestore.instance
          .collection('orders')
          .where('customerId', isEqualTo: custId)
          .where('shopId', isEqualTo: shopId)
          .snapshots(),
      builder: (context, orderSnap) {
        final bool hasConfirmedOrder = (orderSnap.data?.docs ?? []).any((d) {
          final st = (d.data()['status'] ?? '').toString();
          return st == 'Placed' || st == 'Preparing' || st == 'On the Way' || st == 'Delivered';
        });

        return Scaffold(
          backgroundColor: bgWallpaper,
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.otherUserName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Text(
                  hasConfirmedOrder
                      ? state.tr('✅ آرڈر کنفرم: ڈیلیوری رابطہ و نمبر شیئرنگ کھلا ہے', '✅ Order Confirmed: Contact Sharing Unlocked')
                      : state.tr('🔒 آرڈر کنفرم ہونے تک نمبر شیئرنگ بند ہے', '🔒 Numbers Blocked Until Order Confirmed'),
                  style: TextStyle(fontSize: 11, color: hasConfirmedOrder ? Colors.green : Colors.deepOrange),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Chat Theme & Tick Color',
                icon: const Icon(Icons.color_lens, color: Colors.deepOrange),
                onPressed: _openChatAppearanceDialog,
              ),
              IconButton(
                icon: const Icon(Icons.flag_outlined, color: Colors.red),
                onPressed: () => state.reportContent('chat', widget.chatRoomId, 'Reported user'),
              ),
            ],
          ),
          body: Column(
            children: [
              Container(
                color: Colors.deepOrange.withOpacity(0.1),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
                        icon: const Icon(Icons.handshake, size: 18),
                        label: Text(state.tr('🤝 کسٹم ریٹ پیشکش بھیجیں', '🤝 Send Custom Rate Offer')),
                        onPressed: () => _openCustomRateOfferDialog(isCounter: false),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: StreamBuilder<FireSnap>(
                  stream: messagesRef.snapshots(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                    final docs = snapshot.data!.docs;
                    for (final doc in docs) {
                      if (doc.data()['senderId'] != state.userId && doc.data()['isRead'] == false) {
                        doc.reference.update({'isRead': true});
                      }
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: docs.length,
                      itemBuilder: (_, i) {
                        final doc = docs[i];
                        final m = doc.data();
                        final bool isMe = m['senderId'] == state.userId;
                        final String msgTime = formatTimestampReadable(m['createdAt']);

                        if (m['type'] == 'offer') {
                          final String offerStatus = (m['offerStatus'] ?? 'Pending').toString();
                          return Card(
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            shape: RoundedRectangleBorder(side: const BorderSide(color: Colors.deepOrange), borderRadius: BorderRadius.circular(12)),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('🤝 ${m['offerTitle']} (x${m['offerQty']})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                      Chip(label: Text(offerStatus)),
                                    ],
                                  ),
                                  Text('مجوزہ کل ریٹ: Rs. ${m['offerPrice']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.green)),
                                  if ((m['offerNote'] ?? '').toString().isNotEmpty) Text('تفصیل: ${m['offerNote']}'),
                                  Text('🕒 $msgTime', style: const TextStyle(fontSize: 10.5, color: Colors.grey)),
                                  if (!isMe && offerStatus == 'Pending') ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                                          onPressed: () => _respondToOffer(doc.id, m, 'Accepted'),
                                          child: Text(state.tr('منظور کریں', 'Accept')),
                                        ),
                                        OutlinedButton(
                                          onPressed: () => _openCustomRateOfferDialog(isCounter: true),
                                          child: Text(state.tr('نیا ریٹ بھیجیں', 'Counter')),
                                        ),
                                        TextButton(
                                          onPressed: () => _respondToOffer(doc.id, m, 'Declined'),
                                          child: Text(state.tr('مسترد', 'Decline'), style: const TextStyle(color: Colors.red)),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        }

                        final bool isDarkCanvas = state.isDarkMode || state.chatWallpaperKey == 'Midnight Dark';
                        final Color myBubbleColor = isDarkCanvas ? const Color(0xFF4E2600) : const Color(0xFFFFE0B2);
                        final Color otherBubbleColor = isDarkCanvas ? const Color(0xFF26262A) : Colors.white;
                        final Color textColor = isDarkCanvas ? Colors.white : Colors.black87;

                        return Align(
                          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isMe ? myBubbleColor : otherBubbleColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.black12),
                            ),
                            child: Column(
                              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                              children: [
                                if (m['type'] == 'voice')
                                  InkWell(
                                    onTap: () => _playVoice(doc.id, m['audioBase64'] ?? ''),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(_playingMsgId == doc.id ? Icons.stop : Icons.play_arrow, color: Colors.deepOrange),
                                        Text(state.tr('وائس نوٹ سنیں', 'Play Voice Note'), style: TextStyle(color: textColor)),
                                      ],
                                    ),
                                  )
                                else
                                  Text(m['text'] ?? '', style: TextStyle(color: textColor)),
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(msgTime, style: TextStyle(fontSize: 9.5, color: isDarkCanvas ? Colors.white60 : Colors.black54)),
                                    if (isMe) ...[
                                      const SizedBox(width: 4),
                                      Icon(Icons.done_all, size: 15, color: m['isRead'] == true ? tickActiveColor : Colors.grey),
                                    ],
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
              if (_isRecording)
                Container(
                  color: Colors.red.withOpacity(0.15),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      Icon(_isPaused ? Icons.pause_circle : Icons.fiber_manual_record, color: Colors.red),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _isPaused ? state.tr('ریکارڈنگ رُکی ہوئی ہے...', 'Recording Paused...') : state.tr('آواز ریکارڈ ہو رہی ہے...', 'Recording Voice...'),
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
                        ),
                      ),
                      IconButton(tooltip: 'Delete Voice', icon: const Icon(Icons.delete, color: Colors.red), onPressed: _deleteRecording),
                      IconButton(tooltip: _isPaused ? 'Resume' : 'Pause', icon: Icon(_isPaused ? Icons.play_arrow : Icons.pause, color: Colors.orange), onPressed: _pauseOrResumeRecording),
                      CircleAvatar(
                        backgroundColor: Colors.green,
                        child: IconButton(icon: const Icon(Icons.send, color: Colors.white), onPressed: _sendRecording),
                      ),
                    ],
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: Colors.deepOrange.withOpacity(0.2),
                        child: IconButton(icon: const Icon(Icons.mic, color: Colors.deepOrange), onPressed: _startRecording),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _msgCtrl,
                          decoration: InputDecoration(
                            filled: true,
                            hintText: state.tr('پیغام لکھیں...', 'Type a message...'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      CircleAvatar(
                        backgroundColor: const Color(0xFFFF5722),
                        child: IconButton(
                          icon: const Icon(Icons.send, color: Colors.white),
                          onPressed: () => _sendTextMessage(hasConfirmedOrder: hasConfirmedOrder),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// VIP SELLER DASHBOARD (2-HOUR AUTO-SETTLEMENT EXCLUDING CANCELLED + HISTORY)
// ============================================================================

class SellerDashboardScreen extends StatefulWidget {
  const SellerDashboardScreen({super.key});

  @override
  State<SellerDashboardScreen> createState() => _SellerDashboardScreenState();
}

class _SellerDashboardScreenState extends State<SellerDashboardScreen> {
  final _tidCtrl = TextEditingController();
  final _topupAmtCtrl = TextEditingController(text: '500');
  Timer? _autoRefreshTimer;

  @override
  void initState() {
    super.initState();
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _tidCtrl.dispose();
    _topupAmtCtrl.dispose();
    super.dispose();
  }

  void _openEditShopProfileDialog() {
    final state = context.read<AppState>();
    final bioCtrl = TextEditingController(text: state.shopBio);
    final addaCtrl = TextEditingController(text: state.shopAddaHub);
    final bazaarCtrl = TextEditingController(text: state.shopBazaarStreet);
    final landmarkCtrl = TextEditingController(text: state.shopLandmark);
    final mapCtrl = TextEditingController(text: state.shopMapLink);
    final openCtrl = TextEditingController(text: state.shopOpenTime);
    final closeCtrl = TextEditingController(text: state.shopCloseTime);
    final minCtrl = TextEditingController(text: '${state.minOrderAmount}');
    final rangeCtrl = TextEditingController(text: '${state.deliveryRangeKm}');
    final jcCtrl = TextEditingController(text: state.sellerJazzCashNo);
    final epCtrl = TextEditingController(text: state.sellerEasyPaisaNo);
    final bankCtrl = TextEditingController(text: state.sellerBankDetails);
    String? newLogo;
    String? newCover;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(state.tr('🏪 شاپ پروفائل، قریبی اڈا و لوکیشن سیٹ اپ', '🏪 Shop Profile, Adda & Location')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.account_circle),
                        label: Text(newLogo == null ? 'Upload DP' : '✅ DP Ready'),
                        onPressed: () async {
                          final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 400, imageQuality: 60);
                          if (f != null) {
                            final b = await f.readAsBytes();
                            setSt(() => newLogo = base64Encode(b));
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.panorama),
                        label: Text(newCover == null ? 'Cover Photo' : '✅ Cover Ready'),
                        onPressed: () async {
                          final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 700, imageQuality: 55);
                          if (f != null) {
                            final b = await f.readAsBytes();
                            setSt(() => newCover = base64Encode(b));
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: kPopularAddas.contains(addaCtrl.text) ? addaCtrl.text : kPopularAddas.first,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'مشہور قریبی اڈا چنیں (Quick Adda)', isDense: true),
                  items: kPopularAddas.map((a) => DropdownMenuItem(value: a, child: Text(a, overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: (v) {
                    if (v != null) setSt(() => addaCtrl.text = v);
                  },
                ),
                TextField(controller: addaCtrl, decoration: const InputDecoration(labelText: 'قریبی مشہور اڈا / چوک (اپنا اڈا بھی لکھ سکتے ہیں)')),
                TextField(controller: bioCtrl, decoration: const InputDecoration(labelText: 'Shop Bio / تفصیل')),
                TextField(controller: bazaarCtrl, decoration: const InputDecoration(labelText: 'چک / بازار / گلی / دکان نمبر (Chak / Bazaar)')),
                TextField(controller: landmarkCtrl, decoration: const InputDecoration(labelText: 'قریبی مشہور جگہ (Landmark)')),
                TextField(controller: mapCtrl, decoration: const InputDecoration(labelText: 'Google Maps Link / موجودہ لوکیشن لنک')),
                const SizedBox(height: 6),
                TextField(controller: jcCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'آپ کا JazzCash نمبر (ایڈوانس بکنگ کے لیے)')),
                TextField(controller: epCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'آپ کا EasyPaisa نمبر (ایڈوانس بکنگ کے لیے)')),
                TextField(controller: bankCtrl, decoration: const InputDecoration(labelText: 'آپ کا بینک نام اور اکاؤنٹ / IBAN نمبر')),
                Row(
                  children: [
                    Expanded(child: TextField(controller: openCtrl, decoration: const InputDecoration(labelText: 'Open Time'))),
                    const SizedBox(width: 6),
                    Expanded(child: TextField(controller: closeCtrl, decoration: const InputDecoration(labelText: 'Close Time'))),
                  ],
                ),
                Row(
                  children: [
                    Expanded(child: TextField(controller: minCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Min Order Rs.'))),
                    const SizedBox(width: 6),
                    Expanded(child: TextField(controller: rangeCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Range (KM)'))),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                await state.updateFullSellerProfile(
                  busy: state.sellerBusyMode,
                  openTime: openCtrl.text,
                  closeTime: closeCtrl.text,
                  minOrder: int.tryParse(minCtrl.text) ?? 250,
                  rangeKm: double.tryParse(rangeCtrl.text) ?? 8.0,
                  bio: bioCtrl.text,
                  addaHub: addaCtrl.text.trim(),
                  bazaarStreet: bazaarCtrl.text,
                  landmark: landmarkCtrl.text,
                  mapLink: mapCtrl.text,
                  ownJazzCash: jcCtrl.text,
                  ownEasyPaisa: epCtrl.text,
                  ownBankDetails: bankCtrl.text,
                  newLogoB64: newLogo,
                  newCoverB64: newCover,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(state.tr('محفوظ کریں', 'Save Profile')),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddOrEditDealModal({String? docId, JsonMap? existing}) {
    final state = context.read<AppState>();
    final titleCtrl = TextEditingController(text: existing?['title']?.toString() ?? '');
    final descCtrl = TextEditingController(text: existing?['desc']?.toString() ?? '');
    final priceCtrl = TextEditingController(text: existing?['price']?.toString() ?? '');
    final origCtrl = TextEditingController(text: existing?['originalPrice']?.toString() ?? '');
    final delivCtrl = TextEditingController(text: existing?['delivery']?.toString() ?? '50');
    final halfCtrl = TextEditingController();
    final fullCtrl = TextEditingController();
    String cat = (existing?['category'] ?? 'Fast Food').toString();
    bool pinDeal = existing?['isPinned'] == true;
    bool limitedOffer = existing?['isLimitedOffer'] == true;
    List<String> imagesB64 = existing?['imagesBase64'] is List
        ? List<String>.from(existing!['imagesBase64'])
        : [];
    bool saving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(docId == null ? state.tr('➕ نئی ڈیل / اسٹیٹس پوسٹ کریں', '➕ Add Deal / Status') : '✏️ Edit Deal', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.collections),
                  label: Text(imagesB64.isEmpty ? state.tr('گیلری سے 1 سے 5 تصاویر چنیں', 'Select 1–5 Photos') : '✅ ${imagesB64.length} Photos Selected'),
                  onPressed: () async {
                    final files = await ImagePicker().pickMultiImage(maxWidth: 650, maxHeight: 650, imageQuality: 50);
                    if (files.isNotEmpty) {
                      final List<String> enc = [];
                      for (final f in files.take(5)) {
                        enc.add(base64Encode(await f.readAsBytes()));
                      }
                      setSt(() => imagesB64 = enc);
                    }
                  },
                ),
                const SizedBox(height: 8),
                TextField(controller: titleCtrl, decoration: InputDecoration(labelText: state.tr('ڈیل کا نام', 'Deal Title'), border: const OutlineInputBorder(), isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, maxLines: 2, decoration: InputDecoration(labelText: state.tr('تفصیل', 'Description'), border: const OutlineInputBorder(), isDense: true)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: ['Fast Food', 'Pizza', 'Biryani', 'BBQ', 'Party Deal'].contains(cat) ? cat : 'Fast Food',
                  decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder(), isDense: true),
                  items: ['Fast Food', 'Pizza', 'Biryani', 'BBQ', 'Party Deal'].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) => setSt(() => cat = v ?? 'Fast Food'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextField(controller: origCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: state.tr('اصل قیمت', 'Orig Rs.'), border: const OutlineInputBorder(), isDense: true))),
                    const SizedBox(width: 6),
                    Expanded(child: TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: state.tr('رعایتی قیمت', 'Sale Rs.'), border: const OutlineInputBorder(), isDense: true))),
                    const SizedBox(width: 6),
                    Expanded(child: TextField(controller: delivCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: state.tr('ڈیلیوری', 'Delivery'), border: const OutlineInputBorder(), isDense: true))),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextField(controller: halfCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: state.tr('Half / Small Rs. (اختیاری)', 'Half/Small Rs.'), border: const OutlineInputBorder(), isDense: true))),
                    const SizedBox(width: 6),
                    Expanded(child: TextField(controller: fullCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: state.tr('Full / Large Rs. (اختیاری)', 'Full/Large Rs.'), border: const OutlineInputBorder(), isDense: true))),
                  ],
                ),
                CheckboxListTile(title: Text(state.tr('📌 سب سے اوپر پن کریں (Pin Top Deal)', '📌 Pin Top Deal')), value: pinDeal, onChanged: (v) => setSt(() => pinDeal = v ?? false)),
                CheckboxListTile(title: Text(state.tr('⏳ محدود وقت کی فلیش آفر', '⏳ Limited Time Offer')), value: limitedOffer, onChanged: (v) => setSt(() => limitedOffer = v ?? false)),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white, padding: const EdgeInsets.all(14)),
                  onPressed: saving
                      ? null
                      : () async {
                          if (state.sellerWalletBalance <= 0) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(state.tr('⚠️ والٹ بیلنس ختم ہے! پہلے ریچارج کر کے TID بھیجیں۔', '⚠️ Wallet balance is 0! Please recharge first.')), backgroundColor: Colors.red),
                            );
                            return;
                          }
                          if (titleCtrl.text.trim().isEmpty || priceCtrl.text.trim().isEmpty) return;
                          setSt(() => saving = true);
                          final p = int.tryParse(priceCtrl.text.trim()) ?? 300;
                          final op = int.tryParse(origCtrl.text.trim()) ?? p;
                          final List<JsonMap> vars = [];
                          final hVal = int.tryParse(halfCtrl.text.trim()) ?? 0;
                          final fVal = int.tryParse(fullCtrl.text.trim()) ?? 0;
                          if (hVal > 0) vars.add({'label': 'Half / Small', 'price': hVal});
                          if (fVal > 0) vars.add({'label': 'Full / Large', 'price': fVal});

                          await state.saveDeal(
                            docId: docId,
                            title: titleCtrl.text.trim(),
                            desc: descCtrl.text.trim(),
                            price: p,
                            originalPrice: op,
                            delivery: int.tryParse(delivCtrl.text.trim()) ?? 50,
                            category: cat,
                            imagesBase64: imagesB64,
                            variants: vars,
                            isPinned: pinDeal,
                            isLimitedOffer: limitedOffer,
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ ڈیل لائیو پوسٹ ہو گئی!')));
                          }
                        },
                  child: Text(saving ? '...' : state.tr('ڈیل لائیو پبلش کریں', 'Publish Live Deal')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openFullOrderHistoryDialog(List<QueryDocumentSnapshot<JsonMap>> allOrders) {
    final state = context.read<AppState>();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(state.tr('📜 مکمل آرڈر ہسٹری (${allOrders.length})', '📜 Complete Order History (${allOrders.length})')),
        content: SizedBox(
          width: double.maxFinite,
          height: 430,
          child: allOrders.isEmpty
              ? Center(child: Text(state.tr('ابھی کوئی آرڈر ریکارڈ نہیں۔', 'No order history yet.')))
              : ListView.builder(
                  itemCount: allOrders.length,
                  itemBuilder: (_, i) {
                    final o = allOrders[i].data();
                    final timeStr = formatTimestampReadable(o['createdAt']);
                    final delTime = o['deliveredAt'] != null ? formatTimestampReadable(o['deliveredAt']) : '';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text('${o['dealTitle']} — Rs. ${o['total']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        subtitle: Text(
                          '👤 ${o['customerName']} (${o['customerPhone'] ?? ''})\n'
                          '📍 ${o['address'] ?? ''}\n'
                          '💳 ${o['paymentMethod'] ?? 'COD'} • Status: ${o['status']}\n'
                          '🕒 آرڈر: $timeStr${delTime.isNotEmpty ? "\n✅ ڈلیور: $delTime" : ""}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _buildQuickActionTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool filledOrange = false,
  }) {
    final state = context.watch<AppState>();
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            color: filledOrange ? const Color(0xFFD84315) : (state.isDarkMode ? const Color(0xFF1F1F24) : Colors.white),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: filledOrange ? const Color(0xFFD84315) : Colors.deepOrange.shade200),
          ),
          child: Column(
            children: [
              Icon(icon, color: filledOrange ? Colors.white : const Color(0xFFD84315), size: 22),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: filledOrange ? Colors.white : (state.isDarkMode ? Colors.white : Colors.black87)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    Uint8List? logoBytes;
    Uint8List? coverBytes;
    if (state.shopLogoBase64.isNotEmpty) {
      try {
        logoBytes = base64Decode(state.shopLogoBase64);
      } catch (_) {}
    }
    if (state.shopCoverBase64.isNotEmpty) {
      try {
        coverBytes = base64Decode(state.shopCoverBase64);
      } catch (_) {}
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(state.tr('سیلر ڈیش بورڈ', 'Seller Dashboard'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        actions: [
          IconButton(
            tooltip: state.isDarkMode ? 'Day Mode' : 'Night Mode',
            icon: Icon(state.isDarkMode ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => state.toggleDarkMode(!state.isDarkMode),
          ),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance
                .collection('chats')
                .where('participants', arrayContains: state.userId)
                .where('hasUnread', isEqualTo: true)
                .snapshots(),
            builder: (_, cSnap) {
              final unreadChats = (cSnap.data?.docs ?? []).where((d) => d.data()['lastSenderId'] != state.userId).length;
              return IconButton(
                icon: Badge(isLabelVisible: unreadChats > 0, label: Text('$unreadChats'), child: const Icon(Icons.chat, color: Colors.deepOrange)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PreOrderChatListScreen())),
              );
            },
          ),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance
                .collection('notifications')
                .where('toUserId', whereIn: [state.userId, 'ALL_USERS'])
                .where('isRead', isEqualTo: false)
                .snapshots(),
            builder: (_, nSnap) {
              final nCount = nSnap.data?.docs.length ?? 0;
              return IconButton(
                icon: Badge(isLabelVisible: nCount > 0, label: Text('$nCount'), child: const Icon(Icons.notifications_none)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
              );
            },
          ),
          IconButton(icon: const Icon(Icons.settings), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen()))),
        ],
      ),
      body: Column(
        children: [
          if (state.liveTopAlertTitle != null)
            Material(
              color: Colors.green[800],
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.notifications_active, color: Colors.amber),
                title: Text(state.liveTopAlertTitle!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: Text(state.liveTopAlertBody ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11)),
                trailing: IconButton(icon: const Icon(Icons.close, color: Colors.white, size: 18), onPressed: state.dismissTopAlert),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      height: 130,
                      width: double.infinity,
                      color: Colors.deepOrange[300],
                      child: coverBytes != null
                          ? Image.memory(coverBytes, fit: BoxFit.cover)
                          : const Center(child: Text('🍲 Apna Food Express Partner', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18))),
                    ),
                    Positioned(
                      bottom: -44,
                      left: 16,
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 40,
                            backgroundColor: Colors.white,
                            child: CircleAvatar(
                              radius: 37,
                              backgroundColor: const Color(0xFFFF5722),
                              backgroundImage: logoBytes != null ? MemoryImage(logoBytes) : null,
                              child: logoBytes == null ? const Icon(Icons.store, size: 36, color: Colors.white) : null,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: Colors.amber.withOpacity(0.25), borderRadius: BorderRadius.circular(10)),
                            child: const Text('4.9 ⭐', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          if (state.sellerVerifiedBadge)
                            const Text('✅ Verified Seller', style: TextStyle(fontSize: 10, color: Colors.green, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    Positioned(
                      bottom: -42,
                      left: 110,
                      right: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(state.userName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          Text('Restaurant & Caterer • ${state.userCity}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                          Text(
                            state.sellerBusyMode ? '🔴 Busy Mode' : '🟢 Active • Online',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: state.sellerBusyMode ? Colors.red : Colors.green),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 54),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(state.shopBio, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                      if (state.shopAddaHub.isNotEmpty)
                        Text('🚏 قریبی اڈا: ${state.shopAddaHub}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                      Text('📍 ${state.shopBazaarStreet} (${state.shopLandmark})', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          _buildQuickActionTile(icon: Icons.edit, label: 'Edit / اڈا', onTap: _openEditShopProfileDialog),
                          const SizedBox(width: 6),
                          _buildQuickActionTile(icon: Icons.add_circle, label: '+ New Deal', filledOrange: true, onTap: () => _openAddOrEditDealModal()),
                          const SizedBox(width: 6),
                          _buildQuickActionTile(icon: Icons.qr_code_2, label: 'QR Code', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopQrPosterScreen()))),
                          const SizedBox(width: 6),
                          _buildQuickActionTile(icon: Icons.auto_fix_high, label: 'Photo AI', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SellerPhotoStudioScreen()))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      StreamBuilder<DocumentSnapshot<JsonMap>>(
                        stream: FirebaseFirestore.instance.collection('users').doc(state.userId).snapshots(),
                        builder: (_, uSnap) {
                          final uData = uSnap.data?.data() ?? {};
                          final int followers = ((uData['followersCount'] ?? 0) as num).toInt();
                          return StreamBuilder<FireSnap>(
                            stream: FirebaseFirestore.instance.collection('deals').where('shopId', isEqualTo: state.userId).snapshots(),
                            builder: (_, dSnap) {
                              final dDocs = dSnap.data?.docs ?? [];
                              int totalLikes = 0;
                              for (final doc in dDocs) {
                                totalLikes += ((doc.data()['likes'] ?? 0) as num).toInt();
                              }
                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                                    children: [
                                      Column(children: [Text('$followers', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.deepOrange)), Text(state.tr('فالورز', 'Followers'), style: const TextStyle(fontSize: 11))]),
                                      Column(children: [Text('$totalLikes', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.red)), Text(state.tr('کل لائیکس', 'Total Likes'), style: const TextStyle(fontSize: 11))]),
                                      Column(children: [Text('${dDocs.length}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.green)), Text(state.tr('لائیو ڈیلز', 'Live Deals'), style: const TextStyle(fontSize: 11))]),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(state.tr('💳 والٹ بیلنس:', '💳 Wallet Balance:'), style: const TextStyle(fontWeight: FontWeight.bold)),
                                  Text('Rs. ${state.sellerWalletBalance.toStringAsFixed(0)}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: state.sellerWalletBalance <= 20 ? Colors.red : Colors.green)),
                                ],
                              ),
                              Text(
                                'Admin JazzCash: ${state.adminJazzCashNo} | EasyPaisa: ${state.adminEasyPaisaNo}\n🏦 ${state.adminBankDetails} (${state.sellerCommissionPercent}% Comm)',
                                style: const TextStyle(fontSize: 11.5, color: Colors.deepOrange, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(flex: 2, child: TextField(controller: _tidCtrl, decoration: const InputDecoration(labelText: 'TID / TRX ID', border: OutlineInputBorder(), isDense: true))),
                                  const SizedBox(width: 6),
                                  Expanded(child: TextField(controller: _topupAmtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Rs.', border: OutlineInputBorder(), isDense: true))),
                                  const SizedBox(width: 6),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                                    onPressed: () async {
                                      if (_tidCtrl.text.trim().isEmpty) return;
                                      await state.submitWalletTopupRequest(tid: _tidCtrl.text, amount: double.tryParse(_topupAmtCtrl.text) ?? 500, method: 'Seller Topup');
                                      _tidCtrl.clear();
                                      if (!mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ TID ایڈمن کو بھیج دی گئی!')));
                                    },
                                    child: Text(state.tr('بھیجیں', 'Send')),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(state.tr('عارضی مصروف موڈ (Busy Mode)', 'Temporary Busy Mode'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        value: state.sellerBusyMode,
                        onChanged: (v) => state.updateFullSellerProfile(
                          busy: v,
                          openTime: state.shopOpenTime,
                          closeTime: state.shopCloseTime,
                          minOrder: state.minOrderAmount,
                          rangeKm: state.deliveryRangeKm,
                          bio: state.shopBio,
                          addaHub: state.shopAddaHub,
                          bazaarStreet: state.shopBazaarStreet,
                          landmark: state.shopLandmark,
                          mapLink: state.shopMapLink,
                          ownJazzCash: state.sellerJazzCashNo,
                          ownEasyPaisa: state.sellerEasyPaisaNo,
                          ownBankDetails: state.sellerBankDetails,
                        ),
                      ),
                      const Divider(),
                      StreamBuilder<FireSnap>(
                        stream: FirebaseFirestore.instance.collection('orders').where('shopId', isEqualTo: state.userId).snapshots(),
                        builder: (_, snap) {
                          final allOrders = List<QueryDocumentSnapshot<JsonMap>>.from(snap.data?.docs ?? [])
                            ..sort((a, b) {
                              final tA = a.data()['createdAt'] is Timestamp ? (a.data()['createdAt'] as Timestamp).millisecondsSinceEpoch : 0;
                              final tB = b.data()['createdAt'] is Timestamp ? (b.data()['createdAt'] as Timestamp).millisecondsSinceEpoch : 0;
                              return tB.compareTo(tA);
                            });

                          if (allOrders.isNotEmpty) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              state.checkAndAutoSettleExpiredOrders(allOrders);
                            });
                          }

                          int totalSales = 0;
                          int deliveredCount = 0;
                          for (final o in allOrders) {
                            final od = o.data();
                            if (od['status'] != 'Cancelled') {
                              totalSales += ((od['total'] ?? 0) as num).toInt();
                            }
                            if (od['status'] == 'Delivered') deliveredCount++;
                          }

                          final now = DateTime.now();
                          final liveDashboardOrders = allOrders.where((doc) {
                            final od = doc.data();
                            final st = (od['status'] ?? 'Placed').toString();
                            if (st == 'Cancelled') return false;
                            if (st == 'Delivered') {
                              final delTs = od['deliveredAt'];
                              if (delTs is Timestamp) {
                                final diff = now.difference(delTs.toDate());
                                return diff.inMinutes < 2;
                              }
                              return false;
                            }
                            return true;
                          }).toList();

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              InkWell(
                                onTap: () {
                                  Share.share(
                                    '📊 ڈیلی کھاتا سمری — ${state.userName}\n'
                                    'کل آرڈرز: ${allOrders.length} (مکمل: $deliveredCount)\n'
                                    'کل سیلز: Rs. $totalSales\n'
                                    'باقی والٹ بیلنس: Rs. ${state.sellerWalletBalance.toStringAsFixed(0)}',
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [Color(0xFFE65100), Color(0xFFFF8F00)]),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              "Total Orders: ${allOrders.length} | Sales: Rs. $totalSales",
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                            ),
                                            Text(
                                              state.tr('📄 ڈیلی کھاتا رپورٹ شیئر کرنے کے لیے ٹیپ کریں', '📄 Tap to share Daily Khata Summary'),
                                              style: const TextStyle(color: Colors.white70, fontSize: 11),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.trending_up, color: Colors.white, size: 28),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(state.tr('📥 لائیو آنے والے آرڈرز (${liveDashboardOrders.length}):', '📥 Live Active Orders (${liveDashboardOrders.length}):'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.history, size: 16),
                                    label: Text(state.tr('مکمل ہسٹری (${allOrders.length})', 'Order History (${allOrders.length})'), style: const TextStyle(fontSize: 11.5)),
                                    onPressed: () => _openFullOrderHistoryDialog(allOrders),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              if (liveDashboardOrders.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Text(state.tr('ابھی کوئی نیا زیرِ التواء آرڈر نہیں (مکمل آرڈرز ہسٹری میں محفوظ ہیں)۔', 'No active orders right now (completed orders are saved in History).')),
                                )
                              else
                                Column(
                                  children: liveDashboardOrders.map((doc) {
                                    final o = doc.data();
                                    final String status = (o['status'] ?? 'Placed').toString();
                                    final String orderTime = formatTimestampReadable(o['createdAt']);
                                    return Card(
                                      child: ListTile(
                                        title: Row(
                                          children: [
                                            Expanded(child: Text('${o['dealTitle']} — Rs. ${o['total']}', style: const TextStyle(fontWeight: FontWeight.bold))),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: status == 'Placed' ? Colors.deepOrange : (status == 'Delivered' ? Colors.green : Colors.blue),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(status == 'Placed' ? '🆕 NEW' : status, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                            ),
                                          ],
                                        ),
                                        subtitle: Text(
                                          '👤 ${o['customerName']} (${o['customerPhone'] ?? ''})\n'
                                          '📍 مکمل پتہ: ${o['address'] ?? o['city'] ?? ''}\n'
                                          '💳 ${o['paymentMethod'] ?? 'COD'} • Pickup OTP: ${o['pickupOtp'] ?? '1111'}\n'
                                          '🕒 وقت: $orderTime (2 گھنٹے بعد خودکار ڈیلیور)',
                                        ),
                                        isThreeLine: true,
                                        trailing: PopupMenuButton<String>(
                                          onSelected: (val) {
                                            if (val == 'Prep60') {
                                              state.updateOrderStatusWithPrepTime(doc.id, 'Preparing', o, prepMinutes: 60);
                                            } else if (val == 'Prep90') {
                                              state.updateOrderStatusWithPrepTime(doc.id, 'Preparing', o, prepMinutes: 90);
                                            } else if (val == 'Prep120') {
                                              state.updateOrderStatusWithPrepTime(doc.id, 'Preparing', o, prepMinutes: 120);
                                            } else {
                                              state.updateOrderStatusWithPrepTime(doc.id, val, o);
                                            }
                                          },
                                          itemBuilder: (_) => const [
                                            PopupMenuItem(value: 'Prep60', child: Text('Preparing (60 min / 1 hr)')),
                                            PopupMenuItem(value: 'Prep90', child: Text('Preparing (90 min / 1.5 hr)')),
                                            PopupMenuItem(value: 'Prep120', child: Text('Preparing (120 min / 2 hr)')),
                                            PopupMenuItem(value: 'On the Way', child: Text('On the Way')),
                                            PopupMenuItem(value: 'Delivered', child: Text('Delivered (Deduct 5% Comm)')),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                            ],
                          );
                        },
                      ),
                      const Divider(height: 24),
                      Text(state.tr('🍽️ میری لائیو پوسٹس:', '🍽️ My Live Posts:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 8),
                      StreamBuilder<FireSnap>(
                        stream: FirebaseFirestore.instance.collection('deals').where('shopId', isEqualTo: state.userId).snapshots(),
                        builder: (_, snap) {
                          final docs = snap.data?.docs ?? [];
                          if (docs.isEmpty) {
                            return Center(
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.add),
                                label: Text(state.tr('پہلی ڈیل پوسٹ کریں', 'Post Your First Deal')),
                                onPressed: () => _openAddOrEditDealModal(),
                              ),
                            );
                          }
                          return Column(
                            children: docs.map((doc) {
                              final d = doc.data();
                              final bool inStock = d['inStock'] != false;
                              final bool isPinned = d['isPinned'] == true;
                              final List<String> imgs = d['imagesBase64'] is List
                                  ? List<String>.from(d['imagesBase64'])
                                  : ((d['imageBase64'] ?? '').toString().isNotEmpty ? [d['imageBase64'].toString()] : []);

                              return Card(
                                elevation: 3,
                                margin: const EdgeInsets.only(bottom: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 18,
                                            backgroundColor: const Color(0xFFFF5722),
                                            backgroundImage: logoBytes != null ? MemoryImage(logoBytes) : null,
                                            child: logoBytes == null ? const Icon(Icons.store, size: 18, color: Colors.white) : null,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(state.userName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                                Text('${d['category'] ?? 'Special Offer'} • ❤️ ${d['likes'] ?? 0}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                              ],
                                            ),
                                          ),
                                          if (isPinned)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                              decoration: BoxDecoration(color: const Color(0xFFFF7043), borderRadius: BorderRadius.circular(6)),
                                              child: const Text('Pin Top Deal', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Text('🔥 ${d['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                      if ((d['desc'] ?? '').toString().isNotEmpty)
                                        Text(d['desc'].toString(), style: const TextStyle(fontSize: 13)),
                                      const SizedBox(height: 10),
                                      SizedBox(
                                        height: 115,
                                        child: ListView.builder(
                                          scrollDirection: Axis.horizontal,
                                          itemCount: imgs.isEmpty ? 1 : imgs.length,
                                          itemBuilder: (_, imgIdx) {
                                            Uint8List? b;
                                            if (imgs.isNotEmpty) {
                                              try {
                                                b = base64Decode(imgs[imgIdx]);
                                              } catch (_) {}
                                            }
                                            return Container(
                                              width: 115,
                                              margin: const EdgeInsets.only(right: 8),
                                              decoration: BoxDecoration(color: Colors.orange.withOpacity(0.2), borderRadius: BorderRadius.circular(12)),
                                              clipBehavior: Clip.antiAlias,
                                              child: Stack(
                                                fit: StackFit.expand,
                                                children: [
                                                  if (b != null) Image.memory(b, fit: BoxFit.cover) else const Center(child: Text('🍔', style: TextStyle(fontSize: 40))),
                                                  Positioned(
                                                    bottom: 6,
                                                    left: 6,
                                                    right: 6,
                                                    child: Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                                      decoration: BoxDecoration(
                                                        color: imgIdx == 0 ? Colors.green[700] : const Color(0xFFE65100),
                                                        borderRadius: BorderRadius.circular(10),
                                                      ),
                                                      child: Text(
                                                        imgIdx == 0 ? 'Price: Rs. ${d['price']}' : 'Delivery: Rs. ${d['delivery'] ?? 50}',
                                                        textAlign: TextAlign.center,
                                                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Switch(value: inStock, activeColor: Colors.green, onChanged: (v) => state.toggleDealStockOrPin(doc.id, inStock: v)),
                                          Text(inStock ? 'In Stock' : 'Sold Out', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                          const Spacer(),
                                          OutlinedButton.icon(
                                            icon: const Icon(Icons.edit, size: 15, color: Color(0xFFD84315)),
                                            label: const Text('Edit', style: TextStyle(color: Color(0xFFD84315), fontSize: 12)),
                                            onPressed: () => _openAddOrEditDealModal(docId: doc.id, existing: d),
                                          ),
                                          const SizedBox(width: 6),
                                          OutlinedButton.icon(
                                            icon: const Icon(Icons.delete_outline, size: 15, color: Colors.red),
                                            label: const Text('Delete', style: TextStyle(color: Colors.red, fontSize: 12)),
                                            onPressed: () => state.deleteDeal(doc.id),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ],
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

// ============================================================================
// RIDER PORTAL, QR POSTER, NOTIFICATIONS, SETTINGS & ADMIN AUTO-PILOT PANEL
// ============================================================================

class RiderDashboardScreen extends StatefulWidget {
  const RiderDashboardScreen({super.key});

  @override
  State<RiderDashboardScreen> createState() => _RiderDashboardScreenState();
}

class _RiderDashboardScreenState extends State<RiderDashboardScreen> {
  final _tidCtrl = TextEditingController();
  final _amtCtrl = TextEditingController(text: '500');

  void _verifyDualOtpAndComplete(String orderId, JsonMap orderData) {
    final pickupCtrl = TextEditingController();
    final deliveryCtrl = TextEditingController();
    final state = context.read<AppState>();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('🔐 Dual OTP Verification'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: pickupCtrl, keyboardType: TextInputType.number, maxLength: 4, decoration: const InputDecoration(labelText: 'Shop Pickup OTP (4-Digit)')),
            TextField(controller: deliveryCtrl, keyboardType: TextInputType.number, maxLength: 4, decoration: const InputDecoration(labelText: 'Customer Delivery OTP (4-Digit)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final expPick = (orderData['pickupOtp'] ?? '').toString();
              final expDel = (orderData['deliveryOtp'] ?? '').toString();
              final bool pickOk = expPick.isEmpty || pickupCtrl.text.trim() == expPick;
              final bool delOk = expDel.isEmpty || deliveryCtrl.text.trim() == expDel;
              if (pickOk && delOk) {
                Navigator.pop(context);
                await state.completeRiderDeliveryWithDualOtp(orderId, orderData);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('✅ ڈیلیوری مکمل! کمیشن ایڈمن کھاتے میں منتقل۔')),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('❌ غلط Pickup یا Delivery OTP کوڈ!')));
              }
            },
            child: const Text('Verify & Complete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: Text(state.tr('🛵 رائیڈر پورٹل (${state.userCity})', '🛵 Rider Portal (${state.userCity})')),
        actions: [
          IconButton(
            icon: Icon(state.isDarkMode ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => state.toggleDarkMode(!state.isDarkMode),
          ),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance
                .collection('notifications')
                .where('toUserId', whereIn: [state.userId, 'ALL_USERS'])
                .where('isRead', isEqualTo: false)
                .snapshots(),
            builder: (_, nSnap) {
              final count = nSnap.data?.docs.length ?? 0;
              return IconButton(
                icon: Badge(isLabelVisible: count > 0, label: Text('$count'), child: const Icon(Icons.notifications_active, color: Colors.amber)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
              );
            },
          ),
          IconButton(icon: const Icon(Icons.settings), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen()))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            title: Text(state.riderOnline ? '🟢 Rider Online' : '🔴 Rider Offline'),
            value: state.riderOnline,
            onChanged: state.setRiderOnline,
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Text('Wallet Balance: Rs. ${state.riderWalletBalance.toStringAsFixed(0)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  Text('Commission/Order: Rs. ${state.riderCommissionPerOrder.toStringAsFixed(0)}'),
                  Text(
                    'Admin JazzCash: ${state.adminJazzCashNo} | EasyPaisa: ${state.adminEasyPaisaNo}\n🏦 ${state.adminBankDetails}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(flex: 2, child: TextField(controller: _tidCtrl, decoration: const InputDecoration(labelText: 'TID / TRX ID', border: OutlineInputBorder(), isDense: true))),
              const SizedBox(width: 6),
              Expanded(child: TextField(controller: _amtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Rs.', border: OutlineInputBorder(), isDense: true))),
              const SizedBox(width: 6),
              ElevatedButton(
                onPressed: () async {
                  if (_tidCtrl.text.trim().isEmpty) return;
                  await state.submitWalletTopupRequest(tid: _tidCtrl.text, amount: double.tryParse(_amtCtrl.text) ?? 500, method: 'Rider Topup');
                  _tidCtrl.clear();
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ TID ایڈمن کو بھیج دی گئی!')));
                },
                child: const Text('Send'),
              ),
            ],
          ),
          const Divider(height: 28),
          Text(state.tr('📦 لائیو ڈیلیوری آرڈرز:', '📦 Live Delivery Orders:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('orders').snapshots(),
            builder: (_, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final docs = snap.data!.docs.where((doc) {
                final o = doc.data();
                if (o['status'] == 'Cancelled') return false;
                if (state.userCity == 'All Cities') return true;
                return (o['city'] ?? '').toString().toLowerCase() == state.userCity.toLowerCase();
              }).toList();
              return Column(
                children: docs.map((doc) {
                  final o = doc.data();
                  final isDone = o['status'] == 'Delivered';
                  return Card(
                    child: ListTile(
                      title: Text('${o['dealTitle']} — Rs. ${o['total']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('🏪 ${o['shopName']} (${o['shopAddress'] ?? ''})\n👤 ${o['customerName']} → ${o['address']}\nTip: Rs. ${o['riderTip'] ?? 0} • ${o['status']}'),
                      trailing: isDone
                          ? const Icon(Icons.check_circle, color: Colors.green)
                          : ElevatedButton(
                              onPressed: state.riderOnline ? () => _verifyDualOtpAndComplete(doc.id, o) : null,
                              child: const Text('Dual OTP'),
                            ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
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
      appBar: AppBar(title: Text(state.tr('پرنٹ ایبل QR Code پوسٹر', 'Printable QR Code Poster'))),
      body: Center(
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(state.userName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(8),
                  child: QrImageView(data: qrData, version: QrVersions.auto, size: 220),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  icon: const Icon(Icons.share),
                  label: Text(state.tr('پوسٹر شیئر کریں', 'Share Poster')),
                  onPressed: () => Share.share('Apna Food Express: ${state.userName} ($qrData)'),
                ),
              ],
            ),
          ),
        ),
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
      appBar: AppBar(title: const Text('QR Scanner')),
      body: MobileScanner(
        onDetect: (capture) {
          if (_scanned) return;
          for (final b in capture.barcodes) {
            final raw = b.rawValue ?? '';
            if (raw.isNotEmpty) {
              _scanned = true;
              final shopId = raw.replaceFirst('apnafoodexpress://shop/', '');
              context.read<AppState>().setShopFilter(shopId);
              Navigator.pop(context);
              break;
            }
          }
        },
      ),
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  void _openFullNotification(BuildContext context, String notifId, JsonMap n) {
    final state = context.read<AppState>();
    state.markNotificationRead(notifId);
    final timeStr = formatTimestampReadable(n['createdAt']);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(n['title'] ?? 'Notification'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('🕒 $timeStr', style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
              const Divider(),
              SelectableText(n['body'] ?? '', style: const TextStyle(fontSize: 15, height: 1.5)),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(state.tr('بند کریں (Seen)', 'Close (Seen)')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('🔔 نوٹیفکیشنز (نئے اوپر، پرانے نیچے)', '🔔 Notifications (Newest First)'))),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance
            .collection('notifications')
            .where('toUserId', whereIn: [state.userId, 'ALL_USERS'])
            .snapshots(),
        builder: (_, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = List<QueryDocumentSnapshot<JsonMap>>.from(snap.data!.docs)
            ..sort((a, b) {
              final tA = a.data()['createdAt'] is Timestamp ? (a.data()['createdAt'] as Timestamp).millisecondsSinceEpoch : 0;
              final tB = b.data()['createdAt'] is Timestamp ? (b.data()['createdAt'] as Timestamp).millisecondsSinceEpoch : 0;
              return tB.compareTo(tA);
            });
          if (docs.isEmpty) return Center(child: Text(state.tr('ابھی کوئی نیا نوٹیفکیشن نہیں ہے۔', 'No notifications yet.')));
          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final doc = docs[i];
              final n = doc.data();
              final bool isBroadcast = n['toUserId'] == 'ALL_USERS';
              final bool isUnread = n['isRead'] != true;
              final String timeStr = formatTimestampReadable(n['createdAt']);

              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: ListTile(
                  onTap: () => _openFullNotification(context, doc.id, n),
                  leading: CircleAvatar(
                    backgroundColor: isUnread ? Colors.red : (isBroadcast ? Colors.green : Colors.grey),
                    child: Icon(isBroadcast ? Icons.campaign : Icons.notifications, color: Colors.white),
                  ),
                  title: Row(
                    children: [
                      Expanded(child: Text(n['title'] ?? '', style: TextStyle(fontWeight: isUnread ? FontWeight.bold : FontWeight.w600))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isUnread ? Colors.red : Colors.green.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isUnread ? 'NEW' : 'Seen ✓',
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: isUnread ? Colors.white : Colors.green),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Text('${n['body'] ?? ''}\n🕒 $timeStr', maxLines: 3, overflow: TextOverflow.ellipsis),
                  isThreeLine: true,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class AppSettingsScreen extends StatelessWidget {
  const AppSettingsScreen({super.key});

  void _openAdminPrompt(BuildContext context) {
    final state = context.read<AppState>();
    final pinCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('🔐 Admin Panel'),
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
              if (pinCtrl.text.trim() == state.adminSecretPin) {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAutoPilotPanel()));
              } else {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('❌ غلط ایڈمن پن!')));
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
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('سیٹنگز اور کنٹرولز', 'Settings & Controls'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const Icon(Icons.person),
            title: Text(state.userName),
            subtitle: Text('${state.userGender} • ${state.userCity} • v$kCurrentAppVersion'),
          ),
          SwitchListTile(
            secondary: Icon(state.isDarkMode ? Icons.dark_mode : Icons.light_mode, color: Colors.amber),
            title: Text(state.isDarkMode ? state.tr('🌙 نائٹ موڈ آن (ڈے موڈ کے لیے آف کریں)', '🌙 Night Mode ON') : state.tr('☀️ ڈے موڈ آن (نائٹ موڈ کے لیے آن کریں)', '☀️ Day Mode ON')),
            value: state.isDarkMode,
            onChanged: state.toggleDarkMode,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.language, color: Colors.deepOrange),
            title: Text(state.isUrdu ? 'زبان: خالص اردو (English کے لیے آف کریں)' : 'Language: Pure English (Turn on for Urdu)'),
            value: state.isUrdu,
            onChanged: state.toggleLanguage,
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.admin_panel_settings, color: Colors.purple),
            title: const Text('Admin Panel', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(state.tr('کمیشن، ریچارج تصدیق، بینر، شکایات اور پن کنٹرول', 'Commission, TID Approval, Broadcast & PIN Control')),
            onTap: () => _openAdminPrompt(context),
          ),
          ListTile(
            leading: const Icon(Icons.info, color: Colors.blue),
            title: const Text('About Creator'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutCreatorScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.description, color: Colors.teal),
            title: const Text('Terms & Conditions'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TermsAndConditionsScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip, color: Colors.green),
            title: const Text('Data Safety & Privacy Policy'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DataSafetyScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.orange),
            title: Text(state.tr('لاگ آؤٹ / کردار تبدیل کریں', 'Logout / Switch Role')),
            onTap: () async {
              await state.logout();
              if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text('Delete My Account', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            onTap: () async {
              await state.deleteMyAccount();
              if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
            },
          ),
        ],
      ),
    );
  }
}

class AboutCreatorScreen extends StatelessWidget {
  const AboutCreatorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About Creator')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Card(
          elevation: 4,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const CircleAvatar(
                  radius: 40,
                  backgroundColor: Color(0xFFFF5722),
                  child: Icon(Icons.person, size: 46, color: Colors.white),
                ),
                const SizedBox(height: 16),
                const Text(
                  'محمد ارشاد ولد بشیر احمد نول',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                ),
                const Text(
                  'Muhammad Irshad s/o Bashir Ahmed Noul',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: Colors.deepOrange, fontWeight: FontWeight.w600),
                ),
                const Divider(height: 28),
                const Text(
                  '📍 پتہ:\nچک نمبر 10/WB، تحصیل و ضلع وہاڑی\nChak No 10/WB, Tehsil & District Vehari\n\n'
                  '📞 رابطہ و واٹس ایپ:\n0319-3486810',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.6),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white, padding: const EdgeInsets.all(14)),
                  icon: const Icon(Icons.chat),
                  label: const Text('WhatsApp پر رابطہ کریں (0319-3486810)', style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () async {
                    final uri = Uri.parse('https://wa.me/923193486810');
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TermsAndConditionsScreen extends StatelessWidget {
  const TermsAndConditionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Terms & Conditions')),
      body: const Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          'Apna Food Express — شرائط و ضوابط:\n\n'
          '1. تمام فوڈ پوائنٹس تازہ، حلال اور معیاری کھانے فراہم کرنے کے پابند ہیں۔\n'
          '2. جھوٹے یا بلاوجہ منسوخ کیے گئے آرڈرز پر سیکیورٹی اسٹرائیک لاگو ہوتی ہے اور 5 اسٹرائیکس پر اکاؤنٹ/ڈیوائس بلاک ہو سکتی ہے۔\n'
          '3. آرڈر کنفرم ہونے سے پہلے چیٹ میں ذاتی نمبر یا واٹس ایپ لنک شیئر کرنا ممنوع ہے۔\n'
          '4. ایڈمن کو کسی بھی غیر قانونی پوسٹ یا شکایت پر اکاؤنٹ معطل کرنے کا مکمل اختیار حاصل ہے۔',
          style: TextStyle(fontSize: 15, height: 1.6),
        ),
      ),
    );
  }
}

class DataSafetyScreen extends StatelessWidget {
  const DataSafetyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Data Safety & Privacy Policy')),
      body: const Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          'Apna Food Express صارفین کی پرائیویسی کا مکمل احترام کرتا ہے:\n\n'
          '1. صارفین اور دکانداروں کے ذاتی موبائل نمبرز عوامی اسکرینز پر مخفی رکھے جاتے ہیں اور ایپ کے اندر چیٹ و وائس نوٹ کی سہولت دی جاتی ہے۔\n'
          '2. ہر سیلر کا سیلز ریکارڈ اور کمائی صرف اسی کے اپنے ڈیش بورڈ میں محفوظ رہتی ہے۔\n'
          '3. صارف جب چاہے Settings میں جا کر "Delete My Account" دبا کر اپنا اکاؤنٹ اور ڈیٹا مستقل طور پر حذف کر سکتا ہے۔',
          style: TextStyle(fontSize: 15, height: 1.6),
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
  late TextEditingController _pinCtrl;
  late TextEditingController _bannerCtrl;
  late TextEditingController _jcCtrl;
  late TextEditingController _epCtrl;
  late TextEditingController _bankCtrl;
  late TextEditingController _riderCommCtrl;
  late TextEditingController _sellerCommCtrl;
  late TextEditingController _trialCtrl;
  late TextEditingController _ptsCtrl;
  late TextEditingController _verCtrl;
  late TextEditingController _updMsgCtrl;
  final _promoCodeCtrl = TextEditingController();
  final _promoDiscCtrl = TextEditingController(text: '50');
  String? _selectedDirectTargetUid;
  final _directTitleCtrl = TextEditingController(text: '⚠️ ریچارج و اکاؤنٹ وارننگ');
  final _directMsgCtrl = TextEditingController(
    text: 'براہِ کرم اپنا والٹ جلد ریچارج کروائیں ورنہ آپ کا اکاؤنٹ / آئی ڈی بند یا معطل کر دی جائے گی۔',
  );
  bool _sendPushToAll = true;
  bool _forceUpdate = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    _pinCtrl = TextEditingController(text: s.adminSecretPin);
    _bannerCtrl = TextEditingController(text: s.bannerText);
    _jcCtrl = TextEditingController(text: s.adminJazzCashNo);
    _epCtrl = TextEditingController(text: s.adminEasyPaisaNo);
    _bankCtrl = TextEditingController(text: s.adminBankDetails);
    _riderCommCtrl = TextEditingController(text: s.riderCommissionPerOrder.toStringAsFixed(0));
    _sellerCommCtrl = TextEditingController(text: s.sellerCommissionPercent.toStringAsFixed(1));
    _trialCtrl = TextEditingController(text: s.defaultFreeTrialBalance.toStringAsFixed(0));
    _ptsCtrl = TextEditingController(text: '${s.pointsPerCompletedOrder}');
    _verCtrl = TextEditingController(text: s.latestAppVersion);
    _updMsgCtrl = TextEditingController(text: s.updateNoteText);
    _forceUpdate = s.forceUpdateRequired;
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    _bannerCtrl.dispose();
    _jcCtrl.dispose();
    _epCtrl.dispose();
    _bankCtrl.dispose();
    _riderCommCtrl.dispose();
    _sellerCommCtrl.dispose();
    _trialCtrl.dispose();
    _ptsCtrl.dispose();
    _verCtrl.dispose();
    _updMsgCtrl.dispose();
    _promoCodeCtrl.dispose();
    _promoDiscCtrl.dispose();
    _directTitleCtrl.dispose();
    _directMsgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('👑 Admin Auto-Pilot Panel')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Text('💰 کل جمع شدہ ایڈمن کمیشن (Total Commission Earned)', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text('Rs. ${state.totalAdminCommissionEarned.toStringAsFixed(0)}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.green)),
                  StreamBuilder<FireSnap>(
                    stream: FirebaseFirestore.instance.collection('users').snapshots(),
                    builder: (_, uSnap) {
                      final totalUsers = uSnap.data?.docs.length ?? 0;
                      return Text('کل رجسٹرڈ صارفین و فوڈ پوائنٹس: $totalUsers', style: const TextStyle(fontSize: 12));
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('users').snapshots(),
            builder: (_, uSnap) {
              final allUsers = uSnap.data?.docs ?? [];
              final lowOrMinusAccounts = allUsers.where((doc) {
                final ud = doc.data();
                final role = (ud['role'] ?? 'customer').toString();
                if (role != 'seller' && role != 'rider') return false;
                final double bal = ((ud['walletBalance'] ?? 0) as num).toDouble();
                return bal <= 50.0;
              }).toList()
                ..sort((a, b) => (((a.data()['walletBalance'] ?? 0) as num).toDouble()).compareTo(((b.data()['walletBalance'] ?? 0) as num).toDouble()));

              if (lowOrMinusAccounts.isEmpty) return const SizedBox.shrink();

              return Card(
                shape: RoundedRectangleBorder(side: const BorderSide(color: Colors.red), borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('🚨 مائنس یا ختم ہونے والے والٹ اکاؤنٹس (${lowOrMinusAccounts.length}):', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red, fontSize: 15)),
                      const SizedBox(height: 6),
                      ...lowOrMinusAccounts.map((uDoc) {
                        final ud = uDoc.data();
                        final double bal = ((ud['walletBalance'] ?? 0) as num).toDouble();
                        final bool isSusp = ud['isSuspended'] == true;
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${ud['name']} (${ud['role']}) • ${ud['city'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('Wallet: Rs. ${bal.toStringAsFixed(0)} ${bal < 0 ? "(MINUS ⚠️)" : "(LOW)"} • ${isSusp ? "Suspended" : "Active"}', style: const TextStyle(color: Colors.red)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Send Recharge Warning',
                                icon: const Icon(Icons.notification_important, color: Colors.deepOrange),
                                onPressed: () async {
                                  await state.sendDirectMessageToUser(
                                    targetUid: uDoc.id,
                                    title: '⚠️ فوری والٹ ریچارج وارننگ',
                                    message: 'آپ کا والٹ بیلنس Rs. ${bal.toStringAsFixed(0)} رہ گیا ہے۔ براہِ کرم فوری ریچارج کروائیں ورنہ اکاؤنٹ بند ہو جائے گا۔',
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ ریچارج وارننگ بھیج دی گئی!')));
                                },
                              ),
                              IconButton(
                                tooltip: 'Suspend / Activate',
                                icon: Icon(isSusp ? Icons.lock_open : Icons.block, color: isSusp ? Colors.green : Colors.red),
                                onPressed: () => state.toggleUserBadgeOrSuspend(uDoc.id, suspend: !isSusp),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pinCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '🔐 Change Secret Admin PIN (نیا خفیہ پن)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(controller: _bannerCtrl, decoration: const InputDecoration(labelText: '📢 Broadcast Message / Home Banner', border: OutlineInputBorder())),
          CheckboxListTile(
            title: const Text('سب صارفین کو بینک تفصیلات و لائیو نوٹیفکیشن الرٹ بھی بھیجیں'),
            value: _sendPushToAll,
            onChanged: (v) => setState(() => _sendPushToAll = v ?? true),
          ),
          TextField(controller: _jcCtrl, decoration: const InputDecoration(labelText: 'Admin JazzCash Number (ریچارج کے لیے)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: _epCtrl, decoration: const InputDecoration(labelText: 'Admin EasyPaisa Number (ریچارج کے لیے)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: _bankCtrl, decoration: const InputDecoration(labelText: 'Admin Bank Details (بینک نام اور اکاؤنٹ نمبر)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: TextField(controller: _sellerCommCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Seller Comm (%)', border: OutlineInputBorder()))),
              const SizedBox(width: 6),
              Expanded(child: TextField(controller: _riderCommCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Rider Comm (Rs)', border: OutlineInputBorder()))),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: TextField(controller: _trialCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Free Trial (Rs)', border: OutlineInputBorder()))),
              const SizedBox(width: 6),
              Expanded(child: TextField(controller: _ptsCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Loyalty Pts/Order', border: OutlineInputBorder()))),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: TextField(controller: _verCtrl, decoration: const InputDecoration(labelText: 'Latest App Version (e.g. 1.0.0)', border: OutlineInputBorder()))),
              const SizedBox(width: 6),
              Expanded(
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Force Update', style: TextStyle(fontSize: 12)),
                  value: _forceUpdate,
                  onChanged: (v) => setState(() => _forceUpdate = v ?? false),
                ),
              ),
            ],
          ),
          TextField(controller: _updMsgCtrl, decoration: const InputDecoration(labelText: 'App Update Notice Message', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.deepOrange, foregroundColor: Colors.white, padding: const EdgeInsets.all(15)),
            onPressed: () async {
              await state.updateAdminConfig(
                newPin: _pinCtrl.text,
                banner: _bannerCtrl.text,
                jc: _jcCtrl.text,
                ep: _epCtrl.text,
                bank: _bankCtrl.text,
                riderComm: double.tryParse(_riderCommCtrl.text) ?? 20.0,
                sellerCommPct: double.tryParse(_sellerCommCtrl.text) ?? 5.0,
                freeTrialAmt: double.tryParse(_trialCtrl.text) ?? 500.0,
                loyaltyPtsPerOrder: int.tryParse(_ptsCtrl.text) ?? 15,
                appVer: _verCtrl.text,
                forceUpdate: _forceUpdate,
                updateMsg: _updMsgCtrl.text,
                sendGlobalNotification: _sendPushToAll,
              );
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ تمام ترتیبات، بینک تفصیلات، نیا پن اور براڈکاسٹ محفوظ ہو گیا!')));
            },
            child: const Text('Save All Settings & Broadcast Live', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          const Divider(height: 28),
          const Text('✉️ مخصوص دکان / فوڈ پوائنٹ / کسٹمر / رائیڈر کو پیغام یا ریچارج وارننگ:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('users').snapshots(),
            builder: (_, uSnap) {
              final users = uSnap.data?.docs ?? [];
              if (users.isEmpty) return const Padding(padding: EdgeInsets.all(8), child: Text('ابھی کوئی صارف رجسٹرڈ نہیں ہے۔'));
              final validUid = users.any((u) => u.id == _selectedDirectTargetUid) ? _selectedDirectTargetUid! : users.first.id;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        value: validUid,
                        decoration: const InputDecoration(labelText: 'مخصوص صارف / دکان / کسٹمر چنیں', border: OutlineInputBorder(), isDense: true),
                        items: users.map((uDoc) {
                          final ud = uDoc.data();
                          return DropdownMenuItem<String>(
                            value: uDoc.id,
                            child: Text('${ud['name'] ?? uDoc.id} (${ud['role'] ?? 'user'}) • ${ud['city'] ?? ''}'),
                          );
                        }).toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _selectedDirectTargetUid = v);
                        },
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _directTitleCtrl,
                        decoration: const InputDecoration(labelText: 'پیغام کا عنوان (Title)', border: OutlineInputBorder(), isDense: true),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _directMsgCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(labelText: 'مخصوص پیغام / ریچارج وارننگ لکھیں', border: OutlineInputBorder(), isDense: true),
                      ),
                      const SizedBox(height: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.red[700], foregroundColor: Colors.white),
                        icon: const Icon(Icons.send),
                        label: const Text('صرف اس مخصوص صارف کو پیغام بھیجیں'),
                        onPressed: () async {
                          await state.sendDirectMessageToUser(
                            targetUid: validUid,
                            title: _directTitleCtrl.text,
                            message: _directMsgCtrl.text,
                          );
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('✅ مخصوص صارف کو پیغام اور الرٹ بھیج دیا گیا!')),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const Divider(height: 28),
          const Text('🎟️ نیا پرومو کوڈ بنائیں (Custom Promo Generator):', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: TextField(controller: _promoCodeCtrl, decoration: const InputDecoration(labelText: 'Code (e.g. VEHARI100)', border: OutlineInputBorder(), isDense: true))),
              const SizedBox(width: 6),
              SizedBox(width: 90, child: TextField(controller: _promoDiscCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Rs.', border: OutlineInputBorder(), isDense: true))),
              const SizedBox(width: 6),
              ElevatedButton(
                onPressed: () async {
                  await state.addPromoCodeByAdmin(_promoCodeCtrl.text, int.tryParse(_promoDiscCtrl.text) ?? 50);
                  _promoCodeCtrl.clear();
                },
                child: const Text('Add'),
              ),
            ],
          ),
          const Divider(height: 28),
          const Text('💳 ریچارج TID درخواستیں (Approve / Reject Topups):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('topup_requests').where('status', isEqualTo: 'Pending').snapshots(),
            builder: (_, tSnap) {
              final reqs = tSnap.data?.docs ?? [];
              if (reqs.isEmpty) return const Padding(padding: EdgeInsets.all(8), child: Text('کوئی زیرِ التواء TID درخواست نہیں ہے۔'));
              return Column(
                children: reqs.map((r) {
                  final rd = r.data();
                  return Card(
                    child: ListTile(
                      title: Text('${rd['userName']} (${rd['role']}) — Rs. ${rd['amount']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('TID: ${rd['tid']}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(icon: const Icon(Icons.check_circle, color: Colors.green), onPressed: () => state.approveOrRejectTopup(r.id, rd, true)),
                          IconButton(icon: const Icon(Icons.cancel, color: Colors.red), onPressed: () => state.approveOrRejectTopup(r.id, rd, false)),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const Divider(height: 28),
          const Text('⚠️ شکایات اور ریفنڈ کلیمز (Disputes & Reports):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('reports').orderBy('createdAt', descending: true).snapshots(),
            builder: (_, rSnap) {
              final reps = rSnap.data?.docs ?? [];
              if (reps.isEmpty) return const Padding(padding: EdgeInsets.all(8), child: Text('ابھی کوئی شکایت یا ریفنڈ کلیم نہیں ہے۔'));
              return Column(
                children: reps.map((rep) {
                  final rd = rep.data();
                  return Card(
                    child: ListTile(
                      title: Text('${rd['reporterName']} (${rd['targetType']})', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(rd['reason'] ?? ''),
                      trailing: IconButton(
                        icon: const Icon(Icons.check_circle, color: Colors.green),
                        onPressed: () => rep.reference.delete(),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const Divider(height: 28),
          const Text('🏪 فوڈ پوائنٹس و یوزرز کنٹرول (Blue Tick & Suspend):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('users').snapshots(),
            builder: (_, uSnap) {
              final users = uSnap.data?.docs ?? [];
              return Column(
                children: users.map((uDoc) {
                  final ud = uDoc.data();
                  final String role = (ud['role'] ?? 'customer').toString();
                  final bool isVerified = ud['isVerifiedBadge'] == true;
                  final bool isSusp = ud['isSuspended'] == true;
                  final String walletText = (role == 'seller' || role == 'rider')
                      ? 'Wallet: Rs. ${((ud['walletBalance'] ?? 0) as num).toStringAsFixed(0)} • '
                      : '';
                  return Card(
                    child: ListTile(
                      title: Text('${ud['name']} ($role) ${isVerified ? "✅" : ""}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('$walletText${ud['city'] ?? ''} • ${isSusp ? "Suspended" : "Active"}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Toggle Verified Blue Tick',
                            icon: Icon(Icons.verified, color: isVerified ? Colors.blue : Colors.grey),
                            onPressed: () => state.toggleUserBadgeOrSuspend(uDoc.id, verifiedBadge: !isVerified),
                          ),
                          IconButton(
                            tooltip: 'Suspend / Activate Account',
                            icon: Icon(isSusp ? Icons.lock_open : Icons.block, color: isSusp ? Colors.green : Colors.red),
                            onPressed: () => state.toggleUserBadgeOrSuspend(uDoc.id, suspend: !isSusp),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}