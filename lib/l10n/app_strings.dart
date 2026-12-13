import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../models/cold_room.dart';

enum AppLang {
  en,
  ar;

  bool get isAr => this == AppLang.ar;
  TextDirection get direction =>
      isAr ? TextDirection.rtl : TextDirection.ltr;
}

/// Simple, friendly English and everyday Egyptian-friendly Arabic translations.
class AppStrings {
  const AppStrings(this.lang);

  final AppLang lang;
  static final NumberFormat _numFmt = NumberFormat('#,##0', 'en_US');

  bool get isAr => lang.isAr;

  String get appTitle => 'FrozenGuard';
  String get langButtonLabel => isAr ? 'EN' : 'عربي';

  String get liveModeLabel => isAr ? 'مباشر' : 'Live';
  String get demoModeLabel => isAr ? 'تجربة' : 'Demo';

  String get demoBarHint => isAr
      ? 'وضع التجربة — اضغط لتجربة الأعطال على غرفة تبريد 1:'
      : 'Demo Mode — Tap to simulate Cold Room 1:';

  String demoChipLabel(DemoPreset preset) {
    switch (preset) {
      case DemoPreset.healthy:
        return isAr ? 'سليمة' : 'Healthy';
      case DemoPreset.coilIcing:
        return isAr ? 'ثلج على المكثف' : 'Coil Icing';
      case DemoPreset.gasLeak:
        return isAr ? 'تسريب فريون' : 'Gas Leak';
      case DemoPreset.motorVibration:
        return isAr ? 'اهتزاز الموتور' : 'Motor Vibration';
      case DemoPreset.doorOpen:
        return isAr ? 'الباب مفتوح' : 'Door Open';
    }
  }

  String get mqttConnecting => isAr
      ? 'جاري الاتصال بالحساس المباشر...'
      : 'Connecting to live sensor...';

  String get mqttConnected => isAr
      ? 'متصل بالحساس المباشر (HiveMQ)'
      : 'Connected to live sensor (HiveMQ)';

  String get mqttOffline => isAr
      ? 'تعذر الاتصال بالإنترنت — جرب وضع التجربة'
      : 'Cannot reach broker — switch to Demo if offline';

  String get retry => isAr ? 'إعادة المحاولة' : 'Retry';

  // Home summary cards
  String get monthlyWastedElectricity =>
      isAr ? 'هدر الكهرباء الشهري' : 'Monthly Wasted Electricity';

  String get inventoryAtRisk =>
      isAr ? 'بضاعة معرضة للخطر' : 'Inventory at Risk';

  String get urgentRiskSub =>
      isAr ? 'خطر عاجل في إحدى الغرف!' : 'Urgent fault puts stock at risk';

  String get safeStockSub =>
      isAr ? 'لا يوجد خطر حرج حالياً' : 'No critical stock danger';

  String get perMonthShort => isAr ? '/ شهر' : '/ mo';

  String get coldRoomsSectionTitle =>
      isAr ? 'غرف التبريد' : 'Cold Rooms';

  String get liveSensorBadge =>
      isAr ? 'حساس مباشر' : 'Live Sensor';

  String get healthLabel => isAr ? 'الحالة' : 'Health';

  String formatEgp(int amount, {bool perMonth = false}) {
    final formatted = _numFmt.format(amount);
    final unit = isAr ? 'ج.م' : 'EGP';
    if (!perMonth) return '$formatted $unit';
    return isAr ? '$formatted ج.م / شهر' : '$formatted EGP/mo';
  }

  String formatTemp(double tempC) {
    final sign = tempC > 0 ? '+' : '';
    return '$sign${tempC.toStringAsFixed(1)}°C';
  }

  String roomTitle(ColdRoom room) => isAr ? room.titleAr : room.titleEn;
  String roomGoods(ColdRoom room) => isAr ? room.goodsAr : room.goodsEn;

  /// Short, plain-language badge shown on Home Screen cards.
  String shortStatusBadge(ColdRoomPrediction p) {
    if (p.isDoorOpenNotice) {
      return isAr ? 'اقفل الباب' : 'Close Door';
    }
    if (!p.hasIssue || p.level == HealthLevel.healthy) {
      return isAr ? 'شغالة تمام' : 'Healthy';
    }

    final lower = p.faultType.toLowerCase();
    if (lower.contains('coil') || lower.contains('icing')) {
      return isAr ? 'نظف المكثف' : 'Clean Coils';
    }
    if (lower.contains('leak') || lower.contains('gas') || lower.contains('refrigerant')) {
      return isAr ? 'تسريب فريون' : 'Gas Leak';
    }
    if (lower.contains('vibration') || lower.contains('bearing') || lower.contains('motor')) {
      return isAr ? 'اهتزاز الموتور' : 'Motor Vibration';
    }
    if (lower.contains('fan')) {
      return isAr ? 'نظف المروحة' : 'Check Fan';
    }
    return p.faultType;
  }

