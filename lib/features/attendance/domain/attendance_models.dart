import 'package:vistora_mobile/core/api/api_parsing.dart';

bool _canViewHours(Map<String, dynamic> json) {
  final value = json['canViewWorkedHours'] ?? json['can_view_worked_hours'];
  return value == null || value == true || value == 1 || value == '1';
}

class AttendanceRecord {
  const AttendanceRecord({
    required this.id,
    required this.employeeId,
    required this.status,
    required this.workedMinutes,
    this.date,
    this.checkInAt,
    this.checkOutAt,
    this.isLive = false,
    this.geofenceStatus = false,
    this.workType,
    this.workTypeId,
    this.isLateEntry = false,
  });

  final int id;
  final int employeeId;
  final String status;
  final int workedMinutes;
  final DateTime? date;
  final DateTime? checkInAt;
  final DateTime? checkOutAt;
  final bool isLive;
  final bool geofenceStatus;
  final String? workType;
  final int? workTypeId;
  final bool isLateEntry;

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) =>
      AttendanceRecord(
        id: asInt(json['id']),
        employeeId: asInt(json['employee_id']),
        status: json['status']?.toString() ?? 'unknown',
        workedMinutes: asInt(
          json['worked_minutes_live'] ?? json['worked_minutes'],
        ),
        date: asDateTime(json['attendance_date']),
        checkInAt: asDateTime(json['check_in_at']),
        checkOutAt: asDateTime(json['check_out_at']),
        isLive: json['is_live'] == true,
        geofenceStatus: json['geofence_status'] == true,
        workType: _workTypeName(json['work_type']),
        workTypeId: json['attendance_work_type_id'] == null
            ? null
            : asInt(json['attendance_work_type_id']),
        isLateEntry: json['is_late_entry'] == true,
      );
}

String? _workTypeName(dynamic value) {
  if (value is Map) return asNullableString(asMap(value)['name']);
  return asNullableString(value);
}

class AttendanceWorkTypeOption {
  const AttendanceWorkTypeOption({required this.id, required this.name});
  final int id;
  final String name;

  factory AttendanceWorkTypeOption.fromJson(Map<String, dynamic> json) =>
      AttendanceWorkTypeOption(
        id: asInt(json['id']),
        name: json['name']?.toString() ?? 'Work type',
      );
}

class GeofenceInfo {
  const GeofenceInfo({
    required this.enabled,
    this.inside,
    this.distanceMeters,
    this.radiusMeters,
  });

  final bool enabled;
  final bool? inside;
  final double? distanceMeters;
  final double? radiusMeters;

  factory GeofenceInfo.fromJson(Map<String, dynamic> json) => GeofenceInfo(
    enabled: json['enabled'] == true,
    inside: json['inside'] as bool?,
    distanceMeters: json['distance_meters'] == null
        ? null
        : asDouble(json['distance_meters']),
    radiusMeters: json['radius_meters'] == null
        ? null
        : asDouble(json['radius_meters']),
  );
}

class TodayAttendance {
  const TodayAttendance({
    required this.canClockIn,
    required this.canClockOut,
    required this.serverTime,
    required this.geofence,
    this.canViewWorkedHours = true,
    this.attendance,
    this.workTypeRequired = false,
    this.attendanceWorkTypesEnabled = false,
    this.attendanceWorkTypes = const [],
    this.previousAttendanceEnabled = false,
    this.lateAttendanceAutoApprove = false,
  });

  final bool canClockIn;
  final bool canClockOut;
  final DateTime? serverTime;
  final GeofenceInfo geofence;
  final bool canViewWorkedHours;
  final AttendanceRecord? attendance;
  final bool workTypeRequired;
  final bool attendanceWorkTypesEnabled;
  final List<AttendanceWorkTypeOption> attendanceWorkTypes;
  final bool previousAttendanceEnabled;
  final bool lateAttendanceAutoApprove;

