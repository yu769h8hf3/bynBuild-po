import 'package:flutter/material.dart';

class ColorFilterPreset {
  final String id;
  final String name;
  final Color previewColor;
  final List<double>? matrix;

  const ColorFilterPreset({
    required this.id,
    required this.name,
    required this.previewColor,
    required this.matrix,
  });
}

enum FaceFilterType {
  none,
  sunglasses,
  dog,
  crown,
  hearts,
  cat,
  stars,
  butterflies,
}

class FaceFilterPreset {
  final FaceFilterType type;
  final String name;
  final IconData icon;
  final Color accentColor;

  const FaceFilterPreset({
    required this.type,
    required this.name,
    required this.icon,
    required this.accentColor,
  });
}

const List<ColorFilterPreset> colorFilterPresets = [
  ColorFilterPreset(
    id: 'normal',
    name: 'عادي',
    previewColor: Color(0xFFFFFFFF),
    matrix: null,
  ),
  ColorFilterPreset(
    id: 'warm',
    name: 'دافئ',
    previewColor: Color(0xFFFFB74D),
    matrix: [
      1.18, 0.05, 0.0, 0.0, 12,
      0.0, 1.05, 0.0, 0.0, 4,
      0.0, 0.0, 0.86, 0.0, -8,
      0.0, 0.0, 0.0, 1.0, 0,
    ],
  ),
  ColorFilterPreset(
    id: 'cool',
    name: 'بارد',
    previewColor: Color(0xFF4FC3F7),
    matrix: [
      0.90, 0.0, 0.0, 0.0, -6,
      0.0, 1.04, 0.04, 0.0, 4,
      0.05, 0.05, 1.18, 0.0, 14,
      0.0, 0.0, 0.0, 1.0, 0,
    ],
  ),
  ColorFilterPreset(
    id: 'bw',
    name: 'أسود وأبيض',
    previewColor: Color(0xFF9E9E9E),
    matrix: [
      0.33, 0.59, 0.11, 0.0, -10,
      0.33, 0.59, 0.11, 0.0, -10,
      0.33, 0.59, 0.11, 0.0, -10,
      0.0, 0.0, 0.0, 1.0, 0,
    ],
  ),
  ColorFilterPreset(
    id: 'vintage',
    name: 'قديم',
    previewColor: Color(0xFFD7A86E),
    matrix: [
      0.393, 0.769, 0.189, 0.0, 0,
      0.349, 0.686, 0.168, 0.0, 0,
      0.272, 0.534, 0.131, 0.0, 0,
      0.0, 0.0, 0.0, 1.0, 0,
    ],
  ),
  ColorFilterPreset(
    id: 'rose',
    name: 'وردي',
    previewColor: Color(0xFFF48FB1),
    matrix: [
      1.15, 0.05, 0.05, 0.0, 14,
      0.0, 0.96, 0.02, 0.0, 2,
      0.05, 0.0, 1.08, 0.0, 10,
      0.0, 0.0, 0.0, 1.0, 0,
    ],
  ),
  ColorFilterPreset(
    id: 'cinematic',
    name: 'سينمائي',
    previewColor: Color(0xFF26A69A),
    matrix: [
      1.12, 0.0, 0.0, 0.0, -8,
      0.0, 1.02, 0.08, 0.0, -4,
      0.0, 0.08, 1.12, 0.0, 8,
      0.0, 0.0, 0.0, 1.0, 0,
    ],
  ),
  ColorFilterPreset(
    id: 'vivid',
    name: 'زاهي',
    previewColor: Color(0xFFAB47BC),
    matrix: [
      1.25, -0.05, -0.05, 0.0, -5,
      -0.05, 1.25, -0.05, 0.0, -5,
      -0.05, -0.05, 1.25, 0.0, -5,
      0.0, 0.0, 0.0, 1.0, 0,
    ],
  ),
];

const List<FaceFilterPreset> faceFilterPresets = [
  FaceFilterPreset(
    type: FaceFilterType.none,
    name: 'بدون',
    icon: Icons.block_rounded,
    accentColor: Color(0xFFFFFFFF),
  ),
  FaceFilterPreset(
    type: FaceFilterType.dog,
    name: 'جرو',
    icon: Icons.pets_rounded,
    accentColor: Color(0xFFFFCA28),
  ),
  FaceFilterPreset(
    type: FaceFilterType.sunglasses,
    name: 'نظارة',
    icon: Icons.wb_sunny_rounded,
    accentColor: Color(0xFF42A5F5),
  ),
  FaceFilterPreset(
    type: FaceFilterType.crown,
    name: 'تاج',
    icon: Icons.workspace_premium_rounded,
    accentColor: Color(0xFFFFD54F),
  ),
  FaceFilterPreset(
    type: FaceFilterType.hearts,
    name: 'قلوب',
    icon: Icons.favorite_rounded,
    accentColor: Color(0xFFFF5286),
  ),
  FaceFilterPreset(
    type: FaceFilterType.cat,
    name: 'قطة',
    icon: Icons.cruelty_free_rounded,
    accentColor: Color(0xFFF48FB1),
  ),
  FaceFilterPreset(
    type: FaceFilterType.stars,
    name: 'نجوم',
    icon: Icons.auto_awesome_rounded,
    accentColor: Color(0xFF7C4DFF),
  ),
  FaceFilterPreset(
    type: FaceFilterType.butterflies,
    name: 'فراشات',
    icon: Icons.flutter_dash_rounded,
    accentColor: Color(0xFF4DD0E1),
  ),
];
