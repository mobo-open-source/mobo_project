import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_project/features/project/model/project_model.dart';

void main() {
  group('ProjectTag', () {
    test('fromJson creates tag correctly', () {
      final tag = ProjectTag.fromJson({'id': 1, 'name': 'Urgent', 'color': 3});
      expect(tag.id, 1);
      expect(tag.name, 'Urgent');
      expect(tag.color, 3);
    });

    test('fromJson handles missing name and color with defaults', () {
      final tag = ProjectTag.fromJson({'id': 2});
      expect(tag.id, 2);
      expect(tag.name, '');
      expect(tag.color, 0);
    });
  });

  group('ProjectModel', () {
    test('fromOdoo parses full Odoo JSON record', () {
      final json = {
        'id': 10,
        'name': 'Website Redesign',
        'display_name': 'Website Redesign',
        'date_start': '2025-01-15',
        'date': '2025-06-30',
        'user_id': [5, 'Alice'],
        'company_id': [1, 'My Company'],
        'partner_id': [3, 'Customer Inc'],
        'task_count': 20,
        'open_task_count': 8,
        'label_tasks': 'Tasks',
        'color': 4,
        'active': true,
        'stage_id': [2, 'In Progress'],
        'alias_email': 'project@company.com',
        'rating_active': true,
        'rating_count': 15,
        'rating_avg': 4.5,
        'allow_milestones': true,
        'milestone_count': 3,
        'milestone_count_reached': 1,
        'last_update_status': 'on_track',
        'last_update_color': 10,
        'privacy_visibility': 'employees',
        'percentage_satisfaction_project': 85.5,
        'tags': [
          {'id': 1, 'name': 'Urgent', 'color': 3},
        ],
      };

      final project = ProjectModel.fromOdoo(json);

      expect(project.id, 10);
      expect(project.name, 'Website Redesign');
      expect(project.displayName, 'Website Redesign');
      expect(project.dateStart, DateTime.parse('2025-01-15'));
      expect(project.date, DateTime.parse('2025-06-30'));
      expect(project.userId, 5);
      expect(project.userName, 'Alice');
      expect(project.companyId, 1);
      expect(project.companyName, 'My Company');
      expect(project.partnerId, 3);
      expect(project.partnerName, 'Customer Inc');
      expect(project.taskCount, 20);
      expect(project.openTaskCount, 8);
      expect(project.color, 4);
      expect(project.isActive, true);
      expect(project.stageId, 2);
      expect(project.stageName, 'In Progress');
      expect(project.aliasEmail, 'project@company.com');
      expect(project.ratingActive, true);
      expect(project.ratingCount, 15);
      expect(project.ratingAvg, 4.5);
      expect(project.allowMilestones, true);
      expect(project.milestoneCount, 3);
      expect(project.milestoneCountReached, 1);
      expect(project.lastUpdateStatus, 'on_track');
      expect(project.lastUpdateColor, 10);
      expect(project.privacyVisibility, 'employees');
      expect(project.percentageSatisfactionProject, 85.5);
      expect(project.tags.length, 1);
      expect(project.tags[0].name, 'Urgent');
    });

    test('fromOdoo handles null and false fields gracefully', () {
      final json = {
        'id': 1,
        'name': null,
        'display_name': null,
        'date_start': null,
        'date': null,
        'user_id': false,
        'company_id': false,
        'partner_id': false,
        'task_count': null,
        'open_task_count': null,
        'color': null,
        'active': null,
        'stage_id': false,
        'alias_email': false,
        'rating_active': null,
        'rating_count': null,
        'rating_avg': null,
        'allow_milestones': null,
        'milestone_count': null,
        'milestone_count_reached': null,
        'last_update_status': null,
        'last_update_color': null,
        'privacy_visibility': null,
        'percentage_satisfaction_project': null,
        'tags': null,
      };

      final project = ProjectModel.fromOdoo(json);

      expect(project.id, 1);
      expect(project.name, '');
      expect(project.displayName, '');
      expect(project.dateStart, isNull);
      expect(project.date, isNull);
      expect(project.userId, isNull);
      expect(project.userName, isNull);
      expect(project.companyId, isNull);
      expect(project.companyName, isNull);
      expect(project.partnerId, isNull);
      expect(project.partnerName, isNull);
      expect(project.taskCount, 0);
      expect(project.openTaskCount, 0);
      expect(project.isActive, true);
      expect(project.stageId, isNull);
      expect(project.stageName, isNull);
      expect(project.aliasEmail, isNull);
      expect(project.ratingActive, false);
      expect(project.tags, isEmpty);
    });

    test('fromOdoo handles integer stage_id (non-list)', () {
      final json = {
        'id': 5,
        'name': 'Test',
        'display_name': 'Test',
        'stage_id': 7,
      };

      final project = ProjectModel.fromOdoo(json);
      expect(project.stageId, 7);
      expect(project.stageName, isNull);
    });

    test('fromOdoo falls back to name when display_name is missing', () {
      final json = {
        'id': 1,
        'name': 'Fallback Name',
      };

      final project = ProjectModel.fromOdoo(json);
      expect(project.displayName, 'Fallback Name');
    });
  });
}