  factory TodayAttendance.fromResponse(Map<String, dynamic> response) {
    final data = asMap(response['data']);
    final attendance = data['attendance'];
    return TodayAttendance(
      canClockIn: data['canClockIn'] == true,
      canClockOut: data['canClockOut'] == true,
      serverTime: asDateTime(data['serverTime']),
      geofence: GeofenceInfo.fromJson(asMap(data['geofence'])),
      canViewWorkedHours: _canViewHours(data),
      attendance: attendance is Map
          ? AttendanceRecord.fromJson(asMap(attendance))
          : null,
      workTypeRequired: data['workTypeRequired'] == true,
      attendanceWorkTypesEnabled: data['attendanceWorkTypesEnabled'] == true,
      attendanceWorkTypes: asList(
        data['attendanceWorkTypes'],
      ).map((item) => AttendanceWorkTypeOption.fromJson(asMap(item))).toList(),
      previousAttendanceEnabled: data['previousAttendanceEnabled'] == true,
      lateAttendanceAutoApprove: data['lateAttendanceAutoApprove'] == true,
    );
  }
}

class AttendanceDay {
  const AttendanceDay({
    required this.id,
    required this.date,
    required this.day,
    required this.weekday,
    required this.status,
    required this.workedMinutes,
    this.checkInAt,
    this.checkOutAt,
    this.leaveName,
    this.holidayName,
    this.latitude,
    this.longitude,
    this.locationAddress,
    this.checkOutLatitude,
    this.checkOutLongitude,
    this.checkOutLocationAddress,
    this.canViewWorkedHours = true,
    this.workType,
    this.isLateEntry = false,
  });

  final int? id;
  final DateTime date;
  final int day;
  final String weekday;
  final String? status;
  final int workedMinutes;
  final DateTime? checkInAt;
  final DateTime? checkOutAt;
  final String? leaveName;
  final String? holidayName;
  final double? latitude;
  final double? longitude;
  final String? locationAddress;
  final double? checkOutLatitude;
  final double? checkOutLongitude;
  final String? checkOutLocationAddress;
  final bool canViewWorkedHours;
  final String? workType;
  final bool isLateEntry;

  factory AttendanceDay.fromJson(Map<String, dynamic> json) => AttendanceDay(
    id: json['id'] == null ? null : asInt(json['id']),
    date: asDateTime(json['date']) ?? DateTime.now(),
    day: asInt(json['day']),
    weekday: json['weekday']?.toString() ?? '',
    status: asNullableString(json['status']),
    workedMinutes: asInt(json['worked_minutes']),
    canViewWorkedHours: _canViewHours(json),
    checkInAt: asDateTime(json['check_in_at']),
    checkOutAt: asDateTime(json['check_out_at']),
    leaveName: asNullableString(json['leave_name']),
    holidayName: asNullableString(json['holiday_name']),
    latitude: json['latitude'] == null ? null : asDouble(json['latitude']),
    longitude: json['longitude'] == null ? null : asDouble(json['longitude']),
    locationAddress: asNullableString(json['location_address']),
    checkOutLatitude: json['check_out_latitude'] == null
        ? null
        : asDouble(json['check_out_latitude']),
    checkOutLongitude: json['check_out_longitude'] == null
        ? null
        : asDouble(json['check_out_longitude']),
    checkOutLocationAddress: asNullableString(
      json['check_out_location_address'],
    ),
    workType: _workTypeName(json['work_type']),
    isLateEntry: json['is_late_entry'] == true,
  );
}

class AttendanceCalendar {
  const AttendanceCalendar({required this.days, required this.summary});

  final List<AttendanceDay> days;
  final Map<String, int> summary;

  factory AttendanceCalendar.fromResponse(Map<String, dynamic> response) {
    final data = asMap(response['data']);
    final rawSummary = asMap(data['summary']);
    return AttendanceCalendar(
      days: asList(
        data['days'],
      ).map((item) => AttendanceDay.fromJson(asMap(item))).toList(),
      summary: rawSummary.map((key, value) => MapEntry(key, asInt(value))),
    );
  }
}

class AttendanceRosterItem {
  const AttendanceRosterItem({
    required this.employeeId,
    required this.employeeName,
    required this.employeeCode,
    required this.status,
    required this.workedMinutes,
    this.employeeEmail,
    this.employeeMobile,
    this.checkInAt,
    this.checkOutAt,
    this.latitude,
    this.longitude,
    this.locationAddress,
    this.checkOutLatitude,
    this.checkOutLongitude,
    this.checkOutLocationAddress,
    this.isLive = false,
    this.canViewWorkedHours = true,
    this.workType,
    this.isLateEntry = false,
  });

