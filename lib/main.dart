import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:provider/provider.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'services/theme_provider.dart';
import 'firebase_options.dart';
import 'pages/login_page.dart';
import 'package:quran_parents_new/pages/parent_home_page.dart';
import 'pages/onboarding_page.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// 🎯 موجه الإشعارات الشامل (المحادثات + السجل اليومي للجلسات + الأنشطة والرحلات + لوحة الشرف)
class ChatLaunchRouter {
  static int? pendingTabIndex; // 1: السجل | 2: الأنشطة | 3: التميز | 4: تواصل
  static String? pendingChatId;
  static String? pendingTargetId;
  static bool? pendingIsSupervisor;
  static String? pendingActivityId;
  static bool openChatTab = false;

  static final ValueNotifier<int> triggerNonce = ValueNotifier<int>(0);

  static void setFromMap(
    Map<String, dynamic> data, {
    String? title,
    String? body,
    bool notify = true,
  }) {
    final type = (data['type'] ?? '').toString().toLowerCase().trim();
    final tab = (data['tab'] ?? '').toString().toLowerCase().trim();
    final chatId = (data['chatId'] ?? '').toString().trim();
    final senderId =
        (data['senderId'] ?? data['targetId'] ?? '').toString().trim();
    final activityId = (data['activityId'] ?? '').toString().trim();
    final combinedText =
        '${title ?? data['title'] ?? ''} ${body ?? data['body'] ?? ''}'
            .toLowerCase();

    bool matched = false;

    // 1️⃣ إشعارات المحادثات والرسائل -> تبويب تواصل (4) (بدون أي تغيير)
    if (type == 'chat' ||
        type == 'message' ||
        tab == 'chat' ||
        chatId.isNotEmpty ||
        senderId.isNotEmpty) {
      pendingTabIndex = 4;
      openChatTab = true;
      pendingChatId = chatId.isNotEmpty ? chatId : null;
      pendingTargetId = senderId.isNotEmpty ? senderId : null;
      pendingIsSupervisor = data['isSupervisor'] == true ||
          data['isSupervisor']?.toString() == 'true' ||
          (data['senderType']?.toString().toLowerCase() == 'supervisor');
      matched = true;
    }
    // 2️⃣ إشعارات الرحلات والأنشطة -> تبويب الأنشطة (2)
    else if (type.contains('activit') ||
        type.contains('trip') ||
        type.contains('event') ||
        activityId.isNotEmpty ||
        tab == 'activities' ||
        tab == 'activity') {
      pendingTabIndex = 2;
      pendingActivityId = activityId.isNotEmpty ? activityId : null;
      openChatTab = false;
      matched = true;
    }
    // 3️⃣ إشعارات لوحة الشرف ونجوم الحلقات -> تبويب التميز (3)
    else if (type.contains('honor') ||
        type.contains('star') ||
        type.contains('knight') ||
        type.contains('winner') ||
        type.contains('excel') ||
        type.contains('award') ||
        tab == 'honor' ||
        tab == 'honor_board' ||
        tab == 'stars') {
      pendingTabIndex = 3;
      openChatTab = false;
      matched = true;
    }
    // 4️⃣ إشعارات الجلسات اليومية والحفظ والمراجعة والحضور والغياب والسبر -> تبويب السجل (1)
    else if (type == 'absent' ||
        type == 'exam' ||
        type == 'regular' ||
        type.contains('session') ||
        type.contains('daily') ||
        type.contains('memoriz') ||
        type.contains('recit') ||
        type.contains('review') ||
        type.contains('attend') ||
        type.contains('absen') ||
        type == 'log' ||
        tab == 'log' ||
        tab == 'sessions' ||
        tab == 'daily_log' ||
        combinedText.contains('جلسة') ||
        combinedText.contains('تسميع') ||
        combinedText.contains('مراجعة') ||
        combinedText.contains('غياب') ||
        combinedText.contains('حضور') ||
        combinedText.contains('سبر') ||
        combinedText.contains('حفظ')) {
      pendingTabIndex = 1;
      openChatTab = false;
      matched = true;
    }

    if (matched && notify) {
      triggerNonce.value++;
    }
  }

