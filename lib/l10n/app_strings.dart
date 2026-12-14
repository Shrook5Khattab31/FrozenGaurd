import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../models/clamp_models.dart';
import '../models/cold_room.dart';
import '../models/ml_alert.dart';

enum AppLang {
  en,
  ar;

  bool get isAr => this == AppLang.ar;
  TextDirection get direction => isAr ? TextDirection.rtl : TextDirection.ltr;
}

/// Plain English & Egyptian-friendly Arabic strings for frozen fruits and
/// vegetables cold-storage warehouses (مخازن وثلاجات الخضار والفواكه المجمدة).
///
/// Every AI diagnosis is explicitly framed as a suspected / likely fault
/// from the model prediction, never as a confirmed physical root cause.
class AppStrings {
  const AppStrings(this.lang);

  final AppLang lang;
  static final NumberFormat _numFmt = NumberFormat('#,##0', 'en_US');
  static final DateFormat _timeFmt = DateFormat('hh:mm a');

  bool get isAr => lang.isAr;

  String get appTitle => 'FrozenGuard';
  String get langButtonLabel => isAr ? 'EN' : 'عربي';

  String get unavailableLabel => isAr ? 'غير متاح' : 'Unavailable';

  String get liveModeLabel => isAr ? 'مباشر' : 'Live';
  String get demoModeLabel => isAr ? 'تجربة' : 'Demo';

  String get demoBarHint => isAr
      ? 'وضع التجربة — محاكاة مخزن الخضار والفواكه المجمدة (ثلاجة 01):'
      : 'Demo Mode — Simulate Frozen Produce Room 01 & early alerts:';

  String demoChipLabel(DemoPreset preset) {
    switch (preset) {
      case DemoPreset.healthy:
        return isAr ? 'طبيعي' : 'Normal';
      case DemoPreset.condenserFouling:
        return isAr
            ? 'اشتباه اتساخ المكثف (COND_DIRT)'
            : 'Suspected Condenser Fouling (COND_DIRT)';
      case DemoPreset.compressorDegradation:
        return isAr
            ? 'اشتباه تدهور الضاغط (COMP_DEGRAD)'
            : 'Suspected Compressor Degradation (COMP_DEGRAD)';
      case DemoPreset.compressorWear:
        return isAr
            ? 'اشتباه تآكل الضاغط (COMP_WEAR)'
            : 'Suspected Compressor Wear (COMP_WEAR)';
      case DemoPreset.fanDegradation:
        return isAr
            ? 'اشتباه تدهور المروحة (FAN_DEGRAD)'
            : 'Suspected Fan Degradation (FAN_DEGRAD)';
      case DemoPreset.defrostFailure:
        return isAr
            ? 'اشتباه خلل إذابة الثلج (DEFROST_FAIL)'
            : 'Suspected Defrost Failure (DEFROST_FAIL)';
    }
  }

  String get mqttConnecting => isAr
      ? 'جاري الاتصال بحساسات مخازن التجميد 24/7...'
      : 'Connecting to 24/7 frozen-produce sensors...';

  String get mqttConnected => isAr
      ? 'متصل مباشر 24/7 (broker.hivemq.com)'
      : 'Live 24/7 MQTT Connected (broker.hivemq.com)';

  String get mqttOffline => isAr
      ? 'انقطع الاتصال — يعمل الآن من الكاش المحلي / وضع التجربة'
      : 'Broker unreachable — using local cache / Demo Mode fallback';

  String get retry => isAr ? 'إعادة المحاولة' : 'Retry';

  // Dual-Engine Architecture Labels
  String get dualEngineBannerTitle => isAr
      ? 'محرك مزدوج يعمل على الخادم (تنبيهات مستمرة حتى مع إغلاق التطبيق)'
      : 'Backend Dual-Engine Architecture (Alerts run even when app is closed)';

  String get dualEngineCadenceSubtitle => isAr
      ? 'قياس ESP32 كل 1 دقيقة (مع تتبع داخلي سريع لبدء وزمن تشغيل الكباس) • تنبؤ الذكاء الاصطناعي كل 15 دقيقة • خط أساس صحي 14 يوماً'
      : 'ESP32 telemetry every 1 min (internal high-rate start/runtime tracking) • AI prediction every 15 min • 14-day healthy baseline';

  String get aiDiagnosisSectionTitle => isAr
      ? 'تشخيص الذكاء الاصطناعي (XGBoost المرحلة 1 والمرحلة 2)'
      : 'AI Model Diagnosis (XGBoost Stage 1 & Stage 2)';

