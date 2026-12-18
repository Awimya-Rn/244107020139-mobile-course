import '../../domain/entities/announcement.dart';

class AnnouncementModel {
  const AnnouncementModel({
    required this.id,
    required this.title,
    required this.body,
    required this.imageUrl,
  });

  final int id;
  final String title;
  final String body;
  final String imageUrl;

  factory AnnouncementModel.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as num?)?.toInt() ?? 0;
    final rawImage = json['imageUrl'] as String?;
    return AnnouncementModel(
      id: id,
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      imageUrl: (rawImage != null && rawImage.isNotEmpty)
          ? rawImage
          : 'https://picsum.photos/seed/polinema_$id/1200/800',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'imageUrl': imageUrl,
  };

  Announcement toEntity() =>
      Announcement(id: id, title: title, body: body, imageUrl: imageUrl);
}
