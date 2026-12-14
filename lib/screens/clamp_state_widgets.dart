import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/clamp_strings.dart';
import '../models/clamp_models.dart';
import '../theme/frozenguard_theme.dart';

class HealthPalette {
  const HealthPalette({
    required this.fg,
    required this.bg,
    required this.border,
    required this.icon,
  });

  final Color fg;
  final Color bg;
  final Color border;
  final IconData icon;
}

HealthPalette paletteForUnitState(UnitHealthState state) {
  switch (state) {
    case UnitHealthState.learning:
      return const HealthPalette(
        fg: Color(0xFF0369A1),
        bg: Color(0xFFE0F2FE),
        border: Color(0xFF7DD3FC),
        icon: Icons.hourglass_top_rounded,
      );
    case UnitHealthState.normal:
      return const HealthPalette(
        fg: Color(0xFF15803D),
        bg: Color(0xFFDCFCE7),
        border: Color(0xFF86EFAC),
        icon: Icons.check_circle_rounded,
      );
    case UnitHealthState.watch:
      return const HealthPalette(
        fg: Color(0xFFC2410C),
        bg: Color(0xFFFFEDD5),
        border: Color(0xFFFDBA74),
        icon: Icons.visibility_rounded,
      );
    case UnitHealthState.actNow:
      return const HealthPalette(
        fg: Color(0xFFB91C1C),
        bg: Color(0xFFFEE2E2),
        border: Color(0xFFFCA5A5),
        icon: Icons.priority_high_rounded,
      );
    case UnitHealthState.unavailable:
      return const HealthPalette(
        fg: Color(0xFF475569),
        bg: Color(0xFFF1F5F9),
        border: Color(0xFFCBD5E1),
        icon: Icons.help_outline_rounded,
      );
  }
}

HealthPalette paletteForSeverity(AlertSeverity severity) {
  switch (severity) {
    case AlertSeverity.info:
      return const HealthPalette(
        fg: Color(0xFF0369A1),
        bg: Color(0xFFE0F2FE),
        border: Color(0xFF7DD3FC),
        icon: Icons.info_outline_rounded,
      );
    case AlertSeverity.warning:
      return const HealthPalette(
        fg: Color(0xFFC2410C),
        bg: Color(0xFFFFEDD5),
        border: Color(0xFFFDBA74),
        icon: Icons.warning_amber_rounded,
      );
    case AlertSeverity.urgent:
      return const HealthPalette(
        fg: Color(0xFFB91C1C),
        bg: Color(0xFFFEE2E2),
        border: Color(0xFFFCA5A5),
        icon: Icons.error_rounded,
      );
  }
}

class HealthStateBadge extends StatelessWidget {
  const HealthStateBadge({
    super.key,
    required this.state,
    required this.strings,
  });

  final UnitHealthState state;
  final ClampStrings strings;

  @override
  Widget build(BuildContext context) {
    final p = paletteForUnitState(state);
    final label = strings.healthStateLabel(state);

    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: p.bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: p.border, width: 1.3),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(p.icon, size: 16, color: p.fg),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: p.fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Top offline / stale status banners shared across every screen.
class OfflineAndStaleBanners extends StatelessWidget {
  const OfflineAndStaleBanners({
    super.key,
    required this.isOffline,
    required this.isStale,
    required this.staleThresholdMinutes,
    required this.strings,
  });

