import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../l10n/clamp_strings.dart';
import '../models/clamp_models.dart';
import '../theme/frozenguard_theme.dart';
import 'clamp_state_widgets.dart';

/// Onboarding screen with hardware capability configuration and a live
/// "We are receiving data" current-clamp verification pulse check.
class ClampOnboardingScreen extends StatefulWidget {
  const ClampOnboardingScreen({
    super.key,
    required this.initialConfig,
    required this.lang,
    required this.onToggleLanguage,
    required this.latestLiveSample,
    required this.onSendTestPulse,
    required this.onComplete,
    this.viewState = ScreenViewState.ready,
    this.isOffline = false,
  });

  final UnitClampConfig initialConfig;
  final AppLang lang;
  final VoidCallback onToggleLanguage;
  final ClampSample? latestLiveSample;
  final VoidCallback onSendTestPulse;
  final ValueChanged<UnitClampConfig> onComplete;
  final ScreenViewState viewState;
  final bool isOffline;

  @override
  State<ClampOnboardingScreen> createState() => _ClampOnboardingScreenState();
}

class _ClampOnboardingScreenState extends State<ClampOnboardingScreen> {
  late MeteredLoadScope _loads;
  late MotorVendorPreset _vendor;
  late bool _hasRoomSensor;
  late bool _hasPf;

  @override
  void initState() {
    super.initState();
    _loads = widget.initialConfig.meteredLoads;
    _vendor = widget.initialConfig.motorVendorPreset;
    _hasRoomSensor = widget.initialConfig.hasRoomTempSensor;
    _hasPf = widget.initialConfig.hasPowerFactor;
  }

  @override
  Widget build(BuildContext context) {
    final s = ClampStrings(widget.lang);
    final sample = widget.latestLiveSample;
    final hasPulse = sample != null;

    return Directionality(
      textDirection: widget.lang.direction,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            s.onboardingTitle,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: OutlinedButton(
                  onPressed: widget.onToggleLanguage,
                  child: Text(
                    s.langToggle,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            OfflineAndStaleBanners(
              isOffline: widget.isOffline,
              isStale: widget.viewState == ScreenViewState.stale,
              staleThresholdMinutes: widget.initialConfig.staleMinutes,
              strings: s,
            ),
            Expanded(
              child: ScreenBodyStateView(
                state: widget.viewState,
                strings: s,
                onRetry: widget.onSendTestPulse,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  children: [
                    Text(
                      s.onboardingSubtitle,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: FrozenGuardTheme.subInk,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Live "We are receiving data" check card
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        key: const Key('onboarding_live_check_card'),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: hasPulse
                              ? const Color(0xFFDCFCE7)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: hasPulse
                                ? FrozenGuardTheme.green
                                : FrozenGuardTheme.line,
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  hasPulse
                                      ? Icons.check_circle_rounded
                                      : Icons.sensors_rounded,
                                  size: 26,
                                  color: hasPulse
                                      ? FrozenGuardTheme.green
                                      : FrozenGuardTheme.brand,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    hasPulse
                                        ? s.receivingDataLive
                                        : s.waitingForClampPulse,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: hasPulse
                                          ? const Color(0xFF14532D)
                                          : FrozenGuardTheme.ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (hasPulse) ...[
                              const SizedBox(height: 10),
                              Text(
                                '${sample.powerW != null ? '${sample.powerW!.toStringAsFixed(0)} W' : s.unavailableLabel}'
                                '${sample.powerFactor != null ? ' • PF ${sample.powerFactor!.toStringAsFixed(2)} (${s.powerFactorSourceBadge(sample.powerFactorSource)})' : ''}',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF14532D),
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 48,
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                key: const Key('onboarding_simulate_pulse_btn'),
                                onPressed: widget.onSendTestPulse,
                                icon: const Icon(Icons.bolt_rounded),
                                label: Text(
                                  s.sendTestPulseBtn,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.loadsMeteredLabel,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            RadioGroup<MeteredLoadScope>(
                              groupValue: _loads,
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _loads = value);
                                }
                              },
                              child: Column(
                                children: [
                                  RadioListTile<MeteredLoadScope>(
                                    contentPadding: EdgeInsets.zero,
                                    value: MeteredLoadScope.unverified,
                                    title: Text(s.unverifiedCircuitOption),
                                  ),
                                  RadioListTile<MeteredLoadScope>(
                                    contentPadding: EdgeInsets.zero,
                                    value: MeteredLoadScope.compressorOnly,
                                    title: Text(s.compressorOnlyOption),
                                  ),
                                  RadioListTile<MeteredLoadScope>(
                                    contentPadding: EdgeInsets.zero,
                                    value: MeteredLoadScope.wholeFeed,
                                    title: Text(s.wholeFeedOption),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 20),
                            Text(
                              s.motorPresetLabel,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                SizedBox(
                                  height: 48,
                                  child: ChoiceChip(
                                    label: Text(s.bitzerPresetLabel),
                                    selected:
                                        _vendor == MotorVendorPreset.bitzer,
                                    onSelected: (_) => setState(
                                      () => _vendor = MotorVendorPreset.bitzer,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  height: 48,
                                  child: ChoiceChip(
                                    label: Text(s.copelandPresetLabel),
                                    selected:
                                        _vendor == MotorVendorPreset.copeland,
                                    onSelected: (_) => setState(
                                      () =>
                                          _vendor = MotorVendorPreset.copeland,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 20),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(s.pfSwitchLabel),
                              value: _hasPf,
                              onChanged: (v) => setState(() => _hasPf = v),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(s.roomSensorSwitchLabel),
                              value: _hasRoomSensor,
                              onChanged: (v) =>
                                  setState(() => _hasRoomSensor = v),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: SizedBox(
              height: 52,
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('onboarding_finish_btn'),
                onPressed: () {
                  final updated = widget.initialConfig
                      .applyVendorPreset(_vendor)
                      .copyWith(
                        meteredLoads: _loads,
                        hasPowerFactor: _hasPf,
                        hasRoomTempSensor: _hasRoomSensor,
                      );
                  widget.onComplete(updated);
                },
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(
                  s.finishOnboardingBtn,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
