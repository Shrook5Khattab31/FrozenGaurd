import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../l10n/clamp_strings.dart';
import '../models/clamp_models.dart';
import 'clamp_state_widgets.dart';

class ClampUnitDetailScreen extends StatelessWidget {
  const ClampUnitDetailScreen({
    super.key,
    required this.unit,
    required this.lang,
    required this.isOffline,
    required this.onOpenAlert,
    this.viewState,
    this.errorDetail,
    this.onRetry,
  });

  final MonitoredStoreUnit unit;
  final AppLang lang;
  final bool isOffline;
  final ValueChanged<RuleDetection> onOpenAlert;
  final ScreenViewState? viewState;
  final String? errorDetail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final strings = ClampStrings(lang);
    final features = unit.features;
    final state =
        viewState ??
        (features == null
            ? ScreenViewState.empty
            : unit.isStale
            ? ScreenViewState.stale
            : ScreenViewState.ready);
    return Directionality(
      textDirection: lang.direction,
      child: Scaffold(
        appBar: AppBar(title: Text(strings.unitName(unit.config))),
        body: Column(
          children: [
            OfflineAndStaleBanners(
              isOffline: isOffline,
              isStale: unit.isStale,
              staleThresholdMinutes: unit.config.staleMinutes,
              strings: strings,
            ),
            Expanded(
              child: ScreenBodyStateView(
                state: state,
                strings: strings,
                errorDetail: errorDetail,
                onRetry: onRetry,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    HealthStateBadge(state: unit.healthState, strings: strings),
                    if (features != null) ...[
                      const SizedBox(height: 12),
                      PowerBaselineBandCard(
                        features: features,
                        hasPowerFactor: unit.config.hasPowerFactor,
                        strings: strings,
                      ),
                      DutyAndStartsTrendCard(
                        features: features,
                        maxStartsLimit: unit.config.maxStartsPerHour,
                        strings: strings,
                      ),
                      DefrostStripCard(
                        slots: features.defrostStrip,
                        strings: strings,
                      ),
                    ],
                    Text(
                      strings.detectionsSectionTitle,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (unit.activeDetections.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(strings.noActiveDetections),
                      )
                    else
                      for (final detection in unit.activeDetections)
                        Card(
                          child: ListTile(
                            minVerticalPadding: 10,
                            title: Text(
                              strings.alertTitle(
                                unit.config,
                                detection.severity,
                              ),
                            ),
                            subtitle: Text(
                              strings.detectionEvidenceSentence(
                                detection,
                                hasAmbientSensor:
                                    unit.config.hasAmbientTempSensor,
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => onOpenAlert(detection),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
