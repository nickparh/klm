import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';
import 'package:kontakt_library_manager/core/models/kontakt_mutation.dart';
import 'package:kontakt_library_manager/features/libraries/library_inventory_controller.dart';
import 'package:kontakt_library_manager/features/mutations/library_candidate_scanner.dart';
import 'package:kontakt_library_manager/l10n/app_localizations.dart';
import 'package:kontakt_library_manager/l10n/locale_controller.dart';
import 'package:kontakt_library_manager/platform/app_update_platform.dart';
import 'package:kontakt_library_manager/platform/feedback_service.dart';
import 'package:kontakt_library_manager/theme/app_theme.dart';
import 'package:kontakt_library_manager/theme/theme_controller.dart';
import 'package:kontakt_library_manager/platform/windows/windows_portable_settings.dart';

enum DashboardSection { library, diagnostics, activity, settings }

class LibraryDashboard extends StatefulWidget {
  const LibraryDashboard({
    super.key,
    required this.controller,
    required this.localeController,
    required this.themeController,
    required this.updatePlatform,
    required this.feedbackService,
    this.portableSupport,
  });

  final LibraryInventoryController controller;
  final LocaleController localeController;
  final ThemeController themeController;
  final AppUpdatePlatform updatePlatform;
  final FeedbackService feedbackService;
  final WindowsPortableSupport? portableSupport;

  @override
  State<LibraryDashboard> createState() => _LibraryDashboardState();
}

class _LibraryDashboardState extends State<LibraryDashboard> {
  DashboardSection _section = DashboardSection.library;
  late Future<AppUpdateInfo> _appUpdateInfo;
  Future<AvailableAppUpdate?>? _activeUpdateProbe;
  AvailableAppUpdate? _availableUpdate;

  @override
  void initState() {
    super.initState();
    _appUpdateInfo = widget.updatePlatform.getInfo();
    _probeForUpdates();
  }

