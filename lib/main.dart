import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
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
  int qty;
  CartItem({required this.dealId, required this.deal, this.qty = 1});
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

  // Language: true = Pure Urdu, false = Pure English
  bool isUrdu = true;
  String tr(String ur, String en) => isUrdu ? ur : en;

  bool isLoading = true;
  bool seenOnboarding = false;
  String? userRole;
  String userId = '';
  String userName = '';
  String userEmail = '';
  bool emailVerified = false;
  String userPhone = '';
  String userCity = 'Vehari';
  String deviceId = '';
  bool deviceLocked = false;
  bool isSuspended = false;
  int fakeOrderStrikes = 0;

  String searchQuery = '';
  String selectedCategory = 'All';
  int maxBudgetFilter = 0;
  String? filterShopId;
  List<String> followedShops = [];
  List<String> savedDealIds = [];
  List<String> likedDealIds = [];
  final List<CartItem> cart = [];

  // Admin Auto-Pilot Config (Controlled via 7860)
  String bannerText = '🔥 خوش آمدید! وہاڑی اور پورے پاکستان کی بہترین لائیو فوڈ ڈیلز';
  String adminJazzCashNo = '03193486810';
  String adminEasyPaisaNo = '03238829810';
  String adminBankDetails = 'Meezan Bank - Muhammad Irshad';
  double riderCommissionPerOrder = 20.0;
  double sellerCommissionPercent = 5.0;
  double defaultFreeTrialBalance = 500.0;
  double totalAdminCommissionEarned = 0.0;
  Map<String, int> promoCodes = {'APNA50': 50, 'VIP100': 100};

  // Seller Wallet, Profile, Location & Own Payment Numbers
  double sellerWalletBalance = 500.0;
  bool sellerBusyMode = false;
  bool sellerVerifiedBadge = false;
  String shopOpenTime = '10:00 AM';
  String shopCloseTime = '11:30 PM';
  int minOrderAmount = 250;
  double deliveryRangeKm = 8.0;
  String shopBio = 'تازہ اور معیاری پاکستانی کھانے، فاسٹ فوڈ اور فیملی ڈیلز!';
  String shopBazaarStreet = 'مین بازار، وہاڑی';
  String shopLandmark = 'نزد جنرل بس اسٹینڈ';
  String shopMapLink = '';
  String sellerJazzCashNo = '';
  String sellerEasyPaisaNo = '';
  String shopLogoBase64 = '';
  String shopCoverBase64 = '';

  // Rider Settings
  bool riderOnline = true;
  double riderWalletBalance = 500.0;

  StreamSubscription? _configSub;
  StreamSubscription? _userSub;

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
      seenOnboarding = prefs.getBool('seenOnboarding') ?? false;
      userRole = prefs.getString('userRole');
      userId = prefs.getString('userId') ?? '';
      userName = prefs.getString('userName') ?? '';
      userEmail = prefs.getString('userEmail') ?? '';
      emailVerified = prefs.getBool('emailVerified') ?? false;
      userPhone = prefs.getString('userPhone') ?? '';
      userCity = prefs.getString('userCity') ?? 'Vehari';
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
      shopBazaarStreet = prefs.getString('shopBazaarStreet') ?? shopBazaarStreet;
      shopLandmark = prefs.getString('shopLandmark') ?? shopLandmark;
      shopMapLink = prefs.getString('shopMapLink') ?? '';
      sellerJazzCashNo = prefs.getString('sellerJazzCashNo') ?? userPhone;
      sellerEasyPaisaNo = prefs.getString('sellerEasyPaisaNo') ?? userPhone;
      shopLogoBase64 = prefs.getString('shopLogoBase64') ?? '';
      shopCoverBase64 = prefs.getString('shopCoverBase64') ?? '';

      await prefs.setString('deviceId', deviceId);
      _listenToAdminConfig();
      if (userId.isNotEmpty) {
        _listenToCurrentUserDoc(userId);
      }
    } catch (e) {
      _activeError = (_activeError == null) ? 'Init Error: $e' : '$_activeError\nInit Error: $e';
    }
    isLoading = false;
    notifyListeners();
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
            bannerText = d['bannerText'] ?? bannerText;
            adminJazzCashNo = d['jazzCashNo'] ?? adminJazzCashNo;
            adminEasyPaisaNo = d['easyPaisaNo'] ?? adminEasyPaisaNo;
            adminBankDetails = d['bankDetails'] ?? adminBankDetails;
            riderCommissionPerOrder = ((d['riderCommissionPerOrder'] ?? 20.0) as num).toDouble();
            sellerCommissionPercent = ((d['sellerCommissionPercent'] ?? 5.0) as num).toDouble();
            defaultFreeTrialBalance = ((d['defaultFreeTrialBalance'] ?? 500.0) as num).toDouble();
            totalAdminCommissionEarned = ((d['totalAdminCommissionEarned'] ?? 0.0) as num).toDouble();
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
          if (u['walletBalance'] != null) {
            final w = (u['walletBalance'] as num).toDouble();
            if (userRole == 'seller') sellerWalletBalance = w;
            if (userRole == 'rider') riderWalletBalance = w;
          }
          if (u['shopLogoBase64'] != null) shopLogoBase64 = u['shopLogoBase64'];
          if (u['shopCoverBase64'] != null) shopCoverBase64 = u['shopCoverBase64'];
          if (u['shopBazaarStreet'] != null) shopBazaarStreet = u['shopBazaarStreet'];
          if (u['shopLandmark'] != null) shopLandmark = u['shopLandmark'];
          if (u['shopMapLink'] != null) shopMapLink = u['shopMapLink'];
          if (u['sellerJazzCashNo'] != null) sellerJazzCashNo = u['sellerJazzCashNo'];
          if (u['sellerEasyPaisaNo'] != null) sellerEasyPaisaNo = u['sellerEasyPaisaNo'];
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
    super.dispose();
  }

  Future<void> completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('seenOnboarding', true);
    seenOnboarding = true;
    notifyListeners();
  }

  // Cloud Registration & Verified Login
  Future<String?> registerOrLoginAccount({
    required bool isNewRegistration,
    required String role,
    required String name,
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
          userEmail = savedEmail.isNotEmpty ? savedEmail : cleanEmail;
          userCity = (data['city'] ?? city).toString();
          emailVerified = data['emailVerified'] == true;
          final w = ((data['walletBalance'] ?? defaultFreeTrialBalance) as num).toDouble();
          if (role == 'seller') sellerWalletBalance = w;
          if (role == 'rider') riderWalletBalance = w;
        } else {
          if (snap.exists && snap.data() != null) {
            return tr('یہ نمبر پہلے سے رجسٹرڈ ہے! اوپر "Login" ٹیب سے لاگ ان کریں۔', 'Already registered! Switch to Login tab.');
          }
          userName = name.trim();
          userEmail = cleanEmail;
          userCity = city;
          emailVerified = true;
          sellerWalletBalance = defaultFreeTrialBalance;
          riderWalletBalance = defaultFreeTrialBalance;
          sellerJazzCashNo = cleanPhone;
          sellerEasyPaisaNo = cleanPhone;

          await docRef.set({
            'userId': uid,
            'role': role,
            'name': userName,
            'email': userEmail,
            'password': password.trim(),
            'phone': cleanPhone,
            'city': userCity,
            'emailVerified': true,
            'isSuspended': false,
            'isVerifiedBadge': false,
            'walletBalance': defaultFreeTrialBalance,
            'shopBio': shopBio,
            'shopBazaarStreet': shopBazaarStreet,
            'shopLandmark': shopLandmark,
            'shopMapLink': '',
            'sellerJazzCashNo': cleanPhone,
            'sellerEasyPaisaNo': cleanPhone,
            'openTime': shopOpenTime,
            'closeTime': shopCloseTime,
            'deviceId': deviceId,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      } catch (e) {
        return 'Server Error: $e';
      }
    } else {
      userName = name.trim().isEmpty ? 'User $cleanPhone' : name.trim();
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
    await prefs.setString('userEmail', userEmail);
    await prefs.setBool('emailVerified', emailVerified);
    await prefs.setString('userPhone', userPhone);
    await prefs.setString('userCity', userCity);
    await prefs.setDouble('sellerWalletBalance', sellerWalletBalance);
    await prefs.setDouble('riderWalletBalance', riderWalletBalance);

    _listenToCurrentUserDoc(userId);
    notifyListeners();
    return null;
  }

  Future<void> logout() async {
    _userSub?.cancel();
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
    if (followedShops.contains(shopId)) {
      followedShops.remove(shopId);
    } else {
      followedShops.add(shopId);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('followedShops', followedShops);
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

  String addToCart(String dealId, JsonMap deal) {
    final newShopId = (deal['shopId'] ?? '').toString();
    if (cart.isNotEmpty) {
      final currentShopId = (cart.first.deal['shopId'] ?? '').toString();
      if (currentShopId != newShopId) {
        return tr('ایک وقت میں صرف ایک ہی دکان کے آئٹمز کارٹ میں شامل ہو سکتے ہیں!', 'Only items from one shop can be added at a time!');
      }
    }
    final existingIdx = cart.indexWhere((c) => c.dealId == dealId);
    if (existingIdx >= 0) {
      cart[existingIdx].qty++;
    } else {
      cart.add(CartItem(dealId: dealId, deal: deal, qty: 1));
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

  Future<void> reportContent(String targetType, String targetId, String reason) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('reports').add({
      'reportedBy': userId,
      'reporterName': userName,
      'targetType': targetType,
      'targetId': targetId,
      'reason': reason,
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

  Future<void> updateFullSellerProfile({
    required bool busy,
    required String openTime,
    required String closeTime,
    required int minOrder,
    required double rangeKm,
    required String bio,
    required String bazaarStreet,
    required String landmark,
    required String mapLink,
    required String ownJazzCash,
    required String ownEasyPaisa,
    String? newLogoB64,
    String? newCoverB64,
  }) async {
    sellerBusyMode = busy;
    shopOpenTime = openTime;
    shopCloseTime = closeTime;
    minOrderAmount = minOrder;
    deliveryRangeKm = rangeKm;
    shopBio = bio;
    shopBazaarStreet = bazaarStreet;
    shopLandmark = landmark;
    shopMapLink = mapLink;
    sellerJazzCashNo = ownJazzCash;
    sellerEasyPaisaNo = ownEasyPaisa;
    if (newLogoB64 != null) shopLogoBase64 = newLogoB64;
    if (newCoverB64 != null) shopCoverBase64 = newCoverB64;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sellerBusyMode', busy);
    await prefs.setString('shopOpenTime', openTime);
    await prefs.setString('shopCloseTime', closeTime);
    await prefs.setInt('minOrderAmount', minOrder);
    await prefs.setDouble('deliveryRangeKm', rangeKm);
    await prefs.setString('shopBio', bio);
    await prefs.setString('shopBazaarStreet', bazaarStreet);
    await prefs.setString('shopLandmark', landmark);
    await prefs.setString('shopMapLink', mapLink);
    await prefs.setString('sellerJazzCashNo', ownJazzCash);
    await prefs.setString('sellerEasyPaisaNo', ownEasyPaisa);
    await prefs.setString('shopLogoBase64', shopLogoBase64);
    await prefs.setString('shopCoverBase64', shopCoverBase64);

    final db = _safeDb;
    if (db != null && userId.isNotEmpty) {
      await db.collection('users').doc(userId).set({
        'shopBio': bio,
        'shopBazaarStreet': bazaarStreet,
        'shopLandmark': landmark,
        'shopMapLink': mapLink,
        'sellerJazzCashNo': ownJazzCash,
        'sellerEasyPaisaNo': ownEasyPaisa,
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
      'shopPhone': userPhone,
      'shopLogoBase64': shopLogoBase64,
      'shopBazaarStreet': shopBazaarStreet,
      'shopLandmark': shopLandmark,
      'shopMapLink': shopMapLink,
      'sellerJazzCashNo': sellerJazzCashNo.isEmpty ? userPhone : sellerJazzCashNo,
      'sellerEasyPaisaNo': sellerEasyPaisaNo.isEmpty ? userPhone : sellerEasyPaisaNo,
      'isVerifiedBadge': sellerVerifiedBadge,
      'imagesBase64': imagesBase64,
      'imageBase64': imagesBase64.isNotEmpty ? imagesBase64.first : '',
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

  Future<String> placeOrder({
    required JsonMap deal,
    required String orderType,
    required int qty,
    required int subtotal,
    required int deliveryFee,
    required int riderTip,
    required int discount,
    required int total,
    required double advancePaid,
    required String address,
    required String notes,
    String? slipBase64,
  }) async {
    final db = _safeDb;
    if (db == null) return '';
    final String otp = (Random().nextInt(9000) + 1000).toString();
    final double adminCut = (total * (sellerCommissionPercent / 100.0));
    final shopId = (deal['shopId'] ?? '').toString();

    await db.collection('orders').add({
      'dealId': deal['dealId'] ?? '',
      'dealTitle': deal['title'],
      'shopId': shopId,
      'shopName': deal['shopName'],
      'shopPhone': deal['shopPhone'] ?? '',
      'shopAddress': '${deal['shopBazaarStreet'] ?? ''} ${deal['shopLandmark'] ?? ''}',
      'customerId': userId,
      'customerName': userName,
      'customerPhone': userPhone,
      'city': userCity,
      'orderType': orderType,
      'qty': qty,
      'subtotal': subtotal,
      'deliveryFee': deliveryFee,
      'riderTip': riderTip,
      'discount': discount,
      'total': total,
      'advancePaid': advancePaid,
      'sellerCommission': adminCut,
      'address': address,
      'notes': notes,
      'slipBase64': slipBase64 ?? '',
      'deliveryOtp': otp,
      'status': 'Placed',
      'isRated': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await pushNotification(
      shopId,
      '🔔 نیا آرڈر موصول ہوا!',
      '$userName نے ${deal['title']} (x$qty) کا آرڈر لگایا ہے — کل بل Rs. $total',
    );
    return otp;
  }

  Future<void> updateOrderStatus(String orderId, String newStatus, String customerId, String dealTitle) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('orders').doc(orderId).update({'status': newStatus});
    await pushNotification(
      customerId,
      '📦 آرڈر اپ ڈیٹ: $newStatus',
      'آپ کا آرڈر ($dealTitle) اب "$newStatus" مرحلے میں ہے۔',
    );
  }

  Future<void> cancelOrderByCustomer(String orderId, String shopId, String dealTitle) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('orders').doc(orderId).update({'status': 'Cancelled'});
    await addFakeOrderStrike();
    await pushNotification(
      shopId,
      '❌ آرڈر منسوخ',
      '$userName نے آرڈر ($dealTitle) منسوخ کر دیا۔',
    );
  }

  // Submit TID Recharge Request to Admin (for Seller or Rider)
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
      'userPhone': userPhone,
      'role': userRole,
      'tid': tid.trim(),
      'amount': amount,
      'method': method,
      'status': 'Pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // Admin Approves or Rejects Topup TID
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
    required String banner,
    required String jc,
    required String ep,
    required String bank,
    required double riderComm,
    required double sellerCommPct,
    required double freeTrialAmt,
    bool sendGlobalNotification = false,
  }) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('app_config').doc('global').set({
      'bannerText': banner,
      'jazzCashNo': jc,
      'easyPaisaNo': ep,
      'bankDetails': bank,
      'riderCommissionPerOrder': riderComm,
      'sellerCommissionPercent': sellerCommPct,
      'defaultFreeTrialBalance': freeTrialAmt,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    if (sendGlobalNotification && banner.trim().isNotEmpty) {
      await db.collection('notifications').add({
        'toUserId': 'ALL_USERS',
        'title': '📢 Apna Food Express اعلان',
        'body': banner.trim(),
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

  Future<void> completeRiderDeliveryWithCommission(String orderId, JsonMap orderData) async {
    final db = _safeDb;
    if (db == null) return;
    await db.collection('orders').doc(orderId).update({
      'status': 'Delivered',
      'riderId': userId,
      'riderName': userName,
      'deliveredAt': FieldValue.serverTimestamp(),
    });

    final double sellerCut = ((orderData['sellerCommission'] ?? 0) as num).toDouble();
    final String shopId = (orderData['shopId'] ?? '').toString();
    final double totalCut = riderCommissionPerOrder + sellerCut;

    // Deduct commission from Rider wallet
    riderWalletBalance = (riderWalletBalance - riderCommissionPerOrder).clamp(0, 999999);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('riderWalletBalance', riderWalletBalance);
    if (userId.isNotEmpty) {
      await db.collection('users').doc(userId).set({'walletBalance': riderWalletBalance}, SetOptions(merge: true));
    }

    // Deduct commission from Seller 500 Rs. trial/prepaid wallet
    if (shopId.isNotEmpty && sellerCut > 0) {
      await db.collection('users').doc(shopId).set({
        'walletBalance': FieldValue.increment(-sellerCut),
      }, SetOptions(merge: true));
    }

    // Credit Admin Commission Ledger
    await db.collection('app_config').doc('global').set({
      'totalAdminCommissionEarned': FieldValue.increment(totalCut),
    }, SetOptions(merge: true));

    await pushNotification(
      (orderData['customerId'] ?? '').toString(),
      '✅ آرڈر ڈیلیور ہو گیا!',
      'آپ کا آرڈر (${orderData['dealTitle']}) کامیابی سے ڈیلیور کر دیا گیا ہے۔',
    );
    notifyListeners();
  }
}// ============================================================================
// ONBOARDING, CLOUD VERIFIED LOGIN / REGISTER & SECURITY LOCK
// ============================================================================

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
        'sub': state.tr('وہاڑی اور پورے پاکستان کے بہترین کھانے، 24 گھنٹے فوڈ اسٹوریز اور لائیو ڈیلز!', 'Best food across Vehari & Pakistan, 24-hour food stories & live deals!'),
      },
      {
        'icon': '🎉',
        'title': state.tr('4 آرڈر طریقے اور ایونٹ ہال بکنگ', '4 Order Modes & Event Hall Booking'),
        'sub': state.tr('ہوم ڈیلیوری، سیلف پک اپ، ٹیبل بکنگ اور پارٹی ہال بکنگ مع 30% ایڈوانس۔', 'Home delivery, self-pickup, table booking & party hall with 30% advance.'),
      },
      {
        'icon': '🤝',
        'title': state.tr('فائور طرز کی ریٹ آفر اور وائس کنٹرولز', 'Fiverr-Style Rate Offers & Voice Controls'),
        'sub': state.tr('براہِ راست ریٹ پیشکش بھیجیں، وائس نوٹ روکیں/ڈیلیٹ کریں اور لائیو ٹریک کریں۔', 'Send custom rate offers, pause/delete voice notes & track live.'),
      },
    ];

    return Scaffold(
      appBar: AppBar(
        actions: [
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
                      Text(pages[i]['sub']!, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: Colors.grey[700])),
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
                  value: _city,
                  decoration: InputDecoration(
                    labelText: state.tr('شہر منتخب کریں', 'Select City'),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.location_city, color: Colors.green),
                  ),
                  items: ['Vehari', 'Multan', 'Lahore', 'Burewala', 'Mailsi', 'Islamabad', 'Karachi', 'Faisalabad', 'All Cities']
                      .map((c) => DropdownMenuItem(value: c, child: Text('🇵🇰 $c')))
                      .toList(),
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
            TextField(controller: pinCtrl, keyboardType: TextInputType.number, obscureText: true, decoration: const InputDecoration(labelText: 'Admin PIN', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () {
                if (pinCtrl.text.trim() == '7860') state.unlockDeviceByAdmin();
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
// CUSTOMER VIP FEED (STORIES, TIKTOK SWIPE VIEW, 2-COL GRID, SHOP PROFILE)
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
      const AiStudioAndAssistantScreen(),
    ];

    return Scaffold(
      body: screens[_tab],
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
          NavigationDestination(icon: const Icon(Icons.auto_awesome), label: state.tr('AI اسٹوڈیو', 'AI Studio')),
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
  bool _tikTokSwipeMode = false;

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
              Text('📍 ${state.userCity}', style: const TextStyle(fontSize: 11, color: Colors.deepOrange)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: state.tr('ٹک ٹاک سوائپ ویو', 'TikTok Swipe View'),
              icon: Icon(_tikTokSwipeMode ? Icons.grid_view : Icons.amp_stories, color: Colors.purple),
              onPressed: () => setState(() => _tikTokSwipeMode = !_tikTokSwipeMode),
            ),
            IconButton(
              icon: const Icon(Icons.favorite, color: Colors.red),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SavedDealsScreen())),
            ),
            StreamBuilder<FireSnap>(
              stream: FirebaseFirestore.instance
                  .collection('notifications')
                  .where('toUserId', whereIn: [state.userId, 'ALL_USERS'])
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
              icon: const Icon(Icons.qr_code_scanner, color: Colors.deepOrange),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScannerScreen())),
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
              color: Colors.amber[100],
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
                        hintText: state.tr('شہر، ڈش یا فوڈ پوائنٹ تلاش کریں...', 'Search city, dish or food point...'),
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

                  final filtered = allDocs.where((doc) {
                    final d = doc.data();
                    if (state.filterShopId != null && state.filterShopId!.isNotEmpty && d['shopId'] != state.filterShopId) return false;
                    if (state.selectedCategory != 'All' && (d['category'] ?? 'Fast Food') != state.selectedCategory) return false;
                    final int price = ((d['price'] ?? 0) as num).toInt();
                    if (state.maxBudgetFilter > 0 && price > state.maxBudgetFilter) return false;
                    if (state.searchQuery.trim().isNotEmpty) {
                      final q = state.searchQuery.toLowerCase();
                      final t = (d['title'] ?? '').toString().toLowerCase();
                      final s = (d['shopName'] ?? '').toString().toLowerCase();
                      final c = (d['city'] ?? '').toString().toLowerCase();
                      if (!t.contains(q) && !s.contains(q) && !c.contains(q)) return false;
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

                  final nearMe = filtered.where((doc) => state.userCity == 'All Cities' || (doc.data()['city'] ?? 'Vehari') == state.userCity).toList();
                  final bestDeals = List<QueryDocumentSnapshot<JsonMap>>.from(filtered)
                    ..sort((a, b) => (((a.data()['price'] ?? 9999) as num).toInt()).compareTo(((b.data()['price'] ?? 9999) as num).toInt()));
                  final following = filtered.where((doc) => state.followedShops.contains((doc.data()['shopId'] ?? '').toString())).toList();

                  return Column(
                    children: [
                      // 24-Hour Food Stories Row
                      if (allDocs.isNotEmpty)
                        SizedBox(
                          height: 76,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            itemCount: allDocs.take(10).length,
                            itemBuilder: (_, i) {
                              final doc = allDocs[i];
                              final d = doc.data();
                              final imgB64 = (d['imageBase64'] ?? '').toString();
                              Uint8List? b;
                              if (imgB64.isNotEmpty) {
                                try {
                                  b = base64Decode(imgB64);
                                } catch (_) {}
                              }
                              return Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: InkWell(
                                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookingDetailsScreen(dealId: doc.id, deal: d))),
                                  child: Column(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(2),
                                        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Colors.deepOrange, Colors.amber])),
                                        child: CircleAvatar(
                                          radius: 22,
                                          backgroundColor: Colors.orange[100],
                                          backgroundImage: b != null ? MemoryImage(b) : null,
                                          child: b == null ? const Text('🍔') : null,
                                        ),
                                      ),
                                      SizedBox(
                                        width: 56,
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
      return Center(child: Text(state.tr('ابھی کوئی ڈیل موجود نہیں۔', 'No deals available here yet.')));
    }

    if (_tikTokSwipeMode) {
      return PageView.builder(
        scrollDirection: Axis.vertical,
        itemCount: docs.length,
        itemBuilder: (_, i) {
          final doc = docs[i];
          final d = doc.data();
          final imgB64 = (d['imageBase64'] ?? '').toString();
          Uint8List? bytes;
          if (imgB64.isNotEmpty) {
            try {
              bytes = base64Decode(imgB64);
            } catch (_) {}
          }
          return Card(
            margin: const EdgeInsets.all(12),
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (bytes != null) Image.memory(bytes, fit: BoxFit.cover) else Container(color: Colors.orange[200], child: const Center(child: Text('🍲', style: TextStyle(fontSize: 80)))),
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black87]),
                  ),
                ),
                Positioned(
                  bottom: 20,
                  left: 16,
                  right: 16,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${d['title']}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                      Text('🏪 ${d['shopName']} (${d['city']}) • Rs. ${d['price']}', style: const TextStyle(color: Colors.amber, fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 10),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookingDetailsScreen(dealId: doc.id, deal: d))),
                        child: Text(state.tr('ابھی آرڈر کریں', 'Order Now')),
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

    return GridView.builder(
      padding: const EdgeInsets.all(10),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.62,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: docs.length,
      itemBuilder: (context, i) => _buildVipGridCard(context, docs[i].id, docs[i].data()),
    );
  }

  Widget _buildVipGridCard(BuildContext context, String docId, JsonMap d) {
    final state = context.watch<AppState>();
    final String shopId = (d['shopId'] ?? '').toString();
    final bool following = state.isFollowing(shopId);
    final bool saved = state.isSaved(docId);
    final bool inStock = d['inStock'] != false;
    final bool isBusy = d['isBusy'] == true;
    final bool verified = d['isVerifiedBadge'] == true;
    final double rating = ((d['rating'] ?? 4.9) as num).toDouble();
    final int price = ((d['price'] ?? 0) as num).toInt();
    final int origPrice = ((d['originalPrice'] ?? price) as num).toInt();
    final int saveRs = origPrice > price ? (origPrice - price) : 0;

    final String imgB64 = (d['imageBase64'] ?? '').toString();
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
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookingDetailsScreen(dealId: docId, deal: d))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                if (bytes != null)
                  Image.memory(bytes, height: 112, width: double.infinity, fit: BoxFit.cover)
                else
                  Container(height: 112, width: double.infinity, color: Colors.orange[100], child: const Center(child: Text('🍔', style: TextStyle(fontSize: 38)))),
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
                    Text(d['title'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PublicShopProfileScreen(
                            shopId: shopId,
                            shopName: (d['shopName'] ?? 'Food Point').toString(),
                            shopCity: (d['city'] ?? 'Vehari').toString(),
                            shopPhone: (d['shopPhone'] ?? '').toString(),
                          ),
                        ),
                      ),
                      child: Text(
                        '${d['shopName']} ${verified ? "✅" : ""} • ${d['city']}',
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
                                color: following ? Colors.deepOrange[50] : Colors.grey[200],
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
                            final msg = state.addToCart(docId, d);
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
}// ============================================================================
// PUBLIC FOOD POINT PROFILE PAGE (ALL DEALS, LOCATION, DP, CALL, CHAT)
// ============================================================================

class PublicShopProfileScreen extends StatelessWidget {
  final String shopId;
  final String shopName;
  final String shopCity;
  final String shopPhone;

  const PublicShopProfileScreen({
    super.key,
    required this.shopId,
    required this.shopName,
    required this.shopCity,
    required this.shopPhone,
  });

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(shopName)),
      body: ListView(
        children: [
          StreamBuilder<DocumentSnapshot<JsonMap>>(
            stream: FirebaseFirestore.instance.collection('users').doc(shopId).snapshots(),
            builder: (_, uSnap) {
              final u = uSnap.data?.data() ?? {};
              final String logoB64 = (u['shopLogoBase64'] ?? '').toString();
              final String coverB64 = (u['shopCoverBase64'] ?? '').toString();
              final String bio = (u['shopBio'] ?? 'تازہ اور معیاری کھانے دستیاب ہیں!').toString();
              final String bazaar = (u['shopBazaarStreet'] ?? '').toString();
              final String landmark = (u['shopLandmark'] ?? '').toString();
              final String mapLink = (u['shopMapLink'] ?? '').toString();
              final String phone = (u['phone'] ?? shopPhone).toString();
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
                        height: 140,
                        width: double.infinity,
                        color: Colors.deepOrange[200],
                        child: coverBytes != null
                            ? Image.memory(coverBytes, fit: BoxFit.cover)
                            : const Center(child: Text('🍲 Apna Food Express Partner', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18))),
                      ),
                      Positioned(
                        bottom: -32,
                        left: 16,
                        child: CircleAvatar(
                          radius: 38,
                          backgroundColor: Colors.white,
                          child: CircleAvatar(
                            radius: 35,
                            backgroundColor: const Color(0xFFFF5722),
                            backgroundImage: logoBytes != null ? MemoryImage(logoBytes) : null,
                            child: logoBytes == null ? const Icon(Icons.store, size: 34, color: Colors.white) : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 38),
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
                        Text('📍 $shopCity • ${u['openTime'] ?? '10:00 AM'} - ${u['closeTime'] ?? '11:30 PM'}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w600)),
                        if (bazaar.isNotEmpty || landmark.isNotEmpty)
                          Text('🏪 $bazaar ($landmark)', style: TextStyle(fontSize: 13, color: Colors.grey[800])),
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
                                    otherUserPhone: phone,
                                    dealTitle: 'Shop Inquiry',
                                  ),
                                ),
                              ),
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.call, size: 16, color: Colors.green),
                              label: Text(state.tr('کال کریں', 'Call')),
                              onPressed: () async {
                                final uri = Uri(scheme: 'tel', path: phone);
                                await launchUrl(uri, mode: LaunchMode.externalApplication);
                              },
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
          const Divider(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(state.tr('🍽️ اس فوڈ پوائنٹ کی تمام ڈیلز اور آفرز:', '🍽️ All Deals & Offers by this Food Point:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('deals').where('shopId', isEqualTo: shopId).snapshots(),
            builder: (_, dSnap) {
              if (!dSnap.hasData) return const Center(child: CircularProgressIndicator());
              final docs = dSnap.data!.docs;
              if (docs.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(state.tr('اس دکان کی ابھی کوئی ڈیل پوسٹ نہیں ہوئی۔', 'No deals posted by this shop yet.')),
                );
              }
              return Column(
                children: docs.map((doc) {
                  final d = doc.data();
                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: ListTile(
                      title: Text(d['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('Rs. ${d['price']} (Orig: Rs.${d['originalPrice'] ?? d['price']}) • ⭐ ${d['rating'] ?? 4.9}'),
                      trailing: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookingDetailsScreen(dealId: doc.id, deal: d))),
                        child: Text(state.tr('آرڈر', 'Order')),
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
          final docs = snapshot.data!.docs.where((d) => state.savedDealIds.contains(d.id)).toList();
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
  final _addrCtrl = TextEditingController();
  int _discount = 0;
  int _riderTip = 0;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    int subtotal = 0;
    for (final item in state.cart) {
      subtotal += (((item.deal['price'] ?? 0) as num).toInt()) * item.qty;
    }
    final int delivery = state.cart.isEmpty ? 0 : (((state.cart.first.deal['delivery'] ?? 50) as num).toInt());
    final int total = (subtotal + delivery + _riderTip - _discount).clamp(0, 999999);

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
                    title: Text(item.deal['title'] ?? ''),
                    subtitle: Text('Rs. ${item.deal['price']} x ${item.qty}'),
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
                  decoration: InputDecoration(labelText: state.tr('مکمل ڈیلیوری ایڈریس', 'Complete Delivery Address'), border: const OutlineInputBorder()),
                ),
                const SizedBox(height: 14),
                Text('Subtotal: Rs. $subtotal | Delivery: Rs. $delivery | Tip: Rs. $_riderTip | Discount: Rs. $_discount'),
                Text('${state.tr('کل قابلِ ادا رقم:', 'Total Payable:')} Rs. $total', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.green)),
                const SizedBox(height: 14),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white, padding: const EdgeInsets.all(15)),
                  onPressed: () async {
                    final combinedTitle = state.cart.map((e) => '${e.deal['title']} (x${e.qty})').join(', ');
                    final firstDeal = Map<String, dynamic>.from(state.cart.first.deal);
                    firstDeal['title'] = combinedTitle;
                    final otp = await state.placeOrder(
                      deal: firstDeal,
                      orderType: 'Home Delivery',
                      qty: 1,
                      subtotal: subtotal,
                      deliveryFee: delivery,
                      riderTip: _riderTip,
                      discount: _discount,
                      total: total,
                      advancePaid: 0,
                      address: _addrCtrl.text.trim().isEmpty ? state.userCity : _addrCtrl.text.trim(),
                      notes: 'Cart Multi-Item Order',
                    );
                    state.clearCart();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('✅ آرڈر لگ گیا! Delivery OTP: $otp')));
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
  int _qty = 1;
  String _eventType = 'Birthday Party';
  int _guests = 25;
  DateTime _eventDate = DateTime.now().add(const Duration(days: 1));
  bool _balloonDecor = true;
  bool _ledLighting = true;
  bool _stageMusic = false;
  final _addressCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _promoCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();
  int _discount = 0;
  int _riderTip = 0;
  String? _slipBase64;
  bool _submitting = false;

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
    final int price = ((widget.deal['price'] ?? 0) as num).toInt();
    final int origPrice = ((widget.deal['originalPrice'] ?? price) as num).toInt();
    final int delivery = _orderType == 'Home Delivery' ? ((widget.deal['delivery'] ?? 50) as num).toInt() : 0;

    int decorCost = 0;
    if (_orderType == 'Birthday / Event Hall') {
      if (_balloonDecor) decorCost += 2500;
      if (_ledLighting) decorCost += 2500;
      if (_stageMusic) decorCost += 5000;
    }

    final int subtotal = (price * _qty) + decorCost;
    final int total = (subtotal + delivery + _riderTip - _discount).clamp(0, 999999);
    final double advance = _orderType == 'Birthday / Event Hall' ? (total * 0.30) : 0.0;
    final String shopId = (widget.deal['shopId'] ?? '').toString();

    final String sellerJc = (widget.deal['sellerJazzCashNo'] ?? widget.deal['shopPhone'] ?? '').toString();
    final String sellerEp = (widget.deal['sellerEasyPaisaNo'] ?? widget.deal['shopPhone'] ?? '').toString();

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
              Share.share('🔥 Apna Food Express: ${widget.deal['title']} صرف Rs. $price میں! (${widget.deal['shopName']}, ${widget.deal['city']})');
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
            Card(
              color: Colors.orange[50],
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
                            shopCity: (widget.deal['city'] ?? 'Vehari').toString(),
                            shopPhone: (widget.deal['shopPhone'] ?? '').toString(),
                          ),
                        ),
                      ),
                      child: Text(
                        '🏪 ${widget.deal['shopName']} (${widget.deal['city']}) — پروفائل دیکھیں ↗',
                        style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.bold, decoration: TextDecoration.underline),
                      ),
                    ),
                    if ((widget.deal['shopBazaarStreet'] ?? '').toString().isNotEmpty)
                      Text('📍 ${widget.deal['shopBazaarStreet']} (${widget.deal['shopLandmark'] ?? ''})', style: const TextStyle(fontSize: 12)),
                    Text('💰 Rs. $price (اصل قیمت: Rs. $origPrice) • ڈیلیوری: Rs. ${widget.deal['delivery'] ?? 50}'),
                  ],
                ),
              ),
            ),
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
            const SizedBox(height: 10),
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
              decoration: InputDecoration(labelText: state.tr('مکمل پتا (چک / گلی / شہر)', 'Complete Delivery Address'), border: const OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesCtrl,
              decoration: InputDecoration(labelText: state.tr('خاص ہدایات', 'Special Instructions'), border: const OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.deepOrange[50], borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Subtotal: Rs. $subtotal | Delivery: Rs. $delivery | Tip: Rs. $_riderTip | Discount: Rs. $_discount'),
                  Text('${state.tr('کل بل:', 'Total Bill:')} Rs. $total', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                  if (_orderType == 'Birthday / Event Hall' || _orderType == 'Book Table')
                    Text(
                      '30% Advance: Rs. ${advance.toStringAsFixed(0)}\n🏪 دکاندار کا JazzCash: $sellerJc | EasyPaisa: $sellerEp',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.handshake, color: Colors.deepOrange),
              label: Text(state.tr('دکاندار کو اپنا ریٹ آفر بھیجیں / چیٹ و کال', 'Send Rate Offer / Live Chat & Call')),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PreOrderNegotiationScreen(
                      chatRoomId: '${state.userId}_$shopId',
                      otherUserId: shopId,
                      otherUserName: (widget.deal['shopName'] ?? 'Food Point').toString(),
                      otherUserPhone: (widget.deal['shopPhone'] ?? sellerJc).toString(),
                      dealTitle: (widget.deal['title'] ?? '').toString(),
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
                onPressed: _submitting
                    ? null
                    : () async {
                        setState(() => _submitting = true);
                        final dCopy = Map<String, dynamic>.from(widget.deal);
                        dCopy['dealId'] = widget.dealId;
                        final extraNote = _orderType == 'Birthday / Event Hall'
                            ? '$_eventType ($_guests Guests, ${_eventDate.day}/${_eventDate.month}) • ${_notesCtrl.text}'
                            : _notesCtrl.text;
                        final otp = await state.placeOrder(
                          deal: dCopy,
                          orderType: _orderType,
                          qty: _qty,
                          subtotal: subtotal,
                          deliveryFee: delivery,
                          riderTip: _riderTip,
                          discount: _discount,
                          total: total,
                          advancePaid: advance,
                          address: _addressCtrl.text.trim().isEmpty ? state.userCity : _addressCtrl.text.trim(),
                          notes: extraNote,
                          slipBase64: _slipBase64,
                        );
                        if (!mounted) return;
                        setState(() => _submitting = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('✅ آرڈر کنفرم! آپ کا Delivery OTP کوڈ: $otp')),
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
                      subtitle: Text(cd['text'] ?? ''),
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
// ORDER TRACKER (4 STAGES, POST-DELIVERY RATING, REORDER, WHATSAPP INVOICE)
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('📦 میرے لائیو آرڈرز', '📦 My Live Orders'))),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance.collection('orders').where('customerId', isEqualTo: state.userId).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) return Center(child: Text(state.tr('ابھی تک کوئی آرڈر نہیں لگایا گیا۔', 'No orders placed yet.')));

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final doc = docs[i];
              final o = doc.data();
              final String status = (o['status'] ?? 'Placed').toString();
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
                      Text('🏪 ${o['shopName']} • Total: Rs. ${o['total']}'),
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
                                  'shopPhone': o['shopPhone'],
                                  'price': o['total'],
                                  'delivery': 0,
                                },
                                orderType: o['orderType'] ?? 'Home Delivery',
                                qty: 1,
                                subtotal: ((o['total'] ?? 0) as num).toInt(),
                                deliveryFee: 0,
                                riderTip: 0,
                                discount: 0,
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
                              Share.share('🧾 Apna Food Express Invoice\nItem: ${o['dealTitle']}\nShop: ${o['shopName']}\nTotal: Rs. ${o['total']}\nStatus: $status\nOTP: ${o['deliveryOtp']}');
                            },
                          ),
                          if (status == 'Placed')
                            TextButton(
                              onPressed: () => state.cancelOrderByCustomer(doc.id, (o['shopId'] ?? '').toString(), (o['dealTitle'] ?? '').toString()),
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
// APNA AI ASSISTANT & PHOTO STUDIO
// ============================================================================

class AiStudioAndAssistantScreen extends StatefulWidget {
  const AiStudioAndAssistantScreen({super.key});

  @override
  State<AiStudioAndAssistantScreen> createState() => _AiStudioAndAssistantScreenState();
}

class _AiStudioAndAssistantScreenState extends State<AiStudioAndAssistantScreen> {
  String? _studioImageB64;
  bool _vipGlowEnabled = true;
  final _tagPriceCtrl = TextEditingController(text: '450');
  final _dishNameCtrl = TextEditingController();
  String _generatedDesc = '';
  int _aiBudget = 500;

  Future<void> _pickStudioPhoto() async {
    final picker = ImagePicker();
    final XFile? f = await picker.pickImage(source: ImageSource.gallery, maxWidth: 700, imageQuality: 60);
    if (f != null) {
      final b = await f.readAsBytes();
      setState(() => _studioImageB64 = base64Encode(b));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('🤖 AI اسسٹنٹ اور فوٹو اسٹوڈیو', '🤖 Apna AI & Photo Studio'))),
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
                  Text(state.tr('📸 AI فوڈ فوٹو اسٹوڈیو', '📸 AI Food Photo Studio'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: _pickStudioPhoto,
                    child: Stack(
                      children: [
                        Container(
                          height: 165,
                          width: double.infinity,
                          decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.deepOrange)),
                          child: _studioImageB64 != null
                              ? ColorFiltered(
                                  colorFilter: _vipGlowEnabled
                                      ? const ColorFilter.mode(Color(0x22FF9800), BlendMode.screen)
                                      : const ColorFilter.mode(Colors.transparent, BlendMode.multiply),
                                  child: Image.memory(base64Decode(_studioImageB64!), fit: BoxFit.cover),
                                )
                              : Center(child: Text(state.tr('گیلری سے تصویر چنیں', 'Tap to Select Food Photo'))),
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
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.auto_fix_high),
                    label: Text(state.tr('AI ڈیل ڈسکرپشن لکھیں', 'Generate AI Deal Description')),
                    onPressed: () {
                      final dish = _dishNameCtrl.text.trim().isEmpty ? 'Special Platter' : _dishNameCtrl.text.trim();
                      setState(() {
                        _generatedDesc = '🔥 VIP OFFER: تازہ اور گرما گرم $dish اب صرف Rs. ${_tagPriceCtrl.text} میں! بہترین ذائقہ اور تیز ترین ہوم ڈیلیوری دستیاب۔';
                      });
                    },
                  ),
                  if (_generatedDesc.isNotEmpty)
                    Container(margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(10), color: Colors.amber[50], child: SelectableText(_generatedDesc)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(state.tr('🤖 بجٹ کے مطابق AI فوڈ سجیشن:', '🤖 AI Budget Food Suggestions:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          Wrap(
            spacing: 8,
            children: [300, 500, 1000].map((b) => ChoiceChip(label: Text('≤ Rs. $b'), selected: _aiBudget == b, onSelected: (_) => setState(() => _aiBudget = b))).toList(),
          ),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('deals').where('price', isLessThanOrEqualTo: _aiBudget).snapshots(),
            builder: (_, snap) {
              final docs = snap.data?.docs ?? [];
              return Column(
                children: docs.map((doc) {
                  final d = doc.data();
                  return Card(
                    child: ListTile(
                      title: Text(d['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${d['shopName']} (${d['city']})'),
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
// SEPARATE CHAT THREADS, FIVERR RATE OFFER CARDS, PAUSE/DELETE VOICE NOTE & CALL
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
          final docs = snapshot.data!.docs;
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
              final String phone = isCustomer ? (d['shopPhone'] ?? '') : (d['customerPhone'] ?? '');

              return Card(
                elevation: 2,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isCustomer ? Colors.deepOrange : Colors.blue,
                    child: Icon(isCustomer ? Icons.store : Icons.person, color: Colors.white),
                  ),
                  title: Text(threadTitle, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${d['dealTitle'] ?? ''}\n${d['lastMessage'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  isThreeLine: true,
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PreOrderNegotiationScreen(
                        chatRoomId: doc.id,
                        otherUserId: isCustomer ? (d['shopId'] ?? '') : (d['customerId'] ?? ''),
                        otherUserName: threadTitle,
                        otherUserPhone: phone,
                        dealTitle: d['dealTitle'] ?? '',
                      ),
                    ),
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

  Future<void> _sendTextMessage([String? customText]) async {
    final text = (customText ?? _msgCtrl.text).trim();
    if (text.isEmpty) return;
    if (customText == null) _msgCtrl.clear();
    final state = context.read<AppState>();
    final roomRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatRoomId);

    await roomRef.collection('messages').add({
      'senderId': state.userId,
      'senderName': state.userName,
      'type': 'text',
      'text': text,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await roomRef.set({'lastMessage': text, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
    await state.pushNotification(widget.otherUserId, '💬 نیا پیغام از ${state.userName}', text);
  }

  void _openCustomRateOfferDialog({bool isCounter = false}) {
    final state = context.read<AppState>();
    final itemCtrl = TextEditingController(text: widget.dealTitle);
    final qtyCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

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
              await roomRef.set({'lastMessage': '🤝 ریٹ آفر: Rs. $offerPrice', 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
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
        'shopPhone': state.userRole == 'seller' ? state.userPhone : widget.otherUserPhone,
        'customerId': state.userRole == 'customer' ? state.userId : widget.otherUserId,
        'customerName': state.userRole == 'customer' ? state.userName : widget.otherUserName,
        'customerPhone': state.userRole == 'customer' ? state.userPhone : widget.otherUserPhone,
        'city': state.userCity,
        'orderType': 'Custom Offer Order',
        'qty': q,
        'subtotal': p,
        'deliveryFee': 0,
        'riderTip': 0,
        'discount': 0,
        'total': p,
        'advancePaid': 0,
        'sellerCommission': p * (state.sellerCommissionPercent / 100.0),
        'address': (msgData['offerNote'] ?? state.userCity).toString(),
        'notes': 'Accepted via Fiverr-style Chat Offer',
        'deliveryOtp': (Random().nextInt(9000) + 1000).toString(),
        'status': 'Placed',
        'createdAt': FieldValue.serverTimestamp(),
      });

      await _sendTextMessage('✅ پیشکش منظور کر لی گئی! آرڈر کنفرم ہو کر My Orders میں شامل ہو گیا ہے۔');
    } else {
      await _sendTextMessage('❌ معذرت، یہ ریٹ منظور نہیں ہو سکا۔');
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
      await roomRef.set({'lastMessage': '🎤 وائس میسج', 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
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

  Future<void> _makeDirectCall() async {
    final cleanPhone = widget.otherUserPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleanPhone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleanPhone);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('📞 Number: $cleanPhone')));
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
    final messagesRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatRoomId).collection('messages').orderBy('createdAt');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.otherUserName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(widget.otherUserPhone, style: const TextStyle(fontSize: 11, color: Colors.green)),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.call, color: Colors.green), onPressed: _makeDirectCall),
          IconButton(icon: const Icon(Icons.flag_outlined, color: Colors.red), onPressed: () => state.reportContent('chat', widget.chatRoomId, 'Reported user')),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.orange[50],
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white),
                    icon: const Icon(Icons.handshake, size: 18),
                    label: Text(state.tr('🤝 کسٹم ریٹ پیشکش بھیجیں (Fiverr Offer)', '🤝 Send Custom Rate Offer')),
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

                    if (m['type'] == 'offer') {
                      final String offerStatus = (m['offerStatus'] ?? 'Pending').toString();
                      return Card(
                        color: Colors.amber[50],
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

                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isMe ? const Color(0xFFFFE0B2) : Colors.grey[200],
                          borderRadius: BorderRadius.circular(12),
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
                                    Icon(_playingMsgId == doc.id ? Icons.stop : Icons.play_arrow, color: Colors.deepOrange),
                                    Text(state.tr('وائس نوٹ سنیں', 'Play Voice Note')),
                                  ],
                                ),
                              )
                            else
                              Text(m['text'] ?? ''),
                            if (isMe) Icon(Icons.done_all, size: 15, color: m['isRead'] == true ? Colors.blue : Colors.grey),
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
              color: Colors.red[50],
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
                  IconButton(
                    tooltip: 'Delete Voice',
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: _deleteRecording,
                  ),
                  IconButton(
                    tooltip: _isPaused ? 'Resume' : 'Pause',
                    icon: Icon(_isPaused ? Icons.play_arrow : Icons.pause, color: Colors.orange),
                    onPressed: _pauseOrResumeRecording,
                  ),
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
                    backgroundColor: Colors.deepOrange[100],
                    child: IconButton(icon: const Icon(Icons.mic, color: Colors.deepOrange), onPressed: _startRecording),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      decoration: InputDecoration(hintText: state.tr('پیغام لکھیں...', 'Type a message...'), border: const OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: const Color(0xFFFF5722),
                    child: IconButton(icon: const Icon(Icons.send, color: Colors.white), onPressed: () => _sendTextMessage()),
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
// VIP SELLER DASHBOARD (500 TRIAL WALLET, DP/COVER, LOCATION, OWN PAYMENT, DEALS)
// ============================================================================

class SellerDashboardScreen extends StatefulWidget {
  const SellerDashboardScreen({super.key});

  @override
  State<SellerDashboardScreen> createState() => _SellerDashboardScreenState();
}

class _SellerDashboardScreenState extends State<SellerDashboardScreen> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _origPriceCtrl = TextEditingController();
  final _deliveryCtrl = TextEditingController(text: '50');
  final _tidCtrl = TextEditingController();
  final _topupAmtCtrl = TextEditingController(text: '500');
  String _cat = 'Fast Food';
  bool _pinDeal = false;
  bool _limitedOffer = false;
  List<String> _imagesB64 = [];
  String? _editingDocId;
  bool _saving = false;

  Future<void> _pickMultipleImages() async {
    final picker = ImagePicker();
    final List<XFile> files = await picker.pickMultiImage(maxWidth: 650, maxHeight: 650, imageQuality: 50);
    if (files.isNotEmpty) {
      final List<String> encoded = [];
      for (final f in files.take(5)) {
        final bytes = await f.readAsBytes();
        encoded.add(base64Encode(bytes));
      }
      setState(() => _imagesB64 = encoded);
    }
  }

  void _openEditShopProfileDialog() {
    final state = context.read<AppState>();
    final bioCtrl = TextEditingController(text: state.shopBio);
    final bazaarCtrl = TextEditingController(text: state.shopBazaarStreet);
    final landmarkCtrl = TextEditingController(text: state.shopLandmark);
    final mapCtrl = TextEditingController(text: state.shopMapLink);
    final openCtrl = TextEditingController(text: state.shopOpenTime);
    final closeCtrl = TextEditingController(text: state.shopCloseTime);
    final minCtrl = TextEditingController(text: '${state.minOrderAmount}');
    final rangeCtrl = TextEditingController(text: '${state.deliveryRangeKm}');
    final jcCtrl = TextEditingController(text: state.sellerJazzCashNo);
    final epCtrl = TextEditingController(text: state.sellerEasyPaisaNo);
    String? newLogo;
    String? newCover;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(state.tr('🏪 شاپ پروفائل، DP اور لوکیشن سیٹ اپ', '🏪 Shop Profile, DP & Location Setup')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.account_circle),
                        label: Text(newLogo == null ? 'Upload DP/Logo' : '✅ DP Ready'),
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
                TextField(controller: bioCtrl, decoration: const InputDecoration(labelText: 'Shop Bio / تفصیل')),
                TextField(controller: bazaarCtrl, decoration: const InputDecoration(labelText: 'بازار / گلی / دکان نمبر (Bazaar & Street)')),
                TextField(controller: landmarkCtrl, decoration: const InputDecoration(labelText: 'قریبی مشہور جگہ (Landmark / City)')),
                TextField(controller: mapCtrl, decoration: const InputDecoration(labelText: 'Google Maps Link / Current Location')),
                const SizedBox(height: 6),
                TextField(controller: jcCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'آپ کا اپنا JazzCash (ہال/ٹیبل ایڈوانس کے لیے)')),
                TextField(controller: epCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'آپ کا اپنا EasyPaisa (ہال/ٹیبل ایڈوانس کے لیے)')),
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
                  bazaarStreet: bazaarCtrl.text,
                  landmark: landmarkCtrl.text,
                  mapLink: mapCtrl.text,
                  ownJazzCash: jcCtrl.text,
                  ownEasyPaisa: epCtrl.text,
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
        title: Text(state.tr('سیلر ڈیش بورڈ', 'Seller Dashboard'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.notifications_active, color: Colors.amber), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
          IconButton(icon: const Icon(Icons.chat, color: Colors.deepOrange), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PreOrderChatListScreen()))),
          IconButton(icon: const Icon(Icons.qr_code), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopQrPosterScreen()))),
          IconButton(icon: const Icon(Icons.settings), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen()))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            clipBehavior: Clip.antiAlias,
            elevation: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      height: 110,
                      width: double.infinity,
                      color: Colors.deepOrange[300],
                      child: coverBytes != null
                          ? Image.memory(coverBytes, fit: BoxFit.cover)
                          : const Center(child: Text('Apna Food Express Partner Shop', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                    ),
                    Positioned(
                      bottom: -28,
                      left: 14,
                      child: CircleAvatar(
                        radius: 34,
                        backgroundColor: Colors.white,
                        child: CircleAvatar(
                          radius: 31,
                          backgroundColor: const Color(0xFFFF5722),
                          backgroundImage: logoBytes != null ? MemoryImage(logoBytes) : null,
                          child: logoBytes == null ? const Icon(Icons.store, size: 30, color: Colors.white) : null,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${state.userName} ${state.sellerVerifiedBadge ? "✅" : ""}',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.edit, size: 16),
                            label: Text(state.tr('DP و لوکیشن ایڈٹ', 'Edit DP & Location')),
                            onPressed: _openEditShopProfileDialog,
                          ),
                        ],
                      ),
                      Text('📍 ${state.shopBazaarStreet}, ${state.shopLandmark} (${state.userCity})', style: const TextStyle(fontSize: 12, color: Colors.black87)),
                      Text(state.shopBio, style: TextStyle(fontSize: 12, color: Colors.grey[700])),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: state.sellerWalletBalance <= 20 ? Colors.red[50] : Colors.green[50],
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        state.tr('💳 والٹ بیلنس (فری ٹرائل / پری پیڈ):', '💳 Seller Wallet Balance:'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Rs. ${state.sellerWalletBalance.toStringAsFixed(0)}',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: state.sellerWalletBalance <= 20 ? Colors.red : Colors.green),
                      ),
                    ],
                  ),
                  Text(
                    state.tr(
                      'ہر آرڈر پر ${state.sellerCommissionPercent}% ایڈمن کمیشن کٹتا ہے۔ بیلنس ختم ہونے پر نیچے ایڈمن نمبر پر رقم بھیج کر TID جمع کروائیں:',
                      'Admin commission (${state.sellerCommissionPercent}%) deducts per order. Recharge via Admin JazzCash/EasyPaisa & submit TID:',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '📲 Admin JazzCash: ${state.adminJazzCashNo}  |  EasyPaisa: ${state.adminEasyPaisaNo}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _tidCtrl,
                          decoration: const InputDecoration(labelText: 'TID / TRX ID', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _topupAmtCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Rs.', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                        onPressed: () async {
                          if (_tidCtrl.text.trim().isEmpty) return;
                          await state.submitWalletTopupRequest(
                            tid: _tidCtrl.text,
                            amount: double.tryParse(_topupAmtCtrl.text) ?? 500,
                            method: 'JazzCash/EasyPaisa',
                          );
                          _tidCtrl.clear();
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(state.tr('✅ TID درخواست ایڈمن کو بھیج دی گئی ہے، تصدیق پر بیلنس شامل ہو جائے گا!', '✅ TID sent to Admin for approval!'))),
                          );
                        },
                        child: Text(state.tr('بھیجیں', 'Send')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('orders').where('shopId', isEqualTo: state.userId).snapshots(),
            builder: (_, snap) {
              final orders = snap.data?.docs ?? [];
              int totalSales = 0;
              int deliveredCount = 0;
              int cancelledCount = 0;
              for (final o in orders) {
                final od = o.data();
                if (od['status'] == 'Cancelled') {
                  cancelledCount++;
                } else {
                  totalSales += ((od['total'] ?? 0) as num).toInt();
                }
                if (od['status'] == 'Delivered') deliveredCount++;
              }
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFF5722), Color(0xFFFF8A65)]),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      '📊 Total Orders: ${orders.length}  |  Sales: Rs. $totalSales',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    Text(
                      'Delivered: $deliveredCount  •  Cancelled: $cancelledCount  •  Commission: ${state.sellerCommissionPercent}%',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              );
            },
          ),
          SwitchListTile(
            title: Text(state.tr('عارضی مصروف موڈ (Busy Mode)', 'Busy Mode'), style: const TextStyle(fontWeight: FontWeight.bold)),
            value: state.sellerBusyMode,
            onChanged: (v) => state.updateFullSellerProfile(
              busy: v,
              openTime: state.shopOpenTime,
              closeTime: state.shopCloseTime,
              minOrder: state.minOrderAmount,
              rangeKm: state.deliveryRangeKm,
              bio: state.shopBio,
              bazaarStreet: state.shopBazaarStreet,
              landmark: state.shopLandmark,
              mapLink: state.shopMapLink,
              ownJazzCash: state.sellerJazzCashNo,
              ownEasyPaisa: state.sellerEasyPaisaNo,
            ),
          ),
          const Divider(),
          Text(_editingDocId == null ? state.tr('➕ نئی ڈیل پوسٹ کریں (1–5 تصاویر):', '➕ Post New Deal (1–5 Photos):') : '✏️ Edit Deal:', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.collections),
            label: Text(_imagesB64.isEmpty ? state.tr('گیلری سے 1 سے 5 تصاویر چنیں', 'Select 1–5 Photos') : '✅ ${_imagesB64.length} Photos Selected'),
            onPressed: _pickMultipleImages,
          ),
          const SizedBox(height: 8),
          TextField(controller: _titleCtrl, decoration: InputDecoration(labelText: state.tr('ڈیل کا نام', 'Deal Title'), border: const OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: _descCtrl, decoration: InputDecoration(labelText: state.tr('تفصیل', 'Description'), border: const OutlineInputBorder())),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _cat,
            decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
            items: ['Fast Food', 'Pizza', 'Biryani', 'BBQ', 'Party Deal'].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
            onChanged: (v) => setState(() => _cat = v ?? 'Fast Food'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: TextField(controller: _origPriceCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: state.tr('اصل قیمت', 'Orig Price'), border: const OutlineInputBorder()))),
              const SizedBox(width: 6),
              Expanded(child: TextField(controller: _priceCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: state.tr('رعایتی قیمت', 'Sale Price'), border: const OutlineInputBorder()))),
              const SizedBox(width: 6),
              Expanded(child: TextField(controller: _deliveryCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: state.tr('ڈیلیوری', 'Delivery'), border: const OutlineInputBorder()))),
            ],
          ),
          CheckboxListTile(title: Text(state.tr('📌 سب سے اوپر پن کریں (Pin Top Deal)', '📌 Pin Top Deal')), value: _pinDeal, onChanged: (v) => setState(() => _pinDeal = v ?? false)),
          CheckboxListTile(title: Text(state.tr('⏳ محدود وقت کی فلیش آفر (Limited Deal)', '⏳ Limited Time Flash Deal')), value: _limitedOffer, onChanged: (v) => setState(() => _limitedOffer = v ?? false)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white, padding: const EdgeInsets.all(14)),
            onPressed: _saving
                ? null
                : () async {
                    if (state.sellerWalletBalance <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(state.tr('⚠️ آپ کا والٹ بیلنس ختم ہو گیا ہے! پہلے ایڈمن نمبر پر ریچارج کر کے TID جمع کروائیں۔', '⚠️ Wallet balance is 0! Please recharge & submit TID first.')), backgroundColor: Colors.red),
                      );
                      return;
                    }
                    if (_titleCtrl.text.trim().isEmpty || _priceCtrl.text.trim().isEmpty) return;
                    setState(() => _saving = true);
                    final p = int.tryParse(_priceCtrl.text.trim()) ?? 300;
                    final op = int.tryParse(_origPriceCtrl.text.trim()) ?? p;
                    await state.saveDeal(
                      docId: _editingDocId,
                      title: _titleCtrl.text.trim(),
                      desc: _descCtrl.text.trim(),
                      price: p,
                      originalPrice: op,
                      delivery: int.tryParse(_deliveryCtrl.text.trim()) ?? 50,
                      category: _cat,
                      imagesBase64: _imagesB64,
                      isPinned: _pinDeal,
                      isLimitedOffer: _limitedOffer,
                    );
                    _titleCtrl.clear();
                    _descCtrl.clear();
                    _priceCtrl.clear();
                    _origPriceCtrl.clear();
                    setState(() {
                      _imagesB64 = [];
                      _editingDocId = null;
                      _saving = false;
                    });
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ ڈیل لائیو پوسٹ ہو گئی!')));
                  },
            child: Text(_saving ? '...' : state.tr('ڈیل لائیو پبلش کریں', 'Publish Live Deal')),
          ),
          const Divider(height: 28),
          Text(state.tr('📥 آنے والے کسٹمر آرڈرز:', '📥 Live Incoming Orders:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('orders').where('shopId', isEqualTo: state.userId).snapshots(),
            builder: (_, snap) {
              final docs = snap.data?.docs ?? [];
              if (docs.isEmpty) return Text(state.tr('ابھی کوئی آرڈر نہیں آیا۔', 'No incoming orders yet.'));
              return Column(
                children: docs.map((doc) {
                  final o = doc.data();
                  return Card(
                    child: ListTile(
                      title: Text('${o['dealTitle']} — Rs. ${o['total']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('👤 ${o['customerName']} (${o['customerPhone']})\n📍 ${o['address']} • ${o['status']}'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (st) => state.updateOrderStatus(doc.id, st, (o['customerId'] ?? '').toString(), (o['dealTitle'] ?? '').toString()),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'Preparing', child: Text('Preparing')),
                          PopupMenuItem(value: 'On the Way', child: Text('On the Way')),
                          PopupMenuItem(value: 'Delivered', child: Text('Delivered')),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const Divider(height: 28),
          Text(state.tr('🍽️ میری لائیو پوسٹس:', '🍽️ My Live Posts:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('deals').where('shopId', isEqualTo: state.userId).snapshots(),
            builder: (_, snap) {
              final docs = snap.data?.docs ?? [];
              return Column(
                children: docs.map((doc) {
                  final d = doc.data();
                  final bool inStock = d['inStock'] != false;
                  return Card(
                    child: ListTile(
                      title: Text(d['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('Rs. ${d['price']} • ${inStock ? "In Stock" : "Sold Out"}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Switch(value: inStock, onChanged: (v) => state.toggleDealStockOrPin(doc.id, inStock: v)),
                          IconButton(
                            icon: const Icon(Icons.edit, color: Colors.blue),
                            onPressed: () {
                              setState(() {
                                _editingDocId = doc.id;
                                _titleCtrl.text = (d['title'] ?? '').toString();
                                _descCtrl.text = (d['desc'] ?? '').toString();
                                _priceCtrl.text = (d['price'] ?? '').toString();
                              });
                            },
                          ),
                          IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => state.deleteDeal(doc.id)),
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

// ============================================================================
// RIDER PORTAL (ONLINE/OFFLINE, OTP, TIP DISPLAY, TID TOPUP REQUEST)
// ============================================================================

class RiderDashboardScreen extends StatefulWidget {
  const RiderDashboardScreen({super.key});

  @override
  State<RiderDashboardScreen> createState() => _RiderDashboardScreenState();
}

class _RiderDashboardScreenState extends State<RiderDashboardScreen> {
  final _tidCtrl = TextEditingController();
  final _amtCtrl = TextEditingController(text: '500');

  void _verifyOtpAndComplete(String orderId, JsonMap orderData) {
    final otpCtrl = TextEditingController();
    final state = context.read<AppState>();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('🔐 Customer Delivery OTP'),
        content: TextField(controller: otpCtrl, keyboardType: TextInputType.number, maxLength: 4, decoration: const InputDecoration(labelText: '4-Digit OTP')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final expected = (orderData['deliveryOtp'] ?? '').toString();
              if (otpCtrl.text.trim() == expected || expected.isEmpty) {
                Navigator.pop(context);
                await state.completeRiderDeliveryWithCommission(orderId, orderData);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('✅ ڈیلیوری مکمل! کمیشن Rs. ${state.riderCommissionPerOrder.toStringAsFixed(0)} ایڈمن کھاتے میں منتقل۔')),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('❌ غلط OTP کوڈ!')));
              }
            },
            child: const Text('Verify'),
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
        title: Text(state.tr('🛵 رائیڈر پورٹل', '🛵 Rider Portal')),
        actions: [
          IconButton(icon: const Icon(Icons.notifications_active, color: Colors.amber), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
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
            color: Colors.green[50],
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Text('Wallet Balance: Rs. ${state.riderWalletBalance.toStringAsFixed(0)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  Text('Commission/Order: Rs. ${state.riderCommissionPerOrder.toStringAsFixed(0)}'),
                  Text('Admin JazzCash: ${state.adminJazzCashNo} | EasyPaisa: ${state.adminEasyPaisaNo}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange)),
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
              final docs = snap.data!.docs;
              return Column(
                children: docs.map((doc) {
                  final o = doc.data();
                  final isDone = o['status'] == 'Delivered';
                  return Card(
                    child: ListTile(
                      title: Text('${o['dealTitle']} — Rs. ${o['total']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('🏪 ${o['shopName']} (${o['shopAddress'] ?? ''})\n👤 ${o['customerName']} (${o['customerPhone']}) → ${o['address']}\nTip: Rs. ${o['riderTip'] ?? 0} • ${o['status']}'),
                      trailing: isDone
                          ? const Icon(Icons.check_circle, color: Colors.green)
                          : ElevatedButton(
                              onPressed: state.riderOnline ? () => _verifyOtpAndComplete(doc.id, o) : null,
                              child: const Text('OTP & Done'),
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
// QR POSTER, SCANNER, NOTIFICATIONS, SETTINGS, ABOUT CREATOR, ADMIN (7860)
// ============================================================================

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
                QrImageView(data: qrData, version: QrVersions.auto, size: 220),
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('🔔 نوٹیفکیشنز اور ایڈمن اعلانات', '🔔 Notifications & Admin Alerts'))),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance
            .collection('notifications')
            .where('toUserId', whereIn: [state.userId, 'ALL_USERS'])
            .snapshots(),
        builder: (_, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) return Center(child: Text(state.tr('ابھی کوئی نیا نوٹیفکیشن نہیں ہے۔', 'No notifications yet.')));
          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final n = docs[i].data();
              final bool isBroadcast = n['toUserId'] == 'ALL_USERS';
              return Card(
                color: isBroadcast ? Colors.amber[50] : null,
                margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isBroadcast ? Colors.green : Colors.deepOrange,
                    child: Icon(isBroadcast ? Icons.campaign : Icons.notifications, color: Colors.white),
                  ),
                  title: Text(n['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(n['body'] ?? ''),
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
    final pinCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('🔐 Admin Auto-Pilot (7860)'),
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
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(state.tr('سیٹنگز اور کنٹرولز', 'Settings & Controls'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const Icon(Icons.person),
            title: Text(state.userName),
            subtitle: Text('${state.userPhone} • ${state.userEmail} • ${state.userCity}'),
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
            title: const Text('Admin Auto-Pilot Panel (7860)', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(state.tr('کمیشن، ریچارج تصدیق، بینر اور ویریفائیڈ ٹِک کنٹرول', 'Commission, TID Approval, Broadcast & Blue Tick')),
            onTap: () => _openAdminPrompt(context),
          ),
          ListTile(
            leading: const Icon(Icons.info, color: Colors.blue),
            title: const Text('About Creator'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutCreatorScreen())),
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
                  'Muhammad Irshad s/o Bashir Ahmed Noal',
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
          '1. آپ کا نام، فون نمبر اور ڈیلیوری پتا صرف آرڈر کی ترسیل اور رابطے کے لیے استعمال ہوتا ہے۔\n'
          '2. ہر سیلر کا سیلز ریکارڈ اور کمائی صرف اسی کے اپنے ڈیش بورڈ میں محفوظ رہتی ہے۔\n'
          '3. صارف جب چاہے Settings میں جا کر "Delete My Account" دبا کر اپنا اکاؤنٹ اور ڈیٹا مستقل طور پر حذف کر سکتا ہے۔',
          style: TextStyle(fontSize: 15, height: 1.6),
        ),
      ),
    );
  }
}

// ============================================================================
// FULL ADMIN AUTO-PILOT PANEL (7860) — COMMISSION, TID APPROVAL, BLUE TICK, PROMOS
// ============================================================================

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
  late TextEditingController _riderCommCtrl;
  late TextEditingController _sellerCommCtrl;
  late TextEditingController _trialCtrl;
  final _promoCodeCtrl = TextEditingController();
  final _promoDiscCtrl = TextEditingController(text: '50');
  bool _sendPushToAll = true;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    _bannerCtrl = TextEditingController(text: s.bannerText);
    _jcCtrl = TextEditingController(text: s.adminJazzCashNo);
    _epCtrl = TextEditingController(text: s.adminEasyPaisaNo);
    _bankCtrl = TextEditingController(text: s.adminBankDetails);
    _riderCommCtrl = TextEditingController(text: s.riderCommissionPerOrder.toStringAsFixed(0));
    _sellerCommCtrl = TextEditingController(text: s.sellerCommissionPercent.toStringAsFixed(1));
    _trialCtrl = TextEditingController(text: s.defaultFreeTrialBalance.toStringAsFixed(0));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('👑 Admin Auto-Pilot (7860)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Colors.green[50],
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
          TextField(controller: _bannerCtrl, decoration: const InputDecoration(labelText: '📢 Broadcast Message / Home Banner', border: OutlineInputBorder())),
          CheckboxListTile(
            title: const Text('سب صارفین کو اوپر لائیو نوٹیفکیشن الرٹ بھی بھیجیں'),
            value: _sendPushToAll,
            onChanged: (v) => setState(() => _sendPushToAll = v ?? true),
          ),
          TextField(controller: _jcCtrl, decoration: const InputDecoration(labelText: 'Admin JazzCash Number (ریچارج کے لیے)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: _epCtrl, decoration: const InputDecoration(labelText: 'Admin EasyPaisa Number (ریچارج کے لیے)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: _bankCtrl, decoration: const InputDecoration(labelText: 'Admin Bank Details', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: TextField(controller: _sellerCommCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Seller Comm (%)', border: OutlineInputBorder()))),
              const SizedBox(width: 6),
              Expanded(child: TextField(controller: _riderCommCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Rider Comm (Rs)', border: OutlineInputBorder()))),
              const SizedBox(width: 6),
              Expanded(child: TextField(controller: _trialCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Free Trial (Rs)', border: OutlineInputBorder()))),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.deepOrange, foregroundColor: Colors.white, padding: const EdgeInsets.all(15)),
            onPressed: () async {
              await state.updateAdminConfig(
                banner: _bannerCtrl.text,
                jc: _jcCtrl.text,
                ep: _epCtrl.text,
                bank: _bankCtrl.text,
                riderComm: double.tryParse(_riderCommCtrl.text) ?? 20.0,
                sellerCommPct: double.tryParse(_sellerCommCtrl.text) ?? 5.0,
                freeTrialAmt: double.tryParse(_trialCtrl.text) ?? 500.0,
                sendGlobalNotification: _sendPushToAll,
              );
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ ترتیبات، کمیشن اور براڈکاسٹ پیغام سب کو بھیج دیا گیا!')));
            },
            child: const Text('Save & Broadcast Live to All Users', style: TextStyle(fontWeight: FontWeight.bold)),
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
                    color: Colors.amber[50],
                    child: ListTile(
                      title: Text('${rd['userName']} (${rd['role']}) — Rs. ${rd['amount']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('TID: ${rd['tid']} • Phone: ${rd['userPhone']}'),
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
          const Text('🏪 فوڈ پوائنٹس و یوزرز کنٹرول (Blue Tick & Suspend):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('users').snapshots(),
            builder: (_, uSnap) {
              final users = uSnap.data?.docs ?? [];
              return Column(
                children: users.map((uDoc) {
                  final ud = uDoc.data();
                  final bool isVerified = ud['isVerifiedBadge'] == true;
                  final bool isSusp = ud['isSuspended'] == true;
                  return Card(
                    child: ListTile(
                      title: Text('${ud['name']} (${ud['role']}) ${isVerified ? "✅" : ""}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${ud['phone']} • Wallet: Rs. ${(ud['walletBalance'] ?? 0)} • ${isSusp ? "Suspended" : "Active"}'),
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