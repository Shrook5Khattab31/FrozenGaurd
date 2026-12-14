import 'dart:async';

import 'package:flutter/foundation.dart';

import '../l10n/app_strings.dart';
import '../l10n/clamp_strings.dart';
import '../models/clamp_models.dart';
import 'alert_policy_service.dart';
import 'clamp_feature_isolate.dart';
import 'clamp_notification_service.dart';
import 'clamp_reading_source.dart';
import 'clamp_storage_service.dart';
import 'fault_detection_engine.dart';

/// Connects readings -> extraction -> R1-R9 -> alert policy -> notifications
/// and persistence. All state changes run one at a time through [_serial].
class ClampAlertCoordinator extends ChangeNotifier {
  ClampAlertCoordinator({
    required this.uid,
    required this.store,
    required this.notifier,
    this.source,
    this.push,
    this.lang = AppLang.en,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final String uid;
  final ClampStoreGateway store;
  final ClampNotifier notifier;
  final ClampReadingSource? source;
  final PushRegistrationGateway? push;
  final DateTime Function() _clock;
  AppLang lang;

  final Map<String, MonitoredStoreUnit> _units = {};
  final Map<String, RuleDetection> _detections = {};
  final Map<String, List<ClampSample>> _samples = {};
  final Map<String, ClampBaseline?> _baselines = {};
  final Map<String, DateTime> _lastEval = {};
  final Map<String, DateTime> _lastSync = {};
  final List<InterventionEntry> _interventions = [];
  OwnerAlertSettings _settings = const OwnerAlertSettings();
  Future<void> _queue = Future<void>.value();
  Timer? _timer;
  bool _initialLoadDone = false;
  bool _disposed = false;

  bool get isInitializing => !_initialLoadDone;

  OwnerAlertSettings get settings => _settings;

  List<MonitoredStoreUnit> get units => List.unmodifiable(_units.values);

  List<InterventionEntry> get interventions =>
      List.unmodifiable(_interventions);

  ClampSample? latestSampleFor(String unitId) =>
      _samples[unitId]?.isNotEmpty == true ? _samples[unitId]!.last : null;

  UnitClampConfig? configFor(String unitId) => _units[unitId]?.config;

  /// Open and acknowledged detections, most severe and newest first.
  List<RuleDetection> get alerts =>
      _detections.values.where((d) => d.isActiveForDashboard).toList()
        ..sort((a, b) {
          final bySeverity = b.severity.index.compareTo(a.severity.index);
          return bySeverity != 0
              ? bySeverity
              : b.detectedAtMs.compareTo(a.detectedAtMs);
        });

  int get badgeCount => _detections.values
      .where(
        (d) =>
            d.status == DetectionStatus.open &&
            d.severity != AlertSeverity.info,
      )
      .length;

  RuleDetection? get urgentAlert {
    for (final d in alerts) {
      if (d.severity == AlertSeverity.urgent) return d;
    }
    return null;
  }

  Future<void> start() {
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) {
      _serial(() async {
        for (final unitId in _units.keys.toList()) {
          await _evaluate(unitId);
        }
      });
    });
    return _serial(() async {
      try {
        final snapshot = await store.loadInitial(uid);
        _settings = snapshot.settings;
        _interventions
          ..clear()
          ..addAll(snapshot.interventions);
        for (final unit in snapshot.units) {
          _units[unit.config.unitId] = unit;
        }
        for (final d in snapshot.detections) {
          _detections[d.detectionId] = d;
        }
        _initialLoadDone = true;
        _notify();

        final token = await push?.registerDeviceToken();
        // Not while offline: default settings could overwrite the cloud copy.
        if (token != null &&
            token != _settings.fcmToken &&
            !snapshot.fromOfflineCacheOnly) {
          _settings = _settings.copyWith(fcmToken: token);
          await store.saveSettings(uid, _settings);
        }
      } finally {
        if (!_initialLoadDone) {
          _initialLoadDone = true;
          _notify();
        }
      }
    });
  }

  Future<void> setLive(bool live) async {
    final s = source;
    if (s == null) return;
    if (live) {
      await s.connect(onPacket: addPacket, onStateChanged: (_) {});
    } else {
      await s.disconnect();
    }
  }