  @override
  void didUpdateWidget(covariant LibraryDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.updatePlatform != widget.updatePlatform) {
      _appUpdateInfo = widget.updatePlatform.getInfo();
      _activeUpdateProbe = null;
      _availableUpdate = null;
      _probeForUpdates();
    }
  }

  Future<void> _probeForUpdates() async {
    try {
      final update = await _runUpdateProbe();
      if (mounted) setState(() => _availableUpdate = update);
    } catch (_) {
      // The launch check is intentionally silent when the feed is unavailable.
    }
  }

  Future<void> _checkForUpdates({AvailableAppUpdate? knownUpdate}) async {
    try {
      final update = knownUpdate ?? await _runUpdateProbe();
      if (!mounted) return;
      setState(() => _availableUpdate = update);
      final info = await _appUpdateInfo;
      if (!mounted) return;
      if (update == null) {
        await _showUpToDateDialog(info.currentVersion);
      } else {
        await _showUpdateAvailableDialog(info, update);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.tr('updatesUnavailable'))),
        );
      }
    }
  }

  Future<AvailableAppUpdate?> _runUpdateProbe() {
    final activeProbe = _activeUpdateProbe;
    if (activeProbe != null) return activeProbe;

    late final Future<AvailableAppUpdate?> trackedProbe;
    trackedProbe = widget.updatePlatform.probeForUpdates().whenComplete(() {
      if (identical(_activeUpdateProbe, trackedProbe)) {
        _activeUpdateProbe = null;
      }
    });
    _activeUpdateProbe = trackedProbe;
    return trackedProbe;
  }

  Future<void> _showUpdateAvailableDialog(
    AppUpdateInfo info,
    AvailableAppUpdate update,
  ) {
    final releaseNotes = update.releaseNotes.trim();
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('update-available-dialog'),
        icon: const Icon(Icons.system_update_alt_rounded),
        title: Text(context.l10n.tr('updateAvailable')),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 380),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.l10n.format('updateAvailableMessage', {
                    'version': update.version,
                    'currentVersion': info.currentVersion,
                  }),
                ),
                if (releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    context.l10n.tr('releaseNotes'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(releaseNotes),
                ],
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            key: const ValueKey('confirm-install-update'),
            onPressed: () async {
              Navigator.pop(dialogContext);
              await _installUpdate();
            },
            child: Text(context.l10n.tr('downloadAndInstall')),
          ),
        ],
      ),
    );
  }

  Future<void> _showUpToDateDialog(String currentVersion) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('up-to-date-dialog'),
        icon: const Icon(Icons.check_circle_outline_rounded),
        title: Text(context.l10n.tr('upToDate')),
        content: Text(
          context.l10n.format('upToDateMessage', {'version': currentVersion}),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.l10n.tr('close')),
          ),
        ],
      ),
    );
  }

  Future<void> _installUpdate() async {
    try {
      await widget.updatePlatform.installUpdate();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.tr('updatesUnavailable'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        return Scaffold(
          body: SafeArea(
            child: Row(
              children: [
                _Sidebar(
                  compact: MediaQuery.sizeOf(context).width < 860,
                  section: _section,
                  attentionCount: widget.controller.attentionCount,
                  updateInfo: _appUpdateInfo,
                  updateAvailable: _availableUpdate != null,
                  onInstallUpdate: () =>
                      _checkForUpdates(knownUpdate: _availableUpdate),
                  onSelected: (section) => setState(() => _section = section),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _buildSection()),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSection() => switch (_section) {
    DashboardSection.library => _InventoryView(
      controller: widget.controller,
      actions: _LibraryActionController(widget.controller),
      portableSupport: widget.portableSupport,
      onShowDiagnostics: () =>
          setState(() => _section = DashboardSection.diagnostics),
    ),
    DashboardSection.diagnostics => _DiagnosticsView(
      controller: widget.controller,
      actions: _LibraryActionController(widget.controller),
    ),
    DashboardSection.activity => _ActivityView(controller: widget.controller),
    DashboardSection.settings => _SettingsView(
      localeController: widget.localeController,
      themeController: widget.themeController,
      portableSupport: widget.portableSupport,
    ),
  };
}

class _UpdateAvailableBanner extends StatelessWidget {
  const _UpdateAvailableBanner({
    required this.compact,
    required this.onInstall,
  });

  final bool compact;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final colors = context.klmColors;
    if (compact) {
      return Tooltip(
        message:
            '${context.l10n.tr('updateAvailable')} — '
            '${context.l10n.tr('downloadAndInstall')}',
        child: IconButton.filled(
          key: const ValueKey('update-available-banner'),
          onPressed: onInstall,
          icon: const Icon(Icons.system_update_alt_rounded),
        ),
      );
    }

    return Container(
      key: const ValueKey('update-available-banner'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.system_update_alt_rounded,
                size: 19,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  context.l10n.tr('updateAvailable'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton(
            key: const ValueKey('download-install-update'),
            onPressed: onInstall,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            ),
            child: Text(
              context.l10n.tr('downloadAndInstall'),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.compact,
    required this.section,
    required this.attentionCount,
    required this.updateInfo,
    required this.updateAvailable,
    required this.onInstallUpdate,
    required this.onSelected,
  });

  final bool compact;
  final DashboardSection section;
  final int attentionCount;
  final Future<AppUpdateInfo> updateInfo;
  final bool updateAvailable;
  final VoidCallback onInstallUpdate;
  final ValueChanged<DashboardSection> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: compact ? 76 : 240,
      color: context.klmColors.sidebar,
      padding: EdgeInsets.fromLTRB(
        compact ? 10 : 16,
        20,
        compact ? 10 : 16,
        14,
      ),
      child: Column(
        crossAxisAlignment: compact
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2B544),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.library_music_rounded,
                    color: Color(0xFF16130C),
                    size: 21,
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'KLM',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                            letterSpacing: 1,
                          ),
                        ),
                        FittedBox(
                          alignment: Alignment.centerLeft,
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'KONTAKT LIBRARY MANAGER',
                            maxLines: 1,
                            style: TextStyle(
                              color: context.klmColors.tertiaryText,
                              fontSize: 8,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 32),
          _NavigationItem(
            key: const ValueKey('navigation-library'),
            compact: compact,
            selected: section == DashboardSection.library,
            icon: Icons.grid_view_rounded,
            label: context.l10n.library,
            onTap: () => onSelected(DashboardSection.library),
          ),
          _NavigationItem(
            key: const ValueKey('navigation-diagnostics'),
            compact: compact,
            selected: section == DashboardSection.diagnostics,
            icon: Icons.monitor_heart_outlined,
            label: context.l10n.diagnostics,
            badge: attentionCount == 0 ? null : '$attentionCount',
            onTap: () => onSelected(DashboardSection.diagnostics),
          ),
          _NavigationItem(
            key: const ValueKey('navigation-activity'),
            compact: compact,
            selected: section == DashboardSection.activity,
            icon: Icons.history_rounded,
            label: context.l10n.activity,
            onTap: () => onSelected(DashboardSection.activity),
          ),
          const Spacer(),
          if (updateAvailable) ...[
            _UpdateAvailableBanner(
              compact: compact,
              onInstall: onInstallUpdate,
            ),
            const SizedBox(height: 12),
          ],
          _NavigationItem(
            key: const ValueKey('navigation-settings'),
            compact: compact,
            selected: section == DashboardSection.settings,
            icon: Icons.settings_outlined,
            label: context.l10n.settings,
            onTap: () => onSelected(DashboardSection.settings),
          ),
          if (!compact) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: FutureBuilder<AppUpdateInfo>(
                future: updateInfo,
                builder: (context, snapshot) {
                  final version = snapshot.data?.currentVersion.trim() ?? '';
                  final footer = version.isEmpty
                      ? 'KLM cloin.se'
                      : 'KLM v$version cloin.se';
                  return Text(
                    footer,
                    style: TextStyle(
                      color: context.klmColors.tertiaryText,
                      fontSize: 11,
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    super.key,
    required this.compact,
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
  });

  final bool compact;
  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final colors = context.klmColors;
    final foreground = selected
        ? colors.navigationSelectedForeground
        : colors.secondaryText;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Tooltip(
        message: compact ? label : '',
        child: Material(
          color: selected
              ? colors.navigationSelectedBackground
              : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9),
            side: selected
                ? BorderSide(color: colors.navigationSelectedBorder)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(9),
            child: SizedBox(
              height: 44,
              child: Row(
                mainAxisAlignment: compact
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  SizedBox(width: compact ? 0 : 12),
                  Icon(icon, size: 20, color: foreground),
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 13,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF623C30),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          badge!,
                          style: const TextStyle(
                            color: Color(0xFFFFAA85),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    const SizedBox(width: 10),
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

class _LibraryActionController {
  const _LibraryActionController(this.controller);

  final LibraryInventoryController controller;

  Future<void> revealLibrary(
    BuildContext context,
    KontaktLibrary library,
  ) async {
    try {
      await controller.reveal(library);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> saveCustomOrder(BuildContext context) async {
    try {
      await controller.saveCustomOrder();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.tr('classicOrderSaved'))),
      );
    } on PlatformException catch (error) {
      if (!context.mounted) return;
      await _showMessage(
        context,
        error.code == 'kontakt_running'
            ? context.l10n.tr('closeKontaktBeforeOrderSave')
            : error.message ?? context.l10n.tr('classicOrderSaveFailed'),
        title: context.l10n.tr('classicOrderSaveFailed'),
      );
    } catch (error) {
      if (!context.mounted) return;
      await _showMessage(
        context,
        error.toString(),
        title: context.l10n.tr('classicOrderSaveFailed'),
      );
    }
  }

  Future<void> addLibraries(
    BuildContext context, {
    required bool allowMultiple,
  }) async {
    try {
      final scan = await controller.chooseLibraryCandidates(
        allowMultiple: allowMultiple,
      );
      if (scan.candidates.isEmpty || !context.mounted) return;
      final candidatesToAdd = controller.candidatesNotRegistered(
        scan.candidates,
      );
      if (candidatesToAdd.isEmpty) {
        throw LibraryAlreadyRegistered(scan.candidates.first.metadata.name);
      }
      final confirmed = await _confirmCandidates(
        context,
        candidatesToAdd,
        repair: false,
        skipped: scan.skipped,
      );
      if (!confirmed || !context.mounted) return;
      await runMutation(
        context,
        () => controller.upsertCandidates(candidatesToAdd, repair: false),
      );
    } catch (error) {
      if (context.mounted) await _showMutationError(context, error);
    }
  }

  Future<void> createMissingXml(
    BuildContext context,
    KontaktLibrary library,
  ) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(context.l10n.tr('createMissingXmlTitle')),
            content: Text(context.l10n.tr('createMissingXmlConfirmation')),
            actions: _confirmationActions(context),
          ),
        ) ??
        false;
    if (!confirmed || !context.mounted) return;
    await runMutation(
      context,
      () => controller.createMissingServiceXml(library),
    );
  }

  Future<void> rebuildNicntTrailer(
    BuildContext context,
    KontaktLibrary library,
  ) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(context.l10n.tr('rebuildNicntTitle')),
            content: Text(context.l10n.tr('rebuildNicntConfirmation')),
            actions: _confirmationActions(context),
          ),
        ) ??
        false;
    if (!confirmed || !context.mounted) return;
    await runMutation(context, () => controller.rebuildNicntTrailer(library));
  }

  Future<void> createRootNicnt(
    BuildContext context,
    KontaktLibrary library,
  ) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(context.l10n.tr('createRootNicntTitle')),
            content: Text(context.l10n.tr('createRootNicntConfirmation')),
            actions: _confirmationActions(context),
          ),
        ) ??
        false;
    if (!confirmed || !context.mounted) return;
    await runMutation(
      context,
      () => controller.createMissingRootNicnt(library),
    );
  }

  Future<void> repairLibrary(
    BuildContext context,
    KontaktLibrary library,
  ) async {
    try {
      final scan = await controller.chooseLibraryCandidates(
        allowMultiple: false,
      );
      if (scan.candidates.isEmpty || !context.mounted) return;
      final matches = scan.candidates
          .where(
            (candidate) =>
                controller.candidateMatchesLibrary(candidate, library),
          )
          .toList(growable: false);
      if (matches.isEmpty) {
        await _showMessage(context, context.l10n.tr('candidateMismatch'));
        return;
      }
      if (matches.length > 1) {
        await _showMessage(context, context.l10n.tr('candidateAmbiguous'));
        return;
      }
      final candidate = matches.single;
      final confirmed = await _confirmCandidates(context, [
        candidate,
      ], repair: true);
      if (!confirmed || !context.mounted) return;
      await runMutation(
        context,
        () => controller.upsertCandidates([candidate], repair: true),
        onSuccess: () => _showRemainingRepairIssues(context, [
          LibraryRepairMatch(library: library, candidate: candidate),
        ]),
      );
    } catch (error) {
      if (context.mounted) await _showMutationError(context, error);
    }
  }

  Future<void> repairLibraries(
    BuildContext context,
    List<KontaktLibrary> libraries,
  ) async {
    if (libraries.isEmpty) return;
    try {
      final scan = await controller.chooseLibraryCandidates(
        allowMultiple: true,
      );
      if (scan.candidates.isEmpty || !context.mounted) return;
      final preview = controller.previewRepairs(libraries, scan.candidates);
      final duplicateMatches = _duplicateRepairMatches(preview.matches);
      final confirmed =
          await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              key: const ValueKey('batch-repair-preview-dialog'),
              icon: const Icon(Icons.build_circle_outlined),
              title: Text(context.l10n.tr('confirmBatchRepairTitle')),
              content: SizedBox(
                width: 560,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 420),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      Text(
                        context.l10n.format('batchRepairSummary', {
                          'matched': preview.matches.length,
                          'unmatched': preview.unmatchedLibraries.length,
                          'ambiguous': preview.ambiguousLibraries.length,
                        }),
                      ),
                      if (duplicateMatches.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          context.l10n.format('batchRepairDuplicateWarning', {
                            'count': duplicateMatches.length,
                          }),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      if (scan.skipped.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          context.l10n.format('skippedFoldersSummary', {
                            'count': scan.skipped.length,
                          }),
                        ),
                      ],
                      if (preview.matches.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          context.l10n.tr('matchedRepairs'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        for (final match in preview.matches)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.check_circle_outline),
                            title: Text(match.library.name),
                            subtitle: Text(match.candidate.contentPath),
                          ),
                      ],
                      if (preview.unmatchedLibraries.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          context.l10n.tr('unmatchedLibraries'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        for (final library in preview.unmatchedLibraries)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.help_outline_rounded),
                            title: Text(library.name),
                          ),
                      ],
                      if (preview.ambiguousLibraries.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          context.l10n.tr('ambiguousLibraries'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        for (final library in preview.ambiguousLibraries)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.warning_amber_rounded),
                            title: Text(library.name),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: preview.matches.isEmpty
                  ? [
                      FilledButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: Text(context.l10n.tr('close')),
                      ),
                    ]
                  : _confirmationActions(context),
            ),
          ) ??
          false;
      if (!confirmed || !context.mounted) return;
      await runMutation(
        context,
        () async {
          await controller.upsertCandidates(
            preview.matches.map((match) => match.candidate).toList(),
            repair: true,
          );
          controller.clearSelection();
        },
        onSuccess: () => _showRemainingRepairIssues(context, preview.matches),
      );
    } catch (error) {
      if (context.mounted) await _showMutationError(context, error);
    }
  }

  Future<void> relocateLibrary(
    BuildContext context,
    KontaktLibrary library,
  ) async {
    try {
      final path = await controller.chooseContentDirectory();
      if (path == null || !context.mounted) return;
      final confirmed =
          await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              icon: const Icon(Icons.drive_file_move_outline),
              title: Text(context.l10n.tr('confirmRelocateTitle')),
              content: SizedBox(
                width: 480,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.l10n.tr('confirmRelocateMessage')),
                    const SizedBox(height: 12),
                    SelectableText(
                      path,
                      style: const TextStyle(color: Color(0xFFF2B544)),
                    ),
                  ],
                ),
              ),
              actions: _confirmationActions(context),
            ),
          ) ??
          false;
      if (!confirmed || !context.mounted) return;
      await runMutation(
        context,
        () => controller.relocateLibrary(library, path),
      );
    } catch (error) {
      if (context.mounted) await _showMutationError(context, error);
    }
  }

  Future<void> alignSnpids(
    BuildContext context,
    List<KontaktLibrary> libraries,
  ) async {
    final targets = libraries
        .where((library) => library.canAlignSnpid)
        .toList(growable: false);
    if (targets.isEmpty) return;
    try {
      final confirmed =
          await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              key: const ValueKey('confirm-align-snpid-dialog'),
              icon: const Icon(Icons.auto_fix_high_rounded),
              title: Text(context.l10n.tr('confirmAlignSnpidTitle')),
              content: SizedBox(
                width: 500,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      Text(context.l10n.tr('confirmAlignSnpidMessage')),
                      const SizedBox(height: 12),
                      for (final library in targets)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.tag_rounded, size: 18),
                          title: Text(library.name),
                          subtitle: Text(
                            library.catalogSnpid != null
                                ? '${library.snpid ?? '—'} → ${library.catalogSnpid}'
                                : (library.snpid ?? '—'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              actions: _confirmationActions(context),
            ),
          ) ??
          false;
      if (!confirmed || !context.mounted) return;
      await runMutation(context, () => controller.alignLibrarySnpids(targets));
    } catch (error) {
      if (context.mounted) await _showMutationError(context, error);
    }
  }

  Future<void> removeLibrary(
    BuildContext context,
    KontaktLibrary library,
  ) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Color(0xFFFF806E),
            ),
            title: Text(context.l10n.tr('confirmRemoveTitle')),
            content: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    library.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Text(context.l10n.tr('confirmRemoveMessage')),
                  const SizedBox(height: 10),
                  Text(
                    context.l10n.tr('contentWillRemain'),
                    style: const TextStyle(color: Color(0xFF61D39A)),
                  ),
                ],
              ),
            ),
            actions: _confirmationActions(context, destructive: true),
          ),
        ) ??
        false;
    if (!confirmed || !context.mounted) return;
    await runMutation(
      context,
      () => controller.removeLibrary(library),
      onSuccess: () =>
          _showRemainingRemovedLibraries(context, <KontaktLibrary>[library]),
    );
  }

  Future<void> removeLibraries(
    BuildContext context,
    List<KontaktLibrary> libraries,
  ) async {
    if (libraries.isEmpty) return;
    final scrollController = ScrollController();
    final bool confirmed;
    try {
      confirmed =
          await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: Color(0xFFFF806E),
              ),
              title: Text(
                context.l10n.format('confirmRemoveMultipleTitle', {
                  'count': libraries.length,
                }),
              ),
              content: SizedBox(
                width: 480,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.l10n.tr('confirmRemoveMessage')),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: (MediaQuery.sizeOf(context).height * 0.4)
                            .clamp(200.0, 420.0)
                            .toDouble(),
                      ),
                      child: Scrollbar(
                        controller: scrollController,
                        thumbVisibility: true,
                        child: ListView.builder(
                          controller: scrollController,
                          shrinkWrap: true,
                          itemCount: libraries.length,
                          itemBuilder: (context, index) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.album_outlined, size: 20),
                            title: Text(libraries[index].name),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.l10n.tr('contentWillRemain'),
                      style: const TextStyle(color: Color(0xFF61D39A)),
                    ),
                  ],
                ),
              ),
              actions: _confirmationActions(context, destructive: true),
            ),
          ) ??
          false;
    } finally {
      scrollController.dispose();
    }
    if (!confirmed || !context.mounted) return;
    await runMutation(
      context,
      () => controller.removeLibraries(libraries),
      onSuccess: () => _showRemainingRemovedLibraries(context, libraries),
    );
  }

  Future<bool> _confirmCandidates(
    BuildContext context,
    List<KontaktLibraryCandidate> candidates, {
    required bool repair,
    List<LibraryCandidateSkip> skipped = const [],
  }) async {
    // The dialog sits outside any PrimaryScrollController, and the scrollbar
    // reads its controller on every thumb press — without one the thumb is
    // painted but silently not draggable. Share a controller with the list.
    final scrollController = ScrollController();
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          icon: Icon(
            repair ? Icons.build_outlined : Icons.library_add_outlined,
          ),
          title: Text(
            context.l10n.tr(repair ? 'confirmRepairTitle' : 'confirmAddTitle'),
          ),
          content: SizedBox(
            width: 500,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  repair
                      ? context.l10n.tr('confirmRepairMessage')
                      : context.l10n.format('confirmAddMessage', {
                          'count': candidates.length,
                        }),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: (MediaQuery.sizeOf(context).height * 0.4)
                        .clamp(200.0, 420.0)
                        .toDouble(),
                  ),
                  child: Scrollbar(
                    controller: scrollController,
                    thumbVisibility: true,
                    child: ListView.builder(
                      controller: scrollController,
                      shrinkWrap: true,
                      itemCount: candidates.length,
                      itemBuilder: (context, index) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.album_outlined, size: 20),
                        title: Text(candidates[index].metadata.name),
                        subtitle: Text(
                          candidates[index].contentPath,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
                if (skipped.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    context.l10n.format('skippedFoldersSummary', {
                      'count': skipped.length,
                    }),
                  ),
                ],
              ],
            ),
          ),
          actions: _confirmationActions(context),
        ),
      );
      return confirmed ?? false;
    } finally {
      scrollController.dispose();
    }
  }

  List<Widget> _confirmationActions(
    BuildContext context, {
    bool destructive = false,
  }) {
    return [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: Text(context.l10n.tr('cancel')),
      ),
      FilledButton(
        style: destructive
            ? FilledButton.styleFrom(backgroundColor: const Color(0xFFB84E43))
            : null,
        onPressed: () => Navigator.pop(context, true),
        child: Text(context.l10n.tr('confirm')),
      ),
    ];
  }

  Future<void> runMutation(
    BuildContext context,
    Future<void> Function() operation, {
    VoidCallback? onSuccess,
  }) async {
    try {
      await operation();
      if (!context.mounted) return;
      final orderWarning = controller.consumeClassicOrderWarning();
      if (orderWarning != null) {
        final rawReason = orderWarning is PlatformException
            ? (orderWarning.message ?? orderWarning.toString())
            : orderWarning.toString();
        await _showMessage(
          context,
          context.l10n.format('recordsRemovedOrderWarning', {
            'reason': context.l10n.localizeError(rawReason),
          }),
          title: context.l10n.tr('classicOrderNeedsRepair'),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.tr('operationComplete'))),
      );
      if (onSuccess != null && context.mounted) onSuccess();
    } catch (error) {
      if (context.mounted) await _showMutationError(context, error);
    }
  }

  /// Shows issues that survived a repair, so "operation complete" never
  /// hides a library that still needs attention.
  void _showRemainingRepairIssues(
    BuildContext context,
    List<LibraryRepairMatch> matches,
  ) {
    final libraries =
        controller.snapshot?.libraries ?? const <KontaktLibrary>[];
    final lines = <String>[];
    for (final match in matches) {
      KontaktLibrary? refreshed;
      for (final library in libraries) {
        final sameId = library.id == match.library.id;
        final regKey = match.library.regKey?.trim() ?? '';
        final sameRegKey =
            regKey.isNotEmpty && library.regKey?.trim() == regKey;
        if (sameId || sameRegKey) {
          refreshed = library;
          break;
        }
      }
      if (refreshed == null || refreshed.health == LibraryHealth.healthy) {
        continue;
      }
      final current = refreshed;
      final issues = current.issues
          .where((issue) => issue.severity != IssueSeverity.information)
          .map(
            (issue) => context.l10n.issueMessage(
              issue.code,
              issue.message,
              version: current.minimumKontaktVersion,
              visibility: current.visibility,
              snpid: current.snpid,
              catalogSnpid: current.catalogSnpid,
              catalogConflictOwner: current.catalogConflictOwner,
            ),
          )
          .join(' ');
      if (issues.isEmpty) continue;
      lines.add('${refreshed.name}: $issues');
    }
    if (lines.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.error_outline_rounded),
        title: Text(context.l10n.tr('repairRemainingTitle')),
        content: SizedBox(
          width: 520,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final line in lines) ...[
                  Text(line),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 4),
                Text(context.l10n.tr('repairRemainingAdvice')),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.tr('close')),
          ),
        ],
      ),
    );
  }

  void _showRemainingRemovedLibraries(
    BuildContext context,
    List<KontaktLibrary> removedLibraries,
  ) {
    final currentLibraries =
        controller.snapshot?.libraries ?? const <KontaktLibrary>[];
    final lines = <String>[];
    for (final target in removedLibraries) {
      for (final remaining in currentLibraries) {
        final sameId = remaining.id == target.id;
        final sameName =
            remaining.name.trim().toLowerCase() ==
            target.name.trim().toLowerCase();
        if (!sameId && !sameName) continue;
        final origins = remaining.originPaths.isNotEmpty
            ? remaining.originPaths.join('\n  • ')
            : remaining.sources.map((s) => s.name).join(', ');
        lines.add('${remaining.name}:\n  • $origins');
        break;
      }
    }
    if (lines.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded),
        title: Text(context.l10n.tr('removeRemainingTitle')),
        content: SizedBox(
          width: 540,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(context.l10n.tr('removeRemainingAdvice')),
                const SizedBox(height: 10),
                for (final line in lines) ...[
                  SelectableText(line),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.tr('close')),
          ),
        ],
      ),
    );
  }

  /// Matches whose content path or SNPID collides with another match —
  /// a conflict repair cannot resolve.
  Set<LibraryRepairMatch> _duplicateRepairMatches(
    List<LibraryRepairMatch> matches,
  ) {
    final duplicates = <LibraryRepairMatch>{};
    final byPath = <String, List<LibraryRepairMatch>>{};
    final bySnpid = <String, List<LibraryRepairMatch>>{};
    for (final match in matches) {
      final path = match.candidate.contentPath.trim().toLowerCase();
      if (path.isNotEmpty) {
        byPath.putIfAbsent(path, () => []).add(match);
      }
      final snpid = match.candidate.metadata.snpid.trim().toLowerCase();
      if (snpid.isNotEmpty) {
        bySnpid.putIfAbsent(snpid, () => []).add(match);
      }
    }
    for (final group in [...byPath.values, ...bySnpid.values]) {
      if (group.length > 1) duplicates.addAll(group);
    }
    return duplicates;
  }

  Future<void> _showMutationError(BuildContext context, Object error) {
    if (error is LibraryAlreadyRegistered) {
      return _showMessage(
        context,
        '${context.l10n.tr('alreadyRegistered')}\n\n${error.libraryName}',
      );
    }
    if (error is LibraryBatchPartialFailure) {
      return _showMessage(
        context,
        '${context.l10n.tr('batchPartialFailureMessage').replaceAll('{added}', '${error.added}').replaceAll('{failed}', '${error.failures.length}')}'
        '\n\n${error.failures.join('\n\n')}',
        title: context.l10n.tr('operation_mutation_error_title'),
      );
    }
    if (error is PrivilegedHelperRequired) {
      final unsupported = error.status == PrivilegedHelperStatus.unsupported;
      return _showMessage(
        context,
        context.l10n.tr(
          unsupported ? 'helperUnsupportedMessage' : 'helperApprovalMessage',
        ),
        title: context.l10n.tr('helperApprovalTitle'),
      );
    }
    if (error is PlatformException) {
      return _showMessage(
        context,
        error.message ?? context.l10n.tr('operation_mutation_error_title'),
        title: context.l10n.tr('operation_mutation_error_title'),
      );
    }
    if (error is LibraryCandidateException &&
        error.conflictingPaths.isNotEmpty) {
      return _showMessage(
        context,
        context.l10n.duplicateIdentityError(
          field: error.conflictField ?? 'RegKey',
          value: error.conflictValue ?? '',
          paths: error.conflictingPaths,
        ),
      );
    }
    return _showMessage(context, error.toString());
  }

  Future<void> _showMessage(
    BuildContext context,
    String message, {
    String? title,
  }) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.admin_panel_settings_outlined),
        title: title == null ? null : Text(title),
        content: SizedBox(
          width: 440,
          child: Text(context.l10n.localizeError(message)),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.tr('close')),
          ),
        ],
      ),
    );
  }
}

