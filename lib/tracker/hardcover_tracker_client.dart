import 'package:dio/dio.dart';

import '../core/config.dart';
import '../core/network.dart';
import 'hardcover_tracker_models.dart';

class HardcoverAuthException extends AppNetworkException {
  const HardcoverAuthException(super.message, {super.statusCode = 401});
}

class HardcoverTrackerClient {
  HardcoverTrackerClient(this._dio);

  final Dio _dio;

  static const String bookFields = '''
id
title
subtitle
description
image {
  url
}
release_year
pages
rating
ratings_count
users_count
reviews_count
book_category_id
contributions(limit: 4) {
  author {
    name
  }
}
taggings(limit: 8) {
  tag {
    tag
    tag_category {
      category
    }
  }
}
''';

  static const String _entryFields = '''
id
book_id
status_id
rating
private_notes
review_markdown
review_has_spoilers
privacy_setting_id
date_added
updated_at
read_count
user_book_reads(order_by: {id: desc}, limit: 1) {
  id
  progress_pages
  started_at
  finished_at
}
''';

  static const String _viewerQuery = '''
query {
  me {
    id
    username
    name
  }
}
''';

  static const String _entryQuery =
      '''
query (\$bookId: Int!, \$userId: Int!) {
  user_books(
    where: {book_id: {_eq: \$bookId}, user_id: {_eq: \$userId}}
    limit: 1
  ) {
    $_entryFields
    book {
      pages
    }
  }
}
''';

  static const String _collectionQuery =
      '''
query (\$userId: Int!) {
  user_books(
    where: {user_id: {_eq: \$userId}, status_id: {_neq: 6}}
    order_by: {updated_at: desc}
  ) {
    $_entryFields
    book {
      $bookFields
    }
  }
}
''';

  static const String _insertMutation =
      '''
mutation (\$object: UserBookCreateInput!) {
  insert_user_book(object: \$object) {
    error
    id
    user_book {
      $_entryFields
    }
  }
}
''';

  static const String _updateMutation =
      '''
mutation (\$id: Int!, \$object: UserBookUpdateInput!) {
  update_user_book(id: \$id, object: \$object) {
    error
    id
    user_book {
      $_entryFields
    }
  }
}
''';

  static const String _upsertReadMutation = '''
mutation (\$userBookId: Int!, \$datesRead: [DatesReadInput!]!) {
  upsert_user_book_reads(user_book_id: \$userBookId, datesRead: \$datesRead) {
    error
    user_book_id
  }
}
''';

  static const String _deleteMutation = '''
mutation (\$id: Int!) {
  delete_user_book(id: \$id) {
    id
    book_id
    user_id
  }
}
''';

