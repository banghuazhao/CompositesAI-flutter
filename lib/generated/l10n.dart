// GENERATED CODE - DO NOT MODIFY BY HAND
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'intl/messages_all.dart';

// **************************************************************************
// Generator: Flutter Intl IDE plugin
// Made by Localizely
// **************************************************************************

// ignore_for_file: non_constant_identifier_names, lines_longer_than_80_chars
// ignore_for_file: join_return_with_assignment, prefer_final_in_for_each
// ignore_for_file: avoid_redundant_argument_values, avoid_escaping_inner_quotes

class S {
  S();

  static S? _current;

  static S get current {
    assert(
      _current != null,
      'No instance of S was loaded. Try to initialize the S delegate before accessing S.current.',
    );
    return _current!;
  }

  static const AppLocalizationDelegate delegate = AppLocalizationDelegate();

  static Future<S> load(Locale locale) {
    final name = (locale.countryCode?.isEmpty ?? false)
        ? locale.languageCode
        : locale.toString();
    final localeName = Intl.canonicalizedLocale(name);
    return initializeMessages(localeName).then((_) {
      Intl.defaultLocale = localeName;
      final instance = S();
      S._current = instance;

      return instance;
    });
  }

  static S of(BuildContext context) {
    final instance = S.maybeOf(context);
    assert(
      instance != null,
      'No instance of S present in the widget tree. Did you add S.delegate in localizationsDelegates?',
    );
    return instance!;
  }

  static S? maybeOf(BuildContext context) {
    return Localizations.of<S>(context, S);
  }

  /// `More`
  String get More {
    return Intl.message('More', name: 'More', desc: '', args: []);
  }

  /// `My Favourite`
  String get MyFavourite {
    return Intl.message(
      'My Favourite',
      name: 'MyFavourite',
      desc: '',
      args: [],
    );
  }

  /// `Feedback`
  String get Feedback {
    return Intl.message('Feedback', name: 'Feedback', desc: '', args: []);
  }

  /// `Rate this App`
  String get RatethisApp {
    return Intl.message(
      'Rate this App',
      name: 'RatethisApp',
      desc: '',
      args: [],
    );
  }

  /// `Share this App`
  String get SharethisApp {
    return Intl.message(
      'Share this App',
      name: 'SharethisApp',
      desc: '',
      args: [],
    );
  }

  /// `More Apps`
  String get MoreApps {
    return Intl.message('More Apps', name: 'MoreApps', desc: '', args: []);
  }

  /// `Countdown Days`
  String get CountdownDays {
    return Intl.message(
      'Countdown Days',
      name: 'CountdownDays',
      desc: '',
      args: [],
    );
  }

  /// `Money Tracker`
  String get MoneyTracker {
    return Intl.message(
      'Money Tracker',
      name: 'MoneyTracker',
      desc: '',
      args: [],
    );
  }

  /// `Novels Hub`
  String get NovelsHub {
    return Intl.message('Novels Hub', name: 'NovelsHub', desc: '', args: []);
  }

  /// `Finance Go`
  String get FinanceGo {
    return Intl.message('Finance Go', name: 'FinanceGo', desc: '', args: []);
  }

  /// `NASA Lover`
  String get NASALover {
    return Intl.message('NASA Lover', name: 'NASALover', desc: '', args: []);
  }

  /// `Settings`
  String get Settings {
    return Intl.message('Settings', name: 'Settings', desc: '', args: []);
  }

  /// `Result`
  String get Result {
    return Intl.message('Result', name: 'Result', desc: '', args: []);
  }

  /// `Results`
  String get Results {
    return Intl.message('Results', name: 'Results', desc: '', args: []);
  }

  /// `Result Precision`
  String get Result_Precision {
    return Intl.message(
      'Result Precision',
      name: 'Result_Precision',
      desc: '',
      args: [],
    );
  }

  /// `Result Stress`
  String get Result_Stress {
    return Intl.message(
      'Result Stress',
      name: 'Result_Stress',
      desc: '',
      args: [],
    );
  }

  /// `Result Strain`
  String get Result_Strain {
    return Intl.message(
      'Result Strain',
      name: 'Result_Strain',
      desc: '',
      args: [],
    );
  }

  /// `Calculate`
  String get Calculate {
    return Intl.message('Calculate', name: 'Calculate', desc: '', args: []);
  }

  /// `Stress`
  String get Stress {
    return Intl.message('Stress', name: 'Stress', desc: '', args: []);
  }

  /// `Strain`
  String get Strain {
    return Intl.message('Strain', name: 'Strain', desc: '', args: []);
  }

  /// `Buckling Load`
  String get Buckling_Load {
    return Intl.message(
      'Buckling Load',
      name: 'Buckling_Load',
      desc: '',
      args: [],
    );
  }

  /// `Deflection`
  String get Deflection {
    return Intl.message('Deflection', name: 'Deflection', desc: '', args: []);
  }

  /// `The Maximum Shear Stress`
  String get The_Maximum_Shear_Stress {
    return Intl.message(
      'The Maximum Shear Stress',
      name: 'The_Maximum_Shear_Stress',
      desc: '',
      args: [],
    );
  }

  /// `Displacement`
  String get Displacement {
    return Intl.message(
      'Displacement',
      name: 'Displacement',
      desc: '',
      args: [],
    );
  }

  /// `Moments of Inertia`
  String get Moments_of_Inertia {
    return Intl.message(
      'Moments of Inertia',
      name: 'Moments_of_Inertia',
      desc: '',
      args: [],
    );
  }

  /// `Stiffness Matrix C`
  String get Stiffness_Matrix_C {
    return Intl.message(
      'Stiffness Matrix C',
      name: 'Stiffness_Matrix_C',
      desc: '',
      args: [],
    );
  }

  /// `Stiffness Matrix Q`
  String get Stiffness_Matrix_Q {
    return Intl.message(
      'Stiffness Matrix Q',
      name: 'Stiffness_Matrix_Q',
      desc: '',
      args: [],
    );
  }

  /// `Compliance Matrix S`
  String get Compliance_Matrix_S {
    return Intl.message(
      'Compliance Matrix S',
      name: 'Compliance_Matrix_S',
      desc: '',
      args: [],
    );
  }

  /// `Area`
  String get Area {
    return Intl.message('Area', name: 'Area', desc: '', args: []);
  }

  /// `Inputs`
  String get Inputs {
    return Intl.message('Inputs', name: 'Inputs', desc: '', args: []);
  }

  /// `Engineering Constants`
  String get Engineering_Constants {
    return Intl.message(
      'Engineering Constants',
      name: 'Engineering_Constants',
      desc: '',
      args: [],
    );
  }

  /// `General stress calculation`
  String get General_stress_calculation {
    return Intl.message(
      'General stress calculation',
      name: 'General_stress_calculation',
      desc: '',
      args: [],
    );
  }

  /// `Force-displacement relation of bar`
  String get Force_displacement_relation_of_bar {
    return Intl.message(
      'Force-displacement relation of bar',
      name: 'Force_displacement_relation_of_bar',
      desc: '',
      args: [],
    );
  }

  /// `Moments of inertia of plane areas`
  String get Moments_of_inertia_of_plane_areas {
    return Intl.message(
      'Moments of inertia of plane areas',
      name: 'Moments_of_inertia_of_plane_areas',
      desc: '',
      args: [],
    );
  }

  /// `Torsion formula of bar`
  String get Torsion_formula_of_bar {
    return Intl.message(
      'Torsion formula of bar',
      name: 'Torsion_formula_of_bar',
      desc: '',
      args: [],
    );
  }

  /// `Flexure formula of beam`
  String get Flexure_formula_of_beam {
    return Intl.message(
      'Flexure formula of beam',
      name: 'Flexure_formula_of_beam',
      desc: '',
      args: [],
    );
  }

  /// `Deflections and slopes of cantilever beams`
  String get Deflections_and_slopes_of_cantilever_beams {
    return Intl.message(
      'Deflections and slopes of cantilever beams',
      name: 'Deflections_and_slopes_of_cantilever_beams',
      desc: '',
      args: [],
    );
  }

  /// `Deflections and slopes of simple beams`
  String get Deflections_and_slopes_of_simple_beams {
    return Intl.message(
      'Deflections and slopes of simple beams',
      name: 'Deflections_and_slopes_of_simple_beams',
      desc: '',
      args: [],
    );
  }

  /// `Plane stresses transformation`
  String get Plane_stresses_transformation {
    return Intl.message(
      'Plane stresses transformation',
      name: 'Plane_stresses_transformation',
      desc: '',
      args: [],
    );
  }

  /// `Principal stresses and plane`
  String get Principal_stresses_and_plane {
    return Intl.message(
      'Principal stresses and plane',
      name: 'Principal_stresses_and_plane',
      desc: '',
      args: [],
    );
  }

  /// `Stresses in the wall of a spherical shell`
  String get Stresses_in_the_wall_of_a_spherical_shell {
    return Intl.message(
      'Stresses in the wall of a spherical shell',
      name: 'Stresses_in_the_wall_of_a_spherical_shell',
      desc: '',
      args: [],
    );
  }

  /// `Stresses in a thin-walled cylindrical pressure vessel`
  String get Stresses_in_a_thin_walled_cylindrical_pressure_vessel {
    return Intl.message(
      'Stresses in a thin-walled cylindrical pressure vessel',
      name: 'Stresses_in_a_thin_walled_cylindrical_pressure_vessel',
      desc: '',
      args: [],
    );
  }

  /// `Buckling load of column`
  String get Buckling_load_of_column {
    return Intl.message(
      'Buckling load of column',
      name: 'Buckling_load_of_column',
      desc: '',
      args: [],
    );
  }

  /// `Constitutive relation of linear elastic material`
  String get Constitutive_relation_of_linear_elastic_material {
    return Intl.message(
      'Constitutive relation of linear elastic material',
      name: 'Constitutive_relation_of_linear_elastic_material',
      desc: '',
      args: [],
    );
  }

  /// `Stress/strain of linear elastic material`
  String get Stressstrain_of_linear_elastic_material {
    return Intl.message(
      'Stress/strain of linear elastic material',
      name: 'Stressstrain_of_linear_elastic_material',
      desc: '',
      args: [],
    );
  }

  /// `Lamina Stress/Strain`
  String get Lamina_stressstrain {
    return Intl.message(
      'Lamina Stress/Strain',
      name: 'Lamina_stressstrain',
      desc: '',
      args: [],
    );
  }

  /// `Lamina Engineering Constants`
  String get Lamina_engineering_constants {
    return Intl.message(
      'Lamina Engineering Constants',
      name: 'Lamina_engineering_constants',
      desc: '',
      args: [],
    );
  }

  /// `Laminate Stress/Strain`
  String get Laminar_stressstrain {
    return Intl.message(
      'Laminate Stress/Strain',
      name: 'Laminar_stressstrain',
      desc: '',
      args: [],
    );
  }

  /// `Laminate Plate Properties`
  String get Laminate_plate_properties {
    return Intl.message(
      'Laminate Plate Properties',
      name: 'Laminate_plate_properties',
      desc: '',
      args: [],
    );
  }

  /// `Laminate 3D Properties`
  String get Laminate_3D_properties {
    return Intl.message(
      'Laminate 3D Properties',
      name: 'Laminate_3D_properties',
      desc: '',
      args: [],
    );
  }

  /// `UDFRC Properties`
  String get UDFRC_Properties {
    return Intl.message(
      'UDFRC Properties',
      name: 'UDFRC_Properties',
      desc: '',
      args: [],
    );
  }

  /// `Mechanics of Material`
  String get Mechanics_of_Material {
    return Intl.message(
      'Mechanics of Material',
      name: 'Mechanics_of_Material',
      desc: '',
      args: [],
    );
  }

  /// `Theory of Elasticity`
  String get Theory_of_Elasticity {
    return Intl.message(
      'Theory of Elasticity',
      name: 'Theory_of_Elasticity',
      desc: '',
      args: [],
    );
  }

  /// `Composite Material`
  String get Composite_Material {
    return Intl.message(
      'Composite Material',
      name: 'Composite_Material',
      desc: '',
      args: [],
    );
  }

  /// `Description`
  String get Description {
    return Intl.message('Description', name: 'Description', desc: '', args: []);
  }

  /// `Force`
  String get Force {
    return Intl.message('Force', name: 'Force', desc: '', args: []);
  }

  /// `Angle of Rotation`
  String get Angle_of_Rotation {
    return Intl.message(
      'Angle of Rotation',
      name: 'Angle_of_Rotation',
      desc: '',
      args: [],
    );
  }

  /// `Plane Stresses`
  String get Plane_Stresses {
    return Intl.message(
      'Plane Stresses',
      name: 'Plane_Stresses',
      desc: '',
      args: [],
    );
  }

  /// `Lamina Constants`
  String get Lamina_Constants {
    return Intl.message(
      'Lamina Constants',
      name: 'Lamina_Constants',
      desc: '',
      args: [],
    );
  }

  /// `Layup Sequence`
  String get Layup_Sequence {
    return Intl.message(
      'Layup Sequence',
      name: 'Layup_Sequence',
      desc: '',
      args: [],
    );
  }

  /// `Layer Thickness`
  String get Layer_Thickness {
    return Intl.message(
      'Layer Thickness',
      name: 'Layer_Thickness',
      desc: '',
      args: [],
    );
  }

  /// `ME Toolkit`
  String get ME_Toolkit {
    return Intl.message('ME Toolkit', name: 'ME_Toolkit', desc: '', args: []);
  }

  /// `Favorites`
  String get Favorites {
    return Intl.message('Favorites', name: 'Favorites', desc: '', args: []);
  }

  /// `Slope`
  String get Slope {
    return Intl.message('Slope', name: 'Slope', desc: '', args: []);
  }

  /// `Not a number`
  String get Not_a_number {
    return Intl.message(
      'Not a number',
      name: 'Not_a_number',
      desc: '',
      args: [],
    );
  }

  /// `Layup Angle`
  String get Layup_Angle {
    return Intl.message('Layup Angle', name: 'Layup_Angle', desc: '', args: []);
  }

  /// `Isotropic material`
  String get Isotropic_material {
    return Intl.message(
      'Isotropic material',
      name: 'Isotropic_material',
      desc: '',
      args: [],
    );
  }

  /// `Transversely isotropic material`
  String get Transversely_isotropic_material {
    return Intl.message(
      'Transversely isotropic material',
      name: 'Transversely_isotropic_material',
      desc: '',
      args: [],
    );
  }

  /// `Orthotropic material`
  String get Orthotropic_material {
    return Intl.message(
      'Orthotropic material',
      name: 'Orthotropic_material',
      desc: '',
      args: [],
    );
  }

  /// `Monoclinic material`
  String get Monoclinic_material {
    return Intl.message(
      'Monoclinic material',
      name: 'Monoclinic_material',
      desc: '',
      args: [],
    );
  }

  /// `Anisotropic material`
  String get Anisotropic_material {
    return Intl.message(
      'Anisotropic material',
      name: 'Anisotropic_material',
      desc: '',
      args: [],
    );
  }

  /// `Thickness`
  String get Calculator_thickness {
    return Intl.message(
      'Thickness',
      name: 'Calculator_thickness',
      desc: '',
      args: [],
    );
  }

  /// `Enter a finite number`
  String get Calculator_finite_thickness {
    return Intl.message(
      'Enter a finite number',
      name: 'Calculator_finite_thickness',
      desc: '',
      args: [],
    );
  }

  /// `Thickness must be greater than zero`
  String get Calculator_positive_thickness {
    return Intl.message(
      'Thickness must be greater than zero',
      name: 'Calculator_positive_thickness',
      desc: '',
      args: [],
    );
  }

  /// `Export results`
  String get Calculator_export_results {
    return Intl.message(
      'Export results',
      name: 'Calculator_export_results',
      desc: '',
      args: [],
    );
  }

  /// `Copy results`
  String get Calculator_copy_results {
    return Intl.message(
      'Copy results',
      name: 'Calculator_copy_results',
      desc: '',
      args: [],
    );
  }

  /// `Explain this result`
  String get Calculator_explain_result {
    return Intl.message(
      'Explain this result',
      name: 'Calculator_explain_result',
      desc: '',
      args: [],
    );
  }

  /// `Explain this calculated first-ply failure result. Identify the governing ply and criterion, interpret the strength ratios, and flag assumptions that affect the interpretation. Use the values provided below.`
  String get Calculator_explain_result_instruction {
    return Intl.message(
      'Explain this calculated first-ply failure result. Identify the governing ply and criterion, interpret the strength ratios, and flag assumptions that affect the interpretation. Use the values provided below.',
      name: 'Calculator_explain_result_instruction',
      desc: '',
      args: [],
    );
  }

  /// `Keep pending attachments?`
  String get Calculator_explain_pending_files_title {
    return Intl.message(
      'Keep pending attachments?',
      name: 'Calculator_explain_pending_files_title',
      desc: '',
      args: [],
    );
  }

  /// `Your pending files will move to the explanation draft. You can review or remove them in Chat before sending.`
  String get Calculator_explain_pending_files_message {
    return Intl.message(
      'Your pending files will move to the explanation draft. You can review or remove them in Chat before sending.',
      name: 'Calculator_explain_pending_files_message',
      desc: '',
      args: [],
    );
  }

  /// `Keep attachments`
  String get Calculator_explain_keep_files {
    return Intl.message(
      'Keep attachments',
      name: 'Calculator_explain_keep_files',
      desc: '',
      args: [],
    );
  }

  /// `Share as CSV`
  String get Calculator_share_csv {
    return Intl.message(
      'Share as CSV',
      name: 'Calculator_share_csv',
      desc: '',
      args: [],
    );
  }

  /// `Share as PDF`
  String get Calculator_share_pdf {
    return Intl.message(
      'Share as PDF',
      name: 'Calculator_share_pdf',
      desc: '',
      args: [],
    );
  }

  /// `Results copied to clipboard`
  String get Calculator_results_copied {
    return Intl.message(
      'Results copied to clipboard',
      name: 'Calculator_results_copied',
      desc: '',
      args: [],
    );
  }

  /// `Could not copy these results. Please try again.`
  String get Calculator_copy_failed {
    return Intl.message(
      'Could not copy these results. Please try again.',
      name: 'Calculator_copy_failed',
      desc: '',
      args: [],
    );
  }

  /// `Could not export these results.`
  String get Calculator_export_failed {
    return Intl.message(
      'Could not export these results.',
      name: 'Calculator_export_failed',
      desc: '',
      args: [],
    );
  }

  /// `Elastic`
  String get Calculator_analysis_elastic {
    return Intl.message(
      'Elastic',
      name: 'Calculator_analysis_elastic',
      desc: '',
      args: [],
    );
  }

  /// `Thermal elastic`
  String get Calculator_analysis_thermal {
    return Intl.message(
      'Thermal elastic',
      name: 'Calculator_analysis_thermal',
      desc: '',
      args: [],
    );
  }

  /// `Analysis type`
  String get Calculator_analysis_type {
    return Intl.message(
      'Analysis type',
      name: 'Calculator_analysis_type',
      desc: '',
      args: [],
    );
  }

  /// `Lamina`
  String get Calculator_group_lamina {
    return Intl.message(
      'Lamina',
      name: 'Calculator_group_lamina',
      desc: '',
      args: [],
    );
  }

  /// `Laminate`
  String get Calculator_group_laminate {
    return Intl.message(
      'Laminate',
      name: 'Calculator_group_laminate',
      desc: '',
      args: [],
    );
  }

  /// `Micromechanics`
  String get Calculator_group_micromechanics {
    return Intl.message(
      'Micromechanics',
      name: 'Calculator_group_micromechanics',
      desc: '',
      args: [],
    );
  }

  /// `Laminate Failure Analysis`
  String get Calculator_laminate_failure {
    return Intl.message(
      'Laminate Failure Analysis',
      name: 'Calculator_laminate_failure',
      desc: '',
      args: [],
    );
  }

  /// `Load example`
  String get Calculator_load_example {
    return Intl.message(
      'Load example',
      name: 'Calculator_load_example',
      desc: '',
      args: [],
    );
  }

