import 'dart:convert';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart' as enc;
import 'package:html/dom.dart';

import '../extractor_support.dart';

part 'vidhide_support.dart';

const String _keyHex = '1d54a1d53c1d56e1d6811d53c1d6831d';
const String _ivPrefix = '1f5101f5dd1f5111f6aa1f6e126a1';

class VidHideExtractor implements StreamExtractor {
  const VidHideExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(
        url,
        headers: options.headers,
      );
      if (response.status < 200 || response.status >= 300) {
        return ExtractorResult.empty;
      }
      final String playerUrl = response.url.isNotEmpty ? response.url : url;
      final Document document = parseHtml(response.body);
      String unpacked = '';
      for (final Element element in document.querySelectorAll('script')) {
        final String source = element.text;
        if (source.contains('eval(function(p,a,c,k,e,d)')) {
          final String candidate = unpackJs(source);
          if (candidate.isNotEmpty && candidate != source) {
            unpacked = candidate;
            break;
          }
        }
      }
      if (unpacked.isEmpty) {
        return await _videosFromPlayerApi(
          network,
          Uri.parse(playerUrl),
          options,
        );
      }
      final List<String> playlists = [];
      for (final RegExpMatch match in RegExp(
        r'"((?:https?:/)?/[^"]*m3u8[^"]*)"',
      ).allMatches(unpacked)) {
        final String? fixed = absoluteUrl(match.group(1)!, url);
        if (fixed != null && !playlists.contains(fixed)) {
          playlists.add(fixed);
        }
      }
      final List<ExtractorTrack> subtitles = _extractSubtitles(unpacked, url);
      final List<ExtractorSource> sources = [];
      final List<ExtractorTrack> tracks = [];
      final Set<String> seenTracks = {};
      for (final String playlist in playlists) {
        try {
          final ExtractorResult result = await extractHls(
            network,
            playlist,
            referer: url,
            baseHeaders: options.headers,
            hoster: 'VidHide',
            subtitles: subtitles,
            labelFor: (String quality) =>
                label(options.prefix, 'VidHide', quality),
          );
          sources.addAll(result.sources);
          for (final ExtractorTrack track in result.subtitles) {
            if (seenTracks.add('${track.url}\u0000${track.label}')) {
              tracks.add(track);
            }
          }
        } catch (_) {}
      }
      if (sources.isEmpty && subtitles.isNotEmpty) {
        for (final ExtractorTrack track in subtitles) {
          if (seenTracks.add('${track.url}\u0000${track.label}')) {
            tracks.add(track);
          }
        }
      }
      return ExtractorResult(sources: sources, subtitles: tracks);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
