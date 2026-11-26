import 'material_library.dart';

final exampleLamina =
    builtInMaterials.firstWhere((material) => material.id == 'as4-3501-6');
final exampleFiber =
    builtInMaterials.firstWhere((material) => material.id == 'fiber-as4');
final exampleMatrix =
    builtInMaterials.firstWhere((material) => material.id == 'matrix-3501-6');

const exampleLaminateLayup = '[0/45/-45/90]s';
const examplePlyThicknessMm = 0.125;