  static void setFromPayloadString(String? payload, {bool notify = true}) {
    if (payload == null || payload.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) {
        setFromMap(decoded, notify: notify);
        return;
      }
    } catch (_) {
      final p = payload.toLowerCase();
      if (p.contains('chat') || p.contains('message')) {
        pendingTabIndex = 4;
        openChatTab = true;
        if (notify) triggerNonce.value++;
      } else if (p.contains('activit') || p.contains('trip')) {
        pendingTabIndex = 2;
        if (notify) triggerNonce.value++;
      } else if (p.contains('honor') || p.contains('star') || p.contains('knight')) {
        pendingTabIndex = 3;
        if (notify) triggerNonce.value++;
      } else if (p.contains('session') ||
          p.contains('daily') ||
          p.contains('log') ||
          p.contains('absent') ||
          p.contains('exam') ||
          p.contains('regular') ||
          p.contains('جلسة') ||
          p.contains('تسميع') ||
          p.contains('غياب')) {
        pendingTabIndex = 1;
        if (notify) triggerNonce.value++;
      }
    }
  }

  static void consume() {
    pendingTabIndex = null;
    openChatTab = false;
    pendingChatId = null;
    pendingTargetId = null;
    pendingIsSupervisor = null;
    pendingActivityId = null;
  }
}

const AndroidNotificationChannel channel = AndroidNotificationChannel(
  'high_importance_channel',
  'إشعارات الحلقة المهمة',
  description:
      'هذه القناة مخصصة لإظهار تنبيهات الحفظ والغياب الفورية بصوت والبنر المنبثق.',
  importance: Importance.max,
  playSound: true,
);

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint("استلام إشعار في الخلفية بنجاح: ${message.messageId}");
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
      ),
    );
  }

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  } catch (e) {
    debugPrint("خطأ في تهيئة الفايربيز أو الكاش: $e");
  }

  // ⚡ قراءة البيانات المحفوظة محلياً قبل تشغيل الواجهة لضمان الدخول الفوري بدون شاشة تحميل
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final String? savedSerial = prefs.getString('saved_student_serial');
  final String? savedDocId = prefs.getString('saved_student_doc_id');
  final bool hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false;

  DocumentSnapshot? instantCachedStudent;
  if (savedSerial != null && savedSerial.isNotEmpty) {
    instantCachedStudent = await _resolveStudentFast(
      savedSerial: savedSerial,
      savedDocId: savedDocId,
      prefs: prefs,
    );
  }

  if (!kIsWeb) {
    try {
      FirebaseMessaging.onBackgroundMessage(
          _firebaseMessagingBackgroundHandler);

      await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);

      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@mipmap/launcher_icon');
      const InitializationSettings initializationSettings =
          InitializationSettings(android: initializationSettingsAndroid);

      await flutterLocalNotificationsPlugin.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: (NotificationResponse details) {
          ChatLaunchRouter.setFromPayloadString(details.payload, notify: true);
        },
      );

      final NotificationAppLaunchDetails? launchDetails =
          await flutterLocalNotificationsPlugin
              .getNotificationAppLaunchDetails();
      if (launchDetails != null &&
          launchDetails.didNotificationLaunchApp &&
          launchDetails.notificationResponse != null) {
        ChatLaunchRouter.setFromPayloadString(
          launchDetails.notificationResponse!.payload,
          notify: false,
        );
      }

      final RemoteMessage? initialMessage =
          await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        ChatLaunchRouter.setFromMap(
          initialMessage.data,
          title: initialMessage.notification?.title,
          body: initialMessage.notification?.body,
          notify: false,
        );
      }

      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      debugPrint("خطأ في إعداد الإشعارات: $e");
    }
  }

  runApp(
    ChangeNotifierProvider(
      create: (_) => ThemeProvider(),
      child: MyApp(
        initialStudent: instantCachedStudent,
        hasSeenOnboarding: hasSeenOnboarding,
        hasSavedSerial: savedSerial != null && savedSerial.isNotEmpty,
      ),
    ),
  );
}

