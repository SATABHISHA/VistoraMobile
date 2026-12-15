import 'package:vistora_mobile/core/api/api_parsing.dart';

class MrOption {
  const MrOption({required this.id, required this.name, this.code});

  final int id;
  final String name;
  final String? code;

  factory MrOption.fromJson(Map<String, dynamic> json) => MrOption(
    id: asInt(json['id']),
    name: (json['name'] ?? json['label'] ?? json['doctor_name'] ?? '')
        .toString(),
    code: asNullableString(json['code'] ?? json['emp_code']),
  );
}

class MrEmployeeOption extends MrOption {
  const MrEmployeeOption({
    required super.id,
    required super.name,
    super.code,
    this.stateId,
    this.branchId,
    this.businessUnitId,
  });

  final int? stateId;
  final int? branchId;
  final int? businessUnitId;

  factory MrEmployeeOption.fromJson(Map<String, dynamic> json) {
    final first = json['first_name']?.toString() ?? '';
    final last = json['last_name']?.toString() ?? '';
    return MrEmployeeOption(
      id: asInt(json['id']),
      name: ('$first $last').trim().isEmpty
          ? (json['name']?.toString() ?? 'Employee')
          : ('$first $last').trim(),
      code: asNullableString(json['emp_code']),
      stateId: _nullableInt(json['state_id']),
      branchId: _nullableInt(json['branch_id']),
      businessUnitId: _nullableInt(json['business_unit_id']),
    );
  }
}

class MrSettings {
  const MrSettings({
    this.maxLocationsPerDoctor = 2,
    this.autoConfirmVisitReports = false,
    this.supervisorCanAssignSelf = false,
    this.employeeCanAssignSelf = false,
    this.restrictEmployeeSupervisorToState = false,
    this.expenseDutySettings = const {
      'hq': MrExpenseDutySettings(),
      'ex_hq': MrExpenseDutySettings(),
      'outstation': MrExpenseDutySettings(),
      'miscellaneous': MrExpenseDutySettings(
        fields: {
          'area_covered': false,
          'mode_of_travel': false,
          'travel_from': false,
          'travel_to': false,
          'distance_km': false,
          'fare_amount': false,
          'courier_charges': false,
          'other_doctor_expenses': true,
          'remarks': true,
        },
      ),
    },
  });

  final int maxLocationsPerDoctor;
  final bool autoConfirmVisitReports;
  final bool supervisorCanAssignSelf;
  final bool employeeCanAssignSelf;
  final bool restrictEmployeeSupervisorToState;
  final Map<String, MrExpenseDutySettings> expenseDutySettings;

  MrExpenseDutySettings expenseForDuty(String duty) =>
      expenseDutySettings[duty] ?? const MrExpenseDutySettings();

  factory MrSettings.fromJson(Map<String, dynamic> json) => MrSettings(
    maxLocationsPerDoctor: asInt(
      json['max_locations_per_doctor'],
      2,
    ).clamp(1, 50),
    autoConfirmVisitReports: json['auto_confirm_visit_reports'] == true,
    supervisorCanAssignSelf: json['supervisor_can_assign_self'] == true,
    employeeCanAssignSelf: json['employee_can_assign_self'] == true,
    restrictEmployeeSupervisorToState:
        json['restrict_employee_supervisor_to_state'] == true,
    expenseDutySettings: {
      for (final duty in const ['hq', 'ex_hq', 'outstation', 'miscellaneous'])
        duty: MrExpenseDutySettings.fromJson(
          asMap(asMap(json['expense_duty_settings'])[duty]),
          miscellaneous: duty == 'miscellaneous',
        ),
    },
  );
}

class MrExpenseDutySettings {
  const MrExpenseDutySettings({
    this.fields = const {},
    this.allowanceAmount = 0,
  });

  final Map<String, bool> fields;
  final double allowanceAmount;

  bool shows(String field) => fields[field] ?? true;

