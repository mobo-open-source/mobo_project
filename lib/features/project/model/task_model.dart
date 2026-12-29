/// A task tag (`project.tags`) with its Odoo colour index.
class TaskTag {
  final int id;
  final String name;
  final int color;

  TaskTag({required this.id, required this.name, required this.color});

  /// Restores a tag from a cached or Odoo tag map.
  factory TaskTag.fromJson(Map<String, dynamic> json) {
    return TaskTag(
      id: json['id'],
      name: json['name'] ?? '',
      color: json['color'] ?? 0,
    );
  }

  /// Serialises this tag to a plain map for local caching.
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color};
}

/// A task (`project.task`) as used by the task list, kanban, detail and edit screens.
///
/// Covers the fields that differ between Odoo versions (`user_id` vs `user_ids`,
/// `kanban_state` vs `state`), subtasks, dependencies and recurrence.
class TaskModel {
  final int id;
  final String name;
  final int? projectId;
  final String? projectName;
  final int? milestoneId;
  final String? milestoneName;
  final int? customerId;
  final String? customerName;
  final int? companyId;
  final String? companyName;
  final int? userId;
  final String? userName;
  final List<int> userIds;
  final int? stageId;
  final String? stageName;
  final DateTime? dateDeadline;
  final int priority;
  final String kanbanState;
  final String? taskState;
  final String? description;
  final List<String> tagNames;
  final double? allocatedHours;
  final double? effectiveHours;

  // Hierarchical tasks (Subtasks)
  final int? parentId;
  final String? parentName;
  final List<int> childIds;

  // Dependencies
  final List<int> dependOnIds;

  // Recurrence
  final bool isRecurring;
  final int? recurrenceId;
  final String? recurrenceType; // 'daily', 'weekly', 'monthly', 'yearly'
  final int? recurrenceInterval;

  final DateTime? createDate;
  final DateTime? dateAssign;
  final DateTime? dateLastStageUpdate;
  final int? createUid;

  final List<TaskTag> tags;

  TaskModel({
    required this.id,
    required this.name,
    this.projectId,
    this.projectName,
    this.milestoneId,
    this.milestoneName,
    this.customerId,
    this.customerName,
    this.companyId,
    this.companyName,
    this.userId,
    this.userName,
    this.userIds = const [],
    this.stageId,
    this.stageName,
    this.dateDeadline,
    this.priority = 0,
    this.kanbanState = 'normal',
    this.taskState,
    this.description,
    this.parentId,
    this.parentName,
    this.childIds = const [],
    this.dependOnIds = const [],
    this.isRecurring = false,
    this.recurrenceId,
    this.recurrenceType,
    this.recurrenceInterval,
    this.tagNames = const [],
    this.allocatedHours,
    this.effectiveHours,
    this.createDate,
    this.dateAssign,
    this.dateLastStageUpdate,
    this.createUid,
    this.tags = const [],
  });

  /// Returns a copy of this task with the supplied fields replaced.
  TaskModel copyWith({
    int? id,
    String? name,
    int? projectId,
    String? projectName,
    int? milestoneId,
    String? milestoneName,
    int? customerId,
    String? customerName,
    int? companyId,
    String? companyName,
    int? userId,
    String? userName,
    List<int>? userIds,
    int? stageId,
    String? stageName,
    DateTime? dateDeadline,
    int? priority,
    String? kanbanState,
    String? taskState,
    String? description,
    List<String>? tagNames,
    double? allocatedHours,
    double? effectiveHours,
    int? parentId,
    String? parentName,
    List<int>? childIds,
    List<int>? dependOnIds,
    bool? isRecurring,
    int? recurrenceId,
    String? recurrenceType,
    int? recurrenceInterval,
    DateTime? createDate,
    DateTime? dateAssign,
    DateTime? dateLastStageUpdate,
    int? createUid,
    List<TaskTag>? tags,
  }) {
    return TaskModel(
      id: id ?? this.id,
      name: name ?? this.name,
      projectId: projectId ?? this.projectId,
      projectName: projectName ?? this.projectName,
      milestoneId: milestoneId ?? this.milestoneId,
      milestoneName: milestoneName ?? this.milestoneName,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      companyId: companyId ?? this.companyId,
      companyName: companyName ?? this.companyName,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      userIds: userIds ?? this.userIds,
      stageId: stageId ?? this.stageId,
      stageName: stageName ?? this.stageName,
      dateDeadline: dateDeadline ?? this.dateDeadline,
      priority: priority ?? this.priority,
      kanbanState: kanbanState ?? this.kanbanState,
      taskState: taskState ?? this.taskState,
      description: description ?? this.description,
      tagNames: tagNames ?? this.tagNames,
      allocatedHours: allocatedHours ?? this.allocatedHours,
      effectiveHours: effectiveHours ?? this.effectiveHours,
      parentId: parentId ?? this.parentId,
      parentName: parentName ?? this.parentName,
      childIds: childIds ?? this.childIds,
      dependOnIds: dependOnIds ?? this.dependOnIds,
      isRecurring: isRecurring ?? this.isRecurring,
      recurrenceId: recurrenceId ?? this.recurrenceId,
      recurrenceType: recurrenceType ?? this.recurrenceType,
      recurrenceInterval: recurrenceInterval ?? this.recurrenceInterval,
      createDate: createDate ?? this.createDate,
      dateAssign: dateAssign ?? this.dateAssign,
      dateLastStageUpdate: dateLastStageUpdate ?? this.dateLastStageUpdate,
      createUid: createUid ?? this.createUid,
      tags: tags ?? this.tags,
    );
  }

