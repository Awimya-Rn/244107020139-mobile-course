class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    this.imageUrl = '',
  });

  final int id;
  final String title;
  final String body;
  final String imageUrl;
}
