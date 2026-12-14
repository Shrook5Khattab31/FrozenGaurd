import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;

import '../models/clamp_models.dart';

/// Offloads 1-minute ESP32 feature extraction to a background Dart Isolate on
/// native platforms (falling back cleanly on Web JS).
class ClampAnalysisWorker {
  const ClampAnalysisWorker._();

  static Future<ExtractedClampFeatures?> extractFeaturesOffIsolate({
    required List<ClampSample> samples,
    required UnitClampConfig config,
    ClampBaseline? existingBaseline,
    DateTime? now,
  }) async {
    if (samples.isEmpty) return null;
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final rawPayload = <String, dynamic>{
      'samples': samples.map((s) => s.toJson()).toList(growable: false),
      'config': config.toJson(),
      if (existingBaseline != null) 'baseline': existingBaseline.toJson(),
      'nowMs': nowMs,
    };

    if (kIsWeb) {
      final resultMap = _computeFeaturesEntryPoint(rawPayload);
      return ExtractedClampFeatures.fromJson(resultMap);
    }

    final resultMap = await Isolate.run<Map<String, dynamic>>(
      () => _computeFeaturesEntryPoint(rawPayload),
    );
    return ExtractedClampFeatures.fromJson(resultMap);
  }
}

double? _effectiveRoomTemp(ClampSample s) {
  if (s.roomTempC != null) return s.roomTempC;
  // In the confirmed single-temp hardware schema, ambient_temp_c reports room temperature.
  if (s.ambientTempC != null && s.ambientTempC! <= 10.0) return s.ambientTempC;
  return null;
}

