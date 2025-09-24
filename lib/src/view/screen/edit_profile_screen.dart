import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:martfury/src/service/profile_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';

class EditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> profileData;

  const EditProfileScreen({super.key, required this.profileData});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _dobController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _dobFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();

  bool _isLoading = false;
  bool _showPassword = false;
  bool _showConfirmPassword = false;
  String? _error;
  final ProfileService _profileService = ProfileService();

  @override
  void initState() {
    super.initState();

    // Prefer fullName if present (API expects fullName). Fallback to name.
    _nameController.text =
        (widget.profileData['fullName'] ?? widget.profileData['name'] ?? '')
            .toString();

    _emailController.text = (widget.profileData['email'] ?? '').toString();
    _phoneController.text = (widget.profileData['phone'] ?? '').toString();

    final rawDob = widget.profileData['dob'];
    if (rawDob is String && rawDob.isNotEmpty) {
      try {
        final date = DateTime.parse(rawDob);
        _dobController.text =
            '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      } catch (_) {
        _dobController.text = rawDob;
      }
    }

    // Re-validate confirm password when password changes
    _newPasswordController.addListener(() {
      if (_confirmPasswordController.text.isNotEmpty) {
        _formKey.currentState?.validate();
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _dobController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _phoneFocus.dispose();
    _dobFocus.dispose();
    _passwordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return null; // Optional field
    if (value.length < 6) {
      return tr('editProfile.password_min_length6');
    }
    if (!_isStrongPassword(value)) {
      return tr('editProfile.password_strength_requirements');
    }
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    final password = _newPasswordController.text;
    if (password.isEmpty && (value == null || value.isEmpty)) {
      return null; // Both empty is OK
    }
    if (password.isNotEmpty && (value == null || value.isEmpty)) {
      return tr('editProfile.confirm_password_required');
    }
    if (value != password) {
      return tr('editProfile.passwords_do_not_match');
    }
    return null;
  }

  bool _isStrongPassword(String password) {
    return password.length >= 8 &&
        RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)').hasMatch(password);
  }

  Future<void> _updateProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final updated = await _profileService.updateProfile(
        fullName: _nameController.text.trim(),
        // Optional new password: only send if not empty
        password:
            _newPasswordController.text.trim().isNotEmpty
                ? _newPasswordController.text.trim()
                : null,
        // Optional fields (ProfileService will send if not empty and API supports)
        email:
            _emailController.text.trim().isNotEmpty
                ? _emailController.text.trim()
                : null,
        phone:
            _phoneController.text.trim().isNotEmpty
                ? _phoneController.text.trim()
                : null,
        dob:
            _dobController.text.trim().isNotEmpty
                ? _dobController.text.trim()
                : null,
      );

      if (!mounted) return;

      final result = {
        ...updated,
        'avatar': updated['avatar'] ?? widget.profileData['avatar'],
        'fullName':
            updated['fullName'] ??
            updated['name'] ??
            _nameController.text.trim(),
        'email': updated['email'] ?? _emailController.text.trim(),
      };

      // Success snackbar
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _newPasswordController.text.trim().isNotEmpty
                ? tr('editProfile.success_profile_and_password')
                : tr('editProfile.success_profile'),
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );

      // Return updated data
      Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: kAppTextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: AppColors.getPrimaryTextColor(context),
        ),
      ),
    );
  }

  Widget _buildInputField({
    required String label,
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
    bool obscureText = false,
    Widget? suffixIcon,
    String? Function(String?)? validator,
    VoidCallback? onFieldSubmitted,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: kAppTextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.getPrimaryTextColor(context),
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          focusNode: focusNode,
          keyboardType: keyboardType,
          obscureText: obscureText,
          validator: validator,
          onFieldSubmitted: (_) => onFieldSubmitted?.call(),
          style: kAppTextStyle(
            fontSize: 16,
            color: AppColors.getPrimaryTextColor(context),
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: kAppTextStyle(
              color: AppColors.getHintTextColor(context),
            ),
            suffixIcon: suffixIcon,
            filled: true,
            fillColor:
                Theme.of(context).brightness == Brightness.dark
                    ? AppColors.darkSurface
                    : Colors.grey[100],
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.primary, width: 2),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.red),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.red, width: 2),
            ),
            contentPadding: const EdgeInsets.all(16),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          tr('editProfile.title'),
          style: kAppTextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
        ),
        centerTitle: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.red.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.red),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _error!,
                          style: kAppTextStyle(color: Colors.red, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // Personal Information Section
              _buildSectionTitle(tr('editProfile.section_personal_info')),
              const SizedBox(height: 16),

              // Full name
              _buildInputField(
                label: tr('editProfile.label_full_name'),
                controller: _nameController,
                focusNode: _nameFocus,
                hint: tr('editProfile.hint_full_name'),
                validator:
                    (v) =>
                        v == null || v.trim().isEmpty
                            ? tr('editProfile.name_required')
                            : null,
                onFieldSubmitted:
                    () => FocusScope.of(context).requestFocus(_emailFocus),
              ),

              const SizedBox(height: 20),

              // Email
              _buildInputField(
                label: tr('editProfile.label_email'),
                controller: _emailController,
                focusNode: _emailFocus,
                hint: tr('editProfile.hint_email'),
                keyboardType: TextInputType.emailAddress,
                validator: (value) {
                  if (value != null && value.trim().isNotEmpty) {
                    final ok = RegExp(
                      r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                    ).hasMatch(value.trim());
                    if (!ok) return tr('editProfile.invalid_email');
                  }
                  return null;
                },
                onFieldSubmitted:
                    () => FocusScope.of(context).requestFocus(_phoneFocus),
              ),

              const SizedBox(height: 20),

              // (Optional future fields: phone, dob)
              const SizedBox(height: 24),

              // Security Section
              _buildSectionTitle(tr('editProfile.section_security')),

              const SizedBox(height: 16),

              // New Password
              _buildInputField(
                label: tr('editProfile.label_new_password'),
                controller: _newPasswordController,
                focusNode: _passwordFocus,
                hint: tr('editProfile.hint_new_password'),
                obscureText: !_showPassword,
                validator: _validatePassword,
                suffixIcon: IconButton(
                  icon: Icon(
                    _showPassword ? Icons.visibility : Icons.visibility_off,
                    color: AppColors.getSecondaryTextColor(context),
                  ),
                  onPressed: () {
                    setState(() {
                      _showPassword = !_showPassword;
                    });
                  },
                ),
                onFieldSubmitted:
                    () => FocusScope.of(
                      context,
                    ).requestFocus(_confirmPasswordFocus),
              ),

              const SizedBox(height: 20),

              // Confirm Password
              _buildInputField(
                label: tr('editProfile.label_confirm_password'),
                controller: _confirmPasswordController,
                focusNode: _confirmPasswordFocus,
                hint: tr('editProfile.hint_confirm_password'),
                obscureText: !_showConfirmPassword,
                validator: _validateConfirmPassword,
                suffixIcon: IconButton(
                  icon: Icon(
                    _showConfirmPassword
                        ? Icons.visibility
                        : Icons.visibility_off,
                    color: AppColors.getSecondaryTextColor(context),
                  ),
                  onPressed: () {
                    setState(() {
                      _showConfirmPassword = !_showConfirmPassword;
                    });
                  },
                ),
              ),

              const SizedBox(height: 12),

              // Password requirements
              if (_newPasswordController.text.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('editProfile.password_requirements_title'),
                        style: kAppTextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.getPrimaryTextColor(context),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr('editProfile.password_requirements_body'),
                        style: kAppTextStyle(
                          fontSize: 11,
                          color: AppColors.getSecondaryTextColor(context),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 32),

              // Save Button
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _updateProfile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.black,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    disabledBackgroundColor: AppColors.primary.withValues(
                      alpha: 0.6,
                    ),
                  ),
                  child:
                      _isLoading
                          ? const SizedBox(
                            height: 24,
                            width: 24,
                            child: CircularProgressIndicator(
                              color: Colors.black,
                              strokeWidth: 2,
                            ),
                          )
                          : Text(
                            tr('editProfile.save_changes'),
                            style: kAppTextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.black,
                            ),
                          ),
                ),
              ),

              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
