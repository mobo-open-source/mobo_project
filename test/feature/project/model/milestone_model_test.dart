import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_project/features/project/model/milestone_model.dart';

void main() {
  group('MilestoneModel.fromOdoo', () {
    test('parses full Odoo JSON record', () {
      final json = {
        'id': 1,
        'name': 'Phase 1 Complete',
        'project_id': [10, 'Website Redesign'],
        'deadline': '2025-06-30',
        'is_reached': true,
      };

      final milestone = MilestoneModel.fromOdoo(json);

      expect(milestone.id, 1);
      expect(milestone.name, 'Phase 1 Complete');
      expect(milestone.projectId, 10);
      expect(milestone.deadline, DateTime.parse('2025-06-30'));
      expect(milestone.isReached, true);
    });

    test('handles project_id as integer (non-list)', () {
      final json = {
        'id': 2,
        'name': 'MVP Launch',
        'project_id': 5,
        'deadline': null,
        'is_reached': false,
      };

      final milestone = MilestoneModel.fromOdoo(json);

      expect(milestone.projectId, 5);
      expect(milestone.deadline, isNull);
      expect(milestone.isReached, false);
    });

    test('handles null and missing fields', () {
      final json = {
        'id': 3,
        'name': null,
        'project_id': null,
        'deadline': null,
        'is_reached': null,
      };

      final milestone = MilestoneModel.fromOdoo(json);

      expect(milestone.name, '');
      expect(milestone.projectId, 0);
      expect(milestone.deadline, isNull);
      expect(milestone.isReached, false);
    });

    test('handles non-string deadline gracefully', () {
      final json = {
        'id': 4,
        'name': 'Test',
        'project_id': 1,
        'deadline': false,
      };

      final milestone = MilestoneModel.fromOdoo(json);
      expect(milestone.deadline, isNull);
    });
  });
}
