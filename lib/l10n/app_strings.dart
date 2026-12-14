import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../models/cold_room.dart';
import '../models/ml_alert.dart';

enum AppLang {
  en,
  ar;

  bool get isAr => this == AppLang.ar;
  TextDirection get direction => isAr ? TextDirection.rtl : TextDirection.ltr;
}

/// Simple plain English & everyday Egyptian-friendly Arabic strings.
class AppStrings {
  const AppStrings(this.lang);

  final AppLang lang;
  static final NumberFormat _numFmt = NumberFormat('#,##0', 'en_US');
  static final DateFormat _timeFmt = DateFormat('hh:mm a');

  bool get isAr => lang.isAr;

  String get appTitle => 'FrozenGuard';
  String get langButtonLabel => isAr ? 'EN' : 'عربي';

  String get liveModeLabel => isAr ? 'مباشر' : 'Live';
  String get demoModeLabel => isAr ? 'تجربة' : 'Demo';

  String get demoBarHint => isAr
      ? 'وضع التجربة — اضغط لمحاكاة الحساس والتنبيهات على ثلاجة 01:'
      : 'Demo Mode — Tap to simulate Fridge 01 & test early alerts:';

  String demoChipLabel(DemoPreset preset) {
    switch (preset) {
      case DemoPreset.healthy:
        return isAr ? 'طبيعي' : 'Normal';
      case DemoPreset.condenserFouling:
        return isAr
            ? 'اتساخ المكثف (COND_DIRT)'
            : 'Condenser Fouling (COND_DIRT)';
      case DemoPreset.compressorDegradation:
        return isAr
            ? 'تدهور الضاغط (COMP_DEGRAD)'
            : 'Compressor Degradation (COMP_DEGRAD)';
      case DemoPreset.compressorWear:
        return isAr ? 'تآكل الضاغط (COMP_WEAR)' : 'Compressor Wear (COMP_WEAR)';
      case DemoPreset.fanDegradation:
        return isAr
            ? 'تدهور المروحة (FAN_DEGRAD)'
            : 'Fan Degradation (FAN_DEGRAD)';
      case DemoPreset.defrostFailure:
        return isAr
            ? 'فشل إزالة الثلج (DEFROST_FAIL)'
            : 'Defrost Failure (DEFROST_FAIL)';
    }
  }

  String get mqttConnecting => isAr
      ? 'جاري الاتصال بحساسات التبريد 24/7...'
      : 'Connecting to 24/7 fridge sensors...';

  String get mqttConnected => isAr
      ? 'متصل مباشر 24/7 (broker.hivemq.com)'
      : 'Live 24/7 MQTT Connected (broker.hivemq.com)';

  String get mqttOffline => isAr
      ? 'انقطع الاتصال — يمكنك استخدام وضع التجربة'
      : 'Broker unreachable — use Demo Mode if offline';

  String get retry => isAr ? 'إعادة المحاولة' : 'Retry';

  // Pinned Early Alert Banner on Home
  String pinnedEarlyAlertText(FridgeUnit fridge) {
    final p = fridge.prediction;
    final name = fridgeTitle(fridge);
    final window = p.timeToAction.isNotEmpty ? p.timeToAction : '2 hours';
    final risk = formatEgp(p.stockAtRiskEgp);
    if (isAr) {
      final arWin = _translateDurationAr(window);
      return 'تنبيه مبكر: $name — اتصرف خلال $arWin لحماية بضاعة بـ $risk';
    }
    return 'Early Alert: $name — Act within $window to prevent $risk loss';
  }

  // Home KPI cards
  String get inventoryAtRisk =>
      isAr ? 'قيمة البضاعة المعرضة للخطر (ج.م)' : 'Inventory at Risk (EGP)';

  String get monthlyWastedElectricity =>
      isAr ? 'هدر الكهرباء الشهري' : 'Monthly Wasted Electricity';

  String get fridgesSectionTitle =>
      isAr ? 'مراقبة الثلاجات (24/7)' : 'Warehouse Fridges (24/7)';

  String sensorTag(String deviceId) =>
      isAr ? 'حساس #$deviceId' : 'Sensor #$deviceId';

  String get live247Badge => isAr ? 'متصل • 24/7' : 'Live • 24/7';
  String get offlineBadge => isAr ? 'غير متصل' : 'Offline';

  String formatEgp(int amount, {bool perMonth = false}) {
    final formatted = _numFmt.format(amount);
    final unit = isAr ? 'ج.م' : 'EGP';
    if (!perMonth) return '$formatted $unit';
    return isAr ? '$formatted ج.م/شهر' : '$formatted EGP/mo';
  }

  String formatTemp(double tempC) {
    final sign = tempC > 0 ? '+' : '';
    return '$sign${tempC.toStringAsFixed(1)}°C';
  }

