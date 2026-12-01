import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants/app_version.dart';
import '../../services/state_provider.dart';
import '../../services/update_checker.dart';
import '../../theme/colors.dart';
import '../../theme/typography.dart';

class SettingsAboutSection extends StatelessWidget {
  const SettingsAboutSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<StateProvider>();
    final update = state.rawAvailableUpdate;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ObsidianColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ObsidianColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: ObsidianColors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.info_outline_rounded,
                  size: 20,
                  color: ObsidianColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'About Genrl Downloader',
                    style: ObsidianTypography.titleSm(),
                  ),
                  Text(
                    'Software release, build details and platform environment',
                    style: ObsidianTypography.bodySm(
                      color: ObsidianColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: ObsidianColors.border),
          const SizedBox(height: 16),
          Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              _buildDetailItem('Version', kAppVersion),
              _buildDetailItem('Git Short Hash', kGitShortHash),
              _buildDetailItem('Build Date', kBuildDate),
              _buildDetailItem('Full Build', kAppBuildInfo),
              _buildDetailItem(
                'Platform',
                '${Platform.operatingSystem} (${Platform.version.split(' ').first})',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: state.isCheckingUpdate ? null : state.checkForUpdates,
                icon: state.isCheckingUpdate
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 16),
                label: Text(
                  state.isCheckingUpdate
                      ? 'Checking...'
                      : 'Check for Updates',
                ),
              ),
              const SizedBox(width: 12),
              if (update != null)
                FilledButton.icon(
                  onPressed: () => openReleaseUrl(update.releaseUrl),
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: Text('Download ${update.latestVersion}'),
                )
              else
                Text(
                  'Up to date ($kAppVersion)',
                  style: ObsidianTypography.bodySm(
                    color: ObsidianColors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: ObsidianTypography.labelBadge(color: ObsidianColors.outline),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: ObsidianTypography.monoCode(color: ObsidianColors.onSurface),
        ),
      ],
    );
  }
}
