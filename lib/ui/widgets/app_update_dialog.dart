import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/android_apk_installer.dart';
import '../../data/services/app_update_service.dart';
import '../../l10n/app_localizations.dart';
import '../../util/focus/dpad_keys.dart';

/// Checks for an update and shows the clean update prompt or a status snackbar.
Future<void> checkAndShowUpdateResult(BuildContext context) async {
  final result = await GetIt.instance<AppUpdateService>()
      .checkForUpdateNowDetailed();
  if (!context.mounted) return;

  final update = result.update;
  if (update != null) {
    await showAppUpdateDialog(context, update);
    return;
  }

  final l10n = AppLocalizations.of(context);
  final message = switch (result.status) {
    DesktopUpdateCheckStatus.upToDate => l10n.youAreUpToDate,
    DesktopUpdateCheckStatus.checkFailed => l10n.couldNotCheckForUpdates,
    DesktopUpdateCheckStatus.unsupportedPlatform =>
      l10n.updateChecksNotSupported,
    DesktopUpdateCheckStatus.managedByStore => l10n.updateChecksNotSupported,
    DesktopUpdateCheckStatus.disabledByPreference =>
      l10n.updateNotificationsDisabled,
    DesktopUpdateCheckStatus.rateLimited => l10n.pleaseWaitBeforeChecking,
    DesktopUpdateCheckStatus.alreadyNotified => l10n.latestUpdateAlreadyShown,
    DesktopUpdateCheckStatus.updateAvailable => l10n.updateAvailable,
  };
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
  );
}

/// Formats a GitHub release markdown body into clean, concise highlight lines
/// for the in-app update prompt card.
@visibleForTesting
List<String> extractUpdateHighlights(String? rawNotes, {int maxLines = 5}) {
  if (rawNotes == null || rawNotes.trim().isEmpty) return const [];
  final highlights = <String>[];
  for (final rawLine in rawNotes.split('\n')) {
    var line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    line = line.replaceFirst(RegExp(r'^[-*•]\s+'), '');
    line = line.replaceAll('**', '').replaceAll('`', '').trim();
    if (line.isEmpty) continue;
    highlights.add(line);
    if (highlights.length >= maxLines) break;
  }
  return highlights;
}

String _displayVersion(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  return trimmed.startsWith('v') || trimmed.startsWith('V')
      ? trimmed
      : 'v$trimmed';
}

/// Presents a clean, responsive, controller-navigable DuoFin update prompt.
Future<void> showAppUpdateDialog(
  BuildContext context,
  DesktopUpdateInfo update, {
  Future<void> Function(BuildContext context, DesktopUpdateInfo update)?
  onDownload,
}) async {
  final choice = await showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.68),
    transitionDuration: AppMotion.normal,
    pageBuilder: (dialogContext, _, _) => _UpdatePromptDialog(update: update),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppMotion.enterCurve,
        reverseCurve: AppMotion.exitCurve,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );

  if (choice == null || !context.mounted) return;

  if (choice == 'download') {
    final runner = onDownload ?? startUpdateDownload;
    await runner(context, update);
    return;
  }

  if (choice == 'notes') {
    final uri = Uri.parse(update.releaseNotesUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// Starts the install path for this platform.
///
/// Android downloads the APK and installs it through Android's PackageInstaller
/// session API so the OS opens the system package installer prompt directly.
/// Windows downloads the DuoFin installer, starts it, and exits so the
/// installer can replace files. Everything else opens the asset in the browser.
Future<void> startUpdateDownload(
  BuildContext context,
  DesktopUpdateInfo update,
) async {
  if (!update.downloadUri.isScheme('https')) {
    await launchUrl(update.downloadUri, mode: LaunchMode.externalApplication);
    return;
  }
  if (Platform.isAndroid) {
    await _downloadAndInstallAndroidUpdate(context, update);
    return;
  }
  if (Platform.isWindows) {
    await _downloadAndInstallWindowsUpdate(context, update);
    return;
  }
  await launchUrl(update.downloadUri, mode: LaunchMode.externalApplication);
}

Future<bool> _showInstallPermissionDialog(
  BuildContext context,
  String title,
  String message,
) async {
  final l10n = AppLocalizations.of(context);
  final action = await showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.68),
    transitionDuration: AppMotion.normal,
    pageBuilder: (dialogContext, _, _) => _UpdateCardShell(
      icon: Icons.security_rounded,
      title: title,
      subtitle: message,
      actions: [
        _UpdateActionButton(
          icon: Icons.settings_rounded,
          label: l10n.settings,
          primary: true,
          autofocus: true,
          onActivate: () => Navigator.of(dialogContext).pop('settings'),
        ),
        const SizedBox(height: 10),
        _UpdateActionButton(
          icon: Icons.close_rounded,
          label: l10n.cancel,
          onActivate: () => Navigator.of(dialogContext).pop(),
        ),
      ],
    ),
  );
  if (action != 'settings') return false;
  await AndroidApkInstaller.openInstallSettings();
  if (!context.mounted) return false;

  // Offer a clean one-click resume once the user returns from Android Settings.
  final resume = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.68),
    transitionDuration: AppMotion.normal,
    pageBuilder: (dialogContext, _, _) => _UpdateCardShell(
      icon: Icons.system_update_rounded,
      title: l10n.install,
      subtitle: message,
      actions: [
        _UpdateActionButton(
          icon: Icons.download_rounded,
          label: l10n.download,
          primary: true,
          autofocus: true,
          onActivate: () => Navigator.of(dialogContext).pop(true),
        ),
        const SizedBox(height: 10),
        _UpdateActionButton(
          icon: Icons.close_rounded,
          label: l10n.cancel,
          onActivate: () => Navigator.of(dialogContext).pop(false),
        ),
      ],
    ),
  );
  return resume == true && await AndroidApkInstaller.canRequestPackageInstalls();
}