/// Top-level pure Dart isolate entry point (zero Flutter UI bindings).
Map<String, dynamic> _computeFeaturesEntryPoint(Map<String, dynamic> payload) {
  final rawList = payload['samples'] as List<dynamic>;
  final samples = rawList
      .map((e) => ClampSample.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList()
    ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));

  final config = UnitClampConfig.fromJson(
    Map<String, dynamic>.from(payload['config'] as Map),
  );
  final existingBaseline = payload['baseline'] != null
      ? ClampBaseline.fromJson(
          Map<String, dynamic>.from(payload['baseline'] as Map),
        )
      : null;
  final nowMs = payload['nowMs'] as int;

  final firstTs = samples.first.timestampMs;
  final lastTs = samples.last.timestampMs;
  final spanSeconds = math.max(1, (lastTs - firstTs) ~/ 1000);
  final observedSpanDays = spanSeconds / 86400.0;

  // 1. Data quality: median interval & coverage
  final intervals = <int>[];
  for (var i = 1; i < samples.length; i++) {
    final dt = (samples[i].timestampMs - samples[i - 1].timestampMs) ~/ 1000;
    if (dt > 0) intervals.add(dt);
  }
  final effectiveStepSec =
      intervals.isEmpty ? config.samplingIntervalSec : _medianInt(intervals);
  final expectedCount =
      math.max(1, spanSeconds ~/ math.max(1, effectiveStepSec));
  final coveragePct = ((samples.length / expectedCount) * 100.0).clamp(
    0.0,
    100.0,
  );

  final lastSample = samples.last;
  PowerFactorSource? latestPfSource;
  double? latestFanRpm;
  double? latestVibrationG;
  double? latestPowerW;
  double? latestAmbientC;
  double? latestRoomC;
  var hasDemandSignal = false;

  for (final s in samples.reversed) {
    latestPfSource ??= s.powerFactorSource;
    latestFanRpm ??= s.fanRpm;
    latestVibrationG ??= s.vibrationG;
    latestPowerW ??= s.powerW;
    latestAmbientC ??= s.ambientTempC;
    latestRoomC ??= _effectiveRoomTemp(s);
    if (s.coolingDemanded != null) hasDemandSignal = true;
  }

  final validPowerSamples = samples.where((s) => s.powerW != null).toList();
  final hasPowerData = validPowerSamples.isNotEmpty;

  // Strict missing-data guardrail: if power_w is absent across the window,
  // never synthesize healthy steady power or duty defaults.
  if (!hasPowerData) {
    final emptyBaseline = existingBaseline ??
        ClampBaseline(
          steadyPowerW: 0,
          powerBandHalfWidthW: 0,
          nightSteadyPowerW: 0,
          dutyCycleFraction: 0,
          meanRunMinutes: 0,
          pullDownMinutes: 0,
          startsPerHour: 0,
          fanOnlyPowerW: 0,
          defrostCountPerDay: 0,
          meanDefrostMinutes: 0,
          referenceAmbientC: latestAmbientC ?? 28.0,
          learnedDays: 0,
        );
    return ExtractedClampFeatures(
      computedAtMs: nowMs,
      lastSampleAtMs: lastTs,
      observedSpanDays: double.parse(observedSpanDays.toStringAsFixed(2)),
      dataCoveragePct: double.parse(coveragePct.toStringAsFixed(1)),
      isFlatlined: false,
      hasPowerData: false,
      latestPowerW: null,
      steadyPowerAmbientNormW: 0,
      nightBaselinePowerW: 0,
      fanIdlePowerW: 0,
      dutyCycle24h: 0,
      startsPerHourLastHour: 0,
      startsPerHour24hMean: 0,
      meanRunMinutes: 0,
      minRunMinutesObserved: 0,
      minOffSecondsObserved: 0,
      pullDownMinutes: 0,
      recentStepPowerDeltaPct: 0,
      dutyCreepMonotonicDays: 0,
      missedOrTruncatedDefrosts24h: 0,
      zeroCurrentDuringDemandMinutes: 0,
      rapidTripCount: 0,
      sensorContradictionMinutes: 0,
      matchedLoadPf: lastSample.powerFactor,
      powerFactorSource: latestPfSource,
      inrushRatio: null,
      inrushMeasurable: false,
      currentRoomTempC: latestRoomC,
      currentAmbientTempC: lastSample.ambientTempC ?? latestAmbientC,
      latestFanRpm: lastSample.fanRpm ?? latestFanRpm,
      latestVibrationG: lastSample.vibrationG ?? latestVibrationG,
      hasCoolingDemandSignal: hasDemandSignal,
      roomTempStable: false,
      baseline: emptyBaseline,
      defrostStrip: const [],
      trendPoints: const [],
    ).toJson();
  }

  // Stuck / flatline detector over recent 25 valid power samples
  var isFlatlined = false;
  if (validPowerSamples.length >= 25) {
    final recent = validPowerSamples.sublist(validPowerSamples.length - 25);
    final p0 = recent.first.powerW!;
    if (p0 > 0 && recent.every((s) => (s.powerW! - p0).abs() < 0.01)) {
      isFlatlined = true;
    }
  }

  // Split early baseline window (first minBaselineDays or early portion) vs recent 24h
  final recent24hCutoff = lastTs - (24 * 3600 * 1000);
  final baselineCutoff = firstTs + (config.minBaselineDays * 86400 * 1000);
  final baselineSamples = validPowerSamples
      .where((s) => s.timestampMs <= math.min(baselineCutoff, recent24hCutoff))
      .toList();
  final effectiveBaselinePool = baselineSamples.length >= 20
      ? baselineSamples
      : validPowerSamples.sublist(
          0,
          math.max(1, (validPowerSamples.length * 0.5).floor()),
        );

  final recent24hSamples = validPowerSamples
      .where((s) => s.timestampMs >= recent24hCutoff)
      .toList();
  final activeWindow =
      recent24hSamples.length >= 6 ? recent24hSamples : validPowerSamples;

  final baseline = existingBaseline ??
      _buildBaselineFromPool(
        effectiveBaselinePool,
        config: config,
        learnedDays: observedSpanDays,
      );

  // 2. Ambient-normalised steady power & night baseline on active 24h window
  final steadyPowersNorm = <double>[];
  final nightPowers = <double>[];
  final fanIdlePowers = <double>[];
  final matchedPfs = <double>[];
  final allObservedPfs = <double>[];
  final inrushRatios = <double>[];

  for (final s in activeWindow) {
    final pw = s.powerW!;
    if (config.hasPowerFactor && s.powerFactor != null) {
      allObservedPfs.add(s.powerFactor!);
    }
    final isCompressorOn = pw >= config.compressorOnThresholdWatts;
    if (isCompressorOn) {
      final ambFactor =
          (config.hasAmbientTempSensor &&
              s.ambientTempC != null &&
              s.ambientTempC! > 10.0)
          ? (1.0 + ((s.ambientTempC! - baseline.referenceAmbientC) * 0.012))
          : 1.0;
      final normW = pw / math.max(0.7, ambFactor);
      steadyPowersNorm.add(normW);

      final localHour = s.timestamp.hour;
      if (localHour >= 0 && localHour < 5) {
        nightPowers.add(pw);
      }

      if (config.hasPowerFactor &&
          s.powerFactor != null &&
          (normW - baseline.steadyPowerW).abs() <=
              baseline.steadyPowerW * 0.18) {
        matchedPfs.add(s.powerFactor!);
      }

      if (s.peakInrushW != null && pw > 0) {
        inrushRatios.add(s.peakInrushW! / pw);
      }
    } else if (pw >= config.standbyCutoffWatts) {
      fanIdlePowers.add(pw);
    }
  }

  final steadyPowerNormW = steadyPowersNorm.isEmpty
      ? 0.0
      : _percentile(steadyPowersNorm, 0.45);
  final nightPowerW = nightPowers.isEmpty
      ? baseline.nightSteadyPowerW
      : _medianDouble(nightPowers);
  final fanIdleW = fanIdlePowers.isEmpty ? 0.0 : _medianDouble(fanIdlePowers);

  // 3. Cycle segmentation (honors ESP32 internal high-rate start/run counters when present)
  final cycleStats = _analyzeCycles(activeWindow, config, lastTs);

  // 4. Abrupt step change check (last 4h vs preceding 16h)
  final stepCutoff = lastTs - (4 * 3600 * 1000);
  final prevCutoff = lastTs - (20 * 3600 * 1000);
  final last4hOn = activeWindow
      .where(
        (s) =>
            s.timestampMs >= stepCutoff &&
            s.powerW! >= config.compressorOnThresholdWatts,
      )
      .map((s) => s.powerW!)
      .toList();
  final prev16hOn = activeWindow
      .where(
        (s) =>
            s.timestampMs >= prevCutoff &&
            s.timestampMs < stepCutoff &&
            s.powerW! >= config.compressorOnThresholdWatts,
      )
      .map((s) => s.powerW!)
      .toList();
  double stepDeltaPct = 0.0;
  if (last4hOn.length >= 4 && prev16hOn.length >= 6) {
    final pRecent = _percentile(last4hOn, 0.45);
    final pBefore = _percentile(prev16hOn, 0.45);
    if (pBefore > 0) {
      stepDeltaPct = ((pRecent - pBefore) / pBefore) * 100.0;
    }
  }

  // 5. Defrost signature strip over last 24h
  final defrostResult = _analyzeDefrostSignatures(activeWindow, config, lastTs);

  // 6. Daily trend points & monotonic duty creep across days
  final dailyTrends = _buildDailyTrends(validPowerSamples, config, baseline);
  var monotonicCreepDays = 0;
  if (dailyTrends.length >= 3) {
    for (var i = 1; i < dailyTrends.length; i++) {
      if (dailyTrends[i].dutyPct > dailyTrends[i - 1].dutyPct + 1.5) {
        monotonicCreepDays += 1;
      } else {
        monotonicCreepDays = 0;
      }
    }
  }

  // 7. Zero current during cooling demand & rapid trip detection (R7) + Sensor contradiction (R9)
  final tailCutoff = lastTs - (90 * 60 * 1000);
  final tailSamples = validPowerSamples
      .where((s) => s.timestampMs >= tailCutoff)
      .toList();
  double zeroCurrentDemandMin = 0.0;
  var rapidTrips = 0;
  double contradictionMin = 0.0;

  for (var i = 1; i < tailSamples.length; i++) {
    final prev = tailSamples[i - 1];
    final curr = tailSamples[i];
    final dtMin = math.max(
      0.0,
      (curr.timestampMs - prev.timestampMs) / 60000.0,
    );
    if (dtMin > 20) continue;

    final currPw = curr.powerW!;
    final prevPw = prev.powerW!;
    final currRoom = _effectiveRoomTemp(curr);
    final prevRoom = _effectiveRoomTemp(prev);

    final isCompressorOff = currPw < config.compressorOnThresholdWatts;
    final roomWarm = config.hasRoomTempSensor &&
        currRoom != null &&
        currRoom > (config.storageAnchorC + 1.8);
    final demanded = (curr.coolingDemanded ?? false) || roomWarm;

    if (isCompressorOff && demanded) {
      zeroCurrentDemandMin += dtMin;
    }

    if (prevPw >= config.compressorOnThresholdWatts &&
        currPw < config.standbyCutoffWatts &&
        demanded &&
        dtMin <= 2.0) {
      rapidTrips += 1;
    }

    final invalidPf = curr.powerFactor != null &&
        (curr.powerFactor! > 1.02 || curr.powerFactor! < 0.0);
    final coolingWithoutPower = currPw < 20.0 &&
        prevRoom != null &&
        currRoom != null &&
        (currRoom < prevRoom - 0.12) &&
        currRoom < config.storageAnchorC;
    if (invalidPf || coolingWithoutPower) {
      contradictionMin += dtMin;
    }
  }

  var roomStable = true;
  final roomTemps = activeWindow
      .map(_effectiveRoomTemp)
      .whereType<double>()
      .toList();
  if (roomTemps.length >= 6) {
    final medianRoom = _medianDouble(roomTemps);
    roomStable = (medianRoom - config.storageAnchorC).abs() <= 2.2;
  }

  final inrushMeasurable =
      inrushRatios.isNotEmpty || config.samplingIntervalSec <= 2;

  final chosenPfList = matchedPfs.isNotEmpty ? matchedPfs : allObservedPfs;

  final features = ExtractedClampFeatures(
    computedAtMs: nowMs,
    lastSampleAtMs: lastTs,
    observedSpanDays: double.parse(observedSpanDays.toStringAsFixed(2)),
    dataCoveragePct: double.parse(coveragePct.toStringAsFixed(1)),
    isFlatlined: isFlatlined,
    hasPowerData: true,
    latestPowerW: lastSample.powerW ?? latestPowerW,
    steadyPowerAmbientNormW: double.parse(steadyPowerNormW.toStringAsFixed(1)),
    nightBaselinePowerW: double.parse(nightPowerW.toStringAsFixed(1)),
    fanIdlePowerW: double.parse(fanIdleW.toStringAsFixed(1)),
    dutyCycle24h: double.parse(cycleStats.dutyFraction.toStringAsFixed(3)),
    startsPerHourLastHour: double.parse(
      cycleStats.startsLastHour.toStringAsFixed(1),
    ),
    startsPerHour24hMean: double.parse(
      cycleStats.starts24hMean.toStringAsFixed(1),
    ),
    meanRunMinutes: double.parse(cycleStats.meanRunMinutes.toStringAsFixed(1)),
    minRunMinutesObserved: double.parse(
      cycleStats.minRunMinutes.toStringAsFixed(2),
    ),
    minOffSecondsObserved: double.parse(
      cycleStats.minOffSeconds.toStringAsFixed(1),
    ),
    pullDownMinutes: double.parse(
      cycleStats.pullDownMinutes.toStringAsFixed(1),
    ),
    recentStepPowerDeltaPct: double.parse(stepDeltaPct.toStringAsFixed(1)),
    dutyCreepMonotonicDays: monotonicCreepDays,
    missedOrTruncatedDefrosts24h: defrostResult.missedOrTruncatedCount,
    zeroCurrentDuringDemandMinutes: double.parse(
      zeroCurrentDemandMin.toStringAsFixed(1),
    ),
    rapidTripCount: rapidTrips,
    sensorContradictionMinutes: double.parse(
      contradictionMin.toStringAsFixed(1),
    ),
    matchedLoadPf: chosenPfList.isEmpty
        ? null
        : double.parse(_medianDouble(chosenPfList).toStringAsFixed(3)),
    powerFactorSource: lastSample.powerFactorSource ??
        latestPfSource ??
        (chosenPfList.isNotEmpty ? config.defaultPowerFactorSource : null),
    inrushRatio: inrushRatios.isEmpty
        ? null
        : double.parse(_medianDouble(inrushRatios).toStringAsFixed(2)),
    inrushMeasurable: inrushMeasurable,
    currentRoomTempC: _effectiveRoomTemp(lastSample) ?? latestRoomC,
    currentAmbientTempC: lastSample.ambientTempC,
    latestFanRpm: lastSample.fanRpm ?? latestFanRpm,
    latestVibrationG: lastSample.vibrationG ?? latestVibrationG,
    hasCoolingDemandSignal: hasDemandSignal,
    roomTempStable: roomStable,
    baseline: baseline,
    defrostStrip: defrostResult.slots,
    trendPoints: dailyTrends,
  );

  return features.toJson();
}

