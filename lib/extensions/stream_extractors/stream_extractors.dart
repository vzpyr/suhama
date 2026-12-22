import 'extractor_support.dart';
import 'providers/providers.dart';

typedef StreamExtractorBuilder = StreamExtractor Function(
  ExtractorNetwork network,
);

final Map<String, StreamExtractorBuilder> _streamExtractors = {
  'abyss': AbyssExtractor.new,
  'blogger': BloggerExtractor.new,
  'burstcloud': BurstCloudExtractor.new,
  'dailymotion': DailymotionExtractor.new,
  'doodstream': DoodstreamExtractor.new,
  'embed4me': Embed4MeExtractor.new,
  'fastream': FastreamExtractor.new,
  'filemoon': FilemoonExtractor.new,
  'fourshared': FourSharedExtractor.new,
  'gdriveplayer': GDrivePlayerExtractor.new,
  'goodstream': GoodStreamExtractor.new,
  'googledrive': GoogleDriveExtractor.new,
  'lulu': LuluExtractor.new,
  'maxstream': MaxStreamExtractor.new,
  'mediafire': MediaFireExtractor.new,
  'mixdrop': MixDropExtractor.new,
  'mp4upload': Mp4UploadExtractor.new,
  'okru': OkruExtractor.new,
  'pixeldrain': PixelDrainExtractor.new,
  'rumble': RumbleExtractor.new,
  'sendvid': SendvidExtractor.new,
  'sibnet': SibnetExtractor.new,
  'solidfiles': SolidFilesExtractor.new,
  'streamlare': StreamLareExtractor.new,
  'streamtape': StreamTapeExtractor.new,
  'streamwish': StreamWishExtractor.new,
  'streamz': StreamZExtractor.new,
  'uqload': UqloadExtractor.new,
  'upstream': UpstreamExtractor.new,
  'vidara': VidaraExtractor.new,
  'vidbom': VidBomExtractor.new,
  'vidguard': VidGuardExtractor.new,
  'vidhide': VidHideExtractor.new,
  'vidmoly': VidMolyExtractor.new,
  'vido': VidoExtractor.new,
  'vidoza': VidozaExtractor.new,
  'vimeos': VimeosExtractor.new,
  'vk': VkExtractor.new,
  'voe': VoeExtractor.new,
  'vudeo': VudeoExtractor.new,
  'yourupload': YourUploadExtractor.new,
  'youtube': YouTubeExtractor.new,
};

final List<String> streamExtractorNames = List<String>.unmodifiable(
  _streamExtractors.keys,
);

Future<ExtractorResult> runStreamExtractor({
  required String name,
  required String url,
  required ExtractorOptions options,
  required ExtractorNetwork network,
}) async {
  final StreamExtractorBuilder? builder =
      _streamExtractors[name.trim().toLowerCase()];
  if (builder == null) {
    return ExtractorResult.empty;
  }
  return builder(network).extract(url, options);
}