Future<void> _downloadAndInstallAndroidUpdate(
  BuildContext context,
  DesktopUpdateInfo update,
) async {
  final l10n = AppLocalizations.of(context);
  if (!AndroidApkInstaller.isSupported) {
    await launchUrl(update.downloadUri, mode: LaunchMode.externalApplication);
    return;
  }

  final canInstall = await AndroidApkInstaller.canRequestPackageInstalls();
  if (!canInstall) {
    if (!context.mounted) return;
    final granted = await _showInstallPermissionDialog(
      context,
      l10n.updateInstallPermissionTitle,
      l10n.updateInstallPermissionMessage,
    );
    if (!granted || !context.mounted) return;
  }

  if (!context.mounted) return;
  await _downloadAndInstall(
    context,
    update,
    fileName: 'duofin_update.apk',
    install: (path) => AndroidApkInstaller.installApk(path),
    failureMessage: l10n.updateInstallFailed,
    exitAfterInstall: false,
  );
}

Future<void> _downloadAndInstallWindowsUpdate(
  BuildContext context,
  DesktopUpdateInfo update,
) async {
  final l10n = AppLocalizations.of(context);
  await _downloadAndInstall(
    context,
    update,
    fileName: 'duofin_updater.exe',
    install: (path) async {
      await Process.start(path, [], mode: ProcessStartMode.detached);
      return true;
    },
    failureMessage: l10n.updateDownloadFailed,
    exitAfterInstall: true,
  );
}

class _DownloadState {
  final double progress;
  final int downloadedBytes;
  final int totalBytes;
  final bool installing;
  final String? error;

  const _DownloadState({
    this.progress = 0.0,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.installing = false,
    this.error,
  });
}

String _formatMb(int bytes) =>
    '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