ClampBaseline _buildBaselineFromPool(
  List<ClampSample> pool, {
  required UnitClampConfig config,
  required double learnedDays,
}) {
  final ambList = pool
      .where((s) => s.ambientTempC != null && s.ambientTempC! > 10.0)
      .map((s) => s.ambientTempC!)
      .toList();
  final refAmbient = ambList.isEmpty ? 28.0 : _medianDouble(ambList);

  final onPowers = <double>[];
  final nightPowers = <double>[];
  final fanPowers = <double>[];
  final pfs = <double>[];
  final inrushes = <double>[];

  for (final s in pool) {
    final pw = s.powerW;
    if (pw == null) continue;
    if (pw >= config.compressorOnThresholdWatts) {
      final ambFactor =
          (config.hasAmbientTempSensor &&
              s.ambientTempC != null &&
              s.ambientTempC! > 10.0)
          ? (1.0 + ((s.ambientTempC! - refAmbient) * 0.012))
          : 1.0;
      onPowers.add(pw / math.max(0.7, ambFactor));
      if (s.timestamp.hour >= 0 && s.timestamp.hour < 5) {
        nightPowers.add(pw);
      }
      if (s.powerFactor != null &&
          s.powerFactor! > 0.1 &&
          s.powerFactor! <= 1.0) {
        pfs.add(s.powerFactor!);
      }
      if (s.peakInrushW != null && pw > 0) {
        inrushes.add(s.peakInrushW! / pw);
      }
    } else if (pw >= config.standbyCutoffWatts) {
      fanPowers.add(pw);
    }
  }

  final steadyW = onPowers.isEmpty ? 2200.0 : _percentile(onPowers, 0.45);
  final cycles = _analyzeCycles(pool, config, pool.last.timestampMs);

  return ClampBaseline(
    steadyPowerW: double.parse(steadyW.toStringAsFixed(1)),
    powerBandHalfWidthW: double.parse((steadyW * 0.045).toStringAsFixed(1)),
    nightSteadyPowerW: double.parse(
      (nightPowers.isEmpty ? steadyW * 0.94 : _medianDouble(nightPowers))
          .toStringAsFixed(1),
    ),
    dutyCycleFraction: double.parse(
      (cycles.dutyFraction > 0 ? cycles.dutyFraction : 0.50).toStringAsFixed(3),
    ),
    meanRunMinutes: double.parse(
      (cycles.meanRunMinutes > 0 ? cycles.meanRunMinutes : 17.0)
          .toStringAsFixed(1),
    ),
    pullDownMinutes: double.parse(
      (cycles.pullDownMinutes > 0 ? cycles.pullDownMinutes : 19.0)
          .toStringAsFixed(1),
    ),
    startsPerHour: double.parse(
      (cycles.starts24hMean > 0 ? cycles.starts24hMean : 1.8)
          .toStringAsFixed(1),
    ),
    fanOnlyPowerW: double.parse(
      (fanPowers.isEmpty ? config.fanStepWatts : _medianDouble(fanPowers))
          .toStringAsFixed(1),
    ),
    matchedLoadPf: pfs.isEmpty
        ? null
        : double.parse(_medianDouble(pfs).toStringAsFixed(3)),
    inrushRatio: inrushes.isEmpty
        ? null
        : double.parse(_medianDouble(inrushes).toStringAsFixed(2)),
    defrostCountPerDay:
        24.0 / math.max(1.0, config.expectedDefrostIntervalHours),
    meanDefrostMinutes: 22.0,
    referenceAmbientC: double.parse(refAmbient.toStringAsFixed(1)),
    learnedDays: double.parse(learnedDays.toStringAsFixed(2)),
  );
}