  String get suspectedFaultFramingBadge => isAr
      ? 'عطل محتمل (تنبؤ الموديل)'
      : 'Suspected Fault (Model Prediction)';

  String get stage1EarlyWarningLabel => isAr
      ? 'المرحلة 1 — الإنذار المبكر وزمن المهلة'
      : 'Stage 1 — Early Warning & Lead Time';

  String get stage2ClassificationLabel => isAr
      ? 'المرحلة 2 — تصنيف العطل المحتمل (5 فئات)'
      : 'Stage 2 — Suspected Fault Classification (5 Classes)';

  String get ruleObservationsSectionTitle => isAr
      ? 'الملاحظات القائمة على القواعد (R1–R10)'
      : 'Rule-Based Observations (R1–R10)';

  String get noRuleAnomaliesText => isAr
      ? 'لا توجد انحرافات نشطة في القواعد المُفعّلة حالياً.'
      : 'No abnormal behavior detected across enabled rules.';

  String get ruleGatingSubheader => isAr
      ? 'حالة تفعيل القواعد وفحص المدخلات:'
      : 'Rule Gating & Input Verification:';

  String ruleGateBadgeLabel(RuleGateStatus gate) {
    switch (gate.state) {
      case RuleGateState.enabled:
        return isAr ? '${gate.ruleId.code}: مُفعّلة' : '${gate.ruleId.code}: Enabled';
      case RuleGateState.disabledMissingInput:
        final inputs = gate.missingInputs.isEmpty
            ? ''
            : ' (${gate.missingInputs.join(', ')})';
        return isAr
            ? '${gate.ruleId.code}: معطلة – مدخلات غير متوفرة$inputs'
            : '${gate.ruleId.code}: Disabled – missing input$inputs';
      case RuleGateState.disabledCircuitUnverified:
        return isAr
            ? '${gate.ruleId.code}: معطلة – دائرة المروحة غير مؤكدة'
            : '${gate.ruleId.code}: Disabled – circuit unverified';
    }
  }

  String ruleCodeSummary(String code) {
    switch (code.toUpperCase()) {
      case 'R1':
        return isAr
            ? 'R1: القدرة أقل من خط الأساس مع ارتفاع زمن التشغيل'
            : 'R1: Power below baseline while duty & run time rise';
      case 'R2':
        return isAr
            ? 'R2: ارتفاع القدرة ونسبة التشغيل معاً مع استقرار حرارة الغرفة'
            : 'R2: Steady power and duty rising together at stable room temp';
      case 'R3':
        return isAr
            ? 'R3: تغير مفاجئ في القدرة ونسبة التشغيل'
            : 'R3: Step shift in power with rising duty';
      case 'R4':
        return isAr
            ? 'R4: غياب أو قِصر نمط إذابة الثلج متبوعاً بارتفاع التشغيل'
            : 'R4: Defrost signature absent/shortened followed by rising duty';
      case 'R5':
        return isAr
            ? 'R5: صعود تدريجي في نسبة التشغيل مع ثبات القدرة'
            : 'R5: Steady multi-day duty rise with near-flat power';
      case 'R6':
        return isAr
            ? 'R6: تراجع مؤشر السعة وزمن السحب أسرع من تغير القدرة'
            : 'R6: Run-time capacity proxy degrading faster than power';
      case 'R7':
        return isAr
            ? 'R7: انعدام تيار الكباس أثناء طلب التبريد'
            : 'R7: Zero compressor current while cooling is demanded';
      case 'R8':
        return isAr
            ? 'R8: تكرر التشغيل والإيقاف القصير فوق الحد الموثق'
            : 'R8: Short cycling above sourced starts/hour or min-run limit';
      case 'R9':
        return isAr
            ? 'R9: تعارض بين قراءات الحرارة/معامل القدرة وإشارة القدرة (معلومة)'
            : 'R9: Sensor reading contradicting power signal (info only)';
      case 'R10':
        return isAr
            ? 'R10: انحراف مرصود في سرعة المروحة (RPM) أو الاهتزاز (g)'
            : 'R10: Abnormal reading in direct fan speed (RPM) or vibration (g)';
      default:
        return code;
    }
  }