  final int employeeId;
  final String employeeName;
  final String employeeCode;
  final String? employeeEmail;
  final String? employeeMobile;
  final String status;
  final int workedMinutes;
  final DateTime? checkInAt;
  final DateTime? checkOutAt;
  final double? latitude;
  final double? longitude;
  final String? locationAddress;
  final double? checkOutLatitude;
  final double? checkOutLongitude;
  final String? checkOutLocationAddress;
  final bool isLive;
  final bool canViewWorkedHours;
  final String? workType;
  final bool isLateEntry;

  factory AttendanceRosterItem.fromJson(Map<String, dynamic> json) {
    final employee = asMap(json['employee']);
    final name =
        '${employee['first_name'] ?? ''} ${employee['last_name'] ?? ''}'.trim();
    return AttendanceRosterItem(
      employeeId: asInt(json['employee_id']),
      employeeName: name.isEmpty ? 'Employee' : name,
      employeeCode: employee['emp_code']?.toString() ?? '—',
      employeeEmail: asNullableString(employee['work_email']),
      employeeMobile: asNullableString(employee['mobile']),
      status: json['status']?.toString() ?? 'absent',
      workedMinutes: asInt(json['worked_minutes']),
      checkInAt: asDateTime(json['check_in_at']),
      checkOutAt: asDateTime(json['check_out_at']),
      latitude: json['latitude'] == null ? null : asDouble(json['latitude']),
      longitude: json['longitude'] == null ? null : asDouble(json['longitude']),
      locationAddress: asNullableString(json['location_address']),
      checkOutLatitude: json['check_out_latitude'] == null
          ? null
          : asDouble(json['check_out_latitude']),
      checkOutLongitude: json['check_out_longitude'] == null
          ? null
          : asDouble(json['check_out_longitude']),
      checkOutLocationAddress: asNullableString(
        json['check_out_location_address'],
      ),
      isLive: json['is_live'] == true,
      canViewWorkedHours: _canViewHours(json),
      workType: _workTypeName(json['work_type']),
      isLateEntry: json['is_late_entry'] == true,
    );
  }
}

class LateAttendanceRequest {
  const LateAttendanceRequest({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.employeeCode,
    required this.attendanceDate,
    required this.status,
    required this.latitude,
    required this.longitude,
    this.checkInAt,
    this.checkOutAt,
    this.reason,
    this.reviewNotes,
    this.workType,
  });

  final int id;
  final int employeeId;
  final String employeeName;
  final String employeeCode;
  final DateTime attendanceDate;
  final String status;
  final DateTime? checkInAt;
  final DateTime? checkOutAt;
  final double latitude;
  final double longitude;
  final String? reason;
  final String? reviewNotes;
  final String? workType;

  factory LateAttendanceRequest.fromJson(Map<String, dynamic> json) {
    final employee = asMap(json['employee']);
    final name =
        '${employee['first_name'] ?? ''} ${employee['last_name'] ?? ''}'.trim();
    return LateAttendanceRequest(
      id: asInt(json['id']),
      employeeId: asInt(json['employee_id']),
      employeeName: name.isEmpty ? 'Employee' : name,
      employeeCode: employee['emp_code']?.toString() ?? '',
      attendanceDate: asDateTime(json['attendance_date']) ?? DateTime.now(),
      status: json['status']?.toString() ?? 'pending',
      checkInAt: asDateTime(json['check_in_at']),
      checkOutAt: asDateTime(json['check_out_at']),
      latitude: asDouble(json['latitude']),
      longitude: asDouble(json['longitude']),
      reason: asNullableString(json['reason']),
      reviewNotes: asNullableString(json['review_notes']),
      workType: _workTypeName(json['work_type']),
    );
  }
}

class AttendanceRoster {
  const AttendanceRoster({required this.items, required this.summary});
  final List<AttendanceRosterItem> items;
  final Map<String, int> summary;

  factory AttendanceRoster.fromResponse(Map<String, dynamic> response) {
    final data = asMap(response['data']);
    return AttendanceRoster(
      items: asList(
        data['items'],
      ).map((item) => AttendanceRosterItem.fromJson(asMap(item))).toList(),
      summary: asMap(
        data['summary'],
      ).map((key, value) => MapEntry(key, asInt(value))),
    );
  }
}
