import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/clamp_fixtures.dart';
import '../models/clamp_models.dart';
import 'firestore_repository.dart';

class ClampPersistedSnapshot {
  const ClampPersistedSnapshot({
    required this.units,
    required this.detections,
    required this.interventions,
    required this.settings,
    required this.fromOfflineCacheOnly,
  });

  final List<MonitoredStoreUnit> units;
  final List<RuleDetection> detections;
  final List<InterventionEntry> interventions;
  final OwnerAlertSettings settings;
  final bool fromOfflineCacheOnly;
}

abstract class ClampStoreGateway {
  Future<ClampPersistedSnapshot> loadInitial(String uid);
  Future<List<ClampSample>> loadBufferedSamples(
    String uid,
    String unitId,
  );
  Future<void> saveBufferedSamples(
    String uid,
    String unitId,
    List<ClampSample> samples,
  );
  Future<void> syncReadingWindow(
    String uid,
    String unitId,
    List<ClampSample> samples,
  );
  Future<ClampBaseline?> loadBaseline(String uid, String unitId);
  Future<void> saveBaseline(String uid, String unitId, ClampBaseline baseline);
  Future<void> clearBaseline(String uid, String unitId);
  Future<void> saveUnit(String uid, MonitoredStoreUnit unit);
  Future<void> saveDetection(String uid, RuleDetection detection);
  Future<void> saveIntervention(String uid, InterventionEntry entry);
  Future<void> saveSettings(String uid, OwnerAlertSettings settings);
}

/// Offline-first storage service:
/// 1. Writes immediately to local `SharedPreferences` ring buffer & cache so the app
///    functions 100% offline.
/// 2. Syncs asynchronously to Cloud Firestore (`frozenguard-db` in `me-central1`).
class OfflineFirstClampStore implements ClampStoreGateway {
  OfflineFirstClampStore({
    FirebaseFirestore? firestore,
    String databaseId = FirestoreDatabaseService.defaultDatabaseId,
    this.enableCloudSync = true,
  }) : _firestore = enableCloudSync
            ? (firestore ??
                (databaseId != '(default)'
                    ? FirebaseFirestore.instanceFor(
                        app: Firebase.app(),
                        databaseId: databaseId,
                      )
                    : FirebaseFirestore.instance))
            : null;

  final FirebaseFirestore? _firestore;
  final bool enableCloudSync;
  static const int maxBufferedSamplesPerUnit = 6000;
  static const int localSchemaVersion = 2;

  /// Keeps the last 3 h at full 1-minute resolution and one sample per 5 minutes
  /// before that for 15 days so the 14-day healthy baseline window is retained.
  static List<ClampSample> compactSamples(List<ClampSample> samples) {
    if (samples.isEmpty) return const [];
    final sorted = List<ClampSample>.of(samples)
      ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
    final newest = sorted.last.timestampMs;
    final fullFrom = newest - const Duration(hours: 3).inMilliseconds;
    final keepFrom = newest - const Duration(days: 15).inMilliseconds;
    final bucketMs = const Duration(minutes: 5).inMilliseconds;
    final out = <ClampSample>[];
    int? lastBucket;
    for (final s in sorted) {
      if (s.timestampMs < keepFrom) continue;
      if (s.timestampMs < fullFrom) {
        final bucket = s.timestampMs ~/ bucketMs;
        if (bucket == lastBucket) continue;
        lastBucket = bucket;
      }
      out.add(s);
    }
    return out.length > maxBufferedSamplesPerUnit
        ? out.sublist(out.length - maxBufferedSamplesPerUnit)
        : out;
  }

  String _unitsKey(String uid) => 'fg_clamp_units_$uid';
  String _detectionsKey(String uid) => 'fg_clamp_detections_$uid';
  String _interventionsKey(String uid) => 'fg_clamp_interventions_$uid';
  String _settingsKey(String uid) => 'fg_clamp_settings_$uid';
  String _samplesKey(String uid, String unitId) =>
      'fg_clamp_samples_${uid}_$unitId';
  String _baselineKey(String uid, String unitId) =>
      'fg_clamp_baseline_${uid}_$unitId';
  String _schemaKey(String uid) => 'fg_clamp_schema_$uid';