Future<DocumentSnapshot?> _resolveStudentFast({
  required String savedSerial,
  required String? savedDocId,
  required SharedPreferences prefs,
}) async {
  if (savedDocId != null && savedDocId.isNotEmpty) {
    try {
      final cachedDoc = await FirebaseFirestore.instance
          .collection('students')
          .doc(savedDocId)
          .get(const GetOptions(source: Source.cache));
      if (cachedDoc.exists) {
        _refreshActiveStudentInBackground(savedSerial, prefs);
        return cachedDoc;
      }
    } catch (_) {}
  }

  final int? serialAsInt = int.tryParse(savedSerial);
  try {
    final cachedQuery = await FirebaseFirestore.instance
        .collection('students')
        .where('serial', whereIn: [serialAsInt ?? savedSerial, savedSerial])
        .get(const GetOptions(source: Source.cache));

    if (cachedQuery.docs.isNotEmpty) {
      final doc = cachedQuery.docs.last;
      await prefs.setString('saved_student_doc_id', doc.id);
      _refreshActiveStudentInBackground(savedSerial, prefs);
      return doc;
    }
  } catch (_) {}

  return await _fetchStudentFromServer(savedSerial, prefs);
}

Future<DocumentSnapshot?> _fetchStudentFromServer(
  String savedSerial,
  SharedPreferences prefs,
) async {
  try {
    String? activeCycleId;
    final cyclesSnap =
        await FirebaseFirestore.instance.collection('cycles').get();
    for (var doc in cyclesSnap.docs) {
      final data = doc.data();
      final bool isCurrentActive = data['active'] == true ||
          data['isCurrent'] == true ||
          data['isActive'] == true ||
          data['status'] == 'active';
      if (isCurrentActive) {
        activeCycleId = doc.id;
        break;
      }
    }

    final int? serialAsInt = int.tryParse(savedSerial);
    final studentSnap = await FirebaseFirestore.instance
        .collection('students')
        .where('serial', whereIn: [serialAsInt ?? savedSerial, savedSerial])
        .get();

    if (studentSnap.docs.isEmpty) return null;

    DocumentSnapshot targetDoc = studentSnap.docs.last;
    if (activeCycleId != null) {
      for (var doc in studentSnap.docs) {
        final data = doc.data();
        if (data['cycleId']?.toString().trim() == activeCycleId) {
          targetDoc = doc;
          break;
        }
      }
    }

    await prefs.setString('saved_student_doc_id', targetDoc.id);
    return targetDoc;
  } catch (e) {
    debugPrint("خطأ جلب بيانات الطالب من السيرفر: $e");
    return null;
  }
}

void _refreshActiveStudentInBackground(
  String savedSerial,
  SharedPreferences prefs,
) {
  _fetchStudentFromServer(savedSerial, prefs);
}

class MyApp extends StatefulWidget {
  final DocumentSnapshot? initialStudent;
  final bool hasSeenOnboarding;
  final bool hasSavedSerial;

  const MyApp({
    super.key,
    this.initialStudent,
    this.hasSeenOnboarding = false,
    this.hasSavedSerial = false,
  });

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();