  /// `Replace current inputs?`
  String get Calculator_replace_inputs_title {
    return Intl.message(
      'Replace current inputs?',
      name: 'Calculator_replace_inputs_title',
      desc: '',
      args: [],
    );
  }

  /// `Loading an example replaces the inputs in this calculator.`
  String get Calculator_replace_inputs_message {
    return Intl.message(
      'Loading an example replaces the inputs in this calculator.',
      name: 'Calculator_replace_inputs_message',
      desc: '',
      args: [],
    );
  }

  /// `Save setup`
  String get Calculator_save_setup {
    return Intl.message(
      'Save setup',
      name: 'Calculator_save_setup',
      desc: '',
      args: [],
    );
  }

  /// `Saved setups`
  String get Calculator_saved_setups {
    return Intl.message(
      'Saved setups',
      name: 'Calculator_saved_setups',
      desc: '',
      args: [],
    );
  }

  /// `Setup name`
  String get Calculator_setup_name {
    return Intl.message(
      'Setup name',
      name: 'Calculator_setup_name',
      desc: '',
      args: [],
    );
  }

  /// `Enter a name for this setup.`
  String get Calculator_setup_name_required {
    return Intl.message(
      'Enter a name for this setup.',
      name: 'Calculator_setup_name_required',
      desc: '',
      args: [],
    );
  }

  /// `Setup saved on this device.`
  String get Calculator_setup_saved {
    return Intl.message(
      'Setup saved on this device.',
      name: 'Calculator_setup_saved',
      desc: '',
      args: [],
    );
  }

  /// `Could not save this setup. Try again.`
  String get Calculator_setup_save_failed {
    return Intl.message(
      'Could not save this setup. Try again.',
      name: 'Calculator_setup_save_failed',
      desc: '',
      args: [],
    );
  }

  /// `Save a calculator setup to reopen it here.`
  String get Calculator_no_saved_setups {
    return Intl.message(
      'Save a calculator setup to reopen it here.',
      name: 'Calculator_no_saved_setups',
      desc: '',
      args: [],
    );
  }

  /// `Could not load saved setups.`
  String get Calculator_setups_load_failed {
    return Intl.message(
      'Could not load saved setups.',
      name: 'Calculator_setups_load_failed',
      desc: '',
      args: [],
    );
  }

  /// `Some saved setups could not be opened.`
  String get Calculator_some_setups_unreadable {
    return Intl.message(
      'Some saved setups could not be opened.',
      name: 'Calculator_some_setups_unreadable',
      desc: '',
      args: [],
    );
  }

  /// `Result summary`
  String get Calculator_result_summary {
    return Intl.message(
      'Result summary',
      name: 'Calculator_result_summary',
      desc: '',
      args: [],
    );
  }

  /// `Detailed results`
  String get Calculator_result_details {
    return Intl.message(
      'Detailed results',
      name: 'Calculator_result_details',
      desc: '',
      args: [],
    );
  }

  /// `Extensional stiffness`
  String get Calculator_plate_extension_stiffness {
    return Intl.message(
      'Extensional stiffness',
      name: 'Calculator_plate_extension_stiffness',
      desc: '',
      args: [],
    );
  }

  /// `Bending stiffness`
  String get Calculator_plate_bending_stiffness {
    return Intl.message(
      'Bending stiffness',
      name: 'Calculator_plate_bending_stiffness',
      desc: '',
      args: [],
    );
  }

  /// `Effective in-plane moduli`
  String get Calculator_effective_in_plane_moduli {
    return Intl.message(
      'Effective in-plane moduli',
      name: 'Calculator_effective_in_plane_moduli',
      desc: '',
      args: [],
    );
  }

  /// `Calculator units`
  String get Calculator_units {
    return Intl.message(
      'Calculator units',
      name: 'Calculator_units',
      desc: '',
      args: [],
    );
  }

  /// `Inputs, results and exports use these units. Values you have already typed are not converted.`
  String get Calculator_units_explanation {
    return Intl.message(
      'Inputs, results and exports use these units. Values you have already typed are not converted.',
      name: 'Calculator_units_explanation',
      desc: '',
      args: [],
    );
  }

  /// `SI`
  String get Calculator_si_name {
    return Intl.message('SI', name: 'Calculator_si_name', desc: '', args: []);
  }

  /// `US customary`
  String get Calculator_us_name {
    return Intl.message(
      'US customary',
      name: 'Calculator_us_name',
      desc: '',
      args: [],
    );
  }

  /// `Moduli {modulus} · stress {stress} · length {length} · loads {loads}`
  String Calculator_unit_details(
    Object modulus,
    Object stress,
    Object length,
    Object loads,
  ) {
    return Intl.message(
      'Moduli $modulus · stress $stress · length $length · loads $loads',
      name: 'Calculator_unit_details',
      desc: '',
      args: [modulus, stress, length, loads],
    );
  }

  /// `Must be greater than zero`
  String get Calculator_positive_number {
    return Intl.message(
      'Must be greater than zero',
      name: 'Calculator_positive_number',
      desc: '',
      args: [],
    );
  }

  /// `Must be between -1 and 0.5`
  String get Calculator_poisson_range {
    return Intl.message(
      'Must be between -1 and 0.5',
      name: 'Calculator_poisson_range',
      desc: '',
      args: [],
    );
  }

  /// `Must be between 0 and 1`
  String get Calculator_volume_range {
    return Intl.message(
      'Must be between 0 and 1',
      name: 'Calculator_volume_range',
      desc: '',
      args: [],
    );
  }

  /// `Too large for {unit}; check units`
  String Calculator_modulus_too_large(Object unit) {
    return Intl.message(
      'Too large for $unit; check units',
      name: 'Calculator_modulus_too_large',
      desc: '',
      args: [unit],
    );
  }

  /// `Wrong layup sequence`
  String get Calculator_wrong_layup {
    return Intl.message(
      'Wrong layup sequence',
      name: 'Calculator_wrong_layup',
      desc: '',
      args: [],
    );
  }

  /// `Too many layers`
  String get Calculator_too_many_layers {
    return Intl.message(
      'Too many layers',
      name: 'Calculator_too_many_layers',
      desc: '',
      args: [],
    );
  }

  /// `Clear layup sequence`
  String get Calculator_clear_layup {
    return Intl.message(
      'Clear layup sequence',
      name: 'Calculator_clear_layup',
      desc: '',
      args: [],
    );
  }

  /// `{count, plural, one{1 ply} other{{count} plies}}`
  String Calculator_ply_count(int count) {
    return Intl.plural(
      count,
      one: '1 ply',
      other: '$count plies',
      name: 'Calculator_ply_count',
      desc: '',
      args: [count],
    );
  }

  /// `Total thickness: {value} {unit}`
  String Calculator_total_thickness(Object value, Object unit) {
    return Intl.message(
      'Total thickness: $value $unit',
      name: 'Calculator_total_thickness',
      desc: '',
      args: [value, unit],
    );
  }

  /// `Angles: {angles}`
  String Calculator_expanded_angles(Object angles) {
    return Intl.message(
      'Angles: $angles',
      name: 'Calculator_expanded_angles',
      desc: '',
      args: [angles],
    );
  }

  /// `+{count} more`
  String Calculator_more_plies(int count) {
    return Intl.message(
      '+$count more',
      name: 'Calculator_more_plies',
      desc: '',
      args: [count],
    );
  }

  /// `Could not calculate these results. Check the material constants, loads and thickness.`
  String get Calculator_calculation_failed {
    return Intl.message(
      'Could not calculate these results. Check the material constants, loads and thickness.',
      name: 'Calculator_calculation_failed',
      desc: '',
      args: [],
    );
  }

  /// `Tap a point or hover to inspect ply values`
  String get Calculator_chart_inspection_hint {
    return Intl.message(
      'Tap a point or hover to inspect ply values',
      name: 'Calculator_chart_inspection_hint',
      desc: '',
      args: [],
    );
  }

  /// `Depth: {value} {unit}`
  String Calculator_chart_depth(Object value, Object unit) {
    return Intl.message(
      'Depth: $value $unit',
      name: 'Calculator_chart_depth',
      desc: '',
      args: [value, unit],
    );
  }

  /// `Ply {ply} · {surface}`
  String Calculator_chart_ply_surface(Object ply, Object surface) {
    return Intl.message(
      'Ply $ply · $surface',
      name: 'Calculator_chart_ply_surface',
      desc: '',
      args: [ply, surface],
    );
  }

  /// `Bottom`
  String get Calculator_surface_bottom {
    return Intl.message(
      'Bottom',
      name: 'Calculator_surface_bottom',
      desc: '',
      args: [],
    );
  }

  /// `Top`
  String get Calculator_surface_top {
    return Intl.message(
      'Top',
      name: 'Calculator_surface_top',
      desc: '',
      args: [],
    );
  }

  /// `Replace saved material?`
  String get Calculator_replace_material_title {
    return Intl.message(
      'Replace saved material?',
      name: 'Calculator_replace_material_title',
      desc: '',
      args: [],
    );
  }

  /// `A saved material named "{name}" already exists. Replace its saved values or choose another name.`
  String Calculator_replace_material_message(Object name) {
    return Intl.message(
      'A saved material named "$name" already exists. Replace its saved values or choose another name.',
      name: 'Calculator_replace_material_message',
      desc: '',
      args: [name],
    );
  }

  /// `Replace`
  String get Calculator_replace_material {
    return Intl.message(
      'Replace',
      name: 'Calculator_replace_material',
      desc: '',
      args: [],
    );
  }

  /// `Choose another name`
  String get Calculator_choose_another_name {
    return Intl.message(
      'Choose another name',
      name: 'Calculator_choose_another_name',
      desc: '',
      args: [],
    );
  }

  /// `Could not delete this material. Please try again.`
  String get Calculator_material_delete_failed {
    return Intl.message(
      'Could not delete this material. Please try again.',
      name: 'Calculator_material_delete_failed',
      desc: '',
      args: [],
    );
  }

  /// `Material details`
  String get Calculator_material_details {
    return Intl.message(
      'Material details',
      name: 'Calculator_material_details',
      desc: '',
      args: [],
    );
  }

  /// `Material type`
  String get Calculator_material_type {
    return Intl.message(
      'Material type',
      name: 'Calculator_material_type',
      desc: '',
      args: [],
    );
  }

  /// `Unidirectional lamina`
  String get Calculator_material_kind_lamina {
    return Intl.message(
      'Unidirectional lamina',
      name: 'Calculator_material_kind_lamina',
      desc: '',
      args: [],
    );
  }

  /// `Fiber`
  String get Calculator_material_kind_fiber {
    return Intl.message(
      'Fiber',
      name: 'Calculator_material_kind_fiber',
      desc: '',
      args: [],
    );
  }

  /// `Matrix`
  String get Calculator_material_kind_matrix {
    return Intl.message(
      'Matrix',
      name: 'Calculator_material_kind_matrix',
      desc: '',
      args: [],
    );
  }

  /// `Source`
  String get Calculator_material_source {
    return Intl.message(
      'Source',
      name: 'Calculator_material_source',
      desc: '',
      args: [],
    );
  }

  /// `Elastic properties`
  String get Calculator_material_elastic_properties {
    return Intl.message(
      'Elastic properties',
      name: 'Calculator_material_elastic_properties',
      desc: '',
      args: [],
    );
  }

  /// `Thermal expansion`
  String get Calculator_material_thermal_properties {
    return Intl.message(
      'Thermal expansion',
      name: 'Calculator_material_thermal_properties',
      desc: '',
      args: [],
    );
  }

  /// `Strengths`
  String get Calculator_material_strengths {
    return Intl.message(
      'Strengths',
      name: 'Calculator_material_strengths',
      desc: '',
      args: [],
    );
  }

  /// `Not provided`
  String get Calculator_material_not_provided {
    return Intl.message(
      'Not provided',
      name: 'Calculator_material_not_provided',
      desc: '',
      args: [],
    );
  }

  /// `Missing elastic values keep the current inputs. Missing thermal or strength groups also keep the current inputs.`
  String get Calculator_material_missing_note {
    return Intl.message(
      'Missing elastic values keep the current inputs. Missing thermal or strength groups also keep the current inputs.',
      name: 'Calculator_material_missing_note',
      desc: '',
      args: [],
    );
  }

  /// `Strengths are applied together only when all five values are provided.`
  String get Calculator_material_strengths_note {
    return Intl.message(
      'Strengths are applied together only when all five values are provided.',
      name: 'Calculator_material_strengths_note',
      desc: '',
      args: [],
    );
  }

  /// `Thermal values need α11 (α for isotropic materials). For laminae and fibers, missing α22 uses α11 and shear CTE is set to zero.`
  String get Calculator_material_thermal_note {
    return Intl.message(
      'Thermal values need α11 (α for isotropic materials). For laminae and fibers, missing α22 uses α11 and shear CTE is set to zero.',
      name: 'Calculator_material_thermal_note',
      desc: '',
      args: [],
    );
  }

  /// `Apply material`
  String get Calculator_apply_material {
    return Intl.message(
      'Apply material',
      name: 'Calculator_apply_material',
      desc: '',
      args: [],
    );
  }

  /// `Export my materials (JSON)`
  String get Calculator_export_materials {
    return Intl.message(
      'Export my materials (JSON)',
      name: 'Calculator_export_materials',
      desc: '',
      args: [],
    );
  }

  /// `Exports all saved materials in SI units, including materials outside the current search.`
  String get Calculator_export_materials_help {
    return Intl.message(
      'Exports all saved materials in SI units, including materials outside the current search.',
      name: 'Calculator_export_materials_help',
      desc: '',
      args: [],
    );
  }

  /// `Could not export saved materials. Please try again.`
  String get Calculator_material_export_failed {
    return Intl.message(
      'Could not export saved materials. Please try again.',
      name: 'Calculator_material_export_failed',
      desc: '',
      args: [],
    );
  }

  /// `Save a custom material to enable JSON export.`
  String get Calculator_material_export_empty {
    return Intl.message(
      'Save a custom material to enable JSON export.',
      name: 'Calculator_material_export_empty',
      desc: '',
      args: [],
    );
  }

  /// `Criterion`
  String get Calculator_failure_criterion {
    return Intl.message(
      'Criterion',
      name: 'Calculator_failure_criterion',
      desc: '',
      args: [],
    );
  }

  /// `All criteria`
  String get Calculator_all_failure_criteria {
    return Intl.message(
      'All criteria',
      name: 'Calculator_all_failure_criteria',
      desc: '',
      args: [],
    );
  }

  /// `Failing surfaces only`
  String get Calculator_failed_surfaces_only {
    return Intl.message(
      'Failing surfaces only',
      name: 'Calculator_failed_surfaces_only',
      desc: '',
      args: [],
    );
  }

  /// `No failing surfaces match this criterion.`
  String get Calculator_no_failed_surfaces {
    return Intl.message(
      'No failing surfaces match this criterion.',
      name: 'Calculator_no_failed_surfaces',
      desc: '',
      args: [],
    );
  }

  /// `{shown} of {total} surfaces shown. Exports include all surfaces.`
  String Calculator_failure_filter_summary(Object shown, Object total) {
    return Intl.message(
      '$shown of $total surfaces shown. Exports include all surfaces.',
      name: 'Calculator_failure_filter_summary',
      desc: '',
      args: [shown, total],
    );
  }

  /// `Exports always include every surface and criterion.`
  String get Calculator_failure_exports_all {
    return Intl.message(
      'Exports always include every surface and criterion.',
      name: 'Calculator_failure_exports_all',
      desc: '',
      args: [],
    );
  }

  /// `No failure results are available.`
  String get Calculator_no_failure_results {
    return Intl.message(
      'No failure results are available.',
      name: 'Calculator_no_failure_results',
      desc: '',
      args: [],
    );
  }

  /// `Saved runs`
  String get Calculator_saved_failure_runs {
    return Intl.message(
      'Saved runs',
      name: 'Calculator_saved_failure_runs',
      desc: '',
      args: [],
    );
  }

  /// `Run a failure analysis and save its results to start a collection.`
  String get Calculator_no_saved_failure_runs {
    return Intl.message(
      'Run a failure analysis and save its results to start a collection.',
      name: 'Calculator_no_saved_failure_runs',
      desc: '',
      args: [],
    );
  }

  /// `Could not load saved runs.`
  String get Calculator_failure_runs_load_failed {
    return Intl.message(
      'Could not load saved runs.',
      name: 'Calculator_failure_runs_load_failed',
      desc: '',
      args: [],
    );
  }

  /// `Retry`
  String get Calculator_retry_failure_runs {
    return Intl.message(
      'Retry',
      name: 'Calculator_retry_failure_runs',
      desc: '',
      args: [],
    );
  }

  /// `Some saved runs could not be opened.`
  String get Calculator_some_failure_runs_unreadable {
    return Intl.message(
      'Some saved runs could not be opened.',
      name: 'Calculator_some_failure_runs_unreadable',
      desc: '',
      args: [],
    );
  }

  /// `Duplicate run`
  String get Calculator_duplicate_failure_run {
    return Intl.message(
      'Duplicate run',
      name: 'Calculator_duplicate_failure_run',
      desc: '',
      args: [],
    );
  }

  /// `{name} copy`
  String Calculator_failure_run_copy_name(Object name) {
    return Intl.message(
      '$name copy',
      name: 'Calculator_failure_run_copy_name',
      desc: '',
      args: [name],
    );
  }

  /// `Select {name} for comparison`
  String Calculator_select_failure_run(Object name) {
    return Intl.message(
      'Select $name for comparison',
      name: 'Calculator_select_failure_run',
      desc: '',
      args: [name],
    );
  }

  /// `Compare runs`
  String get Calculator_compare_failure_runs {
    return Intl.message(
      'Compare runs',
      name: 'Calculator_compare_failure_runs',
      desc: '',
      args: [],
    );
  }

  /// `Select two runs to compare`
  String get Calculator_select_two_failure_runs {
    return Intl.message(
      'Select two runs to compare',
      name: 'Calculator_select_two_failure_runs',
      desc: '',
      args: [],
    );
  }

  /// `Solver v{version}`
  String Calculator_failure_solver_version(Object version) {
    return Intl.message(
      'Solver v$version',
      name: 'Calculator_failure_solver_version',
      desc: '',
      args: [version],
    );
  }

  /// `This run used a different solver version. Calculating again uses the current version.`
  String get Calculator_failure_solver_changed {
    return Intl.message(
      'This run used a different solver version. Calculating again uses the current version.',
      name: 'Calculator_failure_solver_changed',
      desc: '',
      args: [],
    );
  }

  /// `Applied loads differ between these runs.`
  String get Calculator_failure_runs_different_loads {
    return Intl.message(
      'Applied loads differ between these runs.',
      name: 'Calculator_failure_runs_different_loads',
      desc: '',
      args: [],
    );
  }

  /// `Save run`
  String get Calculator_save_failure_run {
    return Intl.message(
      'Save run',
      name: 'Calculator_save_failure_run',
      desc: '',
      args: [],
    );
  }

  /// `Run name`
  String get Calculator_failure_run_name {
    return Intl.message(
      'Run name',
      name: 'Calculator_failure_run_name',
      desc: '',
      args: [],
    );
  }

  /// `Enter a name for this run.`
  String get Calculator_failure_run_name_required {
    return Intl.message(
      'Enter a name for this run.',
      name: 'Calculator_failure_run_name_required',
      desc: '',
      args: [],
    );
  }

  /// `Run saved on this device.`
  String get Calculator_failure_run_saved {
    return Intl.message(
      'Run saved on this device.',
      name: 'Calculator_failure_run_saved',
      desc: '',
      args: [],
    );
  }

  /// `Could not save this run. Try again.`
  String get Calculator_failure_run_save_failed {
    return Intl.message(
      'Could not save this run. Try again.',
      name: 'Calculator_failure_run_save_failed',
      desc: '',
      args: [],
    );
  }

  /// `Library`
  String get Calculator_library {
    return Intl.message(
      'Library',
      name: 'Calculator_library',
      desc: '',
      args: [],
    );
  }