  MrExpenseDutySettings copyWith({
    Map<String, bool>? fields,
    double? allowanceAmount,
  }) => MrExpenseDutySettings(
    fields: fields ?? this.fields,
    allowanceAmount: allowanceAmount ?? this.allowanceAmount,
  );

  Map<String, dynamic> toJson() => {
    'fields': {
      for (final field in MrExpenseFields.optional) field: shows(field),
    },
    'allowance_amount': allowanceAmount,
  };

  factory MrExpenseDutySettings.fromJson(
    Map<String, dynamic> json, {
    bool miscellaneous = false,
  }) {
    final fieldsJson = asMap(json['fields']);
    const miscellaneousDefaults = {
      'area_covered': false,
      'mode_of_travel': false,
      'travel_from': false,
      'travel_to': false,
      'distance_km': false,
      'fare_amount': false,
      'courier_charges': false,
      'other_doctor_expenses': true,
      'remarks': true,
    };
    return MrExpenseDutySettings(
      fields: {
        for (final field in MrExpenseFields.optional)
          field: fieldsJson.containsKey(field)
              ? fieldsJson[field] == true
              : miscellaneous
              ? miscellaneousDefaults[field] == true
              : true,
      },
      allowanceAmount: asDouble(json['allowance_amount']),
    );
  }
}

abstract final class MrExpenseFields {
  static const labels = <String, String>{
    'area_covered': 'Area covered',
    'mode_of_travel': 'Mode of travel',
    'travel_from': 'Travel from',
    'travel_to': 'Travel to',
    'distance_km': 'Distance covered (km)',
    'fare_amount': 'Total fare (₹)',
    'courier_charges': 'Courier charges (₹)',
    'other_doctor_expenses': 'Miscellaneous expenses (₹)',
    'remarks': 'Remarks',
  };

  static const optional = [
    'area_covered',
    'mode_of_travel',
    'travel_from',
    'travel_to',
    'distance_km',
    'fare_amount',
    'courier_charges',
    'other_doctor_expenses',
    'remarks',
  ];
}

class MrMetadata {
  const MrMetadata({
    required this.states,
    required this.branches,
    required this.businessUnits,
    required this.employees,
    required this.settings,
    required this.stateRestriction,
  });

  final List<MrOption> states;
  final List<MrOption> branches;
  final List<MrOption> businessUnits;
  final List<MrEmployeeOption> employees;
  final MrSettings settings;
  final MrStateRestriction stateRestriction;

  factory MrMetadata.fromJson(Map<String, dynamic> json) => MrMetadata(
    states: _options(json['states']),
    branches: _options(json['branches']),
    businessUnits: _options(json['businessUnits'] ?? json['business_units']),
    employees: asList(
      json['employees'],
    ).map((item) => MrEmployeeOption.fromJson(asMap(item))).toList(),
    settings: MrSettings.fromJson(asMap(json['settings'])),
    stateRestriction: MrStateRestriction.fromJson(
      asMap(json['state_restriction']),
    ),
  );

  static List<MrOption> _options(Object? value) =>
      asList(value).map((item) => MrOption.fromJson(asMap(item))).toList();
}

class MrStateRestriction {
  const MrStateRestriction({
    this.enabled = false,
    this.appliesToCurrentUser = false,
    this.employeeStateId,
    this.employeeStateName,
    this.stateRequired = false,
    this.canRequestStateAssignment = false,
  });

  final bool enabled;
  final bool appliesToCurrentUser;
  final int? employeeStateId;
  final String? employeeStateName;
  final bool stateRequired;
  final bool canRequestStateAssignment;

  factory MrStateRestriction.fromJson(Map<String, dynamic> json) =>
      MrStateRestriction(
        enabled: json['enabled'] == true,
        appliesToCurrentUser: json['applies_to_current_user'] == true,
        employeeStateId: _nullableInt(json['employee_state_id']),
        employeeStateName: asNullableString(json['employee_state_name']),
        stateRequired: json['state_required'] == true,
        canRequestStateAssignment: json['can_request_state_assignment'] == true,
      );
}

