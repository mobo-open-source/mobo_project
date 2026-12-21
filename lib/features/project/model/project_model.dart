/// A project tag (`project.tags`) with its Odoo colour index.
class ProjectTag {
  final int id;
  final String name;
  final int color;

  ProjectTag({
    required this.id,
    required this.name,
    required this.color,
  });

  /// Restores a tag from JSON produced by [toJson] or from an Odoo tag record.
  factory ProjectTag.fromJson(Map<String, dynamic> json) {
    return ProjectTag(
      id: json['id'],
      name: json['name'] ?? '',
      color: json['color'] ?? 0,
    );
  }

  /// Serialises this tag to a plain map for local caching.
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color};
}

/// A project (`project.project`) as shown in the project list, kanban and detail screens.
///
/// Can be parsed from Odoo's wire format ([ProjectModel.fromOdoo]) or from the
/// local cache format ([ProjectModel.fromJson] / [toJson]).
class ProjectModel {
  final int id;
  final String name;
  final String displayName;
  final DateTime? dateStart;
  /// End date of the project (Odoo's `date` field).
  final DateTime? date; // End date
  final int? userId;
  final int? companyId;
  final String? userName;
  final String? companyName;
  final int? partnerId;
  final String? partnerName;
  final int taskCount;
  final int openTaskCount;
  final String? labelTasks;
  final int color;
  final bool isActive;
  final String? stageName;
  final int? stageId;
  final String? aliasEmail;
  final bool ratingActive;
  /// Number of customer ratings received on this project.
  final int ratingCount;
  final double ratingAvg;
  final bool allowMilestones;
  final int milestoneCount;
  final int milestoneCountReached;
  /// Status key of the latest project update (for example on track or at risk).
  final String? lastUpdateStatus;
  /// Odoo colour index matching [lastUpdateStatus] (the project update status).
  final int lastUpdateColor;
  final String? privacyVisibility;
  final double? percentageSatisfactionProject;
  final DateTime? createDate;
  final List<String> tagNames;
  final List<ProjectTag> tags;

  ProjectModel({
    required this.id,
    required this.name,
    required this.displayName,
    this.dateStart,
    this.date,
    this.userId,
    this.companyId,
    this.userName,
    this.companyName,
    this.partnerId,
    this.partnerName,
    this.taskCount = 0,
    this.openTaskCount = 0,
    this.labelTasks,
    this.color = 0,
    this.isActive = true,
    this.stageName,
    this.stageId,
    this.aliasEmail,
    this.ratingActive = false,
    this.ratingCount = 0,
    this.ratingAvg = 0.0,
    this.allowMilestones = false,
    this.milestoneCount = 0,
    this.milestoneCountReached = 0,
    this.lastUpdateStatus,
    this.lastUpdateColor = 0,
    this.privacyVisibility,
    this.percentageSatisfactionProject,
    this.createDate,
    this.tagNames = const [],
    this.tags = const [],
  });

  /// Returns a new ProjectModel with the supplied fields overridden.
  /// Used by ProjectProvider for optimistic kanban drag-drop updates so
  /// the card stays in the dropped column while the server write is in
  /// flight (without this, the kanban regroups from stale data and the
  /// card snaps back).
  ProjectModel copyWith({
    int? id,
    String? name,
    String? displayName,
    int? stageId,
    String? stageName,
    String? lastUpdateStatus,
    int? lastUpdateColor,
  }) {
    return ProjectModel(
      id: id ?? this.id,
      name: name ?? this.name,
      displayName: displayName ?? this.displayName,
      dateStart: dateStart,
      date: date,
      userId: userId,
      companyId: companyId,
      userName: userName,
      companyName: companyName,
      partnerId: partnerId,
      partnerName: partnerName,
      taskCount: taskCount,
      openTaskCount: openTaskCount,
      labelTasks: labelTasks,
      color: color,
      isActive: isActive,
      stageName: stageName ?? this.stageName,
      stageId: stageId ?? this.stageId,
      aliasEmail: aliasEmail,
      ratingActive: ratingActive,
      ratingCount: ratingCount,
      ratingAvg: ratingAvg,
      allowMilestones: allowMilestones,
      milestoneCount: milestoneCount,
      milestoneCountReached: milestoneCountReached,
      lastUpdateStatus: lastUpdateStatus ?? this.lastUpdateStatus,
      lastUpdateColor: lastUpdateColor ?? this.lastUpdateColor,
      privacyVisibility: privacyVisibility,
      percentageSatisfactionProject: percentageSatisfactionProject,
      createDate: createDate,
      tagNames: tagNames,
      tags: tags,
    );
  }

