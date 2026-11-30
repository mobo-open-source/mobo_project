class TimesheetModel {
  /// Formats decimal hours as "Xh Ym" (matching the mobo field service app's
  /// duration display convention) — rounds total minutes first so a value
  /// like 1.9917h reads "2h" instead of "1h 60m".
  static String formatHours(double hours) {
    final totalMinutes = (hours * 60).round();
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h == 0) return '${m}m';
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }

  final int id;
  final String name;
  final int? projectId;
  final String? projectName;
  final int? taskId;
  final String? taskName;
  final int? userId;
  final String? userName;
  final DateTime date;
  final double unitAmount;
  final String? accountId;
  final String? partnerName;

  // GPS location fields
  final double? latitude;
  final double? longitude;
  final String? locationAddress;

  // Offline sync fields
  final bool isSynced;
  final String? localId;

  // Odoo 18 Read-only status
  final bool readonlyTimesheet;

  // Odoo selection status: 'ongoing' or 'completed' (required on the model)
  final String status;

  TimesheetModel({
    required this.id,
    required this.name,
    this.projectId,
    this.projectName,
    this.taskId,
    this.taskName,
    this.userId,
    this.userName,
    required this.date,
    required this.unitAmount,
    this.accountId,
    this.partnerName,
    this.latitude,
    this.longitude,
    this.locationAddress,
    this.isSynced = true,
    this.localId,
    this.readonlyTimesheet = false,
    this.status = 'ongoing',
  });

  static const Map<String, String> statusLabels = {
    'ongoing': 'Ongoing',
    'completed': 'Completed',
  };

  String get statusLabel => statusLabels[status] ?? 'Ongoing';

  factory TimesheetModel.fromOdoo(Map<String, dynamic> json) {
    return TimesheetModel(
      id: json['id'],
      name: json['name'] ?? '',
      projectId: json['project_id'] is List && (json['project_id'] as List).isNotEmpty
          ? json['project_id'][0]
          : null,
      projectName: json['project_id'] is List && (json['project_id'] as List).length > 1
          ? json['project_id'][1]
          : null,
      taskId: json['task_id'] is List && (json['task_id'] as List).isNotEmpty
          ? json['task_id'][0]
          : null,
      taskName: json['task_id'] is List && (json['task_id'] as List).length > 1
          ? json['task_id'][1]
          : null,
      userId: json['user_id'] is List && (json['user_id'] as List).isNotEmpty
          ? json['user_id'][0]
          : null,
      userName: json['user_id'] is List && (json['user_id'] as List).length > 1
          ? json['user_id'][1]
          : null,
      date: json['date'] != null ? DateTime.parse(json['date']) : DateTime.now(),
      unitAmount: (json['unit_amount'] ?? 0.0).toDouble(),
      accountId: json['account_id'] is bool ? null : json['account_id']?.toString(),
      partnerName: json['partner_id'] is List && (json['partner_id'] as List).length > 1
          ? json['partner_id'][1]
          : null,
      isSynced: true,
      readonlyTimesheet: json['readonly_timesheet'] ?? false,
      status: json['status'] is String ? json['status'] : 'ongoing',
    );
  }

  factory TimesheetModel.fromLocalJson(Map<String, dynamic> json) {
    return TimesheetModel(
      id: json['id'] ?? 0,
      name: json['name'] ?? '',
      projectId: json['project_id'],
      projectName: json['project_name'],
      taskId: json['task_id'],
      taskName: json['task_name'],
      userId: json['user_id'],
      userName: json['user_name'],
      date: json['date'] != null ? DateTime.parse(json['date']) : DateTime.now(),
      unitAmount: (json['unit_amount'] ?? 0.0).toDouble(),
      latitude: json['latitude']?.toDouble(),
      longitude: json['longitude']?.toDouble(),
      locationAddress: json['location_address'],
      isSynced: json['is_synced'] ?? false,
      localId: json['local_id'],
      readonlyTimesheet: json['readonly_timesheet'] ?? false,
      status: json['status'] is String ? json['status'] : 'ongoing',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'project_id': projectId,
      'project_name': projectName,
      'task_id': taskId,
      'task_name': taskName,
      'user_id': userId,
      'user_name': userName,
      'date': date.toIso8601String().substring(0, 10),
      'unit_amount': unitAmount,
      'latitude': latitude,
      'longitude': longitude,
      'location_address': locationAddress,
      'is_synced': isSynced,
      'local_id': localId,
      'readonly_timesheet': readonlyTimesheet,
      'status': status,
    };
  }

  TimesheetModel copyWith({
    int? id,
    String? name,
    int? projectId,
    String? projectName,
    int? taskId,
    String? taskName,
    int? userId,
    String? userName,
    DateTime? date,
    double? unitAmount,
    String? accountId,
    String? partnerName,
    double? latitude,
    double? longitude,
    String? locationAddress,
    bool? isSynced,
    String? localId,
    bool? readonlyTimesheet,
    String? status,
  }) {
    return TimesheetModel(
      id: id ?? this.id,
      name: name ?? this.name,
      projectId: projectId ?? this.projectId,
      projectName: projectName ?? this.projectName,
      taskId: taskId ?? this.taskId,
      taskName: taskName ?? this.taskName,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      date: date ?? this.date,
      unitAmount: unitAmount ?? this.unitAmount,
      accountId: accountId ?? this.accountId,
      partnerName: partnerName ?? this.partnerName,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      locationAddress: locationAddress ?? this.locationAddress,
      isSynced: isSynced ?? this.isSynced,
      localId: localId ?? this.localId,
      readonlyTimesheet: readonlyTimesheet ?? this.readonlyTimesheet,
      status: status ?? this.status,
    );
  }

  /// "Xh Ym" display form of [unitAmount], e.g. "1h 30m".
  String get formattedUnitAmount => formatHours(unitAmount);
}