  /// v1 -> v2: baselines move out of the cached feature snapshot into their
  /// own key, so they survive a restart with a short sample buffer.
  Future<void> _migrate(SharedPreferences prefs, String uid) async {
    if ((prefs.getInt(_schemaKey(uid)) ?? 1) >= localSchemaVersion) return;
    for (final unit in _decodeLocalUnits(prefs.getString(_unitsKey(uid)))) {
      final features = unit.features;
      if (features != null &&
          features.observedSpanDays >= unit.config.minBaselineDays) {
        await prefs.setString(
          _baselineKey(uid, unit.config.unitId),
          jsonEncode(features.baseline.toJson()),
        );
      }
    }
    await prefs.setInt(_schemaKey(uid), localSchemaVersion);
  }

  DocumentReference<Map<String, dynamic>> _baselineRef(
    String uid,
    String unitId,
  ) =>
      _userRef(uid)
          .collection('clamp_units')
          .doc(unitId)
          .collection('baselines')
          .doc('current');

  DocumentReference<Map<String, dynamic>> _userRef(String uid) =>
      _firestore!.collection('users').doc(uid);

  @override
  Future<ClampPersistedSnapshot> loadInitial(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await _migrate(prefs, uid);

    var localUnits = _decodeLocalUnits(prefs.getString(_unitsKey(uid)));
    var localDetections =
        _decodeLocalDetections(prefs.getString(_detectionsKey(uid)));
    var localInterventions =
        _decodeLocalInterventions(prefs.getString(_interventionsKey(uid)));
    var localSettings =
        _decodeLocalSettings(prefs.getString(_settingsKey(uid)));

    var offlineOnly = !enableCloudSync;

    if (enableCloudSync && _firestore != null) {
      try {
        final unitsSnap = await _userRef(uid)
            .collection('clamp_units')
            .get()
            .timeout(const Duration(seconds: 5));
        if (unitsSnap.docs.isNotEmpty) {
          localUnits = unitsSnap.docs.map(_unitFromCloudDoc).toList()
            ..sort((a, b) => a.config.unitId.compareTo(b.config.unitId));
        }

        final detSnap = await _userRef(uid)
            .collection('detections')
            .get()
            .timeout(const Duration(seconds: 5));
        if (detSnap.docs.isNotEmpty) {
          final cloud = detSnap.docs
              .map((d) {
                final payload = d.data()['payloadJson'] as String?;
                if (payload != null) {
                  return RuleDetection.fromLocalJson(
                    Map<String, dynamic>.from(jsonDecode(payload) as Map),
                  );
                }
                return null;
              })
              .whereType<RuleDetection>()
              .toList();
          // Newest write wins, so an unsynced local dismiss is not lost.
          final byId = {for (final d in localDetections) d.detectionId: d};
          for (final d in cloud) {
            final local = byId[d.detectionId];
            if (local == null || d.updatedAtMs >= local.updatedAtMs) {
              byId[d.detectionId] = d;
            }
          }
          localDetections = byId.values.toList();
        }

        final intSnap = await _userRef(uid)
            .collection('interventions')
            .get()
            .timeout(const Duration(seconds: 5));
        if (intSnap.docs.isNotEmpty) {
          localInterventions = intSnap.docs.map((d) {
            final data = d.data();
            final ts = data['loggedAt'];
            return InterventionEntry(
              interventionId: data['interventionId'] as String? ?? d.id,
              unitId: data['unitId'] as String? ?? 'store_01',
              unitName: data['unitName'] as String? ?? '',
              actionSummary: data['actionSummary'] as String? ?? '',
              notes: data['notes'] as String? ?? '',
              resetBaseline: data['resetBaseline'] as bool? ?? false,
              loggedAtMs: ts is Timestamp
                  ? ts.millisecondsSinceEpoch
                  : DateTime.now().millisecondsSinceEpoch,
            );
          }).toList()
            ..sort((a, b) => b.loggedAtMs.compareTo(a.loggedAtMs));
        }

        final settingsDoc = await _userRef(uid)
            .collection('alert_settings')
            .doc('preferences')
            .get()
            .timeout(const Duration(seconds: 5));
        if (settingsDoc.exists && settingsDoc.data() != null) {
          localSettings = OwnerAlertSettings.fromJson(settingsDoc.data()!);
        }
      } catch (e) {
        offlineOnly = true;
        debugPrint('ClampStore running from local offline cache: $e');
      }
    }

    if (localUnits.isEmpty) {
      localUnits = ClampFixtures.defaultFleetConfigs()
          .map(
            (cfg) => MonitoredStoreUnit(
              config: cfg,
              healthState: UnitHealthState.learning,
            ),
          )
          .toList();
      await _writeLocalUnits(prefs, uid, localUnits);
    }

    // Attach per-unit detections
    final byUnit = <String, List<RuleDetection>>{};
    for (final d in localDetections) {
      byUnit.putIfAbsent(d.unitId, () => []).add(d);
    }
    final mergedUnits = localUnits
        .map((u) => u.copyWith(detections: byUnit[u.config.unitId] ?? const []))
        .toList();

    await _writeLocalUnits(prefs, uid, mergedUnits);
    await _writeLocalDetections(prefs, uid, localDetections);
    await _writeLocalInterventions(prefs, uid, localInterventions);
    await prefs.setString(_settingsKey(uid), jsonEncode(localSettings.toJson()));

    return ClampPersistedSnapshot(
      units: mergedUnits,
      detections: localDetections,
      interventions: localInterventions,
      settings: localSettings,
      fromOfflineCacheOnly: offlineOnly,
    );
  }

