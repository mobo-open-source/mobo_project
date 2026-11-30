import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_project/features/project/model/task_model.dart';

void main() {
  group('TaskTag', () {
    test('fromJson creates tag correctly', () {
      final tag = TaskTag.fromJson({'id': 1, 'name': 'Bug', 'color': 2});
      expect(tag.id, 1);
      expect(tag.name, 'Bug');
      expect(tag.color, 2);
    });

    test('fromJson defaults name and color when missing', () {
      final tag = TaskTag.fromJson({'id': 3});
      expect(tag.name, '');
      expect(tag.color, 0);
    });
  });

  group('TaskModel.fromOdoo', () {
    test('parses full Odoo JSON record with Many2one fields', () {
      final json = {
        'id': 42,
        'name': 'Implement Login',
        'project_id': [1, 'Website Redesign'],
        'milestone_id': [5, 'Phase 1'],
        'partner_id': [10, 'Client Corp'],
        'company_id': [1, 'My Company'],
        'user_id': [3, 'Bob'],
        'user_ids': [3, 7],
        'stage_id': [2, 'In Progress'],
        'date_deadline': '2025-12-31',
        'priority': '1',
        'kanban_state': 'normal',
        'state': '01_in_progress',
        'description': '<p>Login page with SSO</p>',
        'parent_id': [40, 'Auth Feature'],
        'child_ids': [43, 44],
        'depend_on_ids': [39],
        'recurring_task': true,
        'recurrence_id': [1, 'Weekly'],
        'repeat_type': 'weekly',
        'repeat_interval': 2,
        'tag_ids': [[1, 'Bug'], [2, 'Feature']],
        'allocated_hours': 16.0,
        'effective_hours': 8.5,
        'create_date': '2025-01-01 10:00:00',
        'date_assign': '2025-01-02 09:00:00',
        'date_last_stage_update': '2025-01-05 14:30:00',
      };

      final task = TaskModel.fromOdoo(json);

      expect(task.id, 42);
      expect(task.name, 'Implement Login');
      expect(task.projectId, 1);
      expect(task.projectName, 'Website Redesign');
      expect(task.milestoneId, 5);
      expect(task.milestoneName, 'Phase 1');
      expect(task.customerId, 10);
      expect(task.customerName, 'Client Corp');
      expect(task.companyId, 1);
      expect(task.companyName, 'My Company');
      expect(task.userId, 3);
      expect(task.userName, 'Bob');
      expect(task.userIds, [3, 7]);
      expect(task.stageId, 2);
      expect(task.stageName, 'In Progress');
      expect(task.dateDeadline, DateTime.parse('2025-12-31'));
      expect(task.priority, 1);
      // state '01_in_progress' maps to kanban_state 'normal'
      expect(task.kanbanState, 'normal');
      expect(task.taskState, '01_in_progress');
      expect(task.description, '<p>Login page with SSO</p>');
      expect(task.parentId, 40);
      expect(task.parentName, 'Auth Feature');
      expect(task.childIds, [43, 44]);
      expect(task.dependOnIds, [39]);
      expect(task.isRecurring, true);
      expect(task.recurrenceId, 1);
      expect(task.recurrenceType, 'weekly');
      expect(task.recurrenceInterval, 2);
      expect(task.tagNames, ['Bug', 'Feature']);
      expect(task.allocatedHours, 16.0);
      expect(task.effectiveHours, 8.5);
      expect(task.createDate, isNotNull);
      expect(task.dateAssign, isNotNull);
      expect(task.dateLastStageUpdate, isNotNull);
    });

    test('handles false and null Many2one fields (Odoo convention)', () {
      final json = {
        'id': 1,
        'name': 'Minimal Task',
        'project_id': false,
        'milestone_id': false,
        'partner_id': false,
        'company_id': false,
        'user_id': false,
        'user_ids': [],
        'stage_id': false,
        'date_deadline': false,
        'priority': null,
        'kanban_state': null,
        'state': null,
        'description': null,
        'parent_id': false,
        'child_ids': false,
        'depend_on_ids': false,
        'recurring_task': null,
        'recurrence_id': false,
        'repeat_type': null,
        'repeat_interval': null,
        'tag_ids': false,
        'allocated_hours': null,
        'effective_hours': null,
        'create_date': null,
        'date_assign': null,
        'date_last_stage_update': null,
      };

      final task = TaskModel.fromOdoo(json);

      expect(task.projectId, isNull);
      expect(task.milestoneId, isNull);
      expect(task.customerId, isNull);
      expect(task.userId, isNull);
      expect(task.userIds, isEmpty);
      expect(task.stageId, isNull);
      expect(task.dateDeadline, isNull);
      expect(task.priority, 0);
      expect(task.kanbanState, 'normal');
      expect(task.parentId, isNull);
      expect(task.childIds, isEmpty);
      expect(task.dependOnIds, isEmpty);
      expect(task.isRecurring, false);
      expect(task.recurrenceId, isNull);
      expect(task.tagNames, isEmpty);
      expect(task.createDate, isNull);
    });

    test('Odoo 18 state mapping: 02_changes_requested → blocked', () {
      final json = {
        'id': 1,
        'name': 'Test',
        'state': '02_changes_requested',
      };
      final task = TaskModel.fromOdoo(json);
      expect(task.kanbanState, 'blocked');
    });

    test('Odoo 18 state mapping: 03_approved → done', () {
      final json = {
        'id': 1,
        'name': 'Test',
        'state': '03_approved',
      };
      final task = TaskModel.fromOdoo(json);
      expect(task.kanbanState, 'done');
    });

    test('user_ids fallback when user_id is absent', () {
      final json = {
        'id': 1,
        'name': 'Test',
        'user_ids': [7, 8],
      };
      final task = TaskModel.fromOdoo(json);
      // Falls back to first user_ids entry
      expect(task.userId, 7);
      expect(task.userIds, [7, 8]);
    });
  });

  group('TaskModel.copyWith', () {
    test('overrides specified fields and preserves others', () {
      final original = TaskModel(
        id: 1,
        name: 'Original',
        projectId: 10,
        priority: 0,
        kanbanState: 'normal',
      );

      final modified = original.copyWith(
        name: 'Modified',
        priority: 2,
      );

      expect(modified.id, 1); // unchanged
      expect(modified.name, 'Modified');
      expect(modified.projectId, 10); // unchanged
      expect(modified.priority, 2);
      expect(modified.kanbanState, 'normal'); // unchanged
    });

    test('returns independent copy (not same reference)', () {
      final original = TaskModel(
        id: 1,
        name: 'Original',
        childIds: [2, 3],
      );
      final copy = original.copyWith(name: 'Copy');
      expect(identical(original, copy), false);
    });
  });
}
