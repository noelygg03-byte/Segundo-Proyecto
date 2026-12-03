class AgendaPermissions {
  const AgendaPermissions._();

  static bool canEditActivities({
    required String role,
    required bool archived,
  }) => !archived && (role == 'owner' || role == 'editor');

  static bool canManageActivity({
    required String role,
    required bool archived,
    required Object? creatorId,
    required String? currentUserId,
  }) {
    if (!canEditActivities(role: role, archived: archived)) return false;
    if (role == 'owner') return true;
    return role == 'editor' &&
        creatorId is String &&
        currentUserId != null &&
        creatorId == currentUserId;
  }
}
