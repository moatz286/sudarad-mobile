import '../models/user.dart';

bool isDeepLinkAllowedForRole(
  String target,
  UserRole role,
  bool technicianMode,
) {
  final path = Uri.tryParse(target)?.path ?? target;
  if (path == '/radiologist' || path.startsWith('/radiologist/')) {
    return role == UserRole.radiologist;
  }
  if (path == '/center' || path.startsWith('/center/')) {
    return role == UserRole.medicalCenterAdmin || role == UserRole.systemAdmin;
  }
  if (path == '/registrar' || path.startsWith('/registrar/')) {
    return role == UserRole.registrar;
  }
  if (path == '/technician' || path.startsWith('/technician/')) {
    return role == UserRole.medicalCenterAdmin && technicianMode;
  }
  return true;
}