Future<void> _downloadAndInstall(
  BuildContext context,
  DesktopUpdateInfo update, {
  required String fileName,
  required Future<bool> Function(String path) install,
  required String failureMessage,
  required bool exitAfterInstall,
}) async {
  final l10n = AppLocalizations.of(context);
  final stateNotifier = ValueNotifier<_DownloadState>(const _DownloadState());
  BuildContext? progressContext;
  var closed = false;

  Future<void> runTransfer() async {
    stateNotifier.value = const _DownloadState();
    try {
      final tempDir = await getTemporaryDirectory();
      final updatesDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}updates',
      );
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }
      final file = File('${updatesDir.path}${Platform.pathSeparator}$fileName');
      if (await file.exists()) {
        await file.delete();
      }

      await _downloadToFile(
        update.downloadUri,
        file,
        onProgress: (downloaded, total) {
          if (closed) return;
          final fraction = total > 0 ? (downloaded / total).clamp(0.0, 1.0) : 0.0;
          stateNotifier.value = _DownloadState(
            progress: fraction,
            downloadedBytes: downloaded,
            totalBytes: total,
          );
        },
      );

      if (closed) return;
      stateNotifier.value = _DownloadState(
        progress: 1.0,
        downloadedBytes: stateNotifier.value.totalBytes,
        totalBytes: stateNotifier.value.totalBytes,
        installing: true,
      );

      final installed = await install(file.path);
      if (closed) return;
      if (!installed) {
        stateNotifier.value = _DownloadState(error: failureMessage);
        return;
      }
      if (progressContext != null && progressContext!.mounted) {
        Navigator.of(progressContext!).pop();
      }
      if (exitAfterInstall) {
        exit(0);
      }
    } catch (e) {
      debugPrint('In-app update failed: $e');
      if (!closed) {
        stateNotifier.value = _DownloadState(error: l10n.updateDownloadFailed);
      }
    }
  }

  final dialogFuture = showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: l10n.updating,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: AppMotion.normal,
    pageBuilder: (dialogContext, _, _) {
      progressContext = dialogContext;
      return ValueListenableBuilder<_DownloadState>(
        valueListenable: stateNotifier,
        builder: (context, state, _) {
          final accent = AppColorScheme.accent;
          final onSurface = AppColorScheme.onSurface;
          return PopScope(
            canPop: state.error != null,
            child: _UpdateCardShell(
              icon: state.error != null
                  ? Icons.error_outline_rounded
                  : Icons.system_update_rounded,
              iconColor: state.error != null ? Colors.redAccent : accent,
              title: state.error != null
                  ? l10n.updateAvailable
                  : l10n.updating,
              versionBadge: _displayVersion(update.version),
              body: state.error != null
                  ? Text(
                      state.error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.redAccent.shade100,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: AppRadius.circular(999),
                          child: LinearProgressIndicator(
                            minHeight: 8,
                            value: state.installing || state.totalBytes <= 0
                                ? null
                                : state.progress,
                            backgroundColor: onSurface.withValues(alpha: 0.12),
                            valueColor: AlwaysStoppedAnimation<Color>(accent),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          state.installing
                              ? l10n.install
                              : state.totalBytes > 0
                              ? '${(state.progress * 100).toStringAsFixed(0)}%  ·  ${_formatMb(state.downloadedBytes)} / ${_formatMb(state.totalBytes)}'
                              : l10n.updating,
                          style: TextStyle(
                            color: onSurface.withValues(alpha: 0.78),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
              actions: state.error != null
                  ? [
                      _UpdateActionButton(
                        icon: Icons.refresh_rounded,
                        label: l10n.retry,
                        primary: true,
                        autofocus: true,
                        onActivate: () => unawaited(runTransfer()),
                      ),
                      const SizedBox(height: 10),
                      _UpdateActionButton(
                        icon: Icons.close_rounded,
                        label: l10n.close,
                        onActivate: () => Navigator.of(dialogContext).pop(),
                      ),
                    ]
                  : const [],
            ),
          );
        },
      );
    },
  );

  unawaited(runTransfer());
  await dialogFuture;
  closed = true;
  stateNotifier.dispose();
}

Future<void> _downloadToFile(
  Uri uri,
  File file, {
  required void Function(int downloadedBytes, int totalBytes) onProgress,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode != 200) {
      throw Exception('Server returned status code ${response.statusCode}');
    }

    final contentLength = response.contentLength;
    var downloaded = 0;
    final sink = file.openWrite();
    try {
      await for (final chunk in response) {
        sink.add(chunk);
        downloaded += chunk.length;
        onProgress(downloaded, contentLength);
      }
      await sink.flush();
      await sink.close();
    } catch (_) {
      await sink.close();
      rethrow;
    }
  } finally {
    client.close();
  }
}

class _UpdatePromptDialog extends StatelessWidget {
  final DesktopUpdateInfo update;

  const _UpdatePromptDialog({required this.update});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final onSurface = AppColorScheme.onSurface;
    final accent = AppColorScheme.accent;
    final highlights = extractUpdateHighlights(update.releaseNotes);
    final current = update.currentVersion != null
        ? _displayVersion(update.currentVersion!)
        : null;
    final next = _displayVersion(update.version);
    final versionText = (current != null && current.isNotEmpty)
        ? '$current  →  $next'
        : next;