  String formatAlertTime(DateTime dt) => _timeFmt.format(dt);

  String fridgeTitle(FridgeUnit f) => isAr ? f.titleAr : f.titleEn;
  String fridgeGoods(FridgeUnit f) => isAr ? f.goodsAr : f.goodsEn;

  /// Short plain-language badge on Fridge cards.
  String shortStatusBadge(FridgePrediction p) {
    if (!p.online) return offlineBadge;
    if (p.incompleteData) return missingStaleData;
    if (p.mlAlert != null) {
      final code = p.mlAlert!.predictedCode;
      if (code == 'NORMAL') return isAr ? 'طبيعي' : 'Normal';
      return modelFaultLabel(p.mlAlert!);
    }
    if (p.isDoorOpenOnly) return isAr ? 'اقفل الباب' : 'Close Door';
    if (p.level == HealthLevel.healthy) return isAr ? 'شغالة تمام' : 'Healthy';

    final lower = p.faultType.toLowerCase();
    if (lower.contains('overheat') ||
        lower.contains('burn') ||
        lower.contains('motor')) {
      return isAr ? 'خطر سخونة الموتور' : 'Overheating Risk';
    }
    if (lower.contains('coil') || lower.contains('icing')) {
      return isAr ? 'ثلج على المكثف' : 'Coil Icing';
    }
    if (lower.contains('leak') ||
        lower.contains('gas') ||
        lower.contains('refrigerant')) {
      return isAr ? 'تسريب فريون' : 'Gas Leak';
    }
    if (lower.contains('fan')) {
      return isAr ? 'ضعف المروحة' : 'Check Fan';
    }
    return p.faultType;
  }

  /// Plain-language fault headline for banners & notifications.
  String plainIssueTitle(FridgePrediction p) {
    if (p.incompleteData) return missingStaleData;
    if (p.mlAlert != null) {
      final part = modelPartLabel(p.mlAlert!);
      final subtype = modelFaultLabel(p.mlAlert!);
      return '$part • $subtype';
    }
    if (p.isDoorOpenOnly) {
      return isAr
          ? 'الباب مفتوح — اقفله للحفاظ على التبريد'
          : 'Door Left Open — Close Door';
    }
    if (p.level == HealthLevel.healthy) {
      return isAr ? 'الثلاجة سليمة والبضاعة في أمان' : 'Healthy & Stock Safe';
    }

    return faultLabelFromRaw(p.faultType);
  }

  String faultLabelFromRaw(String rawFault) {
    final lower = rawFault.toLowerCase();
    if (lower.contains('door')) {
      return isAr ? 'الباب مفتوح — اقفل الباب' : 'Door Left Open — Close Door';
    }
    if (lower.contains('overheat') ||
        lower.contains('motor') ||
        lower.contains('bearing')) {
      return isAr
          ? 'سخونة عالية في موتور الكباس'
          : 'Compressor Motor Overheating';
    }
    if (lower.contains('coil') || lower.contains('icing')) {
      return isAr ? 'تراكم ثلج على مواسير المكثف' : 'Condenser Coil Icing';
    }
    if (lower.contains('leak') ||
        lower.contains('gas') ||
        lower.contains('refrigerant')) {
      return isAr ? 'تسريب غاز الفريون' : 'Cooling Gas (Freon) Leak';
    }
    if (lower.contains('fan')) {
      return isAr ? 'ضعف مروحة التبريد الداخلية' : 'Internal Fan Airflow Drop';
    }
    return rawFault;
  }

  String _translateDurationAr(String raw) {
    return raw
        .replaceAll('hours', 'ساعات')
        .replaceAll('hrs', 'ساعات')
        .replaceAll('hour', 'ساعة')
        .replaceAll('Now', 'الآن')
        .replaceAll('now', 'الآن');
  }

  String actWindowText(FridgePrediction p) {
    if (p.incompleteData) return missingStaleData;
    final lead = p.mlAlert?.leadHours;
    if (lead != null && lead > 0) {
      final hours = lead.round();
      return isAr
          ? 'إنذار مبكر: قبل العطل بنحو $hours ساعة'
          : 'Early warning: ~$hours h before failure';
    }
    if (p.mlAlert != null && p.mlAlert!.predictedCode == 'NORMAL') {
      return isAr ? 'مراقبة طبيعية' : 'Normal model output';
    }
    if (p.level == HealthLevel.healthy && !p.isDoorOpenOnly) {
      return isAr ? 'مراقبة مستمرة 24/7 • آمنة' : '24/7 Monitored • All Safe';
    }
    if (p.isDoorOpenOnly) {
      return isAr
          ? 'مفيش عطل ميكانيكي — تنبيهات الحرق متوقفة مؤقتاً'
          : 'No mechanical fault — burnout alarms suppressed';
    }
    final raw = p.timeToAction.trim().isEmpty
        ? '4 hours'
        : p.timeToAction.trim();
    if (isAr) {
      return 'اتصرف خلال ${_translateDurationAr(raw)}';
    }
    return 'Act within $raw';
  }