class MrDoctor {
  const MrDoctor({
    required this.id,
    required this.name,
    required this.status,
    required this.locations,
    this.specialization,
    this.phone,
    this.email,
  });

  final int id;
  final String name;
  final String status;
  final String? specialization;
  final String? phone;
  final String? email;
  final List<MrLocation> locations;

  int get locationCount => locations.length;

  factory MrDoctor.fromJson(Map<String, dynamic> json) => MrDoctor(
    id: asInt(json['id']),
    name: json['doctor_name']?.toString() ?? 'Doctor',
    status: json['status']?.toString() ?? 'active',
    specialization: asNullableString(json['specialization']),
    phone: asNullableString(json['phone']),
    email: asNullableString(json['email']),
    locations: asList(
      json['locations'],
    ).map((item) => MrLocation.fromJson(asMap(item))).toList(),
  );
}

class MrLocation {
  const MrLocation({
    required this.id,
    required this.address,
    required this.stateId,
    required this.status,
    this.city,
    this.stateName,
    this.branchId,
    this.branchName,
    this.businessUnitId,
    this.businessUnitName,
    this.latitude,
    this.longitude,
    this.radiusMeters,
    this.doctorNames = const [],
  });

  final int id;
  final String address;
  final String? city;
  final int stateId;
  final String? stateName;
  final int? branchId;
  final String? branchName;
  final int? businessUnitId;
  final String? businessUnitName;
  final double? latitude;
  final double? longitude;
  final int? radiusMeters;
  final String status;
  final List<String> doctorNames;

  bool get hasCoordinates => latitude != null && longitude != null;
  bool get hasGeofence => hasCoordinates && radiusMeters != null;

  factory MrLocation.fromJson(Map<String, dynamic> json) {
    final state = asMap(json['state']);
    final branch = asMap(json['branch']);
    final unit = asMap(json['business_unit'] ?? json['businessUnit']);
    return MrLocation(
      id: asInt(json['id']),
      address: json['address']?.toString() ?? 'Location',
      city: asNullableString(json['city']),
      stateId: asInt(json['state_id'] ?? state['id']),
      stateName: asNullableString(state['name']),
      branchId: _nullableInt(json['branch_id'] ?? branch['id']),
      branchName: asNullableString(branch['name']),
      businessUnitId: _nullableInt(json['business_unit_id'] ?? unit['id']),
      businessUnitName: asNullableString(unit['name']),
      latitude: _nullableDouble(json['latitude']),
      longitude: _nullableDouble(json['longitude']),
      radiusMeters: _nullableInt(json['geofence_radius_meters']),
      status: json['status']?.toString() ?? 'active',
      doctorNames: asList(json['doctors'])
          .map((item) => asMap(item)['doctor_name']?.toString() ?? '')
          .where((name) => name.isNotEmpty)
          .toList(),
    );
  }
}

class MrTerritory {
  const MrTerritory({
    required this.id,
    required this.doctorId,
    required this.stateId,
    required this.branchId,
    required this.businessUnitId,
    required this.isActive,
    this.doctorName,
    this.stateName,
    this.branchName,
    this.businessUnitName,
  });

  final int id;
  final int doctorId;
  final int stateId;
  final int branchId;
  final int businessUnitId;
  final bool isActive;
  final String? doctorName;
  final String? stateName;
  final String? branchName;
  final String? businessUnitName;