  /// `{kind} library`
  String Calculator_material_library_title(Object kind) {
    return Intl.message(
      '$kind library',
      name: 'Calculator_material_library_title',
      desc: '',
      args: [kind],
    );
  }

  /// `Values fill in as {units}. Typical published data for preliminary design; check your supplier data sheets.`
  String Calculator_material_library_help(Object units) {
    return Intl.message(
      'Values fill in as $units. Typical published data for preliminary design; check your supplier data sheets.',
      name: 'Calculator_material_library_help',
      desc: '',
      args: [units],
    );
  }

  /// `Search materials`
  String get Calculator_search_materials {
    return Intl.message(
      'Search materials',
      name: 'Calculator_search_materials',
      desc: '',
      args: [],
    );
  }

  /// `Save current inputs as a material`
  String get Calculator_save_current_material {
    return Intl.message(
      'Save current inputs as a material',
      name: 'Calculator_save_current_material',
      desc: '',
      args: [],
    );
  }

  /// `My materials`
  String get Calculator_my_materials {
    return Intl.message(
      'My materials',
      name: 'Calculator_my_materials',
      desc: '',
      args: [],
    );
  }

  /// `Built-in`
  String get Calculator_built_in_materials {
    return Intl.message(
      'Built-in',
      name: 'Calculator_built_in_materials',
      desc: '',
      args: [],
    );
  }

  /// `No materials match your search.`
  String get Calculator_no_material_matches {
    return Intl.message(
      'No materials match your search.',
      name: 'Calculator_no_material_matches',
      desc: '',
      args: [],
    );
  }

  /// `Delete {name}`
  String Calculator_delete_material_tooltip(Object name) {
    return Intl.message(
      'Delete $name',
      name: 'Calculator_delete_material_tooltip',
      desc: '',
      args: [name],
    );
  }

  /// `Delete material?`
  String get Calculator_delete_material_title {
    return Intl.message(
      'Delete material?',
      name: 'Calculator_delete_material_title',
      desc: '',
      args: [],
    );
  }

  /// `"{name}" will be removed from your library.`
  String Calculator_delete_material_message(Object name) {
    return Intl.message(
      '"$name" will be removed from your library.',
      name: 'Calculator_delete_material_message',
      desc: '',
      args: [name],
    );
  }

  /// `Save material`
  String get Calculator_save_material_title {
    return Intl.message(
      'Save material',
      name: 'Calculator_save_material_title',
      desc: '',
      args: [],
    );
  }

  /// `Material name`
  String get Calculator_material_name {
    return Intl.message(
      'Material name',
      name: 'Calculator_material_name',
      desc: '',
      args: [],
    );
  }

  /// `Enter the elastic constants before saving.`
  String get Calculator_material_elastic_required {
    return Intl.message(
      'Enter the elastic constants before saving.',
      name: 'Calculator_material_elastic_required',
      desc: '',
      args: [],
    );
  }

  /// `Saved "{name}" to your library.`
  String Calculator_material_saved(Object name) {
    return Intl.message(
      'Saved "$name" to your library.',
      name: 'Calculator_material_saved',
      desc: '',
      args: [name],
    );
  }

  /// `Could not save this material. Check its values and try again.`
  String get Calculator_material_save_failed {
    return Intl.message(
      'Could not save this material. Check its values and try again.',
      name: 'Calculator_material_save_failed',
      desc: '',
      args: [],
    );
  }

  /// `Order`
  String get Calculator_material_order {
    return Intl.message(
      'Order',
      name: 'Calculator_material_order',
      desc: '',
      args: [],
    );
  }

  /// `Original order`
  String get Calculator_material_original_order {
    return Intl.message(
      'Original order',
      name: 'Calculator_material_original_order',
      desc: '',
      args: [],
    );
  }

  /// `Name (A–Z)`
  String get Calculator_material_alphabetical_order {
    return Intl.message(
      'Name (A–Z)',
      name: 'Calculator_material_alphabetical_order',
      desc: '',
      args: [],
    );
  }

  /// `View in table`
  String get Calculator_view_in_table {
    return Intl.message(
      'View in table',
      name: 'Calculator_view_in_table',
      desc: '',
      args: [],
    );
  }

  /// `Selected surface: ply {ply}, {surface}`
  String Calculator_focused_surface(int ply, String surface) {
    return Intl.message(
      'Selected surface: ply $ply, $surface',
      name: 'Calculator_focused_surface',
      desc: '',
      args: [ply, surface],
    );
  }

  /// `Jump to latest`
  String get Chat_jump_to_latest {
    return Intl.message(
      'Jump to latest',
      name: 'Chat_jump_to_latest',
      desc: '',
      args: [],
    );
  }

  /// `Preview {name}`
  String Chat_preview_image(Object name) {
    return Intl.message(
      'Preview $name',
      name: 'Chat_preview_image',
      desc: '',
      args: [name],
    );
  }

  /// `Image preview`
  String get Chat_image_preview {
    return Intl.message(
      'Image preview',
      name: 'Chat_image_preview',
      desc: '',
      args: [],
    );
  }

  /// `Image preview is unavailable.`
  String get Chat_image_preview_unavailable {
    return Intl.message(
      'Image preview is unavailable.',
      name: 'Chat_image_preview_unavailable',
      desc: '',
      args: [],
    );
  }

  /// `Close image preview`
  String get Chat_close_image_preview {
    return Intl.message(
      'Close image preview',
      name: 'Chat_close_image_preview',
      desc: '',
      args: [],
    );
  }

  /// `Upload failed`
  String get Chat_upload_failed {
    return Intl.message(
      'Upload failed',
      name: 'Chat_upload_failed',
      desc: '',
      args: [],
    );
  }

  /// `{count} failed`
  String Chat_failed_upload_count(Object count) {
    return Intl.message(
      '$count failed',
      name: 'Chat_failed_upload_count',
      desc: '',
      args: [count],
    );
  }

  /// `Retry upload for {name}`
  String Chat_retry_upload(Object name) {
    return Intl.message(
      'Retry upload for $name',
      name: 'Chat_retry_upload',
      desc: '',
      args: [name],
    );
  }

  /// `Remove {name}`
  String Chat_remove_attachment(Object name) {
    return Intl.message(
      'Remove $name',
      name: 'Chat_remove_attachment',
      desc: '',
      args: [name],
    );
  }

  /// `Chat`
  String get Chat_title {
    return Intl.message('Chat', name: 'Chat_title', desc: '', args: []);
  }

  /// `Cancel`
  String get Chat_cancel {
    return Intl.message('Cancel', name: 'Chat_cancel', desc: '', args: []);
  }

  /// `Save`
  String get Chat_save {
    return Intl.message('Save', name: 'Chat_save', desc: '', args: []);
  }

  /// `Delete`
  String get Chat_delete {
    return Intl.message('Delete', name: 'Chat_delete', desc: '', args: []);
  }

  /// `Clear`
  String get Chat_clear {
    return Intl.message('Clear', name: 'Chat_clear', desc: '', args: []);
  }

  /// `Clear search`
  String get Chat_clear_search {
    return Intl.message(
      'Clear search',
      name: 'Chat_clear_search',
      desc: '',
      args: [],
    );
  }

  /// `Sign In`
  String get Chat_sign_in {
    return Intl.message('Sign In', name: 'Chat_sign_in', desc: '', args: []);
  }

  /// `Composite Calculators`
  String get Chat_composite_calculators {
    return Intl.message(
      'Composite Calculators',
      name: 'Chat_composite_calculators',
      desc: '',
      args: [],
    );
  }

  /// `Account & settings`
  String get Chat_account_settings {
    return Intl.message(
      'Account & settings',
      name: 'Chat_account_settings',
      desc: '',
      args: [],
    );
  }

  /// `Composite expert`
  String get Chat_composite_expert {
    return Intl.message(
      'Composite expert',
      name: 'Chat_composite_expert',
      desc: '',
      args: [],
    );
  }

  /// `Export conversation`
  String get Chat_export_conversation {
    return Intl.message(
      'Export conversation',
      name: 'Chat_export_conversation',
      desc: '',
      args: [],
    );
  }

  /// `Share as Markdown`
  String get Chat_share_markdown {
    return Intl.message(
      'Share as Markdown',
      name: 'Chat_share_markdown',
      desc: '',
      args: [],
    );
  }

  /// `Share as PDF`
  String get Chat_share_pdf {
    return Intl.message(
      'Share as PDF',
      name: 'Chat_share_pdf',
      desc: '',
      args: [],
    );
  }

  /// `Could not export this conversation.`
  String get Chat_export_failed {
    return Intl.message(
      'Could not export this conversation.',
      name: 'Chat_export_failed',
      desc: '',
      args: [],
    );
  }

  /// `Ask about composites engineering…`
  String get Chat_composer_hint {
    return Intl.message(
      'Ask about composites engineering…',
      name: 'Chat_composer_hint',
      desc: '',
      args: [],
    );
  }

  /// `Ask anything…`
  String get Chat_composer_compact_hint {
    return Intl.message(
      'Ask anything…',
      name: 'Chat_composer_compact_hint',
      desc: '',
      args: [],
    );
  }

  /// `Voice input is unavailable. Please check microphone permissions.`
  String get Chat_voice_unavailable {
    return Intl.message(
      'Voice input is unavailable. Please check microphone permissions.',
      name: 'Chat_voice_unavailable',
      desc: '',
      args: [],
    );
  }

  /// `Stop generating`
  String get Chat_stop_generating {
    return Intl.message(
      'Stop generating',
      name: 'Chat_stop_generating',
      desc: '',
      args: [],
    );
  }

  /// `Generating response. Stop generating`
  String get Chat_generating_response_stop {
    return Intl.message(
      'Generating response. Stop generating',
      name: 'Chat_generating_response_stop',
      desc: '',
      args: [],
    );
  }

  /// `Stop voice input`
  String get Chat_stop_voice_input {
    return Intl.message(
      'Stop voice input',
      name: 'Chat_stop_voice_input',
      desc: '',
      args: [],
    );
  }

  /// `Send message`
  String get Chat_send_message {
    return Intl.message(
      'Send message',
      name: 'Chat_send_message',
      desc: '',
      args: [],
    );
  }

  /// `Start voice input`
  String get Chat_start_voice_input {
    return Intl.message(
      'Start voice input',
      name: 'Chat_start_voice_input',
      desc: '',
      args: [],
    );
  }

  /// `Add attachment`
  String get Chat_add_attachment {
    return Intl.message(
      'Add attachment',
      name: 'Chat_add_attachment',
      desc: '',
      args: [],
    );
  }

  /// `Select model`
  String get Chat_select_model {
    return Intl.message(
      'Select model',
      name: 'Chat_select_model',
      desc: '',
      args: [],
    );
  }

  /// `Models`
  String get Chat_models {
    return Intl.message('Models', name: 'Chat_models', desc: '', args: []);
  }

  /// `Photo Library`
  String get Chat_photo_library {
    return Intl.message(
      'Photo Library',
      name: 'Chat_photo_library',
      desc: '',
      args: [],
    );
  }

  /// `Camera`
  String get Chat_camera {
    return Intl.message('Camera', name: 'Chat_camera', desc: '', args: []);
  }

  /// `Files`
  String get Chat_files {
    return Intl.message('Files', name: 'Chat_files', desc: '', args: []);
  }

  /// `Knowledge`
  String get Chat_knowledge {
    return Intl.message(
      'Knowledge',
      name: 'Chat_knowledge',
      desc: '',
      args: [],
    );
  }

  /// `Attach RAG sources`
  String get Chat_attach_knowledge_sources {
    return Intl.message(
      'Attach RAG sources',
      name: 'Chat_attach_knowledge_sources',
      desc: '',
      args: [],
    );
  }

  /// `Refresh knowledge`
  String get Chat_refresh_knowledge {
    return Intl.message(
      'Refresh knowledge',
      name: 'Chat_refresh_knowledge',
      desc: '',
      args: [],
    );
  }

  /// `Search knowledge`
  String get Chat_search_knowledge {
    return Intl.message(
      'Search knowledge',
      name: 'Chat_search_knowledge',
      desc: '',
      args: [],
    );
  }

  /// `No knowledge sources found`
  String get Chat_no_knowledge_sources {
    return Intl.message(
      'No knowledge sources found',
      name: 'Chat_no_knowledge_sources',
      desc: '',
      args: [],
    );
  }

  /// `{count} files`
  String Chat_file_count(int count) {
    return Intl.message(
      '$count files',
      name: 'Chat_file_count',
      desc: '',
      args: [count],
    );
  }

  /// `Processing failed: {error}`
  String Chat_processing_failed_detail(String error) {
    return Intl.message(
      'Processing failed: $error',
      name: 'Chat_processing_failed_detail',
      desc: '',
      args: [error],
    );
  }

  /// `Processing failed`
  String get Chat_processing_failed {
    return Intl.message(
      'Processing failed',
      name: 'Chat_processing_failed',
      desc: '',
      args: [],
    );
  }

  /// `Processing document…`
  String get Chat_processing_document {
    return Intl.message(
      'Processing document…',
      name: 'Chat_processing_document',
      desc: '',
      args: [],
    );
  }

  /// `Read {name}`
  String Chat_read_file(String name) {
    return Intl.message(
      'Read $name',
      name: 'Chat_read_file',
      desc: '',
      args: [name],
    );
  }

  /// `{count, plural, one{{count} attachment} other{{count} attachments}}`
  String Chat_attachment_count(int count) {
    return Intl.plural(
      count,
      one: '$count attachment',
      other: '$count attachments',
      name: 'Chat_attachment_count',
      desc: '',
      args: [count],
    );
  }

  /// `Sign in to access chat, or use the composite calculators without signing in.`
  String get Chat_sign_in_description {
    return Intl.message(
      'Sign in to access chat, or use the composite calculators without signing in.',
      name: 'Chat_sign_in_description',
      desc: '',
      args: [],
    );
  }

  /// `Sign In to Chat`
  String get Chat_sign_in_to_chat {
    return Intl.message(
      'Sign In to Chat',
      name: 'Chat_sign_in_to_chat',
      desc: '',
      args: [],
    );
  }

  /// `All calculators`
  String get Chat_open_calculators {
    return Intl.message(
      'All calculators',
      name: 'Chat_open_calculators',
      desc: '',
      args: [],
    );
  }

  /// `Share chat`
  String get Chat_share_chat {
    return Intl.message(
      'Share chat',
      name: 'Chat_share_chat',
      desc: '',
      args: [],
    );
  }

  /// `Messages you send after creating your link won’t be shared. Anyone with the URL can view this chat.`
  String get Chat_share_chat_description {
    return Intl.message(
      'Messages you send after creating your link won’t be shared. Anyone with the URL can view this chat.',
      name: 'Chat_share_chat_description',
      desc: '',
      args: [],
    );
  }

  /// `Copy link`
  String get Chat_copy_link {
    return Intl.message(
      'Copy link',
      name: 'Chat_copy_link',
      desc: '',
      args: [],
    );
  }

  /// `Link copied to clipboard`
  String get Chat_link_copied {
    return Intl.message(
      'Link copied to clipboard',
      name: 'Chat_link_copied',
      desc: '',
      args: [],
    );
  }

  /// `Rename chat`
  String get Chat_rename_chat {
    return Intl.message(
      'Rename chat',
      name: 'Chat_rename_chat',
      desc: '',
      args: [],
    );
  }

  /// `Title`
  String get Chat_chat_title {
    return Intl.message('Title', name: 'Chat_chat_title', desc: '', args: []);
  }

  /// `Delete chat?`
  String get Chat_delete_chat_title {
    return Intl.message(
      'Delete chat?',
      name: 'Chat_delete_chat_title',
      desc: '',
      args: [],
    );
  }

  /// `Delete “{name}”? This cannot be undone.`
  String Chat_delete_chat_message(String name) {
    return Intl.message(
      'Delete “$name”? This cannot be undone.',
      name: 'Chat_delete_chat_message',
      desc: '',
      args: [name],
    );
  }

  /// `Delete this chat? This cannot be undone.`
  String get Chat_delete_untitled_chat_message {
    return Intl.message(
      'Delete this chat? This cannot be undone.',
      name: 'Chat_delete_untitled_chat_message',
      desc: '',
      args: [],
    );
  }

  /// `Move to folder`
  String get Chat_move_to_folder {
    return Intl.message(
      'Move to folder',
      name: 'Chat_move_to_folder',
      desc: '',
      args: [],
    );
  }

  /// `New folder`
  String get Chat_new_folder {
    return Intl.message(
      'New folder',
      name: 'Chat_new_folder',
      desc: '',
      args: [],
    );
  }

  /// `Folder name`
  String get Chat_folder_name {
    return Intl.message(
      'Folder name',
      name: 'Chat_folder_name',
      desc: '',
      args: [],
    );
  }

  /// `Remove from folder`
  String get Chat_remove_from_folder {
    return Intl.message(
      'Remove from folder',
      name: 'Chat_remove_from_folder',
      desc: '',
      args: [],
    );
  }

  /// `No folders yet`
  String get Chat_no_folders {
    return Intl.message(
      'No folders yet',
      name: 'Chat_no_folders',
      desc: '',
      args: [],
    );
  }

  /// `Untitled chat`
  String get Chat_untitled_chat {
    return Intl.message(
      'Untitled chat',
      name: 'Chat_untitled_chat',
      desc: '',
      args: [],
    );
  }

  /// `Chat options`
  String get Chat_chat_options {
    return Intl.message(
      'Chat options',
      name: 'Chat_chat_options',
      desc: '',
      args: [],
    );
  }

  /// `Pin`
  String get Chat_pin {
    return Intl.message('Pin', name: 'Chat_pin', desc: '', args: []);
  }

  /// `Unpin`
  String get Chat_unpin {
    return Intl.message('Unpin', name: 'Chat_unpin', desc: '', args: []);
  }

  /// `Rename`
  String get Chat_rename {
    return Intl.message('Rename', name: 'Chat_rename', desc: '', args: []);
  }

  /// `Share`
  String get Chat_share {
    return Intl.message('Share', name: 'Chat_share', desc: '', args: []);
  }

  /// `Archive`
  String get Chat_archive {
    return Intl.message('Archive', name: 'Chat_archive', desc: '', args: []);
  }

  /// `No chats found`
  String get Chat_no_chats_found {
    return Intl.message(
      'No chats found',
      name: 'Chat_no_chats_found',
      desc: '',
      args: [],
    );
  }

  /// `No matching chats`
  String get Chat_no_matching_chats {
    return Intl.message(
      'No matching chats',
      name: 'Chat_no_matching_chats',
      desc: '',
      args: [],
    );
  }

  /// `No chats yet`
  String get Chat_no_chats {
    return Intl.message(
      'No chats yet',
      name: 'Chat_no_chats',
      desc: '',
      args: [],
    );
  }

  /// `Start a new chat to begin a conversation.`
  String get Chat_start_new_chat_help {
    return Intl.message(
      'Start a new chat to begin a conversation.',
      name: 'Chat_start_new_chat_help',
      desc: '',
      args: [],
    );
  }

  /// `Pinned`
  String get Chat_pinned {
    return Intl.message('Pinned', name: 'Chat_pinned', desc: '', args: []);
  }

  /// `Chats`
  String get Chat_chats {
    return Intl.message('Chats', name: 'Chat_chats', desc: '', args: []);
  }

  /// `No chats in folder`
  String get Chat_no_folder_chats {
    return Intl.message(
      'No chats in folder',
      name: 'Chat_no_folder_chats',
      desc: '',
      args: [],
    );
  }

  /// `Titles, labels, folders`
  String get Chat_search_chats {
    return Intl.message(
      'Titles, labels, folders',
      name: 'Chat_search_chats',
      desc: '',
      args: [],
    );
  }

  /// `Search "{query}"`
  String Chat_search_history_title(String query) {
    return Intl.message(
      'Search "$query"',
      name: 'Chat_search_history_title',
      desc: '',
      args: [query],
    );
  }

  /// `Archived`
  String get Chat_archived {
    return Intl.message('Archived', name: 'Chat_archived', desc: '', args: []);
  }

