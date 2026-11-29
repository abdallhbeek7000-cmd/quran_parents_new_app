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

/// 🎯 مخزن مشترك لتوجيه الإشعارات نحو المحادثة حتى لو كان التطبيق مغلقاً بالكامل
class ChatLaunchRouter {
  static String? pendingChatId;
  static String? pendingTargetId;
  static bool? pendingIsSupervisor;
  static bool openChatTab = false;

  static final ValueNotifier<int> triggerNonce = ValueNotifier<int>(0);

  static void setFromMap(Map<String, dynamic> data, {bool notify = true}) {
    final type = (data['type'] ?? '').toString().toLowerCase();
    final tab = (data['tab'] ?? '').toString().toLowerCase();
    final chatId = (data['chatId'] ?? '').toString().trim();
    final senderId =
        (data['senderId'] ?? data['targetId'] ?? '').toString().trim();

    if (type == 'chat' ||
        type == 'message' ||
        tab == 'chat' ||
        chatId.isNotEmpty ||
        senderId.isNotEmpty) {
      openChatTab = true;
      pendingChatId = chatId.isNotEmpty ? chatId : null;
      pendingTargetId = senderId.isNotEmpty ? senderId : null;
      pendingIsSupervisor = data['isSupervisor'] == true ||
          data['isSupervisor']?.toString() == 'true' ||
          (data['senderType']?.toString().toLowerCase() == 'supervisor');

      if (notify) {
        triggerNonce.value++;
      }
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
      // في حال كان الـ payload نصاً عادياً مثل chatId أو 'chat'
      if (payload.contains('chat') || payload.contains('message')) {
        openChatTab = true;
        if (notify) triggerNonce.value++;
      }
    }
  }

  static void consume() {
    openChatTab = false;
    pendingChatId = null;
    pendingTargetId = null;
    pendingIsSupervisor = null;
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

      // 🔍 فحص إذا فُتح التطبيق من إشعار محلي وهو مغلق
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

      // 🔍 فحص إذا فُتح التطبيق من إشعار FCM وهو مغلق
      final RemoteMessage? initialMessage =
          await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        ChatLaunchRouter.setFromMap(initialMessage.data, notify: false);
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
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();

    if (!kIsWeb) {
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        ChatLaunchRouter.setFromMap(message.data, notify: true);
      });

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        RemoteNotification? notification = message.notification;
        AndroidNotification? android = message.notification?.android;

        if (notification != null && android != null) {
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
            // حفظ البيانات بصيغة JSON صالحة ليتم قراءتها عند الضغط
            payload: jsonEncode(message.data),
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    const Color primaryColor = Color(0xff425c75);
    const Color accentGold = const Color(0xffd4af37);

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
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Provider.of<ThemeProvider>(context).isDarkMode;
    final bgColor =
        isDarkMode ? const Color(0xff121212) : const Color(0xfff1f5f9);
    final indicatorColor =
        isDarkMode ? const Color(0xffd4af37) : const Color(0xff425c75);

    return FutureBuilder<SharedPreferences>(
      future: SharedPreferences.getInstance(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Scaffold(
            backgroundColor: bgColor,
            body: Center(child: CircularProgressIndicator(color: indicatorColor)),
          );
        }

        final prefs = snapshot.data!;
        final String? savedSerial = prefs.getString('saved_student_serial');
        final bool hasSeenOnboarding =
            prefs.getBool('has_seen_onboarding') ?? false;

        if (savedSerial == null || savedSerial.isEmpty) {
          return const LoginPage();
        }

        int? serialAsInt = int.tryParse(savedSerial);

        return FutureBuilder<QuerySnapshot>(
          future: FirebaseFirestore.instance.collection('cycles').get(),
          builder: (context, cycleSnapshot) {
            if (!cycleSnapshot.hasData) {
              return Scaffold(
                backgroundColor: bgColor,
                body: Center(
                    child: CircularProgressIndicator(color: indicatorColor)),
              );
            }

            String? activeCycleId;
            if (cycleSnapshot.data!.docs.isNotEmpty) {
              for (var doc in cycleSnapshot.data!.docs) {
                var data = doc.data() as Map<String, dynamic>;
                bool isCurrentActive = data['active'] == true ||
                    data['isActive'] == true ||
                    data['isClosed'] == false ||
                    data['status'] == 'active';
                if (isCurrentActive) {
                  activeCycleId = doc.id;
                  break;
                }
              }
            }

            return FutureBuilder<QuerySnapshot>(
              future: FirebaseFirestore.instance
                  .collection('students')
                  .where('serial', isEqualTo: serialAsInt ?? savedSerial)
                  .get(),
              builder: (context, studentSnapshot) {
                if (!studentSnapshot.hasData) {
                  return Scaffold(
                    backgroundColor: bgColor,
                    body: Center(
                        child:
                            CircularProgressIndicator(color: indicatorColor)),
                  );
                }

                if (studentSnapshot.data!.docs.isEmpty) {
                  return const LoginPage();
                }

                var docs = studentSnapshot.data!.docs;
                DocumentSnapshot targetStudentDoc = docs.first;

                if (activeCycleId != null) {
                  for (var doc in docs) {
                    var data = doc.data() as Map<String, dynamic>;
                    if (data['cycleId']?.toString() == activeCycleId) {
                      targetStudentDoc = doc;
                      break;
                    }
                  }
                }

                final String? initChatId = ChatLaunchRouter.pendingChatId;
                final String? initTargetId = ChatLaunchRouter.pendingTargetId;
                final bool? initIsSup = ChatLaunchRouter.pendingIsSupervisor;
                if (hasSeenOnboarding) {
                  return ParentHomePage(
                    student: targetStudentDoc,
                    initialChatId: initChatId,
                    initialTargetId: initTargetId,
                    initialIsSupervisor: initIsSup,
                  );
                } else {
                  return OnboardingPage(student: targetStudentDoc);
                }
              },
            );
          },
        );
      },
    );
  }
}