  factory MrTerritory.fromJson(Map<String, dynamic> json) {
    final doctor = asMap(json['doctor']);
    final state = asMap(json['state']);
    final branch = asMap(json['branch']);
    final unit = asMap(json['business_unit'] ?? json['businessUnit']);
    return MrTerritory(
      id: asInt(json['id']),
      doctorId: asInt(json['doctor_id'] ?? doctor['id']),
      stateId: asInt(json['state_id'] ?? state['id']),
      branchId: asInt(json['branch_id'] ?? branch['id']),
      businessUnitId: asInt(json['business_unit_id'] ?? unit['id']),
      isActive: json['is_active'] != false && json['is_active'] != 0,
      doctorName: asNullableString(doctor['doctor_name']),
      stateName: asNullableString(state['name']),
      branchName: asNullableString(branch['name']),
      businessUnitName: asNullableString(unit['name']),
    );
  }
}

class MrAssignment {
  const MrAssignment({
    required this.id,
    required this.employeeId,
    required this.doctorId,
    required this.locationId,
    required this.visitDate,
    required this.status,
    required this.visitingStatus,
    required this.location,
    required this.canEdit,
    required this.canDelete,
    required this.geofenceRequired,
    this.territoryId,
    this.employeeName,
    this.employeeCode,
    this.doctorName,
    this.doctorSpecialization,
    this.locationAddress,
    this.instructions,
    this.assignedByName,
    this.report,
  });

  final int id;
  final int employeeId;
  final int doctorId;
  final int locationId;
  final int? territoryId;
  final DateTime visitDate;
  final String status;
  final String visitingStatus;
  final String? employeeName;
  final String? employeeCode;
  final String? doctorName;
  final String? doctorSpecialization;
  final String? locationAddress;
  final String? instructions;
  final String? assignedByName;
  final MrLocation location;
  final bool canEdit;
  final bool canDelete;
  final bool geofenceRequired;
  final MrVisitReport? report;

  factory MrAssignment.fromJson(Map<String, dynamic> json) {
    final employee = asMap(json['employee']);
    final doctor = asMap(json['doctor']);
    final locationJson = asMap(json['location']);
    final reportJson = asMap(json['visit_report'] ?? json['visitReport']);
    final assigner = asMap(json['assigner']);
    final employeeName =
        '${employee['first_name'] ?? ''} ${employee['last_name'] ?? ''}'.trim();
    final location = MrLocation.fromJson(locationJson);
    return MrAssignment(
      id: asInt(json['id']),
      employeeId: asInt(json['employee_id'] ?? employee['id']),
      doctorId: asInt(json['doctor_id'] ?? doctor['id']),
      locationId: asInt(json['location_id'] ?? locationJson['id']),
      territoryId: _nullableInt(json['doctor_territory_id']),
      visitDate: asDateTime(json['visit_date']) ?? DateTime.now(),
      status: json['status']?.toString() ?? 'planned',
      visitingStatus: json['visiting_status']?.toString() ?? 'not visited',
      employeeName: employeeName.isEmpty
          ? asNullableString(employee['name'])
          : employeeName,
      employeeCode: asNullableString(employee['emp_code']),
      doctorName: asNullableString(doctor['doctor_name']),
      doctorSpecialization: asNullableString(doctor['specialization']),
      locationAddress: asNullableString(locationJson['address']),
      instructions: asNullableString(json['instructions']),
      assignedByName: asNullableString(assigner['name']),
      location: location,
      canEdit: json['can_edit'] != false,
      canDelete: json['can_delete'] != false,
      geofenceRequired: json['geofence_required'] == true,
      report: reportJson.isEmpty ? null : MrVisitReport.fromJson(reportJson),
    );
  }
}

class MrVisitReport {
  const MrVisitReport({
    required this.id,
    required this.assignmentId,
    required this.employeeId,
    required this.status,
    required this.submissionCount,
    required this.autoConfirmed,
    this.visitedAt,
    this.submittedAt,
    this.rolledBackAt,
    this.doctorName,
    this.locationAddress,
    this.employeeName,
    this.employeeCode,
    this.notes,
    this.outcome,
    this.reviewNotes,
    this.rollbackNotes,
    this.reviewerName,
    this.rollbackActorName,
    this.checkInSource,
    this.capturedAddress,
    this.latitude,
    this.longitude,
    this.distanceMeters,
    this.accuracyMeters,
  });

