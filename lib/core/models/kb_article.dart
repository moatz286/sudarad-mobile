class KbArticle {
  final String id;
  final String slug;
  final String title;
  final String? titleAr;
  final String content;
  final String? contentAr;
  final String category;
  final List<String> tags;
  final int helpful;
  final int notHelpful;
  final int viewCount;
  final bool published;
  final int order;
  final DateTime createdAt;

  const KbArticle({
    required this.id,
    required this.slug,
    required this.title,
    this.titleAr,
    required this.content,
    this.contentAr,
    required this.category,
    this.tags = const [],
    this.helpful = 0,
    this.notHelpful = 0,
    this.viewCount = 0,
    this.published = false,
    this.order = 0,
    required this.createdAt,
  });

  /// Arabic title when [isArabic] (the app's own language toggle — see
  /// `localeProvider` — not the device's system locale, which the user can
  /// leave in English while switching the app to Arabic) and a translation
  /// exists, else falls back to the English title.
  String displayTitle(bool isArabic) => (isArabic && titleAr != null && titleAr!.isNotEmpty) ? titleAr! : title;

  String displayContent(bool isArabic) => (isArabic && contentAr != null && contentAr!.isNotEmpty) ? contentAr! : content;

  int get helpfulPercent {
    final total = helpful + notHelpful;
    return total > 0 ? ((helpful / total) * 100).round() : 0;
  }

  factory KbArticle.fromJson(Map<String, dynamic> json) {
    return KbArticle(
      id: json['id'] as String,
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      titleAr: json['titleAr'] as String?,
      content: json['content'] as String? ?? '',
      contentAr: json['contentAr'] as String?,
      category: json['category'] as String? ?? '',
      tags: (json['tags'] as List?)?.map((e) => e as String).toList() ?? const [],
      helpful: json['helpful'] as int? ?? 0,
      notHelpful: json['notHelpful'] as int? ?? 0,
      viewCount: json['viewCount'] as int? ?? 0,
      published: json['published'] as bool? ?? false,
      order: json['order'] as int? ?? 0,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
