import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/DescriptionModels.dart';
import '../model/calculator_setup.dart';
import '../model/tool_model.dart';
import 'UDFRC_rules_of_mixture_page.dart';
import 'lamina_engineering_constants_page.dart';
import 'lamina_stress_strain_page.dart';
import 'laminate_3d_properties_page.dart';
import 'laminate_failure_page.dart';
import 'laminate_plate_properties_page.dart';
import 'laminate_stress_strain_page.dart';

Widget buildSavedCalculatorEditor(CalculatorSetup setup) =>
    switch (setup.calculator) {
      CalculatorKind.laminaStressStrain =>
        LaminaStressStrainPage(initialSetup: setup),
      CalculatorKind.laminaEngineeringConstants =>
        LaminaEngineeringConstantsPage(initialSetup: setup),
      CalculatorKind.laminateStressStrain =>
        LaminateStressStrainPage(initialSetup: setup),
      CalculatorKind.laminatePlateProperties =>
        LaminatePlatePropertiesPage(initialSetup: setup),
      CalculatorKind.laminate3DProperties =>
        Laminate3DPropertiesPage(initialSetup: setup),
      CalculatorKind.rulesOfMixture => RulesOfMixturePage(initialSetup: setup),
    };

/// Shared by the home shortcuts and the full calculator directory.
List<Tool> calculatorTools(S strings) => [
      Tool(
        group: ToolGroup.lamina,
        icon: Icons.timeline_rounded,
        title: strings.Lamina_stressstrain,
        summary: strings.Calculator_summary_lamina_stress,
        keywords:
            'lamina stress strain plane thermal CTE 单层板 單層板 应力 应变 應力 應變 热膨胀 熱膨脹',
        description: (context) => DescriptionModels.getDescription(
            DescriptionType.lamina_stress_strain, context),
        page: (_) => const LaminaStressStrainPage(),
        shortcut: true,
      ),
      Tool(
        group: ToolGroup.lamina,
        icon: Icons.rotate_90_degrees_ccw_outlined,
        title: strings.Lamina_engineering_constants,
        summary: strings.Calculator_summary_lamina_constants,
        keywords:
            'lamina engineering constants modulus angle sweep Poisson CTE thermal expansion 单层板 單層板 工程常数 工程常數 模量 模數 泊松比 角度 热膨胀 熱膨脹',
        description: (context) => DescriptionModels.getDescription(
            DescriptionType.lamina_engineering_constants, context),
        page: (_) => const LaminaEngineeringConstantsPage(),
      ),
      Tool(
        group: ToolGroup.laminate,
        icon: Icons.multiline_chart_rounded,
        title: strings.Laminar_stressstrain,
        summary: strings.Calculator_summary_laminate_stress,
        keywords:
            'laminate stress strain ply loads curvature CLT layup 层合板 層合板 铺层 鋪層 应力 应变 應力 應變 载荷 載荷 曲率',
        description: (context) => DescriptionModels.getDescription(
            DescriptionType.laminate_stress_strain, context),
        page: (_) => const LaminateStressStrainPage(),
      ),
      Tool(
        group: ToolGroup.laminate,
        icon: Icons.layers_outlined,
        title: strings.Laminate_plate_properties,
        summary: strings.Calculator_summary_laminate_plate,
        keywords:
            'laminate plate properties ABD matrix stiffness bending coupling flexural layup CLT CTE thermal expansion 层合板 層合板 铺层 鋪層 刚度矩阵 剛度矩陣 弯曲 彎曲 耦合 热膨胀 熱膨脹',
        description: (context) => DescriptionModels.getDescription(
            DescriptionType.Laminate_plate_properties, context),
        page: (_) => const LaminatePlatePropertiesPage(),
        shortcut: true,
      ),
      Tool(
        group: ToolGroup.laminate,
        icon: Icons.view_in_ar_outlined,
        title: strings.Laminate_3D_properties,
        summary: strings.Calculator_summary_laminate_3d,
        keywords:
            'laminate 3D properties stiffness compliance matrix engineering constants 层合板 層合板 三维 三維 刚度矩阵 剛度矩陣 柔度矩阵 柔度矩陣',
        description: (context) => DescriptionModels.getDescription(
            DescriptionType.laminate_3d_properties, context),
        page: (_) => const Laminate3DPropertiesPage(),
      ),
      Tool(
        group: ToolGroup.laminate,
        icon: Icons.health_and_safety_outlined,
        title: strings.Calculator_laminate_failure,
        summary: strings.Calculator_summary_failure,
        keywords:
            'laminate failure strength ratio maximum stress Tsai-Hill Tsai-Wu Hashin FPF 层合板 層合板 失效 强度 強度 最大应力 最大應力',
        description: laminateFailureDescription,
        page: (_) => const LaminateFailurePage(),
        shortcut: true,
      ),
      Tool(
        group: ToolGroup.micromechanics,
        icon: Icons.grain_rounded,
        title: strings.UDFRC_Properties,
        summary: strings.Calculator_summary_mixtures,
        keywords:
            'micromechanics UDFRC fiber matrix volume fraction rule of mixtures Voigt Reuss hybrid ROM 细观力学 細觀力學 纤维 纖維 基体 基體 体积分数 體積分數 混合定则 混合定則',
        description: (context) => DescriptionModels.getDescription(
            DescriptionType.UDFRC_rules_of_mixtures, context),
        page: (_) => const RulesOfMixturePage(),
      ),
    ];
