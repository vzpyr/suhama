import '../../core/models.dart';

abstract final class SampleStreams {
  static const List<StreamOption> testSources = [
    StreamOption(
      label: 'Big Buck Bunny · HLS adaptive',
      url: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
      hoster: 'Mux demo',
      quality: 'Auto',
    ),
    StreamOption(
      label: 'Tears of Steel · HLS',
      url: 'https://demo.unified-streaming.com/k8s/features/stable/video/tears-of-steel/tears-of-steel.ism/.m3u8',
      hoster: 'Unified demo',
      quality: '1080p',
    ),
    StreamOption(
      label: 'Sintel trailer · MP4',
      url: 'https://media.w3.org/2010/05/sintel/trailer.mp4',
      hoster: 'W3C demo',
      quality: '720p',
    ),
  ];

  static List<PlayerEpisodeItem> demoEpisodes({required String title}) {
    return [
      PlayerEpisodeItem(
        number: 1,
        title: title,
        subtitle: 'Test stream',
        sources: testSources,
      ),
    ];
  }
}
