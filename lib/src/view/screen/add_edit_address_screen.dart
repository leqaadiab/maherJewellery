import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:martfury/src/model/address.dart';
import 'package:martfury/src/model/city.dart';
import 'package:martfury/src/service/address_service.dart';
import 'package:martfury/src/service/location_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';

class AddEditAddressScreen extends StatefulWidget {
  final Address? address;

  const AddEditAddressScreen({super.key, this.address});

  @override
  State<AddEditAddressScreen> createState() => _AddEditAddressScreenState();
}

class _AddEditAddressScreenState extends State<AddEditAddressScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();

  final _nameCtrl = TextEditingController();
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _companyCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _apartmentCtrl = TextEditingController();
  final _zipCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();

  final _addressService = AddressService();
  final _cityService = LocationService();

  List<City> _cities = [];
  City? _selectedCity;

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isDeleting = false;
  String? _error;

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _init();
  }

  void _initAnimations() {
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _scrollController.dispose();
    _nameCtrl.dispose();
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _companyCtrl.dispose();
    _addressCtrl.dispose();
    _apartmentCtrl.dispose();
    _zipCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final cities = await _cityService.getAllCities();

      if (widget.address != null) {
        _nameCtrl.text = widget.address!.name;
        _firstNameCtrl.text = widget.address!.firstName;
        _lastNameCtrl.text = widget.address!.lastName;
        _companyCtrl.text = widget.address!.company;
        _addressCtrl.text = widget.address!.address;
        _apartmentCtrl.text = widget.address!.apartment;
        _zipCtrl.text = widget.address!.zip;
        _phoneCtrl.text = widget.address!.phone;
        _emailCtrl.text = widget.address!.email;

        City? preselect;
        if (widget.address!.cityId != null) {
          preselect = cities.firstWhere(
            (c) => c.id == widget.address!.cityId,
            orElse:
                () => cities.firstWhere(
                  (c) => c.name == widget.address!.cityName,
                  orElse:
                      () =>
                          cities.isNotEmpty
                              ? cities.first
                              : City(id: 0, name: ''),
                ),
          );
        } else if ((widget.address!.cityName ?? '').isNotEmpty) {
          preselect = cities.firstWhere(
            (c) => c.name == widget.address!.cityName,
            orElse:
                () => cities.isNotEmpty ? cities.first : City(id: 0, name: ''),
          );
        }
        if (preselect != null && preselect.id != 0) {
          _selectedCity = preselect;
        }
      }

      setState(() {
        _cities = cities;
        _isLoading = false;
      });
      _fadeController.forward();
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
      _fadeController.forward();
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCity == null) {
      _showSnackBar('address.city_required'.tr(), isError: true);
      return;
    }

    setState(() => _isSaving = true);

    try {
      if (widget.address == null) {
        await _addressService.createAddress(
          name: _nameCtrl.text,
          firstName: _firstNameCtrl.text,
          lastName: _lastNameCtrl.text,
          company: _companyCtrl.text,
          address: _addressCtrl.text,
          apartment: _apartmentCtrl.text,
          zip: _zipCtrl.text,
          phone: _phoneCtrl.text,
          email: _emailCtrl.text,
          citiesId: _selectedCity!.id,
        );
      } else {
        final ok = await _addressService.updateAddress(
          id: widget.address!.id,
          name: _nameCtrl.text,
          firstName: _firstNameCtrl.text,
          lastName: _lastNameCtrl.text,
          company: _companyCtrl.text,
          address: _addressCtrl.text,
          apartment: _apartmentCtrl.text,
          zip: _zipCtrl.text,
          phone: _phoneCtrl.text,
          email: _emailCtrl.text,
          citiesId: _selectedCity!.id,
        );
        if (!ok) {
          throw Exception('Update failed');
        }
      }

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('address.save_failed'.tr(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _delete() async {
    if (widget.address == null) return;

    final confirmed = await _showDeleteDialog();
    if (!confirmed) return;

    setState(() => _isDeleting = true);
    try {
      await _addressService.deleteAddress(widget.address!.id);
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        _showSnackBar('address.delete_failed'.tr(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  Future<bool> _showDeleteDialog() async {
    return await showDialog<bool>(
          context: context,
          builder:
              (context) => AlertDialog(
                backgroundColor: AppColors.getCardBackgroundColor(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: Text(
                  'address.delete_address'.tr(),
                  style: kAppTextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getPrimaryTextColor(context),
                  ),
                ),
                content: Text(
                  'address.delete_confirmation'.tr(),
                  style: kAppTextStyle(
                    fontSize: 14,
                    color: AppColors.getSecondaryTextColor(context),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(
                      'common.cancel'.tr(),
                      style: kAppTextStyle(
                        fontSize: 14,
                        color: AppColors.getSecondaryTextColor(context),
                      ),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.error,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      'common.delete'.tr(),
                      style: kAppTextStyle(fontSize: 14, color: Colors.white),
                    ),
                  ),
                ],
              ),
        ) ??
        false;
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.address != null;

    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          _buildSliverAppBar(isEditing),
          SliverToBoxAdapter(
            child:
                _isLoading
                    ? _buildLoadingState()
                    : _error != null
                    ? _buildErrorState()
                    : _buildForm(),
          ),
        ],
      ),
    );
  }

  Widget _buildSliverAppBar(bool isEditing) {
    return SliverAppBar(
      expandedHeight: 80,
      floating: false,
      pinned: true,
      elevation: 0,
      backgroundColor: AppColors.getBackgroundColor(context),
      surfaceTintColor: Colors.transparent,
      leading: Container(
        margin: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.getSurfaceColor(context),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.getPrimaryTextColor(context),
            size: 20,
          ),
        ),
      ),
      actions:
          isEditing
              ? [
                Container(
                  margin: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: IconButton(
                    onPressed: _isDeleting ? null : _delete,
                    icon:
                        _isDeleting
                            ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                color: AppColors.error,
                                strokeWidth: 2,
                              ),
                            )
                            : const Icon(
                              Icons.delete_rounded,
                              color: AppColors.error,
                              size: 24,
                            ),
                  ),
                ),
              ]
              : null,
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsets.only(left: 80, bottom: 16, right: 80),
        title: Text(
          isEditing ? 'address.edit_address'.tr() : 'address.add_new'.tr(),
          style: kAppTextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppColors.getPrimaryTextColor(context),
          ),
        ),
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppColors.primary,
                AppColors.getBackgroundColor(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Container(
      height: MediaQuery.of(context).size.height * 0.6,
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const CircularProgressIndicator(
              color: AppColors.primary,
              strokeWidth: 3,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'common.loading'.tr(),
            style: kAppTextStyle(
              fontSize: 16,
              color: AppColors.getSecondaryTextColor(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Container(
      height: MediaQuery.of(context).size.height * 0.6,
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.error_outline_rounded,
              color: AppColors.error,
              size: 48,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'common.error_occurred'.tr(),
            style: kAppTextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppColors.getPrimaryTextColor(context),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            _error!,
            style: kAppTextStyle(
              fontSize: 14,
              color: AppColors.getSecondaryTextColor(context),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _init,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.refresh_rounded),
            label: Text('common.retry'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSection('address.basic_info'.tr(), Icons.person_rounded, [
                _buildTextField(
                  _nameCtrl,
                  'common.name'.tr(),
                  Icons.badge_rounded,
                  required: true,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _buildTextField(
                        _firstNameCtrl,
                        'common.first_name'.tr(),
                        Icons.person_rounded,
                        required: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildTextField(
                        _lastNameCtrl,
                        'common.last_name'.tr(),
                        Icons.person_outline_rounded,
                        required: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  _companyCtrl,
                  'address.company'.tr(),
                  Icons.business_rounded,
                ),
              ]),
              const SizedBox(height: 24),
              _buildSection(
                'address.location_info'.tr(),
                Icons.location_on_rounded,
                [
                  _buildCityDropdown(),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: _buildTextField(
                          _addressCtrl,
                          'address.address'.tr(),
                          Icons.home_rounded,
                          required: true,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTextField(
                          _apartmentCtrl,
                          'address.apartment'.tr(),
                          Icons.apartment_rounded,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    _zipCtrl,
                    'address.zip_code'.tr(),
                    Icons.pin_drop_rounded,
                    keyboardType: TextInputType.number,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _buildSection(
                'address.contact_info'.tr(),
                Icons.contact_phone_rounded,
                [
                  _buildTextField(
                    _phoneCtrl,
                    'common.phone'.tr(),
                    Icons.phone_rounded,
                    required: true,
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    _emailCtrl,
                    'common.email'.tr(),
                    Icons.email_rounded,
                    required: true,
                    keyboardType: TextInputType.emailAddress,
                  ),
                ],
              ),
              const SizedBox(height: 40),
              _buildSaveButton(),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSection(String title, IconData icon, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: AppColors.primary, size: 20),
            ),
            const SizedBox(width: 12),
            Text(
              title,
              style: kAppTextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.getPrimaryTextColor(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ...children,
      ],
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool required = false,
    TextInputType? keyboardType,
    String? hintText,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        prefixIcon: Icon(
          icon,
          color: AppColors.primary.withValues(alpha: 0.7),
          size: 20,
        ),
        filled: true,
        fillColor: AppColors.getSurfaceColor(context),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.getBorderColor(context)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.getBorderColor(context)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        labelStyle: kAppTextStyle(
          fontSize: 14,
          color: AppColors.getSecondaryTextColor(context),
        ),
      ),
      style: kAppTextStyle(
        fontSize: 16,
        color: AppColors.getPrimaryTextColor(context),
      ),
      validator:
          required
              ? (v) =>
                  (v == null || v.trim().isEmpty)
                      ? 'common.this_field_is_required'.tr()
                      : null
              : null,
    );
  }

  Widget _buildCityDropdown() {
    return DropdownButtonFormField<City>(
      value: _selectedCity,
      items:
          _cities
              .map(
                (c) => DropdownMenuItem(
                  value: c,
                  child: Text(
                    c.name,
                    overflow: TextOverflow.ellipsis,
                    style: kAppTextStyle(
                      fontSize: 16,
                      color: AppColors.getPrimaryTextColor(context),
                    ),
                  ),
                ),
              )
              .toList(),
      onChanged: (v) => setState(() => _selectedCity = v),
      validator: (v) => v == null ? 'address.city_required'.tr() : null,
      decoration: InputDecoration(
        labelText: 'address.city'.tr(),
        hintText: 'address.select_city'.tr(),
        prefixIcon: Icon(
          Icons.location_city_rounded,
          color: AppColors.primary.withValues(alpha: 0.7),
          size: 20,
        ),
        filled: true,
        fillColor: AppColors.getSurfaceColor(context),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.getBorderColor(context)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.getBorderColor(context)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        labelStyle: kAppTextStyle(
          fontSize: 14,
          color: AppColors.getSecondaryTextColor(context),
        ),
      ),
      style: kAppTextStyle(
        fontSize: 16,
        color: AppColors.getPrimaryTextColor(context),
      ),
    );
  }

  Widget _buildSaveButton() {
    return Container(
      width: double.infinity,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: _isSaving ? null : _save,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child:
            _isSaving
                ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
                : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      widget.address == null
                          ? Icons.add_rounded
                          : Icons.check_rounded,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      widget.address == null
                          ? 'address.save'.tr()
                          : 'address.update'.tr(),
                      style: kAppTextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
      ),
    );
  }
}
