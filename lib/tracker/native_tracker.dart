import '../core/enums.dart';
import '../core/models.dart';

enum NativeTrackerService {
  anilist('AniList'),
  simkl('Simkl'),
  hardcover('Hardcover');

  const NativeTrackerService(this.label);

  final String label;
}

NativeTrackerService nativeTrackerForSummary(MediaSummary summary) {
  final String provider = summary.provider.trim().toLowerCase();
  return switch (provider) {
    'simkl' => NativeTrackerService.simkl,
    'hardcover' => NativeTrackerService.hardcover,
    'anilist' => NativeTrackerService.anilist,
    _ =>
      summary.domain == MediaDomain.tv
          ? NativeTrackerService.simkl
          : NativeTrackerService.anilist,
  };
}
