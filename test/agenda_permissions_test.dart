import 'package:festival_de_barrio/features/agenda/agenda_permissions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AgendaPermissions', () {
    test('owner can manage any activity in an active edition', () {
      expect(
        AgendaPermissions.canManageActivity(
          role: 'owner',
          archived: false,
          creatorId: 'owner-user-id',
          currentUserId: 'owner-user-id',
        ),
        isTrue,
      );
      expect(
        AgendaPermissions.canManageActivity(
          role: 'owner',
          archived: false,
          creatorId: 'editor-user-id',
          currentUserId: 'owner-user-id',
        ),
        isTrue,
      );
    });

    test('editor can manage only activities with the same creator UID', () {
      expect(
        AgendaPermissions.canManageActivity(
          role: 'editor',
          archived: false,
          creatorId: 'editor-user-id',
          currentUserId: 'editor-user-id',
        ),
        isTrue,
      );
      expect(
        AgendaPermissions.canManageActivity(
          role: 'editor',
          archived: false,
          creatorId: 'owner-user-id',
          currentUserId: 'editor-user-id',
        ),
        isFalse,
      );
      expect(
        AgendaPermissions.canManageActivity(
          role: 'editor',
          archived: false,
          creatorId: 'editor-user-id',
          currentUserId: null,
        ),
        isFalse,
      );
    });

    test('reader cannot create or manage activities', () {
      expect(
        AgendaPermissions.canEditActivities(role: 'reader', archived: false),
        isFalse,
      );
      expect(
        AgendaPermissions.canManageActivity(
          role: 'reader',
          archived: false,
          creatorId: 'reader-user-id',
          currentUserId: 'reader-user-id',
        ),
        isFalse,
      );
    });

    test('no role can create or manage activities in an archived edition', () {
      for (final role in ['owner', 'editor', 'reader']) {
        expect(
          AgendaPermissions.canEditActivities(role: role, archived: true),
          isFalse,
        );
        expect(
          AgendaPermissions.canManageActivity(
            role: role,
            archived: true,
            creatorId: 'editor-user-id',
            currentUserId: 'editor-user-id',
          ),
          isFalse,
        );
      }
    });
  });
}
