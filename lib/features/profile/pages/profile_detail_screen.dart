import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/profile_provider.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../../shared/widgets/forms/custom_text_field.dart';
import '../../../shared/widgets/forms/custom_dropdown_field.dart';
import '../../../shared/widgets/dialogs/data_loss_warning_dialog.dart';
import '../../../shared/widgets/dialogs/common_dialog.dart';
import '../../../shared/widgets/dialogs/loading_dialog.dart';
import '../../../shared/widgets/images/full_image_screen.dart';
import '../../../shared/widgets/loaders/list_shimmer.dart';
import '../../../core/exceptions/odoo_error_mapper.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/haptics_service.dart';
import 'package:mobo_todo/core/theme/app_surfaces.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';

/// Screen for viewing and editing the current user's Odoo profile details such as name, email, and avatar.
class ProfileDetailScreen extends StatefulWidget {
  const ProfileDetailScreen({super.key});

  @override
  State<ProfileDetailScreen> createState() => _ProfileDetailScreenState();
}

class _ProfileDetailScreenState extends State<ProfileDetailScreen> {
  bool _isEditMode = false;
  bool _isSaving = false;
  bool _isShowingLoadingDialog = false;
  bool _saveSuccess = false;
  File? _pickedImageFile;
  String? _pickedImageBase64;
  final ImagePicker _picker = ImagePicker();

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _websiteController = TextEditingController();
  final TextEditingController _functionController = TextEditingController();

  int? _relatedCompanyId;
  String? _relatedCompanyName;

  /// The field whose tap switched the screen into edit mode, so that field
  /// takes focus when it turns into an input. Null for the Edit button.
  String? _focusOnEdit;

  double _rs(BuildContext context, double size) {
    final w = MediaQuery.of(context).size.width;
    final scale = (w / 390.0).clamp(0.85, 1.2);
    return size * scale;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateControllers();
      _loadRelatedCompany();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Not while editing. This screen depends on MediaQuery (through [_rs]), so
    // this runs again every time the keyboard opens or the app is resized —
    // repopulating the controllers from the server copy would throw away what
    // the user has typed since tapping Edit.
    if (mounted && !_isEditMode) {
      _updateControllers();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _mobileController.dispose();
    _websiteController.dispose();
    _functionController.dispose();
    super.dispose();
  }

  String _normalizeForEdit(dynamic value) {
    if (value == null) return '';
    if (value is bool) return value ? 'true' : '';
    final s = value.toString().trim();
    if (s.isEmpty) return '';
    if (s.toLowerCase() == 'false') return '';
    return s;
  }

  void _updateControllers() {
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData != null) {
      _nameController.text = _normalizeForEdit(userData['name']);
      _emailController.text = _normalizeForEdit(userData['email']);
      _phoneController.text = _normalizeForEdit(userData['phone']);
      _mobileController.text = _normalizeForEdit(userData['mobile']);
      _websiteController.text = _normalizeForEdit(userData['website']);
      _functionController.text = _normalizeForEdit(userData['function']);
    }
  }

  Future<void> _loadRelatedCompany() async {
    final provider = context.read<ProfileProvider>();
    final company = await provider.loadRelatedCompany();
    if (mounted && company != null) {
      setState(() {
        _relatedCompanyId = company['id'] as int?;
        _relatedCompanyName = company['name'] as String?;
      });
    }
  }

  void _cancelEdit() {
    _updateControllers();
    setState(() => _isEditMode = false);
  }

  /// Enters edit mode — from the Edit button, or from tapping a field, the
  /// avatar's camera badge, Related Company or Address before it.
  ///
  /// Seeded here, not only from [didChangeDependencies]: the profile fetch
  /// may have landed after the last dependency change, and entering edit mode
  /// with stale or empty controllers would save those values over the
  /// server's.
  void _startEditing([String? focusField]) {
    _updateControllers();
    setState(() {
      _isEditMode = true;
      _focusOnEdit = focusField;
    });
  }

  Future<void> _pickImageFromSource(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 600,
      );
      if (picked == null || !mounted) return;

      setState(() => _pickedImageFile = File(picked.path));
      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      setState(() => _pickedImageBase64 = base64Encode(bytes));

