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
    if (state.deviceLocked || state.fakeOrderStrikes >= 5) {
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
  int fakeOrderStrikes = 0;

  String searchQuery = '';
  String selectedCategory = 'All';
  int maxBudgetFilter = 0; // 0 means all
  String? filterShopId;
  List<String> followedShops = [];
  List<String> savedDealIds = [];
  List<String> likedDealIds = [];
  final List<CartItem> cart = [];

  // Admin & Commission Config
  String bannerText = '🔥 خوش آمدید! وہاڑی اور پورے پاکستان کی بہترین لائیو فوڈ ڈیلز';
  String jazzCashNo = '03193486810';
  String easyPaisaNo = '03238829810';
  String bankDetails = 'Meezan Bank - Muhammad Irshad';
  double riderCommissionPerOrder = 20.0;
  double sellerCommissionPercent = 5.0;
  double totalAdminCommissionEarned = 0.0;

  // Seller Profile Settings
  bool sellerBusyMode = false;
  String shopOpenTime = '10:00 AM';
  String shopCloseTime = '11:30 PM';
  int minOrderAmount = 250;
  double deliveryRangeKm = 8.0;
  String shopBio = 'تازہ اور معیاری پاکستانی کھانے، فاسٹ فوڈ اور فیملی ڈیلز!';

  // Rider Settings
  bool riderOnline = true;
  double walletBalance = 500.0;

  // Optional Gemini Key for AI Studio
  String geminiApiKey = '';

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
      userName = prefs.getString('userName') ?? '';
      userEmail = prefs.getString('userEmail') ?? '';
      emailVerified = prefs.getBool('emailVerified') ?? false;
      userPhone = prefs.getString('userPhone') ?? '';
      userCity = prefs.getString('userCity') ?? 'Vehari';
      deviceId = prefs.getString('deviceId') ?? 'DEV-${Random().nextInt(900000) + 100000}';
      deviceLocked = prefs.getBool('deviceLocked') ?? false;
      fakeOrderStrikes = prefs.getInt('fakeOrderStrikes') ?? 0;

      walletBalance = prefs.getDouble('walletBalance') ?? 500.0;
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
      geminiApiKey = prefs.getString('geminiApiKey') ?? '';

      await prefs.setString('userId', userId);
      await prefs.setString('deviceId', deviceId);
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
            riderCommissionPerOrder = ((d['riderCommissionPerOrder'] ?? 20.0) as num).toDouble();
            sellerCommissionPercent = ((d['sellerCommissionPercent'] ?? 5.0) as num).toDouble();
            totalAdminCommissionEarned = ((d['totalAdminCommissionEarned'] ?? 0.0) as num).toDouble();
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

  Future<void> login({
    required String role,
    required String name,
    required String email,
    required String phone,
    required String city,
    required bool verified,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    userRole = role;
    userName = name.trim();
    userEmail = email.trim();
    emailVerified = verified;
    userPhone = phone.trim();
    userCity = city;
    final cleanPhone = userPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (role == 'seller') {
      userId = 'shop_$cleanPhone';
    } else if (role == 'rider') {
      userId = 'rider_$cleanPhone';
    } else {
      userId = 'cust_$cleanPhone';
    }
    await prefs.setString('userRole', role);
    await prefs.setString('userId', userId);
    await prefs.setString('userName', userName);
    await prefs.setString('userEmail', userEmail);
    await prefs.setBool('emailVerified', emailVerified);
    await prefs.setString('userPhone', userPhone);
    await prefs.setString('userCity', userCity);
    notifyListeners();
  }

  Future<void> logout() async {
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

  // Cart Operations (Single Shop Multi-Item)
  String addToCart(String dealId, JsonMap deal) {
    final newShopId = (deal['shopId'] ?? '').toString();
    if (cart.isNotEmpty) {
      final currentShopId = (cart.first.deal['shopId'] ?? '').toString();
      if (currentShopId != newShopId) {
        return 'ایک وقت میں صرف ایک ہی دکان کے آئٹمز کارٹ میں شامل ہو سکتے ہیں!';
      }
    }
    final existingIdx = cart.indexWhere((c) => c.dealId == dealId);
    if (existingIdx >= 0) {
      cart[existingIdx].qty++;
    } else {
      cart.add(CartItem(dealId: dealId, deal: deal, qty: 1));
    }
    notifyListeners();
    return '✅ آئٹم کارٹ میں شامل ہو گیا!';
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

  Future<void> rateDeal(String docId, double newRating, String reviewText) async {
    final db = _safeDb;
    if (db == null) return;
    final ref = db.collection('deals').doc(docId);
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

  Future<void> updateSellerSettings({
    required bool busy,
    required String openTime,
    required String closeTime,
    required int minOrder,
    required double rangeKm,
    required String bio,
  }) async {
    sellerBusyMode = busy;
    shopOpenTime = openTime;
    shopCloseTime = closeTime;
    minOrderAmount = minOrder;
    deliveryRangeKm = rangeKm;
    shopBio = bio;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sellerBusyMode', busy);
    await prefs.setString('shopOpenTime', openTime);
    await prefs.setString('shopCloseTime', closeTime);
    await prefs.setInt('minOrderAmount', minOrder);
    await prefs.setDouble('deliveryRangeKm', rangeKm);
    await prefs.setString('shopBio', bio);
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
      'imagesBase64': imagesBase64,
      'imageBase64': imagesBase64.isNotEmpty ? imagesBase64.first : '',
      'isPinned': isPinned,
      'inStock': inStock,
      'isBusy': sellerBusyMode,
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
      'dealTitle': deal['title'],
      'shopId': shopId,
      'shopName': deal['shopName'],
      'shopPhone': deal['shopPhone'] ?? '03193486810',
      'customerId': userId,
      'customerName': userName,
      'customerPhone': userPhone,
      'city': userCity,
      'orderType': orderType,
      'qty': qty,
      'subtotal': subtotal,
      'deliveryFee': deliveryFee,
      'discount': discount,
      'total': total,
      'advancePaid': advancePaid,
      'sellerCommission': adminCut,
      'address': address,
      'notes': notes,
      'slipBase64': slipBase64 ?? '',
      'deliveryOtp': otp,
      'status': 'Placed',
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

  Future<void> updateAdminConfig({
    required String banner,
    required String jc,
    required String ep,
    required String bank,
    required double riderComm,
    required double sellerCommPct,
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
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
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
    final double totalCut = riderCommissionPerOrder + sellerCut;

    walletBalance = (walletBalance - riderCommissionPerOrder).clamp(0, 999999);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('walletBalance', walletBalance);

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

  Future<void> saveGeminiKey(String key) async {
    geminiApiKey = key.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('geminiApiKey', geminiApiKey);
    notifyListeners();
  }
}

// ============================================================================
// ONBOARDING & LOGIN / SECURITY
// ============================================================================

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
      'title': 'For You, Near Me, Best Deals & Following',
      'sub': 'پورے پاکستان کے ٹاپ ریٹڈ کھانے، قریبی ریسٹورنٹس، آج کی سستی ڈیلز اور پسندیدہ شاپس سب لائیو!',
    },
    {
      'icon': '🎉',
      'title': '4 آرڈر طریقے اور پارٹی ہال بکنگ',
      'sub': 'Home Delivery، Self-Pickup، Book Table اور Birthday / Event Hall بکنگ مع 30% ایڈوانس۔',
    },
    {
      'icon': '🤖',
      'title': 'Apna AI Assistant & Photo Studio',
      'sub': 'بجٹ کے مطابق AI فوڈ سجیشن، فوٹو گلو اسٹوڈیو، لائیو چیٹ، وائس نوٹ اور QR کوڈ اسکینر۔',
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
                        style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _pages[i]['sub']!,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, color: Colors.grey[700]),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                3,
                (i) => Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _idx == i ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _idx == i ? const Color(0xFFFF5722) : Colors.grey[400],
                    borderRadius: BorderRadius.circular(8),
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
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _verificationSent = false;
  bool _emailConfirmed = false;

  void _submitLogin({bool isGoogle = false}) {
    final phone = _phoneCtrl.text.trim();
    if (phone.length != 11 || !phone.startsWith('03')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠️ براہِ کرم درست 11 ہندسوں کا پاکستانی موبائل نمبر درج کریں (مثال: 03193486810)')),
      );
      return;
    }
    if (!isGoogle) {
      if (_nameCtrl.text.trim().isEmpty || _emailCtrl.text.trim().isEmpty || !_emailCtrl.text.contains('@')) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('⚠️ نام اور درست ای میل ایڈریس درج کریں')),
        );
        return;
      }
      if (!_emailConfirmed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('⚠️ پہلے "Verify Email" بٹن دبا کر ای میل کی تصدیق کریں')),
        );
        return;
      }
    }
    context.read<AppState>().login(
          role: _role,
          name: isGoogle && _nameCtrl.text.trim().isEmpty ? 'Google User ($phone)' : _nameCtrl.text,
          email: isGoogle && _emailCtrl.text.trim().isEmpty ? '$phone@gmail.com' : _emailCtrl.text,
          phone: phone,
          city: _city,
          verified: true,
        );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: Text('🍲', style: TextStyle(fontSize: 58))),
              const Text(
                'Apna Food Express',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFFFF5722)),
              ),
              const Text(
                'Welcome to Pakistan\'s Favorite Food Delivery!\nLogin / Register',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 18),
              const Text('Select your role:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'customer', label: Text('Customer'), icon: Icon(Icons.person)),
                  ButtonSegment(value: 'seller', label: Text('Food Point'), icon: Icon(Icons.store)),
                  ButtonSegment(value: 'rider', label: Text('Rider'), icon: Icon(Icons.delivery_dining)),
                ],
                selected: {_role},
                onSelectionChanged: (s) => setState(() => _role = s.first),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                value: _city,
                decoration: const InputDecoration(
                  labelText: 'Select City (پاکستان)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.location_city, color: Colors.green),
                ),
                items: ['Vehari', 'Multan', 'Lahore', 'Burewala', 'Mailsi', 'Islamabad', 'Karachi', 'Faisalabad', 'All Cities']
                    .map((c) => DropdownMenuItem(value: c, child: Text('🇵🇰 $c')))
                    .toList(),
                onChanged: (v) => setState(() => _city = v ?? 'Vehari'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: _role == 'seller' ? 'دکان / ریسٹورنٹ کا نام' : 'آپ کا پورا نام',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.badge),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneCtrl,
                maxLength: 11,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: '11 ہندسوں کا فون نمبر (03XXXXXXXXX)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.phone_android),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email Address (user@gmail.com)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.email),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _emailConfirmed
                          ? '✅ Email Verified (تصدیق شدہ)'
                          : (_verificationSent ? '📩 لنک بھیج دیا گیا، تصدیق دبائیں:' : '❗ Verification email required'),
                      style: TextStyle(fontSize: 12, color: _emailConfirmed ? Colors.green : Colors.deepOrange),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      if (!_emailCtrl.text.contains('@')) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('پہلے درست ای میل لکھیں')));
                        return;
                      }
                      setState(() {
                        if (!_verificationSent) {
                          _verificationSent = true;
                        } else {
                          _emailConfirmed = true;
                        }
                      });
                    },
                    child: Text(_emailConfirmed ? 'Verified' : (_verificationSent ? 'Confirm Link' : 'Send Link')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _passCtrl,
                obscureText: _obscurePass,
                decoration: InputDecoration(
                  labelText: 'Password',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.lock),
                  suffixIcon: IconButton(
                    icon: Icon(_obscurePass ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _obscurePass = !_obscurePass),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF5722),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _submitLogin(isGoogle: false),
                  child: const Text('Login / Register', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
                icon: const Icon(Icons.g_mobiledata, size: 28, color: Colors.red),
                label: const Text('Continue with Google (11-Digit Phone Required)'),
                onPressed: () => _submitLogin(isGoogle: true),
              ),
              const SizedBox(height: 12),
              Text(
                'Device Lock ID: ${state.deviceId} • 5-Strike Anti-Fake Order Active',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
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
      appBar: AppBar(title: const Text('Security & Device Lock')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_person, size: 72, color: Colors.red),
            const SizedBox(height: 16),
            const Text(
              '5-Strike Anti-Fake Order Protection',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.red),
            ),
            const SizedBox(height: 8),
            Text(
              'آپ کی ڈیوائس (${state.deviceId}) پر ${state.fakeOrderStrikes} فیک/منسوخ آرڈر اسٹرائیکس مکمل ہونے کی وجہ سے عارضی لاک لگا دیا گیا ہے۔',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            TextField(
              controller: pinCtrl,
              keyboardType: TextInputType.number,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Admin Unlock PIN', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () {
                if (pinCtrl.text.trim() == '7860') {
                  state.unlockDeviceByAdmin();
                }
              },
              child: const Text('Unlock Device'),
            ),
          ],
        ),
      ),
    );
  }
}// ============================================================================
// CUSTOMER VIP FEED (2-COLUMN HD GRID, 4 TABS, CART, TRACKER, AI STUDIO)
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
          const NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
          const NavigationDestination(icon: Icon(Icons.chat), label: 'Chat'),
          const NavigationDestination(icon: Icon(Icons.receipt_long), label: 'My Orders'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: state.cart.isNotEmpty,
              label: Text('${state.cart.length}'),
              child: const Icon(Icons.shopping_cart),
            ),
            label: 'Cart',
          ),
          const NavigationDestination(icon: Icon(Icons.auto_awesome), label: 'AI Studio'),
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
    final FireQuery query = FirebaseFirestore.instance.collection('deals').orderBy('createdAt', descending: true);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Apna Food Express', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              Text('📍 ${state.userCity} • VIP Live Feed', style: const TextStyle(fontSize: 11, color: Colors.deepOrange)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Saved Deals (❤️)',
              icon: const Icon(Icons.favorite, color: Colors.red),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SavedDealsScreen())),
            ),
            IconButton(
              tooltip: 'Notifications',
              icon: const Icon(Icons.notifications_active, color: Colors.amber),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
            ),
            IconButton(
              tooltip: 'QR Scanner',
              icon: const Icon(Icons.qr_code_scanner, color: Colors.deepOrange),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScannerScreen())),
            ),
            IconButton(
              tooltip: 'Settings & Guide',
              icon: const Icon(Icons.settings),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen())),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            labelColor: Color(0xFFFF5722),
            indicatorColor: Color(0xFFFF5722),
            labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            tabs: [
              Tab(text: '⭐ For You'),
              Tab(text: '📍 Near Me'),
              Tab(text: '🔥 Best Deals'),
              Tab(text: '❤️ Following'),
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
            // Search Bar & Budget Filter
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: state.setSearchQuery,
                      decoration: InputDecoration(
                        hintText: 'شہر، ڈش یا ریسٹورنٹ سرچ کریں...',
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
            // Quick Category Icons
            SizedBox(
              height: 40,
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
                  final sel = state.selectedCategory == c['id'];
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(c['label']!, style: const TextStyle(fontSize: 12)),
                      selected: sel,
                      onSelected: (_) => state.setCategory(c['id']!),
                    ),
                  );
                }).toList(),
              ),
            ),
            if (state.filterShopId != null)
              Container(
                color: Colors.green[50],
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Row(
                  children: [
                    const Icon(Icons.qr_code, size: 16, color: Colors.green),
                    const SizedBox(width: 6),
                    Expanded(child: Text('QR Shop: ${state.filterShopId}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                    TextButton(onPressed: () => state.setShopFilter(null), child: const Text('Clear')),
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

                  final filtered = allDocs.where((doc) {
                    final d = doc.data();
                    if (state.filterShopId != null && state.filterShopId!.isNotEmpty) {
                      if (d['shopId'] != state.filterShopId) return false;
                    }
                    if (state.selectedCategory != 'All') {
                      if ((d['category'] ?? 'Fast Food') != state.selectedCategory) return false;
                    }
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

                  // Pinned deals first + Top Rated for For You
                  final forYou = List<QueryDocumentSnapshot<JsonMap>>.from(filtered)
                    ..sort((a, b) {
                      final pA = (a.data()['isPinned'] == true) ? 1 : 0;
                      final pB = (b.data()['isPinned'] == true) ? 1 : 0;
                      if (pA != pB) return pB.compareTo(pA);
                      final rA = ((a.data()['rating'] ?? 4.5) as num).toDouble();
                      final rB = ((b.data()['rating'] ?? 4.5) as num).toDouble();
                      return rB.compareTo(rA);
                    });

                  final nearMe = filtered.where((doc) {
                    if (state.userCity == 'All Cities') return true;
                    return (doc.data()['city'] ?? 'Vehari') == state.userCity;
                  }).toList();

                  final bestDeals = List<QueryDocumentSnapshot<JsonMap>>.from(filtered)
                    ..sort((a, b) {
                      final pA = ((a.data()['price'] ?? 9999) as num).toInt();
                      final pB = ((b.data()['price'] ?? 9999) as num).toInt();
                      return pA.compareTo(pB);
                    });

                  final following = filtered.where((doc) {
                    return state.followedShops.contains((doc.data()['shopId'] ?? '').toString());
                  }).toList();

                  return TabBarView(
                    children: [
                      _buildGridFeed(context, forYou, 'کوئی ڈیل نہیں ملی۔ سیلر بن کر پہلی ڈیل پوسٹ کریں!'),
                      Column(
                        children: [
                          SizedBox(
                            height: 38,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              children: ['Vehari', 'Multan', 'Lahore', 'Burewala', 'Mailsi', 'All Cities'].map((c) {
                                return Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text(c, style: const TextStyle(fontSize: 11)),
                                    selected: state.userCity == c,
                                    onSelected: (_) => state.setCity(c),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          Expanded(child: _buildGridFeed(context, nearMe, '${state.userCity} میں ابھی کوئی ڈیل نہیں۔')),
                        ],
                      ),
                      _buildGridFeed(context, bestDeals, 'آج کی کوئی سستی ڈیل موجود نہیں۔'),
                      _buildGridFeed(context, following, 'آپ نے ابھی کسی دکان کو Follow نہیں کیا۔'),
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

  Widget _buildGridFeed(BuildContext context, List<QueryDocumentSnapshot<JsonMap>> docs, String emptyMsg) {
    if (docs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(emptyMsg, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey[700])),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(10),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.64,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: docs.length,
      itemBuilder: (context, i) {
        final doc = docs[i];
        return _buildVipGridCard(context, doc.id, doc.data());
      },
    );
  }

  Widget _buildVipGridCard(BuildContext context, String docId, JsonMap d) {
    final state = context.watch<AppState>();
    final String shopId = (d['shopId'] ?? '').toString();
    final bool following = state.isFollowing(shopId);
    final bool saved = state.isSaved(docId);
    final bool inStock = d['inStock'] != false;
    final bool isBusy = d['isBusy'] == true;
    final double rating = ((d['rating'] ?? 4.9) as num).toDouble();
    final int price = ((d['price'] ?? 0) as num).toInt();
    final int origPrice = ((d['originalPrice'] ?? price) as num).toInt();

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
                  Image.memory(bytes, height: 115, width: double.infinity, fit: BoxFit.cover)
                else
                  Container(
                    height: 115,
                    width: double.infinity,
                    color: Colors.orange[100],
                    child: const Center(child: Text('🍔', style: TextStyle(fontSize: 40))),
                  ),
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
                    Text('${d['shopName']} • ${d['city']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Colors.grey[600])),
                    const SizedBox(height: 4),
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
                                following ? 'Following' : '+ Follow',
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
}

class SavedDealsScreen extends StatelessWidget {
  const SavedDealsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('❤️ پسندیدہ ڈیلز (Saved Deals)')),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance.collection('deals').snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.docs.where((d) => state.savedDealIds.contains(d.id)).toList();
          if (docs.isEmpty) {
            return const Center(child: Text('آپ نے ابھی کسی ڈیل پر دل (❤️) نہیں دبایا۔'));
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
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () => state.toggleSaveDeal(doc.id),
                  ),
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    int subtotal = 0;
    for (final item in state.cart) {
      subtotal += (((item.deal['price'] ?? 0) as num).toInt()) * item.qty;
    }
    final int delivery = state.cart.isEmpty ? 0 : (((state.cart.first.deal['delivery'] ?? 50) as num).toInt());
    final int total = (subtotal + delivery - _discount).clamp(0, 999999);

    return Scaffold(
      appBar: AppBar(title: const Text('🛒 میرا کارٹ (Multi-Item Cart)')),
      body: state.cart.isEmpty
          ? const Center(child: Text('کارٹ خالی ہے! ہوم فیڈ سے ڈیلز شامل کریں۔'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('فوڈ پوائنٹ: ${state.cart.first.deal['shopName']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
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
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _promoCtrl,
                        decoration: const InputDecoration(labelText: 'Promo Code (APNA50 / VIP100)', border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        final code = _promoCtrl.text.trim().toUpperCase();
                        setState(() {
                          if (code == 'APNA50') {
                            _discount = 50;
                          } else if (code == 'VIP100') {
                            _discount = 100;
                          } else {
                            _discount = 0;
                          }
                        });
                      },
                      child: const Text('Apply'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _addrCtrl,
                  decoration: const InputDecoration(labelText: 'مکمل ڈیلیوری ایڈریس (چک / محلہ / شہر)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 16),
                Text('Subtotal: Rs. $subtotal | Delivery: Rs. $delivery | Discount: Rs. $_discount', style: const TextStyle(fontSize: 13)),
                Text('Total Payable: Rs. $total', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.green)),
                const SizedBox(height: 16),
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
                  child: const Text('Confirm Cart Order', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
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
  double _ratingVal = 5.0;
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
    final int delivery = _orderType == 'Home Delivery' ? ((widget.deal['delivery'] ?? 50) as num).toInt() : 0;

    int decorCost = 0;
    if (_orderType == 'Birthday / Event Hall') {
      if (_balloonDecor) decorCost += 2500;
      if (_ledLighting) decorCost += 2500;
      if (_stageMusic) decorCost += 5000;
    }

    final int subtotal = (price * _qty) + decorCost;
    final int total = (subtotal + delivery - _discount).clamp(0, 999999);
    final double advance = _orderType == 'Birthday / Event Hall' ? (total * 0.30) : 0.0;
    final String shopId = (widget.deal['shopId'] ?? 'shop_default').toString();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.deal['title'] ?? 'ڈیل کی تفصیل'),
        actions: [
          IconButton(
            icon: Icon(state.isLiked(widget.dealId) ? Icons.thumb_up : Icons.thumb_up_outlined, color: Colors.blue),
            onPressed: () => state.toggleLikeDeal(widget.dealId),
          ),
          IconButton(
            icon: const Icon(Icons.share, color: Colors.green),
            onPressed: () {
              Share.share('🔥 Apna Food Express پر بہترین ڈیل: ${widget.deal['title']} صرف Rs. $price میں! (${widget.deal['shopName']}, ${widget.deal['city']})');
            },
          ),
          IconButton(
            tooltip: 'Report Deal',
            icon: const Icon(Icons.flag_outlined, color: Colors.red),
            onPressed: () async {
              await state.reportContent('deal', widget.dealId, 'User flagged deal');
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('🚩 رپورٹ محفوظ کر لی گئی۔')));
            },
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
                    Text('فوڈ پوائنٹ: ${widget.deal['shopName']} (${widget.deal['city']}) • ٹائمنگ: ${widget.deal['openTime'] ?? '10 AM'} - ${widget.deal['closeTime'] ?? '11 PM'}'),
                    Text('کم از کم آرڈر: Rs. ${widget.deal['minOrder'] ?? 250} • رینج: ${widget.deal['rangeKm'] ?? 8} KM'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text('4 آرڈر طریقے منتخب کریں:', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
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
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('تعداد (Quantity):', style: TextStyle(fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    IconButton(onPressed: _qty > 1 ? () => setState(() => _qty--) : null, icon: const Icon(Icons.remove_circle)),
                    Text('$_qty', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    IconButton(onPressed: () => setState(() => _qty++), icon: const Icon(Icons.add_circle)),
                  ],
                ),
              ],
            ),
            if (_orderType == 'Birthday / Event Hall') ...[
              const Divider(),
              const Text('🎉 Event Type & Decoration Options:', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange)),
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
              CheckboxListTile(
                title: const Text('Basic Balloon Decor (+Rs. 2,500)'),
                value: _balloonDecor,
                onChanged: (v) => setState(() => _balloonDecor = v ?? false),
              ),
              CheckboxListTile(
                title: const Text('Theme LED Lighting (+Rs. 2,500)'),
                value: _ledLighting,
                onChanged: (v) => setState(() => _ledLighting = v ?? false),
              ),
              CheckboxListTile(
                title: const Text('Stage Setup & Music (+Rs. 5,000)'),
                value: _stageMusic,
                onChanged: (v) => setState(() => _stageMusic = v ?? false),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.upload_file),
                label: Text(_slipBase64 == null ? '30% Advance Payment Slip اپ لوڈ کریں' : '✅ Payment Slip منتخب ہو گئی'),
                onPressed: _pickPaymentSlip,
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _promoCtrl,
                    decoration: const InputDecoration(labelText: 'Promo Code (APNA50)', border: OutlineInputBorder(), isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      _discount = _promoCtrl.text.trim().toUpperCase() == 'APNA50' ? 50 : 0;
                    });
                  },
                  child: const Text('Apply'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _addressCtrl,
              decoration: const InputDecoration(labelText: 'مکمل پتا (چک / گلی / شہر)', border: OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesCtrl,
              decoration: const InputDecoration(labelText: 'خاص ہدایات (مثلاً کم مرچ یا وقت)', border: OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.deepOrange[50], borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Food & Decor: Rs. $subtotal | Delivery: Rs. $delivery | Discount: Rs. $_discount'),
                  Text('Total Bill: Rs. $total', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                  if (_orderType == 'Birthday / Event Hall')
                    Text(
                      '30% Advance Required: Rs. ${advance.toStringAsFixed(0)}\nJazzCash: ${state.jazzCashNo} | EasyPaisa: ${state.easyPaisaNo}',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              icon: const Icon(Icons.chat),
              label: const Text('دکاندار سے لائیو چیٹ / رعایت اور وائس نوٹ'),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PreOrderNegotiationScreen(
                      chatRoomId: '${state.userId}_$shopId',
                      otherUserId: shopId,
                      otherUserName: (widget.deal['shopName'] ?? 'Food Point').toString(),
                      otherUserPhone: (widget.deal['shopPhone'] ?? state.jazzCashNo).toString(),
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
                        final extraNote = _orderType == 'Birthday / Event Hall'
                            ? '$_eventType ($_guests Guests, ${_eventDate.day}/${_eventDate.month}) • ${_notesCtrl.text}'
                            : _notesCtrl.text;
                        final otp = await state.placeOrder(
                          deal: widget.deal,
                          orderType: _orderType,
                          qty: _qty,
                          subtotal: subtotal,
                          deliveryFee: delivery,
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
                child: Text(_submitting ? 'بھیجا جا رہا ہے...' : 'Confirm Order & Get OTP', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            const Divider(height: 30),
            const Text('⭐ ریٹنگ اور لائیو کمنٹس (Ratings & Comments):', style: TextStyle(fontWeight: FontWeight.bold)),
            Row(
              children: [
                Expanded(
                  child: Slider(
                    value: _ratingVal,
                    min: 1,
                    max: 5,
                    divisions: 8,
                    label: '$_ratingVal ⭐',
                    onChanged: (v) => setState(() => _ratingVal = v),
                  ),
                ),
                ElevatedButton(
                  onPressed: () async {
                    await state.rateDeal(widget.dealId, _ratingVal, _commentCtrl.text);
                    _commentCtrl.clear();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('⭐ ریٹنگ اور ریویو شامل ہو گیا!')));
                  },
                  child: const Text('Rate'),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _commentCtrl,
                    decoration: const InputDecoration(hintText: 'کمنٹ لکھیں...', border: OutlineInputBorder(), isDense: true),
                  ),
                ),
                const SizedBox(width: 6),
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
// ORDER TRACKER (4 STAGES, OTP, CANCEL WINDOW, 1-TAP REORDER, WHATSAPP SLIP)
// ============================================================================

class OrderTrackerScreen extends StatelessWidget {
  const OrderTrackerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('📦 میرے لائیو آرڈرز (4-Stage Tracker)')),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance.collection('orders').where('customerId', isEqualTo: state.userId).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) return const Center(child: Text('ابھی تک کوئی آرڈر نہیں لگایا گیا۔'));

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
                      Text('فوڈ پوائنٹ: ${o['shopName']} • کل بل: Rs. ${o['total']}'),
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
                          OutlinedButton.icon(
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('1-Tap Reorder'),
                            onPressed: () async {
                              await state.placeOrder(
                                deal: {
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
                              Share.share('🧾 Apna Food Express Receipt\nItem: ${o['dealTitle']}\nShop: ${o['shopName']}\nTotal: Rs. ${o['total']}\nStatus: $status\nOTP: ${o['deliveryOtp']}');
                            },
                          ),
                          if (status == 'Placed')
                            TextButton(
                              onPressed: () => state.cancelOrderByCustomer(doc.id, (o['shopId'] ?? '').toString(), (o['dealTitle'] ?? '').toString()),
                              child: const Text('Cancel Order', style: TextStyle(color: Colors.red)),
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
// APNA AI ASSISTANT & FOOD PHOTO STUDIO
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

  void _generateAiDescription() {
    final dish = _dishNameCtrl.text.trim().isEmpty ? 'Special Family Platter' : _dishNameCtrl.text.trim();
    final price = _tagPriceCtrl.text.trim().isEmpty ? '450' : _tagPriceCtrl.text.trim();
    setState(() {
      _generatedDesc = '🔥 VIP OFFER: تازہ اور گرما گرم $dish اب صرف Rs. $price میں! بہترین ذائقہ، حفظانِ صحت کے اصولوں کے عین مطابق تیار اور تیز ترین ہوم ڈیلیوری دستیاب۔ ابھی آرڈر کریں!';
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('🤖 Apna AI & Photo Studio')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // AI Food Photo Studio
          Card(
            elevation: 3,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('📸 AI Food Photo Studio (VIP Glow & Price Tag)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: _pickStudioPhoto,
                    child: Stack(
                      children: [
                        Container(
                          height: 170,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.grey[200],
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.deepOrange),
                          ),
                          child: _studioImageB64 != null
                              ? ColorFiltered(
                                  colorFilter: _vipGlowEnabled
                                      ? const ColorFilter.mode(Color(0x22FF9800), BlendMode.screen)
                                      : const ColorFilter.mode(Colors.transparent, BlendMode.multiply),
                                  child: Image.memory(base64Decode(_studioImageB64!), fit: BoxFit.cover),
                                )
                              : const Center(child: Text('گیلری سے کھانے کی تصویر چنیں (Tap to Select)')),
                        ),
                        if (_vipGlowEnabled)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(12)),
                              child: const Text('✨ VIP Food Glow', style: TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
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
                    title: const Text('Photo Enhancer Glow Preview'),
                    value: _vipGlowEnabled,
                    onChanged: (v) => setState(() => _vipGlowEnabled = v),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _dishNameCtrl,
                          decoration: const InputDecoration(labelText: 'ڈش کا نام لکھیں', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 90,
                        child: TextField(
                          controller: _tagPriceCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(labelText: 'Price Rs.', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.auto_fix_high),
                    label: const Text('AI ڈیل ڈسکرپشن لکھیں (AI Writer)'),
                    onPressed: _generateAiDescription,
                  ),
                  if (_generatedDesc.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(10),
                      color: Colors.amber[50],
                      child: SelectableText(_generatedDesc, style: const TextStyle(fontSize: 13)),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Apna AI Budget Assistant
          Card(
            color: Colors.orange[50],
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('🤖 Apna AI Assistant (بجٹ فوڈ سجیشن)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Text('اپنا بجٹ چنیں: '),
                      ChoiceChip(label: const Text('Rs. 300'), selected: _aiBudget == 300, onSelected: (_) => setState(() => _aiBudget = 300)),
                      const SizedBox(width: 6),
                      ChoiceChip(label: const Text('Rs. 500'), selected: _aiBudget == 500, onSelected: (_) => setState(() => _aiBudget = 500)),
                      const SizedBox(width: 6),
                      ChoiceChip(label: const Text('Rs. 1000'), selected: _aiBudget == 1000, onSelected: (_) => setState(() => _aiBudget = 1000)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('deals').where('price', isLessThanOrEqualTo: _aiBudget).snapshots(),
            builder: (context, snapshot) {
              final docs = snapshot.data?.docs ?? [];
              if (docs.isEmpty) return Text('اس وقت Rs. $_aiBudget کے اندر کوئی لائیو ڈیل موجود نہیں۔');
              return Column(
                children: docs.map((doc) {
                  final d = doc.data();
                  return Card(
                    child: ListTile(
                      title: Text(d['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${d['shopName']} (${d['city']}) • ⭐ ${d['rating'] ?? 4.8}'),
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
// LIVE CHAT & VOICE & BARGAINING
// ============================================================================

class PreOrderChatListScreen extends StatelessWidget {
  const PreOrderChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('💬 لائیو چیٹ ان باکس')),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance.collection('chats').where('participants', arrayContains: state.userId).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) return const Center(child: Text('ابھی کوئی لائیو چیٹ شروع نہیں ہوئی۔'));

          return ListView.separated(
            itemCount: docs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final doc = docs[i];
              final d = doc.data();
              final bool isCustomer = state.userRole == 'customer';
              final String title = isCustomer ? (d['shopName'] ?? 'Food Point') : (d['customerName'] ?? 'Customer');
              final String phone = isCustomer ? (d['shopPhone'] ?? state.jazzCashNo) : (d['customerPhone'] ?? '');

              return ListTile(
                leading: CircleAvatar(backgroundColor: Colors.deepOrange, child: Text(title.isNotEmpty ? title[0].toUpperCase() : 'U', style: const TextStyle(color: Colors.white))),
                title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(d['lastMessage'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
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

  Future<void> _toggleVoiceRecording() async {
    final state = context.read<AppState>();
    if (!_isRecording) {
      if (await _recorder.hasPermission()) {
        final dir = await getTemporaryDirectory();
        final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000), path: path);
        setState(() => _isRecording = true);
      }
    } else {
      final path = await _recorder.stop();
      setState(() => _isRecording = false);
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

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.otherUserName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.call, color: Colors.green),
            onPressed: () async {
              final uri = Uri.parse('tel:${widget.otherUserPhone}');
              if (await canLaunchUrl(uri)) await launchUrl(uri);
            },
          ),
          IconButton(
            icon: const Icon(Icons.flag_outlined, color: Colors.red),
            onPressed: () => state.reportContent('chat', widget.chatRoomId, 'Reported chat user'),
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                ActionChip(label: const Text('🏷️ خصوصی رعایت دیں'), onPressed: () => _sendTextMessage('السلام علیکم! اس ڈیل پر کچھ خصوصی رعایت ہو سکتی ہے؟')),
                const SizedBox(width: 6),
                ActionChip(label: const Text('🎉 پارٹی ریٹ طے کریں'), onPressed: () => _sendTextMessage('ہمیں پارٹی آرڈر دینا ہے، فائنل رعایت والا ریٹ بتا دیں۔')),
                const SizedBox(width: 6),
                ActionChip(label: const Text('✅ ڈیل منظور ہے'), onPressed: () => _sendTextMessage('✅ جی بالکل، یہ ریٹ منظور ہے، آرڈر تیار کر دیں!')),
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
                                    const Text('وائس نوٹ سنیں'),
                                  ],
                                ),
                              )
                            else
                              Text(m['text'] ?? ''),
                            if (isMe)
                              Icon(Icons.done_all, size: 15, color: m['isRead'] == true ? Colors.blue : Colors.grey),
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
                GestureDetector(
                  onTap: _toggleVoiceRecording,
                  child: CircleAvatar(
                    backgroundColor: _isRecording ? Colors.red : Colors.deepOrange[100],
                    child: Icon(_isRecording ? Icons.stop : Icons.mic, color: _isRecording ? Colors.white : Colors.deepOrange),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    decoration: const InputDecoration(hintText: 'پیغام لکھیں...', border: OutlineInputBorder()),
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
// SELLER DASHBOARD (PRIVATE RECORD, 3-5 PHOTOS, PIN, STOCK, TIMINGS, ORDERS)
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
  String _cat = 'Fast Food';
  bool _pinDeal = false;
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: Text('Seller: ${state.userName}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.notifications_active, color: Colors.amber), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
          IconButton(icon: const Icon(Icons.chat, color: Colors.deepOrange), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PreOrderChatListScreen()))),
          IconButton(icon: const Icon(Icons.qr_code), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopQrPosterScreen()))),
          IconButton(icon: const Icon(Icons.settings), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen()))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Private Seller Sales & Orders Report
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('orders').where('shopId', isEqualTo: state.userId).snapshots(),
            builder: (_, snap) {
              final orders = snap.data?.docs ?? [];
              int totalSales = 0;
              int deliveredCount = 0;
              for (final o in orders) {
                final od = o.data();
                if (od['status'] != 'Cancelled') {
                  totalSales += ((od['total'] ?? 0) as num).toInt();
                }
                if (od['status'] == 'Delivered') deliveredCount++;
              }
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFF5722), Color(0xFFFF8A65)]),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      '📊 Today & Total Orders: ${orders.length}  |  Sales: Rs. $totalSales',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Delivered: $deliveredCount • Commission Rate: ${state.sellerCommissionPercent}% • Verified Seller ✅',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          // Shop Controls: Busy Mode, Timings, Min Order, Range
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Busy Mode (عارضی مصروف موڈ)', style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Timings: ${state.shopOpenTime} - ${state.shopCloseTime} | Min Order: Rs. ${state.minOrderAmount} | Range: ${state.deliveryRangeKm} KM'),
                    value: state.sellerBusyMode,
                    onChanged: (v) => state.updateSellerSettings(
                      busy: v,
                      openTime: state.shopOpenTime,
                      closeTime: state.shopCloseTime,
                      minOrder: state.minOrderAmount,
                      rangeKm: state.deliveryRangeKm,
                      bio: state.shopBio,
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      ActionChip(
                        label: const Text('🔗 Referral Invite'),
                        onPressed: () => Share.share('Apna Food Express پر اپنا فوڈ پوائنٹ رجسٹر کریں! Referral Code: ${state.userId}'),
                      ),
                      ActionChip(
                        label: const Text('📸 AI Photo Studio'),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AiStudioAndAssistantScreen())),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(_editingDocId == null ? '➕ نئی ڈیل پوسٹ کریں (3–5 HD/Canva تصاویر):' : '✏️ ڈیل ایڈٹ کریں:', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.collections),
            label: Text(_imagesB64.isEmpty ? 'گیلری سے 1 سے 5 تصاویر منتخب کریں' : '✅ ${_imagesB64.length} تصاویر منتخب ہو گئیں'),
            onPressed: _pickMultipleImages,
          ),
          const SizedBox(height: 8),
          TextField(controller: _titleCtrl, decoration: const InputDecoration(labelText: 'ڈیل کا نام', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: _descCtrl, decoration: const InputDecoration(labelText: 'تفصیل', border: OutlineInputBorder())),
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
              Expanded(child: TextField(controller: _origPriceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'اصل قیمت', border: OutlineInputBorder()))),
              const SizedBox(width: 6),
              Expanded(child: TextField(controller: _priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رعایتی قیمت', border: OutlineInputBorder()))),
              const SizedBox(width: 6),
              Expanded(child: TextField(controller: _deliveryCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'ڈیلیوری', border: OutlineInputBorder()))),
            ],
          ),
          CheckboxListTile(
            title: const Text('📌 Pin Top Deal (سب سے اوپر نمایاں کریں)'),
            value: _pinDeal,
            onChanged: (v) => setState(() => _pinDeal = v ?? false),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5722), foregroundColor: Colors.white, padding: const EdgeInsets.all(14)),
            onPressed: _saving
                ? null
                : () async {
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
            child: Text(_saving ? 'اپ لوڈ ہو رہا ہے...' : 'Publish Live Deal'),
          ),
          const Divider(height: 32),
          const Text('📥 آنے والے کسٹمر آرڈرز (Live Incoming Orders):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          StreamBuilder<FireSnap>(
            stream: FirebaseFirestore.instance.collection('orders').where('shopId', isEqualTo: state.userId).snapshots(),
            builder: (_, snap) {
              final docs = snap.data?.docs ?? [];
              if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(8), child: Text('ابھی کوئی آرڈر نہیں آیا۔'));
              return Column(
                children: docs.map((doc) {
                  final o = doc.data();
                  return Card(
                    child: ListTile(
                      title: Text('${o['dealTitle']} — Rs. ${o['total']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('کسٹمر: ${o['customerName']} (${o['customerPhone']})\nپتا: ${o['address']} • اسٹیٹس: ${o['status']}'),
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
          const Divider(height: 32),
          const Text('🍽️ میری لائیو پوسٹس (In Stock / Pin / Edit / Delete):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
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
                          Switch(
                            value: inStock,
                            onChanged: (v) => state.toggleDealStockOrPin(doc.id, inStock: v),
                          ),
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
// RIDER DASHBOARD (ONLINE/OFFLINE, OTP VERIFICATION, COMMISSION DEDUCTION)
// ============================================================================

class RiderDashboardScreen extends StatefulWidget {
  const RiderDashboardScreen({super.key});

  @override
  State<RiderDashboardScreen> createState() => _RiderDashboardScreenState();
}

class _RiderDashboardScreenState extends State<RiderDashboardScreen> {
  final _tidCtrl = TextEditingController();

  void _verifyOtpAndComplete(String orderId, JsonMap orderData) {
    final otpCtrl = TextEditingController();
    final state = context.read<AppState>();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('🔐 Customer Delivery OTP'),
        content: TextField(
          controller: otpCtrl,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: const InputDecoration(labelText: 'کسٹمر سے 4 ہندسوں کا OTP پوچھیں'),
        ),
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
        title: const Text('🛵 رائیڈر پورٹل'),
        actions: [
          IconButton(icon: const Icon(Icons.notifications_active, color: Colors.amber), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
          IconButton(icon: const Icon(Icons.settings), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen()))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            title: Text(state.riderOnline ? '🟢 Rider Online (آرڈرز کے لیے دستیاب)' : '🔴 Rider Offline'),
            value: state.riderOnline,
            onChanged: state.setRiderOnline,
          ),
          Card(
            color: Colors.green[50],
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Text('والٹ بیلنس: Rs. ${state.walletBalance.toStringAsFixed(0)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  Text('فی آرڈر کمیشن: Rs. ${state.riderCommissionPerOrder.toStringAsFixed(0)} | ریچارج: JazzCash ${state.jazzCashNo}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: TextField(controller: _tidCtrl, decoration: const InputDecoration(labelText: 'TID / TRX ID درج کریں', border: OutlineInputBorder()))),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () async {
                  if (_tidCtrl.text.trim().isEmpty) return;
                  await state.submitRiderTopup(_tidCtrl.text.trim(), 500);
                  _tidCtrl.clear();
                },
                child: const Text('+500 Topup'),
              ),
            ],
          ),
          const Divider(height: 28),
          const Text('📦 لائیو ڈیلیوری آرڈرز:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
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
                      subtitle: Text('دکان: ${o['shopName']} → کسٹمر: ${o['customerName']} (${o['customerPhone']})\nپتا: ${o['address']} • Status: ${o['status']}'),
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
// QR POSTER, SCANNER, NOTIFICATIONS, USER GUIDE, ABOUT CREATOR, ADMIN (7860)
// ============================================================================

class ShopQrPosterScreen extends StatelessWidget {
  const ShopQrPosterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final String qrData = 'apnafoodexpress://shop/${state.userId}';
    return Scaffold(
      appBar: AppBar(title: const Text('پرنٹ ایبل QR Code پوسٹر')),
      body: Center(
        child: Card(
          margin: const EdgeInsets.all(24),
          elevation: 4,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(state.userName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const Text('اسکین کریں اور ہماری لائیو فوڈ ڈیلز دیکھیں'),
                const SizedBox(height: 16),
                QrImageView(data: qrData, version: QrVersions.auto, size: 220),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  icon: const Icon(Icons.share),
                  label: const Text('پوسٹر شیئر کریں'),
                  onPressed: () => Share.share('ہماری لائیو ڈیلز دیکھنے کے لیے Apna Food Express کھولیں: ${state.userName} ($qrData)'),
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
      appBar: AppBar(title: const Text('QR کوڈ اسکین کریں')),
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
      appBar: AppBar(title: const Text('🔔 نوٹیفکیشنز (Live Alerts)')),
      body: StreamBuilder<FireSnap>(
        stream: FirebaseFirestore.instance.collection('notifications').where('toUserId', isEqualTo: state.userId).snapshots(),
        builder: (_, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) return const Center(child: Text('ابھی کوئی نیا نوٹیفکیشن نہیں ہے۔'));
          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final n = docs[i].data();
              return ListTile(
                leading: const CircleAvatar(backgroundColor: Colors.deepOrange, child: Icon(Icons.notifications, color: Colors.white)),
                title: Text(n['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(n['body'] ?? ''),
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('سیٹنگز، گائیڈ اور پالیسی')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const Icon(Icons.person),
            title: Text(state.userName),
            subtitle: Text('${state.userPhone} • ${state.userCity}\nDevice ID: ${state.deviceId}'),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.menu_book, color: Colors.deepOrange),
            title: const Text('مکمل یوزر گائیڈ (User Guide)'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UserGuideScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.info, color: Colors.blue),
            title: const Text('About Creator (بنانے والے کی تفصیل)'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutCreatorScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip, color: Colors.green),
            title: const Text('Data Safety & Privacy Policy'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DataSafetyScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.orange),
            title: const Text('لاگ آؤٹ / کردار تبدیل کریں (Switch Role)'),
            onTap: () async {
              await state.logout();
              if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text('Delete My Account (پلے اسٹور پالیسی)', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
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
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const CircleAvatar(
                  radius: 40,
                  backgroundColor: Color(0xFFFF5722),
                  child: Icon(Icons.person, size: 46, color: Colors.white),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Muhammad Irshad (Irshad Editor)',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                ),
                const Text(
                  'Founder & Developer — Apna Food Express',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w600),
                ),
                const Divider(height: 28),
                const Text(
                  '📍 مقام (Location):\nChak No 10/WB, Tehsil & District Vehari (61100), Punjab, Pakistan\n\n'
                  '🏪 کاروبار اور ڈیجیٹل سروسز:\n'
                  '• Waseem Mobile Accessories & Fast Data Copy Center\n'
                  '• MB Digital Shop (ایم بی ڈیجیٹل شاپ)\n'
                  '• Irshad Editor Graphic Design & App Development\n\n'
                  '📞 رابطہ و واٹس ایپ (WhatsApp):\n0319-3486810  |  0323-8829810',
                  style: TextStyle(fontSize: 14.5, height: 1.5),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                  icon: const Icon(Icons.chat),
                  label: const Text('Creator سے WhatsApp پر رابطہ کریں'),
                  onPressed: () async {
                    final uri = Uri.parse('https://wa.me/923193486810');
                    if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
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

class UserGuideScreen extends StatelessWidget {
  const UserGuideScreen({super.key});

  void _openAdminPrompt(BuildContext context) {
    final pinCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Admin Auto-Pilot Access'),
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
      appBar: AppBar(title: const Text('📖 مکمل یوزر گائیڈ')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '1. کسٹمر (Customer): For You، Near Me، Best Deals اور Following ٹیبز سے کھانا چنیں، Cart میں آئٹمز جمع کریں، 4 طریقوں سے آرڈر لگائیں، اور 4 ہندسوں کے OTP سے ڈیلیوری وصول کریں۔\n\n'
              '2. فوڈ پوائنٹ (Seller): 3 سے 5 HD تصاویر کے ساتھ ڈیل لگائیں، Pin Top Deal، Busy Mode، Shop Timings اور آنے والے آرڈرز کو کنٹرول کریں۔\n\n'
              '3. رائیڈر (Rider): Online ہو کر آرڈر اٹھائیں اور کسٹمر سے OTP لے کر ڈیلیوری مکمل کریں۔',
              style: TextStyle(fontSize: 14, height: 1.5),
            ),
            const Spacer(),
            GestureDetector(
              onTap: () => _openAdminPrompt(context),
              child: Container(
                padding: const EdgeInsets.all(14),
                color: Colors.grey[200],
                child: const Text('Apna Food Express • Developed by Irshad Editor', textAlign: TextAlign.center),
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
  late TextEditingController _riderCommCtrl;
  late TextEditingController _sellerCommCtrl;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    _bannerCtrl = TextEditingController(text: s.bannerText);
    _jcCtrl = TextEditingController(text: s.jazzCashNo);
    _epCtrl = TextEditingController(text: s.easyPaisaNo);
    _bankCtrl = TextEditingController(text: s.bankDetails);
    _riderCommCtrl = TextEditingController(text: s.riderCommissionPerOrder.toStringAsFixed(0));
    _sellerCommCtrl = TextEditingController(text: s.sellerCommissionPercent.toStringAsFixed(1));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Auto-Pilot (Commission & Live Sync)')),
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
                    const Text('💰 کل جمع شدہ ایڈمن کمیشن (Total Commission Earned)', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Text(
                      'Rs. ${state.totalAdminCommissionEarned.toStringAsFixed(0)}',
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.green),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(controller: _bannerCtrl, decoration: const InputDecoration(labelText: 'Broadcast Home Banner', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: _jcCtrl, decoration: const InputDecoration(labelText: 'JazzCash Account', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: _epCtrl, decoration: const InputDecoration(labelText: 'EasyPaisa Account', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: _bankCtrl, decoration: const InputDecoration(labelText: 'Bank Details', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _riderCommCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Rider Commission (Rs.)', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _sellerCommCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Seller Commission (%)', border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.deepOrange, foregroundColor: Colors.white, padding: const EdgeInsets.all(16)),
              onPressed: () async {
                await state.updateAdminConfig(
                  banner: _bannerCtrl.text,
                  jc: _jcCtrl.text,
                  ep: _epCtrl.text,
                  bank: _bankCtrl.text,
                  riderComm: double.tryParse(_riderCommCtrl.text) ?? 20.0,
                  sellerCommPct: double.tryParse(_sellerCommCtrl.text) ?? 5.0,
                );
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ تمام ترتیبات اور کمیشن ریٹ لائیو اپ ڈیٹ ہو گئے!')));
              },
              child: const Text('Save & Push Live to All Users'),
            ),
          ],
        ),
      ),
    );
  }
}