class _CycleMetrics {
  const _CycleMetrics({
    required this.dutyFraction,
    required this.startsLastHour,
    required this.starts24hMean,
    required this.meanRunMinutes,
    required this.minRunMinutes,
    required this.minOffSeconds,
    required this.pullDownMinutes,
  });

  final double dutyFraction;
  final double startsLastHour;
  final double starts24hMean;
  final double meanRunMinutes;
  final double minRunMinutes;
  final double minOffSeconds;
  final double pullDownMinutes;
}

_CycleMetrics _analyzeCycles(
  List<ClampSample> window,
  UnitClampConfig config,
  int lastTs,
) {
  final valid = window.where((s) => s.powerW != null).toList();
  if (valid.length < 2) {
    return const _CycleMetrics(
      dutyFraction: 0.0,
      startsLastHour: 0.0,
      starts24hMean: 0.0,
      meanRunMinutes: 0.0,
      minRunMinutes: 0.0,
      minOffSeconds: 0.0,
      pullDownMinutes: 0.0,
    );
  }

  double totalOnSec = 0;
  double totalWindowSec = 0;
  var starts24h = 0;
  var startsLast1h = 0;
  var esp32Starts24h = 0;
  var esp32StartsLast1h = 0;
  double esp32RunSecLast1h = 0;
  var hasEsp32Counters = false;
  final last1hCutoff = lastTs - 3600 * 1000;

  final runDurationsSec = <double>[];
  final offDurationsSec = <double>[];
  final recent1hRunDurationsSec = <double>[];

  var inOnRun = valid.first.powerW! >= config.compressorOnThresholdWatts;
  var segmentStartMs = valid.first.timestampMs;

  for (var i = 1; i < valid.length; i++) {
    final prev = valid[i - 1];
    final curr = valid[i];
    final dtSec =
        math.max(0.0, (curr.timestampMs - prev.timestampMs) / 1000.0);
    if (dtSec <= 1800) {
      totalWindowSec += dtSec;
      if (curr.esp32RunSeconds != null) {
        hasEsp32Counters = true;
        final clampedRun = curr.esp32RunSeconds!.clamp(0.0, dtSec);
        totalOnSec += clampedRun;
        if (curr.timestampMs >= last1hCutoff) {
          esp32RunSecLast1h += clampedRun;
        }
      } else if (prev.powerW! >= config.compressorOnThresholdWatts) {
        totalOnSec += dtSec;
      }
    }

    if (curr.esp32StartsCount != null) {
      hasEsp32Counters = true;
      esp32Starts24h += curr.esp32StartsCount!;
      if (curr.timestampMs >= last1hCutoff) {
        esp32StartsLast1h += curr.esp32StartsCount!;
      }
    }

    final nowOn = curr.powerW! >= config.compressorOnThresholdWatts;
    if (nowOn != inOnRun) {
      final segSec =
          math.max(0.0, (curr.timestampMs - segmentStartMs) / 1000.0);
      if (inOnRun) {
        if (segSec > 0) {
          runDurationsSec.add(segSec);
          if (curr.timestampMs >= last1hCutoff) {
            recent1hRunDurationsSec.add(segSec);
          }
        }
      } else {
        if (segSec > 0) offDurationsSec.add(segSec);
        starts24h += 1;
        if (curr.timestampMs >= last1hCutoff) {
          startsLast1h += 1;
        }
      }
      inOnRun = nowOn;
      segmentStartMs = curr.timestampMs;
    }
  }

  final effectiveStartsLast1h = hasEsp32Counters && esp32StartsLast1h > startsLast1h
      ? esp32StartsLast1h
      : startsLast1h;
  final effectiveStarts24h = hasEsp32Counters && esp32Starts24h > starts24h
      ? esp32Starts24h
      : starts24h;

  final duty = totalWindowSec > 0
      ? (totalOnSec / totalWindowSec).clamp(0.0, 1.0)
      : 0.0;
  final hoursSpan = math.max(1.0, totalWindowSec / 3600.0);
  final meanRunMin = runDurationsSec.isEmpty
      ? (effectiveStarts24h > 0
            ? (totalOnSec / 60.0) / effectiveStarts24h
            : (totalOnSec / 60.0))
      : (_medianDouble(runDurationsSec) / 60.0);

  final minRunPool = recent1hRunDurationsSec.isNotEmpty
      ? recent1hRunDurationsSec
      : runDurationsSec;
  var minRunMin = minRunPool.isEmpty
      ? 0.0
      : (minRunPool.reduce(math.min) / 60.0);
  if (hasEsp32Counters && esp32StartsLast1h > 0 && esp32RunSecLast1h > 0) {
    final esp32AvgMin = (esp32RunSecLast1h / 60.0) / esp32StartsLast1h;
    if (minRunMin == 0.0 || esp32AvgMin < minRunMin) {
      minRunMin = esp32AvgMin;
    }
  }

  final minOffSec =
      offDurationsSec.isEmpty ? 0.0 : offDurationsSec.reduce(math.min);
  final pullDownMin = runDurationsSec.isEmpty
      ? meanRunMin
      : (_percentile(runDurationsSec, 0.75) / 60.0);

  return _CycleMetrics(
    dutyFraction: duty,
    startsLastHour: effectiveStartsLast1h.toDouble(),
    starts24hMean: effectiveStarts24h / hoursSpan,
    meanRunMinutes: meanRunMin,
    minRunMinutes: minRunMin,
    minOffSeconds: minOffSec,
    pullDownMinutes: pullDownMin,
  );
}

