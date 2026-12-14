import 'package:intl/intl.dart' show DateFormat;

import '../fixtures/clamp_fixtures.dart';
import '../l10n/app_strings.dart';
import '../models/clamp_models.dart';

/// Centralized, cause-agnostic bilingual strings (English + Arabic RTL)
/// with zero hardcoded UI text and zero unsupported physical cause claims.
class ClampStrings {
  const ClampStrings(this.lang);

  final AppLang lang;
  bool get isAr => lang.isAr;

  static final DateFormat _dtFmt = DateFormat('dd MMM HH:mm');

  String get appTitle => 'FrozenGuard';
  String get clampTools => isAr ? 'أدوات المشبك' : 'Clamp tools';
  String get clampOnboardingMenu => isAr ? 'إعداد المشبك' : 'Clamp onboarding';
  String get settingsMenu => isAr ? 'الإعدادات' : 'Settings';
  String get interventionsMenu => isAr ? 'سجل التدخلات' : 'Intervention log';
  String get unitLabel => isAr ? 'الوحدة' : 'Unit';
  String get noClampUnits =>
      isAr ? 'لم تُضف وحدات مشبك بعد.' : 'No clamp units have been added yet.';
  String activeDetectionsCount(int count) =>
      isAr ? '$count ملاحظات نشطة' : '$count active detections';
  String get bitzerPresetLabel =>
      isAr ? 'BITZER (6–8/ساعة، 5 دقائق)' : 'BITZER (6–8/h, 5 min)';
  String get copelandPresetLabel =>
      isAr ? 'Copeland (12/ساعة، 10 ثوانٍ)' : 'Copeland (12/h, 10 s)';
  String get langToggle => isAr ? 'EN' : 'عربي';

  // 4 Unit Health States
  String healthStateLabel(UnitHealthState state) {
    switch (state) {
      case UnitHealthState.learning:
        return isAr ? 'يتعلم خط الأساس' : 'Learning';
      case UnitHealthState.normal:
        return isAr ? 'طبيعي' : 'Normal';
      case UnitHealthState.watch:
        return isAr ? 'تحت الملاحظة' : 'Watch';
      case UnitHealthState.actNow:
        return isAr ? 'تصرف الآن' : 'Act Now';
    }
  }

  String healthStateSemantic(MonitoredStoreUnit unit) {
    final name = unitName(unit.config);
    final st = healthStateLabel(unit.healthState);
    final count = unit.activeDetections.length;
    return isAr
        ? '$name، الحالة: $st، عدد الملاحظات النشطة: $count'
        : '$name, health state: $st, active detections: $count';
  }

  String unitName(UnitClampConfig cfg) => isAr ? cfg.nameAr : cfg.nameEn;

  String severityLabel(AlertSeverity s) {
    switch (s) {
      case AlertSeverity.info:
        return isAr ? 'معلومة' : 'Info';
      case AlertSeverity.warning:
        return isAr ? 'تحذير' : 'Warning';
      case AlertSeverity.urgent:
        return isAr ? 'عاجل' : 'Urgent';
    }
  }

  /// Strict Alert Title: room name followed by severity level.
  String alertTitle(UnitClampConfig unit, AlertSeverity level) =>
      '${unitName(unit)} • ${severityLabel(level)}';