    return _UpdateCardShell(
      icon: Icons.system_update_rounded,
      title: l10n.updateAvailable,
      versionBadge: versionText,
      body: highlights.isEmpty
          ? null
          : Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 148),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: onSurface.withValues(alpha: 0.05),
                borderRadius: AppRadius.circular(14),
                border: Border.all(color: onSurface.withValues(alpha: 0.09)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < highlights.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              highlights[i],
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: onSurface.withValues(alpha: 0.82),
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
      actions: [
        _UpdateActionButton(
          icon: Icons.download_rounded,
          label: l10n.download,
          primary: true,
          autofocus: true,
          onActivate: () => Navigator.of(context).pop('download'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _UpdateActionButton(
                icon: Icons.article_outlined,
                label: l10n.readReleaseNotes,
                compact: true,
                onActivate: () => Navigator.of(context).pop('notes'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _UpdateActionButton(
                icon: Icons.schedule_rounded,
                label: l10n.cancel,
                compact: true,
                onActivate: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _UpdateCardShell extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? versionBadge;
  final String? subtitle;
  final Widget? body;
  final List<Widget> actions;

  const _UpdateCardShell({
    required this.icon,
    required this.title,
    required this.actions,
    this.iconColor,
    this.versionBadge,
    this.subtitle,
    this.body,
  });

  @override
  Widget build(BuildContext context) {
    final accent = iconColor ?? AppColorScheme.accent;
    final surface = Color.alphaBlend(
      accent.withValues(alpha: 0.06),
      AppColorScheme.surface,
    );
    final onSurface = AppColorScheme.onSurface;
    final size = MediaQuery.sizeOf(context);
    final compactHeight = size.height < 540;

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 440,
              maxHeight: size.height * 0.88,
            ),
            child: Material(
              color: Colors.transparent,
              child: Container(
                decoration: BoxDecoration(
                  color: surface.withValues(alpha: 0.96),
                  borderRadius: AppRadius.circular(24),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.32),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.48),
                      blurRadius: 32,
                      offset: const Offset(0, 14),
                    ),
                    BoxShadow(
                      color: accent.withValues(alpha: 0.14),
                      blurRadius: 24,
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    22,
                    compactHeight ? 18 : 24,
                    22,
                    compactHeight ? 18 : 22,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: compactHeight ? 46 : 54,
                        height: compactHeight ? 46 : 54,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: accent.withValues(alpha: 0.16),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.45),
                            width: 1.5,
                          ),
                        ),
                        child: Icon(
                          icon,
                          size: compactHeight ? 24 : 28,
                          color: accent,
                        ),
                      ),
                      SizedBox(height: compactHeight ? 10 : 14),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: onSurface,
                          fontSize: compactHeight ? 18 : 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                      if (versionBadge != null && versionBadge!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.16),
                            borderRadius: AppRadius.circular(999),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            versionBadge!,
                            style: TextStyle(
                              color: Color.lerp(accent, onSurface, 0.35),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          subtitle!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: onSurface.withValues(alpha: 0.74),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                      if (body != null) ...[
                        SizedBox(height: compactHeight ? 12 : 16),
                        body!,
                      ],
                      if (actions.isNotEmpty) ...[
                        SizedBox(height: compactHeight ? 14 : 18),
                        ...actions,
                      ],
                    ],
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

class _UpdateActionButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool primary;
  final bool compact;
  final bool autofocus;
  final VoidCallback onActivate;

  const _UpdateActionButton({
    required this.icon,
    required this.label,
    required this.onActivate,
    this.primary = false,
    this.compact = false,
    this.autofocus = false,
  });

  @override
  State<_UpdateActionButton> createState() => _UpdateActionButtonState();
}

class _UpdateActionButtonState extends State<_UpdateActionButton> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'UpdateActionButton');
  bool _focused = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _focusNode.canRequestFocus) {
          _focusNode.requestFocus();
        }
      });
    }
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppColorScheme.accent;
    final onSurface = AppColorScheme.onSurface;
    final active = _focused || _hovered;
    final bg = widget.primary
        ? (active ? Color.lerp(accent, Colors.white, 0.14)! : accent)
        : (active
              ? accent.withValues(alpha: 0.20)
              : onSurface.withValues(alpha: 0.08));
    final fg = widget.primary
        ? (ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
              ? Colors.white
              : Colors.black)
        : onSurface;

    return Focus(
      focusNode: _focusNode,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent && event.logicalKey.isSelectKey) {
          widget.onActivate();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onActivate,
          child: AnimatedScale(
            scale: _focused ? 1.02 : 1.0,
            duration: AppMotion.fast,
            curve: AppMotion.enterCurve,
            child: AnimatedContainer(
              duration: AppMotion.fast,
              curve: AppMotion.enterCurve,
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 12 : 18,
                vertical: widget.compact ? 11 : 13,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: AppRadius.circular(14),
                border: Border.all(
                  color: _focused
                      ? (widget.primary ? Colors.white : accent)
                      : (widget.primary
                            ? accent.withValues(alpha: 0.7)
                            : onSurface.withValues(alpha: 0.12)),
                  width: _focused ? 2 : 1,
                ),
                boxShadow: _focused
                    ? [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.42),
                          blurRadius: 14,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    widget.icon,
                    size: widget.compact ? 17 : 19,
                    color: fg,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontSize: widget.compact ? 13 : 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