class _InventoryView extends StatefulWidget {
  const _InventoryView({
    required this.controller,
    required this.actions,
    required this.onShowDiagnostics,
    this.portableSupport,
  });

  final LibraryInventoryController controller;
  final _LibraryActionController actions;
  final VoidCallback onShowDiagnostics;
  final WindowsPortableSupport? portableSupport;

  @override
  State<_InventoryView> createState() => _InventoryViewState();
}

class _InventoryViewState extends State<_InventoryView> {
  String? _draggedLibraryId;
  List<String> _draggedSelectedLibraryIds = const <String>[];
  int _dragSession = 0;
  final Map<String, GlobalKey> _libraryRowKeys = <String, GlobalKey>{};
  double? _draggedRowExtent;
  int? _dragPointer;
  Offset? _dragPointerDownPosition;
  bool _dragHasMoved = false;

  LibraryInventoryController get controller => widget.controller;
  _LibraryActionController get actions => widget.actions;
  VoidCallback get onShowDiagnostics => widget.onShowDiagnostics;

  void _trackDragPointerDown(PointerDownEvent event) {
    _dragPointer = event.pointer;
    _dragPointerDownPosition = event.position;
    _dragHasMoved = false;
  }

  void _trackDragPointerMove(PointerMoveEvent event) {
    if (_dragPointer != event.pointer || _dragHasMoved) return;
    final downPosition = _dragPointerDownPosition;
    if (downPosition == null ||
        (event.position - downPosition).distance < kTouchSlop) {
      return;
    }
    _dragHasMoved = true;
    if (_draggedSelectedLibraryIds.length > 1 && mounted) {
      setState(() {});
    }
  }

