import 'dart:convert';

import 'package:flutter/foundation.dart';

String? _str(Object? v) => v?.toString();

num? _num(Object? v) {
  if (v is num) return v;
  if (v is String) return num.tryParse(v);
  return null;
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

/// A row of `hire_requests` (`/api/hire-requests`): one commission between a
/// client and an artist.
///
/// [budget] is the **client's** price. Never show it to the artist.
@immutable
class HireRequest {
  const HireRequest({
    required this.id,
    required this.clientId,
    required this.artistName,
    required this.projectTitle,
    required this.status,
    required this.createdAt,
    this.clientName,
    this.clientAvatar,
    this.artistClerkId,
    this.artistAvatar,
    this.projectDescription,
    this.budget,
    this.deadline,
    this.conversationId,
    this.updatedAt,
    this.acceptedAt,
    this.completedAt,
  });

  final String id;
  final String clientId;
  final String? clientName;
  final String? clientAvatar;
  final String? artistClerkId;
  final String artistName;
  final String? artistAvatar;
  final String projectTitle;

  /// Everything the client wrote, in the hire form's text format (see `brief.dart`).
  final String? projectDescription;
  final num? budget;

  /// Usually `yyyy-MM-dd`; kept as written because older rows hold free text.
  final String? deadline;

  /// `pending`, `accepted`, `declined` or `completed`.
  final String status;
  final String? conversationId;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? acceptedAt;
  final DateTime? completedAt;

  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isCompleted => status == 'completed';
  bool get isDeclined => status == 'declined';

  factory HireRequest.fromJson(Map<String, dynamic> json) => HireRequest(
    id: json['id'].toString(),
    clientId: _str(json['client_id']) ?? '',
    clientName: _str(json['client_name']),
    clientAvatar: _str(json['client_avatar']),
    artistClerkId: _str(json['artist_clerk_id']),
    artistName: _str(json['artist_name']) ?? 'Artist',
    artistAvatar: _str(json['artist_avatar']),
    projectTitle: _str(json['project_title']) ?? 'Custom artwork',
    projectDescription: _str(json['project_description']),
    budget: _num(json['budget']),
    deadline: _str(json['deadline']),
    status: _str(json['status']) ?? 'pending',
    conversationId: _str(json['conversation_id']),
    createdAt: _date(json['created_at']) ?? DateTime.now(),
    updatedAt: _date(json['updated_at']),
    acceptedAt: _date(json['accepted_at']),
    completedAt: _date(json['completed_at']),
  );
}

/// A row of `messages` (`/api/messages`): one chat line inside a commission.
@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.createdAt,
    this.senderName,
    this.senderAvatar,
    this.text,
    this.read = false,
    this.pending = false,
  });

  final String id;
  final String senderId;
  final String? senderName;
  final String? senderAvatar;
  final String? text;

  /// Whether the other person has seen it.
  final bool read;
  final DateTime createdAt;

  /// Shown at once while it is still being sent (not from the server).
  final bool pending;

  /// The attached file, when this message is a file rather than text.
  ChatFile? get file => ChatFile.tryParse(text);

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'].toString(),
    senderId: _str(json['sender_id']) ?? '',
    senderName: _str(json['sender_name']),
    senderAvatar: _str(json['sender_avatar']),
    text: _str(json['text']),
    read: json['read'] == true,
    createdAt: _date(json['created_at']) ?? DateTime.now(),
  );
}

/// A file sent in the chat. The website stores it as the message text:
/// `__FILE__:{"path":…,"bucket":…,"name":…,"size":…,"type":…}`.
/// Private files have a storage [path] + [bucket] and need a signed link
/// (`/api/signed-url`); public ones carry a [url].
@immutable
class ChatFile {
  const ChatFile({
    required this.name,
    required this.size,
    required this.type,
    this.url,
    this.path,
    this.bucket,
  });

  static const prefix = '__FILE__:';

  final String? url;
  final String? path;
  final String? bucket;
  final String name;
  final int size;

  /// MIME type, e.g. `image/jpeg`.
  final String type;

  bool get isImage => type.startsWith('image/');
  bool get isVideo => type.startsWith('video/');

  /// "PDF", "JPG"… ("FILE" when the name has no extension).
  String get extension {
    final parts = name.split('.');
    return parts.length > 1 ? parts.last.toUpperCase() : 'FILE';
  }

  static bool isFileText(String? text) => text != null && text.startsWith(prefix);

  static ChatFile? tryParse(String? text) {
    if (!isFileText(text)) return null;
    try {
      final json = jsonDecode(text!.substring(prefix.length));
      if (json is! Map<String, dynamic>) return null;
      return ChatFile(
        url: _str(json['url']),
        path: _str(json['path']),
        bucket: _str(json['bucket']),
        name: _str(json['name']) ?? 'file',
        size: _num(json['size'])?.toInt() ?? 0,
        type: _str(json['type']) ?? '',
      );
    } on FormatException {
      return null;
    }
  }

  /// The message text the website expects for this file.
  String encode() =>
      prefix +
      jsonEncode({'url': ?url, 'path': ?path, 'bucket': ?bucket, 'name': name, 'size': size, 'type': type});
}