  Future<Map<String, dynamic>> postGraphQL({
    required String token,
    required String query,
    Map<String, dynamic> variables = const {},
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        AppConfig.hardcoverEndpoint,
        data: {'query': query, 'variables': variables},
        options: Options(
          contentType: Headers.jsonContentType,
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer ${token.trim()}',
            'User-Agent': AppConfig.userAgent,
          },
        ),
      );
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      final Map<String, dynamic>? body = _asMap(error.response?.data);
      final String code = (body?['error'] ?? body?['error_description'] ?? '')
          .toString()
          .toLowerCase();
      if (status == 401 ||
          code.contains('invalid_token') ||
          code.contains('unauthorized')) {
        throw const HardcoverAuthException('Authentication required');
      }
      throw AppNetworkException(
        _graphQLMessage(body) ?? _dioMessage(error),
        statusCode: status,
      );
    }
    final Map<String, dynamic>? body = _asMap(response.data);
    if (body == null) {
      throw const AppNetworkException('Unexpected response format');
    }
    final String? topError = _asNullableString(body['error']);
    if (topError != null) {
      if (topError.toLowerCase().contains('token') ||
          topError.toLowerCase().contains('auth')) {
        throw const HardcoverAuthException('Authentication required');
      }
      throw AppNetworkException(topError);
    }
    final dynamic errors = body['errors'];
    if (errors is List && errors.isNotEmpty) {
      final Map<String, dynamic>? first = _asMap(errors.first);
      final String message =
          _asNullableString(first?['message']) ?? 'GraphQL request failed';
      final Map<String, dynamic>? extensions = _asMap(first?['extensions']);
      final String code = (extensions?['code']?.toString() ?? '').toLowerCase();
      if (code.contains('invalid_token') || code.contains('unauthorized')) {
        throw HardcoverAuthException(message, statusCode: 401);
      }
      throw AppNetworkException(message);
    }
    final Map<String, dynamic>? data = _asMap(body['data']);
    if (data == null) {
      throw const AppNetworkException('Missing response data');
    }
    return data;
  }

  Future<HardcoverViewer> fetchViewer(String token) async {
    final Map<String, dynamic> data = await postGraphQL(
      token: token,
      query: _viewerQuery,
    );
    final dynamic rawMe = data['me'];
    final Map<String, dynamic>? viewerMap = rawMe is List
        ? (rawMe.isNotEmpty ? _asMap(rawMe.first) : null)
        : _asMap(rawMe);
    if (viewerMap == null) {
      throw const HardcoverAuthException('Authentication required');
    }
    return HardcoverViewer.fromJson(viewerMap);
  }

  Future<HardcoverMediaTrackingInfo> fetchEntry(
    String token, {
    required int userId,
    required int bookId,
  }) async {
    final Map<String, dynamic> data = await postGraphQL(
      token: token,
      query: _entryQuery,
      variables: {'bookId': bookId, 'userId': userId},
    );
    final dynamic rawRows = data['user_books'];
    final Map<String, dynamic>? row = rawRows is List && rawRows.isNotEmpty
        ? _asMap(rawRows.first)
        : null;
    final Map<String, dynamic>? bookMap = _asMap(row?['book']);
    return HardcoverMediaTrackingInfo(
      bookId: bookId,
      pages: _asInt(bookMap?['pages']),
      entry: row == null ? null : HardcoverMediaListEntry.fromJson(row),
    );
  }

  Future<List<HardcoverCollectionItem>> fetchCollection(
    String token, {
    required int userId,
  }) async {
    final Map<String, dynamic> data = await postGraphQL(
      token: token,
      query: _collectionQuery,
      variables: {'userId': userId},
    );
    final dynamic rawRows = data['user_books'];
    if (rawRows is! List) {
      return const [];
    }
    final List<HardcoverCollectionItem> items = [];
    final Set<int> seen = {};
    for (final dynamic rawRow in rawRows) {
      final Map<String, dynamic>? row = _asMap(rawRow);
      final Map<String, dynamic>? bookMap = _asMap(row?['book']);
      if (row == null || bookMap == null) {
        continue;
      }
      final HardcoverMediaListEntry entry = HardcoverMediaListEntry.fromJson(
        row,
      );
      if (!seen.add(entry.bookId)) {
        continue;
      }
      items.add(
        HardcoverCollectionItem(
          entry: entry,
          summary: hardcoverSummaryFromJson(bookMap),
          pages: _asInt(bookMap['pages']),
        ),
      );
    }
    return List<HardcoverCollectionItem>.unmodifiable(items);
  }

  Future<void> saveEntry(String token, HardcoverEntryDraft draft) async {
    final Map<String, dynamic> data;
    if (draft.id == null) {
      data = await postGraphQL(
        token: token,
        query: _insertMutation,
        variables: {'object': draft.toCreateInput()},
      );
    } else {
      data = await postGraphQL(
        token: token,
        query: _updateMutation,
        variables: {'id': draft.id, 'object': draft.toUpdateInput()},
      );
    }
    final Map<String, dynamic>? payload = _asMap(
      data[draft.id == null ? 'insert_user_book' : 'update_user_book'],
    );
    final String? error = _asNullableString(payload?['error']);
    if (error != null) {
      throw AppNetworkException(error);
    }
    final int? userBookId =
        _asInt(payload?['id']) ?? _asInt(_asMap(payload?['user_book'])?['id']);
    if (userBookId == null) {
      throw const AppNetworkException('Unexpected response format');
    }
    final Map<String, dynamic> readInput = draft.toReadInput();
    if (readInput.isNotEmpty) {
      final Map<String, dynamic> readData = await postGraphQL(
        token: token,
        query: _upsertReadMutation,
        variables: {
          'userBookId': userBookId,
          'datesRead': [readInput],
        },
      );
      final String? readError = _asNullableString(
        _asMap(readData['upsert_user_book_reads'])?['error'],
      );
      if (readError != null) {
        throw AppNetworkException(readError);
      }
    }
  }

  Future<bool> deleteEntry(String token, int userBookId) async {
    final Map<String, dynamic> data = await postGraphQL(
      token: token,
      query: _deleteMutation,
      variables: {'id': userBookId},
    );
    final Map<String, dynamic>? result = _asMap(data['delete_user_book']);
    return result != null && result['id'] != null;
  }

  String? _graphQLMessage(Map<String, dynamic>? body) {
    if (body == null) {
      return null;
    }
    final dynamic errors = body['errors'];
    if (errors is List && errors.isNotEmpty) {
      final Map<String, dynamic>? first = _asMap(errors.first);
      return _asNullableString(first?['message']);
    }
    return _asNullableString(body['error_description']) ??
        _asNullableString(body['message']);
  }

  String _dioMessage(DioException error) {
    final dynamic data = error.response?.data;
    if (data is String && data.trim().isNotEmpty) {
      return data.trim();
    }
    return describeDioError(error);
  }
}

Map<String, dynamic>? _asMap(Object? raw) {
  if (raw is Map<String, dynamic>) {
    return raw;
  }
  if (raw is Map) {
    return raw.map((Object? key, Object? value) => MapEntry('$key', value));
  }
  return null;
}

int? _asInt(Object? raw) {
  if (raw is int) {
    return raw;
  }
  if (raw is num) {
    return raw.toInt();
  }
  if (raw is String) {
    return int.tryParse(raw);
  }
  return null;
}

String? _asNullableString(Object? raw) {
  if (raw == null) {
    return null;
  }
  final String text = raw.toString().trim();
  return text.isEmpty ? null : text;
}