  final int id;
  final int assignmentId;
  final int employeeId;
  final String status;
  final int submissionCount;
  final bool autoConfirmed;
  final DateTime? visitedAt;
  final DateTime? submittedAt;
  final DateTime? rolledBackAt;
  final String? doctorName;
  final String? locationAddress;
  final String? employeeName;
  final String? employeeCode;
  final String? notes;
  final String? outcome;
  final String? reviewNotes;
  final String? rollbackNotes;
  final String? reviewerName;
  final String? rollbackActorName;
  final String? checkInSource;
  final String? capturedAddress;
  final double? latitude;
  final double? longitude;
  final double? distanceMeters;
  final double? accuracyMeters;

  bool get hasCoordinates => latitude != null && longitude != null;

  factory MrVisitReport.fromJson(Map<String, dynamic> json) {
    final assignment = asMap(json['assignment']);
    final doctor = asMap(assignment['doctor']);
    final location = asMap(assignment['location']);
    final employee = asMap(json['employee']);
    final reviewer = asMap(json['reviewer']);
    final rollbackActor = asMap(
      json['rollback_actor'] ?? json['rollbackActor'],
    );
    final employeeName =
        '${employee['first_name'] ?? ''} ${employee['last_name'] ?? ''}'.trim();
    return MrVisitReport(
      id: asInt(json['id']),
      assignmentId: asInt(json['assignment_id'] ?? assignment['id']),
      employeeId: asInt(json['employee_id'] ?? employee['id']),
      status: json['status']?.toString() ?? 'draft',
      submissionCount: asInt(json['submission_count']),
      autoConfirmed: json['auto_confirmed'] == true,
      visitedAt: asDateTime(json['visited_at']),
      submittedAt: asDateTime(json['submitted_at']),
      rolledBackAt: asDateTime(json['rolled_back_at']),
      doctorName: asNullableString(doctor['doctor_name']),
      locationAddress: asNullableString(location['address']),
      employeeName: employeeName.isEmpty
          ? asNullableString(employee['name'])
          : employeeName,
      employeeCode: asNullableString(employee['emp_code']),
      notes: asNullableString(json['notes']),
      outcome: asNullableString(json['outcome']),
      reviewNotes: asNullableString(json['review_notes']),
      rollbackNotes: asNullableString(json['rollback_notes']),
      reviewerName: asNullableString(reviewer['name']),
      rollbackActorName: asNullableString(rollbackActor['name']),
      checkInSource: asNullableString(json['check_in_source']),
      capturedAddress: asNullableString(json['captured_address']),
      latitude: _nullableDouble(json['latitude']),
      longitude: _nullableDouble(json['longitude']),
      distanceMeters: _nullableDouble(json['distance_meters']),
      accuracyMeters: _nullableDouble(json['location_accuracy_meters']),
    );
  }
}

class MrExpenseClaim {
  const MrExpenseClaim({
    required this.id,
    required this.employeeId,
    required this.expenseDate,
    required this.dutyType,
    required this.areaCovered,
    required this.travelFrom,
    required this.travelTo,
    required this.allowanceAmount,
    required this.workingAllowanceAmount,
    required this.modeOfTravel,
    required this.distanceKm,
    required this.fareAmount,
    required this.courierCharges,
    required this.otherDoctorExpenses,
    required this.totalAllowance,
    required this.totalExpense,
    required this.status,
    required this.submissionCount,
    required this.canEdit,
    required this.canDelete,
    required this.canSubmit,
    required this.canRollback,
    required this.canReview,
    required this.canRevertReview,
    required this.includedInPayroll,
    this.employeeName,
    this.employeeCode,
    this.designation,
    this.headquarters,
    this.remarks,
    this.reviewNotes,
    this.rollbackNotes,
    this.reviewerName,
    this.submittedAt,
    this.reviewedAt,
    this.rolledBackAt,
    this.totalDoctorsVisited = 0,
    this.totalVisitsRecorded = 0,
    this.visitedDoctors = const [],
    this.workType,
  });