  Future<void> updateConfig(UnitClampConfig config) => _serial(() async {
    final unit = _units[config.unitId];
    if (unit == null) return;
    final updated = unit.copyWith(config: config);
    _units[config.unitId] = updated;
    await store.saveUnit(uid, updated);
    await _evaluate(config.unitId);
    _notify();
  });

  Future<void> updateSettings(OwnerAlertSettings settings) => _serial(() async {
    _settings = settings;
    await store.saveSettings(uid, settings);
    _notify();
  });

  Future<void> logIntervention(InterventionEntry entry) => _serial(() async {
    await store.saveIntervention(uid, entry);
    _interventions.insert(0, entry);
    if (entry.resetBaseline) {
      _baselines.remove(entry.unitId);
      await store.clearBaseline(uid, entry.unitId);
      final unit = _units[entry.unitId];
      if (unit != null) {
        _units[entry.unitId] = unit.copyWith(
          healthState: UnitHealthState.learning,
          features: null,
        );
        await store.saveUnit(uid, _units[entry.unitId]!);
      }
    }
    _notify();
  });

  Future<void> addPacket(IncomingClampPacket packet) {
    return _serial(() async {
      final unitId = packet.unitId;
      if (!_units.containsKey(unitId)) return;
      (await _samplesFor(unitId)).add(packet.sample);
      final last = _lastEval[unitId];
      if (last == null ||
          _clock().difference(last) >= const Duration(seconds: 30)) {
        await _evaluate(unitId);
      }
    });
  }

  /// Keeps the detection open but stops re-notification and escalation.
  Future<void> acknowledge(String detectionId) {
    return _serial(() async {
      final d = _detections[detectionId];
      if (d == null) return;
      await _commit(AlertPolicyService.acknowledge(d, now: _clock()));
      await _cancel(detectionId);
    });
  }

  /// Mutes this rule on this unit for 7 days. [reason] must not be blank.
  Future<void> dismiss(String detectionId, String reason) {
    return _serial(() async {
      final d = _detections[detectionId];
      if (d == null) return;
      await _commit(
        AlertPolicyService.dismissForSevenDays(
          d,
          reason: reason,
          now: _clock(),
        ),
      );
      await _cancel(detectionId);
    });
  }

