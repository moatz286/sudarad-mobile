import 'package:dio/dio.dart';
import 'dio_client.dart';

/// An article/case writeup in the teaching library feed.
class LibraryPost {
  final String id;
  final String title;
  final String content;
  final String? imageUrl;
  final String? category;
  final List<String> tags;
  final bool isPinned;
  final DateTime? createdAt;
  final String? authorFirstName;
  final String? authorLastName;

  LibraryPost({
    required this.id,
    required this.title,
    required this.content,
    this.imageUrl,
    this.category,
    this.tags = const [],
    this.isPinned = false,
    this.createdAt,
    this.authorFirstName,
    this.authorLastName,
  });

  String? get authorName {
    final name = [
      authorFirstName,
      authorLastName,
    ].where((e) => e != null && e.isNotEmpty).join(' ');
    return name.isEmpty ? null : name;
  }

  factory LibraryPost.fromJson(Map<String, dynamic> json) {
    final author = json['author'] as Map<String, dynamic>?;
    return LibraryPost(
      id: json['id'] as String,
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      imageUrl: json['imageUrl'] as String?,
      category: json['category'] as String?,
      tags:
          (json['tags'] as List?)?.map((e) => e as String).toList() ?? const [],
      isPinned: json['isPinned'] as bool? ?? false,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
      authorFirstName: author?['firstName'] as String?,
      authorLastName: author?['lastName'] as String?,
    );
  }
}

/// One node in a [LibraryMindMap]'s tree.
class MindMapNode {
  final String id;
  final String label;
  final String? info;
  final String? imageUrl;
  final List<MindMapNode> children;

  MindMapNode({
    required this.id,
    required this.label,
    this.info,
    this.imageUrl,
    this.children = const [],
  });

  // The `data` field is an unvalidated JSON blob on the backend (Prisma
  // `Json` column, no schema). This mirrors the defensive fallback already
  // used by the web admin's mind-map renderer: accept `label`/`title`/`name`
  // and `children`/`nodes`, and tolerate a raw string or malformed shape
  // instead of throwing.
  factory MindMapNode.fromJson(dynamic json) {
    if (json is String) {
      return MindMapNode(id: 'root', label: json);
    }
    if (json is! Map) {
      return MindMapNode(id: 'root', label: '');
    }
    final map = json;
    final label = (map['label'] ?? map['title'] ?? map['name'] ?? '')
        .toString();
    final childrenRaw = (map['children'] ?? map['nodes']) as List?;
    return MindMapNode(
      id: (map['id'] ?? label).toString(),
      label: label,
      info: map['info'] as String?,
      imageUrl: map['imageUrl'] as String?,
      children:
          childrenRaw?.map((e) => MindMapNode.fromJson(e)).toList() ?? const [],
    );
  }
}

/// A study/topic mind map for the teaching library's mind-map viewer.
class LibraryMindMap {
  final String id;
  final String title;
  final String? description;
  final MindMapNode rootNode;
  final String? category;
  final String? coverUrl;
  final bool isPremium;

  LibraryMindMap({
    required this.id,
    required this.title,
    this.description,
    required this.rootNode,
    this.category,
    this.coverUrl,
    this.isPremium = false,
  });

  factory LibraryMindMap.fromJson(Map<String, dynamic> json) => LibraryMindMap(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    description: json['description'] as String?,
    rootNode: MindMapNode.fromJson(json['data']),
    category: json['category'] as String?,
    coverUrl: json['coverUrl'] as String?,
    isPremium: json['isPremium'] as bool? ?? false,
  );
}

/// A real completed case a curator pinned to one node of a [LibraryMindMap].
/// [summary] is the curator's teaching summary — the server never sends the
/// report text itself, and the study carries no patient identity fields.
class MindMapCase {
  final String id;
  final String nodeId;
  final String? summary;
  final String modality;
  final String? modalitySubtype;
  final String? description;
  final String? centerName;

  MindMapCase({
    required this.id,
    required this.nodeId,
    this.summary,
    required this.modality,
    this.modalitySubtype,
    this.description,
    this.centerName,
  });

  factory MindMapCase.fromJson(Map<String, dynamic> json) {
    final study = (json['study'] as Map?)?.cast<String, dynamic>() ?? const {};
    return MindMapCase(
      id: json['id'] as String,
      nodeId: json['nodeId'] as String? ?? '',
      summary: json['note'] as String?,
      modality: study['modality'] as String? ?? '',
      modalitySubtype: study['modalitySubtype'] as String?,
      description: study['description'] as String?,
      centerName: (study['center'] as Map?)?['name'] as String?,
    );
  }
}

