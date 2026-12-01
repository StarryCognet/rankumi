import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// 分级档位。颜色用 ARGB int，方便直接塞进 JSON。
class Tier {
  Tier({String? id, required this.name, required this.colorValue})
    : id = id ?? _uuid.v4();

  final String id;
  String name;
  int colorValue;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'colorValue': colorValue,
  };

  factory Tier.fromJson(Map<String, dynamic> json) => Tier(
    id: json['id'] as String?,
    name: json['name'] as String? ?? '未命名',
    colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF868E96,
  );

  Tier copy() => Tier(id: id, name: name, colorValue: colorValue);

  static List<Tier> defaults() => [
    Tier(name: 'S', colorValue: 0xFFFF6B6B),
    Tier(name: 'A', colorValue: 0xFFFFA94D),
    Tier(name: 'B', colorValue: 0xFFFFD43B),
    Tier(name: 'C', colorValue: 0xFF69DB7C),
    Tier(name: 'D', colorValue: 0xFF4DABF7),
  ];

  /// 从夯到拉：给不想自己命名档位的人一个现成方案。
  static List<Tier> memePreset() => [
    Tier(name: '夯', colorValue: 0xFFFF6B6B),
    Tier(name: '顶级', colorValue: 0xFFFF922B),
    Tier(name: '人上人', colorValue: 0xFFFFD43B),
    Tier(name: '一般', colorValue: 0xFF69DB7C),
    Tier(name: '拉', colorValue: 0xFF868E96),
  ];
}