  // 2-Part Loss-Prevention Guidance Box
  String get guidanceSectionTitle =>
      isAr ? 'خطوات حماية البضاعة والإصلاح' : 'Loss-Prevention Guidance';

  String get step1ProtectStockTitle =>
      isAr ? 'خطوة 1 — احمِ البضاعة:' : 'Step 1 — Protect Stock:';

  String get step2FixMachineTitle =>
      isAr ? 'خطوة 2 — افحص المكوّن:' : 'Step 2 — Inspect Component:';

  String get modelScoreLabel => isAr ? 'درجة النموذج' : 'Model Score';
  String get componentScoreLabel => isAr ? 'المكوّن' : 'Component';
  String get subtypeScoreLabel => isAr ? 'النوع الفرعي' : 'Subtype';
  String get missingStaleData =>
      isAr ? 'بيانات مفقودة / قديمة' : 'Missing / Stale Data';
  String sensorNoteLabel(String note) =>
      isAr ? 'ملاحظة الحساس: $note' : 'Sensor note: $note';
  String modelPartLabel(MlAlert alert) {
    if (alert.incompleteData) return missingStaleData;
    if (!isAr) return alert.predictedPart ?? missingStaleData;
    return switch (alert.predictedCode) {
      'NORMAL' => 'طبيعي',
      'COND_DIRT' => 'المكثف',
      'COMP_DEGRAD' || 'COMP_WEAR' => 'الضاغط',
      'FAN_DEGRAD' => 'المروحة',
      'DEFROST_FAIL' => 'نظام إزالة الثلج',
      _ => alert.predictedPart ?? missingStaleData,
    };
  }

  String modelFaultLabel(MlAlert alert) {
    if (alert.incompleteData) return missingStaleData;
    if (!isAr) return alert.faultType ?? missingStaleData;
    return switch (alert.predictedCode) {
      'NORMAL' => 'طبيعي',
      'COND_DIRT' => 'اتساخ المكثف',
      'COMP_DEGRAD' => 'تدهور الضاغط',
      'COMP_WEAR' => 'تآكل الضاغط',
      'FAN_DEGRAD' => 'تدهور المروحة',
      'DEFROST_FAIL' => 'فشل إزالة الثلج',
      _ => alert.faultType ?? missingStaleData,
    };
  }

  String modelScoresText(double? partScore, double? codeScore) {
    final part = partScore == null ? '—' : '${(partScore * 100).round()}%';
    final code = codeScore == null ? '—' : '${(codeScore * 100).round()}%';
    return '$modelScoreLabel: $componentScoreLabel $part • $subtypeScoreLabel $code';
  }

  String stockGuidanceText(FridgePrediction p) {
    if (p.incompleteData) return missingStaleData;
    if (p.mlAlert != null) {
      return isAr
          ? 'احمِ المنتجات المجمدة وانقلها إلى تخزين بديل مناسب عند الحاجة.'
          : 'Protect frozen stock and move it to suitable backup storage if needed.';
    }
    if (!isAr) return p.stockGuidance;
    if (p.isDoorOpenOnly) {
      return 'اقفل باب الثلاجة بإحكام فوراً لمنع دخول الهواء الساخن.';
    }
    if (p.level == HealthLevel.healthy) {
      return 'البضاعة محفوظة في درجة حرارة آمنة تماماً.';
    }
    final lower = p.faultType.toLowerCase();
    if (lower.contains('overheat') || lower.contains('motor')) {
      return 'انقل البضاعة الغالية فوراً لثلاجة بديلة (ثلاجة 04) وتجنب فتح الباب.';
    }
    if (lower.contains('leak') || lower.contains('gas')) {
      return 'اقفل الأبواب تماماً وجهز لنقل البضاعة الحساسة لغرفة تبريد احتياطية.';
    }
    if (lower.contains('fan')) {
      return 'ابعد كراتين الأدوية عن مدخل الباب لحين تنظيف المروحة.';
    }
    return 'حافظ على غلق الباب بإحكام وجهز غرفة تبريد احتياطية.';
  }