  // Pinned Early Alert Banner on Home
  String pinnedEarlyAlertText(FridgeUnit fridge) {
    final p = fridge.prediction;
    final name = fridgeTitle(fridge);
    final window = p.timeToAction.isNotEmpty ? p.timeToAction : '4 hours';
    final risk = formatEgp(p.stockAtRiskEgp);
    if (isAr) {
      final arWin = _translateDurationAr(window);
      return 'تنبيه مبكر: $name — اتصرف خلال $arWin لحماية خضار وفواكه مجمدة بـ $risk';
    }
    return 'Early Alert: $name — Act within $window to prevent $risk loss';
  }

  // Home KPI cards
  String get inventoryAtRisk => isAr
      ? 'قيمة المخزون المجمد المعرض للخطر (ج.م)'
      : 'Inventory at Risk (EGP)';

  String get monthlyWastedElectricity =>
      isAr ? 'هدر الكهرباء الشهري' : 'Monthly Wasted Electricity';

  String get fridgesSectionTitle => isAr
      ? 'ثلاجات الخضار والفواكه المجمدة (24/7)'
      : 'Frozen Produce Cold Rooms (24/7)';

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

  String formatTemp(double? tempC) {
    if (tempC == null) return unavailableLabel;
    final sign = tempC > 0 ? '+' : '';
    return '$sign${tempC.toStringAsFixed(1)}°C';
  }

  String formatPowerW(double? powerW, {double? fallbackAmps}) {
    if (powerW != null) {
      return isAr
          ? '${powerW.toStringAsFixed(0)} واط'
          : '${powerW.toStringAsFixed(0)} W';
    }
    if (fallbackAmps != null) {
      return '${fallbackAmps.toStringAsFixed(1)} $ampsUnit';
    }
    return unavailableLabel;
  }

  String formatPowerFactor(double? pf) {
    if (pf == null) return unavailableLabel;
    return pf.toStringAsFixed(2);
  }

  String powerFactorSourceLabel(PowerFactorSource? source) {
    if (source == null) return unavailableLabel;
    switch (source) {
      case PowerFactorSource.measured:
        return isAr ? 'مقاس' : 'Measured';
      case PowerFactorSource.estimated:
        return isAr ? 'تقديري' : 'Estimated';
    }
  }

  String formatFanRpm(double? rpm) {
    if (rpm == null) return unavailableLabel;
    return isAr ? '${rpm.round()} لفة/د' : '${rpm.round()} RPM';
  }

  String formatVibration(double? vibrationG, {double? fallbackMms}) {
    if (vibrationG != null) {
      return '${vibrationG.toStringAsFixed(2)} g';
    }
    if (fallbackMms != null) {
      return '${fallbackMms.toStringAsFixed(1)} $vibrationUnit';
    }
    return unavailableLabel;
  }

  String formatDoorStatus(bool? doorOpen) {
    if (doorOpen == null) return unavailableLabel;
    return doorOpen ? doorOpenValue : doorClosedValue;
  }

  String formatHealthScore(FridgePrediction p) {
    if (p.incompleteData || p.rawHealthScore == null) return unavailableLabel;
    return '${p.rawHealthScore}%';
  }

  String formatPercentScore(double? score) {
    if (score == null) return unavailableLabel;
    return '${(score * 100).round()}%';
  }

  String formatLeadHours(double? leadHours) {
    if (leadHours == null) return unavailableLabel;
    if (leadHours <= 0) {
      return isAr ? 'لا يوجد إنذار عطل' : 'No imminent fault lead';
    }
    return isAr
        ? '~${leadHours.round()} ساعة قبل التدهور'
        : '~${leadHours.round()} h lead time';
  }

  String formatAlertTime(DateTime dt) => _timeFmt.format(dt);

  String fridgeTitle(FridgeUnit f) => isAr ? f.titleAr : f.titleEn;
  String fridgeGoods(FridgeUnit f) => isAr ? f.goodsAr : f.goodsEn;

  /// Short plain-language badge on Fridge cards (always framed as suspected when faulted).
  String shortStatusBadge(FridgePrediction p) {
    if (!p.online) return offlineBadge;
    if (p.incompleteData) return missingStaleData;
    if (p.mlAlert != null) {
      if (p.mlAlert!.isNormalPrediction) return isAr ? 'طبيعي' : 'Normal';
      return modelSuspectedFaultLabel(p.mlAlert!);
    }
    if (p.isDoorOpenOnly) return isAr ? 'اقفل الباب' : 'Close Door';
    if (p.level == HealthLevel.healthy) return isAr ? 'شغالة تمام' : 'Healthy';
    if (p.faultType == null) return unavailableLabel;
    return faultLabelFromRaw(p.faultType);
  }

