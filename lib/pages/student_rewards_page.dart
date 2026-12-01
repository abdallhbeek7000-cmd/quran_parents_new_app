import 'dart:async';
import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../services/notification_service.dart';

class StudentRewardsPage extends StatefulWidget {
  final DocumentSnapshot studentDoc;

  const StudentRewardsPage({super.key, required this.studentDoc});

  @override
  State<StudentRewardsPage> createState() => _StudentRewardsPageState();
}

class _StudentRewardsPageState extends State<StudentRewardsPage>
    with TickerProviderStateMixin {
  late TabController _tabController;
  final Color primaryColor = const Color(0xff425c75);
  final Color goldColor = const Color(0xffD4AF37);

  late AnimationController _bgController;
  late Animation<double> _bgAnimation;
  String _activeCycleId = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);

    _bgAnimation = Tween<double>(begin: -10, end: 20).animate(
      CurvedAnimation(parent: _bgController, curve: Curves.easeInOutSine),
    );

    _fetchActiveCycle();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _bgController.dispose();
    super.dispose();
  }

  // 🎯 جلب ID الدورة الفعالة حالياً مباشرة من السيرفر لمنع الكاش
  Future<String> _fetchActiveCycle() async {
    try {
      var activeSnap = await FirebaseFirestore.instance
          .collection('cycles')
          .where('isActive', isEqualTo: true)
          .limit(1)
          .get(const GetOptions(source: Source.server));

      if (activeSnap.docs.isNotEmpty) {
        if (mounted) setState(() => _activeCycleId = activeSnap.docs.first.id);
        return activeSnap.docs.first.id;
      }

      var activeSnapAlt = await FirebaseFirestore.instance
          .collection('cycles')
          .where('active', isEqualTo: true)
          .limit(1)
          .get(const GetOptions(source: Source.server));

      if (activeSnapAlt.docs.isNotEmpty) {
        if (mounted) {
          setState(() => _activeCycleId = activeSnapAlt.docs.first.id);
        }
        return activeSnapAlt.docs.first.id;
      }

      var currentSnap = await FirebaseFirestore.instance
          .collection('cycles')
          .where('isCurrent', isEqualTo: true)
          .limit(1)
          .get(const GetOptions(source: Source.server));

      if (currentSnap.docs.isNotEmpty) {
        if (mounted) {
          setState(() => _activeCycleId = currentSnap.docs.first.id);
        }
        return currentSnap.docs.first.id;
      }
    } catch (e) {
      debugPrint("خطأ في تحديد الدورة الفعالة: $e");
    }
    return '';
  }

  // 🔔 صوت طنة واهتزاز احتفالي عند شحن النقاط
  Future<void> _playRewardChime() async {
    try {
      await HapticFeedback.heavyImpact();
      await SystemSound.play(SystemSoundType.click);
      await Future.delayed(const Duration(milliseconds: 110));
      await HapticFeedback.mediumImpact();
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {}
  }

  // 🔮 المحرك السحري لإشعار السائل الزجاجي من الأعلى
  void _showTopPremiumToast({
    required String message,
    required IconData icon,
    required Color statusColor,
    required bool isDark,
  }) {
    final overlay = Overlay.of(context);
    late OverlayEntry overlayEntry;

    overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).padding.top + 15,
        left: 20,
        right: 20,
        child: Material(
          color: Colors.transparent,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: -100.0, end: 0.0),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutBack,
            builder: (context, value, child) {
              return Transform.translate(
                offset: Offset(0, value),
                child: Opacity(
                  opacity: ((value + 100) / 100).clamp(0.0, 1.0),
                  child: child,
                ),
              );
            },
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xff1e293b).withOpacity(0.85)
                          : Colors.white.withOpacity(0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: statusColor.withOpacity(0.45), width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(isDark ? 0.3 : 0.06),
                          blurRadius: 15,
                          offset: const Offset(0, 8),
                        )
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: statusColor.withOpacity(0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, color: statusColor, size: 22),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            message,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: isDark ? Colors.white : primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(overlayEntry);
    Future.delayed(const Duration(seconds: 3), () {
      if (overlayEntry.mounted) overlayEntry.remove();
    });
  }

  // 📷 فتح ماسح QR لمرة واحدة وإضافة النقاط فوراً
  void _openQrVoucherScanner(
    BuildContext context,
    DocumentReference studentRef,
    Map<String, dynamic> studentData,
    bool isDark,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _QrVoucherScannerSheet(
        primaryColor: primaryColor,
        goldColor: goldColor,
        isDark: isDark,
        onCodeScanned: (rawCode) async {
          Navigator.pop(sheetCtx);
          await _redeemQrVoucherCode(
            rawCode: rawCode,
            studentRef: studentRef,
            studentData: studentData,
            isDark: isDark,
          );
        },
      ),
    );
  }

  // 🔒 معالجة واستهلاك كود الـ QR لمرة واحدة عبر Firestore Transaction
  Future<void> _redeemQrVoucherCode({
    required String rawCode,
    required DocumentReference studentRef,
    required Map<String, dynamic> studentData,
    required bool isDark,
  }) async {
    final String code = rawCode.trim().toUpperCase();
    if (code.isEmpty) return;

    // مؤشر تحميل زجاجي
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xff1e293b) : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: goldColor.withOpacity(0.5)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: goldColor),
              const SizedBox(height: 14),
              Text(
                "جاري التحقق من البطاقة...",
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: isDark ? Colors.white : primaryColor,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final String cycleId =
          _activeCycleId.isNotEmpty ? _activeCycleId : await _fetchActiveCycle();
      final String studentName = studentData['name']?.toString() ?? 'طالب';
      final DocumentReference voucherRef =
          FirebaseFirestore.instance.collection('qr_vouchers').doc(code);

      int addedPoints = 0;
      String reason = 'بطاقة نقاط QR ⚡';
      bool isMystery = false;
      String createdByAdminId = '';

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final DocumentSnapshot voucherSnap = await transaction.get(voucherRef);

        if (!voucherSnap.exists || voucherSnap.data() == null) {
          throw Exception('INVALID_CODE');
        }

        final Map<String, dynamic> vData =
            voucherSnap.data() as Map<String, dynamic>;

        if (vData['isUsed'] == true) {
          throw Exception('ALREADY_USED');
        }

        createdByAdminId = vData['createdBy']?.toString().trim() ?? '';
        isMystery = vData['isMystery'] == true;

        if (isMystery) {
          final int minPts = (vData['minPoints'] ?? 5).toInt();
          final int maxPts = (vData['maxPoints'] ?? 50).toInt();
          final int safeMin = minPts > 0 ? minPts : 1;
          final int safeMax = maxPts >= safeMin ? maxPts : safeMin;
          addedPoints =
              safeMin + Random.secure().nextInt(safeMax - safeMin + 1);
        } else {
          addedPoints = (vData['points'] ?? 0).toInt();
        }

        if (addedPoints <= 0) {
          throw Exception('INVALID_POINTS');
        }

        reason = (vData['reason']?.toString().trim().isNotEmpty == true)
            ? vData['reason'].toString().trim()
            : 'بطاقة نقاط QR ⚡';

        final DocumentSnapshot freshStudentSnap =
            await transaction.get(studentRef);
        final int currentPts =
            ((freshStudentSnap.data() as Map<String, dynamic>?)?['points'] ??
                    0)
                .toInt();

        // 1. قفل البطاقة للأبد وتثبيت النقاط العشوائية واسم الطالب
        transaction.update(voucherRef, {
          'isUsed': true,
          'points': addedPoints,
          'usedByStudentId': studentRef.id,
          'usedByStudentName': studentName,
          'usedAt': FieldValue.serverTimestamp(),
        });

        // 2. إضافة النقاط لرصيد الطالب
        transaction.update(studentRef, {
          'points': currentPts + addedPoints,
        });

        // 3. تسجيل العملية في سجل نقاط الطالب
        final DocumentReference historyRef =
            FirebaseFirestore.instance.collection('points_history').doc();
        transaction.set(historyRef, {
          'studentId': studentRef.id,
          'pointsAdded': addedPoints,
          'reason': '$reason (بطاقة QR 🎟️)',
          'voucherCode': code,
          'cycleId': cycleId,
          'timestamp': FieldValue.serverTimestamp(),
        });
      });

      if (mounted) Navigator.pop(context); // إغلاق مؤشر التحميل

      // 📲 إرسال إشعار فوري للمدير (منشئ البطاقة) والمشرف
      final String supervisorId =
          studentData['supervisorId']?.toString().trim() ?? '';
      final Set<String> recipients = {};
      if (createdByAdminId.isNotEmpty) recipients.add(createdByAdminId);
      if (supervisorId.isNotEmpty) recipients.add(supervisorId);

      for (final targetId in recipients) {
        NotificationService.sendAndSaveNotification(
          studentId: targetId,
          title: isMystery
              ? "🎁 كشف بطاقة مفاجأة QR!"
              : "🎟️ استخدام بطاقة نقاط QR",
          body:
              "قام الطالب $studentName بمسح بطاقة وحصل على $addedPoints نقطة ($reason).",
          type: "qr_voucher_redeemed",
          context: context,
        ).catchError((e) => debugPrint("فشل إرسال إشعار QR للمدير: $e"));
      }

      // 🔔 صوت الطنة + الاهتزاز
      await _playRewardChime();

      if (!mounted) return;
      _showVoucherSuccessCelebration(
        points: addedPoints,
        reason: reason,
        isMystery: isMystery,
        isDark: isDark,
      );
    } catch (e) {
      if (mounted) Navigator.pop(context); // إغلاق مؤشر التحميل

      String errMsg = 'تعذر قراءة البطاقة، حاول مجدداً!';
      final String errStr = e.toString();
      if (errStr.contains('ALREADY_USED')) {
        errMsg = 'عذراً! هذه البطاقة تم استخدامها مسبقاً ولم تعد صالحة ❌';
      } else if (errStr.contains('INVALID_CODE')) {
        errMsg = 'رمز البطاقة غير صحيح أو غير مسجل في النظام ⚠️';
      }

      HapticFeedback.vibrate();
      _showTopPremiumToast(
        message: errMsg,
        icon: Icons.block_rounded,
        statusColor: Colors.redAccent,
        isDark: isDark,
      );
    }
  }

  // 🎉 نافذة احتفال زجاجية عند إضافة النقاط من الكود
  void _showVoucherSuccessCelebration({
    required int points,
    required String reason,
    required bool isMystery,
    required bool isDark,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 26),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xff1e293b).withOpacity(0.94)
                    : Colors.white.withOpacity(0.94),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: goldColor, width: 1.8),
                boxShadow: [
                  BoxShadow(
                    color: goldColor.withOpacity(0.28),
                    blurRadius: 25,
                    spreadRadius: 2,
                  )
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.4, end: 1.0),
                    duration: const Duration(milliseconds: 550),
                    curve: Curves.elasticOut,
                    builder: (context, scale, child) {
                      return Transform.scale(scale: scale, child: child);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [goldColor, goldColor.withOpacity(0.7)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: goldColor.withOpacity(0.45),
                            blurRadius: 16,
                          )
                        ],
                      ),
                      child: Icon(
                        isMystery
                            ? Icons.card_giftcard_rounded
                            : Icons.stars_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isMystery
                        ? '🎁 مفاجأة رائعة! مبروك يا بطل'
                        : '🎉 تم شحن النقاط بنجاح!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: isDark ? Colors.white : primaryColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 8),
                    decoration: BoxDecoration(
                      color: goldColor.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: goldColor.withOpacity(0.5)),
                    ),
                    child: Text(
                      '+$points نقطة 💎',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: goldColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    reason,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white70 : Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: goldColor,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text(
                        'الحمد لله 🌟',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // 🪙 دالة استبدال المكافأة مع حفظ cycleId الفعال
  void _claimReward(
    BuildContext context,
    Map<String, dynamic> rewardData,
    String rewardId,
    int currentPoints,
    DocumentReference studentRef,
  ) async {
    int rewardCost = (rewardData['pointsRequired'] ?? 0).toInt();
    String rewardName = rewardData['name'] ?? 'جائزة مجهولة';
    String supervisorId = widget.studentDoc['supervisorId'] ?? '';
    String studentName = widget.studentDoc['name'] ?? 'طالب';
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    if (currentPoints < rewardCost) {
      int needed = rewardCost - currentPoints;
      _showTopPremiumToast(
        message: 'عذراً! يتبقى لك $needed نقطة للحصول على [$rewardName] 🌟',
        icon: Icons.warning_amber_rounded,
        statusColor: Colors.orangeAccent,
        isDark: isDark,
      );
      return;
    }

    bool confirm = await showDialog<bool>(
          context: context,
          builder: (context) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xff1e293b).withOpacity(0.92)
                        : Colors.white.withOpacity(0.92),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                        color: goldColor.withOpacity(0.45), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.18),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      )
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: goldColor.withOpacity(0.15),
                          border:
                              Border.all(color: goldColor.withOpacity(0.45)),
                        ),
                        child: Icon(Icons.card_giftcard_rounded,
                            color: goldColor, size: 32),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'تأكيد استبدال الجائزة 🎁',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          color: isDark ? Colors.white : primaryColor,
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'هل أنت متأكد من رغبتك في استبدال $rewardCost نقطة مقابل [$rewardName]؟ سيتم خصم النقاط فوراً وإبلاغ الإدارة.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          color: isDark ? Colors.white70 : Colors.black87,
                          fontSize: 13,
                          height: 1.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: Text(
                                'إلغاء',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white54
                                      : Colors.grey.shade600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: goldColor,
                                elevation: 0,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text(
                                'تأكيد الاستبدال',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  color: Colors.black,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ) ??
        false;

    if (!confirm) return;

    try {
      String cycleId =
          _activeCycleId.isNotEmpty ? _activeCycleId : await _fetchActiveCycle();

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        DocumentSnapshot freshStudentSnap = await transaction.get(studentRef);
        int freshPoints =
            (freshStudentSnap.data() as Map<String, dynamic>)['points'] ?? 0;

        if (freshPoints < rewardCost) return;

        transaction.update(studentRef, {'points': freshPoints - rewardCost});

        DocumentReference requestRef =
            FirebaseFirestore.instance.collection('reward_requests').doc();
        transaction.set(requestRef, {
          'requestId': requestRef.id,
          'studentName': widget.studentDoc['name'] ?? 'طالب',
          'studentSerial': widget.studentDoc['serial']?.toString() ?? '---',
          'studentId': widget.studentDoc.id,
          'rewardId': rewardId,
          'rewardTitle': rewardName,
          'cost': rewardCost,
          'status': 'pending',
          'cycleId': cycleId,
          'createdAt': FieldValue.serverTimestamp(),
        });

        DocumentReference historyRef =
            FirebaseFirestore.instance.collection('points_history').doc();

        transaction.set(historyRef, {
          'studentId': widget.studentDoc.id,
          'pointsAdded': -rewardCost,
          'reason': 'استبدال جائزة: $rewardName 🎁',
          'cycleId': cycleId,
          'timestamp': FieldValue.serverTimestamp(),
        });
      });

      if (supervisorId.isNotEmpty) {
        NotificationService.sendAndSaveNotification(
          studentId: supervisorId,
          title: "🎁 طلب استبدال نقاط جديد",
          body:
              "قام الطالب $studentName باستبدال $rewardCost نقطة مقابل [$rewardName] بانتظار التسليم.",
          type: "reward_request_pending",
          context: context,
        ).catchError((error) {
          debugPrint("فشل إرسال إشعار المكافأة للمشرف: $error");
        });
      }

      _showTopPremiumToast(
        message:
            '🎉 تم إرسال طلبك بنجاح! متبقي لديك ${currentPoints - rewardCost} نقطة.',
        icon: Icons.check_circle_rounded,
        statusColor: Colors.green.shade600,
        isDark: isDark,
      );
    } catch (e) {
      _showTopPremiumToast(
        message: 'حدث خطأ أثناء المعالجة: $e',
        icon: Icons.error_outline_rounded,
        statusColor: Colors.redAccent,
        isDark: isDark,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('students')
          .doc(widget.studentDoc.id)
          .snapshots(),
      builder: (context, snapshot) {
        final Map<String, dynamic> data =
            snapshot.hasData && snapshot.data!.data() != null
                ? snapshot.data!.data() as Map<String, dynamic>
                : widget.studentDoc.data() as Map<String, dynamic>;

        final DocumentReference studentRef =
            snapshot.data?.reference ?? widget.studentDoc.reference;

        int userPoints = (data['points'] ?? 0).toInt();

        return Scaffold(
          backgroundColor:
              isDarkMode ? const Color(0xff121212) : const Color(0xfff1f5f9),
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            elevation: 0,
            backgroundColor: Colors.transparent,
            title: Text(
              'لوحة الجوائز والمكافآت 🏆',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
                color: isDarkMode ? Colors.white : primaryColor,
                fontSize: 16,
              ),
            ),
            centerTitle: true,
            leading: IconButton(
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: isDarkMode ? Colors.white : primaryColor,
                size: 18,
              ),
              onPressed: () => Navigator.pop(context),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: IconButton(
                  tooltip: 'امسح بطاقة نقاط QR',
                  icon: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: goldColor.withOpacity(0.2),
                      shape: BoxShape.circle,
                      border: Border.all(color: goldColor.withOpacity(0.6)),
                    ),
                    child: Icon(
                      Icons.qr_code_scanner_rounded,
                      color: isDarkMode ? goldColor : primaryColor,
                      size: 19,
                    ),
                  ),
                  onPressed: () => _openQrVoucherScanner(
                      context, studentRef, data, isDarkMode),
                ),
              ),
            ],
          ),
          body: Stack(
            children: [
              // 🌊 1. نفس تدرج الخلفية الموحد لبقية صفحات التطبيق
              Container(
                width: double.infinity,
                height: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDarkMode
                        ? [
                            const Color(0xff0f172a),
                            const Color(0xff1e293b),
                            const Color(0xff0f172a),
                          ]
                        : [
                            const Color(0xffe2e8f0),
                            const Color(0xffcfdef3),
                            const Color(0xffe0eafc),
                          ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),

              // 🔮 2. نفس الدوائر الملوّنة المتحركة في الخلفية ليتفاعل معها الزجاج البلوري
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _bgAnimation,
                  builder: (context, child) {
                    return Stack(
                      children: [
                        Positioned(
                          top: -20 + _bgAnimation.value,
                          left: -50 - (_bgAnimation.value / 2),
                          child: Container(
                            width: 250,
                            height: 250,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDarkMode
                                  ? goldColor.withOpacity(0.10)
                                  : goldColor.withOpacity(0.18),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 230 + (_bgAnimation.value / 2),
                          left: -80,
                          child: Container(
                            width: 190,
                            height: 190,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDarkMode
                                  ? primaryColor.withOpacity(0.18)
                                  : primaryColor.withOpacity(0.14),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 100 - _bgAnimation.value,
                          right: -60 + _bgAnimation.value,
                          child: Container(
                            width: 300,
                            height: 300,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDarkMode
                                  ? primaryColor.withOpacity(0.18)
                                  : primaryColor.withOpacity(0.22),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),

              // 🧊 3. محتوى الصفحة مع بطاقات Liquid Glass الحقيقية
              SafeArea(
                child: Column(
                  children: [
                    const SizedBox(height: 8),

                    // بطاقة الرصيد الزجاجية الفاخرة + زر مسح بطاقة QR
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _buildLiquidGlassContainer(
                        isDarkMode: isDarkMode,
                        padding: const EdgeInsets.all(18),
                        customColor: isDarkMode
                            ? goldColor.withOpacity(0.08)
                            : Colors.white.withOpacity(0.45),
                        customBorderColor:
                            goldColor.withOpacity(isDarkMode ? 0.45 : 0.6),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(13),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        goldColor,
                                        goldColor.withOpacity(0.7),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: goldColor.withOpacity(0.38),
                                        blurRadius: 12,
                                        spreadRadius: 1,
                                      )
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.workspace_premium_rounded,
                                    color: Colors.white,
                                    size: 28,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'رصيدك المتاح للاستبدال',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          color: isDarkMode
                                              ? Colors.white70
                                              : primaryColor.withOpacity(0.8),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        data['name'] ?? 'اسم الطالب',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          color: isDarkMode
                                              ? Colors.white
                                              : primaryColor,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    TweenAnimationBuilder<double>(
                                      tween: Tween<double>(
                                          begin: 0, end: userPoints.toDouble()),
                                      duration:
                                          const Duration(milliseconds: 900),
                                      curve: Curves.easeOutBack,
                                      builder: (context, val, _) {
                                        return Text(
                                          val.toStringAsFixed(0),
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            color: goldColor,
                                            fontSize: 34,
                                            height: 1.0,
                                            fontWeight: FontWeight.w900,
                                            shadows: [
                                              Shadow(
                                                color:
                                                    goldColor.withOpacity(0.35),
                                                blurRadius: 10,
                                              )
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'نقطة',
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        color: goldColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              height: 40,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: goldColor,
                                  foregroundColor: Colors.black,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(
                                    Icons.qr_code_scanner_rounded,
                                    size: 19),
                                label: const Text(
                                  'امسح بطاقة نقاط QR لإضافة رصيدك 📷',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12.5,
                                  ),
                                ),
                                onPressed: () => _openQrVoucherScanner(
                                    context, studentRef, data, isDarkMode),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // شريط التبويبات الكبسولي الزجاجي
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _buildLiquidGlassContainer(
                        isDarkMode: isDarkMode,
                        padding: const EdgeInsets.all(4),
                        borderRadius: 20,
                        child: SizedBox(
                          height: 44,
                          child: TabBar(
                            controller: _tabController,
                            dividerColor: Colors.transparent,
                            indicatorSize: TabBarIndicatorSize.tab,
                            indicator: BoxDecoration(
                              gradient: LinearGradient(
                                colors: isDarkMode
                                    ? [goldColor, goldColor.withOpacity(0.8)]
                                    : [
                                        primaryColor,
                                        primaryColor.withOpacity(0.85),
                                      ],
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: (isDarkMode ? goldColor : primaryColor)
                                      .withOpacity(0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                )
                              ],
                            ),
                            labelColor:
                                isDarkMode ? Colors.black : Colors.white,
                            unselectedLabelColor: isDarkMode
                                ? Colors.white70
                                : primaryColor.withOpacity(0.75),
                            labelStyle: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                            tabs: const [
                              Tab(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.shopping_bag_rounded, size: 17),
                                    SizedBox(width: 6),
                                    Text('متجر الهدايا 🎁'),
                                  ],
                                ),
                              ),
                              Tab(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.history_edu_rounded, size: 17),
                                    SizedBox(width: 6),
                                    Text('سجل نقاطي 📊'),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    // محتوى التبويبات
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        physics: const BouncingScrollPhysics(),
                        children: [
                          _buildRewardsStoreTab(
                            isDarkMode,
                            userPoints,
                            studentRef,
                          ),
                          _buildPointsHistoryTab(isDarkMode),
                        ],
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

  Widget _buildRewardsStoreTab(
    bool isDarkMode,
    int currentPoints,
    DocumentReference studentRef,
  ) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('rewards').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(
            child: CircularProgressIndicator(
              color: isDarkMode ? goldColor : primaryColor,
            ),
          );
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildLiquidGlassContainer(
                  isDarkMode: isDarkMode,
                  padding: const EdgeInsets.all(18),
                  child: Icon(
                    Icons.card_giftcard_rounded,
                    size: 48,
                    color: isDarkMode ? Colors.white38 : Colors.grey.shade400,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'لا توجد جوائز متاحة بالمتجر حالياً 🗓️',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    color: isDarkMode
                        ? Colors.white60
                        : primaryColor.withOpacity(0.8),
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        }

        var rewards = snapshot.data!.docs;

        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 26),
          physics: const BouncingScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 215,
            mainAxisExtent: 230,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
          ),
          itemCount: rewards.length,
          itemBuilder: (context, index) {
            var reward = rewards[index].data() as Map<String, dynamic>;
            int cost = (reward['pointsRequired'] ?? 0).toInt();
            bool isAvailable = currentPoints >= cost;
            String imgUrl = reward['imageUrl']?.toString() ?? '';
            double progress =
                cost > 0 ? (currentPoints / cost).clamp(0.0, 1.0) : 1.0;

            return _buildLiquidGlassContainer(
              isDarkMode: isDarkMode,
              padding: EdgeInsets.zero,
              blurSigma: 8,
              customColor: isAvailable
                  ? (isDarkMode
                      ? Colors.white.withOpacity(0.07)
                      : Colors.white.withOpacity(0.45))
                  : (isDarkMode
                      ? Colors.white.withOpacity(0.03)
                      : Colors.white.withOpacity(0.28)),
              customBorderColor: isAvailable
                  ? goldColor.withOpacity(0.55)
                  : (isDarkMode
                      ? Colors.white.withOpacity(0.12)
                      : Colors.white.withOpacity(0.75)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                (isAvailable ? goldColor : primaryColor)
                                    .withOpacity(0.16),
                                (isAvailable ? goldColor : primaryColor)
                                    .withOpacity(0.02),
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(24),
                            ),
                          ),
                          child: imgUrl.isNotEmpty
                              ? ClipRRect(
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(24),
                                  ),
                                  child: CachedNetworkImage(
                                    imageUrl: imgUrl,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                    placeholder: (c, u) => Center(
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: goldColor,
                                        ),
                                      ),
                                    ),
                                    errorWidget: (c, u, e) => Center(
                                      child: Icon(
                                        Icons.card_giftcard_rounded,
                                        color: isAvailable
                                            ? goldColor
                                            : Colors.grey.shade500,
                                        size: 36,
                                      ),
                                    ),
                                  ),
                                )
                              : Center(
                                  child: Icon(
                                    Icons.card_giftcard_rounded,
                                    color: isAvailable
                                        ? goldColor
                                        : Colors.grey.shade500,
                                    size: 36,
                                  ),
                                ),
                        ),

                        // شارة السعر العائمة
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: isDarkMode
                                  ? const Color(0xff0f172a).withOpacity(0.78)
                                  : Colors.white.withOpacity(0.85),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: goldColor.withOpacity(0.55),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.stars_rounded,
                                    color: goldColor, size: 12),
                                const SizedBox(width: 3),
                                Text(
                                  '$cost ن',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color:
                                        isDarkMode ? goldColor : primaryColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(11, 9, 11, 11),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          reward['name'] ?? 'جائزة متميزة',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: isDarkMode ? Colors.white : primaryColor,
                          ),
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 4,
                            backgroundColor: isDarkMode
                                ? Colors.white12
                                : Colors.black.withOpacity(0.06),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              isAvailable ? Colors.green.shade500 : goldColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 32,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(11),
                              onTap: () => _claimReward(
                                context,
                                reward,
                                rewards[index].id,
                                currentPoints,
                                studentRef,
                              ),
                              child: Ink(
                                decoration: BoxDecoration(
                                  gradient: isAvailable
                                      ? LinearGradient(
                                          colors: [
                                            goldColor,
                                            goldColor.withOpacity(0.8),
                                          ],
                                        )
                                      : LinearGradient(
                                          colors: [
                                            Colors.grey.withOpacity(0.28),
                                            Colors.grey.withOpacity(0.18),
                                          ],
                                        ),
                                  borderRadius: BorderRadius.circular(11),
                                  boxShadow: isAvailable
                                      ? [
                                          BoxShadow(
                                            color: goldColor.withOpacity(0.2),
                                            blurRadius: 6,
                                          )
                                        ]
                                      : null,
                                ),
                                child: Center(
                                  child: Text(
                                    isAvailable
                                        ? 'استبدل الآن 🎁'
                                        : 'متبقي ${cost - currentPoints} ن',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: isAvailable
                                          ? Colors.black
                                          : (isDarkMode
                                              ? Colors.white60
                                              : Colors.grey.shade700),
                                    ),
                                  ),
                                ),
                              ),
                            ),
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
      },
    );
  }

  Widget _buildPointsHistoryTab(bool isDarkMode) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('points_history')
          .where('studentId', isEqualTo: widget.studentDoc.id)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(
            child: CircularProgressIndicator(
              color: isDarkMode ? goldColor : primaryColor,
            ),
          );
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildLiquidGlassContainer(
                  isDarkMode: isDarkMode,
                  padding: const EdgeInsets.all(18),
                  child: Icon(
                    Icons.history_toggle_off_rounded,
                    size: 48,
                    color: isDarkMode ? Colors.white38 : Colors.grey.shade400,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'سجل النقاط فارغ، لا توجد عمليات حالياً 📋',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    color: isDarkMode
                        ? Colors.white60
                        : primaryColor.withOpacity(0.8),
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        }

        // 🎯 فلترة التكليفات لتشمل فقط الدورة الفعالة
        var historyDocs = snapshot.data!.docs.where((doc) {
          var log = doc.data() as Map<String, dynamic>;
          String docCycleId = log['cycleId']?.toString().trim() ?? '';
          if (_activeCycleId.isNotEmpty && docCycleId.isNotEmpty) {
            return docCycleId == _activeCycleId;
          }
          return true;
        }).toList();

        historyDocs.sort((a, b) {
          var tA =
              (a.data() as Map<String, dynamic>)['timestamp'] as Timestamp?;
          var tB =
              (b.data() as Map<String, dynamic>)['timestamp'] as Timestamp?;
          if (tA == null && tB == null) return 0;
          if (tA == null) return 1;
          if (tB == null) return -1;
          return tB.compareTo(tA);
        });

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 26),
          physics: const BouncingScrollPhysics(),
          itemCount: historyDocs.length,
          itemBuilder: (context, index) {
            var log = historyDocs[index].data() as Map<String, dynamic>;
            int amount = (log['pointsAdded'] ?? 0).toInt();
            bool isAddition = amount > 0;
            Color statusColor =
                isAddition ? Colors.greenAccent.shade400 : Colors.redAccent;

            Timestamp? ts = log['timestamp'] as Timestamp?;
            String dateStr = ts != null
                ? "${ts.toDate().day}/${ts.toDate().month}/${ts.toDate().year}"
                : '';

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              child: _buildLiquidGlassContainer(
                isDarkMode: isDarkMode,
                blurSigma: 8,
                padding: const EdgeInsets.all(14),
                customColor: isAddition
                    ? (isDarkMode
                        ? Colors.green.withOpacity(0.05)
                        : Colors.white.withOpacity(0.42))
                    : (isDarkMode
                        ? Colors.red.withOpacity(0.05)
                        : Colors.white.withOpacity(0.42)),
                customBorderColor: statusColor.withOpacity(0.32),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isAddition
                            ? Icons.add_circle_outline_rounded
                            : Icons.remove_circle_outline_rounded,
                        color: statusColor,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            log['reason'] ?? 'عملية غير مسماة',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: isDarkMode ? Colors.white : primaryColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Text(
                                isAddition
                                    ? 'مكافأة تميز من الإدارة 🎉'
                                    : 'استبدل مكافأة من المتجر',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 10.5,
                                  color: isDarkMode
                                      ? Colors.white60
                                      : Colors.grey.shade700,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (dateStr.isNotEmpty) ...[
                                Text(
                                  '  •  $dateStr',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 10,
                                    color: isDarkMode
                                        ? Colors.white38
                                        : Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: statusColor.withOpacity(0.35)),
                      ),
                      child: Text(
                        isAddition ? '+$amount' : '$amount',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: isAddition
                              ? (isDarkMode
                                  ? Colors.greenAccent.shade400
                                  : Colors.green.shade700)
                              : Colors.redAccent,
                        ),
                      ),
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

  Widget _buildLiquidGlassContainer({
    required bool isDarkMode,
    required Widget child,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
    Color? customColor,
    Color? customBorderColor,
    double borderRadius = 24,
    double blurSigma = 12,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: customColor ??
                (isDarkMode
                    ? Colors.white.withOpacity(0.06)
                    : Colors.white.withOpacity(0.42)),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: customBorderColor ??
                  (isDarkMode
                      ? Colors.white.withOpacity(0.12)
                      : Colors.white.withOpacity(0.65)),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDarkMode ? 0.2 : 0.03),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

// =========================================================================
// 📷 نافذة كاميرا مسح بطاقة النقاط (QR Scanner)
// =========================================================================
class _QrVoucherScannerSheet extends StatefulWidget {
  final Color primaryColor;
  final Color goldColor;
  final bool isDark;
  final Future<void> Function(String code) onCodeScanned;

  const _QrVoucherScannerSheet({
    required this.primaryColor,
    required this.goldColor,
    required this.isDark,
    required this.onCodeScanned,
  });

  @override
  State<_QrVoucherScannerSheet> createState() => _QrVoucherScannerSheetState();
}

class _QrVoucherScannerSheetState extends State<_QrVoucherScannerSheet> {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _hasDetected = false;
  bool _torchOn = false;

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.72,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: widget.isDark
                ? const Color(0xff0f172a).withOpacity(0.95)
                : Colors.white.withOpacity(0.95),
            border: Border(
              top: BorderSide(
                color: widget.goldColor.withOpacity(0.55),
                width: 1.8,
              ),
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: Icon(
                      _torchOn
                          ? Icons.flash_on_rounded
                          : Icons.flash_off_rounded,
                      color: widget.goldColor,
                    ),
                    onPressed: () {
                      _scannerController.toggleTorch();
                      setState(() => _torchOn = !_torchOn);
                    },
                  ),
                  Text(
                    'وجّه الكاميرا نحو بطاقة النقاط 📷',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      color:
                          widget.isDark ? Colors.white : widget.primaryColor,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.grey),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      MobileScanner(
                        controller: _scannerController,
                        onDetect: (capture) {
                          if (_hasDetected) return;
                          for (final barcode in capture.barcodes) {
                            final String? raw = barcode.rawValue;
                            if (raw != null && raw.trim().isNotEmpty) {
                              _hasDetected = true;
                              _scannerController.stop();
                              widget.onCodeScanned(raw);
                              break;
                            }
                          }
                        },
                      ),
                      // إطار توجيه ذهبي أنيق في المنتصف
                      Container(
                        width: 230,
                        height: 230,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: widget.goldColor,
                            width: 3,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: widget.goldColor.withOpacity(0.25),
                              blurRadius: 20,
                            )
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'كل بطاقة صالحة للاستخدام مرة واحدة فقط ✨',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: widget.isDark ? Colors.white70 : Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}