  /// Builds a task from an Odoo `read`/`search_read` record, tolerating fields that
  /// are missing on older or newer Odoo versions.
  factory TaskModel.fromOdoo(Map<String, dynamic> json) {
    // Robust parsing for user_id which is missing in Odoo 18
    int? userIdValue;
    String? userNameValue;

    if (json['user_id'] is List && (json['user_id'] as List).isNotEmpty) {
      userIdValue = json['user_id'][0];
      userNameValue = json['user_id'][1];
    } else if (json['user_ids'] is List &&
        (json['user_ids'] as List).isNotEmpty) {
      userIdValue = json['user_ids'][0];
      // If we have user_ids but no user_id, userNameValue is still null.
      // It will be resolved by TaskProvider._resolveTaskUserNames later.
    }

    // Odoo 18 Field Mapping: kanban_state might be 'state'
    String kanbanStateValue = json['kanban_state'] ?? 'normal';
    if (json.containsKey('state') && json['state'] != null) {
      // Map Odoo 18 states to kanban states if applicable
      final state = json['state'].toString();
      if (state == '01_in_progress')
        kanbanStateValue = 'normal';
      else if (state == '02_changes_requested')
        kanbanStateValue = 'blocked';
      else if (state == '03_approved')
        kanbanStateValue = 'done';
      else if (state == '04_waiting_normal')
        kanbanStateValue = 'normal';
      else
        kanbanStateValue = state;
    }

    return TaskModel(
      id: json['id'],
      name: json['name'] ?? '',
      projectId:
          json['project_id'] is List && (json['project_id'] as List).isNotEmpty
          ? json['project_id'][0]
          : null,
      projectName:
          json['project_id'] is List && (json['project_id'] as List).length > 1
          ? json['project_id'][1]
          : null,
      milestoneId:
          json['milestone_id'] is List &&
              (json['milestone_id'] as List).isNotEmpty
          ? json['milestone_id'][0]
          : null,
      milestoneName:
          json['milestone_id'] is List &&
              (json['milestone_id'] as List).length > 1
          ? json['milestone_id'][1]
          : null,
      customerId:
          json['partner_id'] is List &&
              (json['partner_id'] as List).isNotEmpty
          ? json['partner_id'][0]
          : null,
      customerName:
          json['partner_id'] is List &&
              (json['partner_id'] as List).length > 1
          ? json['partner_id'][1]
          : null,
      companyId:
          json['company_id'] is List &&
              (json['company_id'] as List).isNotEmpty
          ? json['company_id'][0]
          : null,
      companyName:
          json['company_id'] is List &&
              (json['company_id'] as List).length > 1
          ? json['company_id'][1]
          : null,
      userId: userIdValue,
      userName: userNameValue,
      userIds: json['user_ids'] is List ? List<int>.from(json['user_ids']) : [],
      stageId: json['stage_id'] is List && (json['stage_id'] as List).isNotEmpty
          ? json['stage_id'][0]
          : null,
      stageName:
          json['stage_id'] is List && (json['stage_id'] as List).length > 1
          ? json['stage_id'][1]
          : null,
      dateDeadline:
          json['date_deadline'] != null && json['date_deadline'] is String
          ? DateTime.tryParse(json['date_deadline'])
          : null,
      priority: int.tryParse(json['priority']?.toString() ?? '0') ?? 0,
      kanbanState: kanbanStateValue,
      taskState: json['state'] ?? '',
      description: json['description'] == false ? null : json['description']?.toString(),
      parentId:
          json['parent_id'] is List && (json['parent_id'] as List).isNotEmpty
          ? json['parent_id'][0]
          : null,
      parentName:
          json['parent_id'] is List && (json['parent_id'] as List).length > 1
          ? json['parent_id'][1]
          : null,
      childIds: json['child_ids'] is List
          ? List<int>.from(json['child_ids'])
          : [],
      dependOnIds: json['depend_on_ids'] is List
          ? List<int>.from(json['depend_on_ids'])
          : [],
      isRecurring: json['recurring_task'] ?? (json['recurring'] ?? false),
      recurrenceId:
          json['recurrence_id'] is List &&
              (json['recurrence_id'] as List).isNotEmpty
          ? json['recurrence_id'][0]
          : null,
      recurrenceType: json['repeat_type']?.toString(),
      recurrenceInterval: json['repeat_interval'] is int
          ? json['repeat_interval']
          : null,
      tagNames: json['tag_ids'] is List
          ? (json['tag_ids'] as List)
                .map((t) => t is List ? t[1].toString() : t.toString())
                .toList()
          : [],
      allocatedHours: (json['allocated_hours'] ?? 0.0).toDouble(),
      effectiveHours: (json['effective_hours'] ?? 0.0).toDouble(),
      createDate: json['create_date'] != null && json['create_date'] is String
          ? DateTime.tryParse(json['create_date'])
          : null,
      dateAssign: json['date_assign'] != null && json['date_assign'] is String
          ? DateTime.tryParse(json['date_assign'])
          : null,
      dateLastStageUpdate:
          json['date_last_stage_update'] != null &&
              json['date_last_stage_update'] is String
          ? DateTime.tryParse(json['date_last_stage_update'])
          : null,
      createUid: json['create_uid'] is List && (json['create_uid'] as List).isNotEmpty
          ? json['create_uid'][0]
          : (json['create_uid'] is int ? json['create_uid'] : null),
      tags: json['tags'] != null
          ? List<TaskTag>.from(
              (json['tags'] as List).map((e) => TaskTag.fromJson(e)),
            )
          : [],
    );
  }