  void _trackDragPointerEnd(int pointer) {
    if (_dragPointer != pointer) return;
    _dragPointer = null;
    _dragPointerDownPosition = null;
  }

  void _startLibraryDrag(List<KontaktLibrary> libraries, int index) {
    if (index < 0 || index >= libraries.length) return;
    final draggedLibrary = libraries[index];
    final selectedLibraries =
        controller.selectedLibraryCount > 1 &&
            controller.isLibrarySelected(draggedLibrary.id)
        ? libraries
              .where((library) => controller.isLibrarySelected(library.id))
              .toList(growable: false)
        : <KontaktLibrary>[draggedLibrary];
    final rowRenderObject = _libraryRowKeys[draggedLibrary.id]?.currentContext
        ?.findRenderObject();
    final rowExtent = rowRenderObject is RenderBox && rowRenderObject.hasSize
        ? rowRenderObject.size.height
        : null;
    _dragSession++;
    setState(() {
      _draggedLibraryId = draggedLibrary.id;
      _draggedRowExtent = rowExtent;
      _draggedSelectedLibraryIds = [
        for (final library in selectedLibraries) library.id,
      ];
    });
  }

  void _finishLibraryDrag() {
    final session = ++_dragSession;
    Future<void>.delayed(const Duration(milliseconds: 280), () {
      if (!mounted || session != _dragSession) return;
      setState(() {
        _draggedLibraryId = null;
        _draggedRowExtent = null;
        _draggedSelectedLibraryIds = const <String>[];
        _dragHasMoved = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final circularOutlinedActionButtonStyle = OutlinedButton.styleFrom(
      minimumSize: const Size.square(40),
      padding: EdgeInsets.zero,
      shape: const CircleBorder(),
    );
    final circularBorderlessActionButtonStyle =
        TextButton.styleFrom(
          minimumSize: const Size.square(40),
          padding: EdgeInsets.zero,
          shape: const CircleBorder(),
        ).copyWith(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.hovered)
                ? context.klmColors.controlBorder
                : Colors.transparent;
          }),
        );
    final accentActionButtonStyle = FilledButton.styleFrom(
      backgroundColor: context.klmColors.accentButtonBackground,
      foregroundColor: context.klmColors.accentButtonForeground,
      side: BorderSide(color: context.klmColors.accentButtonBorder),
      elevation: 0,
      shadowColor: Colors.transparent,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PageHeader(
            title: context.l10n.tr('inventoryTitle'),
            actions: [
              Tooltip(
                message: context.l10n.refresh,
                child: OutlinedButton(
                  key: const ValueKey('reload-libraries-button'),
                  style: circularOutlinedActionButtonStyle,
                  onPressed: controller.state == InventoryLoadState.loading
                      ? null
                      : controller.refresh,
                  child: controller.state == InventoryLoadState.loading
                      ? const SizedBox.square(
                          dimension: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                ),
              ),
              const SizedBox(width: 10),
              if (controller.selectedLibrariesNeedingRepair.isNotEmpty) ...[
                OutlinedButton.icon(
                  key: const ValueKey('repair-selected-libraries'),
                  onPressed: controller.mutationInProgress
                      ? null
                      : () => actions.repairLibraries(
                          context,
                          controller.selectedLibrariesNeedingRepair,
                        ),
                  icon: const Icon(Icons.build_outlined, size: 18),
                  label: Text(context.l10n.tr('repairAction')),
                ),
                const SizedBox(width: 10),
              ],
              if (controller.selectedLibraryCount > 0) ...[
                FilledButton.icon(
                  key: const ValueKey('remove-selected-libraries'),
                  onPressed: controller.mutationInProgress
                      ? null
                      : () => actions.removeLibraries(
                          context,
                          controller.selectedLibraries,
                        ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFB84E43),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(context.l10n.tr('removeAction')),
                ),
                const SizedBox(width: 10),
              ],
              if (controller.hasUnsavedCustomOrder) ...[
                Tooltip(
                  message: context.l10n.tr('closeKontaktBeforeOrderSave'),
                  child: FilledButton.icon(
                    onPressed:
                        controller.orderSaveInProgress ||
                            controller.mutationInProgress
                        ? null
                        : () => actions.saveCustomOrder(context),
                    icon: controller.orderSaveInProgress
                        ? const SizedBox.square(
                            dimension: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined, size: 18),
                    label: Text(context.l10n.tr('saveAction')),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              FilledButton.icon(
                key: const ValueKey('add-library-button'),
                onPressed: controller.mutationInProgress
                    ? null
                    : () => actions.addLibraries(context, allowMultiple: false),
                style: accentActionButtonStyle,
                icon: const Icon(Icons.add_rounded, size: 19),
                label: Text(context.l10n.tr('addAction')),
              ),
              const SizedBox(width: 6),
              MenuAnchor(
                menuChildren: [
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.playlist_add_rounded),
                    onPressed: controller.mutationInProgress
                        ? null
                        : () => actions.addLibraries(
                            context,
                            allowMultiple: true,
                          ),
                    child: Text(context.l10n.tr('addMultipleLibraries')),
                  ),
                ],
                builder: (context, menuController, _) => Tooltip(
                  message: context.l10n.tr('addMultipleLibraries'),
                  child: TextButton(
                    key: const ValueKey('add-multiple-libraries-button'),
                    style: circularBorderlessActionButtonStyle,
                    onPressed: controller.mutationInProgress
                        ? null
                        : () {
                            if (menuController.isOpen) {
                              menuController.close();
                            } else {
                              menuController.open();
                            }
                          },
                    child: const Icon(Icons.arrow_drop_down_rounded, size: 18),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          _StatsRow(controller: controller),
          const SizedBox(height: 18),
          _InventoryToolbar(controller: controller),
          const SizedBox(height: 12),
          Expanded(child: _inventoryBody(context)),
        ],
      ),
    );
  }

  /// An empty inventory while Kontakt Portable mode is on almost always
  /// means KLM is reading the portable Settings.cfg instead of the regular
  /// installation, so say so instead of implying the libraries are gone.
  String _emptyInventoryMessage(BuildContext context, bool filtering) {
    if (filtering) return context.l10n.tr('noMatchesMessage');
    final portable = widget.portableSupport;
    if (Platform.isWindows && portable != null && portable.enabled) {
      return context.l10n
          .tr('noLibrariesPortableMessage')
          .replaceAll('{path}', portable.rootPath ?? '—');
    }
    return context.l10n.tr('noLibrariesMessage');
  }

  Widget _inventoryBody(BuildContext context) {
    if (controller.state == InventoryLoadState.initial ||
        (controller.state == InventoryLoadState.loading &&
            controller.snapshot == null)) {
      return const Center(child: CircularProgressIndicator());
    }
    if (controller.state == InventoryLoadState.failure) {
      return _CenteredMessage(
        icon: Icons.error_outline_rounded,
        title: context.l10n.tr('inventoryReadError'),
        message: controller.lastError.toString(),
        actionLabel: context.l10n.retry,
        onAction: controller.refresh,
      );
    }

    final libraries = controller.visibleLibraries;
    if (libraries.isEmpty) {
      final filtering =
          controller.query.isNotEmpty || controller.filter != LibraryFilter.all;
      return _CenteredMessage(
        icon: filtering
            ? Icons.search_off_rounded
            : Icons.library_music_outlined,
        title: context.l10n.tr(filtering ? 'noMatches' : 'noLibraries'),
        message: _emptyInventoryMessage(context, filtering),
      );
    }

    if (controller.canReorderVisibleLibraries) {
      final selectedLibraries = libraries
          .where((library) => controller.isLibrarySelected(library.id))
          .toList(growable: false);
      return ReorderableListView.builder(
        padding: const EdgeInsets.only(bottom: 16),
        buildDefaultDragHandles: false,
        itemCount: libraries.length,
        // Keep the callback supported by Flutter 3.38.9 for the Catalina
        // Codemagic build. Its newIndex is measured before removing oldIndex.
        // ignore: deprecated_member_use
        onReorder: (oldIndex, newIndex) {
          final adjustedNewIndex = oldIndex < newIndex
              ? newIndex - 1
              : newIndex;
          controller.reorderLibrary(oldIndex, adjustedNewIndex);
        },
        onReorderStart: (index) => _startLibraryDrag(libraries, index),
        onReorderEnd: (_) => _finishLibraryDrag(),
        proxyDecorator: (child, index, animation) {
          final draggedLibrary = index >= 0 && index < libraries.length
              ? libraries[index]
              : null;
          final draggingSelectedGroup =
              draggedLibrary != null &&
              _draggedLibraryId == draggedLibrary.id &&
              _draggedSelectedLibraryIds.length > 1;

          final proxyChild = draggingSelectedGroup
              ? _SelectedLibrariesDragPreview(
                  draggedChild: child,
                  draggedLibraryId: draggedLibrary.id,
                  libraries: selectedLibraries,
                  rowExtent:
                      _draggedRowExtent ??
                      (MediaQuery.sizeOf(context).width < 1120 ? 103 : 78),
                )
              : child;
          return _ReorderDragProxy(animation: animation, child: proxyChild);
        },
        itemBuilder: (context, index) {
          final library = libraries[index];
          final hideSelectedOriginPlaceholder =
              _dragHasMoved &&
              _draggedSelectedLibraryIds.length > 1 &&
              library.id != _draggedLibraryId &&
              _draggedSelectedLibraryIds.contains(library.id);
          final card = _libraryCard(
            context,
            library,
            dragHandle: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _trackDragPointerDown,
              onPointerMove: _trackDragPointerMove,
              onPointerUp: (event) => _trackDragPointerEnd(event.pointer),
              onPointerCancel: (event) => _trackDragPointerEnd(event.pointer),
              child: ReorderableDragStartListener(
                index: index,
                child: Tooltip(
                  message:
                      controller.selectedLibraryCount > 1 &&
                          controller.isLibrarySelected(library.id)
                      ? context.l10n.tr('dragToReorderSelected')
                      : context.l10n.tr('dragToReorder'),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: const SizedBox(
                      width: 36,
                      height: 44,
                      child: Center(child: Icon(Icons.drag_indicator_rounded)),
                    ),
                  ),
                ),
              ),
            ),
          );
          return Padding(
            key: _libraryRowKeys.putIfAbsent(
              library.id,
              () => GlobalKey(debugLabel: 'custom-order-${library.id}'),
            ),
            padding: hideSelectedOriginPlaceholder
                ? EdgeInsets.zero
                : const EdgeInsets.only(bottom: 8),
            // The reorderable list already provides the active row's gap. The
            // other selected rows must collapse completely so the remaining
            // libraries move up while the group follows the pointer.
            child: hideSelectedOriginPlaceholder
                ? const SizedBox.shrink()
                : card,
          );
        },
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: libraries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) => _libraryCard(context, libraries[index]),
    );
  }

  Widget _libraryCard(
    BuildContext context,
    KontaktLibrary library, {
    Widget? dragHandle,
  }) {
    return _LibraryCard(
      key: ValueKey('library-card-${library.id}'),
      library: library,
      dragHandle: dragHandle,
      onReveal: () => actions.revealLibrary(context, library),
      onDiagnose: onShowDiagnostics,
      selected: controller.isLibrarySelected(library.id),
      onSelectionChanged: controller.mutationInProgress
          ? null
          : (selected) => controller.setLibrarySelected(library.id, selected),
      onAlignSnpid: () =>
          actions.alignSnpids(context, <KontaktLibrary>[library]),
      onRepair: () => actions.repairLibrary(context, library),
      onCreateXml:
          !library.hasServiceCenter &&
              library.contentPath != null &&
              controller.platform.capabilities.platformName == 'Windows'
          ? () => actions.createMissingXml(context, library)
          : null,
      onRebuildNicnt:
          library.issues.any(
                (issue) => issue.code == 'nicnt_trailer_anomaly',
              ) &&
              controller.platform.capabilities.platformName == 'Windows'
          ? () => actions.rebuildNicntTrailer(context, library)
          : null,
      onCreateRootNicnt:
          library.issues.any((issue) => issue.code == 'missing_root_nicnt') &&
              controller.platform.capabilities.platformName == 'Windows'
          ? () => actions.createRootNicnt(context, library)
          : null,
      onRelocate: () => actions.relocateLibrary(context, library),
      onRemove: () => actions.removeLibrary(context, library),
    );
  }
}

/// Adds the same animated elevation used by Flutter's default reorder proxy.
/// Keeping it separate lets a multi-selection use a taller proxy without
/// changing the list's one-row layout or the reorder calculations.
class _ReorderDragProxy extends StatelessWidget {
  const _ReorderDragProxy({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final value = Curves.easeOutCubic.transform(animation.value);
        return Material(
          color: Colors.transparent,
          elevation: 10 * value,
          shadowColor: Colors.black54,
          borderRadius: BorderRadius.circular(12),
          child: child,
        );
      },
      child: child,
    );
  }
}

/// Displays every selected library in the floating drag proxy. The selected
/// rows keep their current order and the preview is offset so the row grabbed
/// by the pointer stays anchored while the entire block follows it.
class _SelectedLibrariesDragPreview extends StatelessWidget {
  const _SelectedLibrariesDragPreview({
    required this.draggedChild,
    required this.draggedLibraryId,
    required this.libraries,
    required this.rowExtent,
  });

  final Widget draggedChild;
  final String draggedLibraryId;
  final List<KontaktLibrary> libraries;
  final double rowExtent;

  @override
  Widget build(BuildContext context) {
    final draggedIndex = libraries.indexWhere(
      (library) => library.id == draggedLibraryId,
    );
    // The preview rows use the same extents as the regular library cards, so
    // the row grabbed by the pointer stays anchored while preceding selected
    // rows are rendered above it.
    final anchoredIndex = draggedIndex.clamp(0, libraries.length).toInt();
    final colors = context.klmColors;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Leave Flutter's actual reorderable child untouched at the proxy
        // origin. This preserves the exact pointer anchor of a one-row drag;
        // the other selected rows are only painted around it.
        draggedChild,
        for (var index = 0; index < libraries.length; index++)
          if (index != anchoredIndex)
            Transform.translate(
              offset: Offset(0, rowExtent * (index - anchoredIndex)),
              child: _SelectedLibraryDragRow(library: libraries[index]),
            ),
        Positioned(
          top: 5,
          right: 8,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.accentButtonBackground,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: colors.accentButtonBorder),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.layers_rounded, size: 13),
                  const SizedBox(width: 4),
                  Text(
                    '${libraries.length}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SelectedLibraryDragRow extends StatelessWidget {
  const _SelectedLibraryDragRow({required this.library});

  final KontaktLibrary library;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: ValueKey('selected-drag-preview-${library.id}'),
      padding: const EdgeInsets.only(bottom: 8),
      child: IgnorePointer(
        child: _LibraryCard(
          library: library,
          selected: true,
          onSelectionChanged: (_) {},
          dragHandle: const SizedBox(
            width: 36,
            height: 44,
            child: Center(child: Icon(Icons.drag_indicator_rounded)),
          ),
          onReveal: () {},
          onDiagnose: () {},
          onAlignSnpid: () {},
          onRepair: () {},
          onCreateXml: null,
          onRelocate: () {},
          onRemove: () {},
        ),
      ),
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.actions = const <Widget>[],
  });

  final String? eyebrow;
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null) ...[
                Text(
                  eyebrow!,
                  style: const TextStyle(
                    color: Color(0xFFF2B544),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Text(
                title,
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: TextStyle(
                    color: context.klmColors.secondaryText,
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
        ...actions,
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.controller});

  final LibraryInventoryController controller;

  @override
  Widget build(BuildContext context) {
    final stats = [
      _StatData(
        context.l10n.total,
        '${controller.totalCount}',
        Icons.album_outlined,
        const Color(0xFF8BA8FF),
        LibraryFilter.all,
      ),
      _StatData(
        context.l10n.healthy,
        '${controller.healthyCount}',
        Icons.check_circle_outline,
        const Color(0xFF65D5A0),
        LibraryFilter.healthy,
      ),
      _StatData(
        context.l10n.needsAttention,
        '${controller.attentionCount}',
        Icons.warning_amber_rounded,
        const Color(0xFFFFA46C),
        LibraryFilter.attention,
      ),
      _StatData(
        context.l10n.offline,
        '${controller.offlineCount}',
        Icons.usb_off_outlined,
        const Color(0xFFD493FF),
        LibraryFilter.offline,
      ),
    ];
    return Row(
      children: [
        for (var index = 0; index < stats.length; index++) ...[
          if (index > 0) const SizedBox(width: 10),
          Expanded(
            child: _StatCard(
              data: stats[index],
              selected: controller.filter == stats[index].filter,
              onTap: () => controller.setFilter(stats[index].filter),
            ),
          ),
        ],
      ],
    );
  }
}

class _StatData {
  const _StatData(this.label, this.value, this.icon, this.color, this.filter);
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final LibraryFilter filter;
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.data,
    required this.selected,
    required this.onTap,
  });
  final _StatData data;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.klmColors;
    return Semantics(
      button: true,
      selected: selected,
      label: data.label,
      child: Material(
        key: ValueKey('stat-card-${data.filter.name}'),
        color: colors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 82,
            padding: const EdgeInsets.symmetric(horizontal: 15),
            decoration: BoxDecoration(
              border: Border.all(
                color: selected ? data.color : colors.border,
                width: selected ? 1.5 : 1,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: data.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(data.icon, color: data.color, size: 20),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.value,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        data.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.secondaryText,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InventoryToolbar extends StatelessWidget {
  const _InventoryToolbar({required this.controller});
  final LibraryInventoryController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            onChanged: controller.setQuery,
            decoration: InputDecoration(
              hintText: context.l10n.tr('searchHint'),
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
            ),
          ),
        ),
        const SizedBox(width: 10),
        IconButton(
          key: const ValueKey('select-visible-libraries'),
          tooltip: context.l10n.tr(
            controller.allVisibleLibrariesSelected
                ? 'clearSelection'
                : 'selectVisible',
          ),
          onPressed: controller.visibleLibraries.isEmpty
              ? null
              : () => controller.setVisibleLibrariesSelected(
                  !controller.allVisibleLibrariesSelected,
                ),
          icon: Icon(
            controller.allVisibleLibrariesSelected
                ? Icons.deselect_rounded
                : Icons.select_all_rounded,
          ),
        ),
        const SizedBox(width: 2),
        PopupMenuButton<LibraryFilter>(
          initialValue: controller.filter,
          onSelected: controller.setFilter,
          itemBuilder: (_) => [
            PopupMenuItem(
              value: LibraryFilter.all,
              child: Text(context.l10n.all),
            ),
            PopupMenuItem(
              value: LibraryFilter.healthy,
              child: Text(context.l10n.healthy),
            ),
            PopupMenuItem(
              value: LibraryFilter.attention,
              child: Text(context.l10n.withWarnings),
            ),
            PopupMenuItem(
              value: LibraryFilter.offline,
              child: Text(context.l10n.offline),
            ),
          ],
          child: _ToolbarButton(
            icon: Icons.filter_list_rounded,
            label: _filterLabel(context, controller.filter),
          ),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<LibrarySort>(
          initialValue: controller.sort,
          onSelected: controller.setSort,
          itemBuilder: (_) => [
            if (controller.platform.capabilities.canManageClassicOrder)
              PopupMenuItem(
                value: LibrarySort.custom,
                child: Text(context.l10n.tr('customOrder')),
              ),
            PopupMenuItem(
              value: LibrarySort.name,
              child: Text(context.l10n.name),
            ),
            PopupMenuItem(
              value: LibrarySort.health,
              child: Text(context.l10n.status),
            ),
            PopupMenuItem(
              value: LibrarySort.path,
              child: Text(context.l10n.path),
            ),
          ],
          child: _ToolbarButton(
            icon: Icons.sort_rounded,
            label: _sortLabel(context, controller.sort),
          ),
        ),
      ],
    );
  }

  String _filterLabel(BuildContext context, LibraryFilter filter) =>
      switch (filter) {
        LibraryFilter.all => context.l10n.all,
        LibraryFilter.healthy => context.l10n.healthy,
        LibraryFilter.attention => context.l10n.withWarnings,
        LibraryFilter.offline => context.l10n.offline,
      };

  String _sortLabel(BuildContext context, LibrarySort sort) => switch (sort) {
    LibrarySort.custom => context.l10n.tr('customOrder'),
    LibrarySort.name => context.l10n.name,
    LibrarySort.health => context.l10n.status,
    LibrarySort.path => context.l10n.path,
  };
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.klmColors;
    return Container(
      height: 47,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: colors.control,
        border: Border.all(color: colors.controlBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: colors.mutedIcon),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 12)),
          const SizedBox(width: 5),
          const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
        ],
      ),
    );
  }
}

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({
    super.key,
    required this.library,
    required this.onReveal,
    required this.onDiagnose,
    required this.onAlignSnpid,
    required this.onRepair,
    this.onCreateXml,
    this.onRebuildNicnt,
    this.onCreateRootNicnt,
    required this.onRelocate,
    required this.onRemove,
    required this.selected,
    required this.onSelectionChanged,
    this.dragHandle,
  });

  final KontaktLibrary library;
  final VoidCallback onReveal;
  final VoidCallback onDiagnose;
  final VoidCallback onAlignSnpid;
  final VoidCallback onRepair;
  final VoidCallback? onCreateXml;
  final VoidCallback? onRebuildNicnt;
  final VoidCallback? onCreateRootNicnt;
  final VoidCallback onRelocate;
  final VoidCallback onRemove;
  final bool selected;
  final ValueChanged<bool>? onSelectionChanged;
  final Widget? dragHandle;

  @override
  Widget build(BuildContext context) {
    final colors = context.klmColors;
    // ReorderableListView may lay out and move this child in the same frame.
    // Reading the window size avoids a nested LayoutBuilder requesting a
    // relayout while its reorderable ancestor is performing layout.
    final compact = MediaQuery.sizeOf(context).width < 1120;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 8, 13),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Checkbox(
            key: ValueKey('select-library-${library.id}'),
            value: selected,
            onChanged: onSelectionChanged == null
                ? null
                : (value) => onSelectionChanged!(value ?? false),
            visualDensity: VisualDensity.compact,
          ),
          if (dragHandle != null) ...[dragHandle!, const SizedBox(width: 2)],
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [colors.iconTileStart, colors.iconTileEnd],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(Icons.graphic_eq_rounded, color: colors.iconForeground),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  library.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  library.contentPath ?? context.l10n.tr('unknownContentPath'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.secondaryText, fontSize: 11),
                ),
                ..._attentionLine(context),
                if (compact) ...[
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 7,
                    runSpacing: 6,
                    children: [
                      _SnpidChip(snpid: library.snpid),
                      _HealthChip(health: library.health),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (!compact) ...[
            const SizedBox(width: 16),
            SizedBox(width: 76, child: _SnpidChip(snpid: library.snpid)),
            const SizedBox(width: 10),
            SizedBox(width: 36, child: _HealthChip(health: library.health)),
          ],
          PopupMenuButton<String>(
            tooltip: context.l10n.tr('actions'),
            icon: Icon(Icons.more_horiz_rounded, color: colors.mutedIcon),
            onSelected: (value) {
              if (value == 'reveal') onReveal();
              if (value == 'diagnose') onDiagnose();
              if (value == 'alignSnpid') onAlignSnpid();
              if (value == 'createMissingXml') onCreateXml?.call();
              if (value == 'rebuildNicnt') onRebuildNicnt?.call();
              if (value == 'createRootNicnt') onCreateRootNicnt?.call();
              if (value == 'repair') onRepair();
              if (value == 'relocate') onRelocate();
              if (value == 'remove') onRemove();
            },
            itemBuilder: (_) => [
              if (onCreateXml != null)
                PopupMenuItem(
                  value: 'createMissingXml',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.note_add_outlined),
                    title: Text(context.l10n.tr('createMissingXmlTitle')),
                  ),
                ),
              if (onCreateRootNicnt != null)
                PopupMenuItem(
                  value: 'createRootNicnt',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.post_add_outlined),
                    title: Text(context.l10n.tr('createRootNicntTitle')),
                  ),
                ),
              if (onRebuildNicnt != null)
                PopupMenuItem(
                  value: 'rebuildNicnt',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.build_circle_outlined),
                    title: Text(context.l10n.tr('rebuildNicntTitle')),
                  ),
                ),
              if (library.canAlignSnpid)
                PopupMenuItem(
                  value: 'alignSnpid',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.auto_fix_high_rounded),
                    title: Text(context.l10n.tr('alignSnpid')),
                  ),
                ),
              if (library.contentPath != null)
                PopupMenuItem(
                  value: 'reveal',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.folder_open_outlined),
                    title: Text(context.l10n.tr('showInFolder')),
                  ),
                ),
              PopupMenuItem(
                value: 'diagnose',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.monitor_heart_outlined),
                  title: Text(context.l10n.tr('viewDiagnostics')),
                ),
              ),
              PopupMenuItem(
                value: 'repair',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.build_outlined),
                  title: Text(context.l10n.tr('repairRecords')),
                ),
              ),
              PopupMenuItem(
                value: 'relocate',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.drive_file_move_outline),
                  title: Text(context.l10n.tr('relocateLibrary')),
                ),
              ),
              PopupMenuItem(
                value: 'remove',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.delete_outline_rounded),
                  title: Text(context.l10n.tr('removeRecords')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The most important warning or error for this library, so a card in the
  /// "needs attention" filter states its reason without opening diagnostics.
  /// The path line already covers a missing content path, so that issue is
  /// not repeated here. Hovering lists every reason.
  List<Widget> _attentionLine(BuildContext context) {
    final issues = library.issues
        .where(
          (issue) =>
              issue.severity != IssueSeverity.information &&
              !(issue.code == 'missing_content_path' &&
                  (library.contentPath == null ||
                      library.contentPath!.isEmpty)),
        )
        .toList(growable: false);
    if (issues.isEmpty) return const <Widget>[];
    final ordered = issues.toList()
      ..sort(
        (left, right) => right.severity.index.compareTo(left.severity.index),
      );
    String textOf(LibraryIssue issue) => context.l10n.issueMessage(
      issue.code,
      issue.message,
      version: library.minimumKontaktVersion,
      visibility: library.visibility,
      snpid: library.snpid,
      catalogSnpid: library.catalogSnpid,
      catalogConflictOwner: library.catalogConflictOwner,
    );
    final primary = ordered.first;
    final tooltipLines = <String>[
      ...ordered.map(textOf),
      if (library.originPaths.isNotEmpty)
        '${context.l10n.tr('diagnosticSourcesLabel')}: '
            '${library.originPaths.join('; ')}',
    ];
    return <Widget>[
      const SizedBox(height: 2),
      Tooltip(
        message: tooltipLines.join('\n'),
        child: Text(
          textOf(primary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: primary.severity == IssueSeverity.error
                ? const Color(0xFFFF806E)
                : const Color(0xFFFFB56B),
            fontSize: 11,
          ),
        ),
      ),
    ];
  }
}

