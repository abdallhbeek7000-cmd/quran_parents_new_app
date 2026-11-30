import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';

class HonorBoardTab extends StatelessWidget {
  final List<Map<String, dynamic>> allWinners;
  final Map<String, String> studentImagesCache;
  final bool isHonorLoading;
  final String currentStudentSerial;
  final bool isDarkMode;

  const HonorBoardTab({
    super.key,
    required this.allWinners,
    required this.studentImagesCache,
    required this.isHonorLoading,
    required this.currentStudentSerial,
    required this.isDarkMode,
  });

  final Color primaryColor = const Color(0xff425c75);
  final Color goldColor = const Color(0xffD4AF37);

  // 🎯 جلب ID الدورة الفعالة حالياً مباشرة اعتماداً على الكاش التلقائي
  Future<String?> _fetchActiveCycleId() async {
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
            return doc.id;
          }
        }
      }
    } catch (e) {
      debugPrint("خطأ في جلب الدورة الفعالة للوحة الشرف: $e");
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _fetchActiveCycleId(),
      builder: (context, cycleSnap) {
        String? activeCycleId = cycleSnap.data;

        // 🎯 فلترة مرنة وذكية للنجوم تضمن ظهورهم بدقة دون استبعادهم بالخطأ
        List<Map<String, dynamic>> activeWinners = allWinners.where((winner) {
          if (activeCycleId == null || activeCycleId.isEmpty) return true;
          String? winnerCycleId = winner['cycleId']?.toString().trim();

          if (winnerCycleId == null || winnerCycleId.isEmpty) return true;
          return winnerCycleId == activeCycleId.trim();
        }).toList();

        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 120, top: 14),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // 🚀 1. ترويسة لوحة الشرف الخفيفة والأنيقة
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          goldColor.withOpacity(isDarkMode ? 0.24 : 0.2),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Icon(
                      Icons.workspace_premium_rounded,
                      size: 62,
                      color: goldColor.withOpacity(isDarkMode ? 0.95 : 0.85),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "منظومة تحفيز الطلاب الذكية",
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                      color: isDarkMode ? Colors.white : primaryColor,
                    ),
                  ),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 28, vertical: 6),
                    child: Text(
                      "يتم تحديث قائمة النجوم بشكل دوري من قبل إدارة المعهد لتكريم الطلاب الأكثر انضباطاً وتميزاً في الحفظ والمراجعة.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        color:
                            isDarkMode ? Colors.white60 : Colors.grey.shade600,
                        height: 1.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),
                  Divider(
                    color: goldColor.withOpacity(isDarkMode ? 0.2 : 0.3),
                    indent: 55,
                    endIndent: 55,
                    thickness: 1,
                  ),
                  const SizedBox(height: 14),

                  // 🚀 2. عرض نجوم التميز بارتفاع ثابت متوازن للموبايل والويب دون أي مطّ
                  _buildHonorBoardGrid(activeWinners),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHonorBoardGrid(List<Map<String, dynamic>> filteredWinners) {
    if (isHonorLoading) {
      return Padding(
        padding: const EdgeInsets.only(top: 50),
        child: Center(
          child: CircularProgressIndicator(
            color: isDarkMode ? goldColor : primaryColor,
          ),
        ),
      );
    }

    if (filteredWinners.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 50),
        child: Column(
          children: [
            Icon(
              Icons.hourglass_empty_rounded,
              size: 48,
              color: isDarkMode ? Colors.white24 : Colors.black12,
            ),
            const SizedBox(height: 10),
            Text(
              "سيتم إعلان نجوم الأسبوع قريباً...",
              style: TextStyle(
                fontSize: 13.5,
                color: isDarkMode ? Colors.white54 : Colors.grey,
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 155,
          mainAxisExtent: 162, // ✅ ارتفاع ثابت يمنع مطّ الكروت على أي شاشة
          crossAxisSpacing: 10,
          mainAxisSpacing: 12,
        ),
        itemCount: filteredWinners.length,
        itemBuilder: (context, index) {
          var winner = filteredWinners[index];

          // قراءة البيانات بكافة أشكال تسميات الحقول المتوقعة من Firestore
          String winnerSerialStr =
              (winner['serial'] ?? winner['studentSerial'] ?? winner['id'])
                      ?.toString()
                      .trim() ??
                  '';
          String winnerName =
              (winner['name'] ?? winner['studentName'] ?? 'طالب متميز')
                  .toString();
          String customImage = (winner['imageUrl'] ??
                  winner['image'] ??
                  studentImagesCache[winnerSerialStr] ??
                  '')
              .toString();

          bool isCurrent = (currentStudentSerial.isNotEmpty &&
              winnerSerialStr == currentStudentSerial.trim());

          return _buildGlassContainer(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            isCurrent: isCurrent,
            customColor: isCurrent
                ? goldColor.withOpacity(isDarkMode ? 0.18 : 0.16)
                : (isDarkMode
                    ? Colors.white.withOpacity(0.05)
                    : Colors.white.withOpacity(0.62)),
            customBorderColor: isCurrent
                ? goldColor
                : (isDarkMode
                    ? Colors.white.withOpacity(0.12)
                    : Colors.white.withOpacity(0.95)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // صورة الطالب مع إطار ذهبي متدرج
                Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: isCurrent
                              ? [goldColor, const Color(0xfffde68a), goldColor]
                              : [
                                  goldColor.withOpacity(0.75),
                                  primaryColor.withOpacity(0.45),
                                ],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        boxShadow: isCurrent
                            ? [
                                BoxShadow(
                                  color: goldColor.withOpacity(0.45),
                                  blurRadius: 10,
                                ),
                              ]
                            : [],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(29),
                        child: customImage.isNotEmpty &&
                                customImage.startsWith('http')
                            ? CachedNetworkImage(
                                imageUrl: customImage,
                                fit: BoxFit.cover,
                                placeholder: (context, url) => Center(
                                  child: SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: goldColor,
                                    ),
                                  ),
                                ),
                                errorWidget: (context, url, error) =>
                                    _buildFallbackAvatar(winnerName),
                              )
                            : _buildFallbackAvatar(winnerName),
                      ),
                    ),
                    if (isCurrent)
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: goldColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: const Icon(
                          Icons.star_rounded,
                          size: 10,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),

                // اسم الطالب بخط واضح ومقروء
                Text(
                  winnerName,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDarkMode ? Colors.white : primaryColor,
                    fontWeight: isCurrent ? FontWeight.w900 : FontWeight.bold,
                    fontFamily: 'Cairo',
                    height: 1.2,
                  ),
                ),

                // شارة التميز السفلية
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    gradient: isCurrent
                        ? LinearGradient(
                            colors: [goldColor, const Color(0xffb5964e)],
                          )
                        : null,
                    color: isCurrent
                        ? null
                        : (isDarkMode
                            ? Colors.white.withOpacity(0.06)
                            : primaryColor.withOpacity(0.08)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isCurrent ? "👑 بطلنا" : "🏆 متميز",
                    style: TextStyle(
                      fontSize: 10,
                      color: isCurrent
                          ? Colors.white
                          : (isDarkMode ? goldColor : primaryColor),
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Cairo',
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFallbackAvatar(String name) {
    return Container(
      color: isDarkMode
          ? const Color(0xff2c3f52)
          : primaryColor.withOpacity(0.1),
      child: Center(
        child: Text(
          name.isNotEmpty ? name.substring(0, 1) : '?',
          style: TextStyle(
            fontSize: 20,
            color: isDarkMode ? goldColor : primaryColor,
            fontWeight: FontWeight.bold,
            fontFamily: 'Cairo',
          ),
        ),
      ),
    );
  }

  Widget _buildGlassContainer({
    required Widget child,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
    Color? customColor,
    Color? customBorderColor,
    bool isCurrent = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: isCurrent
                ? goldColor.withOpacity(0.25)
                : Colors.black.withOpacity(isDarkMode ? 0.22 : 0.04),
            blurRadius: isCurrent ? 12 : 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: customColor ??
                  (isDarkMode
                      ? Colors.white.withOpacity(0.06)
                      : Colors.white.withOpacity(0.55)),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: customBorderColor ??
                    (isDarkMode
                        ? Colors.white.withOpacity(0.1)
                        : Colors.white.withOpacity(0.85)),
                width: isCurrent ? 1.6 : 1.2,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}