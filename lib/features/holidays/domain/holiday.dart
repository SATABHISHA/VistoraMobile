import 'package:vistora_mobile/core/api/api_parsing.dart';

class Holiday {
  const Holiday({
    required this.id,
    required this.date,
    required this.name,
    required this.type,
    this.branchId,
    this.branchName,
  });

  final int id;
  final DateTime date;
  final String name;
  final String type;
  final int? branchId;
  final String? branchName;

  factory Holiday.fromJson(Map<String, dynamic> json) => Holiday(
    id: asInt(json['id']),
    date: asDateTime(json['date']) ?? DateTime.now(),
    name: json['name']?.toString() ?? 'Holiday',
    type: json['type']?.toString() ?? 'Company',
    branchId: json['branch_id'] == null ? null : asInt(json['branch_id']),
    branchName: asMap(json['branch'])['name']?.toString(),
  );
}

class HolidayBranch {
  const HolidayBranch({required this.id, required this.name, this.code = ''});

  final int id;
  final String name;
  final String code;

  String get label => code.isEmpty ? name : '$name ($code)';

  factory HolidayBranch.fromJson(Map<String, dynamic> json) => HolidayBranch(
    id: asInt(json['id']),
    name: json['name']?.toString() ?? 'Branch',
    code: json['code']?.toString() ?? '',
  );
}