  /// Strict Alert Body: ONE plain sentence with measured numbers, NEVER a cause claim.
  String detectionEvidenceSentence(
    RuleDetection d, {
    bool hasAmbientSensor = true,
  }) {
    final n = d.evidenceNumbers;
    // Without an ambient sensor, no claim about outside temperature is made.
    final similarAir = !hasAmbientSensor
        ? ''
        : (isAr ? ' عند نفس حرارة الجو' : ' at similar outside temperature');
    String f1(String k, [double def = 0]) => (n[k] ?? def).toStringAsFixed(1);
    String f0(String k, [double def = 0]) => (n[k] ?? def).round().toString();

    switch (d.ruleId) {
      case RuleId.r1:
        return isAr
            ? 'القدرة المستقرة أقل من خط الأساس بنسبة ${f1('powerDownPct')}% بينما زاد زمن التشغيل ${f0('dutyUpPct')}% خلال ${f0('days', 5)} أيام$similarAir.'
            : 'Steady power is ${f1('powerDownPct')}% below baseline while run time is up ${f0('dutyUpPct')}% over ${f0('days', 5)} days$similarAir.';
      case RuleId.r2:
        return isAr
            ? 'ارتفعت القدرة المستقرة ${f1('powerUpPct')}% ونسبة التشغيل ${f0('dutyUpPct')}% معاً خلال ${f0('days', 5)} أيام$similarAir.'
            : 'Steady power is up ${f1('powerUpPct')}% and run time is up ${f0('dutyUpPct')}% over ${f0('days', 5)} days$similarAir.';
      case RuleId.r3:
        return isAr
            ? 'تغيرت القدرة فجأة بنسبة ${f1('stepPowerPct')}% ووصلت نسبة التشغيل إلى ${f0('dutyPct')}%.'
            : 'Power shifted abruptly by ${f1('stepPowerPct')}% and run fraction reached ${f0('dutyPct')}%.';
      case RuleId.r4:
        return isAr
            ? 'غاب نمط إذابة الثلج المعتاد أو قصر ${f0('missedDefrosts')} مرات خلال 24 ساعة وزادت نسبة التشغيل ${f0('dutyUpPct')}%.'
            : 'Expected defrost power pattern was absent or shortened ${f0('missedDefrosts')} times in 24 hours, and run time rose ${f0('dutyUpPct')}%.';
      case RuleId.r5:
        return isAr
            ? 'ارتفعت نسبة التشغيل تدريجياً من ${f0('baseDutyPct')}% إلى ${f0('currDutyPct')}% خلال ${f0('days', 3)} أيام مع بقاء القدرة قرب خط الأساس.'
            : 'Run fraction climbed steadily from ${f0('baseDutyPct')}% to ${f0('currDutyPct')}% over ${f0('days', 3)} days while steady power stayed near baseline.';
      case RuleId.r6:
        return isAr
            ? 'زاد زمن السحب والتشغيل ${f0('runTimeUpPct')}% خلال ${f0('days', 5)} أيام بينما تغيرت القدرة المستقرة بنسبة ${f1('powerDeltaPct')}% فقط.'
            : 'Run and pull-down time increased ${f0('runTimeUpPct')}% over ${f0('days', 5)} days while steady power changed by ${f1('powerDeltaPct')}%.';
      case RuleId.r7:
        return isAr
            ? 'لم يُرصد تيار للكباس لمدة ${f0('zeroCurrentMin')} دقيقة أثناء طلب التبريد (${f0('trips')} محاولات تشغيل).'
            : 'No compressor current was detected for ${f0('zeroCurrentMin')} minutes while cooling was demanded (${f0('trips')} trip attempts).';
      case RuleId.r8:
        return isAr
            ? 'بدأ الكباس ${f0('startsPerHr')} مرة/ساعة بأقل زمن تشغيل ${f1('minRunMin')} دقيقة (الحد: ${f0('limitStartsPerHr')}/ساعة و${f1('limitMinRunMin')} دقيقة).'
            : 'Compressor started ${f0('startsPerHr')} times/hour with minimum run time ${f1('minRunMin')} min (limit: ${f0('limitStartsPerHr')}/hr, ${f1('limitMinRunMin')} min).';
      case RuleId.r9:
        if (n.containsKey('pf')) {
          return isAr
              ? 'قرأ المشبك معامل قدرة ${(n['pf']!).toStringAsFixed(2)} عند ${f0('powerW')} واط، وهو خارج النطاق الصالح.'
              : 'The clamp reported a power factor of ${(n['pf']!).toStringAsFixed(2)} at ${f0('powerW')} W, outside the valid range.';
        }
        if (n.containsKey('flatSamples')) {
          return isAr
              ? 'لم تتغير قراءة القدرة (${f0('powerW')} واط) خلال آخر ${f0('flatSamples')} قراءة.'
              : 'The clamp power reading stayed at ${f0('powerW')} W across the last ${f0('flatSamples')} samples.';
        }
        return isAr
            ? 'تعارضت قراءات الحساسات مع إشارة القدرة الكهربائية لمدة ${f0('contradictionMin')} دقيقة.'
            : 'Sensor readings contradicted the clamp power signal for ${f0('contradictionMin')} minutes.';
    }
  }

