import '../../models/activity_item.dart';
import '../../models/library_item.dart';
import '../core_bridge_parsers.dart';
import 'state_context.dart';

mixin LibraryStateMixin on StateContext {
  List<LibraryShow> _shows = [];
  bool _isLoadingShows = false;
  String? _showsError;

  @override
  List<LibraryShow> get shows => _shows;
  List<LibraryShow> get trackedShows => _shows;
  bool get isLoadingShows => _isLoadingShows;
  String? get showsError => _showsError;

  void updateShowInList(LibraryShow updated) {
    final idx = _shows.indexWhere((s) => s.malId == updated.malId);
    if (idx != -1) {
      _shows[idx] = updated;
    }
  }

  @override
  Future<void> refreshShows({String? status}) async {
    _isLoadingShows = true;
    _showsError = null;
    try {
      final items = await bridge.getShows(status: status);
      _shows = List<LibraryShow>.from(items);
      // The list row has no seasons or episodes: reload the open show rather
      // than replacing its detail with the row.
      if (selectedShow != null) {
        await loadShowDetail(selectedShow!.malId);
      }
    } catch (e) {
      _showsError = e.toString();
    } finally {
      _isLoadingShows = false;
      notifyListeners();
    }
  }

  Future<void> toggleShowAuto(int malId) async {
    final idx = _shows.indexWhere((s) => s.malId == malId);
    if (idx != -1) {
      final current = _shows[idx];
      final next = !current.auto;
      _shows[idx] = current.copyWith(auto: next);
      notifyListeners();
      await bridge.setShowAuto(malId, next);
      addActivityEvent(
        ActivityItem(
          id: DateTime.now().millisecondsSinceEpoch,
          level: ActivityLevel.info,
          message: 'Show ${current.title} auto-download set to $next',
          timestamp: DateTime.now(),
          malId: malId,
        ),
      );
    }
  }

  Future<bool> updateShowDetails({
    required int malId,
    double? rating,
    String? status,
    int? watchedEpisodes,
    int? downloadedEpisodes,
    bool? auto,
  }) async {
    final idx = _shows.indexWhere((s) => s.malId == malId);
    final old = idx != -1
        ? _shows[idx]
        : (selectedShow?.malId == malId ? selectedShow : null);
    if (old != null) {
      final updated = old.copyWith(
        score: rating != null ? rating.roundToDouble() : old.score,
        status: status ?? old.status,
        watchedEpisodes: watchedEpisodes ?? old.watchedEpisodes,
        downloadedEpisodes: downloadedEpisodes ?? old.downloadedEpisodes,
        auto: auto ?? old.auto,
      );
      if (idx != -1) _shows[idx] = updated;
      if (selectedShow?.malId == malId) {
        selectedShow = updated;
      }
      notifyListeners();
    }

    final hasMalFields =
        rating != null || status != null || watchedEpisodes != null;
    if (hasMalFields) {
      final result = await bridge.updateMalEntry(
        malId,
        status: status,
        watchedEpisodes: watchedEpisodes,
        score: rating?.round(),
      );
      if (result == null) {
        if (idx != -1 && old != null) {
          _shows[idx] = old;
          if (selectedShow?.malId == malId) {
            selectedShow = old;
          }
        }
        addActivityEvent(
          ActivityItem(
            id: DateTime.now().millisecondsSinceEpoch,
            level: ActivityLevel.error,
            message:
                'Failed to update show #$malId: ${bridge.lastError ?? 'unknown error'}',
            timestamp: DateTime.now(),
            malId: malId,
          ),
        );
        notifyListeners();
        return false;
      }

      final synced = result['synced_to_mal'] == true;
      final malError = result['mal_error']?.toString();
      final persistedStatus = formatShowStatus(result['status']?.toString());
      final persistedWatched =
          (result['watched_episodes'] as num?)?.toInt() ?? watchedEpisodes;
      final persistedScore = (result['score'] as num?)?.toDouble();

      final current = idx != -1
          ? _shows[idx]
          : (selectedShow?.malId == malId ? selectedShow : null);
      if (current != null) {
        final syncedShow = current.copyWith(
          status: persistedStatus,
          watchedEpisodes: persistedWatched ?? current.watchedEpisodes,
          score: persistedScore ?? current.score,
        );
        if (idx != -1) _shows[idx] = syncedShow;
        if (selectedShow?.malId == malId) {
          selectedShow = syncedShow;
        }
      }

      final summary = [
        if (rating != null) 'Rating: ★${rating.round()}',
        if (status != null) 'Status: $persistedStatus',
        if (watchedEpisodes != null)
          'Watched: ${persistedWatched ?? watchedEpisodes} eps',
      ].join(', ');
      addActivityEvent(
        ActivityItem(
          id: DateTime.now().millisecondsSinceEpoch,
          level: synced ? ActivityLevel.info : ActivityLevel.warn,
          message: synced
              ? 'Synced show #$malId to MAL ($summary)'
              : 'Saved show #$malId locally ($summary); MAL sync skipped: ${malError ?? 'not connected'}',
          timestamp: DateTime.now(),
          malId: malId,
        ),
      );
      notifyListeners();
      return true;
    }

    addActivityEvent(
      ActivityItem(
        id: DateTime.now().millisecondsSinceEpoch,
        level: ActivityLevel.info,
        message: 'Updated show #$malId',
        timestamp: DateTime.now(),
        malId: malId,
      ),
    );
    notifyListeners();
    return true;
  }

  Future<bool> grabNextAvailable() async {
    final watchingShows = _shows.where((s) => s.status == 'Watching').toList();
    for (final show in watchingShows) {
      if (show.downloadedEpisodes < show.totalEpisodes) {
        final nextEp = show.downloadedEpisodes + 1;
        await downloadEpisode(show.malId, nextEp);
        return true;
      }
    }
    selectPage(4);
    return false;
  }
}