  /// Plain-language fault headline for banners & notifications.
  String plainIssueTitle(FridgePrediction p) {
    if (p.incompleteData) return missingStaleData;
    if (p.mlAlert != null) {
      if (p.mlAlert!.isNormalPrediction) {
        return isAr ? 'تنبؤ الموديل: تشغيل طبيعي' : 'Model Prediction: Normal';
      }
      final part = modelPartLabel(p.mlAlert!);
      final subtype = modelFaultLabel(p.mlAlert!);
      return '$suspectedFaultFramingBadge: $part • $subtype';
    }
    if (p.isDoorOpenOnly) {
      return isAr
          ? 'الباب مفتوح — اقفله للحفاظ على التجميد'
          : 'Door Left Open — Close Door';
    }
    if (p.level == HealthLevel.healthy) {
      return isAr
          ? 'الثلاجة سليمة والمخزون المجمد في أمان'
          : 'Healthy & Frozen Produce Safe';
    }
    if (p.faultType == null) return unavailableLabel;
    return '$suspectedFaultFramingBadge: ${faultLabelFromRaw(p.faultType)}';
  }

  String faultLabelFromRaw(String? rawFault) {
    if (rawFault == null || rawFault.trim().isEmpty) return unavailableLabel;
    final lower = rawFault.toLowerCase();
    if (lower.contains('healthy') || lower == 'normal') {
      return isAr ? 'تشغيل طبيعي' : 'Normal';
    }
    if (lower.contains('door')) {
      return isAr ? 'الباب مفتوح — اقفل الباب' : 'Door Left Open — Close Door';
    }
    if (lower.contains('wear')) {
      return isAr
          ? 'تآكل ميكانيكي محتمل بالضاغط'
          : 'Suspected Compressor Wear';
    }
    if (lower.contains('overheat') ||
        lower.contains('motor') ||
        lower.contains('degrad')) {
      return isAr
          ? 'تدهور أو ارتفاع حرارة محتمل بالضاغط'
          : 'Suspected Compressor Degradation';
    }
    if (lower.contains('coil') ||
        lower.contains('icing') ||
        lower.contains('condenser') ||
        lower.contains('fouling')) {
      return isAr
          ? 'اتساخ أو تراكم ثلج محتمل بالمكثف'
          : 'Suspected Condenser Fouling / Icing';
    }
    if (lower.contains('defrost')) {
      return isAr
          ? 'خلل محتمل في دورة إذابة الثلج'
          : 'Suspected Defrost Cycle Anomaly';
    }
    if (lower.contains('fan')) {
      return isAr
          ? 'ضعف محتمل في تدفق هواء المروحة'
          : 'Suspected Fan Airflow Drop';
    }
    return isAr ? 'عطل محتمل: $rawFault' : 'Suspected: $rawFault';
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
          ? 'المرحلة 1 إنذار مبكر: مهلة تقارب $hours ساعة'
          : 'Stage 1 early warning: ~$hours h lead time';
    }
    if (p.mlAlert != null && p.mlAlert!.isNormalPrediction) {
      return isAr ? 'تنبؤ الموديل: طبيعي' : 'Model output: Normal';
    }
    if (p.level == HealthLevel.healthy && !p.isDoorOpenOnly) {
      return isAr ? 'مراقبة مستمرة 24/7 • آمنة' : '24/7 Monitored • All Safe';
    }
    if (p.isDoorOpenOnly) {
      return isAr
          ? 'مفيش عطل ميكانيكي — تنبيهات الحرق متوقفة مؤقتاً'
          : 'No mechanical fault — burnout alarms suppressed';
    }
    if (p.timeToAction.trim().isEmpty) return unavailableLabel;
    final raw = p.timeToAction.trim();
    if (isAr) {
      return 'اتصرف خلال ${_translateDurationAr(raw)}';
    }
    return 'Act within $raw';
  }

  // 2-Part Loss-Prevention Guidance Box
  String get guidanceSectionTitle => isAr
      ? 'خطوات حماية المخزون المجمد والفحص'
      : 'Loss-Prevention & Inspection Guidance';

  String get step1ProtectStockTitle =>
      isAr ? 'خطوة 1 — احمِ الخضار والفواكه المجمدة:' : 'Step 1 — Protect Frozen Produce:';

  String get step2FixMachineTitle =>
      isAr ? 'خطوة 2 — تحقق من العطل المحتمل:' : 'Step 2 — Verify Suspected Component:';

  String get modelScoreLabel => isAr ? 'درجة النموذج' : 'Model Score';
  String get componentScoreLabel => isAr ? 'المرحلة 1' : 'Stage 1';
  String get subtypeScoreLabel => isAr ? 'المرحلة 2' : 'Stage 2';
  String get missingStaleData =>
      isAr ? 'بيانات مفقودة / قديمة' : 'Missing / Stale Data';
  String sensorNoteLabel(String note) =>
      isAr ? 'ملاحظة الحساس: $note' : 'Sensor note: $note';

  String modelPartLabel(MlAlert alert) {
    if (alert.incompleteData) return missingStaleData;
    if (!isAr) return alert.predictedPart ?? unavailableLabel;
    return switch (alert.predictedCode) {
      'NORMAL' => 'طبيعي',
      'COND_DIRT' => 'المكثف',
      'COMP_DEGRAD' || 'COMP_WEAR' => 'الضاغط',
      'FAN_DEGRAD' => 'المروحة',
      'DEFROST_FAIL' => 'نظام إذابة الثلج',
      _ => alert.predictedPart ?? unavailableLabel,
    };
  }

  /// Suspected subtype label; returns [unavailableLabel] when optional `fault_type`
  /// is omitted and no known fault class label applies.
  String modelFaultLabel(MlAlert alert) {
    if (alert.incompleteData) return missingStaleData;
    if (alert.isNormalPrediction) {
      return isAr ? 'تشغيل طبيعي' : 'Normal';
    }
    if (!isAr) {
      if (alert.faultType != null) {
        return 'Suspected: ${alert.faultType}';
      }
      return switch (alert.predictedCode) {
        'COND_DIRT' => 'Suspected: Condenser fouling',
        'COMP_DEGRAD' => 'Suspected: Compressor degradation',
        'COMP_WEAR' => 'Suspected: Compressor wear',
        'FAN_DEGRAD' => 'Suspected: Fan degradation',
        'DEFROST_FAIL' => 'Suspected: Defrost failure',
        _ => unavailableLabel,
      };
    }
    if (alert.faultType == null &&
        !MlAlert.supportedFaultCodes.contains(alert.predictedCode)) {
      return unavailableLabel;
    }
    return switch (alert.predictedCode) {
      'COND_DIRT' => 'عطل محتمل: اتساخ المكثف',
      'COMP_DEGRAD' => 'عطل محتمل: تدهور الضاغط',
      'COMP_WEAR' => 'عطل محتمل: تآكل الضاغط',
      'FAN_DEGRAD' => 'عطل محتمل: تدهور المروحة',
      'DEFROST_FAIL' => 'عطل محتمل: خلل إذابة الثلج',
      _ => alert.faultType != null ? 'عطل محتمل: ${alert.faultType}' : unavailableLabel,
    };
  }

  String modelSuspectedFaultLabel(MlAlert alert) => modelFaultLabel(alert);

  String rawFaultTypeOrUnavailable(MlAlert alert) =>
      alert.faultType ?? unavailableLabel;

  String modelScoresText(double? partScore, double? codeScore) {
    final part = formatPercentScore(partScore);
    final code = formatPercentScore(codeScore);
    return '$modelScoreLabel: $componentScoreLabel $part • $subtypeScoreLabel $code';
  }

  String stockGuidanceText(FridgePrediction p) {
    if (p.incompleteData) return missingStaleData;
    if (p.mlAlert != null) {
      if (p.mlAlert!.isNormalPrediction) {
        return isAr
            ? 'الخضار والفواكه المجمدة محفوظة بأمان عند درجة التخزين المستهدفة (-18°C).'
            : 'Frozen fruits and vegetables are safely stored at the -18°C target.';
      }
      return isAr
          ? 'احمِ طبليات الخضار والفواكه المجمدة، حافظ على غلق الأبواب وجهز غرفة تبريد بديلة عند الحاجة.'
          : 'Keep cold-room doors sealed to protect frozen produce pallets and prepare backup cold storage if needed.';
    }
    if (!isAr) {
      return p.stockGuidance.isEmpty ? unavailableLabel : p.stockGuidance;
    }
    if (p.isDoorOpenOnly) {
      return 'اقفل باب الثلاجة بإحكام فوراً لمنع دخول الهواء الرطب إلى المخزون المجمد.';
    }
    if (p.level == HealthLevel.healthy) {
      return 'الخضار والفواكه المجمدة محفوظة في درجة حرارة آمنة تماماً (-18°C).';
    }
    final lower = (p.faultType ?? '').toLowerCase();
    if (lower.contains('overheat') ||
        lower.contains('motor') ||
        lower.contains('wear')) {
      return 'انقل أصناف الفاكهة والخضار المجمدة الحساسة لغرفة احتياطية (ثلاجة 04) وتجنب فتح الباب.';
    }
    if (lower.contains('fan')) {
      return 'أبعد كراتين الخضار والفواكه المجمدة عن فتحات توزيع الهواء لحين فحص المروحة.';
    }
    return 'حافظ على غلق الباب بإحكام وجهز غرفة تجميد احتياطية لحماية المخزون.';
  }

  String maintenanceGuidanceText(FridgePrediction p) {
    if (p.incompleteData) return missingStaleData;
    if (p.mlAlert != null) {
      if (p.mlAlert!.isNormalPrediction) {
        return isAr
            ? 'لا يشير تنبؤ الموديل الحالي إلى أي عطل محتمل.'
            : 'No suspected component fault is indicated by this model prediction.';
      }
      final part = modelPartLabel(p.mlAlert!);
      final subtype = modelFaultLabel(p.mlAlert!);
      return isAr
          ? 'افحص مكوّن $part ميدانياً للتحقق من التشخيص المحتمل ($subtype).'
          : 'Inspect $part on site to verify the model prediction ($subtype).';
    }
    if (!isAr) {
      return p.maintenanceGuidance.isEmpty
          ? unavailableLabel
          : p.maintenanceGuidance;
    }
    if (p.isDoorOpenOnly) {
      return 'لا يوجد عطل في الموتور — تم إيقاف الإنذارات الكاذبة لحين غلق الباب.';
    }
    if (p.level == HealthLevel.healthy) {
      return 'تعمل ضمن خط الأساس الصحي (14 يوماً) — لا تحتاج صيانة حالياً.';
    }
    final lower = (p.faultType ?? '').toLowerCase();
    if (lower.contains('overheat') ||
        lower.contains('motor') ||
        lower.contains('wear')) {
      return 'اطلب فني تبريد لفحص الضاغط والتحقق من الاشتباه في التدهور أو التآكل.';
    }
    if (lower.contains('fan')) {
      return 'افحص ريش وسرعة مروحة التبريد للتأكد من سلامة تدفق الهواء.';
    }
    return 'افحص مواسير المكثف ودورة إذابة الثلج للتحقق من سبب الانحراف.';
  }

  // Hardware Telemetry Tiles (1-min ESP32 schema)
  String get liveReadingsTitle => isAr
      ? 'قراءات الحساسات (ESP32 كل 1 دقيقة)'
      : 'Hardware Telemetry (1-min ESP32)';

  String get tempTileLabel =>
      isAr ? 'حرارة الغرفة (ambient_temp_c)' : 'Room Temp (ambient_temp_c)';
  String get powerTileLabel =>
      isAr ? 'القدرة الكهربائية (power_w)' : 'Active Power (power_w)';
  String get pfTileLabel =>
      isAr ? 'معامل القدرة (power_factor)' : 'Power Factor (power_factor)';
  String get fanRpmTileLabel =>
      isAr ? 'سرعة المروحة (fan_rpm)' : 'Fan Speed (fan_rpm)';
  String get vibrationTileLabel =>
      isAr ? 'الاهتزاز (vibration_g)' : 'Vibration (vibration_g)';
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
      ? 'تمت الصيانة وحماية المخزون المجمد بنجاح!'
      : 'Maintenance Done — Alert Cleared!';

  String get beforeLabel => isAr ? 'قبل الصيانة' : 'Before';
  String get afterLabel => isAr ? 'بعد الصيانة' : 'After';

  String protectedStockBanner(int stockEgp, int monthlyEgp) {
    if (isAr) {
      if (stockEgp > 0) {
        return 'تمت حماية خضار وفواكه مجمدة بقيمة ${formatEgp(stockEgp)} وتوفير ${formatEgp(monthlyEgp, perMonth: true)}';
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
      return 'اتصرف خلال ${_translateDurationAr(win)} • حماية مخزون بـ $risk';
    }
    return 'Act within $win • Protect $risk stock';
  }
}