/// One answer choice for a [LibraryQuestion].
class LibraryQuestionOption {
  final String id;
  final String text;
  final bool isCorrect;
  final int order;

  LibraryQuestionOption({
    required this.id,
    required this.text,
    required this.isCorrect,
    required this.order,
  });

  factory LibraryQuestionOption.fromJson(Map<String, dynamic> json) =>
      LibraryQuestionOption(
        id: json['id'] as String,
        text: json['text'] as String? ?? '',
        isCorrect: json['isCorrect'] as bool? ?? false,
        order: json['order'] as int? ?? 0,
      );
}

/// A quiz question used in the teaching library's quiz sessions.
class LibraryQuestion {
  final String id;
  final String question;
  final String? explanation;
  final String? imageUrl;
  final String category;
  final String difficulty;
  final List<String> tags;
  final bool isPremium;
  final List<LibraryQuestionOption> options;
  final DateTime? createdAt;

  LibraryQuestion({
    required this.id,
    required this.question,
    this.explanation,
    this.imageUrl,
    required this.category,
    required this.difficulty,
    this.tags = const [],
    this.isPremium = false,
    this.options = const [],
    this.createdAt,
  });

  factory LibraryQuestion.fromJson(
    Map<String, dynamic> json,
  ) => LibraryQuestion(
    id: json['id'] as String,
    question: json['question'] as String? ?? '',
    explanation: json['explanation'] as String?,
    imageUrl: json['imageUrl'] as String?,
    category: json['category'] as String? ?? '',
    difficulty: json['difficulty'] as String? ?? 'MEDIUM',
    tags: (json['tags'] as List?)?.map((e) => e as String).toList() ?? const [],
    isPremium: json['isPremium'] as bool? ?? false,
    options:
        (json['options'] as List?)
            ?.map(
              (e) => LibraryQuestionOption.fromJson(e as Map<String, dynamic>),
            )
            .toList() ??
        const [],
    createdAt: json['createdAt'] != null
        ? DateTime.tryParse(json['createdAt'] as String)
        : null,
  );
}

/// The current user's teaching-library subscription (paid access tier).
class LibrarySubscription {
  final String id;
  final String userId;
  final String plan;
  final bool isActive;
  final DateTime startsAt;
  final DateTime expiresAt;

  LibrarySubscription({
    required this.id,
    required this.userId,
    required this.plan,
    required this.isActive,
    required this.startsAt,
    required this.expiresAt,
  });

  /// Client-side check that the subscription is both flagged active and
  /// not yet past its expiry date.
  bool get isActiveNow => isActive && DateTime.now().isBefore(expiresAt);

  factory LibrarySubscription.fromJson(
    Map<String, dynamic> json,
  ) => LibrarySubscription(
    id: json['id'] as String,
    userId: json['userId'] as String,
    plan: json['plan'] as String? ?? 'MONTHLY',
    isActive: json['isActive'] as bool? ?? false,
    startsAt:
        DateTime.tryParse(json['startsAt'] as String? ?? '') ?? DateTime.now(),
    expiresAt:
        DateTime.tryParse(json['expiresAt'] as String? ?? '') ?? DateTime.now(),
  );
}

/// A completed study shared into the teaching library, bookmarked either by
/// the caller (from `/favorites`) or by any radiologist (from `/public`).
/// The backend deliberately never includes patient PII on this projection —
/// use [description] instead of a patient name.
class TeachingFavorite {
  final String id;
  final String studyId;
  final String? notes;
  final String? description;
  final String? modality;
  final String? modalitySubtype;
  final bool isTumorCase;
  final bool isUrgent;
  final String? centerName;
  final DateTime? createdAt;
  final DateTime? studyCompletedAt;
  final String? sharedByFirstName;
  final String? sharedByLastName;
  final bool releasedToLibrary;
  final DateTime? releasedAt;

  TeachingFavorite({
    required this.id,
    required this.studyId,
    this.notes,
    this.description,
    this.modality,
    this.modalitySubtype,
    this.isTumorCase = false,
    this.isUrgent = false,
    this.centerName,
    this.createdAt,
    this.studyCompletedAt,
    this.sharedByFirstName,
    this.sharedByLastName,
    this.releasedToLibrary = false,
    this.releasedAt,
  });

  String? get sharedByName {
    final name = [
      sharedByFirstName,
      sharedByLastName,
    ].where((e) => e != null && e.isNotEmpty).join(' ');
    return name.isEmpty ? null : name;
  }