class _DefrostAnalysis {
  const _DefrostAnalysis({
    required this.slots,
    required this.missedOrTruncatedCount,
  });

  final List<DefrostSlotSummary> slots;
  final int missedOrTruncatedCount;
}

_DefrostAnalysis _analyzeDefrostSignatures(
  List<ClampSample> window,
  UnitClampConfig config,
  int lastTs,
) {
  final intervalMs = (config.expectedDefrostIntervalHours * 3600 * 1000)
      .round();
  final slotCount = math.max(
    1,
    (24.0 / config.expectedDefrostIntervalHours).round(),
  );
  final slots = <DefrostSlotSummary>[];
  var anomalies = 0;

  for (var idx = slotCount - 1; idx >= 0; idx--) {
    final slotEnd = lastTs - (idx * intervalMs);
    final slotStart = slotEnd - intervalMs;
    final slice = window
        .where(
          (s) =>
              s.powerW != null &&
              s.timestampMs >= slotStart &&
              s.timestampMs <= slotEnd,
        )
        .toList();
    if (slice.length < 4) continue;

    double dipMinutes = 0;
    var sawDip = false;
    var sawPeakAfterDip = false;
    int? dipTs;

    for (var i = 1; i < slice.length; i++) {
      final prev = slice[i - 1];
      final curr = slice[i];
      final dtMin = math.max(
        0.0,
        (curr.timestampMs - prev.timestampMs) / 60000.0,
      );
      final pw = curr.powerW!;
      if (pw < config.standbyCutoffWatts) {
        sawDip = true;
        dipTs ??= curr.timestampMs;
        dipMinutes += dtMin;
      } else if (sawDip && pw >= config.compressorOnThresholdWatts * 2.2) {
        sawPeakAfterDip = true;
      }
    }

    String status;
    if (!sawDip || dipMinutes < 3.0) {
      status = 'missed';
      anomalies += 1;
    } else if (dipMinutes < config.minDefrostMinutes || !sawPeakAfterDip) {
      status = 'truncated';
      anomalies += 1;
    } else {
      status = 'normal';
    }

    slots.add(
      DefrostSlotSummary(
        timestampMs: dipTs ?? ((slotStart + slotEnd) ~/ 2),
        durationMinutes: double.parse(dipMinutes.toStringAsFixed(1)),
        hasRecoveryPeak: sawPeakAfterDip,
        status: status,
      ),
    );
  }

  return _DefrostAnalysis(
    slots: slots,
    missedOrTruncatedCount: anomalies,
  );
}

