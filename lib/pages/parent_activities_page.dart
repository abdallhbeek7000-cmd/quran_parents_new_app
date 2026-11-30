import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../services/theme_provider.dart';
import '../services/notification_service.dart';

class ParentActivitiesPage extends StatefulWidget {
  final String studentId;
  final String studentName;
  final String? highlightedActivityId;

  const ParentActivitiesPage({
    super.key,
    required this.studentId,
    required this.studentName,
    this.highlightedActivityId,
  });

  @override
  State<ParentActivitiesPage> createState() => _ParentActivitiesPageState();
}

class _ParentActivitiesPageState extends State<ParentActivitiesPage> {
  final Color primaryColor = const Color(0xff425c75);
  final Color accentGold = const Color(0xffd4af37);
  String _activeCycleId = '';
  String _selectedFilter = 'all'; // all | active | expired

  @override
  void initState() {
    super.initState();
    _fetchActiveCycleId();
  }

  Future<String> _fetchActiveCycleId() async {
    try {
      var cyclesSnap =
          await FirebaseFirestore.instance.collection('cycles').get();

      if (cyclesSnap.docs.isNotEmpty) {
        for (var doc in cyclesSnap.docs) {
          var data = doc.data();
          bool isActive = data['active'] == true ||
              data['isActive'] == true ||
              data['isCurrent'] == true ||
              data['status'] == 'active' ||
              data['isClosed'] == false;
          if (isActive) {
            if (mounted) setState(() => _activeCycleId = doc.id);
            return doc.id;
          }
        }
      }
    } catch (e) {
      debugPrint("خطأ في جلب الدورة الفعالة للأنشطة: $e");
    }
    return '';
  }