class _SnpidChip extends StatelessWidget {
  const _SnpidChip({required this.snpid});

  final String? snpid;

  @override
  Widget build(BuildContext context) {
    final normalized = snpid?.trim().toUpperCase();
    final value = normalized == null || normalized.isEmpty ? '—' : normalized;
    final tooltip = 'SNPID: $value';
    final color = Theme.of(context).colorScheme.secondary;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        label: tooltip,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _HealthChip extends StatelessWidget {
  const _HealthChip({required this.health});
  final LibraryHealth health;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (health) {
      LibraryHealth.healthy => (
        context.l10n.tr('healthHealthy'),
        const Color(0xFF61D39A),
        Icons.check_circle_rounded,
      ),
      LibraryHealth.warning => (
        context.l10n.tr('healthIncomplete'),
        const Color(0xFFFFB56B),
        Icons.warning_rounded,
      ),
      LibraryHealth.error => (
        context.l10n.tr('healthErrors'),
        const Color(0xFFFF806E),
        Icons.error_rounded,
      ),
    };
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        child: Container(
          width: 30,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(icon, size: 14, color: color),
        ),
      ),
    );
  }
}

class _DiagnosticsView extends StatelessWidget {
  const _DiagnosticsView({required this.controller, required this.actions});
  final LibraryInventoryController controller;
  final _LibraryActionController actions;