  /// Builds a project from an Odoo `search_read` record, unwrapping many2one pairs
  /// such as `user_id`, `company_id`, `partner_id` and `stage_id`.
  factory ProjectModel.fromOdoo(Map<String, dynamic> json) {
    return ProjectModel(
      id: json['id'],
      name: json['name'] ?? '',
      displayName: json['display_name'] ?? json['name'] ?? '',
      dateStart: json['date_start'] != null && json['date_start'] is String
          ? DateTime.tryParse(json['date_start'])
          : null,
      date: json['date'] != null && json['date'] is String
          ? DateTime.tryParse(json['date'])
          : null,
      userId: json['user_id'] is List && (json['user_id'] as List).isNotEmpty
          ? json['user_id'][0]
          : null,
      companyId: json['company_id'] is List && (json['company_id'] as List).isNotEmpty
          ? json['company_id'][0]
          : null,
      userName: json['user_id'] is List && (json['user_id'] as List).length > 1
          ? json['user_id'][1]
          : null,
      companyName: json['company_id'] is List && (json['company_id'] as List).length > 1
          ? json['company_id'][1]
          : null,
      partnerId: json['partner_id'] is List && (json['partner_id'] as List).isNotEmpty
          ? json['partner_id'][0]
          : null,
      partnerName: json['partner_id'] is List && (json['partner_id'] as List).length > 1
          ? json['partner_id'][1]
          : null,
      taskCount: json['task_count'] ?? 0,
      openTaskCount: json['open_task_count'] ?? 0,
      labelTasks: json['label_tasks']?.toString(),
      color: json['color'] ?? 0,
      isActive: json['active'] ?? true,
      stageName: json['stage_id'] is List && (json['stage_id'] as List).length > 1
          ? json['stage_id'][1]
          : null,
      stageId: json['stage_id'] is List && (json['stage_id'] as List).isNotEmpty
          ? json['stage_id'][0]
          : (json['stage_id'] is int ? json['stage_id'] : null),
      aliasEmail: json['alias_email'] == false ? null : json['alias_email'],
      ratingActive: json['rating_active'] ?? ((json['rating_count'] ?? 0) > 0),
      ratingCount: json['rating_count'] ?? 0,
      ratingAvg: (json['rating_avg'] ?? 0.0).toDouble(),
      allowMilestones: json['allow_milestones'] ?? false,
      milestoneCount: json['milestone_count'] ?? 0,
      milestoneCountReached: json['milestone_count_reached'] ?? 0,
      lastUpdateStatus: json['last_update_status']?.toString(),
      lastUpdateColor: json['last_update_color'] ?? 0,
      privacyVisibility: json['privacy_visibility']?.toString(),
      // rating_percentage_satisfaction is -1 when there are no ratings.
      percentageSatisfactionProject: () {
        final v = (json['rating_percentage_satisfaction'] ??
                json['percentage_satisfaction_project'] ??
                0.0)
            .toDouble();
        return v < 0 ? 0.0 : v as double;
      }(),
      createDate: json['create_date'] != null && json['create_date'] is String
          ? DateTime.tryParse(json['create_date'])
          : null,
      tags: json['tags'] != null
          ? List<ProjectTag>.from(
          (json['tags'] as List).map((e) => ProjectTag.fromJson(e)))
          : [],
    );
  }

  /// Serialises this project (camelCase keys) for the offline cache; restore with [ProjectModel.fromJson].
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'displayName': displayName,
      'dateStart': dateStart?.toIso8601String(),
      'date': date?.toIso8601String(),
      'userId': userId,
      'companyId': companyId,
      'userName': userName,
      'companyName': companyName,
      'partnerId': partnerId,
      'partnerName': partnerName,
      'taskCount': taskCount,
      'openTaskCount': openTaskCount,
      'labelTasks': labelTasks,
      'color': color,
      'isActive': isActive,
      'stageName': stageName,
      'stageId': stageId,
      'aliasEmail': aliasEmail,
      'ratingActive': ratingActive,
      'ratingCount': ratingCount,
      'ratingAvg': ratingAvg,
      'allowMilestones': allowMilestones,
      'milestoneCount': milestoneCount,
      'milestoneCountReached': milestoneCountReached,
      'lastUpdateStatus': lastUpdateStatus,
      'lastUpdateColor': lastUpdateColor,
      'privacyVisibility': privacyVisibility,
      'percentageSatisfactionProject': percentageSatisfactionProject,
      'createDate': createDate?.toIso8601String(),
      'tagNames': tagNames,
      'tags': tags.map((t) => {'id': t.id, 'name': t.name, 'color': t.color}).toList(),
    };
  }

  /// Restores a project from the map produced by [toJson].
  factory ProjectModel.fromJson(Map<String, dynamic> json) {
    return ProjectModel(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      dateStart: json['dateStart'] != null ? DateTime.tryParse(json['dateStart'] as String) : null,
      date: json['date'] != null ? DateTime.tryParse(json['date'] as String) : null,
      userId: json['userId'] as int?,
      companyId: json['companyId'] as int?,
      userName: json['userName'] as String?,
      companyName: json['companyName'] as String?,
      partnerId: json['partnerId'] as int?,
      partnerName: json['partnerName'] as String?,
      taskCount: json['taskCount'] as int? ?? 0,
      openTaskCount: json['openTaskCount'] as int? ?? 0,
      labelTasks: json['labelTasks'] as String?,
      color: json['color'] as int? ?? 0,
      isActive: json['isActive'] as bool? ?? true,
      stageName: json['stageName'] as String?,
      stageId: json['stageId'] as int?,
      aliasEmail: json['aliasEmail'] as String?,
      ratingActive: json['ratingActive'] as bool? ?? false,
      ratingCount: json['ratingCount'] as int? ?? 0,
      ratingAvg: (json['ratingAvg'] as num?)?.toDouble() ?? 0.0,
      allowMilestones: json['allowMilestones'] as bool? ?? false,
      milestoneCount: json['milestoneCount'] as int? ?? 0,
      milestoneCountReached: json['milestoneCountReached'] as int? ?? 0,
      lastUpdateStatus: json['lastUpdateStatus'] as String?,
      lastUpdateColor: json['lastUpdateColor'] as int? ?? 0,
      privacyVisibility: json['privacyVisibility'] as String?,
      percentageSatisfactionProject: (json['percentageSatisfactionProject'] as num?)?.toDouble(),
      createDate: json['createDate'] != null ? DateTime.tryParse(json['createDate'] as String) : null,
      tagNames: json['tagNames'] is List ? List<String>.from(json['tagNames']) : [],
      tags: json['tags'] is List
          ? List<ProjectTag>.from((json['tags'] as List).map((e) => ProjectTag.fromJson(e as Map<String, dynamic>)))
          : [],
    );
  }
}
