import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../models/cold_room.dart';
import 'auth_service.dart';

abstract class FrozenGuardDatabaseGateway {
  Future<void> upsertUserProfile(AppAuthUser user, {required String langCode});
  Future<List<FridgeUnit>> ensureAndLoadFridges(String uid);
  Stream<List<FridgeUnit>> streamFridges(String uid);
  Future<void> saveFridge(String uid, FridgeUnit fridge);
  Stream<List<EarlyAlertItem>> streamAlerts(String uid);
  Future<void> createAlert(String uid, EarlyAlertItem alert);
  Future<void> markAlertRead(String uid, String alertId);
  Future<void> markAllAlertsRead(String uid, List<EarlyAlertItem> alerts);
  Future<void> createMaintenanceLog({
    required String uid,
    required FridgeUnit fridge,
    required String resolvedFault,
    required int protectedStockEgp,
    required int savedMonthlyEgp,
  });
}

/// Cloud Firestore Enterprise Native Mode service layer (`frozenguard-db` in `me-central1`)
/// matching `firestore.rules` 1-to-1 under `/users/{userId}`.
class FirestoreDatabaseService implements FrozenGuardDatabaseGateway {
  FirestoreDatabaseService({
    FirebaseFirestore? firestore,
    String databaseId = defaultDatabaseId,
  }) : _db = firestore ??
            (databaseId != '(default)'
                ? FirebaseFirestore.instanceFor(
                    app: Firebase.app(),
                    databaseId: databaseId,
                  )
                : FirebaseFirestore.instance);

  static const String defaultDatabaseId = 'frozenguard-db';

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _fridgesCol(String uid) =>
      _userDoc(uid).collection('fridges');

  CollectionReference<Map<String, dynamic>> _alertsCol(String uid) =>
      _userDoc(uid).collection('alerts');

  CollectionReference<Map<String, dynamic>> _logsCol(String uid) =>
      _userDoc(uid).collection('maintenance_logs');

