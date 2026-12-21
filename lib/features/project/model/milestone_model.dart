/// A project milestone (`project.milestone`) with its deadline and reached state.
class MilestoneModel {
  final int id;
  final String name;
  final int projectId;
  final DateTime? deadline;
  final bool isReached;

  MilestoneModel({
    required this.id,
    required this.name,
    required this.projectId,
    this.deadline,
    this.isReached = false,
  });

  /// Builds a milestone from an Odoo `search_read` record, unwrapping the `project_id` many2one pair.
  factory MilestoneModel.fromOdoo(Map<String, dynamic> json) {
    return MilestoneModel(
      id: json['id'],
      name: json['name'] ?? '',
      projectId: json['project_id'] is List ? json['project_id'][0] : (json['project_id'] ?? 0),
      deadline: json['deadline'] != null && json['deadline'] is String
          ? DateTime.tryParse(json['deadline'])
          : null,
      isReached: json['is_reached'] ?? false,
    );
  }
}