  /// Call before sign-out so no scheduled alert outlives the session.
  Future<void> cancelAllNotifications() {
    return _serial(() async {
      for (final id in _detections.keys.toList()) {
        await _cancel(id);
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    final s = source;
    if (s != null) unawaited(s.disconnect());
    super.dispose();
  }

  Future<void> _serial(Future<void> Function() task) {
    return _queue = _queue.then((_) async {
      if (_disposed) return;
      try {
        await task();
      } catch (e) {
        debugPrint('Clamp alerting error: $e');
      }
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<List<ClampSample>> _samplesFor(String unitId) async {
    return _samples[unitId] ??= List<ClampSample>.of(
      await store.loadBufferedSamples(uid, unitId),
    );
  }

  Future<void> _evaluate(String unitId) async {
    final unit = _units[unitId];
    if (unit == null) return;
    var samples = await _samplesFor(unitId);
    if (samples.isEmpty) return;
    samples = List<ClampSample>.of(
      OfflineFirstClampStore.compactSamples(samples),
    );
    _samples[unitId] = samples;

    final now = _clock();
    _lastEval[unitId] = now;
    await store.saveBufferedSamples(uid, unitId, samples);
    final synced = _lastSync[unitId];
    if (synced == null || now.difference(synced).inMinutes >= 5) {
      _lastSync[unitId] = now;
      await store.syncReadingWindow(uid, unitId, samples);
    }

    if (!_baselines.containsKey(unitId)) {
      _baselines[unitId] = await store.loadBaseline(uid, unitId);
    }
    final features = await ClampAnalysisWorker.extractFeaturesOffIsolate(
      samples: samples,
      config: unit.config,
      existingBaseline: _baselines[unitId],
      now: now,
    );
    if (features == null) return;
    // Only a fully learned baseline is frozen.
    if (_baselines[unitId] == null &&
        features.observedSpanDays >= unit.config.minBaselineDays) {
      _baselines[unitId] = features.baseline;
      await store.saveBaseline(uid, unitId, features.baseline);
    }

    final result = FaultDetectionEngine.evaluate(
      config: unit.config,
      features: features,
      existingDetections: _detections.values
          .where((d) => d.unitId == unitId)
          .toList(),
      now: now,
    );
    final updatedUnit = unit.copyWith(
      healthState: result.healthState,
      features: features,
      ruleGates: result.ruleGates,
      isStale: result.isStale,
    );
    _units[unitId] = updatedUnit;
    if (unit.healthState != result.healthState ||
        synced == null ||
        _lastSync[unitId] == now) {
      await store.saveUnit(uid, updatedUnit);
    }

    for (final found in result.detections) {
      final current = AlertPolicyService.applyDeliveredFollowUps(
        found,
        _settings,
        now,
      );
      final decision = AlertPolicyService.evaluateNotification(
        detection: current,
        settings: _settings,
        now: now,
      );
      // Old data never triggers a new push.
      final send = decision.shouldPushNotification && !result.isStale;
      final next = send ? decision.updatedDetection : current;
      await _commit(next);
      if (send) await _push(next, unit.config, now);
    }

    _units[unitId] = _units[unitId]!.copyWith(
      detections: _detections.values.where((d) => d.unitId == unitId).toList(),
    );

    // Conditions no longer measured must not keep alerting from the schedule.
    final firing = result.detections.map((d) => d.detectionId).toSet();
    for (final d in _detections.values.toList()) {
      if (d.unitId == unitId && !firing.contains(d.detectionId)) {
        await _cancelFollowUps(d.detectionId);
      }
    }
    _notify();
  }

  Future<void> _commit(RuleDetection next) async {
    final previous = _detections[next.detectionId];
    _detections[next.detectionId] = next;
    if (previous == null ||
        previous.status != next.status ||
        previous.severity != next.severity ||
        previous.detectedAtMs != next.detectedAtMs ||
        previous.lastNotifiedAtMs != next.lastNotifiedAtMs ||
        previous.escalatedToSecondary != next.escalatedToSecondary) {
      await store.saveDetection(uid, next);
    }
    _notify();
  }

  Future<void> _push(
    RuleDetection d,
    UnitClampConfig config,
    DateTime now,
  ) async {
    final s = ClampStrings(lang);
    final title = s.alertTitle(config, d.severity);
    final body = s.detectionEvidenceSentence(
      d,
      hasAmbientSensor: config.hasAmbientTempSensor,
    );
    final action = s.recommendedActionFor(d.severity);
    final urgent = d.severity == AlertSeverity.urgent;
    final escalateAction = _settings.secondaryContact.isEmpty
        ? action
        : '$action • ${s.escalateTo(_settings.secondaryContact)}';

    await _cancelFollowUps(d.detectionId);
    await notifier.show(
      id: _notificationId(d.detectionId, 0),
      title: title,
      body: body,
      action: d.escalatedToSecondary ? escalateAction : action,
      urgent: urgent,
    );
    final times = AlertPolicyService.followUpTimes(d, _settings);
    for (var i = 0; i < times.length; i++) {
      if (!times[i].isAfter(now)) continue;
      final escalates =
          times[i].millisecondsSinceEpoch - d.detectedAtMs >=
          AlertPolicyService.escalationAfter(d.severity).inMilliseconds;
      await notifier.schedule(
        id: _notificationId(d.detectionId, i + 1),
        at: times[i],
        title: title,
        body: body,
        action: escalates ? escalateAction : action,
        urgent: urgent,
      );
    }
  }

  Future<void> _cancel(String detectionId) async {
    await notifier.cancel(_notificationId(detectionId, 0));
    await _cancelFollowUps(detectionId);
  }

  Future<void> _cancelFollowUps(String detectionId) async {
    await notifier.cancel(_notificationId(detectionId, 1));
    await notifier.cancel(_notificationId(detectionId, 2));
  }

  /// Stable across restarts (unlike String.hashCode) and fits in 32 bits.
  static int _notificationId(String detectionId, int slot) {
    var hash = 0x811c9dc5;
    for (final unit in detectionId.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return 10000 + (hash % 1000000) * 4 + slot;
  }
}