  /// Neutral, signal-based headline (never claims a root cause).
  String ruleNeutralHeadline(RuleId rule) {
    switch (rule) {
      case RuleId.r1:
        return isAr
            ? 'R1 • انخفاض القدرة مع ارتفاع زمن التشغيل'
            : 'R1 • Power below baseline with rising run time';
      case RuleId.r2:
        return isAr
            ? 'R2 • ارتفاع القدرة ونسبة التشغيل معاً'
            : 'R2 • Power and duty rising together';
      case RuleId.r3:
        return isAr
            ? 'R3 • تغير مفاجئ في القدرة ونسبة التشغيل'
            : 'R3 • Step shift in power and rising duty';
      case RuleId.r4:
        return isAr
            ? 'R4 • تغير نمط إذابة الثلج وارتفاع التشغيل'
            : 'R4 • Defrost signature anomaly then rising duty';
      case RuleId.r5:
        return isAr
            ? 'R5 • صعود مستمر في نسبة التشغيل'
            : 'R5 • Steady multi-day duty rise';
      case RuleId.r6:
        return isAr
            ? 'R6 • تراجع زمن السحب أسرع من تغير القدرة'
            : 'R6 • Run-time capacity proxy drifting faster than power';
      case RuleId.r7:
        return isAr
            ? 'R7 • انعدام التيار أثناء طلب التبريد'
            : 'R7 • No current detected during cooling demand';
      case RuleId.r8:
        return isAr
            ? 'R8 • تكرر التشغيل والإيقاف القصير'
            : 'R8 • Frequent starts / short run cycle';
      case RuleId.r9:
        return isAr
            ? 'R9 • تعارض بين الإشارات (معلومة فقط)'
            : 'R9 • Signal or sensor inconsistency (info only)';
    }
  }

  String recommendedActionFor(AlertSeverity severity) {
    switch (severity) {
      case AlertSeverity.urgent:
        return isAr ? 'اتصل بفني فوراً' : 'Call a technician now';
      case AlertSeverity.warning:
        return isAr ? 'احجز فحص فني' : 'Book an inspection';
      case AlertSeverity.info:
        return isAr
            ? 'راجع تثبيت مشبك التيار وحساس الحرارة عند الزيارة القادمة'
            : 'Verify clamp placement and temperature sensor wiring';
    }
  }

  String provenanceBadge(ThresholdProvenance p) {
    switch (p) {
      case ThresholdProvenance.sourcedBitzer:
        return isAr ? 'موثق: BITZER' : 'Sourced: BITZER';
      case ThresholdProvenance.sourcedCopeland:
        return isAr ? 'موثق: Copeland' : 'Sourced: Copeland';
      case ThresholdProvenance.sourcedStorageAnchor:
        return isAr
            ? 'موثق: مرجع تخزين -18°C'
            : 'Sourced: -18 °C Storage Anchor';
      case ThresholdProvenance.sourcedRefrigerantLimit:
        return isAr ? 'موثق: حد طرد/تحميص' : 'Sourced: Discharge / Superheat';
      case ThresholdProvenance.unvalidatedIndicative:
        return isAr
            ? 'إرشادي غير مُتحقق (قابل للتعديل)'
            : 'Unvalidated / Indicative (Editable)';
    }
  }

  // 5 Required Screen States
  String get stateLoadingTitle => isAr
      ? 'جاري قراءة وتحليل بيانات المشبك...'
      : 'Loading & analysing clamp readings...';
  String get stateEmptyTitle =>
      isAr ? 'لا توجد قراءات مسجلة بعد' : 'No clamp readings received yet';
  String get stateEmptyBody => isAr
      ? 'تحقق من توصيل مشبك التيار أو اختر سيناريو محاكاة لاختبار القواعد.'
      : 'Connect your current clamp stream or load a test fixture below.';
  String stateStaleBanner(int min) => isAr
      ? 'بيانات قديمة: لم تصل قراءة جديدة منذ أكثر من $min دقيقة.'
      : 'Stale data: last clamp reading is more than $min minutes old.';
  String get stateOfflineBanner => isAr
      ? 'وضع عدم الاتصال: يتم العرض والحفظ محلياً وستتم المزامنة تلقائياً.'
      : 'Offline mode: working from local cache; changes sync when back online.';
  String get stateErrorTitle =>
      isAr ? 'تعذر معالجة قراءات المشبك' : 'Could not process clamp readings';
  String get retryBtn => isAr ? 'إعادة المحاولة' : 'Retry';

