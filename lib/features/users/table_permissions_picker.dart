import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../models/restaurant_floor.dart';
import '../../models/restaurant_table.dart';

/// Shared widget for configuring which tables are visible to a user (e.g. Floor Captain).
/// When [selectedTableIds] is null, all tables are allowed.
/// When non-null, only the listed table IDs are visible to that user.
class TablePermissionsPicker extends StatelessWidget {
  final List<RestaurantTable> tables;
  final List<RestaurantFloor> floors;
  final List<int>? selectedTableIds;
  final ValueChanged<List<int>?> onChanged;
  final bool isEng;

  const TablePermissionsPicker({
    super.key,
    required this.tables,
    required this.floors,
    required this.selectedTableIds,
    required this.onChanged,
    this.isEng = false,
  });

  String _floorLabel(int floorId) {
    for (final f in floors) {
      if (f.id == floorId) return f.name;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAllTables = selectedTableIds == null;
    final selectedSet = selectedTableIds?.toSet() ?? <int>{};
    final validTableIds = tables.map((t) => t.id).whereType<int>().toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.teal.shade50.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.teal.shade700 : Colors.teal.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.table_restaurant_rounded, color: Colors.teal.shade600, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isEng ? 'Allowed Tables Visibility' : 'صلاحيات الطاولات التي تظهر للمستخدم',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: isDark ? Colors.teal.shade200 : Colors.teal.shade900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                avatar: Icon(
                  Icons.select_all,
                  size: 16,
                  color: isAllTables ? Colors.white : Colors.teal.shade700,
                ),
                label: Text(isEng ? 'All Tables' : 'جميع الطاولات (الكل)'),
                selected: isAllTables,
                selectedColor: Colors.teal.shade700,
                labelStyle: TextStyle(
                  color: isAllTables ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
                onSelected: (_) => onChanged(null),
              ),
              ChoiceChip(
                avatar: Icon(
                  Icons.checklist_rounded,
                  size: 16,
                  color: !isAllTables ? Colors.white : Colors.teal.shade700,
                ),
                label: Text(isEng ? 'Specific Tables Only' : 'تحديد طاولات معينة'),
                selected: !isAllTables,
                selectedColor: AppColors.primary,
                labelStyle: TextStyle(
                  color: !isAllTables ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
                onSelected: (_) {
                  if (isAllTables) {
                    onChanged(List<int>.from(validTableIds));
                  }
                },
              ),
            ],
          ),
          if (!isAllTables) ...[
            const SizedBox(height: 12),
            if (tables.isEmpty)
              Text(
                isEng ? 'No tables found in system.' : 'لا توجد طاولات مضافة في النظام حالياً.',
                style: TextStyle(fontSize: 12.5, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
              )
            else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isEng
                        ? 'Selected: ${selectedSet.length} / ${validTableIds.length}'
                        : 'المحدد: ${selectedSet.length} من أصل ${validTableIds.length} طاولة',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: selectedSet.isEmpty ? Colors.red.shade600 : (isDark ? Colors.grey.shade300 : Colors.black87),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => onChanged(List<int>.from(validTableIds)),
                        child: Text(isEng ? 'Select All' : 'تحديد الكل', style: const TextStyle(fontSize: 12)),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: Colors.red,
                        ),
                        onPressed: () => onChanged(const []),
                        child: Text(isEng ? 'Clear' : 'إلغاء الكل', style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: tables.where((t) => t.id != null).map((table) {
                  final tid = table.id!;
                  final isSelected = selectedSet.contains(tid);
                  final fName = floors.length > 1 ? _floorLabel(table.floorId) : '';
                  final label = fName.isNotEmpty ? '${table.name} ($fName)' : table.name;

                  return FilterChip(
                    label: Text(label),
                    selected: isSelected,
                    selectedColor: Colors.teal.shade700,
                    checkmarkColor: Colors.white,
                    backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected ? Colors.white : (isDark ? Colors.white : Colors.black87),
                    ),
                    onSelected: (checked) {
                      final next = Set<int>.from(selectedSet);
                      if (checked) {
                        next.add(tid);
                      } else {
                        next.remove(tid);
                      }
                      onChanged(next.toList());
                    },
                  );
                }).toList(),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
