import 'dart:math';

/// A guest ID correlates a turn; it never authenticates a user.
String newGuestAgentId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

String _text(Map<String, dynamic> data, String field) {
  final value = data[field];
  if (value is String && value.trim().isNotEmpty) return value;
  throw FormatException('Missing Agent $field');
}

class GuestAgentMessage {
  const GuestAgentMessage(
    this.id,
    this.role,
    this.content,
    this.createdAt, {
    this.savedSelection,
    this.previewIds,
  });
  final String id;
  final String role;
  final String content;
  final String? createdAt;
  final Map<String, dynamic>? savedSelection;
  final List<String>? previewIds;

  factory GuestAgentMessage.user(String content) => GuestAgentMessage(
    newGuestAgentId(),
    'user',
    content.trim(),
    DateTime.now().toUtc().toIso8601String(),
  );

  factory GuestAgentMessage.fromJson(
    Map<String, dynamic> data, {
    Map<String, dynamic>? selection,
    List<String>? previewIds,
  }) {
    final role = _text(data, 'role');
    final created = data['createdAt'];
    if ((role != 'assistant' && role != 'user') ||
        !data.containsKey('createdAt') ||
        (created != null &&
            (created is! String || DateTime.tryParse(created) == null))) {
      throw const FormatException('Invalid Agent message');
    }
    return GuestAgentMessage(
      _text(data, 'id'),
      role,
      _text(data, 'content'),
      created as String?,
      savedSelection: selection,
      previewIds: previewIds,
    );
  }

  factory GuestAgentMessage.fromHistoryJson(Map<String, dynamic> data) {
    Map<String, dynamic>? selection;
    if (data['role'] == 'assistant') {
      try {
        selection = _selection(data['savedSelection']);
      } on FormatException {
        // A damaged optional action must not make the user's transcript unreadable.
      }
    }
    final ids = data['previewIds'];
    return GuestAgentMessage.fromJson(
      data,
      selection: selection,
      previewIds:
          data['role'] == 'assistant' &&
              ids is List &&
              ids.every((id) => id is String && id.isNotEmpty)
          ? List<String>.from(ids)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role,
    'content': content,
    'createdAt': createdAt,
  };
  Map<String, dynamic> toHistoryJson() => {
    ...toJson(),
    if (savedSelection != null) 'savedSelection': savedSelection,
    if (previewIds != null) 'previewIds': previewIds,
  };
}

class GuestAgentReply<T> {
  const GuestAgentReply(
    this.message,
    this.selection,
    this.preview, {
    this.hasPreview = true,
  });
  final GuestAgentMessage message;
  final Map<String, dynamic>? selection;
  final List<T> preview;
  final bool hasPreview;
}

/// The application supplies its existing ApiClient and property decoder.
/// The map selection is decoded independently of the (possibly empty) preview.
Future<GuestAgentReply<T>> sendGuestAgentTurn<T>({
  required String conversationId,
  required GuestAgentMessage question,
  required List<GuestAgentMessage> context,
  required Future<Map<String, dynamic>> Function(Map<String, dynamic>) post,
  required T Function(Map<String, dynamic>) decodeListing,
}) async {
  if (conversationId.trim().isEmpty ||
      question.role != 'user' ||
      question.content.trim().isEmpty) {
    throw ArgumentError('Invalid outgoing guest turn');
  }
  final previous = context.where((m) => m.id != question.id).toList();
  final data = await post({
    'clientConversationId': conversationId,
    'clientMessageId': question.id,
    'message': question.content,
    'context': previous
        .skip(max(0, previous.length - 16))
        .map((m) => m.toJson())
        .toList(),
  });
  final message = data['message'];
  if (data['clientConversationId'] != conversationId ||
      message is! Map<String, dynamic> ||
      message['role'] != 'assistant' ||
      !data.containsKey('selection') ||
      !data.containsKey('preview')) {
    throw const FormatException('Invalid or unrelated Agent reply');
  }
  final selection = _selection(data['selection']);
  final page = data['preview'];
  final items = <T>[];
  final ids = <String>[];
  if (page != null) {
    if (page is! Map<String, dynamic> ||
        page['items'] is! List ||
        page['page'] is! Map) {
      throw const FormatException('Invalid Agent preview');
    }
    for (final item in page['items'] as List) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid preview listing');
      }
      final id = _text(item, 'id');
      ids.add(id);
      switch (item['access']) {
        case 'public':
          items.add(decodeListing(item));
          break;
        case 'locked':
          items.add(decodeListing({'id': id, 'access': 'locked'}));
          break;
        default:
          throw const FormatException('Unknown listing access');
      }
    }
  }
  return GuestAgentReply(
    GuestAgentMessage.fromJson(
      message,
      selection: selection,
      previewIds: page == null ? null : ids,
    ),
    selection,
    List.unmodifiable(items),
    hasPreview: page != null,
  );
}

Map<String, dynamic>? _selection(dynamic selection) {
  if (selection == null) return null;
  if (selection is! Map<String, dynamic>) {
    throw const FormatException('Invalid map selection');
  }
  switch (selection['kind']) {
    case 'ids':
      final ids = selection['listingIds'];
      if (ids is! List ||
          ids.any((id) => id is! String || id.isEmpty) ||
          ids.toSet().length != ids.length) {
        throw const FormatException('Invalid map listing IDs');
      }
      break;
    case 'filters':
      final filters = selection['filters'];
      if (filters is! Map<String, dynamic> ||
          !const ['sale', 'rent'].contains(filters['transaction'])) {
        throw const FormatException('Invalid map filters');
      }
      break;
    default:
      throw const FormatException('Unknown map selection');
  }
  return selection;
}