  /// `Drafts`
  String get Chat_history_drafts {
    return Intl.message(
      'Drafts',
      name: 'Chat_history_drafts',
      desc: '',
      args: [],
    );
  }

  /// `Today`
  String get Chat_history_today {
    return Intl.message(
      'Today',
      name: 'Chat_history_today',
      desc: '',
      args: [],
    );
  }

  /// `Yesterday`
  String get Chat_history_yesterday {
    return Intl.message(
      'Yesterday',
      name: 'Chat_history_yesterday',
      desc: '',
      args: [],
    );
  }

  /// `Previous 7 days`
  String get Chat_history_week {
    return Intl.message(
      'Previous 7 days',
      name: 'Chat_history_week',
      desc: '',
      args: [],
    );
  }

  /// `Previous 30 days`
  String get Chat_history_month {
    return Intl.message(
      'Previous 30 days',
      name: 'Chat_history_month',
      desc: '',
      args: [],
    );
  }

  /// `Earlier`
  String get Chat_history_earlier {
    return Intl.message(
      'Earlier',
      name: 'Chat_history_earlier',
      desc: '',
      args: [],
    );
  }

  /// `Search results`
  String get Chat_history_results {
    return Intl.message(
      'Search results',
      name: 'Chat_history_results',
      desc: '',
      args: [],
    );
  }

  /// `Folders`
  String get Chat_history_folders {
    return Intl.message(
      'Folders',
      name: 'Chat_history_folders',
      desc: '',
      args: [],
    );
  }

  /// `Open folder`
  String get Chat_history_open_folder {
    return Intl.message(
      'Open folder',
      name: 'Chat_history_open_folder',
      desc: '',
      args: [],
    );
  }

  /// `Expand`
  String get Chat_history_expand {
    return Intl.message(
      'Expand',
      name: 'Chat_history_expand',
      desc: '',
      args: [],
    );
  }

  /// `Collapse`
  String get Chat_history_collapse {
    return Intl.message(
      'Collapse',
      name: 'Chat_history_collapse',
      desc: '',
      args: [],
    );
  }

  /// `Load more chats`
  String get Chat_history_more {
    return Intl.message(
      'Load more chats',
      name: 'Chat_history_more',
      desc: '',
      args: [],
    );
  }

  /// `No drafts yet`
  String get Chat_history_empty_drafts {
    return Intl.message(
      'No drafts yet',
      name: 'Chat_history_empty_drafts',
      desc: '',
      args: [],
    );
  }

  /// `No archived chats`
  String get Chat_history_empty_archived {
    return Intl.message(
      'No archived chats',
      name: 'Chat_history_empty_archived',
      desc: '',
      args: [],
    );
  }

  /// `Unsent messages in your loaded chats appear here.`
  String get Chat_history_draft_hint {
    return Intl.message(
      'Unsent messages in your loaded chats appear here.',
      name: 'Chat_history_draft_hint',
      desc: '',
      args: [],
    );
  }

  /// `Try another keyword.`
  String get Chat_history_search_hint {
    return Intl.message(
      'Try another keyword.',
      name: 'Chat_history_search_hint',
      desc: '',
      args: [],
    );
  }

  /// `Restore`
  String get Chat_restore {
    return Intl.message('Restore', name: 'Chat_restore', desc: '', args: []);
  }

  /// `New chat`
  String get Chat_new_chat {
    return Intl.message('New chat', name: 'Chat_new_chat', desc: '', args: []);
  }

  /// `Welcome`
  String get Chat_welcome {
    return Intl.message('Welcome', name: 'Chat_welcome', desc: '', args: []);
  }

  /// `Welcome, {name}`
  String Chat_welcome_name(String name) {
    return Intl.message(
      'Welcome, $name',
      name: 'Chat_welcome_name',
      desc: '',
      args: [name],
    );
  }

  /// `Ask about composites`
  String get Chat_engineering_copilot {
    return Intl.message(
      'Ask about composites',
      name: 'Chat_engineering_copilot',
      desc: '',
      args: [],
    );
  }

  /// `What are you working on?`
  String get Chat_working_on {
    return Intl.message(
      'What are you working on?',
      name: 'Chat_working_on',
      desc: '',
      args: [],
    );
  }

  /// `Ask AI to compare materials, layups and failure modes.`
  String get Chat_welcome_description {
    return Intl.message(
      'Ask AI to compare materials, layups and failure modes.',
      name: 'Chat_welcome_description',
      desc: '',
      args: [],
    );
  }

  /// `Suggested questions`
  String get Chat_suggested_questions {
    return Intl.message(
      'Suggested questions',
      name: 'Chat_suggested_questions',
      desc: '',
      args: [],
    );
  }

  /// `Ask: {question}`
  String Chat_ask_question(String question) {
    return Intl.message(
      'Ask: $question',
      name: 'Chat_ask_question',
      desc: '',
      args: [question],
    );
  }

  /// `Copy message`
  String get Chat_copy_message {
    return Intl.message(
      'Copy message',
      name: 'Chat_copy_message',
      desc: '',
      args: [],
    );
  }

  /// `Copied`
  String get Chat_copied {
    return Intl.message('Copied', name: 'Chat_copied', desc: '', args: []);
  }

  /// `Get response`
  String get Chat_get_response {
    return Intl.message(
      'Get response',
      name: 'Chat_get_response',
      desc: '',
      args: [],
    );
  }

  /// `Daily query limit reached`
  String get Chat_quota_query_title {
    return Intl.message(
      'Daily query limit reached',
      name: 'Chat_quota_query_title',
      desc: '',
      args: [],
    );
  }

  /// `Daily token limit reached`
  String get Chat_quota_token_title {
    return Intl.message(
      'Daily token limit reached',
      name: 'Chat_quota_token_title',
      desc: '',
      args: [],
    );
  }

  /// `You can request this response again.`
  String get Chat_quota_can_retry {
    return Intl.message(
      'You can request this response again.',
      name: 'Chat_quota_can_retry',
      desc: '',
      args: [],
    );
  }

  /// `You can request a response again when your allowance resets.`
  String get Chat_quota_wait {
    return Intl.message(
      'You can request a response again when your allowance resets.',
      name: 'Chat_quota_wait',
      desc: '',
      args: [],
    );
  }

  /// `Your allowance resets at {dateTime}.`
  String Chat_quota_reset_at(String dateTime) {
    return Intl.message(
      'Your allowance resets at $dateTime.',
      name: 'Chat_quota_reset_at',
      desc: '',
      args: [dateTime],
    );
  }

  /// `Retry response`
  String get Chat_quota_retry {
    return Intl.message(
      'Retry response',
      name: 'Chat_quota_retry',
      desc: '',
      args: [],
    );
  }

  /// `Regenerate response`
  String get Chat_regenerate_response {
    return Intl.message(
      'Regenerate response',
      name: 'Chat_regenerate_response',
      desc: '',
      args: [],
    );
  }

  /// `Branch in new chat`
  String get Chat_branch_from_here {
    return Intl.message(
      'Branch in new chat',
      name: 'Chat_branch_from_here',
      desc: '',
      args: [],
    );
  }

  /// `Branch of {title}`
  String Chat_branch_title(String title) {
    return Intl.message(
      'Branch of $title',
      name: 'Chat_branch_title',
      desc: '',
      args: [title],
    );
  }

  /// `Previous response`
  String get Chat_previous_response {
    return Intl.message(
      'Previous response',
      name: 'Chat_previous_response',
      desc: '',
      args: [],
    );
  }

  /// `Next response`
  String get Chat_next_response {
    return Intl.message(
      'Next response',
      name: 'Chat_next_response',
      desc: '',
      args: [],
    );
  }

  /// `{position} of {total}`
  String Chat_response_variant(int position, int total) {
    return Intl.message(
      '$position of $total',
      name: 'Chat_response_variant',
      desc: '',
      args: [position, total],
    );
  }

  /// `Changing conversation`
  String get Chat_changing_conversation {
    return Intl.message(
      'Changing conversation',
      name: 'Chat_changing_conversation',
      desc: '',
      args: [],
    );
  }

  /// `Page {page}`
  String Chat_citation_page(String page) {
    return Intl.message(
      'Page $page',
      name: 'Chat_citation_page',
      desc: '',
      args: [page],
    );
  }

  /// `Section {section}`
  String Chat_citation_section(String section) {
    return Intl.message(
      'Section $section',
      name: 'Chat_citation_section',
      desc: '',
      args: [section],
    );
  }

  /// `Table {table}`
  String Chat_citation_table(String table) {
    return Intl.message(
      'Table $table',
      name: 'Chat_citation_table',
      desc: '',
      args: [table],
    );
  }

  /// `Row {row}`
  String Chat_citation_row(String row) {
    return Intl.message(
      'Row $row',
      name: 'Chat_citation_row',
      desc: '',
      args: [row],
    );
  }

  /// `Open passage`
  String get Chat_citation_open_passage {
    return Intl.message(
      'Open passage',
      name: 'Chat_citation_open_passage',
      desc: '',
      args: [],
    );
  }

  /// `Ask about this passage`
  String get Chat_ask_about_passage {
    return Intl.message(
      'Ask about this passage',
      name: 'Chat_ask_about_passage',
      desc: '',
      args: [],
    );
  }

  /// `Quote and reply`
  String get Chat_quote_reply {
    return Intl.message(
      'Quote and reply',
      name: 'Chat_quote_reply',
      desc: '',
      args: [],
    );
  }

  /// `Quote full answer`
  String get Chat_quote_answer {
    return Intl.message(
      'Quote full answer',
      name: 'Chat_quote_answer',
      desc: '',
      args: [],
    );
  }

  /// `Ask AI`
  String get Chat_ask_ai {
    return Intl.message('Ask AI', name: 'Chat_ask_ai', desc: '', args: []);
  }

  /// `Send a follow-up about this answer`
  String get Chat_ask_ai_hint {
    return Intl.message(
      'Send a follow-up about this answer',
      name: 'Chat_ask_ai_hint',
      desc: '',
      args: [],
    );
  }

  /// `Simplify`
  String get Chat_ask_ai_simplify {
    return Intl.message(
      'Simplify',
      name: 'Chat_ask_ai_simplify',
      desc: '',
      args: [],
    );
  }

  /// `Elaborate`
  String get Chat_ask_ai_elaborate {
    return Intl.message(
      'Elaborate',
      name: 'Chat_ask_ai_elaborate',
      desc: '',
      args: [],
    );
  }

  /// `Summarize`
  String get Chat_ask_ai_summarize {
    return Intl.message(
      'Summarize',
      name: 'Chat_ask_ai_summarize',
      desc: '',
      args: [],
    );
  }

  /// `Give examples`
  String get Chat_ask_ai_examples {
    return Intl.message(
      'Give examples',
      name: 'Chat_ask_ai_examples',
      desc: '',
      args: [],
    );
  }

  /// `Translate`
  String get Chat_ask_ai_translate {
    return Intl.message(
      'Translate',
      name: 'Chat_ask_ai_translate',
      desc: '',
      args: [],
    );
  }

  /// `Other language…`
  String get Chat_ask_ai_more_languages {
    return Intl.message(
      'Other language…',
      name: 'Chat_ask_ai_more_languages',
      desc: '',
      args: [],
    );
  }

  /// `Language`
  String get Chat_ask_ai_language {
    return Intl.message(
      'Language',
      name: 'Chat_ask_ai_language',
      desc: '',
      args: [],
    );
  }

  /// `Send`
  String get Chat_ask_ai_send {
    return Intl.message('Send', name: 'Chat_ask_ai_send', desc: '', args: []);
  }

  /// `Explain this answer in simpler terms. Keep the key numbers, units and assumptions.`
  String get Chat_ask_ai_prompt_simplify {
    return Intl.message(
      'Explain this answer in simpler terms. Keep the key numbers, units and assumptions.',
      name: 'Chat_ask_ai_prompt_simplify',
      desc: '',
      args: [],
    );
  }

  /// `Expand on this answer. Walk me through the reasoning, assumptions and any calculations.`
  String get Chat_ask_ai_prompt_elaborate {
    return Intl.message(
      'Expand on this answer. Walk me through the reasoning, assumptions and any calculations.',
      name: 'Chat_ask_ai_prompt_elaborate',
      desc: '',
      args: [],
    );
  }

  /// `Summarize this answer in a few bullet points. Keep the key numbers, units and caveats.`
  String get Chat_ask_ai_prompt_summarize {
    return Intl.message(
      'Summarize this answer in a few bullet points. Keep the key numbers, units and caveats.',
      name: 'Chat_ask_ai_prompt_summarize',
      desc: '',
      args: [],
    );
  }

  /// `Give me practical examples that illustrate this answer.`
  String get Chat_ask_ai_prompt_examples {
    return Intl.message(
      'Give me practical examples that illustrate this answer.',
      name: 'Chat_ask_ai_prompt_examples',
      desc: '',
      args: [],
    );
  }

  /// `Translate this answer into {language}. Preserve technical terms, symbols, numbers and units.`
  String Chat_ask_ai_prompt_translate(String language) {
    return Intl.message(
      'Translate this answer into $language. Preserve technical terms, symbols, numbers and units.',
      name: 'Chat_ask_ai_prompt_translate',
      desc: '',
      args: [language],
    );
  }

  /// `Edit message`
  String get Chat_edit_message {
    return Intl.message(
      'Edit message',
      name: 'Chat_edit_message',
      desc: '',
      args: [],
    );
  }

  /// `Sending creates a new version. You can switch back to the original conversation at any time.`
  String get Chat_edit_explanation {
    return Intl.message(
      'Sending creates a new version. You can switch back to the original conversation at any time.',
      name: 'Chat_edit_explanation',
      desc: '',
      args: [],
    );
  }

  /// `Original attachments`
  String get Chat_edit_attachments {
    return Intl.message(
      'Original attachments',
      name: 'Chat_edit_attachments',
      desc: '',
      args: [],
    );
  }

  /// `Send edit`
  String get Chat_edit_send {
    return Intl.message(
      'Send edit',
      name: 'Chat_edit_send',
      desc: '',
      args: [],
    );
  }

  /// `Previous message version`
  String get Chat_previous_question {
    return Intl.message(
      'Previous message version',
      name: 'Chat_previous_question',
      desc: '',
      args: [],
    );
  }

  /// `Next message version`
  String get Chat_next_question {
    return Intl.message(
      'Next message version',
      name: 'Chat_next_question',
      desc: '',
      args: [],
    );
  }

  /// `Follow-up questions`
  String get Chat_follow_ups {
    return Intl.message(
      'Follow-up questions',
      name: 'Chat_follow_ups',
      desc: '',
      args: [],
    );
  }

  /// `How can I keep delamination from spreading?`
  String get Chat_follow_up_delamination {
    return Intl.message(
      'How can I keep delamination from spreading?',
      name: 'Chat_follow_up_delamination',
      desc: '',
      args: [],
    );
  }

  /// `Which defects could this inspection miss?`
  String get Chat_follow_up_inspection {
    return Intl.message(
      'Which defects could this inspection miss?',
      name: 'Chat_follow_up_inspection',
      desc: '',
      args: [],
    );
  }

  /// `How can I prevent dry spots during infusion?`
  String get Chat_follow_up_infusion {
    return Intl.message(
      'How can I prevent dry spots during infusion?',
      name: 'Chat_follow_up_infusion',
      desc: '',
      args: [],
    );
  }

  /// `How would a different load cycle affect fatigue life?`
  String get Chat_follow_up_fatigue {
    return Intl.message(
      'How would a different load cycle affect fatigue life?',
      name: 'Chat_follow_up_fatigue',
      desc: '',
      args: [],
    );
  }

  /// `How can I assess hidden damage after an impact?`
  String get Chat_follow_up_impact {
    return Intl.message(
      'How can I assess hidden damage after an impact?',
      name: 'Chat_follow_up_impact',
      desc: '',
      args: [],
    );
  }

  /// `Which process changes could reduce voids?`
  String get Chat_follow_up_voids {
    return Intl.message(
      'Which process changes could reduce voids?',
      name: 'Chat_follow_up_voids',
      desc: '',
      args: [],
    );
  }

  /// `How would changing the cure temperature affect the part?`
  String get Chat_follow_up_curing {
    return Intl.message(
      'How would changing the cure temperature affect the part?',
      name: 'Chat_follow_up_curing',
      desc: '',
      args: [],
    );
  }

  /// `Which test would distinguish the likely failure modes?`
  String get Chat_follow_up_failure {
    return Intl.message(
      'Which test would distinguish the likely failure modes?',
      name: 'Chat_follow_up_failure',
      desc: '',
      args: [],
    );
  }

  /// `What would change if I reordered the plies?`
  String get Chat_follow_up_layup {
    return Intl.message(
      'What would change if I reordered the plies?',
      name: 'Chat_follow_up_layup',
      desc: '',
      args: [],
    );
  }

  /// `How could I increase stiffness without adding weight?`
  String get Chat_follow_up_stiffness {
    return Intl.message(
      'How could I increase stiffness without adding weight?',
      name: 'Chat_follow_up_stiffness',
      desc: '',
      args: [],
    );
  }

  /// `How do cost and weight affect the material choice?`
  String get Chat_follow_up_materials {
    return Intl.message(
      'How do cost and weight affect the material choice?',
      name: 'Chat_follow_up_materials',
      desc: '',
      args: [],
    );
  }

  /// `How would I test for long-term environmental effects?`
  String get Chat_follow_up_environment {
    return Intl.message(
      'How would I test for long-term environmental effects?',
      name: 'Chat_follow_up_environment',
      desc: '',
      args: [],
    );
  }

  /// `When would the other option be better?`
  String get Chat_follow_up_compare {
    return Intl.message(
      'When would the other option be better?',
      name: 'Chat_follow_up_compare',
      desc: '',
      args: [],
    );
  }

  /// `Can you walk me through the calculation step by step?`
  String get Chat_follow_up_steps {
    return Intl.message(
      'Can you walk me through the calculation step by step?',
      name: 'Chat_follow_up_steps',
      desc: '',
      args: [],
    );
  }

  /// `Which assumption affects the result most?`
  String get Chat_follow_up_assumptions {
    return Intl.message(
      'Which assumption affects the result most?',
      name: 'Chat_follow_up_assumptions',
      desc: '',
      args: [],
    );
  }

  /// `Which claims are directly supported by the cited sources?`
  String get Chat_follow_up_sources {
    return Intl.message(
      'Which claims are directly supported by the cited sources?',
      name: 'Chat_follow_up_sources',
      desc: '',
      args: [],
    );
  }

  /// `Can you give a practical example of “{topic}”?`
  String Chat_follow_up_topic(String topic) {
    return Intl.message(
      'Can you give a practical example of “$topic”?',
      name: 'Chat_follow_up_topic',
      desc: '',
      args: [topic],
    );
  }

  /// `Can you show me a practical example?`
  String get Chat_follow_up_example {
    return Intl.message(
      'Can you show me a practical example?',
      name: 'Chat_follow_up_example',
      desc: '',
      args: [],
    );
  }

  /// `When might this explanation no longer apply?`
  String get Chat_follow_up_limits {
    return Intl.message(
      'When might this explanation no longer apply?',
      name: 'Chat_follow_up_limits',
      desc: '',
      args: [],
    );
  }

  /// `How could I check this experimentally?`
  String get Chat_follow_up_verify {
    return Intl.message(
      'How could I check this experimentally?',
      name: 'Chat_follow_up_verify',
      desc: '',
      args: [],
    );
  }

  /// `Check an input before sending`
  String get Chat_input_check_title {
    return Intl.message(
      'Check an input before sending',
      name: 'Chat_input_check_title',
      desc: '',
      args: [],
    );
  }

  /// `Is this thickness for each ply or for the whole laminate?`
  String get Chat_input_check_thickness_basis {
    return Intl.message(
      'Is this thickness for each ply or for the whole laminate?',
      name: 'Chat_input_check_thickness_basis',
      desc: '',
      args: [],
    );
  }

  /// `What unit is the thickness in?`
  String get Chat_input_check_thickness_unit {
    return Intl.message(
      'What unit is the thickness in?',
      name: 'Chat_input_check_thickness_unit',
      desc: '',
      args: [],
    );
  }