  /// Serialize to a plain-Dart map that can be stored in SharedPreferences.
  /// Use [fromJson] to restore (not [fromOdoo] which parses the Odoo wire format).
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'projectId': projectId,
      'projectName': projectName,
      'milestoneId': milestoneId,
      'milestoneName': milestoneName,
      'customerId': customerId,
      'customerName': customerName,
      'companyId': companyId,
      'companyName': companyName,
      'userId': userId,
      'userName': userName,
      'userIds': userIds,
      'stageId': stageId,
      'stageName': stageName,
      'dateDeadline': dateDeadline?.toIso8601String(),
      'priority': priority,
      'kanbanState': kanbanState,
      'taskState': taskState,
      'description': description,
      'tagNames': tagNames,
      'allocatedHours': allocatedHours,
      'effectiveHours': effectiveHours,
      'parentId': parentId,
      'parentName': parentName,
      'childIds': childIds,
      'dependOnIds': dependOnIds,
      'isRecurring': isRecurring,
      'recurrenceId': recurrenceId,
      'recurrenceType': recurrenceType,
      'recurrenceInterval': recurrenceInterval,
      'createDate': createDate?.toIso8601String(),
      'dateAssign': dateAssign?.toIso8601String(),
      'dateLastStageUpdate': dateLastStageUpdate?.toIso8601String(),
      'createUid': createUid,
      'tags': tags.map((t) => t.toJson()).toList(),
    };
  }

  /// Restore a [TaskModel] from a map produced by [toJson].
  factory TaskModel.fromJson(Map<String, dynamic> json) {
    return TaskModel(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      projectId: json['projectId'] as int?,
      projectName: json['projectName'] as String?,
      milestoneId: json['milestoneId'] as int?,
      milestoneName: json['milestoneName'] as String?,
      customerId: json['customerId'] as int?,
      customerName: json['customerName'] as String?,
      companyId: json['companyId'] as int?,
      companyName: json['companyName'] as String?,
      userId: json['userId'] as int?,
      userName: json['userName'] as String?,
      userIds: json['userIds'] is List ? List<int>.from(json['userIds']) : [],
      stageId: json['stageId'] as int?,
      stageName: json['stageName'] as String?,
      dateDeadline: json['dateDeadline'] != null
          ? DateTime.tryParse(json['dateDeadline'] as String)
          : null,
      priority: json['priority'] as int? ?? 0,
      kanbanState: json['kanbanState'] as String? ?? 'normal',
      taskState: json['taskState'] as String?,
      description: json['description'] as String?,
      tagNames: json['tagNames'] is List
          ? List<String>.from(json['tagNames'])
          : [],
      allocatedHours: (json['allocatedHours'] as num?)?.toDouble(),
      effectiveHours: (json['effectiveHours'] as num?)?.toDouble(),
      parentId: json['parentId'] as int?,
      parentName: json['parentName'] as String?,
      childIds: json['childIds'] is List ? List<int>.from(json['childIds']) : [],
      dependOnIds:
          json['dependOnIds'] is List ? List<int>.from(json['dependOnIds']) : [],
      isRecurring: json['isRecurring'] as bool? ?? false,
      recurrenceId: json['recurrenceId'] as int?,
      recurrenceType: json['recurrenceType'] as String?,
      recurrenceInterval: json['recurrenceInterval'] as int?,
      createDate: json['createDate'] != null
          ? DateTime.tryParse(json['createDate'] as String)
          : null,
      dateAssign: json['dateAssign'] != null
          ? DateTime.tryParse(json['dateAssign'] as String)
          : null,
      dateLastStageUpdate: json['dateLastStageUpdate'] != null
          ? DateTime.tryParse(json['dateLastStageUpdate'] as String)
          : null,
      createUid: json['createUid'] as int?,
      tags: json['tags'] is List
          ? List<TaskTag>.from(
              (json['tags'] as List).map((e) => TaskTag.fromJson(e as Map<String, dynamic>)),
            )
          : [],
    );
  }
}
