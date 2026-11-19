import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/state_provider.dart';
import '../theme/colors.dart';
import '../theme/typography.dart';
import 'cyber_badge.dart';

class TorrentSelectionDialog extends StatefulWidget {
  final String title;
  final String defaultQuery;
  final int? mediaId;
  final String? mediaKind;

  const TorrentSelectionDialog({
    super.key,
    required this.title,
    required this.defaultQuery,
    this.mediaId,
    this.mediaKind,
  });

  @override
  State<TorrentSelectionDialog> createState() => _TorrentSelectionDialogState();
}

class _TorrentSelectionDialogState extends State<TorrentSelectionDialog> {
  late final TextEditingController _queryController;
  bool _isLoading = false;
  String? _error;
  List<Map<String, dynamic>> _candidates = [];

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController(text: widget.defaultQuery);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _executeSearch(_queryController.text);
    });
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _executeSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final sp = context.read<StateProvider>();
      final results = await sp.searchTorrents(trimmed);
      if (mounted) {
        setState(() {
          _candidates = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _downloadCandidate(Map<String, dynamic> candidate) async {
    final magnet =
        candidate['magnet']?.toString() ?? candidate['link']?.toString();
    final releaseTitle = candidate['title']?.toString() ?? widget.title;

    if (magnet == null || magnet.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Error: No valid magnet link found for this release'),
        ),
      );
      return;
    }

    final sp = context.read<StateProvider>();
    final category = widget.mediaKind != null
        ? 'genrl:${widget.mediaKind}'
        : 'genrl';

    // 1. Grab torrent directly into qBittorrent
    await sp.grabTorrent(magnet, category: category);

    // 2. Also register download in media table if mediaId provided
    if (widget.mediaId != null) {
      if (widget.mediaKind == 'movie') {
        sp.moviesCubit.downloadMovie(widget.mediaId!);
      } else if (widget.mediaKind == 'series') {
        sp.dramasCubit.downloadSeasonPack(widget.mediaId!);
      }
    }

    if (mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.check_circle,
                color: ObsidianColors.tertiary,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Started download: $releaseTitle',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          backgroundColor: ObsidianColors.surfaceContainerHigh,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: ObsidianColors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: ObsidianColors.border, width: 1),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: ObsidianColors.primary.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.cloud_download_rounded,
                      color: ObsidianColors.primary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Select Torrent Option',
                          style: ObsidianTypography.headlineLg(),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.title,
                          style: ObsidianTypography.bodySm(
                            color: ObsidianColors.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close,
                      color: ObsidianColors.outline,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Search Bar
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _queryController,
                      style: ObsidianTypography.bodyMd(),
                      onSubmitted: _executeSearch,
                      decoration: InputDecoration(
                        hintText: 'Search torrent title or keyword...',
                        hintStyle: ObsidianTypography.bodySm(
                          color: ObsidianColors.outline,
                        ),
                        prefixIcon: const Icon(
                          Icons.search,
                          size: 18,
                          color: ObsidianColors.outline,
                        ),
                        filled: true,
                        fillColor: ObsidianColors.surfaceContainerLow,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: ObsidianColors.border,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: ObsidianColors.border,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: ObsidianColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.search, size: 16),
                    label: const Text('Search'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ObsidianColors.primary,
                      foregroundColor: ObsidianColors.onPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: _isLoading
                        ? null
                        : () => _executeSearch(_queryController.text),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Content Area
              Expanded(child: _buildCandidatesList()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCandidatesList() {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: ObsidianColors.primary),
            const SizedBox(height: 16),
            Text(
              'Searching torrent indexers & trackers...',
              style: ObsidianTypography.bodyMd(
                color: ObsidianColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 36,
              color: ObsidianColors.error,
            ),
            const SizedBox(height: 12),
            Text(
              'Search error: $_error',
              style: ObsidianTypography.bodySm(color: ObsidianColors.error),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => _executeSearch(_queryController.text),
              child: const Text('Retry Search'),
            ),
          ],
        ),
      );
    }

    if (_candidates.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 48,
              color: ObsidianColors.outline,
            ),
            const SizedBox(height: 12),
            Text(
              'No candidate torrents found',
              style: ObsidianTypography.titleSm(),
            ),
            const SizedBox(height: 6),
            Text(
              'Try simplifying your query in the search bar above.',
              style: ObsidianTypography.bodySm(
                color: ObsidianColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      itemCount: _candidates.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final c = _candidates[index];
        final title = c['title']?.toString() ?? 'Unknown Release';
        final seeders = (c['seeders'] as num?)?.toInt() ?? 0;
        final sizeText = c['size_text']?.toString() ?? 'Unknown size';
        final parsed = c['parsed'] is Map<String, dynamic>
            ? (c['parsed'] as Map<String, dynamic>)
            : <String, dynamic>{};
        final resolution = parsed['resolution']?.toString() ?? '1080p';
        final group = parsed['group']?.toString();

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: ObsidianColors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: ObsidianColors.border, width: 1),
          ),
          child: Row(
            children: [
              // Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: ObsidianTypography.bodyMd(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        CyberBadge(
                          label: resolution.toUpperCase(),
                          customColor: resolution.contains('2160')
                              ? ObsidianColors.secondary
                              : ObsidianColors.primary,
                        ),
                        CyberBadge(
                          label: sizeText,
                          customColor: ObsidianColors.onSurfaceVariant,
                        ),
                        CyberBadge(
                          label: '$seeders seeds',
                          customColor: seeders >= 5
                              ? ObsidianColors.tertiary
                              : seeders >= 1
                              ? ObsidianColors.secondary
                              : ObsidianColors.error,
                        ),
                        if (group != null && group.isNotEmpty && group != '-')
                          CyberBadge(
                            label: group,
                            customColor: ObsidianColors.outline,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),

              // Action button
              ElevatedButton.icon(
                icon: const Icon(Icons.download, size: 16),
                label: const Text('Download'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ObsidianColors.primary,
                  foregroundColor: ObsidianColors.onPrimary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () => _downloadCandidate(c),
              ),
            ],
          ),
        );
      },
    );
  }
}
