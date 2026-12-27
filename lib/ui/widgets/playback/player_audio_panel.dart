import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../l10n/app_localizations.dart';
import '../../../playback/audio_effects.dart';
import '../../../util/focus/dpad_keys.dart';

/// Sound options for the player: a safe 100-150% volume boost and named
/// equalizer presets. Every choice is a focusable chip so a D-pad or stick can
/// move between them and A/Select applies the highlighted one.
class PlayerAudioPanel extends StatefulWidget {
  const PlayerAudioPanel({
    super.key,
    required this.initialBoostLevel,
    required this.initialPreset,
    required this.boostSupported,
    required this.desktopVolumeMode,
    required this.onBoostLevelChanged,
    required this.onEqualizerChanged,
  });

  final int initialBoostLevel;
  final AudioEqualizerPreset initialPreset;
  final bool boostSupported;

  /// On Windows/Linux the player's own volume carries the boost, while on
  /// Android the native audio pipeline applies a capped gain.
  final bool desktopVolumeMode;
  final ValueChanged<int> onBoostLevelChanged;
  final ValueChanged<AudioEqualizerPreset> onEqualizerChanged;

  @override
  State<PlayerAudioPanel> createState() => _PlayerAudioPanelState();
}

class _PlayerAudioPanelState extends State<PlayerAudioPanel> {
  late int _boostLevel = widget.initialBoostLevel.clamp(
    0,
    maxVolumeBoostLevel,
  );
  late AudioEqualizerPreset _preset = widget.initialPreset;

  void _selectBoost(int level) {
    final next = level.clamp(0, maxVolumeBoostLevel);
    if (next == _boostLevel) return;
    setState(() => _boostLevel = next);
    widget.onBoostLevelChanged(next);
  }

  void _selectPreset(AudioEqualizerPreset preset) {
    if (preset == _preset) return;
    setState(() => _preset = preset);
    widget.onEqualizerChanged(preset);
  }

  String _presetLabel(AppLocalizations l10n, AudioEqualizerPreset preset) =>
      switch (preset) {
        AudioEqualizerPreset.off => l10n.equalizerFlat,
        AudioEqualizerPreset.bass => l10n.equalizerBassBoost,
        AudioEqualizerPreset.vocal => l10n.equalizerVocal,
        AudioEqualizerPreset.movie => l10n.equalizerMovie,
        AudioEqualizerPreset.night => l10n.equalizerNight,
        AudioEqualizerPreset.rock => l10n.equalizerRock,
        AudioEqualizerPreset.jazz => l10n.equalizerJazz,
        AudioEqualizerPreset.classical => l10n.equalizerClassical,
        AudioEqualizerPreset.podcast => l10n.equalizerPodcast,
      };

  IconData _presetIcon(AudioEqualizerPreset preset) => switch (preset) {
    AudioEqualizerPreset.off => Icons.linear_scale_rounded,
    AudioEqualizerPreset.bass => Icons.surround_sound_rounded,
    AudioEqualizerPreset.vocal => Icons.record_voice_over_rounded,
    AudioEqualizerPreset.movie => Icons.movie_rounded,
    AudioEqualizerPreset.night => Icons.nights_stay_rounded,
    AudioEqualizerPreset.rock => Icons.music_note_rounded,
    AudioEqualizerPreset.jazz => Icons.queue_music_rounded,
    AudioEqualizerPreset.classical => Icons.headphones_rounded,
    AudioEqualizerPreset.podcast => Icons.mic_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
      child: FocusTraversalGroup(
        policy: ReadingOrderTraversalPolicy(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _sectionHeader(
              Icons.volume_up_rounded,
              l10n.volumeBoost,
              l10n.volumeBoostDescription,
            ),
            const SizedBox(height: 10),
            if (widget.boostSupported) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var level = 0; level <= maxVolumeBoostLevel; level++)
                    _AudioChoiceChip(
                      label: '${volumeBoostPercentForLevel(level)}%',
                      selected: _boostLevel == level,
                      autofocus: _boostLevel == level,
                      onTap: () => _selectBoost(level),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              _infoNote(
                Icons.shield_outlined,
                widget.desktopVolumeMode
                    ? l10n.volumeBoostDesktopNote
                    : l10n.volumeBoostSafety,
              ),
            ] else
              _infoNote(Icons.info_outline_rounded, l10n.volumeBoostUnavailable),
            const SizedBox(height: 18),
            Container(height: 1, color: Colors.white.withValues(alpha: 0.08)),
            const SizedBox(height: 16),
            _sectionHeader(
              Icons.graphic_eq_rounded,
              l10n.equalizer,
              l10n.equalizerDescription,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in AudioEqualizerPreset.values)
                  _AudioChoiceChip(
                    label: _presetLabel(l10n, preset),
                    icon: _presetIcon(preset),
                    selected: _preset == preset,
                    onTap: () => _selectPreset(preset),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(IconData icon, String title, String subtitle) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 20, color: AppColorScheme.accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.62),
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _infoNote(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: Colors.white.withValues(alpha: 0.52)),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.58),
              fontSize: 11.5,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class _AudioChoiceChip extends StatefulWidget {
  const _AudioChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.autofocus = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final bool autofocus;

  @override
  State<_AudioChoiceChip> createState() => _AudioChoiceChipState();
}

class _AudioChoiceChipState extends State<_AudioChoiceChip> {
  final _focusNode = FocusNode();
  bool _focused = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!mounted) return;
    setState(() => _focused = _focusNode.hasFocus);
    if (_focusNode.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_focusNode.hasFocus) return;
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppColorScheme.accent;
    final active = _focused || _hovered;
    final selected = widget.selected;
    return Focus(
      focusNode: _focusNode,
      autofocus: widget.autofocus,
      onKeyEvent: (_, event) {
        if (!isActivateKey(event)) return KeyEventResult.ignored;
        widget.onTap();
        return KeyEventResult.handled;
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedScale(
            scale: _focused ? 1.04 : 1.0,
            duration: AppMotion.fast,
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 130),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              decoration: BoxDecoration(
                color: selected
                    ? accent.withValues(alpha: 0.24)
                    : Colors.white.withValues(alpha: active ? 0.13 : 0.06),
                borderRadius: AppRadius.circular(12),
                border: Border.all(
                  color: _focused
                      ? accent
                      : (selected
                            ? accent.withValues(alpha: 0.8)
                            : Colors.white.withValues(alpha: 0.13)),
                  width: _focused ? 2 : 1,
                ),
                boxShadow: _focused
                    ? [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.32),
                          blurRadius: 12,
                          spreadRadius: 0.5,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    Icon(
                      widget.icon,
                      size: 16,
                      color: selected || _focused
                          ? Colors.white
                          : Colors.white70,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    widget.label,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.check_rounded, size: 15, color: accent),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