  // Onboarding
  String get onboardingTitle =>
      isAr ? 'إعداد مراقبة مشبك التيار' : 'Current Clamp Setup';
  String get onboardingSubtitle => isAr
      ? 'إعداد مشبك تيار واحد لاكتشاف الانحرافات مبكراً بدون ادعاءات غير مدعومة.'
      : 'Configure one current clamp for early drift detection without unsupported claims.';
  String get receivingDataLive =>
      isAr ? 'نحن نستقبل البيانات الآن ✓' : 'We are receiving data ✓';
  String get waitingForClampPulse => isAr
      ? 'في انتظار أول قراءة من المشبك...'
      : 'Waiting for live clamp pulse...';
  String get sendTestPulseBtn =>
      isAr ? 'إرسال نبضة اختبار الآن' : 'Simulate clamp pulse';
  String get finishOnboardingBtn =>
      isAr ? 'فتح لوحة المراقبة' : 'Continue to Dashboard';
  String get loadsMeteredLabel =>
      isAr ? 'الأحمال المقاسة بالمشبك' : 'Loads metered on clamp';
  String get wholeFeedOption => isAr
      ? 'خط الوحدة بالكامل (كباس + مراوح + سخان)'
      : 'Whole feed (compressor + fans + defrost)';
  String get compressorOnlyOption => isAr ? 'الكباس فقط' : 'Compressor only';
  String get motorPresetLabel =>
      isAr ? 'مرجع حدود الموتور (موثق)' : 'Motor limit source';
  String get roomSensorSwitchLabel => isAr
      ? 'يوجد حساس حرارة داخل الغرفة (-18°C)'
      : 'Room temperature sensor installed (-18 °C anchor)';
  String get pfSwitchLabel => isAr
      ? 'المشبك يقيس معامل القدرة (PF)'
      : 'Clamp reports Power Factor (PF)';

  // Dashboard & Fixture Selector
  String get dashboardUnitsTitle =>
      isAr ? 'حالة غرف التجميد' : 'Cold-Store Units';
  String get sourceSelectorLabel => isAr
      ? 'مصدر القراءات / اختبار القواعد:'
      : 'Reading source / rule fixtures:';
  String get liveMqttChip => isAr ? 'MQTT مباشر' : 'Live MQTT';
  String get forceOfflineChip => isAr ? 'اختبار بدون إنترنت' : 'Offline state';
  String get forceEmptyChip => isAr ? 'اختبار فارغ' : 'Empty state';
  String get forceErrorChip => isAr ? 'اختبار خطأ' : 'Error state';

  String fixtureLabel(ClampFixtureScenario s) {
    switch (s) {
      case ClampFixtureScenario.learning:
        return isAr ? 'تعلم (<3 أيام)' : 'Learning (<3d)';
      case ClampFixtureScenario.normal:
        return isAr ? 'طبيعي' : 'Normal';
      case ClampFixtureScenario.r1FallingPowerRisingDuty:
        return 'R1';
      case ClampFixtureScenario.r2PowerAndDutyRising:
        return 'R2';
      case ClampFixtureScenario.r3AbruptPowerFanStep:
        return 'R3';
      case ClampFixtureScenario.r4DefrostMissing:
        return 'R4';
      case ClampFixtureScenario.r5SteadyDutyCreep:
        return 'R5';
      case ClampFixtureScenario.r6CapacityDegradingFasterThanPower:
        return 'R6';
      case ClampFixtureScenario.r7ZeroCurrentOnDemand:
        return 'R7';
      case ClampFixtureScenario.r8ShortCycling:
        return 'R8';
      case ClampFixtureScenario.r9SensorInconsistency:
        return 'R9';
      case ClampFixtureScenario.staleStream:
        return isAr ? 'بيانات قديمة' : 'Stale';
    }
  }