  String maintenanceGuidanceText(FridgePrediction p) {
    if (p.incompleteData) return missingStaleData;
    if (p.mlAlert != null) {
      final part = modelPartLabel(p.mlAlert!);
      final subtype = modelFaultLabel(p.mlAlert!);
      return isAr
          ? 'افحص مكوّن $part وتحقق من النوع الفرعي: $subtype.'
          : 'Inspect $part and verify the predicted subtype: $subtype.';
    }
    if (!isAr) return p.maintenanceGuidance;
    if (p.isDoorOpenOnly) {
      return 'لا يوجد عطل في الموتور — تم إيقاف الإنذارات الكاذبة لحين غلق الباب.';
    }
    if (p.level == HealthLevel.healthy) {
      return 'تعمل بكفاءة عالية — لا تحتاج صيانة حالياً.';
    }
    final lower = p.faultType.toLowerCase();
    if (lower.contains('overheat') || lower.contains('motor')) {
      return 'افحص مروحة تبريد الكباس ورولمان البلي قبل احتراق الموتور.';
    }
    if (lower.contains('leak') || lower.contains('gas')) {
      return 'اكشف على ماسورة الفريون، الحم التسريب واشحن الغاز فوراً.';
    }
    if (lower.contains('fan')) {
      return 'نظف ريش مروحة المبخر الداخلية لضمان توزيع البرودة.';
    }
    return 'أذب الثلج ونظف مواسير المكثف قبل ارتفاع حرارة الكباس.';
  }

  // Sensor tiles
  String get liveReadingsTitle =>
      isAr ? 'قراءات الحساس المباشرة' : 'Live Sensor Readings';

  String get tempTileLabel => isAr ? 'درجة الحرارة' : 'Temperature';
  String get powerTileLabel => isAr ? 'سحب الكهرباء' : 'Power Load';
  String get vibrationTileLabel => isAr ? 'اهتزاز الموتور' : 'Vibration';
  String get doorTileLabel => isAr ? 'حالة الباب' : 'Door Status';

  String get ampsUnit => isAr ? 'أمبير' : 'Amps';
  String get vibrationUnit => isAr ? 'مم/ث' : 'mm/s';
  String get doorOpenValue => isAr ? 'مفتوح' : 'Open';
  String get doorClosedValue => isAr ? 'مغلق' : 'Closed';

  // Bottom Maintenance Button & Receipt
  String get markMaintenanceDoneBtn =>
      isAr ? 'تمت الصيانة' : 'Mark Maintenance Done';

  String get alreadyHealthyBtn =>
      isAr ? 'الثلاجة سليمة ✓' : 'Fridge is Healthy ✓';

  String get maintenanceSavedTitle => isAr
      ? 'تمت الصيانة وحماية البضاعة بنجاح!'
      : 'Maintenance Done — Alert Cleared!';

  String get beforeLabel => isAr ? 'قبل الصيانة' : 'Before';
  String get afterLabel => isAr ? 'بعد الصيانة' : 'After';

  String protectedStockBanner(int stockEgp, int monthlyEgp) {
    if (isAr) {
      if (stockEgp > 0) {
        return 'تم إنقاذ بضاعة بقيمة ${formatEgp(stockEgp)} وتوفير ${formatEgp(monthlyEgp, perMonth: true)}';
      }
      return 'تم توفير ${formatEgp(monthlyEgp, perMonth: true)}';
    }
    if (stockEgp > 0) {
      return 'Protected ${formatEgp(stockEgp)} stock & saved ${formatEgp(monthlyEgp, perMonth: true)}';
    }
    return 'Saved ${formatEgp(monthlyEgp, perMonth: true)}';
  }

  // Early-Alert Popup & Notification Center
  String get viewBtn => isAr ? 'عرض' : 'View';
  String get notificationsTitle =>
      isAr ? 'التنبيهات المبكرة والسجل' : 'Early Alerts & History';
  String get markAllReadBtn => isAr ? 'تحديد الكل كمقروء' : 'Mark All Read';
  String get noAlertsYet =>
      isAr ? 'لا توجد تنبيهات مسجلة حتى الآن.' : 'No alerts recorded yet.';

  String popupTitle(EarlyAlertItem item) {
    final fName = isAr ? item.fridgeTitleAr : item.fridgeTitleEn;
    if (item.kind == AlertKind.doorInfo) {
      return isAr
          ? '$fName: الباب مفتوح — اقفل الباب'
          : '$fName Door Left Open — Close Door';
    }
    return '$fName (${item.deviceId}) • ${faultLabelFromRaw(item.faultType)}';
  }

  String popupSubtitle(EarlyAlertItem item) {
    if (item.kind == AlertKind.doorInfo) {
      return isAr
          ? 'تنبيه لطيف — تم منع إنذار العطل الكاذب'
          : 'Gentle notice — false mechanical alarm suppressed';
    }
    final win = item.timeToAction.isEmpty ? '4 hours' : item.timeToAction;
    final risk = formatEgp(item.stockAtRiskEgp);
    if (isAr) {
      return 'اتصرف خلال ${_translateDurationAr(win)} • حماية بضاعة بـ $risk';
    }
    return 'Act within $win • Protect $risk stock';
  }
}