  final int id;
  final int employeeId;
  final DateTime expenseDate;
  final String dutyType;
  final String areaCovered;
  final String travelFrom;
  final String travelTo;
  final double allowanceAmount;
  final double workingAllowanceAmount;
  final String modeOfTravel;
  final double distanceKm;
  final double fareAmount;
  final double courierCharges;
  final double otherDoctorExpenses;
  final double totalAllowance;
  final double totalExpense;
  final String status;
  final int submissionCount;
  final String? employeeName;
  final String? employeeCode;
  final String? designation;
  final String? headquarters;
  final String? remarks;
  final String? reviewNotes;
  final String? rollbackNotes;
  final String? reviewerName;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;
  final DateTime? rolledBackAt;
  final int totalDoctorsVisited;
  final int totalVisitsRecorded;
  final List<MrExpenseVisitedDoctor> visitedDoctors;
  final String? workType;
  final bool canEdit;
  final bool canDelete;
  final bool canSubmit;
  final bool canRollback;
  final bool canReview;
  final bool canRevertReview;
  final bool includedInPayroll;

  String get dutyLabel => switch (dutyType) {
    'ex_hq' => 'EX HQ',
    'outstation' => 'OUTSTATION',
    'miscellaneous' => 'Miscellaneous',
    _ => 'HQ',
  };

  factory MrExpenseClaim.fromJson(Map<String, dynamic> json) {
    final employee = asMap(json['employee']);
    final snapshot = asMap(json['employee_snapshot_json']);
    final designation = asMap(employee['designation']);
    final branch = asMap(employee['branch']);
    final reviewer = asMap(json['reviewer']);
    final relationName =
        [employee['first_name'], employee['middle_name'], employee['last_name']]
            .where((part) => part != null && part.toString().trim().isNotEmpty)
            .join(' ');

    return MrExpenseClaim(
      id: asInt(json['id']),
      employeeId: asInt(json['employee_id'] ?? employee['id']),
      expenseDate: asDateTime(json['expense_date']) ?? DateTime.now(),
      dutyType: json['duty_type']?.toString() ?? 'hq',
      areaCovered: json['area_covered']?.toString() ?? '',
      travelFrom: json['travel_from']?.toString() ?? '',
      travelTo: json['travel_to']?.toString() ?? '',
      allowanceAmount: asDouble(json['allowance_amount']),
      workingAllowanceAmount: asDouble(json['working_allowance_amount']),
      modeOfTravel: json['mode_of_travel']?.toString() ?? '',
      distanceKm: asDouble(json['distance_km']),
      fareAmount: asDouble(json['fare_amount']),
      courierCharges: asDouble(json['courier_charges']),
      otherDoctorExpenses: asDouble(json['other_doctor_expenses']),
      totalAllowance: asDouble(json['total_allowance']),
      totalExpense: asDouble(json['total_expense']),
      status: json['status']?.toString() ?? 'draft',
      submissionCount: asInt(json['submission_count']),
      employeeName: asNullableString(
        snapshot['employee_name'] ??
            (relationName.isEmpty ? null : relationName),
      ),
      employeeCode: asNullableString(
        snapshot['employee_code'] ?? employee['emp_code'],
      ),
      designation: asNullableString(
        snapshot['designation'] ?? designation['name'],
      ),
      headquarters: asNullableString(
        snapshot['headquarters'] ?? branch['name'],
      ),
      remarks: asNullableString(json['remarks']),
      reviewNotes: asNullableString(json['review_notes']),
      rollbackNotes: asNullableString(json['rollback_notes']),
      reviewerName: asNullableString(reviewer['name']),
      submittedAt: asDateTime(json['submitted_at']),
      reviewedAt: asDateTime(json['reviewed_at']),
      rolledBackAt: asDateTime(json['rolled_back_at']),
      totalDoctorsVisited: asInt(json['total_doctors_visited']),
      totalVisitsRecorded: asInt(json['total_visits_recorded']),
      visitedDoctors: asList(
        json['visited_doctors'],
      ).map((item) => MrExpenseVisitedDoctor.fromJson(asMap(item))).toList(),
      workType: asNullableString(json['work_type']),
      canEdit: json['can_edit'] == true,
      canDelete: json['can_delete'] == true,
      canSubmit: json['can_submit'] == true,
      canRollback: json['can_rollback'] == true,
      canReview: json['can_review'] == true,
      canRevertReview: json['can_revert_review'] == true,
      includedInPayroll: json['included_in_payroll'] == true,
    );
  }
}