  factory TeachingFavorite.fromJson(Map<String, dynamic> json) {
    final study = json['study'] as Map<String, dynamic>?;
    final center = study?['center'] as Map<String, dynamic>?;
    final radiologist = json['radiologist'] as Map<String, dynamic>?;
    final user = radiologist?['user'] as Map<String, dynamic>?;
    return TeachingFavorite(
      id: json['id'] as String,
      studyId: json['studyId'] as String,
      notes: json['notes'] as String?,
      description: study?['description'] as String?,
      modality: study?['modality'] as String?,
      modalitySubtype: study?['modalitySubtype'] as String?,
      isTumorCase: study?['isTumorCase'] as bool? ?? false,
      isUrgent: study?['isUrgent'] as bool? ?? false,
      centerName: center?['name'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
      studyCompletedAt: study?['completedAt'] != null
          ? DateTime.tryParse(study!['completedAt'] as String)
          : null,
      sharedByFirstName: user?['firstName'] as String?,
      sharedByLastName: user?['lastName'] as String?,
      releasedToLibrary: json['releasedToLibrary'] as bool? ?? false,
      releasedAt: json['releasedAt'] != null
          ? DateTime.tryParse(json['releasedAt'] as String)
          : null,
    );
  }
}

/// Client for the `/teaching-library/*` endpoints — educational posts,
/// mind maps, quiz questions, subscription status, and bookmarks.
class TeachingLibraryApi {
  final Dio _dio = DioClient.instance.dio;

  /// Feed of posts, optionally filtered by [category].
  Future<List<LibraryPost>> posts({String? category}) async {
    final response = await _dio.get(
      '/teaching-library/posts',
      queryParameters: {'category': ?category},
    );
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => LibraryPost.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// The most-viewed/most-favorited posts, for a "popular" section.
  Future<List<LibraryPost>> popular({int limit = 10}) async {
    final response = await _dio.get(
      '/teaching-library/popular',
      queryParameters: {'limit': limit},
    );
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => LibraryPost.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Mind maps, optionally filtered by [category].
  /// The cases pinned to a mind map's nodes (403 for a premium map without a
  /// subscription).
  Future<List<MindMapCase>> mindMapCases(String mindMapId) async {
    final response = await _dio.get('/teaching-library/mind-maps/$mindMapId/cases');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => MindMapCase.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<LibraryMindMap>> mindMaps({String? category}) async {
    final response = await _dio.get(
      '/teaching-library/mind-maps',
      queryParameters: {'category': ?category},
    );
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => LibraryMindMap.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Quiz questions, optionally filtered by [category].
  Future<List<LibraryQuestion>> questions({String? category}) async {
    final response = await _dio.get(
      '/teaching-library/questions',
      queryParameters: {'category': ?category},
    );
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => LibraryQuestion.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// The current user's subscription, or null if they've never subscribed.
  Future<LibrarySubscription?> getSubscription() async {
    final response = await _dio.get('/teaching-library/subscription');
    final data = response.data['data'] ?? response.data;
    if (data == null) return null;
    return LibrarySubscription.fromJson(data as Map<String, dynamic>);
  }

  // Subscriptions are now granted only via PaymentsApi.initiateLibrarySubscriptionPayment
  // (see teaching_library_screen.dart) — there is no free-subscribe endpoint anymore.

  /// The 50 most recent completed teaching cases shared by any radiologist
  /// (public route — no auth required, but the app only surfaces it to
  /// signed-in radiologists via the Cases tab).
  Future<List<TeachingFavorite>> publicCases() async {
    final response = await _dio.get('/teaching-library/public');
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => TeachingFavorite.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// The current user's bookmarked studies.
  Future<List<TeachingFavorite>> myFavorites() async {
    final response = await _dio.get('/teaching-library/favorites');
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => TeachingFavorite.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Bookmarks a study, with an optional personal note. Returns the created
  /// favorite (with its id, needed to remove it again later).
  Future<TeachingFavorite> addFavorite(String studyId, {String? notes}) async {
    final response = await _dio.post(
      '/teaching-library/favorites',
      data: {'studyId': studyId, 'notes': ?notes},
    );
    final data =
        (response.data['data'] ?? response.data) as Map<String, dynamic>;
    return TeachingFavorite.fromJson(data);
  }

  /// Updates the note on an existing bookmark.
  Future<void> updateFavoriteNotes(String id, String notes) async {
    await _dio.patch('/teaching-library/favorites/$id', data: {'notes': notes});
  }

  /// Publishes or withdraws this favorite from the public teaching library.
  Future<void> setFavoriteReleased(String id, {required bool released}) async {
    await _dio.patch(
      '/teaching-library/favorites/$id/release',
      data: {'released': released},
    );
  }

  /// Removes a bookmark.
  Future<void> removeFavorite(String id) async {
    await _dio.delete('/teaching-library/favorites/$id');
  }
}
