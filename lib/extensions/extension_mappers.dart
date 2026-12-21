import '../core/models.dart';
import '../players/image/image_page_model.dart';
import '../players/text/text_page_model.dart';
import 'extension_models.dart';

EpisodeInfo extensionEntryToEpisode(ExtensionEntry entry, int index) {
  return EpisodeInfo(
    number: entry.number ?? index + 1,
    title: entry.title,
    season: entry.season,
    description: entry.description,
    thumbnailUrl: entry.thumbnailUrl,
    airDate: entry.airDate,
    isAired: entry.isAired,
  );
}

List<StreamOption> streamOptionsFromVideoContent(
  ExtensionVideoContent content,
) {
  final List<ExternalSubtitle> subtitles = content.subtitles;
  return [
    for (int i = 0; i < content.sources.length; i++)
      _streamOption(content.sources[i], i, subtitles),
  ];
}

StreamOption _streamOption(
  ExtensionStreamSource source,
  int index,
  List<ExternalSubtitle> subtitles,
) {
  final String explicitLabel = source.label?.trim() ?? '';
  final List<String> metadata = [
    if ((source.hoster?.trim() ?? '').isNotEmpty) source.hoster!.trim(),
    if ((source.quality?.trim() ?? '').isNotEmpty) source.quality!.trim(),
  ];
  final String label = explicitLabel.isNotEmpty
      ? explicitLabel
      : metadata.isNotEmpty
      ? metadata.join(' · ')
      : 'Stream ${index + 1}';
  return StreamOption(
    label: label,
    url: source.url,
    headers: Map<String, String>.unmodifiable(source.headers),
    hoster: source.hoster,
    quality: source.quality,
    subtitles: subtitles,
  );
}

ReaderChapterSource mangaChapterFromContent({
  required String idPrefix,
  required String label,
  required ExtensionMangaContent content,
  String? description,
}) {
  final List<MangaPageSource> pages = [
    for (int i = 0; i < content.pages.length; i++)
      MangaPageSource.network(
        id: '${idPrefix}_$i',
        uri: content.pages[i].url,
        headers: content.pages[i].headers,
      ),
  ];
  return ReaderChapterSource(
    label: label,
    description: description,
    pages: pages,
  );
}

ReaderTextSource textSourceFromChapter({
  required String label,
  required ExtensionChapterContent content,
  String? description,
}) {
  return ReaderTextSource(
    label: label,
    content: content.content,
    description: description,
  );
}
