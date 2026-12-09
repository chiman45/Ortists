import 'package:flutter/foundation.dart';

/// A row of `notifications` (`/api/notifications/list`).
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.text,
    required this.createdAt,
    this.actorName,
    this.actorAvatar,
    this.subText,
    this.postId,
    this.link,
    this.read = false,
  });

  final String id;

  /// `like`, `comment`, `mention`, `follow`, `commission`, `message`,
  /// `milestone`, `purchase`, `order`, `artwork_inquiry`.
  final String type;
  final String text;
  final String? subText;
  final String? actorName;
  final String? actorAvatar;

  /// The post for like/comment/mention; the follower's id for `follow`.
  final String? postId;

  /// A website path to open (e.g. `/hiring/projects/<id>`), when the server set one.
  final String? link;
  final bool read;
  final DateTime createdAt;

  AppNotification markedRead() => AppNotification(
    id: id,
    type: type,
    text: text,
    createdAt: createdAt,
    actorName: actorName,
    actorAvatar: actorAvatar,
    subText: subText,
    postId: postId,
    link: link,
    read: true,
  );

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
    id: json['id'].toString(),
    type: json['type'] as String? ?? '',
    text: json['text'] as String? ?? '',
    subText: json['sub_text'] as String?,
    actorName: json['actor_name'] as String?,
    actorAvatar: json['actor_avatar'] as String?,
    postId: json['post_id']?.toString(),
    link: json['link'] as String?,
    read: json['read'] == true,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
  );
}
