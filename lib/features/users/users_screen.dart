import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/top_notification.dart';
import '../../models/user.dart';
import '../auth/auth_provider.dart';
import '../settings/settings_provider.dart';
import '../settings/cashier_permissions_card.dart';
import '../tables/tables_provider.dart';
import 'table_permissions_picker.dart';

import '../payroll/payroll_screen.dart';

class UsersScreen extends StatelessWidget {
  final VoidCallback? onBack;
  const UsersScreen({super.key, this.onBack});

  void _showCashierPermissionsDialog(BuildContext context, {int? targetUserId}) {
    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 750, maxHeight: 750),
          child: Column(
            children: [
              AppBar(
                title: Text(context.read<SettingsProvider>().isEnglish ? 'Cashier Permissions Settings' : 'تخصيص وإعطاء الصلاحيات للكاشير'),
                centerTitle: true,
                automaticallyImplyLeading: false,
                actions: [
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(dialogCtx),
                  ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: CashierPermissionsCard(targetUserId: targetUserId),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final isEng = context.watch<SettingsProvider>().isEnglish;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final users = authProvider.users;

    String formatRole(String role) {
      if (!isEng) return role;
      if (role == 'مالك البرنامج') return 'Software Owner';
      if (role == 'مدير') return 'Restaurant Manager';
      if (role == 'كابتن الصالة') return 'Floor Captain';
      if (role == 'كاشير') return 'Cashier';
      return role;
    }

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 150,
        leading: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          icon: const Icon(Icons.arrow_back_rounded, size: 20),
          label: Text(
            isEng ? 'Management' : 'لوحة الإدارة',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          onPressed: () {
            if (onBack != null) {
              onBack!();
            } else if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        title: Text(isEng ? 'Users & Permissions Management' : 'إدارة المستخدمين والموظفين والصلاحيات'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.payments),
            tooltip: isEng ? 'Employee Payroll' : 'إدارة الرواتب والسُلف',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PayrollScreen()),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _handleAddUser(context, authProvider),
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.person_add),
        label: Text(isEng ? 'Add New User 👤+' : 'إضافة اسم مستخدم جديد'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Manager Permissions Banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? (authProvider.isManager ? const Color(0xFF143324) : const Color(0xFF332014))
                    : (authProvider.isManager ? Colors.green.shade50 : Colors.orange.shade50),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark
                      ? (authProvider.isManager ? Colors.green.shade800 : Colors.orange.shade800)
                      : (authProvider.isManager ? Colors.green.shade200 : Colors.orange.shade200),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    authProvider.isManager ? Icons.verified_user : Icons.lock,
                    color: isDark
                        ? (authProvider.isManager ? Colors.green.shade300 : Colors.orange.shade300)
                        : (authProvider.isManager ? Colors.green.shade800 : Colors.orange.shade800),
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          authProvider.isManager
                              ? (isEng ? 'You are logged in with Manager privileges' : 'أنت مسجل الدخول بصلاحية مدير')
                              : (authProvider.isFloorCaptain
                                  ? (isEng ? 'You are logged in as Floor Captain' : 'أنت مسجل الدخول بصلاحية كابتن الصالة')
                                  : (isEng ? 'You are logged in with Cashier privileges' : 'أنت مسجل الدخول بصلاحية كاشير')),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: isDark
                                ? (authProvider.isManager ? Colors.green.shade200 : Colors.orange.shade200)
                                : (authProvider.isManager ? Colors.green.shade900 : Colors.orange.shade900),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          authProvider.isManager
                              ? (isEng ? 'You can add new users, delete existing users, or edit permissions.' : 'يمكنك إضافة أسماء مستخدمين جدد أو مسح مستخدمين حاليين وتعديل الصلاحيات.')
                              : (isEng ? 'Note: Adding or deleting users is restricted to Manager privileges.' : 'ملاحظة: إضافة اسم جديد أو مسح اسم مستخدم محصورة لصلاحيات المدير فقط.'),
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? (authProvider.isManager ? Colors.green.shade300 : Colors.orange.shade300)
                                : (authProvider.isManager ? Colors.green.shade800 : Colors.orange.shade800),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (authProvider.isManager) ...[
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => _showCashierPermissionsDialog(context),
                      icon: const Icon(Icons.tune, color: Colors.white, size: 18),
                      label: Text(
                        isEng ? 'Cashier Rights ⚙️' : 'تخصيص صلاحيات الكاشير ⚙️',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ],
              ),
            ),


            const SizedBox(height: 20),

            // Registered Users List
            Text(
              isEng ? 'Registered System Users List:' : 'قائمة المستخدمين المسجلين في النظام:',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            Expanded(
              child: users.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      itemCount: users.length,
                      itemBuilder: (context, index) {
                        final user = users[index];
                        final isCurrentSession = authProvider.currentUser?.id == user.id;

                        return Card(
                          elevation: 3,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          margin: const EdgeInsets.only(bottom: 12),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                            leading: CircleAvatar(
                              radius: 24,
                              backgroundColor: isDark
                                  ? (user.isManager
                                      ? Colors.purple.shade900.withValues(alpha: 0.35)
                                      : (user.isFloorCaptain ? Colors.teal.shade900.withValues(alpha: 0.35) : Colors.blue.shade900.withValues(alpha: 0.35)))
                                  : (user.isManager
                                      ? Colors.purple.shade100
                                      : (user.isFloorCaptain ? Colors.teal.shade100 : Colors.blue.shade100)),
                              child: Icon(
                                user.isManager
                                    ? Icons.admin_panel_settings
                                    : (user.isFloorCaptain ? Icons.table_restaurant_rounded : Icons.person),
                                color: isDark
                                    ? (user.isManager
                                        ? Colors.purple.shade200
                                        : (user.isFloorCaptain ? Colors.teal.shade200 : Colors.blue.shade200))
                                    : (user.isManager
                                        ? Colors.purple.shade900
                                        : (user.isFloorCaptain ? Colors.teal.shade900 : Colors.blue.shade900)),
                              ),
                            ),
                            title: Row(
                              children: [
                                Text(
                                  user.username,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                                ),
                                if (isCurrentSession) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: isDark ? const Color(0xFF143324) : Colors.green.shade100,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      isEng ? 'Current Account' : 'حسابك الحالي',
                                      style: TextStyle(fontSize: 11, color: isDark ? Colors.green.shade300 : Colors.green.shade900, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isEng
                                        ? 'PIN Code: ••••••  |  Role: ${formatRole(user.role)}'
                                        : 'الرمز السري: ••••••  |  الدور: ${user.role}',
                                  ),
                                  if (!user.isManager && (user.isFloorCaptain || user.allowedTableIds != null))
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        user.allowedTableIds == null
                                            ? (isEng ? 'Allowed Tables: All Tables' : 'صلاحية الطاولات: جميع الطاولات')
                                            : (isEng
                                                ? 'Allowed Tables: ${user.allowedTableIds!.length} tables'
                                                : 'صلاحية الطاولات: ${user.allowedTableIds!.length} طاولة مخصصة'),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: user.allowedTableIds != null && user.allowedTableIds!.isEmpty
                                              ? Colors.red.shade600
                                              : Colors.teal.shade700,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Chip(
                                  label: Text(formatRole(user.role)),
                                  backgroundColor: isDark
                                      ? (user.isManager
                                          ? Colors.purple.shade900.withValues(alpha: 0.3)
                                          : (user.isFloorCaptain ? Colors.teal.shade900.withValues(alpha: 0.3) : Colors.blue.shade900.withValues(alpha: 0.3)))
                                      : (user.isManager
                                          ? Colors.purple.shade50
                                          : (user.isFloorCaptain ? Colors.teal.shade50 : Colors.blue.shade50)),
                                  labelStyle: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? (user.isManager
                                            ? Colors.purple.shade200
                                            : (user.isFloorCaptain ? Colors.teal.shade200 : Colors.blue.shade200))
                                        : (user.isManager
                                            ? Colors.purple.shade900
                                            : (user.isFloorCaptain ? Colors.teal.shade900 : Colors.blue.shade900)),
                                  ),
                                ),
                                if (authProvider.isManager && !user.isManager) ...[
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.teal.shade700,
                                      side: BorderSide(color: Colors.teal.shade400),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                    onPressed: () => _showEditAllowedTablesDialog(context, authProvider, user),
                                    icon: const Icon(Icons.table_restaurant, size: 16),
                                    label: Text(
                                      isEng ? 'Tables' : 'الطاولات',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                    onPressed: () => _showCashierPermissionsDialog(context, targetUserId: user.id),
                                    icon: const Icon(Icons.tune, size: 16),
                                    label: Text(
                                      isEng ? 'Rights ⚙️' : 'الصلاحيات ⚙️',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                                  tooltip: isEng ? 'Delete User' : 'مسح اسم المستخدم',
                                  onPressed: () => _handleDeleteUser(context, authProvider, user),
                                ),

                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditAllowedTablesDialog(
    BuildContext context,
    AuthProvider authProvider,
    UserModel user,
  ) async {
    final isEng = context.read<SettingsProvider>().isEnglish;
    final tablesProvider = context.read<TablesProvider>();
    await tablesProvider.loadTables();
    if (!context.mounted) return;

    List<int>? selectedTableIds = user.allowedTableIds != null ? List<int>.from(user.allowedTableIds!) : null;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                Icon(Icons.table_restaurant_rounded, color: Colors.teal.shade700),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isEng ? 'Tables for ${user.username}' : 'تحديد الطاولات الظاهرة للمستخدم (${user.username})',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: TablePermissionsPicker(
                  tables: tablesProvider.tables,
                  floors: tablesProvider.floors,
                  selectedTableIds: selectedTableIds,
                  isEng: isEng,
                  onChanged: (next) {
                    setState(() {
                      selectedTableIds = next;
                    });
                  },
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(isEng ? 'Cancel' : 'إلغاء'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal.shade700),
                icon: const Icon(Icons.save, color: Colors.white, size: 18),
                label: Text(isEng ? 'Save Tables' : 'حفظ صلاحيات الطاولات', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                onPressed: () async {
                  if (user.id == null) return;
                  await authProvider.updateUserAllowedTables(user.id!, selectedTableIds);
                  if (context.mounted) {
                    Navigator.pop(ctx);
                    TopNotification.showSuccess(
                      context,
                      isEng ? 'Table permissions updated!' : 'تم تحديث صلاحيات الطاولات للمستخدم بنجاح ✅',
                    );
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _handleAddUser(BuildContext context, AuthProvider authProvider) async {
    final isEng = context.read<SettingsProvider>().isEnglish;
    if (!authProvider.isManager) {
      TopNotification.showError(
        context,
        isEng
            ? '🛑 Sorry! Adding new users is restricted to Manager privileges only.'
            : '🛑 عذراً! إضافة اسم المستخدم محصورة لصلاحيات المدير فقط.',
      );
      return;
    }

    final tablesProvider = context.read<TablesProvider>();
    await tablesProvider.loadTables();
    if (!context.mounted) return;

    final usernameController = TextEditingController();
    final passwordController = TextEditingController();
    String selectedRole = 'كاشير';
    List<int>? selectedTableIds;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: Text(isEng ? 'Add New User' : 'إضافة مستخدم جديد'),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: usernameController,
                        decoration: InputDecoration(
                          labelText: isEng ? 'Username *' : 'اسم المستخدم *',
                          prefixIcon: const Icon(Icons.person),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: passwordController,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: isEng ? 'PIN Code / Password *' : 'الرقم السري *',
                          prefixIcon: const Icon(Icons.lock),
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: selectedRole,
                        decoration: InputDecoration(labelText: isEng ? 'Permission Role' : 'نوع الصلاحية'),
                        items: [
                          DropdownMenuItem(value: 'كاشير', child: Text(isEng ? 'Cashier (Sales Only)' : 'كاشير (صلاحية بيع فقط)')),
                          DropdownMenuItem(value: 'كابتن الصالة', child: Text(isEng ? 'Floor Captain (Hall Tables)' : 'كابتن الصالة (طاولات الصالة)')),
                          DropdownMenuItem(value: 'مدير', child: Text(isEng ? 'Manager (Full Admin Access)' : 'مدير (صلاحية كاملة)')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              selectedRole = val;
                              if (val == 'مدير') {
                                selectedTableIds = null;
                              }
                            });
                          }
                        },
                      ),
                      if (selectedRole == 'كابتن الصالة') ...[
                        const SizedBox(height: 14),
                        TablePermissionsPicker(
                          tables: tablesProvider.tables,
                          floors: tablesProvider.floors,
                          selectedTableIds: selectedTableIds,
                          isEng: isEng,
                          onChanged: (next) {
                            setState(() {
                              selectedTableIds = next;
                            });
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(isEng ? 'Cancel' : 'إلغاء'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final username = usernameController.text.trim();
                    final password = passwordController.text.trim();

                    if (username.isEmpty || password.isEmpty) {
                      TopNotification.showWarning(
                        ctx,
                        isEng ? 'Please enter username and PIN code' : 'يرجى كتابة اسم المستخدم والرقم السري',
                      );
                      return;
                    }

                    try {
                      await authProvider.addUser(UserModel(
                        username: username,
                        password: password,
                        role: selectedRole,
                        allowedTableIds: selectedRole == 'مدير' ? null : selectedTableIds,
                      ));
                      if (context.mounted) {
                        Navigator.pop(ctx);
                        TopNotification.showSuccess(
                          context,
                          isEng ? 'User added successfully! 🎉' : 'تمت إضافة المستخدم بنجاح 🎉',
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        TopNotification.showError(ctx, 'خطأ: $e');
                      }
                    }
                  },
                  child: Text(isEng ? 'Add User' : 'إضافة'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _handleDeleteUser(BuildContext context, AuthProvider authProvider, UserModel user) {
    final isEng = context.read<SettingsProvider>().isEnglish;
    if (!authProvider.isManager) {
      TopNotification.showError(
        context,
        isEng ? '🛑 Delete restricted to Manager privileges only.' : '🛑 عذراً! مسح المستخدم محصور لصلاحيات المدير فقط.',
      );
      return;
    }

    if (authProvider.currentUser?.id == user.id) {
      TopNotification.showWarning(
        context,
        isEng ? '⚠️ Cannot delete currently active logged in account.' : '⚠️ لا يمكنك مسح الحساب الذي تستخدمه حالياً لتدوين الدخول!',
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(isEng ? 'Confirm Delete User' : 'تأكيد مسح المستخدم'),
          content: Text(
            isEng
                ? 'Are you sure you want to delete user (${user.username})?'
                : 'هل أنت متأكد من مسح المستخدم (${user.username})؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(isEng ? 'Cancel' : 'إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                try {
                  await authProvider.deleteUser(user.id!);
                  if (context.mounted) {
                    Navigator.pop(ctx);
                    TopNotification.showSuccess(
                      context,
                      isEng ? 'User deleted successfully 🗑️' : 'تم مسح المستخدم بنجاح 🗑️',
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    TopNotification.showError(ctx, 'خطأ: $e');
                  }
                }
              },
              child: Text(isEng ? 'Delete User' : 'مسح', style: const TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }
}