  void _showImageZoom(BuildContext context, String imageUrl) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black.withOpacity(0.88),
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: CachedNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    required String keyValue,
    required String label,
    required IconData icon,
    required int count,
    required bool isDark,
  }) {
    final bool isSelected = _selectedFilter == keyValue;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedFilter = keyValue),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    colors: [primaryColor, const Color(0xff2c3f52)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  )
                : null,
            color: isSelected
                ? null
                : (isDark
                    ? Colors.white.withOpacity(0.06)
                    : Colors.white.withOpacity(0.55)),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected
                  ? accentGold
                  : (isDark
                      ? Colors.white.withOpacity(0.14)
                      : Colors.white.withOpacity(0.85)),
              width: 1.2,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: primaryColor.withOpacity(0.28),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: isSelected
                    ? accentGold
                    : (isDark ? Colors.white70 : primaryColor),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  "$label ($count)",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isSelected
                        ? Colors.white
                        : (isDark ? Colors.white70 : primaryColor),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Provider.of<ThemeProvider>(context).isDarkMode;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('activities')
              .orderBy('createdAt', descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Center(
                child: CircularProgressIndicator(
                  color: isDark ? accentGold : primaryColor,
                ),
              );
            }

            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
              return _buildEmptyState(
                icon: Icons.directions_bus_filled_rounded,
                title: "لا توجد رحلات أو أنشطة مضافة حالياً 🎈",
                subtitle: "ستصلك إشعارات فورية فور الإعلان عن أي رحلة أو نشاط",
                isDark: isDark,
              );
            }

            // 🎯 تصفية الأنشطة حسب الدورة الفعالة وحسب الفئة المستهدفة للطالب
            final studentDocs = snapshot.data!.docs.where((doc) {
              var data = doc.data() as Map<String, dynamic>;

              String docCycleId = data['cycleId']?.toString().trim() ?? '';
              if (_activeCycleId.isNotEmpty &&
                  docCycleId.isNotEmpty &&
                  docCycleId != _activeCycleId) {
                return false;
              }

              String targetType = data['targetType'] ?? 'all';
              if (targetType == 'all') return true;

              List<dynamic> targetIds =
                  List.from(data['targetStudentIds'] ?? []);
              return targetIds.contains(widget.studentId);
            }).toList();

            if (studentDocs.isEmpty) {
              return _buildEmptyState(
                icon: Icons.mark_email_read_outlined,
                title: "لا توجد دعوات نشاط خاصة بالطالب حالياً 📭",
                subtitle: "جميع الدعوات الخاصة بالطالب ستظهر هنا فور إرسالها",
                isDark: isDark,
              );
            }

            final int allCount = studentDocs.length;
            int activeCount = 0;
            int expiredCount = 0;

            for (final doc in studentDocs) {
              final d = doc.data() as Map<String, dynamic>;
              final DateTime? dl = d['deadlineTimestamp'] != null
                  ? (d['deadlineTimestamp'] as Timestamp).toDate()
                  : null;
              if (dl != null && DateTime.now().isAfter(dl)) {
                expiredCount++;
              } else {
                activeCount++;
              }
            }

            final filteredDocs = studentDocs.where((doc) {
              if (_selectedFilter == 'all') return true;
              final d = doc.data() as Map<String, dynamic>;
              final DateTime? dl = d['deadlineTimestamp'] != null
                  ? (d['deadlineTimestamp'] as Timestamp).toDate()
                  : null;
              final bool expired = dl != null && DateTime.now().isAfter(dl);
              return _selectedFilter == 'expired' ? expired : !expired;
            }).toList();

            return Column(
              children: [
                // ✨ شريط الفلترة الزجاجي العلوي (Liquid Glass Filter Bar)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withOpacity(0.05)
                              : Colors.white.withOpacity(0.42),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: accentGold.withOpacity(isDark ? 0.3 : 0.45),
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          children: [
                            _buildFilterChip(
                              keyValue: 'all',
                              label: 'الكل',
                              icon: Icons.grid_view_rounded,
                              count: allCount,
                              isDark: isDark,
                            ),
                            const SizedBox(width: 6),
                            _buildFilterChip(
                              keyValue: 'active',
                              label: 'متاح',
                              icon: Icons.bolt_rounded,
                              count: activeCount,
                              isDark: isDark,
                            ),
                            const SizedBox(width: 6),
                            _buildFilterChip(
                              keyValue: 'expired',
                              label: 'منتهي',
                              icon: Icons.history_toggle_off_rounded,
                              count: expiredCount,
                              isDark: isDark,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                Expanded(
                  child: filteredDocs.isEmpty
                      ? _buildEmptyState(
                          icon: Icons.filter_alt_off_rounded,
                          title: "لا توجد أنشطة ضمن هذا التصنيف",
                          subtitle: "اختر (الكل) لعرض جميع الدعوات المتوفرة",
                          isDark: isDark,
                        )
                      : ListView.builder(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(18, 4, 18, 115),
                          itemCount: filteredDocs.length,
                          itemBuilder: (context, index) {
                            var data = filteredDocs[index].data()
                                as Map<String, dynamic>;
                            String activityId = filteredDocs[index].id;

                            DateTime? deadline;
                            if (data['deadlineTimestamp'] != null) {
                              deadline = (data['deadlineTimestamp'] as Timestamp)
                                  .toDate();
                            }
                            bool isExpired = deadline != null
                                ? DateTime.now().isAfter(deadline)
                                : false;
                            bool isHighlighted =
                                widget.highlightedActivityId != null &&
                                    widget.highlightedActivityId == activityId;

                            return _buildParentActivityCard(
                              context,
                              activityId,
                              data,
                              isExpired,
                              isHighlighted,
                              isDark,
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDark,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withOpacity(0.05)
                    : Colors.white.withOpacity(0.55),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: accentGold.withOpacity(0.38),
                  width: 1.3,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          primaryColor.withOpacity(0.18),
                          accentGold.withOpacity(0.22),
                        ],
                      ),
                      border: Border.all(color: accentGold.withOpacity(0.5)),
                    ),
                    child: Icon(
                      icon,
                      size: 46,
                      color: isDark ? accentGold : primaryColor,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : primaryColor,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      color: isDark ? Colors.white60 : Colors.grey.shade700,
                      fontSize: 12,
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

  Widget _buildParentActivityCard(
    BuildContext context,
    String activityId,
    Map<String, dynamic> data,
    bool isExpired,
    bool isHighlighted,
    bool isDark,
  ) {
    String title = data['title'] ?? 'نشاط ترفيهي';
    String details = data['details'] ?? '';
    String imageUrl = data['imageUrl'] ?? '';
    String eventDateTime = data['eventDateTime'] ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: isHighlighted
                ? accentGold.withOpacity(0.32)
                : (isDark
                    ? Colors.black.withOpacity(0.35)
                    : primaryColor.withOpacity(0.1)),
            blurRadius: isHighlighted ? 22 : 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: isExpired
                    ? (isDark
                        ? [
                            const Color(0xff2a151b).withOpacity(0.75),
                            const Color(0xff1e293b).withOpacity(0.75),
                          ]
                        : [
                            Colors.red.shade50.withOpacity(0.82),
                            Colors.white.withOpacity(0.75),
                          ])
                    : (isDark
                        ? [
                            Colors.white.withOpacity(0.09),
                            Colors.white.withOpacity(0.04),
                          ]
                        : [
                            Colors.white.withOpacity(0.76),
                            Colors.white.withOpacity(0.52),
                          ]),
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: isHighlighted
                    ? accentGold
                    : (isExpired
                        ? Colors.redAccent.withOpacity(0.45)
                        : (isDark
                            ? accentGold.withOpacity(0.32)
                            : Colors.white.withOpacity(0.9))),
                width: isHighlighted ? 2.0 : 1.4,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (imageUrl.isNotEmpty)
                  GestureDetector(
                    onTap: () => _showImageZoom(context, imageUrl),
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(28)),
                          child: CachedNetworkImage(
                            imageUrl: imageUrl,
                            height: 175,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => Container(
                              height: 175,
                              color: primaryColor.withOpacity(0.1),
                              child: Center(
                                child: CircularProgressIndicator(
                                    color: accentGold, strokeWidth: 2),
                              ),
                            ),
                            errorWidget: (_, __, ___) => Container(
                              height: 120,
                              color: primaryColor.withOpacity(0.1),
                              child: Icon(Icons.image_not_supported_rounded,
                                  color: primaryColor),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withOpacity(0.18),
                                  Colors.transparent,
                                  Colors.black.withOpacity(0.45),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 12,
                          left: 12,
                          child: _buildStatusBadge(isExpired),
                        ),
                        Positioned(
                          bottom: 10,
                          right: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: accentGold.withOpacity(0.5)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.zoom_in_rounded,
                                    size: 14, color: accentGold),
                                const SizedBox(width: 4),
                                const Text(
                                  "تكبير الصورة",
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 10,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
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
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: isExpired
                                    ? [
                                        Colors.redAccent.withOpacity(0.22),
                                        Colors.red.withOpacity(0.1)
                                      ]
                                    : [
                                        primaryColor,
                                        const Color(0xff2e4255),
                                      ],
                              ),
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: isExpired
                                    ? Colors.redAccent.withOpacity(0.4)
                                    : accentGold.withOpacity(0.6),
                              ),
                            ),
                            child: Icon(
                              Icons.directions_bus_filled_rounded,
                              size: 20,
                              color: isExpired ? Colors.redAccent : accentGold,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                    height: 1.3,
                                    color: isExpired
                                        ? Colors.redAccent
                                        : (isDark ? Colors.white : primaryColor),
                                  ),
                                ),
                                if (isHighlighted)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Text(
                                      "✨ دعوة نشاط جديدة",
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: accentGold,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (imageUrl.isEmpty) ...[
                            const SizedBox(width: 8),
                            _buildStatusBadge(isExpired),
                          ],
                        ],
                      ),

                      const SizedBox(height: 12),

                      // 🕒 كبسولة موعد الانطلاق الزجاجية
                      if (eventDateTime.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: isDark
                                ? accentGold.withOpacity(0.12)
                                : primaryColor.withOpacity(0.07),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: accentGold.withOpacity(0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.schedule_rounded,
                                  size: 15,
                                  color: isDark ? accentGold : primaryColor),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  "موعد الانطلاق: $eventDateTime",
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? accentGold : primaryColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.black.withOpacity(0.2)
                                : Colors.white.withOpacity(0.55),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withOpacity(0.08)
                                  : primaryColor.withOpacity(0.08),
                            ),
                          ),
                          child: Text(
                            details,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13,
                              color: isDark ? Colors.white70 : Colors.black87,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 16),

                      StreamBuilder<DocumentSnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('activities')
                            .doc(activityId)
                            .collection('responses')
                            .doc(widget.studentId)
                            .snapshots(),
                        builder: (context, resSnap) {
                          String currentStatus = 'pending';
                          if (resSnap.hasData && resSnap.data!.exists) {
                            var rData =
                                resSnap.data!.data() as Map<String, dynamic>?;
                            currentStatus = rData?['status'] ?? 'pending';
                          }

                          if (isExpired) {
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  vertical: 11, horizontal: 14),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.redAccent.withOpacity(0.14),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                    color: Colors.redAccent.withOpacity(0.35)),
                              ),
                              child: Text(
                                currentStatus == 'approved'
                                    ? "تم تسجيل موافقتك مسبقاً ✅"
                                    : (currentStatus == 'rejected'
                                        ? "تم تسجيل الاعتذار مسبقاً ❌"
                                        : "انتهت مهلة تحديد الموقف للأسف ⏳"),
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.redAccent
                                      : Colors.red.shade800,
                                  fontSize: 12.5,
                                ),
                              ),
                            );
                          }

                          return Column(
                            children: [
                              if (currentStatus != 'pending')
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 7, horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: (currentStatus == 'approved'
                                            ? Colors.green
                                            : Colors.redAccent)
                                        .withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: (currentStatus == 'approved'
                                              ? Colors.green
                                              : Colors.redAccent)
                                          .withOpacity(0.35),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        currentStatus == 'approved'
                                            ? Icons.verified_rounded
                                            : Icons.info_outline_rounded,
                                        size: 16,
                                        color: currentStatus == 'approved'
                                            ? Colors.green
                                            : Colors.redAccent,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        currentStatus == 'approved'
                                            ? "موقفك الحالي: تمت الموافقة ✅"
                                            : "موقفك الحالي: تم الاعتذار ❌",
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontWeight: FontWeight.bold,
                                          color: currentStatus == 'approved'
                                              ? Colors.green
                                              : Colors.redAccent,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      height: 46,
                                      decoration: BoxDecoration(
                                        gradient: currentStatus == 'approved'
                                            ? const LinearGradient(
                                                colors: [
                                                  Color(0xff16a34a),
                                                  Color(0xff15803d),
                                                ],
                                              )
                                            : null,
                                        color: currentStatus == 'approved'
                                            ? null
                                            : Colors.green.withOpacity(0.14),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: Colors.green.withOpacity(0.55),
                                          width: 1.2,
                                        ),
                                        boxShadow: currentStatus == 'approved'
                                            ? [
                                                BoxShadow(
                                                  color: Colors.green
                                                      .withOpacity(0.3),
                                                  blurRadius: 10,
                                                  offset: const Offset(0, 4),
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.transparent,
                                          shadowColor: Colors.transparent,
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(16)),
                                        ),
                                        onPressed: () => _confirmAction(
                                            context,
                                            activityId,
                                            title,
                                            'approved',
                                            isDark,
                                            widget.studentId,
                                            widget.studentName),
                                        icon: Icon(
                                          Icons.check_circle_rounded,
                                          color: currentStatus == 'approved'
                                              ? Colors.white
                                              : Colors.green,
                                          size: 18,
                                        ),
                                        label: Text(
                                          "موافق ✅",
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontWeight: FontWeight.bold,
                                            color: currentStatus == 'approved'
                                                ? Colors.white
                                                : Colors.green,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Container(
                                      height: 46,
                                      decoration: BoxDecoration(
                                        gradient: currentStatus == 'rejected'
                                            ? const LinearGradient(
                                                colors: [
                                                  Color(0xffef4444),
                                                  Color(0xffdc2626),
                                                ],
                                              )
                                            : null,
                                        color: currentStatus == 'rejected'
                                            ? null
                                            : Colors.redAccent
                                                .withOpacity(0.14),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: Colors.redAccent
                                              .withOpacity(0.55),
                                          width: 1.2,
                                        ),
                                        boxShadow: currentStatus == 'rejected'
                                            ? [
                                                BoxShadow(
                                                  color: Colors.redAccent
                                                      .withOpacity(0.3),
                                                  blurRadius: 10,
                                                  offset: const Offset(0, 4),
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.transparent,
                                          shadowColor: Colors.transparent,
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(16)),
                                        ),
                                        onPressed: () => _confirmAction(
                                            context,
                                            activityId,
                                            title,
                                            'rejected',
                                            isDark,
                                            widget.studentId,
                                            widget.studentName),
                                        icon: Icon(
                                          Icons.cancel_rounded,
                                          color: currentStatus == 'rejected'
                                              ? Colors.white
                                              : Colors.redAccent,
                                          size: 18,
                                        ),
                                        label: Text(
                                          "اعتذار ❌",
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontWeight: FontWeight.bold,
                                            color: currentStatus == 'rejected'
                                                ? Colors.white
                                                : Colors.redAccent,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(bool isExpired) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isExpired
              ? [const Color(0xffef4444), const Color(0xffb91c1c)]
              : [const Color(0xff16a34a), const Color(0xff15803d)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.5), width: 1),
        boxShadow: [
          BoxShadow(
            color: (isExpired ? Colors.redAccent : Colors.green)
                .withOpacity(0.35),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Text(
        isExpired ? "انتهاء المهلة 🔴" : "متاح للتسجيل 🟢",
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    );
  }

  void _confirmAction(
    BuildContext context,
    String activityId,
    String activityTitle,
    String targetStatus,
    bool isDark,
    String studentId,
    String studentName,
  ) {
    bool isApprove = targetStatus == 'approved';

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xff1e293b) : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text(
            isApprove ? "تأكيد الموافقة 🚌" : "تأكيد الاعتذار ❌",
            style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xff425c75)),
          ),
          content: Text(
            isApprove
                ? "هل أنت متأكد من موافقتك على مشاركة الطالب ($studentName) في ($activityTitle)؟"
                : "هل أنت متأكد من الاعتذار عن مشاركة الطالب ($studentName) في ($activityTitle)؟",
            style: TextStyle(
                fontFamily: 'Cairo',
                color: isDark ? Colors.white70 : Colors.black87),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text("إلغاء",
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.grey,
                      fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isApprove ? Colors.green : Colors.redAccent,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _updateResponse(
                  context,
                  activityId,
                  activityTitle,
                  targetStatus,
                  isDark,
                  studentId,
                  studentName,
                );
              },
              child: Text(
                isApprove ? "تأكيد الموافقة" : "تأكيد الاعتذار",
                style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                    color: Colors.white),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showTopBannerToast({
    required BuildContext context,
    required String title,
    required String message,
    required IconData icon,
    required Color color,
    required bool isDark,
  }) {
    late final OverlayEntry overlayEntry;
    overlayEntry = OverlayEntry(
      builder: (_) {
        return Positioned(
          top: MediaQuery.of(context).padding.top + 10,
          left: 20,
          right: 20,
          child: Material(
            color: Colors.transparent,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: -100.0, end: 0.0),
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutBack,
              builder: (context, value, child) {
                return Transform.translate(
                  offset: Offset(0, value),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xff1e293b).withOpacity(0.92)
                              : Colors.white.withOpacity(0.92),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: color.withOpacity(0.6), width: 1.5),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.15),
                              blurRadius: 15,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: color.withOpacity(0.15),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(icon, color: color, size: 24),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    title,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: isDark ? Colors.white : color,
                                    ),
                                  ),
                                  Text(
                                    message,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );

    Overlay.of(context).insert(overlayEntry);

    Future.delayed(const Duration(seconds: 3), () {
      if (overlayEntry.mounted) {
        overlayEntry.remove();
      }
    });
  }

  Future<void> _updateResponse(
    BuildContext context,
    String activityId,
    String activityTitle,
    String status,
    bool isDark,
    String studentId,
    String studentName,
  ) async {
    try {
      String cycleId =
          _activeCycleId.isNotEmpty ? _activeCycleId : await _fetchActiveCycleId();

      await FirebaseFirestore.instance
          .collection('activities')
          .doc(activityId)
          .collection('responses')
          .doc(studentId)
          .set(
            {
              'studentId': studentId,
              'studentName': studentName,
              'status': status,
              'cycleId': cycleId,
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );

      try {
        final managerQuery = await FirebaseFirestore.instance
            .collection('users')
            .where('role', isEqualTo: 'manager')
            .get();

        final statusText = status == 'approved'
            ? "الموافقة على المشاركة ✅"
            : "الاعتذار عن المشاركة ❌";
        final notifyTitle = "🚌 رد جديد على نشاط: $activityTitle";
        final notifyBody =
            "أفاد ولي أمر الطالب ($studentName) بـ $statusText في النشاط/الرحلة.";

        for (final managerDoc in managerQuery.docs) {
          NotificationService.sendAndSaveNotification(
            studentId: managerDoc.id,
            title: notifyTitle,
            body: notifyBody,
            type: "activity_response_update",
            context: context,
          ).catchError((e) => debugPrint("فشل إرسال إشعار المدير: $e"));
        }
      } catch (e) {
        debugPrint("خطأ أثناء استعلام المدراء للإشعار: $e");
      }

      if (!context.mounted) return;

      _showTopBannerToast(
        context: context,
        title: status == 'approved'
            ? "تم القبول بنجاح! 🎉"
            : "تم تسجيل الاعتذار 👍",
        message: status == 'approved'
            ? "تم تسجيل موافقتك على المشاركة وإرسال إشعار للإدارة."
            : "تم توثيق الاعتذار عن المشاركة وإشعار الإدارة.",
        icon: status == 'approved'
            ? Icons.check_circle_rounded
            : Icons.info_rounded,
        color: status == 'approved' ? Colors.green : Colors.orangeAccent,
        isDark: isDark,
      );
    } catch (e) {
      if (!context.mounted) return;
      _showTopBannerToast(
        context: context,
        title: "خطأ في الإرسال ⚠️",
        message: "تعذر تحديث الرد، حاول مجدداً: $e",
        icon: Icons.error_outline_rounded,
        color: Colors.redAccent,
        isDark: isDark,
      );
    }
  }
}