  @override
  Widget build(BuildContext context) {
    final diagnostics = controller.snapshot?.diagnostics ?? const [];
    final libraries =
        controller.snapshot?.libraries
            .where((library) => library.issues.isNotEmpty)
            .toList() ??
        const <KontaktLibrary>[];
    final alignableLibraries = libraries
        .where((library) => library.canAlignSnpid)
        .toList(growable: false);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PageHeader(
            eyebrow: context.l10n.tr('diagnosticsEyebrow'),
            title: context.l10n.tr('diagnosticsTitle'),
            subtitle: context.l10n.tr('diagnosticsSubtitle'),
            actions: [
              if (alignableLibraries.isNotEmpty)
                FilledButton.icon(
                  key: const ValueKey('align-all-snpids-button'),
                  onPressed: controller.mutationInProgress
                      ? null
                      : () => actions.alignSnpids(context, alignableLibraries),
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                  label: Text(
                    context.l10n.format('alignAllSnpids', {
                      'count': alignableLibraries.length,
                    }),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Expanded(
            child: diagnostics.isEmpty && libraries.isEmpty
                ? _CenteredMessage(
                    icon: Icons.verified_outlined,
                    title: context.l10n.tr('allGood'),
                    message: context.l10n.tr('allGoodMessage'),
                  )
                : ListView(
                    children: [
                      for (final diagnostic in diagnostics)
                        _DiagnosticTile(
                          title: context.l10n.diagnosticTitle(
                            diagnostic.code,
                            diagnostic.title,
                          ),
                          message: context.l10n.diagnosticMessage(
                            diagnostic.code,
                            diagnostic.message,
                            detail: diagnostic.detail,
                          ),
                          severity: diagnostic.severity,
                        ),
                      for (final library in libraries)
                        for (final issue in library.issues)
                          _DiagnosticTile(
                            library: library,
                            actions: actions,
                            actionKey:
                                'diagnostic-actions-${library.id}-${issue.code}',
                            title: library.name,
                            message: <String>[
                              context.l10n.issueMessage(
                                issue.code,
                                issue.message,
                                version: library.minimumKontaktVersion,
                                visibility: library.visibility,
                                snpid: library.snpid,
                                catalogSnpid: library.catalogSnpid,
                                catalogConflictOwner:
                                    library.catalogConflictOwner,
                              ),
                              if (library.originPaths.isNotEmpty)
                                '${context.l10n.tr('diagnosticSourcesLabel')}: '
                                    '${library.originPaths.join(' | ')}',
                            ].join('\n'),
                            severity: issue.severity,
                            suffix: library.snpid?.toUpperCase(),
                          ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _DiagnosticTile extends StatelessWidget {
  const _DiagnosticTile({
    required this.title,
    required this.message,
    required this.severity,
    this.library,
    this.actions,
    this.actionKey,
    this.suffix,
  });
  final String title;
  final String message;
  final IssueSeverity severity;
  final KontaktLibrary? library;
  final _LibraryActionController? actions;
  final String? actionKey;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final colors = context.klmColors;
    final (color, icon) = switch (severity) {
      IssueSeverity.information => (
        const Color(0xFF7CA8FF),
        Icons.info_outline_rounded,
      ),
      IssueSeverity.warning => (
        const Color(0xFFFFB56B),
        Icons.warning_amber_rounded,
      ),
      IssueSeverity.error => (
        const Color(0xFFFF806E),
        Icons.error_outline_rounded,
      ),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: TextStyle(color: colors.secondaryText, fontSize: 12),
                ),
              ],
            ),
          ),
          if (suffix != null)
            Text(
              suffix!,
              style: TextStyle(color: colors.tertiaryText, fontSize: 11),
            ),
          if (library != null && actions != null) ...[
            const SizedBox(width: 8),
            _DiagnosticActionsMenu(
              actionKey: actionKey,
              library: library!,
              actions: actions!,
            ),
          ],
        ],
      ),
    );
  }
}

class _DiagnosticActionsMenu extends StatelessWidget {
  const _DiagnosticActionsMenu({
    required this.actionKey,
    required this.library,
    required this.actions,
  });

  final String? actionKey;
  final KontaktLibrary library;
  final _LibraryActionController actions;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      key: actionKey == null ? null : ValueKey(actionKey),
      tooltip: context.l10n.tr('actions'),
      icon: Icon(Icons.more_horiz_rounded, color: context.klmColors.mutedIcon),
      onSelected: (value) {
        if (value == 'alignSnpid') {
          actions.alignSnpids(context, <KontaktLibrary>[library]);
        }
        if (value == 'createMissingXml') {
          actions.createMissingXml(context, library);
        }
        if (value == 'rebuildNicnt') {
          actions.rebuildNicntTrailer(context, library);
        }
        if (value == 'createRootNicnt') {
          actions.createRootNicnt(context, library);
        }
        if (value == 'reveal') actions.revealLibrary(context, library);
        if (value == 'repair') actions.repairLibrary(context, library);
        if (value == 'relocate') actions.relocateLibrary(context, library);
        if (value == 'remove') actions.removeLibrary(context, library);
      },
      itemBuilder: (_) => [
        if (!library.hasServiceCenter &&
            library.contentPath != null &&
            actions.controller.platform.capabilities.platformName == 'Windows')
          PopupMenuItem(
            value: 'createMissingXml',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.note_add_outlined),
              title: Text(context.l10n.tr('createMissingXmlTitle')),
            ),
          ),
        if (library.issues.any((issue) => issue.code == 'missing_root_nicnt') &&
            actions.controller.platform.capabilities.platformName == 'Windows')
          PopupMenuItem(
            value: 'createRootNicnt',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.post_add_outlined),
              title: Text(context.l10n.tr('createRootNicntTitle')),
            ),
          ),
        if (library.issues.any(
              (issue) => issue.code == 'nicnt_trailer_anomaly',
            ) &&
            actions.controller.platform.capabilities.platformName == 'Windows')
          PopupMenuItem(
            value: 'rebuildNicnt',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.build_circle_outlined),
              title: Text(context.l10n.tr('rebuildNicntTitle')),
            ),
          ),
        if (library.canAlignSnpid)
          PopupMenuItem(
            value: 'alignSnpid',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.auto_fix_high_rounded),
              title: Text(context.l10n.tr('alignSnpid')),
            ),
          ),
        if (library.contentPath != null)
          PopupMenuItem(
            value: 'reveal',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.folder_open_outlined),
              title: Text(context.l10n.tr('showInFolder')),
            ),
          ),
        PopupMenuItem(
          value: 'repair',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.build_outlined),
            title: Text(context.l10n.tr('repairRecords')),
          ),
        ),
        PopupMenuItem(
          value: 'relocate',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.drive_file_move_outline),
            title: Text(context.l10n.tr('relocateLibrary')),
          ),
        ),
        PopupMenuItem(
          value: 'remove',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.delete_outline_rounded),
            title: Text(context.l10n.tr('removeRecords')),
          ),
        ),
      ],
    );
  }
}