  /// `What direction or load component does this load act along?`
  String get Chat_input_check_load_direction {
    return Intl.message(
      'What direction or load component does this load act along?',
      name: 'Chat_input_check_load_direction',
      desc: '',
      args: [],
    );
  }

  /// `Edit message`
  String get Chat_input_check_edit {
    return Intl.message(
      'Edit message',
      name: 'Chat_input_check_edit',
      desc: '',
      args: [],
    );
  }

  /// `Send anyway`
  String get Chat_input_check_send_anyway {
    return Intl.message(
      'Send anyway',
      name: 'Chat_input_check_send_anyway',
      desc: '',
      args: [],
    );
  }

  /// `Layup preview`
  String get Chat_layup_preview {
    return Intl.message(
      'Layup preview',
      name: 'Chat_layup_preview',
      desc: '',
      args: [],
    );
  }

  /// `Ply thickness: {value} {unit}`
  String Chat_layup_ply_thickness(String value, String unit) {
    return Intl.message(
      'Ply thickness: $value $unit',
      name: 'Chat_layup_ply_thickness',
      desc: '',
      args: [value, unit],
    );
  }

  /// `Audit answer`
  String get Chat_audit_title {
    return Intl.message(
      'Audit answer',
      name: 'Chat_audit_title',
      desc: '',
      args: [],
    );
  }

  /// `Review the quantities and assumptions behind this answer.`
  String get Chat_audit_intro {
    return Intl.message(
      'Review the quantities and assumptions behind this answer.',
      name: 'Chat_audit_intro',
      desc: '',
      args: [],
    );
  }

  /// `Quantities`
  String get Chat_audit_quantities {
    return Intl.message(
      'Quantities',
      name: 'Chat_audit_quantities',
      desc: '',
      args: [],
    );
  }

  /// `Assumptions to confirm`
  String get Chat_audit_assumptions {
    return Intl.message(
      'Assumptions to confirm',
      name: 'Chat_audit_assumptions',
      desc: '',
      args: [],
    );
  }

  /// `Value and unit found in source excerpt`
  String get Chat_audit_quote_match {
    return Intl.message(
      'Value and unit found in source excerpt',
      name: 'Chat_audit_quote_match',
      desc: '',
      args: [],
    );
  }

  /// `Value and unit not found in cited excerpts`
  String get Chat_audit_quote_unmatched {
    return Intl.message(
      'Value and unit not found in cited excerpts',
      name: 'Chat_audit_quote_unmatched',
      desc: '',
      args: [],
    );
  }

  /// `No source linked`
  String get Chat_audit_no_source {
    return Intl.message(
      'No source linked',
      name: 'Chat_audit_no_source',
      desc: '',
      args: [],
    );
  }

  /// `Value and unit match the calculator result`
  String get Chat_audit_solver_match {
    return Intl.message(
      'Value and unit match the calculator result',
      name: 'Chat_audit_solver_match',
      desc: '',
      args: [],
    );
  }

  /// `No engineering quantities or explicit assumptions were found.`
  String get Chat_audit_empty {
    return Intl.message(
      'No engineering quantities or explicit assumptions were found.',
      name: 'Chat_audit_empty',
      desc: '',
      args: [],
    );
  }

  /// `View source {number}`
  String Chat_audit_view_citation(String number) {
    return Intl.message(
      'View source $number',
      name: 'Chat_audit_view_citation',
      desc: '',
      args: [number],
    );
  }

  /// `Check the source context before using a matched value.`
  String get Chat_audit_review_note {
    return Intl.message(
      'Check the source context before using a matched value.',
      name: 'Chat_audit_review_note',
      desc: '',
      args: [],
    );
  }

  /// `Value found in source excerpt`
  String get Chat_audit_value_match {
    return Intl.message(
      'Value found in source excerpt',
      name: 'Chat_audit_value_match',
      desc: '',
      args: [],
    );
  }

  /// `Value not found in cited excerpts`
  String get Chat_audit_value_unmatched {
    return Intl.message(
      'Value not found in cited excerpts',
      name: 'Chat_audit_value_unmatched',
      desc: '',
      args: [],
    );
  }

  /// `Value matches the calculator result`
  String get Chat_audit_solver_value_match {
    return Intl.message(
      'Value matches the calculator result',
      name: 'Chat_audit_solver_value_match',
      desc: '',
      args: [],
    );
  }

  /// `Calculator results`
  String get Chat_audit_calculator_results {
    return Intl.message(
      'Calculator results',
      name: 'Chat_audit_calculator_results',
      desc: '',
      args: [],
    );
  }

  /// `Engineering assertions`
  String get Chat_audit_assertions {
    return Intl.message(
      'Engineering assertions',
      name: 'Chat_audit_assertions',
      desc: '',
      args: [],
    );
  }

  /// `Review the cited source`
  String get Chat_audit_check_cited_assertion {
    return Intl.message(
      'Review the cited source',
      name: 'Chat_audit_check_cited_assertion',
      desc: '',
      args: [],
    );
  }

  /// `How does this passage apply to my question?`
  String get Chat_passage_question {
    return Intl.message(
      'How does this passage apply to my question?',
      name: 'Chat_passage_question',
      desc: '',
      args: [],
    );
  }

  /// `Source: {title}`
  String Chat_passage_source(String title) {
    return Intl.message(
      'Source: $title',
      name: 'Chat_passage_source',
      desc: '',
      args: [title],
    );
  }

  /// `Revision {revision}`
  String Chat_citation_revision(String revision) {
    return Intl.message(
      'Revision $revision',
      name: 'Chat_citation_revision',
      desc: '',
      args: [revision],
    );
  }

  /// `The cited passage could not be located in this version.`
  String get Chat_citation_passage_unavailable {
    return Intl.message(
      'The cited passage could not be located in this version.',
      name: 'Chat_citation_passage_unavailable',
      desc: '',
      args: [],
    );
  }

  /// `Good response`
  String get Chat_good_response {
    return Intl.message(
      'Good response',
      name: 'Chat_good_response',
      desc: '',
      args: [],
    );
  }

  /// `Bad response`
  String get Chat_bad_response {
    return Intl.message(
      'Bad response',
      name: 'Chat_bad_response',
      desc: '',
      args: [],
    );
  }

  /// `Edit positive feedback`
  String get Chat_edit_positive_feedback {
    return Intl.message(
      'Edit positive feedback',
      name: 'Chat_edit_positive_feedback',
      desc: '',
      args: [],
    );
  }

  /// `Edit negative feedback`
  String get Chat_edit_negative_feedback {
    return Intl.message(
      'Edit negative feedback',
      name: 'Chat_edit_negative_feedback',
      desc: '',
      args: [],
    );
  }

  /// `Feedback submitted`
  String get Chat_feedback_submitted {
    return Intl.message(
      'Feedback submitted',
      name: 'Chat_feedback_submitted',
      desc: '',
      args: [],
    );
  }

  /// `Knowledge file`
  String get Chat_knowledge_file {
    return Intl.message(
      'Knowledge file',
      name: 'Chat_knowledge_file',
      desc: '',
      args: [],
    );
  }

  /// `Knowledge collection`
  String get Chat_knowledge_collection {
    return Intl.message(
      'Knowledge collection',
      name: 'Chat_knowledge_collection',
      desc: '',
      args: [],
    );
  }

  /// `Response interrupted`
  String get Chat_response_interrupted {
    return Intl.message(
      'Response interrupted',
      name: 'Chat_response_interrupted',
      desc: '',
      args: [],
    );
  }

  /// `Use as draft`
  String get Chat_use_as_draft {
    return Intl.message(
      'Use as draft',
      name: 'Chat_use_as_draft',
      desc: '',
      args: [],
    );
  }

  /// `Replace draft?`
  String get Chat_replace_draft_title {
    return Intl.message(
      'Replace draft?',
      name: 'Chat_replace_draft_title',
      desc: '',
      args: [],
    );
  }

  /// `Replace the current unsent text with this message?`
  String get Chat_replace_draft_message {
    return Intl.message(
      'Replace the current unsent text with this message?',
      name: 'Chat_replace_draft_message',
      desc: '',
      args: [],
    );
  }

  /// `Replace draft`
  String get Chat_replace_draft {
    return Intl.message(
      'Replace draft',
      name: 'Chat_replace_draft',
      desc: '',
      args: [],
    );
  }

  /// `Find in chat`
  String get Chat_find_in_chat {
    return Intl.message(
      'Find in chat',
      name: 'Chat_find_in_chat',
      desc: '',
      args: [],
    );
  }

  /// `Search loaded messages`
  String get Chat_search_loaded_messages {
    return Intl.message(
      'Search loaded messages',
      name: 'Chat_search_loaded_messages',
      desc: '',
      args: [],
    );
  }

  /// `Enter text to search this conversation.`
  String get Chat_search_empty {
    return Intl.message(
      'Enter text to search this conversation.',
      name: 'Chat_search_empty',
      desc: '',
      args: [],
    );
  }

  /// `No matching messages.`
  String get Chat_search_no_matches {
    return Intl.message(
      'No matching messages.',
      name: 'Chat_search_no_matches',
      desc: '',
      args: [],
    );
  }

  /// `{count} matching messages`
  String Chat_search_match_count(int count) {
    return Intl.message(
      '$count matching messages',
      name: 'Chat_search_match_count',
      desc: '',
      args: [count],
    );
  }

  /// `Copy excerpt`
  String get Chat_search_copy_excerpt {
    return Intl.message(
      'Copy excerpt',
      name: 'Chat_search_copy_excerpt',
      desc: '',
      args: [],
    );
  }

  /// `Excerpt copied`
  String get Chat_search_excerpt_copied {
    return Intl.message(
      'Excerpt copied',
      name: 'Chat_search_excerpt_copied',
      desc: '',
      args: [],
    );
  }

  /// `You`
  String get Chat_search_you {
    return Intl.message('You', name: 'Chat_search_you', desc: '', args: []);
  }

  /// `Assistant`
  String get Chat_search_assistant {
    return Intl.message(
      'Assistant',
      name: 'Chat_search_assistant',
      desc: '',
      args: [],
    );
  }

  /// `Clear search`
  String get Chat_search_clear {
    return Intl.message(
      'Clear search',
      name: 'Chat_search_clear',
      desc: '',
      args: [],
    );
  }

  /// `Could not copy this excerpt.`
  String get Chat_search_copy_failed {
    return Intl.message(
      'Could not copy this excerpt.',
      name: 'Chat_search_copy_failed',
      desc: '',
      args: [],
    );
  }

  /// `Rate this response`
  String get Chat_feedback_title {
    return Intl.message(
      'Rate this response',
      name: 'Chat_feedback_title',
      desc: '',
      args: [],
    );
  }

  /// `Your feedback helps improve answer quality.`
  String get Chat_feedback_help {
    return Intl.message(
      'Your feedback helps improve answer quality.',
      name: 'Chat_feedback_help',
      desc: '',
      args: [],
    );
  }

  /// `Helpful`
  String get Chat_feedback_helpful {
    return Intl.message(
      'Helpful',
      name: 'Chat_feedback_helpful',
      desc: '',
      args: [],
    );
  }

  /// `Needs work`
  String get Chat_feedback_needs_work {
    return Intl.message(
      'Needs work',
      name: 'Chat_feedback_needs_work',
      desc: '',
      args: [],
    );
  }

  /// `Quality score`
  String get Chat_feedback_quality_score {
    return Intl.message(
      'Quality score',
      name: 'Chat_feedback_quality_score',
      desc: '',
      args: [],
    );
  }

  /// `1 · Poor`
  String get Chat_feedback_poor {
    return Intl.message(
      '1 · Poor',
      name: 'Chat_feedback_poor',
      desc: '',
      args: [],
    );
  }

  /// `10 · Excellent`
  String get Chat_feedback_excellent {
    return Intl.message(
      '10 · Excellent',
      name: 'Chat_feedback_excellent',
      desc: '',
      args: [],
    );
  }

  /// `What influenced your rating?`
  String get Chat_feedback_reason_prompt {
    return Intl.message(
      'What influenced your rating?',
      name: 'Chat_feedback_reason_prompt',
      desc: '',
      args: [],
    );
  }

  /// `Additional details`
  String get Chat_feedback_additional_details {
    return Intl.message(
      'Additional details',
      name: 'Chat_feedback_additional_details',
      desc: '',
      args: [],
    );
  }

  /// `Optional`
  String get Chat_feedback_optional {
    return Intl.message(
      'Optional',
      name: 'Chat_feedback_optional',
      desc: '',
      args: [],
    );
  }

  /// `Select at least one reason to continue.`
  String get Chat_feedback_reason_required {
    return Intl.message(
      'Select at least one reason to continue.',
      name: 'Chat_feedback_reason_required',
      desc: '',
      args: [],
    );
  }

  /// `Feedback could not be saved. Try again.`
  String get Chat_feedback_save_failed {
    return Intl.message(
      'Feedback could not be saved. Try again.',
      name: 'Chat_feedback_save_failed',
      desc: '',
      args: [],
    );
  }

  /// `Submit feedback`
  String get Chat_feedback_submit {
    return Intl.message(
      'Submit feedback',
      name: 'Chat_feedback_submit',
      desc: '',
      args: [],
    );
  }

  /// `Update feedback`
  String get Chat_feedback_update {
    return Intl.message(
      'Update feedback',
      name: 'Chat_feedback_update',
      desc: '',
      args: [],
    );
  }

  /// `Feedback saved.`
  String get Chat_feedback_saved {
    return Intl.message(
      'Feedback saved.',
      name: 'Chat_feedback_saved',
      desc: '',
      args: [],
    );
  }

  /// `Accurate`
  String get Chat_feedback_accurate {
    return Intl.message(
      'Accurate',
      name: 'Chat_feedback_accurate',
      desc: '',
      args: [],
    );
  }

  /// `Clear explanation`
  String get Chat_feedback_clear_explanation {
    return Intl.message(
      'Clear explanation',
      name: 'Chat_feedback_clear_explanation',
      desc: '',
      args: [],
    );
  }

  /// `Useful detail`
  String get Chat_feedback_useful_detail {
    return Intl.message(
      'Useful detail',
      name: 'Chat_feedback_useful_detail',
      desc: '',
      args: [],
    );
  }

  /// `Followed instructions`
  String get Chat_feedback_followed_instructions {
    return Intl.message(
      'Followed instructions',
      name: 'Chat_feedback_followed_instructions',
      desc: '',
      args: [],
    );
  }

  /// `Good structure`
  String get Chat_feedback_good_structure {
    return Intl.message(
      'Good structure',
      name: 'Chat_feedback_good_structure',
      desc: '',
      args: [],
    );
  }

  /// `Other`
  String get Chat_feedback_other {
    return Intl.message(
      'Other',
      name: 'Chat_feedback_other',
      desc: '',
      args: [],
    );
  }

  /// `Inaccurate`
  String get Chat_feedback_inaccurate {
    return Intl.message(
      'Inaccurate',
      name: 'Chat_feedback_inaccurate',
      desc: '',
      args: [],
    );
  }

  /// `Unclear`
  String get Chat_feedback_unclear {
    return Intl.message(
      'Unclear',
      name: 'Chat_feedback_unclear',
      desc: '',
      args: [],
    );
  }

  /// `Too verbose`
  String get Chat_feedback_too_verbose {
    return Intl.message(
      'Too verbose',
      name: 'Chat_feedback_too_verbose',
      desc: '',
      args: [],
    );
  }

  /// `Not useful`
  String get Chat_feedback_not_useful {
    return Intl.message(
      'Not useful',
      name: 'Chat_feedback_not_useful',
      desc: '',
      args: [],
    );
  }

  /// `Didn't follow instructions`
  String get Chat_feedback_did_not_follow {
    return Intl.message(
      'Didn\'t follow instructions',
      name: 'Chat_feedback_did_not_follow',
      desc: '',
      args: [],
    );
  }

  /// `Copy code`
  String get Chat_copy_code {
    return Intl.message(
      'Copy code',
      name: 'Chat_copy_code',
      desc: '',
      args: [],
    );
  }

  /// `code`
  String get Chat_code {
    return Intl.message('code', name: 'Chat_code', desc: '', args: []);
  }

  /// `{language} - streaming`
  String Chat_code_streaming(String language) {
    return Intl.message(
      '$language - streaming',
      name: 'Chat_code_streaming',
      desc: '',
      args: [language],
    );
  }

  /// `Could not open this link.`
  String get Chat_open_link_failed {
    return Intl.message(
      'Could not open this link.',
      name: 'Chat_open_link_failed',
      desc: '',
      args: [],
    );
  }

  /// `Draft`
  String get Chat_draft {
    return Intl.message('Draft', name: 'Chat_draft', desc: '', args: []);
  }

  /// `Message time: {dateTime}`
  String Chat_message_time(String dateTime) {
    return Intl.message(
      'Message time: $dateTime',
      name: 'Chat_message_time',
      desc: '',
      args: [dateTime],
    );
  }

  /// `Expand composer`
  String get Chat_expand_composer {
    return Intl.message(
      'Expand composer',
      name: 'Chat_expand_composer',
      desc: '',
      args: [],
    );
  }

  /// `Edit question`
  String get Chat_expanded_composer {
    return Intl.message(
      'Edit question',
      name: 'Chat_expanded_composer',
      desc: '',
      args: [],
    );
  }

  /// `Done`
  String get Chat_composer_done {
    return Intl.message('Done', name: 'Chat_composer_done', desc: '', args: []);
  }

  /// `Collapse answer`
  String get Chat_collapse_answer {
    return Intl.message(
      'Collapse answer',
      name: 'Chat_collapse_answer',
      desc: '',
      args: [],
    );
  }

  /// `Expand answer`
  String get Chat_expand_answer {
    return Intl.message(
      'Expand answer',
      name: 'Chat_expand_answer',
      desc: '',
      args: [],
    );
  }

  /// `All`
  String get Chat_search_all {
    return Intl.message('All', name: 'Chat_search_all', desc: '', args: []);
  }

  /// `Questions`
  String get Chat_search_questions {
    return Intl.message(
      'Questions',
      name: 'Chat_search_questions',
      desc: '',
      args: [],
    );
  }

  /// `Answers`
  String get Chat_search_answers {
    return Intl.message(
      'Answers',
      name: 'Chat_search_answers',
      desc: '',
      args: [],
    );
  }

  /// `Copy question and answer`
  String get Chat_copy_exchange {
    return Intl.message(
      'Copy question and answer',
      name: 'Chat_copy_exchange',
      desc: '',
      args: [],
    );
  }

  /// `Question and answer copied`
  String get Chat_exchange_copied {
    return Intl.message(
      'Question and answer copied',
      name: 'Chat_exchange_copied',
      desc: '',
      args: [],
    );
  }

  /// `Could not copy this exchange.`
  String get Chat_exchange_copy_failed {
    return Intl.message(
      'Could not copy this exchange.',
      name: 'Chat_exchange_copy_failed',
      desc: '',
      args: [],
    );
  }

  /// `Question`
  String get Chat_exchange_question {
    return Intl.message(
      'Question',
      name: 'Chat_exchange_question',
      desc: '',
      args: [],
    );
  }

  /// `Answer`
  String get Chat_exchange_answer {
    return Intl.message(
      'Answer',
      name: 'Chat_exchange_answer',
      desc: '',
      args: [],
    );
  }

  /// `Clear draft`
  String get Chat_clear_draft {
    return Intl.message(
      'Clear draft',
      name: 'Chat_clear_draft',
      desc: '',
      args: [],
    );
  }

  /// `Draft cleared.`
  String get Chat_draft_cleared {
    return Intl.message(
      'Draft cleared.',
      name: 'Chat_draft_cleared',
      desc: '',
      args: [],
    );
  }

  /// `Undo`
  String get Chat_undo {
    return Intl.message('Undo', name: 'Chat_undo', desc: '', args: []);
  }

  /// `More actions`
  String get Chat_more_actions {
    return Intl.message(
      'More actions',
      name: 'Chat_more_actions',
      desc: '',
      args: [],
    );
  }