  final bool isOffline;
  final bool isStale;
  final int staleThresholdMinutes;
  final ClampStrings strings;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isOffline)
          Semantics(
            liveRegion: true,
            child: Container(
              key: const Key('banner_offline_state'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: const Color(0xFF1E293B),
              child: Row(
                children: [
                  const Icon(
                    Icons.cloud_off_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      strings.stateOfflineBanner,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (isStale)
          Semantics(
            liveRegion: true,
            child: Container(
              key: const Key('banner_stale_state'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: const Color(0xFFFEF3C7),
              child: Row(
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    size: 18,
                    color: Color(0xFF92400E),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      strings.stateStaleBanner(staleThresholdMinutes),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Full-body accessible view for `loading`, `empty`, and `error` states.
class ScreenBodyStateView extends StatelessWidget {
  const ScreenBodyStateView({
    super.key,
    required this.state,
    required this.strings,
    this.emptyOverride,
    this.errorDetail,
    this.onRetry,
    required this.child,
  });

  final ScreenViewState state;
  final ClampStrings strings;
  final String? emptyOverride;
  final String? errorDetail;
  final VoidCallback? onRetry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    switch (state) {
      case ScreenViewState.loading:
        return Center(
          key: const Key('state_loading_view'),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                const SizedBox(height: 12),
                Text(
                  strings.stateLoadingTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: FrozenGuardTheme.subInk,
                  ),
                ),
              ],
            ),
          ),
        );

      case ScreenViewState.empty:
        return Center(
          key: const Key('state_empty_view'),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.sensors_off_rounded,
                  size: 38,
                  color: FrozenGuardTheme.subInk,
                ),
                const SizedBox(height: 8),
                Text(
                  emptyOverride ?? strings.stateEmptyTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: FrozenGuardTheme.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  strings.stateEmptyBody,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: FrozenGuardTheme.subInk,
                  ),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(strings.retryBtn),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );

      case ScreenViewState.error:
        return Center(
          key: const Key('state_error_view'),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 38,
                  color: FrozenGuardTheme.red,
                ),
                const SizedBox(height: 8),
                Text(
                  strings.stateErrorTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: FrozenGuardTheme.ink,
                  ),
                ),
                if (errorDetail != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    errorDetail!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: FrozenGuardTheme.subInk,
                    ),
                  ),
                ],
                if (onRetry != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      key: const Key('state_error_retry_btn'),
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(strings.retryBtn),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );

      case ScreenViewState.stale:
      case ScreenViewState.offline:
      case ScreenViewState.ready:
        return child;
    }
  }
}

/// Visualises steady power (W) and relative PF against the learned baseline band.
class PowerBaselineBandCard extends StatelessWidget {
  const PowerBaselineBandCard({
    super.key,
    required this.features,
    required this.hasPowerFactor,
    required this.strings,
  });

  final ExtractedClampFeatures features;
  final bool hasPowerFactor;
  final ClampStrings strings;

  @override
  Widget build(BuildContext context) {
    final hasPower = features.hasPowerData;
    final baseW = features.baseline.steadyPowerW;
    final halfBand = math.max(50.0, features.baseline.powerBandHalfWidthW);
    final currW = features.steadyPowerAmbientNormW;
    final lowBand = baseW - halfBand;
    final highBand = baseW + halfBand;

    final minScale = math.min(lowBand * 0.85, currW * 0.92);
    final maxScale = math.max(highBand * 1.15, currW * 1.08);
    final span = math.max(1.0, maxScale - minScale);

    final bandStartFrac = ((lowBand - minScale) / span).clamp(0.0, 1.0);
    final bandEndFrac = ((highBand - minScale) / span).clamp(0.0, 1.0);
    final markerFrac = ((currW - minScale) / span).clamp(0.02, 0.98);
    final outOfBand = hasPower && (currW < lowBand || currW > highBand);

    final pfDelta = features.pfDeltaFromBaseline;
    final pfValueText = features.matchedLoadPf == null
        ? strings.unavailableLabel
        : (pfDelta == null
              ? features.matchedLoadPf!.toStringAsFixed(2)
              : '${features.matchedLoadPf!.toStringAsFixed(2)} (${pfDelta >= 0 ? '+' : ''}${pfDelta.toStringAsFixed(2)})');

    return Semantics(
      label: hasPower
          ? '${strings.steadyPowerLabel}: ${currW.round()} W. ${strings.baselineBandLabel}: ${lowBand.round()}–${highBand.round()} W.'
          : '${strings.steadyPowerLabel}: ${strings.unavailableLabel}.',
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.steadyPowerVsBandTitle,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: FrozenGuardTheme.ink,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _KeyValStat(
                      label: strings.steadyPowerLabel,
                      value: hasPower
                          ? '${currW.round()} W'
                          : strings.unavailableLabel,
                      accent: !hasPower
                          ? FrozenGuardTheme.subInk
                          : (outOfBand
                                ? FrozenGuardTheme.amber
                                : FrozenGuardTheme.green),
                    ),
                  ),
                  Expanded(
                    child: _KeyValStat(
                      label: strings.baselineBandLabel,
                      value: hasPower
                          ? '${lowBand.round()}–${highBand.round()} W'
                          : strings.unavailableLabel,
                      accent: FrozenGuardTheme.subInk,
                    ),
                  ),
                ],
              ),
              if (hasPower) ...[
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    return SizedBox(
                      height: 28,
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          Container(
                            height: 12,
                            width: w,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE2E8F0),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          Positioned(
                            left: w * bandStartFrac,
                            width: math.max(
                              8,
                              w * (bandEndFrac - bandStartFrac),
                            ),
                            child: Container(
                              height: 12,
                              decoration: BoxDecoration(
                                color: FrozenGuardTheme.green.withValues(
                                  alpha: 0.30,
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: FrozenGuardTheme.green,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: (w * markerFrac) - 8,
                            child: Container(
                              width: 16,
                              height: 24,
                              decoration: BoxDecoration(
                                color: outOfBand
                                    ? FrozenGuardTheme.amber
                                    : FrozenGuardTheme.brand,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              if (hasPowerFactor) ...[
                const Divider(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        strings.relativePfLabel,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: FrozenGuardTheme.subInk,
                        ),
                      ),
                    ),
                    if (features.matchedLoadPf != null &&
                        features.powerFactorSource != null) ...[
                      Container(
                        key: const Key('clamp_pf_source_badge'),
                        margin: const EdgeInsetsDirectional.only(end: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color:
                              features.powerFactorSource ==
                                  PowerFactorSource.measured
                              ? const Color(0xFFDCFCE7)
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          strings.powerFactorSourceBadge(
                            features.powerFactorSource,
                          ),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color:
                                features.powerFactorSource ==
                                    PowerFactorSource.measured
                                ? const Color(0xFF166534)
                                : const Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                    Text(
                      pfValueText,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: FrozenGuardTheme.ink,
                      ),
                    ),
                  ],
                ),
              ],
              const Divider(height: 22),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  _MiniTelemetryChip(
                    label: strings.ambientRoomTempLabel,
                    value: features.currentAmbientTempC != null
                        ? '${features.currentAmbientTempC!.toStringAsFixed(1)}°C'
                        : strings.unavailableLabel,
                  ),
                  _MiniTelemetryChip(
                    label: strings.fanRpmLabel,
                    value: features.latestFanRpm != null
                        ? '${features.latestFanRpm!.round()} RPM'
                        : strings.unavailableLabel,
                  ),
                  _MiniTelemetryChip(
                    label: strings.vibrationGLabel,
                    value: features.latestVibrationG != null
                        ? '${features.latestVibrationG!.toStringAsFixed(2)} g'
                        : strings.unavailableLabel,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniTelemetryChip extends StatelessWidget {
  const _MiniTelemetryChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: FrozenGuardTheme.subInk,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: FrozenGuardTheme.ink,
          ),
        ),
      ],
    );
  }
}

class _KeyValStat extends StatelessWidget {
  const _KeyValStat({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: FrozenGuardTheme.subInk,
          ),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
        ),
      ],
    );
  }
}

/// Multi-day Duty (%) and Starts/Hour trend strip card.
class DutyAndStartsTrendCard extends StatelessWidget {
  const DutyAndStartsTrendCard({
    super.key,
    required this.features,
    required this.maxStartsLimit,
    required this.strings,
  });