List<TrendPoint> _buildDailyTrends(
  List<ClampSample> allSamples,
  UnitClampConfig config,
  ClampBaseline baseline,
) {
  if (allSamples.isEmpty) return const [];
  final lastTs = allSamples.last.timestampMs;
  final firstTs = allSamples.first.timestampMs;
  final totalDays = math.min(
    5,
    math.max(1, ((lastTs - firstTs) / (86400 * 1000)).ceil()),
  );

  final points = <TrendPoint>[];
  for (var d = totalDays - 1; d >= 0; d--) {
    final bucketEnd = lastTs - (d * 86400 * 1000);
    final bucketStart = bucketEnd - (86400 * 1000);
    final bucket = allSamples
        .where(
          (s) =>
              s.powerW != null &&
              s.timestampMs >= bucketStart &&
              s.timestampMs <= bucketEnd,
        )
        .toList();
    if (bucket.length < 4) continue;

    final onPowers = <double>[];
    final pfs = <double>[];
    for (final s in bucket) {
      final pw = s.powerW!;
      if (pw >= config.compressorOnThresholdWatts) {
        final ambFactor =
            (config.hasAmbientTempSensor &&
                s.ambientTempC != null &&
                s.ambientTempC! > 10.0)
            ? (1.0 +
                  ((s.ambientTempC! - baseline.referenceAmbientC) * 0.012))
            : 1.0;
        onPowers.add(pw / math.max(0.7, ambFactor));
        if (s.powerFactor != null &&
            s.powerFactor! > 0.1 &&
            s.powerFactor! <= 1.0) {
          pfs.add(s.powerFactor!);
        }
      }
    }
    final cycles = _analyzeCycles(bucket, config, bucketEnd);
    final label = d == 0 ? '24h' : '-${d}d';
    points.add(
      TrendPoint(
        label: label,
        steadyPowerW: double.parse(
          (onPowers.isEmpty ? 0.0 : _percentile(onPowers, 0.45))
              .toStringAsFixed(0),
        ),
        dutyPct: double.parse((cycles.dutyFraction * 100.0).toStringAsFixed(1)),
        startsPerHour: double.parse(cycles.starts24hMean.toStringAsFixed(1)),
        powerFactor: pfs.isEmpty
            ? null
            : double.parse(_medianDouble(pfs).toStringAsFixed(2)),
      ),
    );
  }
  return points;
}

int _medianInt(List<int> values) {
  final copy = List<int>.from(values)..sort();
  return copy[copy.length ~/ 2];
}

double _medianDouble(List<double> values) => _percentile(values, 0.5);

double _percentile(List<double> values, double p) {
  final copy = List<double>.from(values)..sort();
  final idx = ((copy.length - 1) * p).round().clamp(0, copy.length - 1);
  return copy[idx];
}
