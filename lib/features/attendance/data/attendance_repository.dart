import 'package:vistora_mobile/core/api/api_client.dart';
import 'package:vistora_mobile/core/api/api_parsing.dart';
import 'package:vistora_mobile/features/attendance/domain/attendance_models.dart';

class AttendanceRepository {
  const AttendanceRepository(this._api);

  final ApiClient _api;

  Future<TodayAttendance> today() async =>
      TodayAttendance.fromResponse(await _api.get('/attendance/me/today'));

  Future<TodayAttendance> setWorkType(int workTypeId) async {
    await _api.post(
      '/attendance/work-type',
      data: {'work_type_id': workTypeId},
    );
    return today();
  }

  Future<List<LateAttendanceRequest>> lateRequests({
    String? status,
    int perPage = 20,
    bool mine = false,
  }) async {
    final response = await _api.get(
      '/attendance/late-requests',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        'perPage': perPage,
        if (mine) 'mine': 1,
      },
    );
    final page = asMap(asMap(response['data'])['items']);
    return asList(
      page['data'],
    ).map((item) => LateAttendanceRequest.fromJson(asMap(item))).toList();
  }

  Future<void> submitLateAttendance({
    required DateTime date,
    required String checkInTime,
    String? checkOutTime,
    required double latitude,
    required double longitude,
    String? reason,
    int? workTypeId,
  }) => _api.post(
    '/attendance/late-requests',
    data: {
      'attendance_date': _date(date),
      'check_in_time': checkInTime,
      'check_out_time': ?checkOutTime,
      'latitude': latitude,
      'longitude': longitude,
      'reason': ?reason,
      'work_type_id': ?workTypeId,
    },
  );

  Future<void> reviewLateAttendance({
    required int requestId,
    required bool approve,
    String? reviewNotes,
  }) => _api.post(
    '/attendance/late-requests/$requestId/${approve ? 'approve' : 'reject'}',
    data: {'review_notes': ?reviewNotes},
  );

  Future<TodayAttendance> punch({
    required bool clockIn,
    required double latitude,
    required double longitude,
    String? locationAddress,
    double? accuracyMeters,
  }) async {
    await _api.post(
      clockIn ? '/attendance/clock-in' : '/attendance/clock-out',
      data: {
        'latitude': latitude,
        'longitude': longitude,
        'location_address': ?locationAddress,
        'accuracy_meters': ?accuracyMeters,
        'client_timestamp': DateTime.now().toUtc().toIso8601String(),
      },
    );
    return today();
  }

  Future<AttendanceCalendar> calendar({
    required int employeeId,
    required int month,
    required int year,
  }) async => AttendanceCalendar.fromResponse(
    await _api.get(
      '/attendance/calendar',
      queryParameters: {
        'employee_id': employeeId,
        'month': month,
        'year': year,
      },
    ),
  );

  Future<void> regularize({
    required int attendanceId,
    required String reason,
  }) => _api.post(
    '/attendance/$attendanceId/regularize',
    data: {'reason': reason},
  );

  Future<AttendanceRoster> roster({
    required DateTime date,
    String? query,
  }) async => AttendanceRoster.fromResponse(
    await _api.get(
      '/attendance',
      queryParameters: {
        'roster': 1,
        'date': _date(date),
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      },
    ),
  );

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}