  // Unit Detail
  String get steadyPowerVsBandTitle => isAr
      ? 'القدرة المستقرة ومعامل القدرة مقابل خط الأساس'
      : 'Steady Power & PF vs Baseline Band';
  String get dutyAndStartsTitle => isAr
      ? 'اتجاه نسبة التشغيل وعدد مرات البدء/ساعة'
      : 'Duty Cycle & Starts/Hour Trends';
  String get defrostStripTitle => isAr
      ? 'شريط دورات إذابة الثلج (آخر 24 ساعة)'
      : 'Defrost Signature Strip (Last 24h)';
  String get secondaryFeaturesTitle => isAr
      ? 'مؤشرات إضافية وجودة البيانات'
      : 'Secondary Clamp Features & Data Quality';
  String get detectionsSectionTitle =>
      isAr ? 'الانحرافات المرصودة' : 'Detections';
  String get noActiveDetections => isAr
      ? 'لا توجد انحرافات مرصودة خارج خط الأساس.'
      : 'No detections outside baseline.';
  String get steadyPowerLabel => isAr ? 'القدرة المستقرة' : 'Steady power';
  String get baselineBandLabel => isAr ? 'نطاق خط الأساس' : 'Baseline band';
  String get relativePfLabel => isAr
      ? 'معامل القدرة النسبي (مقارنة بالأساس فقط)'
      : 'Power factor (relative to baseline only)';
  String get duty24hLabel => isAr ? 'نسبة التشغيل (24 س)' : '24h duty fraction';
  String get startsPerHrLabel => isAr ? 'مرات البدء / ساعة' : 'Starts / hour';
  String get meanRunLabel => isAr ? 'متوسط زمن التشغيل' : 'Mean run time';
  String get pullDownLabel => isAr ? 'زمن السحب' : 'Pull-down time';
  String get nightBaselineLabel => isAr ? 'خط أساس الليل' : 'Night baseline';
  String get inrushLabel => isAr ? 'تيار البدء اللحظي' : 'Start-up inrush';
  String get inrushUnavailable => isAr
      ? 'غير متاح بمعدل القياس الحالي'
      : 'Unavailable at sampling interval';
  String get coverageLabel => isAr ? 'جودة التغطية' : 'Data coverage';

  String defrostStatusLabel(String status) {
    switch (status) {
      case 'missed':
        return isAr ? 'غائبة' : 'Absent';
      case 'truncated':
        return isAr ? 'مبتورة' : 'Short';
      default:
        return isAr ? 'طبيعية' : 'Normal';
    }
  }

  // Alert Detail
  String get alertDetailTitle => isAr ? 'تفاصيل التنبيه' : 'Alert Detail';
  String get whatChangedHeader =>
      isAr ? 'ماذا تغير في الإشارة؟' : 'What Changed';
  String get evidenceHeader =>
      isAr ? 'الأرقام المقاسة والدليل' : 'Measured Evidence';
  String get recommendedStepHeader =>
      isAr ? 'الإجراء الموصى به' : 'Recommended Action';
  String get acknowledgeBtn => isAr
      ? 'تأكيد الاستلام (يبقي الملاحظة مفتوحة)'
      : 'Acknowledge (Keep Open)';
  String get acknowledgedChip => isAr ? 'تم تأكيد الاستلام' : 'Acknowledged';
  String get dismissMute7dBtn =>
      isAr ? 'تجاهل وكتم القاعدة 7 أيام' : 'Dismiss & Mute Rule 7 Days';
  String get dismissReasonDialogTitle =>
      isAr ? 'سبب كتم هذه القاعدة لمدة 7 أيام' : 'Reason for 7-Day Rule Mute';
  String get dismissReasonHint => isAr
      ? 'مثال: تحميل بضاعة موسمي كبير / صيانة مجدولة'
      : 'e.g. Heavy seasonal loading / technician already booked';
  String get dismissReasonRequired =>
      isAr ? 'يرجى كتابة سبب قبل الكتم.' : 'A reason is required to dismiss.';
  String get cancelBtn => isAr ? 'إلغاء' : 'Cancel';
  String get confirmMuteBtn => isAr ? 'تأكيد الكتم 7 أيام' : 'Mute for 7 Days';
  String mutedUntilText(int ms) => isAr
      ? 'مكتومة حتى ${_dtFmt.format(DateTime.fromMillisecondsSinceEpoch(ms))}'
      : 'Muted until ${_dtFmt.format(DateTime.fromMillisecondsSinceEpoch(ms))}';
  String escalateTo(String contact) =>
      isAr ? 'تواصل مع: $contact' : 'Contact: $contact';
  String get escalatedNotice => isAr
      ? 'تم التصعيد إلى جهة الاتصال الاحتياطية لعدم التأكيد في المهلة.'
      : 'Escalated to secondary contact after unacknowledged window.';

  // Intervention Log
  String get interventionsTitle =>
      isAr ? 'سجل التدخلات والصيانة' : 'Intervention Log';
  String get addInterventionBtn => isAr ? 'تسجيل تدخل فني' : 'Log Intervention';
  String get emptyInterventions => isAr
      ? 'لا توجد تدخلات فنية مسجلة بعد.'
      : 'No technician interventions logged yet.';
  String get actionSummaryField =>
      isAr ? 'ملخص الإجراء المنفذ' : 'Work performed summary';
  String get notesField => isAr ? 'ملاحظات إضافية' : 'Technician notes';
  String get resetBaselineSwitch => isAr
      ? 'إعادة تعلم خط الأساس بعد الإصلاح'
      : 'Reset baseline learning after repair';
  String get saveBtn => isAr ? 'حفظ' : 'Save';

