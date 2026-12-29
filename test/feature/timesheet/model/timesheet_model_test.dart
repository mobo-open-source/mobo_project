import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_project/features/timesheet/model/timesheet_model.dart';

void main() {
  group('TimesheetModel.fromOdoo', () {
    test('parses full Odoo JSON record', () {
      final json = {
        'id': 100,
        'name': 'Development Work',
        'project_id': [1, 'Website Redesign'],
        'task_id': [5, 'Frontend Dev'],
        'user_id': [3, 'Alice'],
        'date': '2025-03-15',
        'unit_amount': 3.5,
        'account_id': 'ACC-001',
        'partner_id': [10, 'Client Corp'],
        'readonly_timesheet': true,
      };

      final ts = TimesheetModel.fromOdoo(json);

      expect(ts.id, 100);
      expect(ts.name, 'Development Work');
      expect(ts.projectId, 1);
      expect(ts.projectName, 'Website Redesign');
      expect(ts.taskId, 5);
      expect(ts.taskName, 'Frontend Dev');
      expect(ts.userId, 3);
      expect(ts.userName, 'Alice');
      expect(ts.date, DateTime.parse('2025-03-15'));
      expect(ts.unitAmount, 3.5);
      expect(ts.partnerName, 'Client Corp');
      expect(ts.readonlyTimesheet, true);
      expect(ts.isSynced, true);
    });

    test('handles false and null Many2one fields', () {
      final json = {
        'id': 1,
        'name': null,
        'project_id': false,
        'task_id': false,
        'user_id': false,
        'date': '2025-01-01',
        'unit_amount': null,
        'account_id': false,
        'partner_id': false,
        'readonly_timesheet': null,
      };

      final ts = TimesheetModel.fromOdoo(json);

      expect(ts.name, '');
      expect(ts.projectId, isNull);
      expect(ts.projectName, isNull);
      expect(ts.taskId, isNull);
      expect(ts.taskName, isNull);
      expect(ts.userId, isNull);
      expect(ts.userName, isNull);
      expect(ts.unitAmount, 0.0);
      expect(ts.accountId, isNull);
      expect(ts.partnerName, isNull);
      expect(ts.readonlyTimesheet, false);
    });
  });

  group('TimesheetModel.fromLocalJson', () {
    test('parses local/offline JSON', () {
      final json = {
        'id': 0,
        'name': 'Offline Entry',
        'project_id': 1,
        'project_name': 'Local Project',
        'task_id': 5,
        'task_name': 'Local Task',
        'user_id': 3,
        'user_name': 'Bob',
        'date': '2025-03-10',
        'unit_amount': 2.0,
        'latitude': 12.345,
        'longitude': 67.890,
        'location_address': '123 Main St',
        'is_synced': false,
        'local_id': 'local-uuid-123',
        'readonly_timesheet': false,
      };

      final ts = TimesheetModel.fromLocalJson(json);

      expect(ts.id, 0);
      expect(ts.name, 'Offline Entry');
      expect(ts.projectId, 1);
      expect(ts.projectName, 'Local Project');
      expect(ts.latitude, 12.345);
      expect(ts.longitude, 67.890);
      expect(ts.locationAddress, '123 Main St');
      expect(ts.isSynced, false);
      expect(ts.localId, 'local-uuid-123');
    });
  });

  group('TimesheetModel.toJson', () {
    test('round-trips correctly', () {
      final original = TimesheetModel(
        id: 10,
        name: 'Test Entry',
        projectId: 1,
        projectName: 'Proj',
        taskId: 5,
        taskName: 'Task',
        userId: 3,
        userName: 'Alice',
        date: DateTime(2025, 3, 15),
        unitAmount: 4.5,
        latitude: 10.0,
        longitude: 20.0,
        locationAddress: 'Office',
        isSynced: true,
        localId: 'lid-1',
        readonlyTimesheet: false,
      );

      final json = original.toJson();

      expect(json['id'], 10);
      expect(json['name'], 'Test Entry');
      expect(json['project_id'], 1);
      expect(json['project_name'], 'Proj');
      expect(json['task_id'], 5);
      expect(json['task_name'], 'Task');
      expect(json['unit_amount'], 4.5);
      expect(json['date'], '2025-03-15');
      expect(json['latitude'], 10.0);
      expect(json['longitude'], 20.0);
      expect(json['location_address'], 'Office');
      expect(json['is_synced'], true);
      expect(json['local_id'], 'lid-1');
      expect(json['readonly_timesheet'], false);
    });
  });

  group('TimesheetModel.copyWith', () {
    test('overrides selected fields and preserves others', () {
      final original = TimesheetModel(
        id: 1,
        name: 'Original',
        date: DateTime(2025, 1, 1),
        unitAmount: 2.0,
        isSynced: false,
      );

      final modified = original.copyWith(
        name: 'Modified',
        unitAmount: 5.0,
        isSynced: true,
      );

      expect(modified.id, 1); // unchanged
      expect(modified.name, 'Modified');
      expect(modified.unitAmount, 5.0);
      expect(modified.isSynced, true);
      expect(modified.date, DateTime(2025, 1, 1)); // unchanged
    });
  });
}