class MrExpenseVisitedDoctor {
  const MrExpenseVisitedDoctor({
    required this.name,
    this.specialization,
    this.locations = const [],
    this.visitCount = 0,
  });

  final String name;
  final String? specialization;
  final List<String> locations;
  final int visitCount;

  factory MrExpenseVisitedDoctor.fromJson(Map<String, dynamic> json) =>
      MrExpenseVisitedDoctor(
        name: json['doctor_name']?.toString() ?? 'Doctor visit',
        specialization: asNullableString(json['specialization']),
        locations: asList(json['locations'])
            .map((item) => item.toString())
            .where((item) => item.trim().isNotEmpty)
            .toList(),
        visitCount: asList(json['visits']).length,
      );
}

class MrExpenseDutyOption {
  const MrExpenseDutyOption({
    required this.value,
    required this.label,
    required this.allowanceAmount,
  });

  final String value;
  final String label;
  final double allowanceAmount;

  factory MrExpenseDutyOption.fromJson(Map<String, dynamic> json) =>
      MrExpenseDutyOption(
        value: json['value']?.toString() ?? 'hq',
        label: json['label']?.toString() ?? 'HQ',
        allowanceAmount: asDouble(json['allowance_amount']),
      );
}

class MrExpenseDateReadiness {
  const MrExpenseDateReadiness({
    required this.eligible,
    required this.reasonCode,
    required this.message,
    required this.totalReports,
    required this.approvedReports,
    required this.pendingReports,
    required this.totalDoctorsVisited,
    required this.totalVisitsRecorded,
    required this.visitedDoctors,
    this.dutyOptions = const [],
  });

  final bool eligible;
  final String reasonCode;
  final String message;
  final int totalReports;
  final int approvedReports;
  final int pendingReports;
  final int totalDoctorsVisited;
  final int totalVisitsRecorded;
  final List<MrExpenseVisitedDoctor> visitedDoctors;
  final List<MrExpenseDutyOption> dutyOptions;

  factory MrExpenseDateReadiness.fromJson(Map<String, dynamic> json) {
    final summary = asMap(json['visit_summary']);
    return MrExpenseDateReadiness(
      eligible: json['eligible'] == true,
      reasonCode: json['reason_code']?.toString() ?? 'not_ready',
      message: json['message']?.toString() ?? 'Visit reports are not ready.',
      totalReports: asInt(json['total_reports']),
      approvedReports: asInt(json['approved_reports']),
      pendingReports: asInt(json['pending_reports']),
      totalDoctorsVisited: asInt(summary['total_doctors']),
      totalVisitsRecorded: asInt(summary['total_visits']),
      visitedDoctors: asList(
        summary['doctors'],
      ).map((item) => MrExpenseVisitedDoctor.fromJson(asMap(item))).toList(),
      dutyOptions: asList(
        json['duty_options'],
      ).map((item) => MrExpenseDutyOption.fromJson(asMap(item))).toList(),
    );
  }
}