  // Settings
  String get settingsTitle =>
      isAr ? 'الإعدادات والحدود' : 'Settings & Thresholds';
  String get sourcedLimitsHeader => isAr
      ? 'حدود موثقة المصدر (قابلة للتعديل)'
      : 'Sourced Limits (Editable, Cited)';
  String get bitzerCitation => isAr
      ? 'مرجع BITZER للعائلة المذكورة في دليل التشغيل: 6–8 مرات بدء/ساعة، و5 دقائق كزمن تشغيل أدنى مرغوب. تحقق من طراز الضاغط.'
      : 'Source — BITZER operating instructions for the covered family: 6–8 starts/hour, 5 min desired minimum run. Verify the compressor model.';
  String get copelandCitation => isAr
      ? 'مرجع Copeland للضواغط الترددية: حتى 12 دورة/ساعة وأقل توقف موصى به 10 ثوانٍ. تحقق من طراز الضاغط.'
      : 'Source — Copeland reciprocating compressor guidance: up to 12 cycles/hour and 10 s recommended minimum off. Verify the compressor model.';
  String get storageAnchorCitation => isAr
      ? 'مرجع التخزين المجمد: -18°C (سماحية 3°C تخص النقل والتجزئة وليس المخازن).'
      : 'Storage anchor: -18 °C (3 °C tolerance applies to transport/retail, not storage).';
  String get indicativeHeader => isAr
      ? 'قواعد إرشادية غير مُتحققة (إعدادات فقط)'
      : 'Indicative Rules of Thumb (Unvalidated Config Only)';
  String get chargeSweepNote => isAr
      ? 'ملاحظة إرشادية: شحنة 80% أعطت سعة أقل 13.6% وقدرة أقل 3.1% وكفاءة أقل 11%.'
      : 'Indicative reference: 80% charge sweep showed -13.6% capacity, -3.1% power, -11% EER.';
  String get dutyDriftFieldLabel => isAr
      ? 'انحراف نسبة التشغيل (%) [غير مُتحقق]'
      : 'Duty drift threshold (%) [Unvalidated]';
  String get powerUpFieldLabel => isAr
      ? 'ارتفاع القدرة المستقرة (%) [غير مُتحقق]'
      : 'Steady power rise (%) [Unvalidated]';
  String get powerDownFieldLabel => isAr
      ? 'انخفاض القدرة المستقرة (%) [غير مُتحقق]'
      : 'Steady power drop (%) [Unvalidated]';
  String get maxStartsFieldLabel =>
      isAr ? 'أقصى مرات بدء / ساعة' : 'Max starts / hour';
  String get minRunFieldLabel =>
      isAr ? 'أقل زمن تشغيل (دقيقة)' : 'Minimum run time (min)';
  String get minOffFieldLabel =>
      isAr ? 'أقل زمن توقف (ثانية)' : 'Minimum off time (sec)';
  String get absMaxStartsFieldLabel =>
      isAr ? 'حد بدء عاجل / ساعة' : 'Urgent starts ceiling / hour';
  String get storageAnchorFieldLabel =>
      isAr ? 'مرجع التخزين (°C)' : 'Storage reference (°C)';
  String get quietHoursHeader =>
      isAr ? 'ساعات الهدوء وجهات التصعيد' : 'Quiet Hours & Escalation Contacts';
  String get quietHoursNote => isAr
      ? 'ساعات الهدوء 22:00–06:00 تؤجل التحذيرات؛ التنبيهات العاجلة تتجاوزها دائماً.'
      : 'Quiet hours (22:00–06:00) hold warnings; urgent alerts always bypass.';
  String get primaryContactLabel =>
      isAr ? 'جهة الاتصال الأساسية' : 'Primary contact (phone / email)';
  String get secondaryContactLabel => isAr
      ? 'جهة الاتصال الاحتياطية (للتصعيد)'
      : 'Secondary escalation contact';
  String get rerunOnboardingBtn => isAr
      ? 'إعادة فحص استقبال بيانات المشبك'
      : 'Re-run live clamp onboarding check';
  String get settingsSavedSnack => isAr
      ? 'تم حفظ الإعدادات وتحديث التقييم'
      : 'Settings saved and detections re-evaluated';

  String formatTimestamp(int ms) =>
      _dtFmt.format(DateTime.fromMillisecondsSinceEpoch(ms));
}