  @override
  Future<List<ClampSample>> loadBufferedSamples(
    String uid,
    String unitId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_samplesKey(uid, unitId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => ClampSample.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveBufferedSamples(
    String uid,
    String unitId,
    List<ClampSample> samples,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = compactSamples(samples);
    await prefs.setString(
      _samplesKey(uid, unitId),
      jsonEncode(trimmed.map((s) => s.toJson()).toList(growable: false)),
    );
  }

  @override
  Future<void> syncReadingWindow(
    String uid,
    String unitId,
    List<ClampSample> samples,
  ) async {
    if (!enableCloudSync || _firestore == null || samples.isEmpty) return;
    const hourMs = 3600000;
    final hour =
        samples.map((s) => s.timestampMs).reduce((a, b) => a > b ? a : b) ~/
            hourMs;
    // The previous hour is re-sent so its last minutes are not lost.
    for (final h in [hour - 1, hour]) {
      var window = samples.where((s) => s.timestampMs ~/ hourMs == h).toList()
        ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
      if (window.isEmpty) continue;
      if (window.length > 400) window = window.sublist(window.length - 400);
      unawaited(
        _userRef(uid)
            .collection('clamp_units')
            .doc(unitId)
            .collection('readings')
            .doc('h$h')
            .set({
              'unitId': unitId,
              'startMs': h * hourMs,
              'endMs': window.last.timestampMs,
              'sampleCount': window.length,
              'samplesJson':
                  jsonEncode(window.map((s) => s.toJson()).toList()),
              'updatedAt': FieldValue.serverTimestamp(),
            })
            .catchError((Object e) {
              debugPrint('Offline queue: readings sync deferred ($e)');
            }),
      );
    }
  }

  @override
  Future<ClampBaseline?> loadBaseline(String uid, String unitId) async {
    final prefs = await SharedPreferences.getInstance();
    var raw = prefs.getString(_baselineKey(uid, unitId));
    if (raw == null && enableCloudSync && _firestore != null) {
      try {
        final doc = await _baselineRef(uid, unitId)
            .get()
            .timeout(const Duration(seconds: 5));
        raw = doc.data()?['baselineJson'] as String?;
        if (raw != null) {
          await prefs.setString(_baselineKey(uid, unitId), raw);
        }
      } catch (e) {
        debugPrint('Baseline not available offline: $e');
      }
    }
    if (raw == null) return null;
    try {
      return ClampBaseline.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveBaseline(
    String uid,
    String unitId,
    ClampBaseline baseline,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(baseline.toJson());
    await prefs.setString(_baselineKey(uid, unitId), encoded);
    if (enableCloudSync && _firestore != null) {
      unawaited(
        _baselineRef(uid, unitId)
            .set({
              'unitId': unitId,
              'baselineJson': encoded,
              'learnedDays': baseline.learnedDays,
              'updatedAt': FieldValue.serverTimestamp(),
            })
            .catchError((Object e) {
              debugPrint('Offline queue: baseline sync deferred ($e)');
            }),
      );
    }
  }

  @override
  Future<void> clearBaseline(String uid, String unitId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_baselineKey(uid, unitId));
    await prefs.remove(_samplesKey(uid, unitId));
    if (enableCloudSync && _firestore != null) {
      unawaited(
        _baselineRef(uid, unitId).delete().catchError((Object e) {
          debugPrint('Offline queue: baseline delete deferred ($e)');
        }),
      );
    }
  }

  @override
  Future<void> saveUnit(String uid, MonitoredStoreUnit unit) async {
    final prefs = await SharedPreferences.getInstance();
    final current = _decodeLocalUnits(prefs.getString(_unitsKey(uid)));
    final idx = current.indexWhere((u) => u.config.unitId == unit.config.unitId);
    if (idx >= 0) {
      current[idx] = unit;
    } else {
      current.add(unit);
    }
    await _writeLocalUnits(prefs, uid, current);

    if (enableCloudSync && _firestore != null) {
      unawaited(
        _userRef(uid)
            .collection('clamp_units')
            .doc(unit.config.unitId)
            .set({
              'unitId': unit.config.unitId,
              'configJson': jsonEncode(unit.config.toJson()),
              'healthState': unit.healthState.name,
              'featuresJson': unit.features != null
                  ? jsonEncode(unit.features!.toJson())
                  : null,
              'updatedAt': FieldValue.serverTimestamp(),
            })
            .catchError((Object e) {
              debugPrint('Offline queue: unit sync deferred ($e)');
            }),
      );
    }
  }

  @override
  Future<void> saveDetection(String uid, RuleDetection detection) async {
    final prefs = await SharedPreferences.getInstance();
    final current =
        _decodeLocalDetections(prefs.getString(_detectionsKey(uid)));
    final idx =
        current.indexWhere((d) => d.detectionId == detection.detectionId);
    if (idx >= 0) {
      current[idx] = detection;
    } else {
      current.insert(0, detection);
    }
    await _writeLocalDetections(prefs, uid, current);

    if (enableCloudSync && _firestore != null) {
      unawaited(
        _userRef(uid)
            .collection('detections')
            .doc(detection.detectionId)
            .set({
              'detectionId': detection.detectionId,
              'unitId': detection.unitId,
              'ruleId': detection.ruleId.code,
              'severity': detection.severity.name,
              'status': detection.status.name,
              'payloadJson': jsonEncode(detection.toLocalJson()),
              'mutedUntilMs': detection.mutedUntilMs,
              'dismissReason': detection.dismissReason,
              'updatedAt': FieldValue.serverTimestamp(),
            })
            .catchError((Object e) {
              debugPrint('Offline queue: detection sync deferred ($e)');
            }),
      );
    }
  }

  @override
  Future<void> saveIntervention(String uid, InterventionEntry entry) async {
    final prefs = await SharedPreferences.getInstance();
    final current =
        _decodeLocalInterventions(prefs.getString(_interventionsKey(uid)));
    current.insert(0, entry);
    await _writeLocalInterventions(prefs, uid, current);
    if (entry.resetBaseline) await clearBaseline(uid, entry.unitId);

    if (enableCloudSync && _firestore != null) {
      unawaited(
        _userRef(uid)
            .collection('interventions')
            .doc(entry.interventionId)
            .set({
              'interventionId': entry.interventionId,
              'unitId': entry.unitId,
              'unitName': entry.unitName,
              'actionSummary': entry.actionSummary,
              'notes': entry.notes,
              'resetBaseline': entry.resetBaseline,
              'loggedAt': FieldValue.serverTimestamp(),
            })
            .catchError((Object e) {
              debugPrint('Offline queue: intervention sync deferred ($e)');
            }),
      );
    }
  }

  @override
  Future<void> saveSettings(String uid, OwnerAlertSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey(uid), jsonEncode(settings.toJson()));

    if (enableCloudSync && _firestore != null) {
      unawaited(
        _userRef(uid)
            .collection('alert_settings')
            .doc('preferences')
            .set({
              'quietStartHour': settings.quietStartHour,
              'quietEndHour': settings.quietEndHour,
              'primaryContact': settings.primaryContact,
              'secondaryContact': settings.secondaryContact,
              'fcmToken': settings.fcmToken,
              'onboardingCompleted': settings.onboardingCompleted,
              'updatedAt': FieldValue.serverTimestamp(),
            })
            .catchError((Object e) {
              debugPrint('Offline queue: settings sync deferred ($e)');
            }),
      );
    }
  }

  Future<void> _writeLocalUnits(
    SharedPreferences prefs,
    String uid,
    List<MonitoredStoreUnit> units,
  ) async {
    final encoded = units
        .map(
          (u) => {
            'config': u.config.toJson(),
            'healthState': u.healthState.name,
            if (u.features != null) 'features': u.features!.toJson(),
            if (u.ruleGates.isNotEmpty)
              'ruleGates': u.ruleGates.map((g) => g.toJson()).toList(),
            'isStale': u.isStale,
          },
        )
        .toList();
    await prefs.setString(_unitsKey(uid), jsonEncode(encoded));
  }

  List<MonitoredStoreUnit> _decodeLocalUnits(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((item) {
        final m = Map<String, dynamic>.from(item as Map);
        return MonitoredStoreUnit(
          config: UnitClampConfig.fromJson(
            Map<String, dynamic>.from(m['config'] as Map),
          ),
          healthState: UnitHealthState.fromWire(m['healthState'] as String?),
          features: m['features'] != null
              ? ExtractedClampFeatures.fromJson(
                  Map<String, dynamic>.from(m['features'] as Map),
                )
              : null,
          ruleGates: (m['ruleGates'] as List<dynamic>? ?? const [])
              .map(
                (e) =>
                    RuleGateStatus.fromJson(Map<String, dynamic>.from(e as Map)),
              )
              .toList(),
          isStale: m['isStale'] as bool? ?? false,
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  MonitoredStoreUnit _unitFromCloudDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data();
    final cfgRaw = d['configJson'] as String?;
    final featRaw = d['featuresJson'] as String?;
    return MonitoredStoreUnit(
      config: cfgRaw != null
          ? UnitClampConfig.fromJson(
              Map<String, dynamic>.from(jsonDecode(cfgRaw) as Map),
            )
          : UnitClampConfig(
              unitId: doc.id,
              nameEn: 'Frozen Store',
              nameAr: 'مخزن تجميد',
            ),
      healthState: UnitHealthState.fromWire(d['healthState'] as String?),
      features: featRaw != null && featRaw.isNotEmpty
          ? ExtractedClampFeatures.fromJson(
              Map<String, dynamic>.from(jsonDecode(featRaw) as Map),
            )
          : null,
    );
  }

  Future<void> _writeLocalDetections(
    SharedPreferences prefs,
    String uid,
    List<RuleDetection> list,
  ) async {
    await prefs.setString(
      _detectionsKey(uid),
      jsonEncode(list.map((d) => d.toLocalJson()).toList()),
    );
  }

  List<RuleDetection> _decodeLocalDetections(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map(
            (e) =>
                RuleDetection.fromLocalJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeLocalInterventions(
    SharedPreferences prefs,
    String uid,
    List<InterventionEntry> list,
  ) async {
    await prefs.setString(
      _interventionsKey(uid),
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
  }

  List<InterventionEntry> _decodeLocalInterventions(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map(
            (e) =>
                InterventionEntry.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  OwnerAlertSettings _decodeLocalSettings(String? raw) {
    if (raw == null || raw.isEmpty) return const OwnerAlertSettings();
    try {
      return OwnerAlertSettings.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return const OwnerAlertSettings();
    }
  }
}