class _ActivityView extends StatelessWidget {
  const _ActivityView({required this.controller});
  final LibraryInventoryController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PageHeader(
            eyebrow: context.l10n.tr('activityEyebrow'),
            title: context.l10n.tr('activityTitle'),
            subtitle: context.l10n.tr('activitySubtitle'),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: controller.logs.isEmpty
                ? _CenteredMessage(
                    icon: Icons.history_rounded,
                    title: context.l10n.tr('noActivity'),
                    message: context.l10n.tr('noActivityMessage'),
                  )
                : ListView.separated(
                    itemCount: controller.logs.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final log = controller.logs[index];
                      final time =
                          '${log.timestamp.hour.toString().padLeft(2, '0')}:${log.timestamp.minute.toString().padLeft(2, '0')}:${log.timestamp.second.toString().padLeft(2, '0')}';
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 7,
                        ),
                        leading: CircleAvatar(
                          backgroundColor:
                              (log.isError
                                      ? const Color(0xFFFF806E)
                                      : const Color(0xFF61D39A))
                                  .withValues(alpha: 0.12),
                          child: Icon(
                            log.isError
                                ? Icons.close_rounded
                                : Icons.check_rounded,
                            color: log.isError
                                ? const Color(0xFFFF806E)
                                : const Color(0xFF61D39A),
                            size: 18,
                          ),
                        ),
                        title: Text(context.l10n.operationTitle(log.code)),
                        subtitle: Text(
                          context.l10n.operationDetail(
                            log.code,
                            log.detail,
                            count: log.count,
                          ),
                        ),
                        trailing: Text(
                          time,
                          style: TextStyle(
                            color: context.klmColors.tertiaryText,
                            fontSize: 11,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SettingsView extends StatelessWidget {
  const _SettingsView({
    required this.localeController,
    required this.themeController,
    this.portableSupport,
  });

  final LocaleController localeController;
  final ThemeController themeController;
  final WindowsPortableSupport? portableSupport;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PageHeader(title: context.l10n.tr('settingsTitle')),
          const SizedBox(height: 24),
          _LanguageSettingsCard(localeController: localeController),
          const SizedBox(height: 14),
          _ThemeSettingsCard(themeController: themeController),
          if (Platform.isWindows && portableSupport != null) ...[
            const SizedBox(height: 14),
            _PortableSettingsCard(support: portableSupport!),
          ],
        ],
      ),
    );
  }
}

