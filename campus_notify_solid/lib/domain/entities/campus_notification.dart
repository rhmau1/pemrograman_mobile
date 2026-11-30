class CampusNotification {
  const CampusNotification({
    required this.id,
    required this.number,
    required this.title,
    required this.body,
    required this.timestamp,
    this.announcementId,
    this.imageUrl,
    this.isRead = false,
  });

  final String id;
  final int number; // Nomor urut notifikasi: 1, 2, 3...
  final String title;
  final String body;
  final DateTime timestamp;
  final String? announcementId;
  final String? imageUrl;
  final bool isRead;

  CampusNotification copyWith({
    String? id,
    int? number,
    String? title,
    String? body,
    DateTime? timestamp,
    String? announcementId,
    String? imageUrl,
    bool? isRead,
  }) {
    return CampusNotification(
      id: id ?? this.id,
      number: number ?? this.number,
      title: title ?? this.title,
      body: body ?? this.body,
      timestamp: timestamp ?? this.timestamp,
      announcementId: announcementId ?? this.announcementId,
      imageUrl: imageUrl ?? this.imageUrl,
      isRead: isRead ?? this.isRead,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CampusNotification &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          number == other.number &&
          title == other.title &&
          body == other.body &&
          timestamp == other.timestamp &&
          announcementId == other.announcementId &&
          imageUrl == other.imageUrl &&
          isRead == other.isRead;

  @override
  int get hashCode =>
      id.hashCode ^
      number.hashCode ^
      title.hashCode ^
      body.hashCode ^
      timestamp.hashCode ^
      announcementId.hashCode ^
      (imageUrl?.hashCode ?? 0) ^
      isRead.hashCode;
}
