import 'package:flutter/cupertino.dart';

class Review {
  final String userName;
  final String userAvatar;
  final String createdAt; // raw ISO string
  final String createdAtTz; // may be empty if API doesn’t send it
  final String comment;
  final int star;
  final List<ReviewImage> images;
  final String? orderedAt;
  final String? orderedAtTz;

  Review({
    required this.userName,
    required this.userAvatar,
    required this.createdAt,
    required this.createdAtTz,
    required this.comment,
    required this.star,
    required this.images,
    this.orderedAt,
    this.orderedAtTz,
  });

  factory Review.fromJson(Map<String, dynamic> json) {
    // rating / star
    final int rating =
        (json['star'] ?? json['rating'] ?? 0) is int
            ? (json['star'] ?? json['rating'] ?? 0) as int
            : int.tryParse(
                  (json['star'] ?? json['rating'] ?? '0').toString(),
                ) ??
                0;

    // createdAt
    final String created =
        (json['created_at'] ?? json['createdAt'] ?? '').toString();

    // Enhanced user extraction
    String extractUserName(Map<String, dynamic> j) {
      try {
        // 1. Try to get from userId object (server response)
        final dynamic userIdObj = j['userId'];
        if (userIdObj is Map<String, dynamic>) {
          final fullName =
              (userIdObj['fullName'] ??
                      userIdObj['full_name'] ??
                      userIdObj['userName'] ??
                      userIdObj['username'] ??
                      userIdObj['name'] ??
                      '')
                  .toString()
                  .trim();
          if (fullName.isNotEmpty) return fullName;
        }

        // 2. Try fallback from current user (added in service)
        final currentUserName =
            (j['_current_user_name'] ?? '').toString().trim();
        if (currentUserName.isNotEmpty) return currentUserName;

        // 3. Try flat fields
        final flatName =
            (j['user_name'] ?? j['username'] ?? j['name'] ?? '')
                .toString()
                .trim();
        if (flatName.isNotEmpty) return flatName;

        // 4. Final fallback
        return '';
      } catch (e) {
        debugPrint('Error extracting user name: $e');
        return '';
      }
    }

    String _extractAvatar(Map<String, dynamic> j) {
      try {
        final dynamic userIdObj = j['userId'];

        if (userIdObj is Map<String, dynamic>) {
          return (userIdObj['avatar'] ??
                  userIdObj['image'] ??
                  userIdObj['photo'] ??
                  userIdObj['avatarUrl'] ??
                  '')
              .toString();
        }

        return (j['user_avatar'] ?? '').toString();
      } catch (e) {
        debugPrint('Error extracting avatar: $e');
        return '';
      }
    }

    final name = extractUserName(json);
    final avatar = _extractAvatar(json); // Keep your existing avatar extraction

    return Review(
      userName: name.isEmpty ? '' : name,
      userAvatar: avatar,
      createdAt: created,
      createdAtTz:
          (json['created_at_tz'] ?? json['createdAtTz'] ?? '').toString(),
      comment: (json['comment'] ?? '').toString(),
      star: rating,
      images: const [], // Your API response doesn't show images
      orderedAt: null,
      orderedAtTz: null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_name': userName,
      'user_avatar': userAvatar,
      'created_at': createdAt,
      'created_at_tz': createdAtTz,
      'comment': comment,
      'star': star,
      'images': images.map((i) => i.toJson()).toList(),
      'ordered_at': orderedAt,
      'ordered_at_tz': orderedAtTz,
    };
  }
}

class ReviewImage {
  final String thumbnail;
  final String fullUrl;

  ReviewImage({required this.thumbnail, required this.fullUrl});

  factory ReviewImage.fromJson(Map<String, dynamic> json) {
    return ReviewImage(
      thumbnail: (json['thumbnail'] ?? json['thumb'] ?? '').toString(),
      fullUrl: (json['full_url'] ?? json['url'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'thumbnail': thumbnail,
    'full_url': fullUrl,
  };
}
