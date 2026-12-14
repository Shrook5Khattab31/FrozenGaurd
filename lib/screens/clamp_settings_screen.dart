import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../l10n/clamp_strings.dart';
import '../models/clamp_models.dart';
import '../theme/frozenguard_theme.dart';
import 'clamp_state_widgets.dart';

class ClampSettingsScreen extends StatefulWidget {
  const ClampSettingsScreen({
    super.key,
    required this.config,
    required this.lang,
    required this.onSave,
    this.isOffline = false,
    this.viewState = ScreenViewState.ready,
    this.isStale = false,
    this.errorDetail,
    this.onRetry,
  });
  final UnitClampConfig config;
  final AppLang lang;
  final ValueChanged<UnitClampConfig> onSave;
  final bool isOffline;
  final ScreenViewState viewState;
  final bool isStale;
  final String? errorDetail;
  final VoidCallback? onRetry;
  @override
  State<ClampSettingsScreen> createState() => _ClampSettingsScreenState();
}

class _ClampSettingsScreenState extends State<ClampSettingsScreen> {
  late final Map<String, TextEditingController> _fields;
  @override
  void initState() {
    super.initState();
    final c = widget.config;
    _fields = {
      'maxStarts': TextEditingController(text: '${c.maxStartsPerHour}'),
      'absStarts': TextEditingController(text: '${c.absMaxStartsPerHour}'),
      'minRun': TextEditingController(text: '${c.minRunMinutes}'),
      'minOff': TextEditingController(text: '${c.minOffSeconds}'),
      'storageAnchor': TextEditingController(text: '${c.storageAnchorC}'),
      'duty': TextEditingController(text: '${c.dutyDriftPct}'),
      'powerUp': TextEditingController(text: '${c.powerDriftUpPct}'),
      'powerDown': TextEditingController(text: '${c.powerDriftDownPct}'),
    };
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ClampStrings(widget.lang);
    final c = widget.config;
    final title = s.settingsTitle;
    Widget field(String key, String label) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextField(
        controller: _fields[key],
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
    return Directionality(
      textDirection: widget.lang.direction,
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Column(
          children: [
            OfflineAndStaleBanners(
              isOffline: widget.isOffline,
              isStale: widget.isStale,
              staleThresholdMinutes: c.staleMinutes,
              strings: s,
            ),
            Expanded(
              child: ScreenBodyStateView(
                state: widget.viewState,
                strings: s,
                errorDetail: widget.errorDetail,
                onRetry: widget.onRetry,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      key: const Key('settings_hardware_spec_card'),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.hardwareCadenceHeader,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              s.hardwareCadenceSummary,
                              style: const TextStyle(
                                fontSize: 12.5,
                                height: 1.35,
                                color: FrozenGuardTheme.subInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      s.sourcedLimitsHeader,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      c.motorVendorPreset == MotorVendorPreset.copeland
                          ? s.copelandCitation
                          : s.bitzerCitation,
                      style: const TextStyle(color: FrozenGuardTheme.subInk),
                    ),
                    const SizedBox(height: 10),
                    field('maxStarts', s.maxStartsFieldLabel),
                    field('absStarts', s.absMaxStartsFieldLabel),
                    field('minRun', s.minRunFieldLabel),
                    field('minOff', s.minOffFieldLabel),
                    field('storageAnchor', s.storageAnchorFieldLabel),
                    Text(
                      s.storageAnchorCitation,
                      style: const TextStyle(color: FrozenGuardTheme.subInk),
                    ),
                    const Divider(height: 32),
                    Text(
                      s.indicativeHeader,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.chargeSweepNote,
                      style: const TextStyle(color: FrozenGuardTheme.subInk),
                    ),
                    const SizedBox(height: 8),
                    field('duty', s.dutyDriftFieldLabel),
                    field('powerUp', s.powerUpFieldLabel),
                    field('powerDown', s.powerDownFieldLabel),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: () {
                          final maxStarts = int.tryParse(
                            _fields['maxStarts']!.text,
                          );
                          final minRun = double.tryParse(
                            _fields['minRun']!.text,
                          );
                          final absStarts = int.tryParse(
                            _fields['absStarts']!.text,
                          );
                          final minOff = int.tryParse(_fields['minOff']!.text);
                          final storageAnchor = double.tryParse(
                            _fields['storageAnchor']!.text,
                          );
                          final duty = double.tryParse(_fields['duty']!.text);
                          final up = double.tryParse(_fields['powerUp']!.text);
                          final down = double.tryParse(
                            _fields['powerDown']!.text,
                          );
                          if ([
                            maxStarts,
                            minRun,
                            absStarts,
                            minOff,
                            storageAnchor,
                            duty,
                            up,
                            down,
                          ].any((v) => v == null)) {
                            return;
                          }
                          widget.onSave(
                            c.copyWith(
                              maxStartsPerHour: maxStarts,
                              absMaxStartsPerHour: absStarts,
                              minRunMinutes: minRun,
                              minOffSeconds: minOff,
                              storageAnchorC: storageAnchor,
                              dutyDriftPct: duty,
                              powerDriftUpPct: up,
                              powerDriftDownPct: down,
                            ),
                          );
                          Navigator.pop(context);
                        },
                        child: Text(s.saveBtn),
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