  /// Plain-language status headline on Unit Details banner.
  String plainIssueTitle(ColdRoomPrediction p) {
    if (p.isDoorOpenNotice) {
      return isAr
          ? 'الباب مفتوح (مفيش عطل في التبريد)'
          : 'Door Left Open (No Mechanical Fault)';
    }
    if (!p.hasIssue || p.level == HealthLevel.healthy) {
      return isAr ? 'الثلاجة سليمة وشغالة بكفاءة' : 'Healthy & Running Safely';
    }

    final lower = p.faultType.toLowerCase();
    if (lower.contains('coil') || lower.contains('icing')) {
      return isAr ? 'تراكم ثلج على مواسير المكثف' : 'Ice Buildup on Condenser Coils';
    }
    if (lower.contains('leak') || lower.contains('gas') || lower.contains('refrigerant')) {
      return isAr ? 'تسريب غاز التبريد (فريون)' : 'Cooling Gas (Freon) Leak';
    }
    if (lower.contains('vibration') || lower.contains('bearing') || lower.contains('motor')) {
      return isAr ? 'اهتزاز عالي في موتور الكباس' : 'High Compressor Motor Vibration';
    }
    if (lower.contains('fan')) {
      return isAr ? 'ضعف في مروحة التوزيع الداخلية' : 'Air Fan Needs Cleaning';
    }
    return p.faultType;
  }

  String timeWindowText(ColdRoomPrediction p) {
    if (!p.hasIssue || p.level == HealthLevel.healthy) {
      return isAr ? 'آمنة تماماً' : 'All Safe';
    }
    if (p.isDoorOpenNotice) {
      return isAr ? 'اقفل الباب الآن — تنبيهات الأعطال متوقفة مؤقتاً' : 'Close door now — false fault alarms paused';
    }
    final raw = p.timeToAction.trim();
    if (raw.isEmpty) {
      return p.isCritical
          ? (isAr ? 'تدخل فوري مطلوب' : 'Fix immediately')
          : (isAr ? 'تحتاج متابعة قريباً' : 'Fix soon');
    }
    if (!isAr) {
      return 'Fix within $raw';
    }
    final translatedWindow = raw
        .replaceAll('hours', 'ساعة')
        .replaceAll('hour', 'ساعة')
        .replaceAll('days', 'أيام')
        .replaceAll('day', 'يوم');
    return 'التصليح خلال $translatedWindow';
  }

  String plainRecommendedAction(ColdRoomPrediction p) {
    final lower = p.recommendedAction.toLowerCase();
    if (!isAr) return p.recommendedAction;

    if (!p.hasIssue || p.level == HealthLevel.healthy) {
      return 'لا تحتاج أي صيانة حالياً';
    }
    if (p.isDoorOpenNotice || lower.contains('door')) {
      return 'اقفل باب غرفة التبريد بإحكام';
    }
    if (lower.contains('clean condenser coils') || lower.contains('coil')) {
      return 'افصل الثلج ونظف مواسير المكثف';
    }
    if (lower.contains('leak') || lower.contains('freon') || lower.contains('recharge')) {
      return 'اكشف على مكان التسريب واشحن فريون فوراً';
    }
    if (lower.contains('bearing') || lower.contains('motor')) {
      return 'افحص رولمان بلي موتور الكباس وغيره';
    }
    if (lower.contains('fan')) {
      return 'نظف ريش مروحة التبريد الداخلية';
    }
    return p.recommendedAction;
  }

  // Unit Details labels
  String get recommendedStepLabel =>
      isAr ? 'الخطوة المطلوبة:' : 'What to do:';

  String get wastedElectricityPill =>
      isAr ? 'هدر الكهرباء' : 'Wasted Electricity';

  String get stockAtRiskPill =>
      isAr ? 'قيمة البضاعة المعرضة للخطر' : 'Stock Value at Risk';

  String get liveReadingsTitle =>
      isAr ? 'قراءات الغرفة الحالية' : 'Current Room Readings';

  String get tempTileLabel => isAr ? 'درجة الحرارة' : 'Temperature';
  String get powerTileLabel => isAr ? 'سحب الكهرباء' : 'Power Load';
  String get vibrationTileLabel => isAr ? 'اهتزاز الموتور' : 'Vibration';
  String get doorTileLabel => isAr ? 'حالة الباب' : 'Door Status';

  String get ampsUnit => isAr ? 'أمبير' : 'Amps';
  String get vibrationUnit => isAr ? 'مم/ث' : 'mm/s';
  String get doorOpenValue => isAr ? 'مفتوح' : 'Open';
  String get doorClosedValue => isAr ? 'مغلق' : 'Closed';

  String get markMaintenanceDoneBtn =>
      isAr ? 'تمت الصيانة' : 'Mark Maintenance Done';

  String get alreadyHealthyBtn =>
      isAr ? 'الغرفة سليمة ✓' : 'Room is Healthy ✓';

  String get maintenanceSavedTitle =>
      isAr ? 'تم تسجيل الصيانة وتصفير التنبيه!' : 'Maintenance Done — Alert Cleared!';

  String get beforeLabel => isAr ? 'قبل الصيانة' : 'Before';
  String get afterLabel => isAr ? 'بعد الصيانة' : 'After';
  String savedPerMonthBanner(int egp) => isAr
      ? 'وفرت ${formatEgp(egp, perMonth: true)}'
      : 'You saved ${formatEgp(egp, perMonth: true)}';
}