  /// `More`
  String get Chat_more {
    return Intl.message('More', name: 'Chat_more', desc: '', args: []);
  }

  /// `Could not copy this code.`
  String get Chat_code_copy_failed {
    return Intl.message(
      'Could not copy this code.',
      name: 'Chat_code_copy_failed',
      desc: '',
      args: [],
    );
  }

  /// `Compare materials`
  String get Chat_task_materials {
    return Intl.message(
      'Compare materials',
      name: 'Chat_task_materials',
      desc: '',
      args: [],
    );
  }

  /// `Estimate stiffness`
  String get Chat_task_stiffness {
    return Intl.message(
      'Estimate stiffness',
      name: 'Chat_task_stiffness',
      desc: '',
      args: [],
    );
  }

  /// `Understand failure`
  String get Chat_task_failure {
    return Intl.message(
      'Understand failure',
      name: 'Chat_task_failure',
      desc: '',
      args: [],
    );
  }

  /// `Plan a laminate`
  String get Chat_task_laminate {
    return Intl.message(
      'Plan a laminate',
      name: 'Chat_task_laminate',
      desc: '',
      args: [],
    );
  }

  /// `Choose a calculator`
  String get Chat_task_calculators {
    return Intl.message(
      'Choose a calculator',
      name: 'Chat_task_calculators',
      desc: '',
      args: [],
    );
  }

  /// `Explore a question`
  String get Chat_task_generic {
    return Intl.message(
      'Explore a question',
      name: 'Chat_task_generic',
      desc: '',
      args: [],
    );
  }

  /// `Choose a starting point, then review your draft before sending.`
  String get Chat_starter_review_hint {
    return Intl.message(
      'Choose a starting point, then review your draft before sending.',
      name: 'Chat_starter_review_hint',
      desc: '',
      args: [],
    );
  }

  /// `Use this question`
  String get Chat_starter_use_question {
    return Intl.message(
      'Use this question',
      name: 'Chat_starter_use_question',
      desc: '',
      args: [],
    );
  }

  /// `Preview question`
  String get Chat_starter_preview {
    return Intl.message(
      'Preview question',
      name: 'Chat_starter_preview',
      desc: '',
      args: [],
    );
  }

  /// `Hide question`
  String get Chat_starter_hide_preview {
    return Intl.message(
      'Hide question',
      name: 'Chat_starter_hide_preview',
      desc: '',
      args: [],
    );
  }

  /// `See more starting points`
  String get Chat_starters_more {
    return Intl.message(
      'See more starting points',
      name: 'Chat_starters_more',
      desc: '',
      args: [],
    );
  }

  /// `Show fewer`
  String get Chat_starters_less {
    return Intl.message(
      'Show fewer',
      name: 'Chat_starters_less',
      desc: '',
      args: [],
    );
  }

  /// `Write your question below to begin.`
  String get Chat_starter_empty {
    return Intl.message(
      'Write your question below to begin.',
      name: 'Chat_starter_empty',
      desc: '',
      args: [],
    );
  }

  /// `Search by name, calculator or units`
  String get Calculator_search_setups {
    return Intl.message(
      'Search by name, calculator or units',
      name: 'Calculator_search_setups',
      desc: '',
      args: [],
    );
  }

  /// `No saved setups match your search.`
  String get Calculator_no_setup_matches {
    return Intl.message(
      'No saved setups match your search.',
      name: 'Calculator_no_setup_matches',
      desc: '',
      args: [],
    );
  }

  /// `Rename setup`
  String get Calculator_rename_setup {
    return Intl.message(
      'Rename setup',
      name: 'Calculator_rename_setup',
      desc: '',
      args: [],
    );
  }

  /// `Delete setup?`
  String get Calculator_delete_setup_title {
    return Intl.message(
      'Delete setup?',
      name: 'Calculator_delete_setup_title',
      desc: '',
      args: [],
    );
  }

  /// `Delete “{name}” from this device? This cannot be undone.`
  String Calculator_delete_setup_message(String name) {
    return Intl.message(
      'Delete “$name” from this device? This cannot be undone.',
      name: 'Calculator_delete_setup_message',
      desc: '',
      args: [name],
    );
  }

  /// `Could not delete this setup. Try again.`
  String get Calculator_delete_setup_failed {
    return Intl.message(
      'Could not delete this setup. Try again.',
      name: 'Calculator_delete_setup_failed',
      desc: '',
      args: [],
    );
  }

  /// `Search calculators, e.g. ABD`
  String get Calculator_search_tools {
    return Intl.message(
      'Search calculators, e.g. ABD',
      name: 'Calculator_search_tools',
      desc: '',
      args: [],
    );
  }

  /// `No matching calculators`
  String get Calculator_no_tool_matches {
    return Intl.message(
      'No matching calculators',
      name: 'Calculator_no_tool_matches',
      desc: '',
      args: [],
    );
  }

  /// `Open calculator`
  String get Calculator_open_tool {
    return Intl.message(
      'Open calculator',
      name: 'Calculator_open_tool',
      desc: '',
      args: [],
    );
  }

  /// `Failure runs`
  String get Calculator_failure_history {
    return Intl.message(
      'Failure runs',
      name: 'Calculator_failure_history',
      desc: '',
      args: [],
    );
  }

  /// `In-plane response by fiber angle`
  String get Calculator_summary_lamina_stress {
    return Intl.message(
      'In-plane response by fiber angle',
      name: 'Calculator_summary_lamina_stress',
      desc: '',
      args: [],
    );
  }

  /// `Moduli and Poisson’s ratios by angle`
  String get Calculator_summary_lamina_constants {
    return Intl.message(
      'Moduli and Poisson’s ratios by angle',
      name: 'Calculator_summary_lamina_constants',
      desc: '',
      args: [],
    );
  }

  /// `Through-thickness distribution`
  String get Calculator_summary_laminate_stress {
    return Intl.message(
      'Through-thickness distribution',
      name: 'Calculator_summary_laminate_stress',
      desc: '',
      args: [],
    );
  }

  /// `ABD matrix and in-plane moduli`
  String get Calculator_summary_laminate_plate {
    return Intl.message(
      'ABD matrix and in-plane moduli',
      name: 'Calculator_summary_laminate_plate',
      desc: '',
      args: [],
    );
  }

  /// `3D stiffness and compliance`
  String get Calculator_summary_laminate_3d {
    return Intl.message(
      '3D stiffness and compliance',
      name: 'Calculator_summary_laminate_3d',
      desc: '',
      args: [],
    );
  }

  /// `First-ply failure and strength ratios`
  String get Calculator_summary_failure {
    return Intl.message(
      'First-ply failure and strength ratios',
      name: 'Calculator_summary_failure',
      desc: '',
      args: [],
    );
  }

  /// `Voigt, Reuss and hybrid rules of mixtures`
  String get Calculator_summary_mixtures {
    return Intl.message(
      'Voigt, Reuss and hybrid rules of mixtures',
      name: 'Calculator_summary_mixtures',
      desc: '',
      args: [],
    );
  }

  /// `Quick calculations`
  String get Chat_quick_calculators {
    return Intl.message(
      'Quick calculations',
      name: 'Chat_quick_calculators',
      desc: '',
      args: [],
    );
  }

  /// `No sign-in required`
  String get Chat_guest_calculators {
    return Intl.message(
      'No sign-in required',
      name: 'Chat_guest_calculators',
      desc: '',
      args: [],
    );
  }

  /// `Calculate stress and strain in an orthotropic lamina. The equation relates in-plane stresses and strains in the material axes.`
  String get Calculator_description_lamina_stress {
    return Intl.message(
      'Calculate stress and strain in an orthotropic lamina. The equation relates in-plane stresses and strains in the material axes.',
      name: 'Calculator_description_lamina_stress',
      desc: '',
      args: [],
    );
  }

  /// `Calculate the engineering constants of an orthotropic lamina at different fiber angles. The equation relates in-plane stresses and strains in the material axes.`
  String get Calculator_description_lamina_constants {
    return Intl.message(
      'Calculate the engineering constants of an orthotropic lamina at different fiber angles. The equation relates in-plane stresses and strains in the material axes.',
      name: 'Calculator_description_lamina_constants',
      desc: '',
      args: [],
    );
  }

  /// `Calculate midplane strains and curvatures from force and moment resultants, or solve for the resultants from strains and curvatures. Then calculate stress and strain in each ply. The equation follows classical lamination theory.`
  String get Calculator_description_laminate_stress {
    return Intl.message(
      'Calculate midplane strains and curvatures from force and moment resultants, or solve for the resultants from strains and curvatures. Then calculate stress and strain in each ply. The equation follows classical lamination theory.',
      name: 'Calculator_description_laminate_stress',
      desc: '',
      args: [],
    );
  }

  /// `Calculate the plate properties of a laminate. In classical lamination theory, the ABD matrix relates midplane strains and curvatures to force and moment resultants.`
  String get Calculator_description_laminate_plate {
    return Intl.message(
      'Calculate the plate properties of a laminate. In classical lamination theory, the ABD matrix relates midplane strains and curvatures to force and moment resultants.',
      name: 'Calculator_description_laminate_plate',
      desc: '',
      args: [],
    );
  }

  /// `Calculate the effective 3D stiffness matrix, compliance matrix and engineering constants of a laminate. The stiffness matrix relates strain to stress in three dimensions.`
  String get Calculator_description_laminate_3d {
    return Intl.message(
      'Calculate the effective 3D stiffness matrix, compliance matrix and engineering constants of a laminate. The stiffness matrix relates strain to stress in three dimensions.',
      name: 'Calculator_description_laminate_3d',
      desc: '',
      args: [],
    );
  }

  /// `Calculate the stiffness matrix, compliance matrix and engineering constants of a unidirectional fiber-reinforced composite (UDFRC) using three rules of mixtures.\n\n1. Voigt assumes uniform strain.\n2. Reuss assumes uniform stress.\n3. The hybrid rule assumes uniform axial strain and uniform stress components in all other directions.`
  String get Calculator_description_mixtures {
    return Intl.message(
      'Calculate the stiffness matrix, compliance matrix and engineering constants of a unidirectional fiber-reinforced composite (UDFRC) using three rules of mixtures.\n\n1. Voigt assumes uniform strain.\n2. Reuss assumes uniform stress.\n3. The hybrid rule assumes uniform axial strain and uniform stress components in all other directions.',
      name: 'Calculator_description_mixtures',
      desc: '',
      args: [],
    );
  }

  /// `Use classical lamination theory to analyze each ply under applied force and moment resultants.\n\nThe analysis checks stresses in the material axes at the top and bottom of each ply against the maximum stress, Tsai-Hill, Tsai-Wu and Hashin criteria. The strength ratio R is the load multiplier that causes first-ply failure. If R < 1, the ply has already failed at the applied load.\n\nThe model assumes linear elastic plies and mechanical loads only, excluding thermal residual stresses. It uses F12 = -½√(F11·F22) for the Tsai-Wu interaction term and Yc/2 for the Hashin transverse shear strength.`
  String get Calculator_description_failure {
    return Intl.message(
      'Use classical lamination theory to analyze each ply under applied force and moment resultants.\n\nThe analysis checks stresses in the material axes at the top and bottom of each ply against the maximum stress, Tsai-Hill, Tsai-Wu and Hashin criteria. The strength ratio R is the load multiplier that causes first-ply failure. If R < 1, the ply has already failed at the applied load.\n\nThe model assumes linear elastic plies and mechanical loads only, excluding thermal residual stresses. It uses F12 = -½√(F11·F22) for the Tsai-Wu interaction term and Yc/2 for the Hashin transverse shear strength.',
      name: 'Calculator_description_failure',
      desc: '',
      args: [],
    );
  }

  /// `Go to message`
  String get Chat_search_jump {
    return Intl.message(
      'Go to message',
      name: 'Chat_search_jump',
      desc: '',
      args: [],
    );
  }

  /// `Search older chats`
  String get Chat_search_older_chats {
    return Intl.message(
      'Search older chats',
      name: 'Chat_search_older_chats',
      desc: '',
      args: [],
    );
  }

  /// `No matches in loaded chats.`
  String get Chat_history_no_loaded_matches {
    return Intl.message(
      'No matches in loaded chats.',
      name: 'Chat_history_no_loaded_matches',
      desc: '',
      args: [],
    );
  }

  /// `Next matching message`
  String get Chat_search_next {
    return Intl.message(
      'Next matching message',
      name: 'Chat_search_next',
      desc: '',
      args: [],
    );
  }

  /// `Previous matching message`
  String get Chat_search_previous {
    return Intl.message(
      'Previous matching message',
      name: 'Chat_search_previous',
      desc: '',
      args: [],
    );
  }

  /// `Thinking…`
  String get Chat_thinking {
    return Intl.message('Thinking…', name: 'Chat_thinking', desc: '', args: []);
  }

  /// `Activity`
  String get Chat_activity {
    return Intl.message('Activity', name: 'Chat_activity', desc: '', args: []);
  }

  /// `Working`
  String get Chat_activity_working {
    return Intl.message(
      'Working',
      name: 'Chat_activity_working',
      desc: '',
      args: [],
    );
  }

  /// `Activity complete`
  String get Chat_activity_complete {
    return Intl.message(
      'Activity complete',
      name: 'Chat_activity_complete',
      desc: '',
      args: [],
    );
  }

  /// `Response stopped`
  String get Chat_response_stopped {
    return Intl.message(
      'Response stopped',
      name: 'Chat_response_stopped',
      desc: '',
      args: [],
    );
  }

  /// `Searching Knowledge…`
  String get Chat_searching_knowledge {
    return Intl.message(
      'Searching Knowledge…',
      name: 'Chat_searching_knowledge',
      desc: '',
      args: [],
    );
  }

  /// `Searching Knowledge for “{query}”`
  String Chat_searching_knowledge_for(String query) {
    return Intl.message(
      'Searching Knowledge for “$query”',
      name: 'Chat_searching_knowledge_for',
      desc: '',
      args: [query],
    );
  }

  /// `Generating search query`
  String get Chat_generating_web_query {
    return Intl.message(
      'Generating search query',
      name: 'Chat_generating_web_query',
      desc: '',
      args: [],
    );
  }

  /// `No search query generated`
  String get Chat_no_web_query {
    return Intl.message(
      'No search query generated',
      name: 'Chat_no_web_query',
      desc: '',
      args: [],
    );
  }

  /// `Searching the web…`
  String get Chat_searching_web {
    return Intl.message(
      'Searching the web…',
      name: 'Chat_searching_web',
      desc: '',
      args: [],
    );
  }

  /// `Searching “{query}”`
  String Chat_searching_web_for(String query) {
    return Intl.message(
      'Searching “$query”',
      name: 'Chat_searching_web_for',
      desc: '',
      args: [query],
    );
  }

  /// `Searching for “{query}”`
  String Chat_searching_for(String query) {
    return Intl.message(
      'Searching for “$query”',
      name: 'Chat_searching_for',
      desc: '',
      args: [query],
    );
  }

  /// `Found {count} relevant sources`
  String Chat_sources_found(int count) {
    return Intl.message(
      'Found $count relevant sources',
      name: 'Chat_sources_found',
      desc: '',
      args: [count],
    );
  }

  /// `What are the main differences between carbon-fiber and glass-fiber composites?`
  String get Chat_starter_prompt_materials {
    return Intl.message(
      'What are the main differences between carbon-fiber and glass-fiber composites?',
      name: 'Chat_starter_prompt_materials',
      desc: '',
      args: [],
    );
  }

  /// `How do I estimate a unidirectional composite's longitudinal Young's modulus using the rule of mixtures?`
  String get Chat_starter_prompt_modulus {
    return Intl.message(
      'How do I estimate a unidirectional composite\'s longitudinal Young\'s modulus using the rule of mixtures?',
      name: 'Chat_starter_prompt_modulus',
      desc: '',
      args: [],
    );
  }

  /// `What causes delamination in composite laminates, and how can it be prevented?`
  String get Chat_starter_prompt_delamination {
    return Intl.message(
      'What causes delamination in composite laminates, and how can it be prevented?',
      name: 'Chat_starter_prompt_delamination',
      desc: '',
      args: [],
    );
  }

  /// `How do fiber orientation and stacking sequence affect laminate performance?`
  String get Chat_starter_prompt_layup {
    return Intl.message(
      'How do fiber orientation and stacking sequence affect laminate performance?',
      name: 'Chat_starter_prompt_layup',
      desc: '',
      args: [],
    );
  }

  /// `Which CompositesAI calculator should I use for my composite analysis?`
  String get Chat_starter_prompt_calculator {
    return Intl.message(
      'Which CompositesAI calculator should I use for my composite analysis?',
      name: 'Chat_starter_prompt_calculator',
      desc: '',
      args: [],
    );
  }

  /// `Remove quote`
  String get Chat_remove_quote {
    return Intl.message(
      'Remove quote',
      name: 'Chat_remove_quote',
      desc: '',
      args: [],
    );
  }

  /// `Quote removed.`
  String get Chat_quote_removed {
    return Intl.message(
      'Quote removed.',
      name: 'Chat_quote_removed',
      desc: '',
      args: [],
    );
  }

  /// `Quote message`
  String get Chat_quote_message {
    return Intl.message(
      'Quote message',
      name: 'Chat_quote_message',
      desc: '',
      args: [],
    );
  }

  /// `Swipe to quote`
  String get Chat_swipe_reply {
    return Intl.message(
      'Swipe to quote',
      name: 'Chat_swipe_reply',
      desc: '',
      args: [],
    );
  }

  /// `Preview draft`
  String get Chat_preview_draft {
    return Intl.message(
      'Preview draft',
      name: 'Chat_preview_draft',
      desc: '',
      args: [],
    );
  }

  /// `Edit draft`
  String get Chat_edit_draft {
    return Intl.message(
      'Edit draft',
      name: 'Chat_edit_draft',
      desc: '',
      args: [],
    );
  }

  /// `{count} characters`
  String Chat_draft_length(int count) {
    return Intl.message(
      '$count characters',
      name: 'Chat_draft_length',
      desc: '',
      args: [count],
    );
  }

  /// `Could not copy message. Tap to retry.`
  String get Chat_copy_message_failed {
    return Intl.message(
      'Could not copy message. Tap to retry.',
      name: 'Chat_copy_message_failed',
      desc: '',
      args: [],
    );
  }

  /// `Copying message…`
  String get Chat_copying_message {
    return Intl.message(
      'Copying message…',
      name: 'Chat_copying_message',
      desc: '',
      args: [],
    );
  }

  /// `Show full quote`
  String get Chat_quote_expand {
    return Intl.message(
      'Show full quote',
      name: 'Chat_quote_expand',
      desc: '',
      args: [],
    );
  }

  /// `Collapse quote`
  String get Chat_quote_collapse {
    return Intl.message(
      'Collapse quote',
      name: 'Chat_quote_collapse',
      desc: '',
      args: [],
    );
  }

  /// `Write a reply…`
  String get Chat_reply_hint {
    return Intl.message(
      'Write a reply…',
      name: 'Chat_reply_hint',
      desc: '',
      args: [],
    );
  }

  /// `Quoted message`
  String get Chat_quote_header {
    return Intl.message(
      'Quoted message',
      name: 'Chat_quote_header',
      desc: '',
      args: [],
    );
  }

  /// `Wrap lines`
  String get Chat_wrap_code {
    return Intl.message(
      'Wrap lines',
      name: 'Chat_wrap_code',
      desc: '',
      args: [],
    );
  }

  /// `Turn off line wrapping`
  String get Chat_unwrap_code {
    return Intl.message(
      'Turn off line wrapping',
      name: 'Chat_unwrap_code',
      desc: '',
      args: [],
    );
  }

  /// `Copy formula`
  String get Chat_copy_formula {
    return Intl.message(
      'Copy formula',
      name: 'Chat_copy_formula',
      desc: '',
      args: [],
    );
  }

  /// `Could not copy this formula.`
  String get Chat_copy_formula_failed {
    return Intl.message(
      'Could not copy this formula.',
      name: 'Chat_copy_formula_failed',
      desc: '',
      args: [],
    );
  }