class _LanguageSettingsCard extends StatelessWidget {
  const _LanguageSettingsCard({required this.localeController});

  final LocaleController localeController;

  @override
  Widget build(BuildContext context) {
    return _SettingsCard(
      icon: Icons.translate_rounded,
      title: context.l10n.tr('languageSection'),
      description: context.l10n.tr('languageDescription'),
      child: SizedBox(
        width: 205,
        child: DropdownButtonFormField<AppLanguage>(
          initialValue: localeController.language,
          isExpanded: true,
          decoration: const InputDecoration(isDense: true),
          items: AppLanguage.values
              .map(
                (language) => DropdownMenuItem(
                  value: language,
                  child: Text(
                    language.nativeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(growable: false),
          onChanged: (language) {
            if (language != null) localeController.setLanguage(language);
          },
        ),
      ),
    );
  }
}

class _PortableSettingsCard extends StatelessWidget {
  const _PortableSettingsCard({required this.support});

  final WindowsPortableSupport support;

  Future<void> _toggle(BuildContext context, bool enabled) async {
    if (!enabled) {
      await support.configure(enabled: false);
      return;
    }
    if (support.rootPath == null) {
      await _chooseRoot(context, enableAfterSelection: true);
    } else {
      await support.configure(enabled: true);
    }
  }

  Future<void> _chooseRoot(
    BuildContext context, {
    bool enableAfterSelection = false,
  }) async {
    const options = FileDialogOptions(canCreateDirectories: false);
    final selected = await FileSelectorPlatform.instance
        .getDirectoryPathWithOptions(options);
    if (selected == null || !context.mounted) return;

    final settingsPath =
        '$selected${Platform.pathSeparator}UserData${Platform.pathSeparator}Settings.cfg';
    if (!File(settingsPath).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.tr('portableInvalidPath'))),
      );
      return;
    }

    await support.configure(
      enabled: enableAfterSelection || support.enabled,
      rootPath: selected,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: support,
      builder: (context, _) => _SettingsCard(
        icon: Icons.usb_rounded,
        title: context.l10n.tr('portableSection'),
        description: context.l10n.tr('portableDescription'),
        child: SizedBox(
          width: 310,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CheckboxListTile(
                key: const ValueKey('portable-support-checkbox'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: support.enabled,
                onChanged: (value) {
                  if (value != null) _toggle(context, value);
                },
                title: Text(context.l10n.tr('portableEnable')),
              ),
              OutlinedButton.icon(
                key: const ValueKey('portable-path-button'),
                onPressed: () => _chooseRoot(context),
                icon: const Icon(Icons.folder_open_outlined, size: 18),
                label: Text(context.l10n.tr('portableChoosePath')),
              ),
              if (support.rootPath != null) ...[
                const SizedBox(height: 6),
                Text(
                  support.rootPath!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.klmColors.secondaryText,
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.klmColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFF7CA8FF).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: const Color(0xFF658FE5), size: 21),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: TextStyle(color: colors.secondaryText, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 18),
          child,
        ],
      ),
    );
  }
}

class _ThemeSettingsCard extends StatelessWidget {
  const _ThemeSettingsCard({required this.themeController});

  final ThemeController themeController;

  @override
  Widget build(BuildContext context) {
    return _SettingsCard(
      icon: Icons.contrast_rounded,
      title: context.l10n.tr('themeSection'),
      description: context.l10n.tr('themeDescription'),
      child: SizedBox(
        width: 205,
        child: DropdownButtonFormField<AppThemePreference>(
          initialValue: themeController.preference,
          isExpanded: true,
          decoration: const InputDecoration(isDense: true),
          items: AppThemePreference.values
              .map(
                (preference) => DropdownMenuItem(
                  value: preference,
                  child: Text(
                    context.l10n.tr('theme_${preference.name}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(growable: false),
          onChanged: (preference) {
            if (preference != null) {
              themeController.setPreference(preference);
            }
          },
        ),
      ),
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.klmColors;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: colors.mutedIcon),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.secondaryText, height: 1.4),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
