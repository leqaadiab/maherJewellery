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

class _AddEditAddressScreenState extends State<AddEditAddressScreen> {
  final _formKey = GlobalKey<FormState>();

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

  @override
  void initState() {
    super.initState();
    _init();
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

        // اختار المدينة المناسبة (id أو بالاسم)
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
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCity == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('address.city_required'.tr()),
          backgroundColor: Colors.red,
        ),
      );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('address.save_failed'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _delete() async {
    if (widget.address == null) return;
    setState(() => _isDeleting = true);
    try {
      await _addressService.deleteAddress(widget.address!.id);
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('address.delete_failed'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        title: Text(
          widget.address == null
              ? 'address.add_new'.tr()
              : 'address.edit_address'.tr(),
          style: kAppTextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
        ),
        actions:
            widget.address != null
                ? [
                  IconButton(
                    onPressed: _isDeleting ? null : _delete,
                    icon:
                        _isDeleting
                            ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.black,
                                strokeWidth: 2,
                              ),
                            )
                            : const Icon(Icons.delete_outline),
                    color: Colors.black,
                  ),
                ]
                : null,
      ),
      body:
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!, textAlign: TextAlign.center),
                ),
              )
              : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      _field(
                        _nameCtrl,
                        'common.name'.tr(),
                        Icons.title,
                        required: true,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _field(
                              _firstNameCtrl,
                              'common.first_name'.tr(),
                              Icons.badge,
                              required: true,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _field(
                              _lastNameCtrl,
                              'common.last_name'.tr(),
                              Icons.badge_outlined,
                              required: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _field(
                        _companyCtrl,
                        'address.company'.tr(),
                        Icons.business,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<City>(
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
                                        color: AppColors.getPrimaryTextColor(
                                          context,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) => setState(() => _selectedCity = v),
                        validator:
                            (v) =>
                                v == null ? 'address.city_required'.tr() : null,
                        decoration: InputDecoration(
                          labelText: 'address.city'.tr(),
                          hintText: 'address.select_city'.tr(),
                          prefixIcon: Icon(
                            Icons.location_on_outlined,
                            color: AppColors.getSecondaryTextColor(context),
                            size: 20,
                          ),
                          filled: true,
                          fillColor:
                              Theme.of(context).brightness == Brightness.dark
                                  ? AppColors.darkSurface
                                  : Colors.grey[50],
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: AppColors.getBorderColor(context),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: AppColors.getBorderColor(context),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.primary,
                              width: 2,
                            ),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.error,
                            ),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.error,
                              width: 2,
                            ),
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
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: _field(
                              _addressCtrl,
                              'address.address'.tr(),
                              Icons.home,
                              required: true,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _field(
                              _apartmentCtrl,
                              'address.apartment'.tr(),
                              Icons.apartment,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _field(
                        _phoneCtrl,
                        'common.phone'.tr(),
                        Icons.phone,
                        required: true,
                      ),
                      const SizedBox(height: 12),
                      _field(
                        _emailCtrl,
                        'common.email'.tr(),
                        Icons.email,
                        required: true,
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 56,
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _isSaving ? null : _save,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.black,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child:
                              _isSaving
                                  ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : Text(
                                    widget.address == null
                                        ? 'address.save'.tr()
                                        : 'address.update'.tr(),
                                    style: kAppTextStyle(fontSize: 15),
                                  ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
    );
  }

  Widget _field(
    TextEditingController c,
    String label,
    IconData icon, {
    bool required = false,
    int maxLines = 1,

    TextInputType? keyboardType,
    bool enabled = true,
    String? hintText,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    return TextFormField(
      controller: c,
      keyboardType: keyboardType,
      maxLines: maxLines,
      textCapitalization: textCapitalization,
      enabled: enabled,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        prefixIcon: Icon(
          icon,
          color: AppColors.getSecondaryTextColor(context),
          size: 20,
        ),
        filled: true,
        fillColor:
            Theme.of(context).brightness == Brightness.dark
                ? AppColors.darkSurface
                : Colors.grey[50],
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
}