  /// `Reading mode`
  String get Chat_read_answer {
    return Intl.message(
      'Reading mode',
      name: 'Chat_read_answer',
      desc: '',
      args: [],
    );
  }

  /// `Contents`
  String get Chat_answer_outline {
    return Intl.message(
      'Contents',
      name: 'Chat_answer_outline',
      desc: '',
      args: [],
    );
  }

  /// `Back to top`
  String get Chat_reader_top {
    return Intl.message(
      'Back to top',
      name: 'Chat_reader_top',
      desc: '',
      args: [],
    );
  }

  /// `Increase text size`
  String get Chat_reader_larger {
    return Intl.message(
      'Increase text size',
      name: 'Chat_reader_larger',
      desc: '',
      args: [],
    );
  }

  /// `Decrease text size`
  String get Chat_reader_smaller {
    return Intl.message(
      'Decrease text size',
      name: 'Chat_reader_smaller',
      desc: '',
      args: [],
    );
  }

  /// `Reading progress`
  String get Chat_reading_progress {
    return Intl.message(
      'Reading progress',
      name: 'Chat_reading_progress',
      desc: '',
      args: [],
    );
  }

  /// `Writing…`
  String get Chat_writing {
    return Intl.message('Writing…', name: 'Chat_writing', desc: '', args: []);
  }

  /// `Stopping…`
  String get Chat_stopping {
    return Intl.message('Stopping…', name: 'Chat_stopping', desc: '', args: []);
  }

  /// `Saving response…`
  String get Chat_saving_response {
    return Intl.message(
      'Saving response…',
      name: 'Chat_saving_response',
      desc: '',
      args: [],
    );
  }

  /// `Jump to latest and follow response`
  String get Chat_resume_following {
    return Intl.message(
      'Jump to latest and follow response',
      name: 'Chat_resume_following',
      desc: '',
      args: [],
    );
  }

  /// `Response versions`
  String get Chat_response_versions {
    return Intl.message(
      'Response versions',
      name: 'Chat_response_versions',
      desc: '',
      args: [],
    );
  }

  /// `Try again`
  String get Chat_retry_response {
    return Intl.message(
      'Try again',
      name: 'Chat_retry_response',
      desc: '',
      args: [],
    );
  }

  /// `Regenerate`
  String get Chat_regenerate_short {
    return Intl.message(
      'Regenerate',
      name: 'Chat_regenerate_short',
      desc: '',
      args: [],
    );
  }

  /// `Continue`
  String get Chat_continue_response {
    return Intl.message(
      'Continue',
      name: 'Chat_continue_response',
      desc: '',
      args: [],
    );
  }

  /// `Please continue from where the previous answer left off, without repeating it.`
  String get Chat_continue_prompt {
    return Intl.message(
      'Please continue from where the previous answer left off, without repeating it.',
      name: 'Chat_continue_prompt',
      desc: '',
      args: [],
    );
  }

  /// `Generating another version…`
  String get Chat_regenerating {
    return Intl.message(
      'Generating another version…',
      name: 'Chat_regenerating',
      desc: '',
      args: [],
    );
  }

  /// `Trying again…`
  String get Chat_retrying_response {
    return Intl.message(
      'Trying again…',
      name: 'Chat_retrying_response',
      desc: '',
      args: [],
    );
  }

  /// `No response received`
  String get Chat_response_incomplete {
    return Intl.message(
      'No response received',
      name: 'Chat_response_incomplete',
      desc: '',
      args: [],
    );
  }

  /// `Check your connection and try again.`
  String get Chat_response_network {
    return Intl.message(
      'Check your connection and try again.',
      name: 'Chat_response_network',
      desc: '',
      args: [],
    );
  }

  /// `The request timed out. Try again.`
  String get Chat_response_timeout {
    return Intl.message(
      'The request timed out. Try again.',
      name: 'Chat_response_timeout',
      desc: '',
      args: [],
    );
  }

  /// `Too many requests. Please wait a moment.`
  String get Chat_response_rate_limit {
    return Intl.message(
      'Too many requests. Please wait a moment.',
      name: 'Chat_response_rate_limit',
      desc: '',
      args: [],
    );
  }

  /// `The service is temporarily unavailable.`
  String get Chat_response_unavailable {
    return Intl.message(
      'The service is temporarily unavailable.',
      name: 'Chat_response_unavailable',
      desc: '',
      args: [],
    );
  }

  /// `Previous response restored`
  String get Chat_version_restored {
    return Intl.message(
      'Previous response restored',
      name: 'Chat_version_restored',
      desc: '',
      args: [],
    );
  }

  /// `Couldn’t generate another version.`
  String get Chat_regeneration_failed {
    return Intl.message(
      'Couldn’t generate another version.',
      name: 'Chat_regeneration_failed',
      desc: '',
      args: [],
    );
  }

  /// `Message not sent`
  String get Chat_not_sent {
    return Intl.message(
      'Message not sent',
      name: 'Chat_not_sent',
      desc: '',
      args: [],
    );
  }

  /// `No reply yet`
  String get Chat_answer_unanswered {
    return Intl.message(
      'No reply yet',
      name: 'Chat_answer_unanswered',
      desc: '',
      args: [],
    );
  }

  /// `New version stopped`
  String get Chat_regeneration_stopped {
    return Intl.message(
      'New version stopped',
      name: 'Chat_regeneration_stopped',
      desc: '',
      args: [],
    );
  }

  /// `Your previous response is still available.`
  String get Chat_regeneration_kept {
    return Intl.message(
      'Your previous response is still available.',
      name: 'Chat_regeneration_kept',
      desc: '',
      args: [],
    );
  }

  /// `More suggestions`
  String get Chat_other_follow_ups {
    return Intl.message(
      'More suggestions',
      name: 'Chat_other_follow_ups',
      desc: '',
      args: [],
    );
  }

  /// `Manage quotes`
  String get Chat_manage_quotes {
    return Intl.message(
      'Manage quotes',
      name: 'Chat_manage_quotes',
      desc: '',
      args: [],
    );
  }

  /// `Remove all quotes`
  String get Chat_remove_all_quotes {
    return Intl.message(
      'Remove all quotes',
      name: 'Chat_remove_all_quotes',
      desc: '',
      args: [],
    );
  }

  /// `Follow up on this answer`
  String get Chat_follow_up_answer {
    return Intl.message(
      'Follow up on this answer',
      name: 'Chat_follow_up_answer',
      desc: '',
      args: [],
    );
  }

  /// `Write your own question`
  String get Chat_write_follow_up {
    return Intl.message(
      'Write your own question',
      name: 'Chat_write_follow_up',
      desc: '',
      args: [],
    );
  }

  /// `The answer will be quoted in your draft.`
  String get Chat_follow_up_draft_hint {
    return Intl.message(
      'The answer will be quoted in your draft.',
      name: 'Chat_follow_up_draft_hint',
      desc: '',
      args: [],
    );
  }

  /// `View original`
  String get Chat_jump_to_source {
    return Intl.message(
      'View original',
      name: 'Chat_jump_to_source',
      desc: '',
      args: [],
    );
  }

  /// `Back to follow-up`
  String get Chat_back_to_reply {
    return Intl.message(
      'Back to follow-up',
      name: 'Chat_back_to_reply',
      desc: '',
      args: [],
    );
  }

  /// `Questions in this chat`
  String get Chat_turns {
    return Intl.message(
      'Questions in this chat',
      name: 'Chat_turns',
      desc: '',
      args: [],
    );
  }

  /// `Previous question`
  String get Chat_previous_turn {
    return Intl.message(
      'Previous question',
      name: 'Chat_previous_turn',
      desc: '',
      args: [],
    );
  }

  /// `Next question`
  String get Chat_next_turn {
    return Intl.message(
      'Next question',
      name: 'Chat_next_turn',
      desc: '',
      args: [],
    );
  }

  /// `Context`
  String get Chat_search_context {
    return Intl.message(
      'Context',
      name: 'Chat_search_context',
      desc: '',
      args: [],
    );
  }

  /// `Previous match in this message`
  String get Chat_search_prev_hit {
    return Intl.message(
      'Previous match in this message',
      name: 'Chat_search_prev_hit',
      desc: '',
      args: [],
    );
  }

  /// `Next match in this message`
  String get Chat_search_next_hit {
    return Intl.message(
      'Next match in this message',
      name: 'Chat_search_next_hit',
      desc: '',
      args: [],
    );
  }

  /// `Back to results`
  String get Chat_search_back_results {
    return Intl.message(
      'Back to results',
      name: 'Chat_search_back_results',
      desc: '',
      args: [],
    );
  }

  /// `Previous message`
  String get Chat_search_previous_message {
    return Intl.message(
      'Previous message',
      name: 'Chat_search_previous_message',
      desc: '',
      args: [],
    );
  }

  /// `Next message`
  String get Chat_search_next_message {
    return Intl.message(
      'Next message',
      name: 'Chat_search_next_message',
      desc: '',
      args: [],
    );
  }

  /// `In this message`
  String get Chat_search_in_message {
    return Intl.message(
      'In this message',
      name: 'Chat_search_in_message',
      desc: '',
      args: [],
    );
  }

  /// `Return to reading position`
  String get Chat_search_restore_reading {
    return Intl.message(
      'Return to reading position',
      name: 'Chat_search_restore_reading',
      desc: '',
      args: [],
    );
  }

  /// `Newest first`
  String get Chat_search_recent_first {
    return Intl.message(
      'Newest first',
      name: 'Chat_search_recent_first',
      desc: '',
      args: [],
    );
  }

  /// `Oldest first`
  String get Chat_search_earliest_first {
    return Intl.message(
      'Oldest first',
      name: 'Chat_search_earliest_first',
      desc: '',
      args: [],
    );
  }

  /// `View context`
  String get Chat_search_view_context {
    return Intl.message(
      'View context',
      name: 'Chat_search_view_context',
      desc: '',
      args: [],
    );
  }

  /// `{count} matches`
  String Chat_search_hit_count(int count) {
    return Intl.message(
      '$count matches',
      name: 'Chat_search_hit_count',
      desc: '',
      args: [count],
    );
  }

  /// `Turn {count}`
  String Chat_search_turn_number(int count) {
    return Intl.message(
      'Turn $count',
      name: 'Chat_search_turn_number',
      desc: '',
      args: [count],
    );
  }

  /// `Current result`
  String get Chat_search_current {
    return Intl.message(
      'Current result',
      name: 'Chat_search_current',
      desc: '',
      args: [],
    );
  }

  /// `First result`
  String get Chat_search_first {
    return Intl.message(
      'First result',
      name: 'Chat_search_first',
      desc: '',
      args: [],
    );
  }

  /// `Last result`
  String get Chat_search_last {
    return Intl.message(
      'Last result',
      name: 'Chat_search_last',
      desc: '',
      args: [],
    );
  }

  /// `Search folders`
  String get Chat_search_folders {
    return Intl.message(
      'Search folders',
      name: 'Chat_search_folders',
      desc: '',
      args: [],
    );
  }

  /// `No matching folders`
  String get Chat_no_matching_folders {
    return Intl.message(
      'No matching folders',
      name: 'Chat_no_matching_folders',
      desc: '',
      args: [],
    );
  }

  /// `Switch chats`
  String get Chat_history_switch {
    return Intl.message(
      'Switch chats',
      name: 'Chat_history_switch',
      desc: '',
      args: [],
    );
  }

  /// `Recently opened`
  String get Chat_history_recent {
    return Intl.message(
      'Recently opened',
      name: 'Chat_history_recent',
      desc: '',
      args: [],
    );
  }

  /// `Other chats`
  String get Chat_history_other {
    return Intl.message(
      'Other chats',
      name: 'Chat_history_other',
      desc: '',
      args: [],
    );
  }

  /// `No other chats to switch to.`
  String get Chat_history_switch_empty {
    return Intl.message(
      'No other chats to switch to.',
      name: 'Chat_history_switch_empty',
      desc: '',
      args: [],
    );
  }

  /// `Search titles`
  String get Chat_history_search_titles {
    return Intl.message(
      'Search titles',
      name: 'Chat_history_search_titles',
      desc: '',
      args: [],
    );
  }

  /// `Select chats`
  String get Chat_history_select {
    return Intl.message(
      'Select chats',
      name: 'Chat_history_select',
      desc: '',
      args: [],
    );
  }

  /// `Select all listed chats`
  String get Chat_history_select_all {
    return Intl.message(
      'Select all listed chats',
      name: 'Chat_history_select_all',
      desc: '',
      args: [],
    );
  }

  /// `{count} selected`
  String Chat_history_selected(int count) {
    return Intl.message(
      '$count selected',
      name: 'Chat_history_selected',
      desc: '',
      args: [count],
    );
  }

  /// `Archive selected chats?`
  String get Chat_history_archive_confirm {
    return Intl.message(
      'Archive selected chats?',
      name: 'Chat_history_archive_confirm',
      desc: '',
      args: [],
    );
  }

  /// `Restore selected chats?`
  String get Chat_history_restore_confirm {
    return Intl.message(
      'Restore selected chats?',
      name: 'Chat_history_restore_confirm',
      desc: '',
      args: [],
    );
  }

  /// `Selected chats ({count}) will move to Archived. You can restore them there.`
  String Chat_history_archive_help(int count) {
    return Intl.message(
      'Selected chats ($count) will move to Archived. You can restore them there.',
      name: 'Chat_history_archive_help',
      desc: '',
      args: [count],
    );
  }

  /// `Selected chats ({count}) will return to your chat history.`
  String Chat_history_restore_help(int count) {
    return Intl.message(
      'Selected chats ($count) will return to your chat history.',
      name: 'Chat_history_restore_help',
      desc: '',
      args: [count],
    );
  }

  /// `Archived {count}`
  String Chat_history_archived_count(int count) {
    return Intl.message(
      'Archived $count',
      name: 'Chat_history_archived_count',
      desc: '',
      args: [count],
    );
  }

  /// `Restored {count}`
  String Chat_history_restored_count(int count) {
    return Intl.message(
      'Restored $count',
      name: 'Chat_history_restored_count',
      desc: '',
      args: [count],
    );
  }

  /// `{count} unchanged. Review your selection and try again.`
  String Chat_history_incomplete(int count) {
    return Intl.message(
      '$count unchanged. Review your selection and try again.',
      name: 'Chat_history_incomplete',
      desc: '',
      args: [count],
    );
  }

  /// `The current reply will stop.`
  String get Chat_history_interrupt {
    return Intl.message(
      'The current reply will stop.',
      name: 'Chat_history_interrupt',
      desc: '',
      args: [],
    );
  }

  /// `Stop the reply and switch chats?`
  String get Chat_history_switch_confirm {
    return Intl.message(
      'Stop the reply and switch chats?',
      name: 'Chat_history_switch_confirm',
      desc: '',
      args: [],
    );
  }

  /// `Stop and switch`
  String get Chat_history_switch_action {
    return Intl.message(
      'Stop and switch',
      name: 'Chat_history_switch_action',
      desc: '',
      args: [],
    );
  }

  /// `Moving these chats will also unpin {count}.`
  String Chat_history_move_unpin(int count) {
    return Intl.message(
      'Moving these chats will also unpin $count.',
      name: 'Chat_history_move_unpin',
      desc: '',
      args: [count],
    );
  }

  /// `Move and unpin`
  String get Chat_history_move_confirm {
    return Intl.message(
      'Move and unpin',
      name: 'Chat_history_move_confirm',
      desc: '',
      args: [],
    );
  }

  /// `Loaded chats: {count}`
  String Chat_history_folder_count(int count) {
    return Intl.message(
      'Loaded chats: $count',
      name: 'Chat_history_folder_count',
      desc: '',
      args: [count],
    );
  }

  /// `Favorites`
  String get Chat_history_favorites {
    return Intl.message(
      'Favorites',
      name: 'Chat_history_favorites',
      desc: '',
      args: [],
    );
  }

  /// `Add to favorites`
  String get Chat_history_favorite {
    return Intl.message(
      'Add to favorites',
      name: 'Chat_history_favorite',
      desc: '',
      args: [],
    );
  }

  /// `Remove from favorites`
  String get Chat_history_unfavorite {
    return Intl.message(
      'Remove from favorites',
      name: 'Chat_history_unfavorite',
      desc: '',
      args: [],
    );
  }

  /// `Star`
  String get Chat_history_star {
    return Intl.message('Star', name: 'Chat_history_star', desc: '', args: []);
  }

  /// `Unstar`
  String get Chat_history_unstar {
    return Intl.message(
      'Unstar',
      name: 'Chat_history_unstar',
      desc: '',
      args: [],
    );
  }

  /// `No favorites here yet`
  String get Chat_history_empty_favorites {
    return Intl.message(
      'No favorites here yet',
      name: 'Chat_history_empty_favorites',
      desc: '',
      args: [],
    );
  }

  /// `Tap the star beside a chat to save it here on this device.`
  String get Chat_history_favorite_hint {
    return Intl.message(
      'Tap the star beside a chat to save it here on this device.',
      name: 'Chat_history_favorite_hint',
      desc: '',
      args: [],
    );
  }

  /// `Pinned only`
  String get Chat_history_pinned_only {
    return Intl.message(
      'Pinned only',
      name: 'Chat_history_pinned_only',
      desc: '',
      args: [],
    );
  }

  /// `No pinned chats here`
  String get Chat_history_no_pins {
    return Intl.message(
      'No pinned chats here',
      name: 'Chat_history_no_pins',
      desc: '',
      args: [],
    );
  }

  /// `Use the menu beside a chat to pin it to the top.`
  String get Chat_history_no_pins_hint {
    return Intl.message(
      'Use the menu beside a chat to pin it to the top.',
      name: 'Chat_history_no_pins_hint',
      desc: '',
      args: [],
    );
  }

  /// `Labels`
  String get Chat_history_labels {
    return Intl.message(
      'Labels',
      name: 'Chat_history_labels',
      desc: '',
      args: [],
    );
  }

  /// `Edit labels`
  String get Chat_history_label_edit {
    return Intl.message(
      'Edit labels',
      name: 'Chat_history_label_edit',
      desc: '',
      args: [],
    );
  }

  /// `New label`
  String get Chat_history_label_new {
    return Intl.message(
      'New label',
      name: 'Chat_history_label_new',
      desc: '',
      args: [],
    );
  }

  /// `Label name`
  String get Chat_history_label_name {
    return Intl.message(
      'Label name',
      name: 'Chat_history_label_name',
      desc: '',
      args: [],
    );
  }

  /// `Rename label`
  String get Chat_history_label_rename {
    return Intl.message(
      'Rename label',
      name: 'Chat_history_label_rename',
      desc: '',
      args: [],
    );
  }

  /// `Delete label?`
  String get Chat_history_label_delete {
    return Intl.message(
      'Delete label?',
      name: 'Chat_history_label_delete',
      desc: '',
      args: [],
    );
  }

  /// `This removes the label from all chats on this device. Your chats and folders will be kept.`
  String get Chat_history_label_delete_help {
    return Intl.message(
      'This removes the label from all chats on this device. Your chats and folders will be kept.',
      name: 'Chat_history_label_delete_help',
      desc: '',
      args: [],
    );
  }

  /// `A label with this name already exists.`
  String get Chat_history_label_duplicate {
    return Intl.message(
      'A label with this name already exists.',
      name: 'Chat_history_label_duplicate',
      desc: '',
      args: [],
    );
  }

  /// `Choose one or more labels. Changes are saved on this device.`
  String get Chat_history_label_hint {
    return Intl.message(
      'Choose one or more labels. Changes are saved on this device.',
      name: 'Chat_history_label_hint',
      desc: '',
      args: [],
    );
  }

  /// `Favorites and labels are saved on this device for this account.`
  String get Chat_history_labels_local {
    return Intl.message(
      'Favorites and labels are saved on this device for this account.',
      name: 'Chat_history_labels_local',
      desc: '',
      args: [],
    );
  }

  /// `Create a label to group related chats across folders.`
  String get Chat_history_label_empty {
    return Intl.message(
      'Create a label to group related chats across folders.',
      name: 'Chat_history_label_empty',
      desc: '',
      args: [],
    );
  }