      // Only announced when the server actually took it — [_saveImage]
      // reports its own failure, and claiming success on top of that error
      // would leave the user believing a rejected upload had saved.
      final saved = await _saveImage();
      if (mounted && saved) {
        if (HapticsService.isSupported) {
          await HapticsService.success();
        }
        CustomSnackbar.showSuccess(context, 'Image updated successfully');
      }
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showError(context, OdooErrorMapper.toUserMessage(e));
      }
    }
  }

  void _showImageSourceActionSheet() {
    final surfaces = context.surfaces;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: surfaces.cardMuted,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          InkWell(
            onTap: () {
              Navigator.pop(context);
              _pickImageFromSource(ImageSource.camera);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedCamera02,
                    size: 24,
                    color: surfaces.textPrimary,
                  ),
                  const SizedBox(width: 16),
                  const Text('Take Photo', style: TextStyle(fontSize: 16)),
                ],
              ),
            ),
          ),
          Divider(height: 1, thickness: 1, color: surfaces.divider),
          InkWell(
            onTap: () {
              Navigator.pop(context);
              _pickImageFromSource(ImageSource.gallery);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedImageCrop,
                    size: 24,
                    color: surfaces.textPrimary,
                  ),
                  const SizedBox(width: 16),
                  const Text(
                    'Choose from Gallery',
                    style: TextStyle(fontSize: 16),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// Uploads the picked avatar, returning whether the server accepted it.
  Future<bool> _saveImage() async {
    if (_pickedImageBase64 == null || !mounted) return false;

    bool saved = false;
    final navigator = Navigator.of(context);
    _showLoadingDialog(context, 'Updating image...');
    try {
      final provider = context.read<ProfileProvider>();
      await provider.updateProfileImage(_pickedImageBase64!);
      saved = true;
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showError(context, OdooErrorMapper.toUserMessage(e));
      }
    }

    if (mounted && _isShowingLoadingDialog) {
      _isShowingLoadingDialog = false;
      if (navigator.canPop()) navigator.pop();
    }
    return saved;
  }

  /// The text-editable rows currently on screen, keyed by Odoo field name.
  ///
  /// Filtered by availability, so a field this server does not define is
  /// neither diffed for unsaved changes nor sent on save — its controller
  /// still holds seeded text, but no row is showing it.
  Map<String, TextEditingController> _editableFields() {
    final provider = context.read<ProfileProvider>();
    return <String, TextEditingController>{
      'name': _nameController,
      'email': _emailController,
      'phone': _phoneController,
      'mobile': _mobileController,
      'website': _websiteController,
      'function': _functionController,
    }..removeWhere((field, _) => !provider.isProfileFieldAvailable(field));
  }

  Future<void> _saveAllChanges() async {
    if (!_formKey.currentState!.validate()) {
      CustomSnackbar.showError(
        context,
        'Please fix the validation errors before saving',
      );
      return;
    }

    setState(() => _isSaving = true);
    _showLoadingDialog(context, 'Saving changes...');
    bool isSuccess = false;
    String? failureMessage;

    try {
      final provider = context.read<ProfileProvider>();
      final userData = provider.userData!;

      // Which model each field belongs to is the provider's call, not the
      // screen's: it depends on the connected release and, for phone/mobile,
      // on this server's schema. See ProfileProvider.saveProfileEdits.
      final changes = <String, dynamic>{};
      _editableFields().forEach((field, controller) {
        final value = controller.text.trim();
        if (value != _normalizeForEdit(userData[field])) {
          changes[field] = value;
        }
      });

      await provider.saveProfileEdits(changes);

      isSuccess = true;
      _saveSuccess = true;
      setState(() => _isEditMode = false);
    } catch (e) {
      isSuccess = false;
      failureMessage = OdooErrorMapper.toUserMessage(e);
    } finally {
      if (!mounted) return;

      if (_isShowingLoadingDialog) {
        _isShowingLoadingDialog = false;
        Navigator.of(context).pop();
      }

      if (isSuccess) {
        if (HapticsService.isSupported) {
          await HapticsService.success();
        }
        CustomSnackbar.showSuccess(context, 'Profile updated successfully');
      } else {
        if (HapticsService.isSupported) {
          await HapticsService.error();
        }
        // The server's own reason, not a bare "failed": the common one here is
        // an access error, since editing contact details needs the Contact
        // Creation right that a plain internal user does not have.
        CustomSnackbar.showError(
          context,
          failureMessage ?? 'Failed to save changes',
        );
      }

      setState(() => _isSaving = false);
    }
  }

  Future<void> _handleBack() async {
    if (_isEditMode && _hasUnsavedChanges()) {
      final shouldPop = await _showUnsavedChangesDialog();
      if (shouldPop && mounted) {
        Navigator.of(context).pop(_saveSuccess);
      }
      return;
    }
    if (mounted) {
      Navigator.of(context).pop(_saveSuccess);
    }
  }

  bool _hasUnsavedChanges() {
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData == null) return false;

    return _editableFields().entries.any(
      (entry) =>
          entry.value.text.trim() != _normalizeForEdit(userData[entry.key]),
    );
  }

  Future<bool> _showUnsavedChangesDialog() async {
    final result = await DataLossWarningDialog.show(
      context: context,
      title: 'Discard Changes?',
      message:
          'You have unsaved changes that will be lost if you leave this page. Are you sure you want to discard these changes?',
      confirmText: 'Discard',
      cancelText: 'Keep Editing',
    );
    return result ?? false;
  }

  void _showLoadingDialog(BuildContext context, String message) {
    if (_isShowingLoadingDialog || !mounted) return;
    _isShowingLoadingDialog = true;

    LoadingDialog.show(context, message: message);
  }

  /// Disposes the Edit Address dialog's own controllers once it is actually
  /// gone rather than the moment its `pop()` is requested.
  ///
  /// [Navigator.pop] only starts the dialog route's exit transition; the
  /// `CustomTextField`s bound to these controllers stay mounted and
  /// rebuilding for its duration. Disposing them immediately after `pop()`
  /// used to crash with "A TextEditingController was used after being
  /// disposed" mid fade-out — a full route-transition duration is the
  /// shortest safe margin, since there is no callback for "the popped route
  /// finished leaving".
  void _disposeAddressControllers(List<TextEditingController> controllers) {
    Future.delayed(const Duration(milliseconds: 400), () {
      for (final controller in controllers) {
        controller.dispose();
      }
    });
  }

  void _showEditAddressDialog() {
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData == null) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);

    final streetController = TextEditingController(
      text: _normalizeForEdit(userData['street']),
    );
    final street2Controller = TextEditingController(
      text: _normalizeForEdit(userData['street2']),
    );
    final cityController = TextEditingController(
      text: _normalizeForEdit(userData['city']),
    );
    final zipController = TextEditingController(
      text: _normalizeForEdit(userData['zip']),
    );
    // Created here, not in the builder below, which reruns on every provider
    // notification and would hand the Form a fresh key each time.
    final addressFormKey = GlobalKey<FormState>();

    int? selectedCountryId =
        userData['country_id'] is List &&
            userData['country_id'].isNotEmpty &&
            userData['country_id'][0] != null
        ? userData['country_id'][0] as int
        : null;
    int? selectedStateId =
        userData['state_id'] is List &&
            userData['state_id'].isNotEmpty &&
            userData['state_id'][0] != null
        ? userData['state_id'][0] as int
        : null;

    // Captured once, before the dialog opens: this is the screen's own
    // long-lived context. The dialog builder's `context` below belongs to a
    // route that is on its way out by the time the Save handler needs to show
    // a loading dialog or a snackbar — using it after `pop()` is what threw
    // "Looking up a deactivated widget's ancestor is unsafe".
    final rootContext = context;

    // Kicked off before the dialog opens rather than from inside its builder:
    // loadStates notifies its listeners synchronously, and doing that mid-build
    // throws "setState() called during build" and leaves the dropdown stuck on
    // "Loading..." because the failed notification never reaches it.
    if (selectedCountryId != null &&
        provider.states.isEmpty &&
        !provider.isLoadingStates) {
      provider.loadStates(selectedCountryId);
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      // Consumer, not the captured read: the dialog is its own route, so
      // without this it never rebuilds and the country/state lists stay on
      // whatever they held the moment it opened.
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Consumer<ProfileProvider>(
          builder: (context, provider, _) {
            final hasStreet = provider.isProfileFieldAvailable('street');
            // Save stays off until the required street is filled in, rather
            // than letting a tap discover the gap.
            final canSave =
                !hasStreet || streetController.text.trim().isNotEmpty;

            // §19/§5 — the app's shared dialog shell and Cancel/Save action
            // pair, the same ones every other dialog in the app routes
            // through (CommonDialog.confirm, DataLossWarningDialog, the
            // Related Company picker's own actions aside). This used to be a
            // hand-rolled AlertDialog with its own TextButton/ElevatedButton
            // pair, which is exactly the kind of drift §5 exists to prevent.
            return CommonDialog(
              title: 'Edit Address',
              primaryLabel: 'Save',
              primaryEnabled: canSave,
              secondaryLabel: 'Cancel',
              body: SingleChildScrollView(
                // A Form so a missing street is reported under the field
                // itself. A snackbar cannot do that job here: it is hosted by
                // the Scaffold underneath this dialog route, so it renders
                // behind the dialog where the user cannot read it.
                child: Form(
                  key: addressFormKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    // Each input is offered only where the server defines the
                    // field behind it, matching the rows on the screen itself.
                    children: [
                      if (hasStreet) ...[
                        CustomTextField(
                          controller: streetController,
                          labelText: 'Street Address',
                          isRequired: true,
                          hintText: 'Enter street address',
                          isDark: isDark,
                          onChanged: (_) => setDialogState(() {}),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Street address is required'
                              : null,
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (provider.isProfileFieldAvailable('street2')) ...[
                        CustomTextField(
                          controller: street2Controller,
                          labelText: 'Street Address 2',
                          hintText: 'Apartment, suite, etc. (optional)',
                          isDark: isDark,
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (provider.isProfileFieldAvailable('city')) ...[
                        CustomTextField(
                          controller: cityController,
                          labelText: 'City',
                          hintText: 'Enter city',
                          isDark: isDark,
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (provider.isProfileFieldAvailable('zip')) ...[
                        CustomTextField(
                          controller: zipController,
                          labelText: 'ZIP Code',
                          hintText: 'Enter ZIP code',
                          isDark: isDark,
                          keyboardType: TextInputType.number,
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (provider.isProfileFieldAvailable('country_id')) ...[
                        _buildCountryDropdown(
                          selectedCountryId: selectedCountryId,
                          countries: provider.countries,
                          isLoading: provider.isLoadingCountries,
                          isDark: isDark,
                          theme: theme,
                          onChanged: (countryId) {
                            setDialogState(() {
                              selectedCountryId = countryId;
                              selectedStateId = null;
                            });
                            if (countryId != null) {
                              provider.loadStates(countryId);
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (provider.isProfileFieldAvailable('state_id'))
                        _buildStateDropdown(
                          selectedStateId: selectedStateId,
                          states: provider.states,
                          isLoading: provider.isLoadingStates,
                          isDark: isDark,
                          theme: theme,
                          enabled: selectedCountryId != null,
                          onChanged: (stateId) {
                            setDialogState(() => selectedStateId = stateId);
                          },
                        ),
                    ],
                  ),
                ),
              ),
              onSecondary: () {
                Navigator.pop(context);
                // pop() only starts the dialog's exit transition — these
                // fields stay mounted and animating for it, so disposing
                // their controllers here crashes them mid-fade. Deferred
                // past that, same as the Save handler below.
                _disposeAddressControllers([
                  streetController,
                  street2Controller,
                  cityController,
                  zipController,
                ]);
              },
              onPrimary: () async {
                if (!addressFormKey.currentState!.validate()) return;
                // The whole address is written as one payload, so a field
                // the server does not define has to be left out rather than
                // sent as false — Odoo rejects the entire write for one
                // unrecognized name.
                final addressData = <String, dynamic>{
                  if (hasStreet) 'street': streetController.text.trim(),
                  if (provider.isProfileFieldAvailable('street2'))
                    'street2': street2Controller.text.trim().isEmpty
                        ? false
                        : street2Controller.text.trim(),
                  if (provider.isProfileFieldAvailable('city'))
                    'city': cityController.text.trim().isEmpty
                        ? false
                        : cityController.text.trim(),
                  if (provider.isProfileFieldAvailable('zip'))
                    'zip': zipController.text.trim().isEmpty
                        ? false
                        : zipController.text.trim(),
                  if (provider.isProfileFieldAvailable('country_id'))
                    'country_id': selectedCountryId ?? false,
                  if (provider.isProfileFieldAvailable('state_id'))
                    'state_id': selectedStateId ?? false,
                };

                final navigator = Navigator.of(rootContext);
                navigator.pop();

                // Same reason as Cancel: the dialog (and the CustomTextFields
                // reading these controllers) is still animating out, not
                // gone yet, so disposal has to wait for that to finish.
                _disposeAddressControllers([
                  streetController,
                  street2Controller,
                  cityController,
                  zipController,
                ]);

                _showLoadingDialog(rootContext, 'Updating address...');
                try {
                  await provider.updateAddressFields(addressData);
                  if (mounted) {
                    _isShowingLoadingDialog = false;
                    navigator.pop();
                    CustomSnackbar.showSuccess(
                      rootContext,
                      'Address updated successfully',
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    _isShowingLoadingDialog = false;
                    navigator.pop();
                    CustomSnackbar.showError(
                      rootContext,
                      OdooErrorMapper.toUserMessage(e),
                    );
                  }
                }
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildCountryDropdown({
    required int? selectedCountryId,
    required List<Map<String, dynamic>> countries,
    required bool isLoading,
    required bool isDark,
    required ThemeData theme,
    required Function(int?) onChanged,
  }) {
    final validCountryIds = countries.map((c) => c['id']).toSet();
    final safeSelectedCountryId =
        selectedCountryId != null && validCountryIds.contains(selectedCountryId)
        ? selectedCountryId
        : null;

    final stringItems = isLoading
        ? [
            const DropdownMenuItem<String>(
              value: null,
              child: Text('Loading...'),
            ),
          ]
        : [
            const DropdownMenuItem<String>(
              value: null,
              child: Text(
                'Select Country',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ),
            ...countries.map(
              (country) => DropdownMenuItem<String>(
                value: country['id'].toString(),
                child: Text(country['name']),
              ),
            ),
          ];

    // No validator: `res.partner.country_id` isn't required in Odoo, and the
    // dialog's Save only validates `street`. A `validator` here would claim a
    // requirement that neither the server nor this dialog enforces.
    return CustomDropdownField(
      value: safeSelectedCountryId?.toString(),
      labelText: 'Country',
      hintText: 'Select Country',
      isDark: isDark,
      items: stringItems,
      onChanged: isLoading
          ? null
          : (value) => onChanged(value != null ? int.tryParse(value) : null),
    );
  }

  Widget _buildStateDropdown({
    required int? selectedStateId,
    required List<Map<String, dynamic>> states,
    required bool isLoading,
    required bool isDark,
    required ThemeData theme,
    required bool enabled,
    required Function(int?) onChanged,
  }) {
    final validStateIds = states.map((s) => s['id']).toSet();
    final safeSelectedStateId =
        selectedStateId != null && validStateIds.contains(selectedStateId)
        ? selectedStateId
        : null;

    final stringItems = !enabled
        ? [
            const DropdownMenuItem<String>(
              value: null,
              child: Text(
                'Select country first',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ),
          ]
        : isLoading
        ? [
            const DropdownMenuItem<String>(
              value: null,
              child: Text('Loading...'),
            ),
          ]
        : [
            const DropdownMenuItem<String>(
              value: null,
              child: Text(
                'Select State/Province',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ),
            ...states.map(
              (state) => DropdownMenuItem<String>(
                value: state['id'].toString(),
                child: Text(state['name']),
              ),
            ),
          ];

    return CustomDropdownField(
      value: safeSelectedStateId?.toString(),
      labelText: 'State/Province',
      hintText: enabled
          ? (isLoading ? 'Loading...' : 'Select State/Province')
          : 'Select country first',
      isDark: isDark,
      items: stringItems,
      onChanged: (!enabled || isLoading)
          ? null
          : (value) => onChanged(value != null ? int.tryParse(value) : null),
    );
  }

  Future<void> _showRelatedCompanyPicker() async {
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData == null) return;

    final partnerId = userData['partner_id'];
    if (partnerId == null || partnerId is! List || partnerId.isEmpty) {
      CustomSnackbar.showError(
        context,
        'Partner record not found for this user',
      );
      return;
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surfaces = context.surfaces;
    final TextEditingController searchCtrl = TextEditingController();
    final currentCompanyId = _relatedCompanyId;
    List<Map<String, dynamic>> companies = [];
    bool loading = true;
    // Every keystroke starts a search, and the server does not answer them in
    // order. Only the newest request is allowed to publish its result, so a
    // slow early response cannot overwrite the list with results for a query
    // the user has already moved past.
    int searchToken = 0;

    Future<void> loadCompanies([String q = '']) async {
      final token = ++searchToken;
      try {
        final domain = [
          ['is_company', '=', true],
        ];
        if (q.trim().isNotEmpty) {
          domain.add(['name', 'ilike', q.trim()]);
        }
        final res = await OdooSessionManager.callKwWithCompany({
          'model': 'res.partner',
          'method': 'search_read',
          'args': [domain],
          'kwargs': {
            'fields': ['id', 'name'],
            'limit': 20,
            'order': 'name asc',
          },
        });
        if (token != searchToken) return;
        companies = (res as List).cast<Map<String, dynamic>>();
      } catch (e) {
        if (token != searchToken) return;
        companies = [];
      } finally {
        if (token == searchToken) loading = false;
      }
    }

    await loadCompanies();
    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlg) {
            return AlertDialog(
              backgroundColor: surfaces.card,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              title: Text(
                'Select Related Company',
                style: TextStyle(color: surfaces.textPrimary),
              ),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: searchCtrl,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search companies...',
                        isDense: true,
                      ),
                      onChanged: (val) async {
                        setDlg(() => loading = true);
                        await loadCompanies(val);
                        if (ctx.mounted) setDlg(() {});
                      },
                    ),
                    const SizedBox(height: 12),
                    // Flexible, not a fixed 320: AlertDialog hands its content
                    // a bounded height, and on a phone — especially with the
                    // search keyboard up — a rigid list is taller than what is
                    // left after the title and actions, which overflowed the
                    // column. The cap keeps the dialog compact on tall screens.
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 320),
                        child: SizedBox(
                          width: double.infinity,
                          child: loading
                              ? Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      theme.primaryColor,
                                    ),
                                  ),
                                )
                              : companies.isEmpty
                              ? Center(
                                  child: Text(
                                    'No companies found',
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.grey[400]
                                          : Colors.grey[600],
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: companies.length,
                                  separatorBuilder: (_, __) => Divider(
                                    height: .01,
                                    thickness: .01,
                                    color: isDark
                                        ? Colors.grey[800]
                                        : Colors.grey[200],
                                  ),
                                  itemBuilder: (ctx, i) {
                                    final c = companies[i];
                                    final selected =
                                        c['id'] == currentCompanyId;
                                    return ListTile(
                                      dense: true,
                                      title: Text(c['name'] ?? ''),
                                      trailing: selected
                                          ? Icon(
                                              Icons.check,
                                              color: theme.primaryColor,
                                              size: 18,
                                            )
                                          : null,
                                      onTap: () async {
                                        Navigator.of(ctx).pop(c);
                                      },
                                    );
                                  },
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
              ],
            );
          },
        );
      },
    ).then((selected) async {
      searchCtrl.dispose();
      if (selected is Map<String, dynamic>) {
        try {
          _showLoadingDialog(context, 'Updating related company...');
          await provider.updateRelatedCompany(selected['id'] as int?);
          if (!mounted) return;
          _isShowingLoadingDialog = false;
          Navigator.of(context).pop();
          setState(() {
            _relatedCompanyId = selected['id'] as int?;
            _relatedCompanyName = selected['name']?.toString();
          });
          CustomSnackbar.showSuccess(context, 'Related Company updated');
        } catch (e) {
          if (mounted) {
            _isShowingLoadingDialog = false;
            Navigator.of(context).pop();
            CustomSnackbar.showError(context, OdooErrorMapper.toUserMessage(e));
          }
        }
      }
    });
  }

  /// The profile rows this server can actually store, in display order.
  ///
  /// A field the connected Odoo does not define is left out entirely rather
  /// than shown as an empty row: the row would offer an edit whose value the
  /// write path has nowhere to put, so it would be dropped without an error.
  /// Availability is unknown until the first fetch resolves it, and unknown
  /// counts as present — see [ProfileProvider.isProfileFieldAvailable].
  List<Widget> _buildProfileRows(
    BuildContext context,
    ProfileProvider provider,
    Map<String, dynamic> userData,
    bool isEditingDisabled,
  ) {
    final rows = <Widget>[];

    // The gap belongs before each row, so a hidden row takes its spacing with
    // it instead of leaving a double gap behind.
    void add(String field, Widget Function() row, {double gap = 16}) {
      if (!provider.isProfileFieldAvailable(field)) return;
      if (rows.isNotEmpty) rows.add(SizedBox(height: gap));
      rows.add(row());
    }

    add(
      'name',
      () => _buildCustomTextField(
        context,
        'Full Name',
        userData['name']?.toString(),
        HugeIcons.strokeRoundedUserAccount,
        disabled: isEditingDisabled,
        controller: _nameController,
        isRequired: true,
      ),
    );
    add(
      'email',
      () => _buildCustomTextField(
        context,
        'Email',
        userData['email']?.toString(),
        HugeIcons.strokeRoundedMail01,
        disabled: isEditingDisabled,
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        isRequired: true,
      ),
    );
    add(
      'phone',
      () => _buildCustomTextField(
        context,
        'Phone',
        userData['phone']?.toString(),
        HugeIcons.strokeRoundedCall02,
        disabled: isEditingDisabled,
        controller: _phoneController,
        keyboardType: TextInputType.phone,
      ),
    );
    add(
      'mobile',
      () => _buildCustomTextField(
        context,
        'Mobile',
        userData['mobile']?.toString(),
        HugeIcons.strokeRoundedSmartPhone01,
        disabled: isEditingDisabled,
        controller: _mobileController,
        keyboardType: TextInputType.phone,
      ),
    );
    add(
      'website',
      () => _buildCustomTextField(
        context,
        'Website',
        userData['website']?.toString(),
        HugeIcons.strokeRoundedWebDesign02,
        disabled: isEditingDisabled,
        controller: _websiteController,
        keyboardType: TextInputType.url,
      ),
    );
    add(
      'function',
      () => _buildCustomTextField(
        context,
        'Job Title',
        userData['function']?.toString(),
        HugeIcons.strokeRoundedWorkHistory,
        disabled: isEditingDisabled,
        controller: _functionController,
      ),
    );
    add(
      'company_id',
      () => _buildCustomTextField(
        context,
        'Company',
        userData['company_id'] is List && userData['company_id'].length > 1
            ? (userData['company_id'][1]?.toString() ?? '')
            : '',
        HugeIcons.strokeRoundedBuilding05,
        disabled: isEditingDisabled,
        showNonEditableMessage: true,
      ),
    );
    add(
      'parent_id',
      () => _buildCustomTextField(
        context,
        'Related Company',
        // The local field only carries a pick made in this session, seeded
        // by [_loadRelatedCompany] on open and updated after a save.
        (_relatedCompanyName ?? ''),
        HugeIcons.strokeRoundedBuilding01,
        disabled: isEditingDisabled,
        onEdit: isEditingDisabled
            ? null
            : () {
                if (!_isEditMode) _startEditing();
                _showRelatedCompanyPicker();
              },
      ),
    );

    // The Address row stands for six separate partner fields, so it earns its
    // place as long as the server still defines at least one of them.
    if (_availableAddressFields(provider).isNotEmpty) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 20));
      rows.add(
        _buildCustomTextField(
          context,
          'Address',
          provider.formatAddress(userData),
          HugeIcons.strokeRoundedLocation05,
          onEdit: isEditingDisabled
              ? null
              : () {
                  if (!_isEditMode) _startEditing();
                  _showEditAddressDialog();
                },
          disabled: isEditingDisabled,
        ),
      );
    }

    return rows;
  }

  static const List<String> _addressFields = [
    'street',
    'street2',
    'city',
    'zip',
    'state_id',
    'country_id',
  ];

  List<String> _availableAddressFields(ProfileProvider provider) =>
      _addressFields.where(provider.isProfileFieldAvailable).toList();

  Widget _buildCustomTextField(
    BuildContext context,
    String labelText,
    String? value,
    List<List<dynamic>> icon, {
    VoidCallback? onEdit,
    bool disabled = false,
    TextEditingController? controller,
    TextInputType? keyboardType,
    bool showNonEditableMessage = false,
    bool isRequired = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayValue =
        (value == null ||
            value.trim().isEmpty ||
            value.trim().toLowerCase() == 'false')
        ? 'Not set'
        : value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: labelText,
            children: [
              // Only while editing: the marker says "you must fill this in",
              // which means nothing on a read-only row.
              if (isRequired && _isEditMode)
                const TextSpan(
                  text: ' *',
                  style: TextStyle(
                    color: StatusColors.statusRed,
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),
          style: TextStyle(
            fontFamily: GoogleFonts.manrope(
              fontWeight: FontWeight.w400,
            ).fontFamily,
            color: isDark ? Colors.white70 : const Color(0xff7F7F7F),
          ),
        ),
        const SizedBox(height: 8),
        _isEditMode && controller != null && !disabled
            ? _buildEditableField(
                context,
                controller,
                keyboardType,
                labelText,
                isDark,
              )
            : _buildDisplayField(
                context,
                displayValue,
                icon,
                isDark,
                // Before Edit is pressed a text field starts editing on tap,
                // as the rows with their own picker or dialog do.
                onEdit: onEdit ??
                    (controller != null && !disabled
                        ? () => _startEditing(labelText)
                        : null),
                labelText: labelText,
                showNonEditableMessage: showNonEditableMessage,
              ),
      ],
    );
  }

  Widget _buildDisplayField(
    BuildContext context,
    String displayValue,
    List<List<dynamic>> icon,
    bool isDark, {
    VoidCallback? onEdit,
    String? labelText,
    bool showNonEditableMessage = false,
  }) {
    return GestureDetector(
      onTap:
          onEdit ??
          (showNonEditableMessage && labelText != null
              ? () {
                  if (mounted) {
                    CustomSnackbar.showInfo(
                      context,
                      '$labelText cannot be modified from this screen',
                    );
                  }
                }
              : null),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: context.surfaces.inputFill,
          border: Border.all(color: Colors.transparent, width: 1),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              HugeIcon(
                icon: icon,
                color: isDark ? Colors.white70 : Colors.black,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  displayValue,
                  style: TextStyle(
                    fontFamily: GoogleFonts.manrope(
                      fontWeight: FontWeight.w600,
                    ).fontFamily,
                    color: displayValue == 'Not set'
                        ? (context.surfaces.textTertiary)
                        : (isDark ? Colors.white70 : const Color(0xff000000)),
                    fontStyle: displayValue == 'Not set'
                        ? FontStyle.italic
                        : FontStyle.normal,
                    fontSize: 14,
                    height: 1.2,
                    letterSpacing: 0.0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEditableField(
    BuildContext context,
    TextEditingController controller,
    TextInputType? keyboardType,
    String labelText,
    bool isDark,
  ) {
    return Focus(
      child: Builder(
        builder: (context) {
          final hasFocus = Focus.of(context).hasFocus;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: context.surfaces.inputFill,
                  border: Border.all(
                    color: hasFocus
                        ? Theme.of(context).primaryColor
                        : Colors.transparent,
                    width: 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      HugeIcon(
                        icon: _getIconForField(labelText),
                        color: isDark ? Colors.white70 : Colors.black,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: controller,
                          autofocus: _focusOnEdit == labelText,
                          keyboardType: keyboardType,
                          validator: _getValidatorForField(labelText),
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          style: TextStyle(
                            fontFamily: GoogleFonts.manrope(
                              fontWeight: FontWeight.w600,
                            ).fontFamily,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xff000000),
                            fontSize: 14,
                            height: 1.2,
                            letterSpacing: 0.0,
                          ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: Colors.transparent,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            hintText: controller.text.isEmpty
                                ? 'Enter $labelText'
                                : null,
                            hintStyle: TextStyle(
                              fontFamily: GoogleFonts.manrope(
                                fontWeight: FontWeight.w600,
                              ).fontFamily,
                              color: isDark
                                  ? Colors.grey[500]
                                  : Colors.grey[500],
                              fontStyle: FontStyle.italic,
                              fontSize: 14,
                              height: 1.2,
                              letterSpacing: 0.0,
                            ),
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            errorStyle: const TextStyle(height: 0, fontSize: 0),
                          ),
                          cursorColor: context.surfaces.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_getValidatorForField(labelText) != null)
                _buildErrorMessage(controller, labelText, isDark),
            ],
          );
        },
      ),
    );
  }

  List<List<dynamic>> _getIconForField(String labelText) {
    switch (labelText.toLowerCase()) {
      case 'full name':
        return HugeIcons.strokeRoundedUserAccount;
      case 'email':
        return HugeIcons.strokeRoundedMail01;
      case 'phone':
        return HugeIcons.strokeRoundedCall02;
      case 'mobile':
        return HugeIcons.strokeRoundedSmartPhone01;
      case 'website':
        return HugeIcons.strokeRoundedWebDesign02;
      case 'job title':
        return HugeIcons.strokeRoundedWorkHistory;
      default:
        return HugeIcons.strokeRoundedUserAccount;
    }
  }

  String? Function(String?)? _getValidatorForField(String labelText) {
    switch (labelText.toLowerCase()) {
      // `name` is required on res.partner, so an empty one is refused by the
      // server rather than saved — caught here instead.
      case 'full name':
        return (value) =>
            (value == null || value.trim().isEmpty) ? 'Name is required' : null;
      case 'email':
        return (value) {
          final v = value?.trim() ?? '';
          if (v.isEmpty) return 'Email is required';
          final emailRegex = RegExp(
            r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?)*\.[A-Za-z]{2,}$',
          );
          if (v.contains('..') || !emailRegex.hasMatch(v)) {
            return 'Please enter a valid email address';
          }
          return null;
        };
      case 'phone':
      case 'mobile':
        final label = labelText.toLowerCase() == 'phone' ? 'Phone' : 'Mobile';
        return (value) {
          final v = value?.trim() ?? '';
          if (v.isEmpty) return null;
          if (!RegExp(r'^\+?[0-9\s\-().]+$').hasMatch(v)) {
            return '$label number can only contain digits, spaces and + - ( )';
          }
          if (v.indexOf('+') > 0) {
            return '"+" is only allowed at the start of the number';
          }
          final digits = v.replaceAll(RegExp(r'\D'), '').length;
          if (digits < 7) {
            return '$label number is too short (minimum 7 digits)';
          }
          if (digits > 15) {
            return '$label number is too long (maximum 15 digits)';
          }
          return null;
        };
      case 'website':
        return (value) {
          final v = value?.trim() ?? '';
          if (v.isEmpty) return null;
          final urlRegex = RegExp(
            r'^(https?:\/\/)?([A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?\.)+[A-Za-z]{2,}(:\d{1,5})?(\/\S*)?$',
          );
          if (!urlRegex.hasMatch(v)) {
            return 'Enter a valid website, e.g. www.example.com';
          }
          return null;
        };
      default:
        return null;
    }
  }

  Widget _buildErrorMessage(
    TextEditingController controller,
    String labelText,
    bool isDark,
  ) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, child) {
        final validator = _getValidatorForField(labelText);
        final errorMessage = validator?.call(value.text);
        if (errorMessage == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 4, left: 4),
          child: Text(
            errorMessage,
            style: TextStyle(
              color: Colors.red[400],
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
        );
      },
    );
  }

  Widget _buildProfileImageSection(
    BuildContext context,
    bool isDark,
    bool isEditingDisabled,
    Uint8List? userAvatar,
  ) {
    Widget photoWidget;
    if (_pickedImageFile != null) {
      photoWidget = ClipOval(
        child: Image.file(
          _pickedImageFile!,
          width: 120,
          height: 120,
          fit: BoxFit.cover,
        ),
      );
    } else if (userAvatar != null) {
      photoWidget = ClipOval(
        child: Image.memory(
          userAvatar,
          width: 120,
          height: 120,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return CircleAvatar(
              radius: 34,
              backgroundColor: context.surfaces.cardMuted,
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedUserCircle,
                size: 30,
                color: isDark ? Colors.grey[500] : Colors.grey[600],
              ),
            );
          },
        ),
      );
    } else {
      final placeholderColor = context.surfaces.cardMuted;
      photoWidget = Container(
        width: 120,
        height: 120,
        decoration: BoxDecoration(
          color: placeholderColor,
          shape: BoxShape.circle,
        ),
        child: HugeIcon(
          icon: HugeIcons.strokeRoundedUserCircle,
          size: 60,
          color: context.surfaces.textTertiary,
        ),
      );
    }

    return Center(
      child: Column(
        children: [
          GestureDetector(
            onTap: (!_isEditMode && userAvatar != null)
                ? () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => FullImageScreen(
                          title: 'Profile Photo',
                          imageBytes: userAvatar,
                        ),
                      ),
                    );
                  }
                : null,
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: context.surfaces.borderStrong,
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: photoWidget,
                ),
                if (!isEditingDisabled)
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: InkWell(
                      onTap: () {
                        if (!_isEditMode) _startEditing();
                        _showImageSourceActionSheet();
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Theme.of(context).primaryColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: context.surfaces.card,
                            width: 3,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.2),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const HugeIcon(
                          icon: HugeIcons.strokeRoundedCamera02,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Consumer<ProfileProvider>(
            builder: (context, provider, child) {
              final userData = provider.userData;
              if (userData != null &&
                  _normalizeForEdit(userData['name']).isNotEmpty) {
                return Text(
                  _normalizeForEdit(userData['name']),
                  style: TextStyle(
                    fontSize: _rs(context, 15),
                    fontWeight: FontWeight.w400,
                    color: context.surfaces.textSecondary,
                    letterSpacing: 0.1,
                  ),
                  textAlign: TextAlign.center,
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaces = context.surfaces;
    final bool isEditingDisabled = false;

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (!didPop) {
          await _handleBack();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'Profile Details',
            style: AppTheme.pageTitleStyle(context),
          ),
          leading: IconButton(
            onPressed: () async {
              await _handleBack();
            },
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              color: surfaces.textPrimary,
            ),
          ),
          actions: [
            if (_isEditMode)
              Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: TextButton(
                  onPressed: _isSaving ? null : _cancelEdit,
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.2,
                      color: surfaces.textSecondary,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 0.0),
              child: TextButton(
                key: Key("button"),
                onPressed: isEditingDisabled || _isSaving
                    ? null
                    : () {
                        if (_isEditMode) {
                          _saveAllChanges();
                        } else {
                          _startEditing();
                        }
                      },
                child: Text(
                  _isEditMode ? 'Save' : 'Edit',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                    color: _isEditMode
                        ? (surfaces.textPrimary)
                        : isDark
                        ? Colors.white
                        : Theme.of(context).primaryColor,
                  ),
                ),
              ),
            ),
          ],
          backgroundColor: surfaces.card,
        ),
        backgroundColor: surfaces.card,
        body: Consumer<ProfileProvider>(
          builder: (context, provider, child) {
            if (provider.userData == null) {
              if (!provider.hasInternet) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.wifi_off_rounded,
                          size: 40,
                          color: Colors.grey,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'You are offline. Profile will appear when data is available.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: _rs(context, 13)),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () =>
                              provider.fetchUserProfile(forceRefresh: true),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              if (provider.isLoading) {
                return ListShimmer.buildListShimmer(
                  context,
                  itemCount: 1,
                  type: ShimmerType.profile,
                );
              }
              return const Center(child: Text('No profile data available'));
            }

            final userData = provider.userData!;
            return RefreshIndicator(
              onRefresh: () => provider.fetchUserProfile(forceRefresh: true),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (!provider.hasInternet)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: context.surfaces.warning.withOpacity(
                              isDark ? 0.18 : 0.16,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white12
                                  : const Color(0xFFFFEEBA),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.wifi_off_rounded,
                                size: 18,
                                color: isDark
                                    ? Colors.white70
                                    : const Color(0xFF856404),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'You are offline. Changes will be saved locally and auto-synced when you reconnect.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF856404),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildProfileImageSection(
                              context,
                              isDark,
                              isEditingDisabled,
                              provider.userAvatar,
                            ),
                            const SizedBox(height: 32),
                            const Text(
                              'Personal Information',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 20),
                            ..._buildProfileRows(
                              context,
                              provider,
                              userData,
                              isEditingDisabled,
                            ),
                            const SizedBox(height: 32),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
