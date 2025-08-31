class RegisterRequest {
  final String firstName;
  final String lastName;
  final String email;
  final String password;

  // خَلّيت phone و passwordConfirmation اختياريين لأن الـ API مش محتاجهم
  final String? phone;
  final String? passwordConfirmation;

  RegisterRequest({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.password,
    this.phone,
    this.passwordConfirmation,
  });

  /// الـ Swagger عايز: { email, fullName, password }
  /// فهنكوّن fullName من first + last ونبعت الثلاث مفاتيح بس
  Map<String, dynamic> toJson() {
    final fullName = '$firstName $lastName'.trim();
    return {'email': email, 'fullName': fullName, 'password': password};
  }
}