  /// `Unlabeled`
  String get Chat_history_unlabeled {
    return Intl.message(
      'Unlabeled',
      name: 'Chat_history_unlabeled',
      desc: '',
      args: [],
    );
  }

  /// `Unfiled`
  String get Chat_history_unfiled {
    return Intl.message(
      'Unfiled',
      name: 'Chat_history_unfiled',
      desc: '',
      args: [],
    );
  }

  /// `All categories`
  String get Chat_history_all_labels {
    return Intl.message(
      'All categories',
      name: 'Chat_history_all_labels',
      desc: '',
      args: [],
    );
  }

  /// `Browse folders`
  String get Chat_history_folder_directory {
    return Intl.message(
      'Browse folders',
      name: 'Chat_history_folder_directory',
      desc: '',
      args: [],
    );
  }

  /// `Move`
  String get Chat_history_move {
    return Intl.message('Move', name: 'Chat_history_move', desc: '', args: []);
  }

  /// `Added to favorites ({count})`
  String Chat_history_favorited_count(int count) {
    return Intl.message(
      'Added to favorites ($count)',
      name: 'Chat_history_favorited_count',
      desc: '',
      args: [count],
    );
  }

  /// `Removed from favorites ({count})`
  String Chat_history_unfavorited_count(int count) {
    return Intl.message(
      'Removed from favorites ($count)',
      name: 'Chat_history_unfavorited_count',
      desc: '',
      args: [count],
    );
  }

  /// `Pinned {count}`
  String Chat_history_pinned_count(int count) {
    return Intl.message(
      'Pinned $count',
      name: 'Chat_history_pinned_count',
      desc: '',
      args: [count],
    );
  }

  /// `Unpinned {count}`
  String Chat_history_unpinned_count(int count) {
    return Intl.message(
      'Unpinned $count',
      name: 'Chat_history_unpinned_count',
      desc: '',
      args: [count],
    );
  }

  /// `Filed {count}`
  String Chat_history_moved_count(int count) {
    return Intl.message(
      'Filed $count',
      name: 'Chat_history_moved_count',
      desc: '',
      args: [count],
    );
  }

  /// `Could not save on this device. Please try again.`
  String get Chat_history_save_error {
    return Intl.message(
      'Could not save on this device. Please try again.',
      name: 'Chat_history_save_error',
      desc: '',
      args: [],
    );
  }

  /// `Search labels`
  String get Chat_history_label_search {
    return Intl.message(
      'Search labels',
      name: 'Chat_history_label_search',
      desc: '',
      args: [],
    );
  }

  /// `Clear filters`
  String get Chat_history_clear_filters {
    return Intl.message(
      'Clear filters',
      name: 'Chat_history_clear_filters',
      desc: '',
      args: [],
    );
  }

  /// `Back up history`
  String get Chat_history_backup {
    return Intl.message(
      'Back up history',
      name: 'Chat_history_backup',
      desc: '',
      args: [],
    );
  }

  /// `All chats in this account, including folders and older pages. Search filters do not apply.`
  String get Chat_history_backup_scope {
    return Intl.message(
      'All chats in this account, including folders and older pages. Search filters do not apply.',
      name: 'Chat_history_backup_scope',
      desc: '',
      args: [],
    );
  }

  /// `Include archived chats`
  String get Chat_history_backup_archived {
    return Intl.message(
      'Include archived chats',
      name: 'Chat_history_backup_archived',
      desc: '',
      args: [],
    );
  }

  /// `Prepare backup`
  String get Chat_history_backup_create {
    return Intl.message(
      'Prepare backup',
      name: 'Chat_history_backup_create',
      desc: '',
      args: [],
    );
  }

  /// `Includes saved reply versions, folders, pins, favorites and labels. Keep this unencrypted JSON file private.`
  String get Chat_history_backup_info {
    return Intl.message(
      'Includes saved reply versions, folders, pins, favorites and labels. Keep this unencrypted JSON file private.',
      name: 'Chat_history_backup_info',
      desc: '',
      args: [],
    );
  }

  /// `Export selection`
  String get Chat_history_export_selection {
    return Intl.message(
      'Export selection',
      name: 'Chat_history_export_selection',
      desc: '',
      args: [],
    );
  }

  /// `More export options`
  String get Chat_history_export_more {
    return Intl.message(
      'More export options',
      name: 'Chat_history_export_more',
      desc: '',
      args: [],
    );
  }

  /// `{count} chats in one file`
  String Chat_history_export_scope(int count) {
    return Intl.message(
      '$count chats in one file',
      name: 'Chat_history_export_scope',
      desc: '',
      args: [count],
    );
  }

  /// `Only the current branch of each chat is included. No public link is created.`
  String get Chat_history_export_info {
    return Intl.message(
      'Only the current branch of each chat is included. No public link is created.',
      name: 'Chat_history_export_info',
      desc: '',
      args: [],
    );
  }

  /// `No drafts or attachment contents. Only file names are included.`
  String get Chat_history_export_exclusions {
    return Intl.message(
      'No drafts or attachment contents. Only file names are included.',
      name: 'Chat_history_export_exclusions',
      desc: '',
      args: [],
    );
  }

  /// `Plain text`
  String get Chat_history_export_text {
    return Intl.message(
      'Plain text',
      name: 'Chat_history_export_text',
      desc: '',
      args: [],
    );
  }

  /// `JSON backup`
  String get Chat_history_export_json {
    return Intl.message(
      'JSON backup',
      name: 'Chat_history_export_json',
      desc: '',
      args: [],
    );
  }

  /// `Prepare file`
  String get Chat_history_export_create {
    return Intl.message(
      'Prepare file',
      name: 'Chat_history_export_create',
      desc: '',
      args: [],
    );
  }

  /// `Finding chats · {count} found`
  String Chat_history_export_searching(int count) {
    return Intl.message(
      'Finding chats · $count found',
      name: 'Chat_history_export_searching',
      desc: '',
      args: [count],
    );
  }

  /// `Reading chats · {done} of {total}`
  String Chat_history_export_loading(int done, int total) {
    return Intl.message(
      'Reading chats · $done of $total',
      name: 'Chat_history_export_loading',
      desc: '',
      args: [done, total],
    );
  }

  /// `Preparing file…`
  String get Chat_history_export_building {
    return Intl.message(
      'Preparing file…',
      name: 'Chat_history_export_building',
      desc: '',
      args: [],
    );
  }

  /// `No chats found in this scope.`
  String get Chat_history_export_empty {
    return Intl.message(
      'No chats found in this scope.',
      name: 'Chat_history_export_empty',
      desc: '',
      args: [],
    );
  }

  /// `Could not load the chat list. Check your connection and try again.`
  String get Chat_history_export_lookup_error {
    return Intl.message(
      'Could not load the chat list. Check your connection and try again.',
      name: 'Chat_history_export_lookup_error',
      desc: '',
      args: [],
    );
  }

  /// `The PDF font is unavailable. Reconnect and retry, or choose Markdown or plain text.`
  String get Chat_history_export_font_error {
    return Intl.message(
      'The PDF font is unavailable. Reconnect and retry, or choose Markdown or plain text.',
      name: 'Chat_history_export_font_error',
      desc: '',
      args: [],
    );
  }

  /// `{count} chats unavailable or empty`
  String Chat_history_export_incomplete(int count) {
    return Intl.message(
      '$count chats unavailable or empty',
      name: 'Chat_history_export_incomplete',
      desc: '',
      args: [count],
    );
  }

  /// `Export {count} available chats only`
  String Chat_history_export_partial(int count) {
    return Intl.message(
      'Export $count available chats only',
      name: 'Chat_history_export_partial',
      desc: '',
      args: [count],
    );
  }

  /// `Change options`
  String get Chat_history_export_change {
    return Intl.message(
      'Change options',
      name: 'Chat_history_export_change',
      desc: '',
      args: [],
    );
  }

  /// `File ready`
  String get Chat_history_export_ready {
    return Intl.message(
      'File ready',
      name: 'Chat_history_export_ready',
      desc: '',
      args: [],
    );
  }

  /// `Chats {chats} · Messages {messages}`
  String Chat_history_export_summary(int chats, int messages) {
    return Intl.message(
      'Chats $chats · Messages $messages',
      name: 'Chat_history_export_summary',
      desc: '',
      args: [chats, messages],
    );
  }

  /// `Preview`
  String get Chat_history_export_preview {
    return Intl.message(
      'Preview',
      name: 'Chat_history_export_preview',
      desc: '',
      args: [],
    );
  }

  /// `Preview of the beginning`
  String get Chat_history_export_preview_start {
    return Intl.message(
      'Preview of the beginning',
      name: 'Chat_history_export_preview_start',
      desc: '',
      args: [],
    );
  }

  /// `File name`
  String get Chat_history_export_name {
    return Intl.message(
      'File name',
      name: 'Chat_history_export_name',
      desc: '',
      args: [],
    );
  }

  /// `Save file`
  String get Chat_history_export_save {
    return Intl.message(
      'Save file',
      name: 'Chat_history_export_save',
      desc: '',
      args: [],
    );
  }

  /// `Share file`
  String get Chat_history_export_share {
    return Intl.message(
      'Share file',
      name: 'Chat_history_export_share',
      desc: '',
      args: [],
    );
  }

  /// `Copy contents`
  String get Chat_history_export_copy {
    return Intl.message(
      'Copy contents',
      name: 'Chat_history_export_copy',
      desc: '',
      args: [],
    );
  }

  /// `File saved`
  String get Chat_history_export_saved {
    return Intl.message(
      'File saved',
      name: 'Chat_history_export_saved',
      desc: '',
      args: [],
    );
  }

  /// `Download requested`
  String get Chat_history_export_download {
    return Intl.message(
      'Download requested',
      name: 'Chat_history_export_download',
      desc: '',
      args: [],
    );
  }

  /// `Cancelled`
  String get Chat_history_export_cancelled {
    return Intl.message(
      'Cancelled',
      name: 'Chat_history_export_cancelled',
      desc: '',
      args: [],
    );
  }

  /// `Your device did not report a sharing result.`
  String get Chat_history_export_unconfirmed {
    return Intl.message(
      'Your device did not report a sharing result.',
      name: 'Chat_history_export_unconfirmed',
      desc: '',
      args: [],
    );
  }

  /// `Shared`
  String get Chat_history_export_shared {
    return Intl.message(
      'Shared',
      name: 'Chat_history_export_shared',
      desc: '',
      args: [],
    );
  }

  /// `Could not save the file. Try a different location.`
  String get Chat_history_export_save_error {
    return Intl.message(
      'Could not save the file. Try a different location.',
      name: 'Chat_history_export_save_error',
      desc: '',
      args: [],
    );
  }

  /// `Could not share. Please try again.`
  String get Chat_history_export_share_error {
    return Intl.message(
      'Could not share. Please try again.',
      name: 'Chat_history_export_share_error',
      desc: '',
      args: [],
    );
  }

  /// `Could not copy. Please try again.`
  String get Chat_history_export_copy_error {
    return Intl.message(
      'Could not copy. Please try again.',
      name: 'Chat_history_export_copy_error',
      desc: '',
      args: [],
    );
  }

  /// `Share link`
  String get Chat_history_share_link {
    return Intl.message(
      'Share link',
      name: 'Chat_history_share_link',
      desc: '',
      args: [],
    );
  }

  /// `Could not create a link. Please try again.`
  String get Chat_history_link_error {
    return Intl.message(
      'Could not create a link. Please try again.',
      name: 'Chat_history_link_error',
      desc: '',
      args: [],
    );
  }

  /// `Public link`
  String get Chat_history_link_public {
    return Intl.message(
      'Public link',
      name: 'Chat_history_link_public',
      desc: '',
      args: [],
    );
  }

  /// `Export a file without a public link`
  String get Chat_history_link_file {
    return Intl.message(
      'Export a file without a public link',
      name: 'Chat_history_link_file',
      desc: '',
      args: [],
    );
  }

  /// `Delete selected chats?`
  String get Chat_history_delete_confirm {
    return Intl.message(
      'Delete selected chats?',
      name: 'Chat_history_delete_confirm',
      desc: '',
      args: [],
    );
  }

  /// `Permanently delete the selected chats ({count}) and their messages? This cannot be undone.`
  String Chat_history_delete_help(int count) {
    return Intl.message(
      'Permanently delete the selected chats ($count) and their messages? This cannot be undone.',
      name: 'Chat_history_delete_help',
      desc: '',
      args: [count],
    );
  }

  /// `Unsent drafts will also be deleted ({count}).`
  String Chat_history_delete_drafts(int count) {
    return Intl.message(
      'Unsent drafts will also be deleted ($count).',
      name: 'Chat_history_delete_drafts',
      desc: '',
      args: [count],
    );
  }

  /// `The selection includes favorites ({count}).`
  String Chat_history_delete_favorites(int count) {
    return Intl.message(
      'The selection includes favorites ($count).',
      name: 'Chat_history_delete_favorites',
      desc: '',
      args: [count],
    );
  }

  /// `Archive instead`
  String get Chat_history_archive_instead {
    return Intl.message(
      'Archive instead',
      name: 'Chat_history_archive_instead',
      desc: '',
      args: [],
    );
  }

  /// `Review all ({count})`
  String Chat_history_review_all(int count) {
    return Intl.message(
      'Review all ($count)',
      name: 'Chat_history_review_all',
      desc: '',
      args: [count],
    );
  }

  /// `Show less`
  String get Chat_history_show_less {
    return Intl.message(
      'Show less',
      name: 'Chat_history_show_less',
      desc: '',
      args: [],
    );
  }

  /// `Permanently deleted {count}`
  String Chat_history_deleted_count(int count) {
    return Intl.message(
      'Permanently deleted $count',
      name: 'Chat_history_deleted_count',
      desc: '',
      args: [count],
    );
  }

  /// `Invert selection`
  String get Chat_history_invert {
    return Intl.message(
      'Invert selection',
      name: 'Chat_history_invert',
      desc: '',
      args: [],
    );
  }

  /// `Clear selection`
  String get Chat_history_clear_selection {
    return Intl.message(
      'Clear selection',
      name: 'Chat_history_clear_selection',
      desc: '',
      args: [],
    );
  }

  /// `Selection options`
  String get Chat_history_selection_menu {
    return Intl.message(
      'Selection options',
      name: 'Chat_history_selection_menu',
      desc: '',
      args: [],
    );
  }

  /// `Show selected only`
  String get Chat_history_selected_only {
    return Intl.message(
      'Show selected only',
      name: 'Chat_history_selected_only',
      desc: '',
      args: [],
    );
  }

  /// `Show full list`
  String get Chat_history_show_list {
    return Intl.message(
      'Show full list',
      name: 'Chat_history_show_list',
      desc: '',
      args: [],
    );
  }

  /// `Deselect favorites and pins`
  String get Chat_history_exclude_saved {
    return Intl.message(
      'Deselect favorites and pins',
      name: 'Chat_history_exclude_saved',
      desc: '',
      args: [],
    );
  }

  /// `Deselect chats with drafts`
  String get Chat_history_exclude_drafts {
    return Intl.message(
      'Deselect chats with drafts',
      name: 'Chat_history_exclude_drafts',
      desc: '',
      args: [],
    );
  }

  /// `Stop`
  String get Chat_history_stop {
    return Intl.message('Stop', name: 'Chat_history_stop', desc: '', args: []);
  }

  /// `Stop after this chat`
  String get Chat_history_stop_after {
    return Intl.message(
      'Stop after this chat',
      name: 'Chat_history_stop_after',
      desc: '',
      args: [],
    );
  }

  /// `Stopped · {count} not processed`
  String Chat_history_stopped_count(int count) {
    return Intl.message(
      'Stopped · $count not processed',
      name: 'Chat_history_stopped_count',
      desc: '',
      args: [count],
    );
  }

  /// `{count} unchanged`
  String Chat_history_failed_count(int count) {
    return Intl.message(
      '$count unchanged',
      name: 'Chat_history_failed_count',
      desc: '',
      args: [count],
    );
  }

  /// `Retry remaining`
  String get Chat_history_retry {
    return Intl.message(
      'Retry remaining',
      name: 'Chat_history_retry',
      desc: '',
      args: [],
    );
  }

  /// `Undo archive`
  String get Chat_history_undo_archive {
    return Intl.message(
      'Undo archive',
      name: 'Chat_history_undo_archive',
      desc: '',
      args: [],
    );
  }

  /// `View archived`
  String get Chat_history_view_archived {
    return Intl.message(
      'View archived',
      name: 'Chat_history_view_archived',
      desc: '',
      args: [],
    );
  }

  /// `Back to chats`
  String get Chat_history_view_history {
    return Intl.message(
      'Back to chats',
      name: 'Chat_history_view_history',
      desc: '',
      args: [],
    );
  }

  /// `Restore a chat to return it to your history.`
  String get Chat_history_archive_info {
    return Intl.message(
      'Restore a chat to return it to your history.',
      name: 'Chat_history_archive_info',
      desc: '',
      args: [],
    );
  }

  /// `Search titles or labels`
  String get Chat_history_archive_search {
    return Intl.message(
      'Search titles or labels',
      name: 'Chat_history_archive_search',
      desc: '',
      args: [],
    );
  }

  /// `Archived ({count})`
  String Chat_history_archive_count(int count) {
    return Intl.message(
      'Archived ($count)',
      name: 'Chat_history_archive_count',
      desc: '',
      args: [count],
    );
  }

  /// `Archiving`
  String get Chat_history_archiving {
    return Intl.message(
      'Archiving',
      name: 'Chat_history_archiving',
      desc: '',
      args: [],
    );
  }

  /// `Deleting`
  String get Chat_history_deleting {
    return Intl.message(
      'Deleting',
      name: 'Chat_history_deleting',
      desc: '',
      args: [],
    );
  }

  /// `Restoring`
  String get Chat_history_restoring {
    return Intl.message(
      'Restoring',
      name: 'Chat_history_restoring',
      desc: '',
      args: [],
    );
  }

  /// `Legacy SwiftComp data`
  String get Legacy_data_title {
    return Intl.message(
      'Legacy SwiftComp data',
      name: 'Legacy_data_title',
      desc: '',
      args: [],
    );
  }

  /// `Export a complete backup of materials and layups saved in the older Mac app. The original values and units are preserved; this backup is separate from the new material library.`
  String get Legacy_data_help {
    return Intl.message(
      'Export a complete backup of materials and layups saved in the older Mac app. The original values and units are preserved; this backup is separate from the new material library.',
      name: 'Legacy_data_help',
      desc: '',
      args: [],
    );
  }

  /// `Export legacy data`
  String get Legacy_data_export {
    return Intl.message(
      'Export legacy data',
      name: 'Legacy_data_export',
      desc: '',
      args: [],
    );
  }

  /// `Legacy SwiftComp data exported.`
  String get Legacy_data_saved {
    return Intl.message(
      'Legacy SwiftComp data exported.',
      name: 'Legacy_data_saved',
      desc: '',
      args: [],
    );
  }

  /// `Could not export legacy data. Your original data has not been changed.`
  String get Legacy_data_failed {
    return Intl.message(
      'Could not export legacy data. Your original data has not been changed.',
      name: 'Legacy_data_failed',
      desc: '',
      args: [],
    );
  }
}

class AppLocalizationDelegate extends LocalizationsDelegate<S> {
  const AppLocalizationDelegate();

  List<Locale> get supportedLocales {
    return const <Locale>[
      Locale.fromSubtags(languageCode: 'en'),
      Locale.fromSubtags(languageCode: 'zh'),
      Locale.fromSubtags(languageCode: 'zh', countryCode: 'HK'),
    ];
  }

  @override
  bool isSupported(Locale locale) => _isSupported(locale);
  @override
  Future<S> load(Locale locale) => S.load(locale);
  @override
  bool shouldReload(AppLocalizationDelegate old) => false;

  bool _isSupported(Locale locale) {
    for (var supportedLocale in supportedLocales) {
      if (supportedLocale.languageCode == locale.languageCode) {
        return true;
      }
    }
    return false;
  }
}
