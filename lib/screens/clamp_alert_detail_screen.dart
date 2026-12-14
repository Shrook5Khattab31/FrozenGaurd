import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../l10n/clamp_strings.dart';
import '../models/clamp_models.dart';
import '../models/ml_alert.dart';
import '../theme/frozenguard_theme.dart';
import 'clamp_state_widgets.dart';

class ClampAlertDetailScreen extends StatelessWidget {
  const ClampAlertDetailScreen({
    super.key,
    required this.unitConfig,
    required this.detection,
    required this.lang,
    required this.onAcknowledge,
    required this.onDismissSevenDays,
    this.aiDiagnosis,
    this.viewState = ScreenViewState.ready,
    this.isOffline = false,
    this.isStale = false,
  });

  final UnitClampConfig unitConfig;
  final RuleDetection detection;
  final AppLang lang;
  final VoidCallback onAcknowledge;
  final ValueChanged<String> onDismissSevenDays;
  final MlAlert? aiDiagnosis;
  final ScreenViewState viewState;
  final bool isOffline;
  final bool isStale;

  @override
  Widget build(BuildContext context) {
    final s = ClampStrings(lang);
    final pal = paletteForSeverity(detection.severity);
    final title = s.alertTitle(unitConfig, detection.severity);
    final bodySentence = s.detectionEvidenceSentence(
      detection,
      hasAmbientSensor: unitConfig.hasAmbientTempSensor,
    );
    final actionText = s.recommendedActionFor(detection.severity);

    return Directionality(
      textDirection: lang.direction,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            s.alertDetailTitle,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
        ),
        body: Column(
          children: [
            OfflineAndStaleBanners(
              isOffline: isOffline,
              isStale: isStale,
              staleThresholdMinutes: unitConfig.staleMinutes,
              strings: s,
            ),
            Expanded(
              child: ScreenBodyStateView(
                state: viewState,
                strings: s,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  children: [
                    // Header Banner: Room • Level + Single Evidence Sentence
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: pal.bg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: pal.border, width: 1.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(pal.icon, color: pal.fg, size: 24),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  title,
                                  key: const Key('alert_detail_title'),
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                    color: pal.fg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            s.whatChangedHeader,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: pal.fg,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            bodySentence,
                            key: const Key('alert_detail_body_sentence'),
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: FrozenGuardTheme.ink,
                              height: 1.35,
                            ),
                          ),
                          if (detection.escalatedToSecondary) ...[
                            const SizedBox(height: 10),
                            Text(
                              s.escalatedNotice,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: pal.fg,
                              ),
                            ),
                          ],
                          if (detection.status ==
                              DetectionStatus.acknowledged) ...[
                            const SizedBox(height: 10),
                            Chip(
                              label: Text(s.acknowledgedChip),
                              backgroundColor: Colors.white,
                            ),
                          ],
                          if (detection.status == DetectionStatus.dismissed &&
                              detection.mutedUntilMs != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              s.mutedUntilText(detection.mutedUntilMs!),
                              key: const Key('alert_muted_until_text'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: FrozenGuardTheme.subInk,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Evidence & Provenance Card (Rule-Based Engine R1–R10)
                    Card(
                      key: const Key('alert_rule_observations_card'),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.ruleBasedObservationsHeader,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: FrozenGuardTheme.brand,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              s.evidenceHeader,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    detection.provenance ==
                                        ThresholdProvenance
                                            .unvalidatedIndicative
                                    ? const Color(0xFFFEF3C7)
                                    : const Color(0xFFE0F2FE),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                s.provenanceBadge(detection.provenance),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: FrozenGuardTheme.ink,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              s.ruleNeutralHeadline(detection.ruleId),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final entry
                                in detection.evidenceNumbers.entries)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 3,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      entry.key,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: FrozenGuardTheme.subInk,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      entry.value.toStringAsFixed(1),
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (aiDiagnosis != null) ...[
                      Card(
                        key: const Key('alert_ai_diagnosis_card'),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.aiModelDiagnosisHeader,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                s.suspectedModelPredictionBadge,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: FrozenGuardTheme.amber,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                AppStrings(lang).modelFaultLabel(aiDiagnosis!),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                AppStrings(lang).modelScoresText(
                                  aiDiagnosis!.partScore,
                                  aiDiagnosis!.codeScore,
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: FrozenGuardTheme.subInk,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Recommended Action Card
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.recommendedStepHeader,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: FrozenGuardTheme.subInk,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              actionText,
                              key: const Key('alert_recommended_action'),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: pal.fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Acknowledge (keeps detection open) + Dismiss (7-day rule mute)
                    if (detection.status == DetectionStatus.open) ...[
                      SizedBox(
                        height: 50,
                        width: double.infinity,
                        child: FilledButton.icon(
                          key: const Key('alert_acknowledge_btn'),
                          onPressed: () {
                            onAcknowledge();
                            Navigator.of(context).pop();
                          },
                          icon: const Icon(Icons.check_rounded),
                          label: Text(
                            s.acknowledgeBtn,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (detection.status != DetectionStatus.dismissed)
                      SizedBox(
                        height: 50,
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const Key('alert_dismiss_mute_btn'),
                          onPressed: () => _openDismissDialog(context, s),
                          icon: const Icon(Icons.notifications_off_outlined),
                          label: Text(
                            s.dismissMute7dBtn,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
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

  Future<void> _openDismissDialog(BuildContext context, ClampStrings s) async {
    final reasonCtrl = TextEditingController();
    String? errorMsg;

    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Directionality(
              textDirection: lang.direction,
              child: AlertDialog(
                title: Text(
                  s.dismissReasonDialogTitle,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      key: const Key('dismiss_reason_input'),
                      controller: reasonCtrl,
                      maxLines: 2,
                      maxLength: 500,
                      decoration: InputDecoration(
                        hintText: s.dismissReasonHint,
                        errorText: errorMsg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
                actions: [
                  SizedBox(
                    height: 48,
                    child: TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(s.cancelBtn),
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      key: const Key('confirm_dismiss_7d_btn'),
                      onPressed: () {
                        if (reasonCtrl.text.trim().isEmpty) {
                          setDialogState(
                            () => errorMsg = s.dismissReasonRequired,
                          );
                          return;
                        }
                        Navigator.of(ctx).pop(reasonCtrl.text.trim());
                      },
                      child: Text(s.confirmMuteBtn),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    reasonCtrl.dispose();
    if (reason != null && reason.isNotEmpty) {
      onDismissSevenDays(reason);
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    }
  }
}