class MrExpenseGenerationReadiness {
  const MrExpenseGenerationReadiness({
    required this.eligible,
    required this.reasonCode,
    required this.message,
    required this.expenseDate,
    required this.totalReports,
    required this.approvedReports,
    required this.pendingReports,
    required this.totalDoctorsVisited,
    required this.totalVisitsRecorded,
    required this.visitedDoctors,
    required this.dutyOptions,
    this.clockedOutAt,
    this.existingClaimStatus,
  });

  final bool eligible;
  final String reasonCode;
  final String message;
  final DateTime? expenseDate;
  final DateTime? clockedOutAt;
  final int totalReports;
  final int approvedReports;
  final int pendingReports;
  final int totalDoctorsVisited;
  final int totalVisitsRecorded;
  final List<MrExpenseVisitedDoctor> visitedDoctors;
  final List<MrExpenseDutyOption> dutyOptions;
  final String? existingClaimStatus;

  factory MrExpenseGenerationReadiness.fromJson(Map<String, dynamic> json) {
    final summary = asMap(json['visit_summary']);
    final existing = asMap(json['existing_claim']);
    return MrExpenseGenerationReadiness(
      eligible: json['eligible'] == true,
      reasonCode: json['reason_code']?.toString() ?? 'not_ready',
      message: json['message']?.toString() ?? 'Daily claim is not ready yet.',
      expenseDate: asDateTime(json['expense_date']),
      clockedOutAt: asDateTime(json['clocked_out_at']),
      totalReports: asInt(json['total_reports']),
      approvedReports: asInt(json['approved_reports']),
      pendingReports: asInt(json['pending_reports']),
      totalDoctorsVisited: asInt(summary['total_doctors']),
      totalVisitsRecorded: asInt(summary['total_visits']),
      visitedDoctors: asList(
        summary['doctors'],
      ).map((item) => MrExpenseVisitedDoctor.fromJson(asMap(item))).toList(),
      dutyOptions: asList(
        json['duty_options'],
      ).map((item) => MrExpenseDutyOption.fromJson(asMap(item))).toList(),
      existingClaimStatus: asNullableString(existing['status']),
    );
  }
}

class MrAuditEvent {
  const MrAuditEvent({
    required this.id,
    required this.action,
    required this.entityType,
    required this.occurredAt,
    this.entityId,
    this.actorName,
    this.actorRole,
    this.employeeName,
    this.employeeCode,
    this.oldValues = const {},
    this.newValues = const {},
  });

  final int id;
  final String action;
  final String entityType;
  final int? entityId;
  final DateTime occurredAt;
  final String? actorName;
  final String? actorRole;
  final String? employeeName;
  final String? employeeCode;
  final Map<String, dynamic> oldValues;
  final Map<String, dynamic> newValues;

  factory MrAuditEvent.fromJson(Map<String, dynamic> json) {
    final actor = asMap(json['actor']);
    final employee = asMap(json['subject_employee'] ?? json['subjectEmployee']);
    final employeeName =
        '${employee['first_name'] ?? ''} ${employee['last_name'] ?? ''}'.trim();
    return MrAuditEvent(
      id: asInt(json['id']),
      action: json['action']?.toString() ?? 'mr.updated',
      entityType: json['entity_type']?.toString() ?? 'MR record',
      entityId: _nullableInt(json['entity_id']),
      occurredAt: asDateTime(json['occurred_at']) ?? DateTime.now(),
      actorName: asNullableString(actor['name']),
      actorRole: asNullableString(json['actor_role']),
      employeeName: employeeName.isEmpty ? null : employeeName,
      employeeCode: asNullableString(employee['emp_code']),
      oldValues: asMap(json['old_values_json']),
      newValues: asMap(json['new_values_json']),
    );
  }
}

int? _nullableInt(Object? value) {
  if (value == null) return null;
  return int.tryParse(value.toString());
}

double? _nullableDouble(Object? value) => switch (value) {
  num number => number.toDouble(),
  String text => double.tryParse(text),
  _ => null,
};
