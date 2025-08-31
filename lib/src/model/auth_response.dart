class AuthResponse {
  final String token;
  final int? userId;
  final String? userName;
  final String? email;
  final String? message;

  AuthResponse({
    required this.token,
    this.userId,
    this.userName,
    this.email,
    this.message,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> root =
        json['data'] is Map<String, dynamic>
            ? (json['data'] as Map<String, dynamic>)
            : json;

    return AuthResponse(
      token: (root['token'] ?? '').toString(),
      userId: root['id'] as int?,
      userName: root['userName'] as String?,
      email: root['email'] as String?,
      message: json['message'] as String?,
    );
  }

  bool get hasToken => token.isNotEmpty;
}