  final ExtractedClampFeatures features;
  final int maxStartsLimit;
  final ClampStrings strings;

  @override
  Widget build(BuildContext context) {
    final pts = features.trendPoints;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.dutyAndStartsTitle,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: FrozenGuardTheme.ink,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _KeyValStat(
                    label: strings.duty24hLabel,
                    value: '${(features.dutyCycle24h * 100).round()}%',
                    accent: FrozenGuardTheme.brand,
                  ),
                ),
                Expanded(
                  child: _KeyValStat(
                    label: strings.startsPerHrLabel,
                    value:
                        '${features.startsPerHourLastHour.toStringAsFixed(1)} / $maxStartsLimit',
                    accent: features.startsPerHourLastHour > maxStartsLimit
                        ? FrozenGuardTheme.red
                        : FrozenGuardTheme.ink,
                  ),
                ),
              ],
            ),
            if (pts.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: pts.map((pt) {
                  final barH = (pt.dutyPct.clamp(8.0, 100.0) / 100.0) * 52.0;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        children: [
                          Text(
                            '${pt.dutyPct.round()}%',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: FrozenGuardTheme.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: barH,
                            decoration: BoxDecoration(
                              color: FrozenGuardTheme.brand.withValues(
                                alpha: 0.8,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            pt.label,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: FrozenGuardTheme.subInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 24-hour Defrost signature strip card.
class DefrostStripCard extends StatelessWidget {
  const DefrostStripCard({
    super.key,
    required this.slots,
    required this.strings,
  });

  final List<DefrostSlotSummary> slots;
  final ClampStrings strings;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.defrostStripTitle,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: FrozenGuardTheme.ink,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: slots.map((slot) {
                final isOk = slot.status == 'normal';
                final color = isOk
                    ? FrozenGuardTheme.green
                    : FrozenGuardTheme.amber;
                return Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 6,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: color.withValues(alpha: 0.5)),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          isOk
                              ? Icons.check_circle_outline_rounded
                              : Icons.warning_amber_rounded,
                          size: 18,
                          color: color,
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            strings.defrostStatusLabel(slot.status),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                        ),
                        Text(
                          '${slot.durationMinutes.round()}m',
                          style: const TextStyle(
                            fontSize: 11,
                            color: FrozenGuardTheme.subInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