  @override
  Future<void> upsertUserProfile(
    AppAuthUser user, {
    required String langCode,
  }) async {
    await _userDoc(user.uid).set({
      'uid': user.uid,
      'email': user.email,
      'displayName': user.displayName,
      'photoUrl': user.photoUrl,
      'preferredLang': langCode == 'ar' ? 'ar' : 'en',
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<List<FridgeUnit>> ensureAndLoadFridges(String uid) async {
    final snapshot = await _fridgesCol(uid).get();
    if (snapshot.docs.isNotEmpty) {
      final loaded = snapshot.docs.map(_fridgeFromDoc).toList();
      loaded.sort((a, b) => a.unitId.compareTo(b.unitId));
      return loaded;
    }

    // Seed initial 4 fridges & active early alerts on first sign-in
    final initialFridges = buildInitialFridges();
    final batch = _db.batch();
    for (final fridge in initialFridges) {
      batch.set(_fridgesCol(uid).doc(fridge.unitId), _fridgeToFirestore(fridge));
      if (fridge.prediction.isEarlyAlertActive) {
        final alertRef = _alertsCol(uid).doc('seed_${fridge.unitId}');
        batch.set(alertRef, {
          'unitId': fridge.unitId,
          'deviceId': fridge.prediction.deviceId,
          'fridgeTitleEn': fridge.titleEn,
          'fridgeTitleAr': fridge.titleAr,
          'faultType': fridge.prediction.faultType ?? 'Unavailable',
          'timeToAction': fridge.prediction.timeToAction,
          'stockAtRiskEgp': fridge.prediction.stockAtRiskEgp,
          'kind': fridge.prediction.isCritical ? 'critical' : 'warning',
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    }
    await batch.commit();
    return initialFridges;
  }

  @override
  Stream<List<FridgeUnit>> streamFridges(String uid) {
    return _fridgesCol(uid).snapshots().map((snap) {
      final list = snap.docs.map(_fridgeFromDoc).toList();
      list.sort((a, b) => a.unitId.compareTo(b.unitId));
      return list;
    });
  }

  @override
  Future<void> saveFridge(String uid, FridgeUnit fridge) async {
    await _fridgesCol(uid).doc(fridge.unitId).set(_fridgeToFirestore(fridge));
  }

  @override
  Stream<List<EarlyAlertItem>> streamAlerts(String uid) {
    return _alertsCol(uid).snapshots().map((snap) {
      final items = snap.docs.map(_alertFromDoc).toList();
      // Client-side sort avoids composite index requirements
      items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return items;
    });
  }

  @override
  Future<void> createAlert(String uid, EarlyAlertItem alert) async {
    await _alertsCol(uid).doc(alert.id).set({
      'unitId': alert.unitId,
      'deviceId': alert.deviceId,
      'fridgeTitleEn': alert.fridgeTitleEn,
      'fridgeTitleAr': alert.fridgeTitleAr,
      'faultType': alert.faultType ?? 'Unavailable',
      'timeToAction': alert.timeToAction,
      'stockAtRiskEgp': alert.stockAtRiskEgp,
      'kind': _alertKindToString(alert.kind),
      'isRead': alert.isRead,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> markAlertRead(String uid, String alertId) async {
    await _alertsCol(uid).doc(alertId).update({'isRead': true});
  }

  @override
  Future<void> markAllAlertsRead(String uid, List<EarlyAlertItem> alerts) async {
    final unread = alerts.where((a) => !a.isRead).toList();
    if (unread.isEmpty) return;
    final batch = _db.batch();
    for (final item in unread) {
      batch.update(_alertsCol(uid).doc(item.id), {'isRead': true});
    }
    await batch.commit();
  }

  @override
  Future<void> createMaintenanceLog({
    required String uid,
    required FridgeUnit fridge,
    required String resolvedFault,
    required int protectedStockEgp,
    required int savedMonthlyEgp,
  }) async {
    await _logsCol(uid).add({
      'unitId': fridge.unitId,
      'deviceId': fridge.prediction.deviceId,
      'fridgeTitleEn': fridge.titleEn,
      'resolvedFault': resolvedFault,
      'protectedStockEgp': protectedStockEgp,
      'savedMonthlyEgp': savedMonthlyEgp,
      'completedAt': FieldValue.serverTimestamp(),
    });
  }

  Map<String, dynamic> _fridgeToFirestore(FridgeUnit fridge) {
    final p = fridge.prediction;
    final validSeverity = const {'healthy', 'warning', 'critical', 'info'}
            .contains(p.severity)
        ? p.severity
        : 'warning';

    return {
      'unitId': fridge.unitId,
      'deviceId': p.deviceId,
      'titleEn': fridge.titleEn,
      'titleAr': fridge.titleAr,
      'goodsEn': fridge.goodsEn,
      'goodsAr': fridge.goodsAr,
      'nominalTempC': fridge.nominalTempC,
      'nominalAmps': fridge.nominalAmps,
      'isPrimaryLiveUnit': fridge.isPrimaryLiveUnit,
      'online': p.online,
      'healthScore': p.healthScore.clamp(0, 100),
      'severity': validSeverity,
      'faultType': p.faultType ?? 'Unavailable',
      'confidence': p.confidence,
      'stockAtRiskEgp': p.stockAtRiskEgp,
      'wastedEgpMonthly': p.wastedEgpMonthly,
      'timeToAction': p.timeToAction,
      'stockGuidance': p.stockGuidance,
      'maintenanceGuidance': p.maintenanceGuidance,
      'telemetry': p.telemetry.toFirestoreLegacyMap(
        fallbackTempC: fridge.nominalTempC,
      ),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  FridgeUnit _fridgeFromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final unitId = d['unitId'] as String? ?? doc.id;
    final rawTel = d['telemetry'];
    final telMap = rawTel is Map<String, dynamic>
        ? rawTel
        : rawTel is Map
            ? Map<String, dynamic>.from(rawTel)
            : <String, dynamic>{};

    final normalizedGoods = _normalizeProduceGoods(
      unitId: unitId,
      rawGoodsEn: d['goodsEn'] as String?,
      rawGoodsAr: d['goodsAr'] as String?,
    );

    return FridgeUnit(
      unitId: unitId,
      titleEn: d['titleEn'] as String? ?? 'Fridge',
      titleAr: d['titleAr'] as String? ?? 'ثلاجة',
      goodsEn: normalizedGoods.$1,
      goodsAr: normalizedGoods.$2,
      icon: _iconForUnit(unitId),
      nominalTempC: (d['nominalTempC'] as num?)?.toDouble() ?? -18.0,
      nominalAmps: (d['nominalAmps'] as num?)?.toDouble() ?? 12.0,
      isPrimaryLiveUnit: d['isPrimaryLiveUnit'] as bool? ?? false,
      prediction: FridgePrediction(
        unitId: unitId,
        deviceId: d['deviceId'] as String? ?? 'FG-01',
        online: d['online'] as bool? ?? true,
        healthScore: d['healthScore'] is num
            ? (d['healthScore'] as num).round().clamp(0, 100)
            : null,
        severity: d['severity'] as String? ?? 'unknown',
        faultType: d['faultType'] as String?,
        confidence: (d['confidence'] as num?)?.toDouble(),
        stockAtRiskEgp: (d['stockAtRiskEgp'] as num?)?.round() ?? 0,
        wastedEgpMonthly: (d['wastedEgpMonthly'] as num?)?.round() ?? 0,
        timeToAction: d['timeToAction'] as String? ?? '',
        stockGuidance: d['stockGuidance'] as String? ?? '',
        maintenanceGuidance: d['maintenanceGuidance'] as String? ?? '',
        telemetry: SensorTelemetry.fromJson(telMap),
      ),
    );
  }

  EarlyAlertItem _alertFromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data();
    final ts = d['createdAt'];
    final created = ts is Timestamp ? ts.toDate() : DateTime.now();

    return EarlyAlertItem(
      id: doc.id,
      unitId: d['unitId'] as String? ?? 'fridge_01',
      deviceId: d['deviceId'] as String? ?? 'FG-01',
      fridgeTitleEn: d['fridgeTitleEn'] as String? ?? 'Fridge 01',
      fridgeTitleAr: d['fridgeTitleAr'] as String? ?? 'ثلاجة 01',
      faultType: d['faultType'] as String? ?? 'Warning',
      timeToAction: d['timeToAction'] as String? ?? '4 hours',
      stockAtRiskEgp: (d['stockAtRiskEgp'] as num?)?.round() ?? 0,
      kind: _alertKindFromString(d['kind'] as String?),
      timestamp: created,
      isRead: d['isRead'] as bool? ?? false,
    );
  }

  static String _alertKindToString(AlertKind kind) {
    switch (kind) {
      case AlertKind.critical:
        return 'critical';
      case AlertKind.warning:
        return 'warning';
      case AlertKind.doorInfo:
        return 'doorInfo';
    }
  }

  static AlertKind _alertKindFromString(String? raw) {
    switch (raw) {
      case 'critical':
        return AlertKind.critical;
      case 'doorInfo':
        return AlertKind.doorInfo;
      default:
        return AlertKind.warning;
    }
  }

  static (String, String) _normalizeProduceGoods({
    required String unitId,
    required String? rawGoodsEn,
    required String? rawGoodsAr,
  }) {
    final lower = (rawGoodsEn ?? '').trim().toLowerCase();
    const legacyLabels = {
      '',
      'frozen meat',
      'dairy',
      'dairy & cheese',
      'pharma',
      'vaccines & pharma',
      'backup cold room',
      'cold storage',
    };
    if (!legacyLabels.contains(lower)) {
      return (
        rawGoodsEn!.trim(),
        (rawGoodsAr != null && rawGoodsAr.trim().isNotEmpty)
            ? rawGoodsAr.trim()
            : 'خضار وفواكه مجمدة',
      );
    }
    switch (unitId) {
      case 'fridge_01':
        return ('Frozen Strawberries', 'فراولة مجمدة');
      case 'fridge_02':
        return ('Frozen Peas & Sweet Corn', 'بازلاء وذرة حلوة مجمدة');
      case 'fridge_03':
        return ('Frozen Mango & Guava', 'مانجو وجوافة مجمدة');
      case 'fridge_04':
        return ('Frozen Okra & Spinach', 'بامية وسبانخ مجمدة');
      default:
        return ('Frozen Produce', 'خضار وفواكه مجمدة');
    }
  }

  static IconData _iconForUnit(String unitId) {
    switch (unitId) {
      case 'fridge_02':
        return Icons.eco_outlined;
      case 'fridge_03':
        return Icons.spa_outlined;
      case 'fridge_04':
        return Icons.kitchen_rounded;
      default:
        return Icons.ac_unit_rounded;
    }
  }
}
