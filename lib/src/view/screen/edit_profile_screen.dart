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

  bool _isLoading = false;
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
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _dobController.dispose();
    _newPasswordController.dispose();
    super.dispose();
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

      // Keep current avatar if API doesn't return one
      final result = {
        ...updated,
        'avatar': updated['avatar'] ?? widget.profileData['avatar'],
      };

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

  Future<void> _updateAvatar() async {
    // Current API does not support avatar upload in ProfileService.
    // Show a friendly message instead of trying to upload.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Avatar upload is not available in this API.'),
        backgroundColor: Colors.black87,
      ),
    );

    // If/when your API adds an endpoint, you can uncomment this
    // and handle the returned data.
    /*
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(source: ImageSource.gallery);
      if (image == null) return;

      setState(() => _isLoading = true);

      final updatedData = await _profileService.updateAvatar(File(image.path));

      if (!mounted) return;
      setState(() {
        widget.profileData['avatar'] = updatedData['avatar'];
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Avatar updated successfully'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red[700],
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
    */
  }

  @override
  Widget build(BuildContext context) {
    final avatarUrl =
        (widget.profileData['avatar'] ?? widget.profileData['image'] ?? '')
            .toString();

    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        title: Text(
          'Edit Profile',
          style: kAppTextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
        ),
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
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withAlpha(0x1A),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _error!,
                    style: kAppTextStyle(color: AppColors.error, fontSize: 14),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              // Center(
              //   child: Column(
              //     children: [
              //       GestureDetector(
              //         onTap: _isLoading ? null : _updateAvatar,
              //         child: Stack(
              //           children: [
              //             Container(
              //               width: 100,
              //               height: 100,
              //               decoration: BoxDecoration(
              //                 shape: BoxShape.circle,
              //                 border: Border.all(
              //                   color: AppColors.primary,
              //                   width: 2,
              //                 ),
              //                 color: Colors.white,
              //                 image:
              //                     avatarUrl.isNotEmpty
              //                         ? DecorationImage(
              //                           image: NetworkImage(avatarUrl),
              //                           fit: BoxFit.cover,
              //                         )
              //                         : null,
              //               ),
              //               child:
              //                   avatarUrl.isEmpty
              //                       ? const Icon(Icons.person, size: 48)
              //                       : null,
              //             ),
              //             Positioned(
              //               right: 0,
              //               bottom: 0,
              //               child: Container(
              //                 padding: const EdgeInsets.all(8),
              //                 decoration: const BoxDecoration(
              //                   color: Colors.black,
              //                   shape: BoxShape.circle,
              //                 ),
              //                 child: const Icon(
              //                   Icons.edit,
              //                   color: Colors.white,
              //                   size: 20,
              //                 ),
              //               ),
              //             ),
              //           ],
              //         ),
              //       ),
              //       const SizedBox(height: 16),
              //       Text(
              //         'Tap to change profile picture',
              //         style: kAppTextStyle(
              //           fontSize: 14,
              //           color: AppColors.getSecondaryTextColor(context),
              //         ),
              //       ),
              //     ],
              //   ),
              // ),
              // const SizedBox(height: 32),

              // Full name
              Text(
                'Full name',
                style: kAppTextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.getPrimaryTextColor(context),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _nameController,
                style: kAppTextStyle(
                  fontSize: 16,
                  color: AppColors.getPrimaryTextColor(context),
                ),
                decoration: _inputDecoration(context, 'Enter your full name'),
                validator:
                    (v) =>
                        v == null || v.trim().isEmpty
                            ? 'Please enter your name'
                            : null,
              ),

              const SizedBox(height: 24),
              // Email (optional)
              Text(
                'Email',
                style: kAppTextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.getPrimaryTextColor(context),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                style: kAppTextStyle(
                  fontSize: 16,
                  color: AppColors.getPrimaryTextColor(context),
                ),
                decoration: _inputDecoration(context, 'Enter your email'),
                validator: (value) {
                  if (value != null && value.trim().isNotEmpty) {
                    final ok = RegExp(
                      r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                    ).hasMatch(value.trim());
                    if (!ok) return 'Please enter a valid email';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),

              // New password (optional)
              Text(
                'New password (optional)',
                style: kAppTextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.getPrimaryTextColor(context),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _newPasswordController,
                obscureText: true,
                style: kAppTextStyle(
                  fontSize: 16,
                  color: AppColors.getPrimaryTextColor(context),
                ),
                decoration: _inputDecoration(context, 'Enter a new password'),
                validator: (v) {
                  if (v != null && v.isNotEmpty && v.length < 6) {
                    return 'Password must be at least 6 characters';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 24),

              // const SizedBox(height: 24),

              // Phone (optional)
              // Text(
              //   'Phone',
              //   style: kAppTextStyle(
              //     fontSize: 14,
              //     fontWeight: FontWeight.w500,
              //     color: AppColors.getPrimaryTextColor(context),
              //   ),
              // ),
              // const SizedBox(height: 8),
              // TextFormField(
              //   controller: _phoneController,
              //   keyboardType: TextInputType.phone,
              //   style: kAppTextStyle(
              //     fontSize: 16,
              //     color: AppColors.getPrimaryTextColor(context),
              //   ),
              //   decoration: _inputDecoration(
              //     context,
              //     'Enter your phone number',
              //   ),
              // ),

              // const SizedBox(height: 24),
              //
              // DOB (optional)
              // Text(
              //   'Date of Birth',
              //   style: kAppTextStyle(
              //     fontSize: 14,
              //     fontWeight: FontWeight.w500,
              //     color: AppColors.getPrimaryTextColor(context),
              //   ),
              // ),

              /* const SizedBox(height: 8),
              TextFormField(
                controller: _dobController,
                readOnly: true,
                keyboardType: TextInputType.datetime,
                style: kAppTextStyle(
                  fontSize: 16,
                  color: AppColors.getPrimaryTextColor(context),
                ),
                decoration: _inputDecoration(
                  context,
                  'Select date of birth',
                ).copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(
                      Icons.calendar_today,
                      color: AppColors.getSecondaryTextColor(context),
                    ),
                    onPressed: () async {
                      final init =
                          _dobController.text.isNotEmpty
                              ? DateTime.tryParse(_dobController.text) ??
                                  DateTime.now()
                              : DateTime.now();
                      final date = await showDatePicker(
                        context: context,
                        initialDate: init,
                        firstDate: DateTime(1900),
                        lastDate: DateTime.now(),
                        builder: (context, child) {
                          return Theme(
                            data: Theme.of(context).copyWith(
                              colorScheme: const ColorScheme.light(
                                primary: AppColors.primary,
                              ),
                            ),
                            child: child!,
                          );
                        },
                      );
                      if (date != null) {
                        _dobController.text =
                            '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
                        setState(() {});
                      }
                    },
                  ),
                ),
                validator: (value) {
                  if (value != null && value.isNotEmpty) {
                    final rx = RegExp(
                      r'^\d{4}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01])$',
                    );
                    if (!rx.hasMatch(value)) {
                      return 'Please enter a valid date in YYYY-MM-DD format';
                    }
                    try {
                      final d = DateTime.parse(value);
                      if (d.isAfter(DateTime.now())) {
                        return 'Date of birth cannot be in the future';
                      }
                      if (d.isBefore(DateTime(1900))) {
                        return 'Date of birth must be after 1900';
                      }
                    } catch (_) {
                      return 'Please enter a valid date';
                    }
                  }
                  return null;
                },
              ),*/
              const SizedBox(height: 32),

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
                      borderRadius: BorderRadius.circular(8),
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
                            'Save Changes',
                            style: kAppTextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.black,
                            ),
                          ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(BuildContext context, String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: kAppTextStyle(color: AppColors.getHintTextColor(context)),
      filled: true,
      fillColor:
          Theme.of(context).brightness == Brightness.dark
              ? AppColors.darkSurface
              : Colors.grey[100],
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.all(16),
    );
  }
}