    if (!kIsWeb) {
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        ChatLaunchRouter.setFromMap(
          message.data,
          title: message.notification?.title,
          body: message.notification?.body,
          notify: true,
        );
      });

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        RemoteNotification? notification = message.notification;
        AndroidNotification? android = message.notification?.android;

        if (notification != null && android != null) {
          final Map<String, dynamic> mergedPayload = {
            ...message.data,
            if (notification.title != null) 'title': notification.title,
            if (notification.body != null) 'body': notification.body,
          };

          flutterLocalNotificationsPlugin.show(
            notification.hashCode,
            notification.title,
            notification.body,
            NotificationDetails(
              android: AndroidNotificationDetails(
                channel.id,
                channel.name,
                channelDescription: channel.description,
                icon: '@mipmap/launcher_icon',
                importance: Importance.max,
                priority: Priority.high,
                playSound: true,
              ),
            ),
            payload: jsonEncode(mergedPayload),
          );
        }
      });
    }
  }

  Widget _buildInitialScreen() {
    if (widget.initialStudent != null) {
      final String? initChatId = ChatLaunchRouter.pendingChatId;
      final String? initTargetId = ChatLaunchRouter.pendingTargetId;
      final bool? initIsSup = ChatLaunchRouter.pendingIsSupervisor;

      if (widget.hasSeenOnboarding) {
        return ParentHomePage(
          student: widget.initialStudent!,
          initialChatId: initChatId,
          initialTargetId: initTargetId,
          initialIsSupervisor: initIsSup,
        );
      } else {
        return OnboardingPage(student: widget.initialStudent!);
      }
    }

    if (widget.hasSavedSerial) {
      return const AuthFallbackLoader();
    }

    return const LoginPage();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    const Color primaryColor = Color(0xff425c75);
    const Color accentGold = Color(0xffd4af37);

    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'معهد الشيخ سعيد العبدالله',
      themeMode: themeProvider.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ar', 'AE'),
      ],
      locale: const Locale('ar', 'AE'),
      theme: ThemeData(
        fontFamily: 'Cairo',
        brightness: Brightness.light,
        primaryColor: primaryColor,
        scaffoldBackgroundColor: const Color(0xfff1f5f9),
        colorScheme: const ColorScheme.light(
          primary: primaryColor,
          secondary: accentGold,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: primaryColor,
          centerTitle: true,
          elevation: 0,
        ),
        dialogBackgroundColor: Colors.white.withOpacity(0.95),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: Colors.white.withOpacity(0.95),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
          ),
        ),
      ),
      darkTheme: ThemeData(
        fontFamily: 'Cairo',
        brightness: Brightness.dark,
        primaryColor: primaryColor,
        scaffoldBackgroundColor: const Color(0xff121212),
        colorScheme: const ColorScheme.dark(
          primary: accentGold,
          secondary: primaryColor,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 0,
        ),
      ),
      home: _buildInitialScreen(),
    );
  }
}

class AuthFallbackLoader extends StatefulWidget {
  const AuthFallbackLoader({super.key});

  @override
  State<AuthFallbackLoader> createState() => _AuthFallbackLoaderState();
}

class _AuthFallbackLoaderState extends State<AuthFallbackLoader> {
  @override
  void initState() {
    super.initState();
    _retryLoad();
  }

  Future<void> _retryLoad() async {
    final prefs = await SharedPreferences.getInstance();
    final savedSerial = prefs.getString('saved_student_serial') ?? '';
    final hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false;

    if (savedSerial.isEmpty) {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const LoginPage()),
        );
      }
      return;
    }

    final doc = await _fetchStudentFromServer(savedSerial, prefs);
    if (!mounted) return;

    if (doc != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => hasSeenOnboarding
              ? ParentHomePage(
                  student: doc,
                  initialChatId: ChatLaunchRouter.pendingChatId,
                  initialTargetId: ChatLaunchRouter.pendingTargetId,
                  initialIsSupervisor: ChatLaunchRouter.pendingIsSupervisor,
                )
              : OnboardingPage(student: doc),
        ),
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Provider.of<ThemeProvider>(context).isDarkMode;
    return Scaffold(
      backgroundColor:
          isDarkMode ? const Color(0xff121212) : const Color(0xfff1f5f9),
      body: Center(
        child: CircularProgressIndicator(
          color: isDarkMode ? const Color(0xffd4af37) : const Color(0xff425c75),
        ),
      ),
    );
  }
}